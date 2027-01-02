import Foundation
import Observation
import os

/// A passage of a piece that is practised in every key.
struct Excerpt: Codable, Equatable, Identifiable {
    var id: String
    /// Bars of the piece, from 0; `after`: also the first beat after them.
    var bars: Range<Int>, after = true
    /// It comes in the training.
    var isOn = true
    /// The upper line in both hands, so many octaves apart; as written without it.
    var apart: Int?
    /// Where the bars have a name of their own.
    var name: String?
    var number: Int? { Int(id.split(separator: "/").last ?? "") }
}

/// A piece, or a passage by itself: read from a file or a picture, or written by hand.
struct Work: Codable, Equatable, Identifiable {
    enum Source: String, Codable { case file, picture, hand, own }
    /// One time through a bar: the share that was right, and whether it went much slower than the rest.
    /// `day`: since 2026; the ones from before it was kept have none. `isWrong`: a note was missed or wrong, or another key was pressed; the same.
    struct Play: Codable, Equatable { var share: Double, isSlow = false, day: Int? = nil, isWrong: Bool? = nil }

    var id: String
    var sheet: Sheet
    var source: Source
    var added = Date()
    var excerpts: [Excerpt] = []
    /// Of each bar, the last ones at the end.
    var plays: [Int: [Play]] = [:]
    /// The highest number that a passage of it ever had: none has it again, or it would take over the progress of one that is gone.
    var made: Int?
    /// How it was read the first times, and what is chosen on the way to learning it (Learning.swift).
    var way: Way?
    /// The number of the photo that it was read from, as the log and the kept pictures have it.
    var photo: Int?
    /// Where the page asks for swing was read; nothing in pieces from before the app did so.
    var readsSwing: Bool?
    /// What the score says of swing, by bar, while the user has it the other way.
    var scoreSwing: [Int: Int]?

    var isSwung: Bool { sheet.bars.contains { $0.swing ?? 0 > 0 } }
    /// Two eighths are a beat somewhere in it.
    var canSwing: Bool { sheet.bars.contains { $0.time.map { $0.unit < 8 } ?? false } }
    /// All of it swung, or all even; the next time as the score has it.
    mutating func turnSwing() {
        let old = scoreSwing, isOn = isSwung
        scoreSwing = old == nil ? Dictionary(uniqueKeysWithValues: sheet.bars.indices.compactMap { bar in sheet.bars[bar].swing.map { (bar, $0) } }) : nil
        for bar in sheet.bars.indices { sheet.bars[bar].swing = old?[bar] }
        if old == nil, !isOn { sheet.bars[0].swing = 8 }
    }
    /// Whether it is as the app reads a file now. Nothing in pieces from before it told silence from rounding, no once they are mended, yes when their file was looked at, too.
    var isMended: Bool? = true
    /// Whether the pedal lines of its file are drawn as lines; nothing in pieces from before the app told them from Ped. and the star.
    var hasPedalLines: Bool? = true
    /// The number of the app's corrections by which its photo was read, or read again (ScanKept.swift); nothing where that is still to be done.
    var corrected: Int?
    /// Made in Technique from a few bars: no piece, and in no list of them (FewBars.swift).
    var isExercise: Bool?
    /// Opened from the history (HistoryMusic.swift): it stands there, and in no list of pieces as long as no passage of it is practised.
    var isPast: Bool?
    var isAside: Bool { isPast == true && excerpts.isEmpty }

    var title: String { sheet.title.isEmpty ? "Without a name" : sheet.title }

    /// The hands that have notes in these bars.
    func staves(_ bars: Range<Int>) -> Set<Int> {
        Set(sheet.bars[bars].flatMap { bar in bar.voices.flatMap { voice in voice.events.flatMap { $0.pitches.map { $0.isAcross ? 1 - voice.staff : voice.staff } } } })
    }

