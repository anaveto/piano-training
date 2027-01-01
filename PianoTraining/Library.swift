import Foundation

/// Extracts from real pieces, four bars or fewer each, for both hands. The files are made by tools/sight-reading/make-extracts.py;
/// they hold each extract once, as MusicXML, and the app engraves it in the key that is asked for.
final class Library {
    struct Work: Decodable {
        let id: String, title: String, composer: String, style: String, collection: String, kind: String, source: String, licence: String
        let offset: Int, length: Int
        /// Where it stands under "What to read".
        var place: String { "\(style)/\(composer)/\(collection)" }
    }

    struct Extract {
        /// The file and the piece in it, and the extract's line in the piece's text.
        let file: Int, work: Int, line: Int
        let bar: Int, bars: Int
        let isMinor: Bool
        let metre: String
        /// Bits, see `difficulties`.
        let marks: Int
        /// 0 for notes as they are written, 1 for swung eighths, 2 for sixteenths, 3 where that changes inside.
        let swing: Int
        /// The metre changes inside: only for Rhythm, which gives each bar its own beats.
        let changes: Bool
        fileprivate let levels: Int
        /// Music for four voices comes on two staves, then on three and four.
        var layout = Music.Layout.two
    }

    static let difficulties = ["ledger lines", "leaps", "chords", "triplets", "accidentals", "notes off the beat", "ornaments", "octaves", "two parts in one hand", "changes of clef", "three staves", "four staves", "alto and tenor clefs"]
    /// Several of them, as the marks of an extract have them.
    static func bits(_ names: Set<String>) -> Int { difficulties.enumerated().reduce(0) { names.contains($1.element) ? $0 | 1 << $1.offset : $0 } }
    static let shared = Library()
    /// There are extracts to read, found without reading them.
    static let isThere = Bundle.main.urls(forResourcesWithExtension: "scores", subdirectory: nil)?.isEmpty == false

    private(set) var works: [Work] = []
    private(set) var extracts: [Extract] = []
    /// The extracts of each style, by their number, those with one metre.
    private(set) var styles: [String: [Int]] = [:]
    private var files: [Data] = [], levels: [UInt8] = []
    /// Those in 4/4 that their page counts in halves, made by tools/sight-reading/halves.py.
    private let halves: Set<Substring>
    private var texts: [Int: [ArraySlice<UInt8>]] = [:]
    /// Made on the first use, once: pages that open and work beside them may ask for it at the same moment.
    private static let made = {
        let fonts = Bundle.main.url(forResource: "data", withExtension: nil), engraver = fonts.flatMap(Engraver.init)
        if engraver == nil { log.error("no engraver: \(fonts == nil ? "its folder is not in the app" : "it does not begin", privacy: .public)") }
        return engraver
    }()
    var engraver: Engraver? { Self.made }

    /// `folder`: the app's own files.
    init(_ files: [URL] = (Bundle.main.urls(forResourcesWithExtension: "scores", subdirectory: nil) ?? []).sorted { $0.lastPathComponent < $1.lastPathComponent },
         halves: URL? = Bundle.main.url(forResource: "Halves", withExtension: "list")) {
        self.halves = Set(halves.flatMap { try? String(contentsOf: $0, encoding: .utf8) }?.split(separator: "\n") ?? [])
        let began = ProcessInfo.processInfo.systemUptime
        for url in files {
            do { try read(url) } catch { log.error("extracts not read: \(url.lastPathComponent, privacy: .public) \(error, privacy: .public)") }
        }
        styles = Dictionary(grouping: extracts.indices.filter { !extracts[$0].changes }) { works[extracts[$0].work].style }
        log.notice("\(self.extracts.count) extracts of \(self.works.count) pieces in \(Int(1000 * (ProcessInfo.processInfo.systemUptime - began))) ms")
    }