    /// Bars that are counted from the first one of an exercise; those of a piece are named by its sheet.
    static func name(_ bars: Range<Int>) -> String { bars.count == 1 ? "bar \(bars.lowerBound + 1)" : "bars \(bars.lowerBound + 1) to \(bars.upperBound)" }
    func name(_ excerpt: Excerpt) -> String {
        if let name = excerpt.name { return "\(title), \(name)" }
        return (excerpt.bars == 0..<sheet.bars.count ? title : "\(title), \(sheet.name(excerpt.bars))") + (excerpt.apart.map { ", both hands \($0 == 1 ? "one octave" : "two octaves") apart" } ?? "")
    }

    /// Another version of the same sheet. What was practised moves along with its bars: a bar that stayed as it is finds its place again, and
    /// changed ones between two such bars follow in their order. `keeping`: bars, by their old numbers, that the app itself read otherwise.
    mutating func take(_ new: Sheet, keeping: Set<Int> = []) {
        // Without the slurs, which get new numbers when one bar comes or goes.
        let old = sheet.bars, place = Self.places(from: sheet.unslurred, to: new.unslurred)
        // What was played in a bar counts for its notes: with other ones it begins anew, if the user changed them.
        plays = Dictionary(uniqueKeysWithValues: plays.compactMap { bar, own in place.indices.contains(bar) ? place[bar].flatMap { new.bars[$0].notes == old[bar].notes || keeping.contains(bar) ? ($0, own) : nil } : nil })
        excerpts = excerpts.compactMap { excerpt in
            let own = excerpt.bars.clamped(to: 0..<old.count).compactMap { place[$0] }
            guard let first = own.first, let last = own.last else { return nil }
            var excerpt = excerpt
            // An exercise is all of its bars, those that were added as well.
            excerpt.bars = isExercise == true && excerpt.bars == 0..<old.count ? 0..<new.bars.count : first..<last + 1
            return excerpt
        }
        scoreSwing = scoreSwing.map { own in Dictionary(own.compactMap { bar, unit in place.indices.contains(bar) ? place[bar].map { ($0, unit) } : nil }) { first, _ in first } }
        sheet = new
    }

    /// Where each bar is in another version, nothing where it is gone.
    static func places(from old: [Sheet.Bar], to new: [Sheet.Bar]) -> [Int?] {
        var gone: Set<Int> = [], added: Set<Int> = []
        for step in new.difference(from: old) { switch step { case .remove(let at, _, _): gone.insert(at); case .insert(let at, _, _): added.insert(at) } }
        var place = [Int?](repeating: nil, count: old.count), from = 0, to = 0
        for (a, b) in zip(old.indices.filter { !gone.contains($0) }, new.indices.filter { !added.contains($0) }) + [(old.count, new.count)] {
            // Where bars went, the first ones did.
            let less = max(0, (a - from) - (b - to))
            for (one, other) in zip(from + less..<a, to..<b) { place[one] = other }
            if a < old.count { place[a] = b }
            (from, to) = (a + 1, b + 1)
        }
        return place
    }

    /// Whether these bars, or their upper line in both hands so many octaves apart, lie on the keyboard.
    func fits(_ bars: Range<Int>, _ apart: Int?) -> Bool {
        let own = apart.map { sheet.excerpt(bars).doubled($0) } ?? sheet.excerpt(bars)
        return own.range.map { own.fits(own.sharps(at: 0), $0) } ?? false
    }

    /// Where it goes wrong again and again: in two of the last three times a tenth or more of the bar, or hesitation.
    func isWeak(_ bar: Int) -> Bool { (plays[bar] ?? []).suffix(3).filter { $0.share < 0.9 || $0.isSlow }.count > 1 }
    /// Those bars, up to four neighbours together.
    var weak: [Range<Int>] {
        sheet.bars.indices.filter(isWeak).reduce(into: [Range<Int>]()) { all, bar in
            if let last = all.last, last.upperBound == bar, last.count < 4 { all[all.count - 1] = last.lowerBound..<bar + 1 } else { all.append(bar..<bar + 1) }
        }
    }
}

/// The pieces on the iPad, one file each, and the passages made from them.
@MainActor @Observable
final class Pieces {
    /// The checks set another folder.
    static var shared = Pieces()

    private(set) var all: [Work] = []
    @ObservationIgnored private let folder: URL
    @ObservationIgnored private let queue = DispatchQueue(label: "pieces")

    /// Ready scores in the app's private files: each with its title, unpacked when it is opened.
    struct Shelf: Identifiable {
        struct Entry: Decodable, Identifiable {
            let id: String, title: String, composer: String, offset: Int, length: Int, source: String?
            /// The heading above it; without one it stands under its composer.
            let group: String?
            /// All of it is one exercise: it is practised in every key as soon as it is opened.
            let whole: Bool?
            var heading: String { group ?? composer }
        }
        /// The file's name.
        let id: String
        let title: String, entries: [Entry]
        fileprivate let file: Data

        init?(_ id: String, _ title: String, _ url: URL? = nil) {
            guard let url = url ?? Bundle.main.url(forResource: id, withExtension: "pieces") else {
                log.notice("no shelf \(id, privacy: .public) in this copy of the app")
                return nil
            }
            guard let file = try? Data(contentsOf: url, options: .mappedIfSafe), file.prefix(4) == Data("PCS1".utf8) else {
                log.error("shelf \(id, privacy: .public) not read")
                return nil
            }
            let length = Int(UInt32(littleEndian: file.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self) }))
            guard let entries = try? JSONDecoder().decode([Entry].self, from: file[8..<8 + length]) else {
                log.error("shelf \(id, privacy: .public): its list of \(length) bytes not read")
                return nil
            }
            (self.id, self.title, self.entries, self.file) = (id, title, entries, file)
        }

        func text(_ entry: Entry) throws -> Data { try (Data(file[entry.offset..<entry.offset + entry.length]) as NSData).decompressed(using: .lzma) as Data }

        /// The composers or other headings as they stand in the file, each once.
        var headings: [String] { entries.reduce(into: []) { if $0.last != $1.heading, !$0.contains($1.heading) { $0.append($1.heading) } } }
    }
    @ObservationIgnored lazy var shelves = [Shelf("Own", "My scores"), Shelf("Studies", "Studies"), Shelf("Chorales", "Hymns and chorales")].compactMap { $0 }
    /// The scores of the pieces on the page Repertoire, by their number there.
    @ObservationIgnored lazy var scores = Shelf("Repertoire", "Repertoire")

    /// `shelves`: others than those that lie in the app.
    init(_ folder: URL = .applicationSupportDirectory.appending(path: "pieces"), shelves: [Shelf]? = nil) {
        self.folder = folder
        if let shelves { self.shelves = shelves }
        for file in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where file.pathExtension == "json" {
            do {
                var piece = try JSONDecoder().decode(Work.self, from: Data(contentsOf: file))
                if piece.isMended == nil {
                    piece.sheet.mend()
                    piece.isMended = false
                }
                // One that was saved before the hairpins of both hands were told apart.
                piece.sheet.numberHairpins()
                all.append(piece)
            } catch {
                log.error("piece not read: \(file.lastPathComponent, privacy: .public) \(error, privacy: .public)")
                Kept.miss("one of your pieces", "Its file is kept.")
            }
        }
        all.sort { $0.added > $1.added }
        for piece in all where piece.source == .own && piece.readsSwing == nil { findSwing(piece) }
    }

    /// A ready score that was opened before the app read where the page asks for swing: it takes that from the file, if its bars are still the same.
    private func findSwing(_ piece: Work) {
        var piece = piece
        for shelf in shelves { if let entry = shelf.entries.first(where: { shelf.id.lowercased() + "-" + $0.id == piece.id }), let text = try? shelf.text(entry),
            ["swing", "Swing", "SWING", "Swung", "SWUNG", "swung", "huffle", "HUFFLE"].contains(where: { text.range(of: Data($0.utf8)) != nil }), let sheet = try? Sheet(file: text), sheet.bars.count == piece.sheet.bars.count {
            for bar in sheet.bars.indices { piece.sheet.bars[bar].swing = sheet.bars[bar].swing }
        } }
        piece.readsSwing = true
        save(piece)
    }

    subscript(_ id: String) -> Work? { all.first { $0.id == id } }

    /// The pieces, and what was made in Technique.
    var listed: [Work] { all.filter { $0.isExercise != true && !$0.isAside } }
    /// What was opened from the history to be practised again: under a heading of its own.
    var aside: [Work] { all.filter(\.isAside) }
    var exercises: [Work] { all.filter { $0.isExercise == true } }
    /// Of a piece, a passage or an item: "3f2a91bc", "3f2a91bc/1", "3f2a91bc/1:7".
    func isExercise(_ part: String) -> Bool { let id = part.prefix { $0 != "/" }; return all.contains { $0.isExercise == true && $0.id == id } }

    /// Bars that the user chose or made, not those that went wrong and that the app made an exercise of (Stumbles.swift): these are the first passage, without a name,
    /// of music that came from no shelf and from no file.
    func isOwn(_ part: String) -> Bool {
        guard let work = self[String(part.prefix { $0 != "/" })] else { return false }
        guard work.isExercise != true, work.source == .own, !work.id.contains("-") else { return true }
        return work.excerpts.first { $0.id == part }.map { $0.number != 1 || $0.name != nil } ?? false
    }
    /// The day on which its music was added, as `Date.days` counts them.
    func added(_ part: String) -> Int? { self[String(part.prefix { $0 != "/" })]?.added.day(since: 2026) }

    nonisolated static func newID() -> String { String(format: "%08x", UInt32.random(in: 0...(.max))) }

    func save(_ piece: Work) {
        var piece = piece
        piece.made = (piece.excerpts + (self[piece.id]?.excerpts ?? [])).compactMap(\.number).max().map { max($0, piece.made ?? 0) } ?? piece.made
        if let index = all.firstIndex(where: { $0.id == piece.id }) { all[index] = piece } else { all.insert(piece, at: 0) }
        queue.async { [folder] in
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try JSONEncoder().encode(piece).write(to: folder.appending(path: piece.id + ".json"), options: .atomic)
            } catch { log.error("piece not written: \(error, privacy: .public)") }
        }
    }

    func delete(_ id: String) {
        all.removeAll { $0.id == id }
        queue.async { [folder] in
            for name in [id + ".json", id + ".jpg", id + ".musicxml", id + ".fingers", id + ".read"] { try? FileManager.default.removeItem(at: folder.appending(path: name)) }
        }
    }

    /// The piece that is open in the note editor.
    @ObservationIgnored var edited: String?

    /// Waits until all is on the disk.
    func flush() { queue.sync {} }

    /// The picture that a piece was read from.
    func picture(_ id: String) -> URL { folder.appending(path: id + ".jpg") }
    func save(picture: Data, of id: String) {
        queue.async { [folder] in
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try picture.write(to: folder.appending(path: id + ".jpg"), options: .atomic)
            } catch { log.error("picture not written: \(error, privacy: .public)") }
        }
    }

    /// What is kept beside a piece: the file that it was read from ("musicxml"), the user's own fingerings ("fingers"), what the reader wrote of its picture ("read").
    func kept(_ id: String, _ kind: String) -> Data? {
        flush()
        return try? Data(contentsOf: folder.appending(path: id + "." + kind))
    }
    func keep(_ data: Data, _ kind: String, of id: String) { keep(kind, of: id) { data } }
    /// Made beside the pages, as it takes a moment to pack.
    func keep(_ reading: ScanKept, of id: String) { keep("read", of: id) { try reading.packed() } }
    private func keep(_ kind: String, of id: String, _ data: @escaping @Sendable () throws -> Data) {
        queue.async { [folder] in
            do {
                let data = try data()
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try data.write(to: folder.appending(path: id + "." + kind), options: .atomic)
            } catch { log.error("\(kind, privacy: .public) not written: \(error, privacy: .public)") }
        }
    }

    /// The score that the app holds of a piece of the list: one of the list, or one of the user's own.
    func score(of work: ListedPiece) -> (entry: Shelf.Entry, shelf: Shelf)? {
        if let scores, let entry = scores.entries.first(where: { $0.id == work.id }) { return (entry, scores) }
        guard let mine = work.mine, let shelf = shelves.first(where: { $0.id == "Own" }) else { return nil }
        return shelf.entries.first { $0.id == mine }.map { ($0, shelf) }
    }

    /// The file of a ready score.
    func file(_ entry: Shelf.Entry, of shelf: Shelf) throws -> Data { try shelf.text(entry) }

    /// A ready score as a piece; the same one again if it was opened before.
    func open(_ entry: Shelf.Entry, of shelf: Shelf) throws -> Work {
        let id = shelf.id.lowercased() + "-" + entry.id
        if let piece = self[id] { return piece }
        let text = try file(entry, of: shelf)
        var sheet = try Sheet(file: text)
        (sheet.title, sheet.composer) = (entry.title, entry.composer)
        var piece = Work(id: id, sheet: sheet, source: .own)
        piece.readsSwing = true
        if entry.whole == true { piece.excerpts = [Excerpt(id: id + "/1", bars: sheet.bars.indices, after: false)] }
        save(piece)
        keep(text, "musicxml", of: id)
        return piece
    }

    /// The file of a ready score by the id of its piece, "repertoire-bach-bwv846".
    private func text(of id: String) -> Data? {
        let parts = id.split(separator: "-", maxSplits: 1)
        guard parts.count == 2, let shelf = (shelves + [scores].compactMap { $0 }).first(where: { $0.id.lowercased() == parts[0] }), let entry = shelf.entries.first(where: { $0.id == parts[1] }) else { return nil }
        return try? shelf.text(entry)
    }

    /// Ready scores that this version of the app has right: what was opened of them before takes the mended notes, where the user changed nothing in it and its bars are the same ones. `text`: the checks give files of their own.
    func renew(_ text: ((String) -> Data?)? = nil) {
        for var piece in all where piece.source == .own {
            guard let old = kept(piece.id, "musicxml"), let own = (text ?? self.text)(piece.id), own != old, var was = try? Sheet(file: old), var new = try? Sheet(file: own) else { continue }
            for bar in was.bars.indices where bar < piece.sheet.bars.count { was.bars[bar].swing = piece.sheet.bars[bar].swing }
            let isSame = was.cleared.bars == piece.sheet.cleared.bars
            guard isSame, new.bars.count == was.bars.count else {
                log.notice("ready score \(piece.id, privacy: .public) stays as it was opened: \(isSame ? "its bars are other ones" : "changed since")")
                continue
            }
            // Swing that the user turned stays turned.
            if piece.scoreSwing != nil {
                piece.scoreSwing = Dictionary(uniqueKeysWithValues: new.bars.indices.compactMap { bar in new.bars[bar].swing.map { (bar, $0) } })
                for bar in was.bars.indices { new.bars[bar].swing = was.bars[bar].swing }
            }
            (new.title, new.composer) = (piece.sheet.title, piece.sheet.composer)
            piece.sheet = new
            save(piece)
            keep(own, "musicxml", of: piece.id)
            log.notice("ready score \(piece.id, privacy: .public) taken anew")
        }
    }

    // MARK: What is practised

    /// A passage in a key, in its own one from memory ("heart"), or in its piece ("in"), as the course names it: "3f2a91bc/1:7".
    func find(_ item: String) -> (piece: Work, excerpt: Excerpt, key: MusicKey?)? {
        let parts = item.split(separator: ":")
        guard parts.count == 2, let slash = parts[0].lastIndex(of: "/"), let piece = self[String(parts[0][..<slash])],
              let excerpt = piece.excerpts.first(where: { $0.id == parts[0] }) else { return nil }
        return (piece, excerpt, parts[1] == "heart" ? piece.sheet.key(at: excerpt.bars.lowerBound) : Int(parts[1]).map(MusicKey.init))
    }

    /// The passages in the order in which they come in: each in its own key, then in its neighbours by the circle of fifths, all 15
    /// signatures; at last within its piece. From memory it comes once it is known in its own key (Course.swift).
    var items: [String] { items(on: .whole) }
    /// Those that lie on the keys that there are.
    func items(on room: Room) -> [String] {
        var out: [(place: Int, item: String)] = []
        for piece in all.reversed() { for excerpt in piece.excerpts where excerpt.isOn { out += items(of: excerpt, piece, on: room).enumerated().map { ($0.offset, $0.element) } } }
        return out.enumerated().sorted { ($0.element.place, $0.offset) < ($1.element.place, $1.offset) }.map(\.element.item)
    }

    /// The exercises of Technique for what is hard in the passages that are practised and not done yet.
    var wanted: [String] {
        all.flatMap { piece in
            piece.excerpts.filter { $0.isOn && Speeds.shared.records[$0.id]?.isDone != true }.flatMap { piece.sheet.finds($0.bars) }.compactMap { find in find.form.flatMap { form in find.material.map { "\($0):\(form.short)" } } }
        }
    }

    /// The same of one passage.
    func items(of excerpt: Excerpt, _ piece: Work, on room: Room = .whole) -> [String] {
        let own = piece.sheet.sharps(at: excerpt.bars.lowerBound), mode = piece.sheet.isMinor ? 22 : 7
        var sheet = piece.sheet.excerpt(excerpt.bars, after: excerpt.after)
        if let apart = excerpt.apart { sheet = sheet.doubled(apart) }
        // A key in which a part of it would lie beside the keyboard is left out.
        guard let range = sheet.range, sheet.fits(own, range) else { return [] }
        let keys = (-7...7).filter { sheet.fits($0, range, room) }.sorted { (abs($0 - own), -$0) < (abs($1 - own), -$1) }
        let all = keys.map { "\(excerpt.id):\(mode + $0)" }
        // On fewer keys it waits where its own key does not lie on them.
        guard keys.first == own || room.isWhole else { return [] }
        return [all[0], "\(excerpt.id):heart"] + all.dropFirst() + (excerpt.bars.count < piece.sheet.bars.count && excerpt.apart == nil ? ["\(excerpt.id):in"] : [])
    }

    /// The passage ready to be engraved: in its key, or with two bars before and after it.
    func sheet(_ item: String, rhythm: Sheet.Rhythm? = nil) throws -> Sheet {
        guard let (piece, excerpt, key) = find(item) else { throw Sheet.Unfit("no such passage") }
        guard let key else {
            return piece.sheet.excerpt(max(0, excerpt.bars.lowerBound - 2)..<min(piece.sheet.bars.count, excerpt.bars.upperBound + 2))
        }
        var sheet = piece.sheet.excerpt(excerpt.bars, after: excerpt.after)
        if let apart = excerpt.apart { sheet = sheet.doubled(apart) }
        guard let range = sheet.range, sheet.fits(key.sharps, range) else { throw Sheet.Unfit("off the keyboard") }
        if let rhythm { sheet.play(rhythm) }
        return try sheet.transposed(to: key.sharps)
    }

    func name(_ item: String) -> String? {
        find(item).map { piece, excerpt, key in piece.name(excerpt) + (item.hasSuffix(":heart") ? " by heart" : key.map { " in \($0.name)" } ?? " within the piece") }
    }

    @discardableResult func add(_ bars: Range<Int>, of id: String, apart: Int? = nil) -> Excerpt? {
        guard var piece = self[id] else { return nil }
        if let same = piece.excerpts.firstIndex(where: { $0.bars == bars && $0.apart == apart }) {
            piece.excerpts[same].isOn = true
            save(piece)
            return piece.excerpts[same]
        }
        let number = max(piece.excerpts.compactMap(\.number).max() ?? 0, piece.made ?? 0) + 1
        let excerpt = Excerpt(id: "\(id)/\(number)", bars: bars, apart: apart)
        piece.excerpts.append(excerpt)
        save(piece)
        return excerpt
    }

    /// The tempo of each bar, from the first one on, when a piece was last played freely.
    @ObservationIgnored var freely: (id: String, first: Int, tempos: [Double?])?
    /// Where "Too easy" and "Too hard" led on the page of a step of "Learn it step by step", with each bar's results before that; no step: one hand alone.
    @ObservationIgnored var stepped: (stage: PieceTurns.Kind?, before: [Int: [Work.Play]])?

    /// How each bar went; the last forty times are kept.
    func played(_ id: String, _ plays: [Int: Work.Play]) {
        guard var piece = self[id], !plays.isEmpty else { return }
        let day = Date.days(since: 2026)
        for (bar, play) in plays { piece.plays[bar] = ((piece.plays[bar] ?? []) + [Work.Play(share: play.share, isSlow: play.isSlow, day: day, isWrong: play.isWrong)]).suffix(40) }
        save(piece)
    }
}