    private func read(_ url: URL) throws {
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        guard data.prefix(4) == Data("SRB3".utf8) else { throw CocoaError(.fileReadCorruptFile) }
        func long(_ offset: Int) -> Int { Int(UInt32(littleEndian: data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self) })) }
        let count = long(4), end = long(8), first = works.count, file = files.count
        works += try JSONDecoder().decode([Work].self, from: Self.unpacked(data[end..<end + long(12)]))
        files.append(data)
        extracts.reserveCapacity(extracts.count + count)
        data.withUnsafeBytes { bytes in
            for index in 0..<count {
                let at = 16 + 28 * index
                func short(_ offset: Int) -> Int { Int(UInt16(littleEndian: bytes.loadUnaligned(fromByteOffset: at + offset, as: UInt16.self))) }
                extracts.append(Extract(file: file, work: first + short(0), line: short(6), bar: short(2), bars: Int(bytes[at + 8]), isMinor: bytes[at + 9] == 1,
                                        metre: "\(bytes[at + 11])/\(bytes[at + 12])", marks: short(4) & 0x1FFF, swing: short(4) >> 13 & 3, changes: short(4) >> 15 == 1, levels: levels.count))
                levels += bytes[at + 13..<at + 28]
            }
        }
        // The same extracts of voices as scores with more staves, which are harder to read.
        for index in extracts.count - count..<extracts.count where works[extracts[index].work].style == Self.voices {
            for layout in Music.Layout.allCases.dropFirst() {
                let own = extracts[index]
                extracts.append(Extract(file: own.file, work: own.work, line: own.line, bar: own.bar, bars: own.bars, isMinor: own.isMinor, metre: own.metre,
                                        marks: own.marks | 1 << (9 + layout.rawValue), swing: own.swing, changes: own.changes, levels: own.levels, layout: layout))
            }
        }
    }

    /// Music for four voices (tools/sight-reading/parts.py); hymns of other collections have no voices of their own.
    private static let voices = "Four parts"
    static let fourParts = "Four parts"

    /// Freed as soon as it is read, not at the end of the turn: a search through many works held all their texts at once, a check without turns 26 GB.
    private static func unpacked(_ data: Data) throws -> Data { try autoreleasepool { try (Data(data) as NSData).decompressed(using: .lzma) as Data } }

    /// 1 to 10; it is another one in each key.
    func level(_ index: Int, sharps: Int) -> Double {
        let extract = extracts[index]
        return min(10, max(1, Double(levels[extract.levels + sharps + 7]) / 25) + Double(extract.layout.rawValue))
    }

    func work(_ index: Int) -> Work { works[extracts[index].work] }

    /// The same in every version of the app, for the record.
    func id(_ index: Int) -> String {
        let extract = extracts[index]
        return "\(works[extract.work].id):\(extract.bar)-\(extract.bars)" + ["", "/3", "/4", "/c"][extract.layout.rawValue]
    }

    /// What it is from, to be found again.
    func title(_ index: Int) -> String {
        let extract = extracts[index], work = works[extract.work]
        return "\(work.composer): \(work.title), " + (extract.bars == 1 ? "bar \(extract.bar)" : "bars \(extract.bar) to \(extract.bar + extract.bars - 1)")
            + ["", ", on three staves", ", on four staves", ", on four staves with alto and tenor clefs"][extract.layout.rawValue]
    }

    private func line(_ index: Int) throws -> ArraySlice<UInt8> {
        let extract = extracts[index], work = works[extract.work]
        if texts[extract.work] == nil {
            // Exercises of one piece seldom follow each other.
            if texts.count > 8 { texts = [:] }
            texts[extract.work] = [UInt8](try Self.unpacked(files[extract.file][work.offset..<work.offset + work.length])).split(separator: 10)
        }
        return texts[extract.work]![extract.line]
    }

    func music(_ index: Int) throws -> Music {
        let extract = extracts[index], work = works[extract.work]
        guard let root = Node.read(Data(try line(index))) else { throw Music.Unfit("not read") }
        if halves.contains("\(work.id):\(extract.bar)-\(extract.bars)") { root.every("time").forEach { $0.attributes["symbol"] = "cut" } }
        Music.numberTuplets(root)
        return Music(root: root)
    }

    func piece(_ index: Int, in key: MusicKey) throws -> Piece {
        guard let engraver else { throw Music.Unfit("no engraver") }
        return try Sheet.engraved(try music(index).transposed(to: key.sharps), extracts[index].layout, engraver, exercise: index, key: key)
    }

    /// Its notes, to be changed; with `hand` those of one hand, and the other staff empty.
    func sheet(_ index: Int, in key: MusicKey, alone hand: Int? = nil) throws -> Sheet {
        var sheet = try Sheet(music(index).transposed(to: key.sharps).root)
        sheet.isMinor = key.isMinor
        for bar in sheet.bars.indices where hand != nil {
            sheet.bars[bar].voices = sheet.bars[bar].voices.filter { $0.staff == hand } + [Sheet.Voice(staff: 1 - hand!)]
            sheet.bars[bar].voices.sort { $0.staff < $1.staff }
            sheet.bars[bar].signs?.removeAll { $0.staff != hand }
        }
        return sheet
    }

    // MARK: From which key to which

    /// How far each hand goes in an extract as it is written, and in which key that is. A hand without notes goes nowhere: from 127 to 0.
    struct Reach: Equatable {
        var sharps: Int8 = 0, right: (low: UInt8, high: UInt8) = (127, 0), left: (low: UInt8, high: UInt8) = (127, 0)
        static func == (a: Reach, b: Reach) -> Bool { a.bytes == b.bytes }
        fileprivate var bytes: [UInt8] { [UInt8(sharps + 7), right.low, right.high, left.low, left.high] }
        fileprivate init(_ bytes: ArraySlice<UInt8>) {
            let own = Array(bytes)
            (sharps, right, left) = (Int8(own[0]) - 7, (own[1], own[2]), (own[3], own[4]))
        }

        /// Reads the text of an extract. All other fields but these take too long for all of them.
        init(_ text: some Collection<UInt8>) {
            var staff = -1, key: UInt8?, isPast = false
            func number(_ from: Int, _ all: UnsafeBufferPointer<UInt8>) -> Int {
                var at = from, out = 0, sign = 1
                if at < all.count, all[at] == 45 { (sign, at) = (-1, at + 1) }
                while at < all.count, all[at] >= 48, all[at] < 58 { (out, at) = (10 * out + Int(all[at]) - 48, at + 1) }
                return sign * out
            }
            let note = Array("<note key=\"".utf8), place = Array("<staff>".utf8), signs = Array("<fifths>".utf8)
            Array(text).withUnsafeBufferPointer { all in
                func starts(_ word: [UInt8], _ at: Int) -> Bool { at + word.count <= all.count && word.indices.allSatisfy { all[at + $0] == word[$0] } }
                func put() {
                    guard let own = key else { return }
                    if staff <= 0 { right = (min(right.low, own), max(right.high, own)) } else { left = (min(left.low, own), max(left.high, own)) }
                    (key, staff) = (nil, -1)
                }
                for at in all.indices where all[at] == 60 && at + 2 < all.count {
                    switch all[at + 1] {
                    case 110 where starts(note, at): put(); key = UInt8(clamping: number(at + note.count, all))
                    case 115 where staff < 0 && key != nil && starts(place, at): staff = number(at + place.count, all) - 1
                    case 102 where !isPast && starts(signs, at): (sharps, isPast) = (Int8(clamping: number(at + signs.count, all)), true)
                    default: break
                    }
                }
                put()
            }
        }

        /// Both hands, or one of them, in the key with so many sharps, `by` half steps above it.
        func fits(_ room: Room, sharps other: Int, by: Int = 0, hand: Int? = nil) -> Bool {
            let low = Int(hand == 0 ? right.low : hand == 1 ? left.low : min(right.low, left.low)), high = Int(hand == 0 ? right.high : hand == 1 ? left.high : max(right.high, left.high))
            return high < low || room.fits(low + 7 * (other - Int(sharps)) + by, high + 7 * (other - Int(sharps)) + by)
        }
    }

    /// Of all extracts, once they were measured; until then each by itself.
    private var reaches: [Reach]?
    private var some: [Int: Reach] = [:]
    func reach(_ index: Int) -> Reach {
        if let reaches { return reaches[index] }
        if let own = some[index] { return own }
        let own = (try? line(index)).map { Reach($0) } ?? Reach([UInt8]())
        some[index] = own
        return own
    }
    var isMeasured: Bool { reaches != nil }
    /// All notes of each of these hands lie within a fifth. Of a hundred drawn at random 16 fit, and the notes themselves tell it only once a whole work is unpacked.
    func staysInPlace(_ index: Int, _ hands: [Int]) -> Bool {
        let own = reach(index)
        return hands.allSatisfy { let hand = $0 == 0 ? own.right : own.left; return hand.high >= hand.low && hand.high - hand.low <= 7 }
    }
    func knows(_ index: Int) -> Bool { reaches != nil || some[index] != nil }

    /// Measures all of them beside everything else, for a keyboard with fewer keys: once for these files, then it stands in the caches.
    /// `again: false`: only what stands there is read; to measure takes all cores about a minute.
    func measure(_ folder: URL = .cachesDirectory, again: Bool = true) {
        guard reaches == nil, !extracts.isEmpty else { return }
        // Asked for while it only looks whether they stand there.
        if isMeasuring { isWanted = isWanted || again; return }
        isMeasuring = true
        let (files, works, extracts) = (files, works, extracts), file = folder.appending(path: "reaches-\(extracts.count)-\(files.reduce(0) { $0 + $1.count }).bin"), began = ProcessInfo.processInfo.systemUptime
        DispatchQueue.global(qos: .utility).async {
            var out = (try? Data(contentsOf: file)).flatMap { data in data.count == 5 * extracts.count ? stride(from: 0, to: data.count, by: 5).map { Reach([UInt8](data[$0..<$0 + 5])[...]) } : nil }
            let isRead = out != nil
            if !isRead, !again {
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        self.isMeasuring = false
                        if self.isWanted { self.measure(folder) }
                    }
                }
                return
            }
            if out == nil {
                let lines = Dictionary(grouping: extracts.indices) { extracts[$0].work }.sorted { $0.key < $1.key }
                var all = [Reach](repeating: Reach([]), count: extracts.count)
                let lock = NSLock()
                DispatchQueue.concurrentPerform(iterations: lines.count) { number in
                    let (work, own) = lines[number], place = works[work]
                    guard let first = own.first, let data = try? Self.unpacked(files[extracts[first].file][place.offset..<place.offset + place.length]) else { return }
                    let texts = data.split(separator: 10), found = own.compactMap { index in texts.indices.contains(extracts[index].line) ? (index, Reach(texts[extracts[index].line])) : nil }
                    lock.withLock { for (index, reach) in found { all[index] = reach } }
                }
                out = all
                do { try Data(all.flatMap(\.bytes)).write(to: file, options: .atomic) } catch { log.error("how far the extracts go is not kept: \(error, privacy: .public)") }
            }
            log.notice("how far \(extracts.count) extracts go: \(isRead ? "read" : "measured", privacy: .public) in \(Int(1000 * (ProcessInfo.processInfo.systemUptime - began))) ms")
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    (self.reaches, self.isMeasuring, self.some) = (out, false, [:])
                }
            }
        }
    }
    private var isMeasuring = false, isWanted = false

    /// How many were looked through so far: each time a whole work is unpacked, and the page stands still.
    private(set) var looked = 0
    /// Each of these hands has one note at a time; `inPlace`: all of them within a fifth, so that the fingers stay where they are. The marks name only what is hard:
    /// two notes together now and then are not among them.
    func isLine(_ index: Int, _ hands: [Int], inPlace: Bool) -> Bool {
        let question = Line(index: index, hands: hands, inPlace: inPlace)
        if let known = known[question] { return known }
        let answer = isLine(question); known[question] = answer; looked += 1
        return answer
    }
    /// What was asked of an extract: its text is long to read, and of thirty hardly one is such a line.
    private struct Line: Hashable { let index: Int, hands: [Int], inPlace: Bool }
    private var known: [Line: Bool] = [:]
    private func isLine(_ own: Line) -> Bool {
        let (index, hands, inPlace) = (own.index, own.hands, own.inPlace)
        guard let notes = (try? music(index))?.root.every("note").filter({ $0.first("pitch") != nil }) else { return false }
        return hands.allSatisfy { hand in
            let own = notes.filter { ($0.number("staff") ?? 1) - 1 == hand }, keys = own.compactMap { $0.attributes["key"].flatMap(Int.init) }
            guard keys.count >= 5, Set(own.map { $0.text("voice") ?? "1" }).count == 1, own.allSatisfy({ $0.first("chord") == nil }) else { return false }
            return !inPlace || keys.max()! - keys.min()! <= 7 && Set(keys).count >= 3 && own.allSatisfy { $0.first("grace") == nil }
        }
    }
}