extension Sheet {
    /// The upper line alone, in both hands, so many octaves apart: that of the right hand, of the left one in a bar where the right one rests.
    func doubled(_ octaves: Int) -> Sheet {
        var out = self
        let clefs = [clef(0, at: 0), clef(1, at: 0)]
        for index in bars.indices {
            func line(_ staff: Int) -> Voice? { bars[index].voices.first { $0.staff == staff && $0.events.contains { !$0.pitches.isEmpty } } }
            var right = line(0) ?? line(1) ?? Voice(staff: 0, events: [Event(length: Length(type: 0))])
            let isLow = line(0) == nil && line(1) != nil
            right.staff = 0
            for event in right.events.indices {
                right.events[event].pitches = right.events[event].pitches.max { $0.key < $1.key }.map { note in
                    var own = note
                    own.isAcross = false
                    // What was the left hand's goes up to the right one's place.
                    if isLow { own.step += 7 * octaves }
                    return [own]
                } ?? []
            }
            var left = right
            left.staff = 1
            for event in left.events.indices { left.events[event].slurs = left.events[event].slurs?.map { SlurEnd(id: $0.id + 1_000_000, begins: $0.begins) } }
            for event in left.events.indices { for note in left.events[event].pitches.indices { left.events[event].pitches[note].step -= 7 * octaves } }
            out.bars[index].voices = [right, left]
            (out.bars[index].clefs, out.bars[index].octaves) = ([], nil)
        }
        // A tie holds only where the line goes on with the same note.
        for staff in 0...1 {
            let places = out.bars.indices.flatMap { bar in out.bars[bar].voices[staff].events.indices.map { (bar, $0) } }
            for (index, (bar, event)) in places.enumerated() where out.bars[bar].voices[staff].events[event].pitches.first?.isTied == true {
                let next = index + 1 < places.count ? out.bars[places[index + 1].0].voices[staff].events[places[index + 1].1].pitches.first : nil
                if next?.key != out.bars[bar].voices[staff].events[event].pitches[0].key { out.bars[bar].voices[staff].events[event].pitches[0].isTied = false }
            }
        }
        // One clef for each hand, by where most of its notes stand.
        for staff in 0...1 {
            let steps = out.bars.flatMap { $0.voices[staff].events.flatMap(\.pitches) }.map(\.step).sorted()
            guard !steps.isEmpty else { out.bars[0].clefs.append(clefs[staff]); continue }
            var own = steps[steps.count / 2] >= 28 ? Clef.treble : Clef.bass
            own.staff = staff
            out.bars[0].clefs.append(own)
        }
        return out
    }

    /// Another rhythm for notes of equal length, to get a run even.
    enum Rhythm: String, Codable, CaseIterable { case long = "Long, short", short = "Short, long", staccato = "Staccato" }

    mutating func play(_ rhythm: Rhythm) {
        for bar in bars.indices {
            for voice in bars[bar].voices.indices {
                var events = bars[bar].voices[voice].events
                let starts = Self.starts(events, bar: ticks(of: bar))
                if rhythm == .staccato {
                    for i in events.indices where !events[i].pitches.isEmpty && !events[i].isGrace {
                        events[i].marks.insert("staccato")
                        (events[i].slurBegins, events[i].slurEnds, events[i].slurs) = (0, 0, nil)
                    }
                } else {
                    var i = 0
                    while i + 1 < events.count {
                        let (a, b) = (events[i], events[i + 1]), long = Int(a.length.plain)
                        if a.length == b.length, a.length.type >= 8, a.length.type <= 32, a.length.dots == 0, !a.length.isTuplet, a.gap == nil, b.gap == nil, !a.isGrace, !b.isGrace,
                           !a.pitches.isEmpty, !b.pitches.isEmpty, starts[i] % (2 * long) == 0 {
                            events[i + (rhythm == .long ? 0 : 1)].length.dots = 1
                            events[i + (rhythm == .long ? 1 : 0)].length.type *= 2
                            i += 2
                        } else { i += 1 }
                    }
                }
                bars[bar].voices[voice].events = events
            }
        }
    }
}