extension Bank {
    @MainActor static var isThere: Bool { Course.grades.allSatisfy { file($0) != nil } }
}

extension Reading {
    /// In a few words, or by the name that it was saved under.
    func name(_ saved: [String: Reading], of all: [String]? = nil) -> String {
        if let name = saved.first(where: { $0.value == self })?.key { return name }
        let filters = (kinds.sorted() + metres.sorted() + marks.sorted()).joined(separator: ", ")
        guard let chosen else { return filters.isEmpty ? "Everything" : "Everything with \(filters)" }
        let styles = Dictionary(grouping: (all ?? Library.shared.works.map(\.place)) + [Self.book]) { String($0.prefix { $0 != "/" }) }.mapValues(Set.init)
        var names: [String] = []
        for (style, places) in styles.sorted(by: { $0.key < $1.key }) where !places.isDisjoint(with: chosen) {
            names += style == "Exercises" ? ["Bach exercises"] : places.isSubset(of: chosen) ? [style] : Set(places.intersection(chosen).map { $0.split(separator: "/").dropFirst().dropLast().joined(separator: "/") }).sorted()
        }
        let said = (names.isEmpty ? "Nothing" : names.count > 4 ? names.prefix(3).joined(separator: ", ") + " and \(names.count - 3) more" : names.joined(separator: ", "))
        return said + (filters.isEmpty ? "" : " with \(filters)")
    }
    @MainActor var isBookAlone: Bool {
        chosen == [Self.book] && hasBook
            || Library.shared.extracts.isEmpty   // no fault: only a copy of the app without its music has none
    }

    func takes(_ index: Int, of library: Library, places: Set<Int>, bits: Int) -> Bool {
        let extract = library.extracts[index]
        return places.contains(extract.work) && (metres.isEmpty || metres.contains(extract.metre)) && (bits == 0 || extract.marks & bits != 0)
    }

    /// Nothing is left of what was chosen.
    @MainActor var isEmpty: Bool {
        if hasBook, Bank.isThere { return false }
        if let own = Self.found, own.reading == self { return own.isEmpty }
        let isEmpty = extracts(of: .shared).isEmpty
        Self.found = (self, isEmpty)
        return isEmpty
    }
    @MainActor private static var found: (reading: Reading, isEmpty: Bool)?

    /// The extracts chosen, by style.
    func extracts(of library: Library) -> [String: [Int]] {
        let places = Set(library.works.indices.filter { takes(library.works[$0].place) && (kinds.isEmpty || kinds.contains(library.works[$0].kind)) })
        let bits = Library.bits(marks)
        return library.styles.mapValues { $0.filter { takes($0, of: library, places: places, bits: bits) } }.filter { !$0.value.isEmpty }
    }
}

/// Takes the exercises of a session out of what was chosen: each style as often as the others, no extract twice before all
/// that fit were read, and none of the same piece after another.
struct Shelf {
    /// The book's exercises, which come from the course or the stack (Bank.swift).
    static let book = Reading.book
    let library: Library
    private let extracts: [String: [Int]]
    private let shares: [String: Int]
    private var turn: [String] = []
    /// Read in the sessions before, and taken in this one.
    private let seen: Set<String>
    private var popped: Set<Int> = []
    private var last: Int?
    /// Automatic: what the reader's own results add to the levels.
    var fit: Fit?
    /// Only extracts of this metre, and with this swing.
    var metre: String?, swing: Int?
    /// Half of the extracts have one of these difficulties, where there are such.
    private var favoured = 0
    /// The keys that there are, and how many half steps above the page it is played.
    var room = Room.whole, by = 0
    /// Only extracts in which these hands keep their place, once all are measured.
    var inPlace: [Int]?