extension OwnChords {
    /// The piece, with a passage for each position.
    @MainActor func work(every: Bool) -> Work {
        let id = Pieces.newID(), sheet = sheet(every: every), bars = (chords.count + 1) / 2
        let names = ["as played", "1st position on", "2nd position on", "3rd position on", "4th position on"]
        return Work(id: id, sheet: sheet, source: .own, excerpts: (0..<sheet.bars.count / bars).map { Excerpt(id: "\(id)/\($0 + 1)", bars: $0 * bars..<($0 + 1) * bars, after: false, name: names[min($0, 4)]) })
    }
}

/// The ready scores for questions on passages of them: "Repertoire/mozart-k280-m1", whatever stands behind a #.
enum ReadyScores {
    private static let all: [String: (shelf: Pieces.Shelf, entry: Pieces.Shelf.Entry)] = {
        let rows = ["Repertoire", "Own", "Studies"].compactMap { Pieces.Shelf($0, $0) }.flatMap { shelf in shelf.entries.map { (shelf.id + "/" + $0.id, (shelf: shelf, entry: $0)) } }
        return Dictionary(rows) { first, _ in first }
    }()
    /// The last one, which often is asked about again.
    private static let last = OSAllocatedUnfairLock<(id: String, sheet: Sheet)?>(initialState: nil)

    private static func name(_ id: String) -> String { String(id.prefix { $0 != "#" }) }
    static func isThere(_ id: String) -> Bool { id.contains("#") && all[name(id)] != nil }
    static func title(_ id: String) -> String? { all[name(id)].map { $0.entry.composer.isEmpty ? $0.entry.title : "\($0.entry.title), \($0.entry.composer)" } }

    static func sheet(_ id: String) -> Sheet? {
        let name = name(id)
        if let last = last.withLock({ $0 }), last.id == name { return last.sheet }
        guard let (shelf, entry) = all[name] else { return nil }
        do {
            let sheet = try Sheet(file: shelf.text(entry))
            last.withLock { $0 = (name, sheet) }
            return sheet
        } catch {
            log.error("score \(name, privacy: .public) not read: \(error, privacy: .public)")
            return nil
        }
    }
}