    init(_ reading: Reading, _ library: Library, hasBook: Bool, seen: Set<String>) {
        self.library = library
        self.seen = seen
        extracts = reading.extracts(of: library)
        var shares = extracts.mapValues { reading.byAmount ? max(1, $0.count / 50) : 1 }
        // The book has 150 exercises of each grade.
        if hasBook, reading.hasBook { shares[Self.book] = reading.byAmount ? 15 : 1 }
        self.shares = shares
    }

    /// The extracts that a step of Transposition takes.
    init(_ step: Transposing.Step, _ library: Library, seen: Set<String>) {
        (self.library, self.seen) = (library, seen)
        extracts = library.styles.mapValues { $0.filter { step.takes($0, of: library) } }.filter { !$0.value.isEmpty }
        shares = extracts.mapValues { _ in 1 }
    }

    var isEmpty: Bool { shares.isEmpty }

    mutating func favour(_ gaps: [Ability]) {
        let names = ["score": "four staves", "ledger": "ledger lines", "leap": "leaps", "chords": "chords", "triplets": "triplets", "accidentals": "accidentals", "offbeat": "notes off the beat", "syncopes": "notes off the beat"]
        let wanted = Set(gaps.compactMap { names[String($0.id.split(separator: ".").dropFirst().first ?? "")] })
        favoured = Library.bits(wanted)
    }

    var hasOnlyBook: Bool { extracts.isEmpty }
    var styles: [String] { Array(shares.keys) }

    /// The style of the next exercise.
    mutating func style() -> String {
        if turn.isEmpty { turn = shares.flatMap { Array(repeating: $0.key, count: $0.value) }.shuffled() }
        return turn.removeLast()
    }

    /// The level of an extract for this reader; `isKnown`: also by how it went itself, if it was read before.
    func level(_ index: Int, sharps: Int, isKnown: Bool = false) -> Double {
        let own = library.level(index, sharps: sharps)
        guard let fit else { return own }
        return min(10, max(1, own + fit.off(library.extracts[index].marks, sharps: sharps, id: isKnown ? library.id(index) : nil)))
    }

    /// How far to look, one after the other: not read yet and at the level; read in another session; also far from the
    /// level, the nearest first; whatever there is.
    enum Search: CaseIterable { case new, old, far, any }

    /// The keyboard has all its keys.
    func fits(_ index: Int, key: MusicKey, hand: Int?) -> Bool { room.isWhole || library.reach(index).fits(room, sharps: key.sharps, by: by, hand: hand) }

    /// An extract in this key, at the level or up to `slack` beside it.
    /// `hand`: only this one plays. Until all are measured, one that does not fit may come: `fits` tells.
    mutating func pop(_ style: String, key: MusicKey, level: ClosedRange<Double>, slack: Double, _ search: Search, hand: Int? = nil) -> Int? {
        let isCut = !room.isWhole && library.isMeasured
        guard let all = extracts[style]?.filter({ index in
            library.extracts[index].isMinor == key.isMinor && (metre == nil || library.extracts[index].metre == metre) && (swing == nil || library.extracts[index].swing == swing) && inPlace.map { library.staysInPlace(index, $0) } != false
        }), !all.isEmpty else { return nil }
        for wider in stride(from: 0, through: search == .new || search == .old ? slack : 10, by: 0.25) {
            let near = all.filter {
                let own = self.level($0, sharps: key.sharps)
                guard own >= level.lowerBound - wider, own <= level.upperBound + wider else { return false }
                return (search == .any || library.extracts[$0].work != last && !popped.contains($0) && (search != .new || !seen.contains(library.id($0)))) && (!isCut || fits($0, key: key, hand: hand))
            }
            let own = favoured == 0 || Bool.random() ? [] : near.filter { library.extracts[$0].marks & favoured != 0 }
            if let index = own.randomElement() ?? near.randomElement() {
                last = library.extracts[index].work
                popped.insert(index)
                return index
            }
        }
        return nil
    }
}

// MARK: - Transposition

extension Transposing.Kind {
    /// The public repository has no music but the tunes that the app makes.
    static let there = allCases.filter { $0 == .five || ([.leads, .chords].contains($0) ? LeadBook.isThere : Library.isThere) }
}

extension Transposing.Step {
    /// Whether an extract is of this kind; whether a hand has one note at a time, and under five fingers, only its notes tell.
    func takes(_ index: Int, of library: Library) -> Bool {
        let extract = library.extracts[index]
        guard extract.layout == .two, levels.contains(library.level(index, sharps: 0)), hasAccidentals.map({ $0 == (extract.marks & Self.accidentals != 0) }) != false else { return false }
        let style = library.work(index).style, isHymn = style == "Hymns" || style == Library.fourParts, isSong = library.work(index).kind == "Accompaniment"
        switch kind {
        case .five, .all: return true
        case .line, .lines, .parts: return extract.marks & Self.chords == 0
        case .tunes: return extract.marks & Self.chords != 0 && !isHymn && !isSong
        case .hymns: return isHymn
        case .songs: return isSong
        case .leads, .chords: return false
        }
    }
    private static let accidentals = Library.bits(["accidentals"]), chords = Library.bits(["chords", "octaves", "two parts in one hand"])
}

extension Transposing {
    /// The steps of the automatic mode.
    var items: [String] { Self.steps.enumerated().filter { Kind.there.contains($1.kind) && !moves($1, isLimited: chosen).isEmpty }.map { "\($1.kind.rawValue):\($0 + 1)" } }

    /// The music chosen by hand that has a key and a distance.
    var list: [String] { Kind.there.filter { kind in step("\(kind.rawValue):0").map { !moves($0, isLimited: true).isEmpty } == true }.map { "\($0.rawValue):0" } }
}
