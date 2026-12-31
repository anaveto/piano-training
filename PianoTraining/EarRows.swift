import Foundation

/// A question of Ear: notes one after the other, several at once, in one hand or in both.
struct EarRow {
    /// Of the automatic mode: "60", "x3" three notes in a row, "p:third:2" two pairs a third wide, "m:chord:3" three moments of notes and chords in one hand,
    /// "b:12:3" three moments with a note in one hand and two in the other, "r:4" four bars of a piece.
    var item = ""
    /// What sounds one after the other, the lowest note of each moment first.
    var moments: [[Written]] = []
    var isNew = false
    /// The lowest note of the first moment stands there from the beginning; the question sounds twice.
    var isGiven = false, isTwice = false
    /// Bars of a piece in their own time, in seconds; where it is from.
    var sounds: [Sheet.Sounding] = [], title: String?

    init(_ moments: [[Written]], item: String = "", title: String? = nil) { (self.moments, self.item, self.title) = (moments, item, title) }
    init(_ keys: [Int], item: String = "", title: String? = nil, isNew: Bool = false) {
        self.init(keys.map { [Written(key: $0)] }, item: item, title: title)
        self.isNew = isNew
    }

    var notes: [Int] { moments.joined().map(\.key) }
    var isLine: Bool { moments.allSatisfy { $0.count == 1 } }
    /// Of bars of a piece it is enough to play most.
    var isPiece: Bool { item.hasPrefix("r:") }
    static let enough = 0.85

    // MARK: What was played

    /// `up`: how many keys had come down when this one went up; nothing while it is down. `on`: when it came down.
    struct Stroke { let key: Int; var up: Int?; var on = 0.0 }
    /// `hits`: which of the notes came; `fits`: which of the keys belong there. `isShifted`: all did, in another octave. `isApart`: all did, but what sounds together was not down together.
    struct Verdict { var isRight = false, share = 0.0, hits: [Bool] = [], fits: [Bool] = [], isShifted = false, isApart = false }

    /// Compares the keys in their order with the moments; inside of a moment the order is free, but the first key stays down until the last one comes.
    func judge(_ strokes: [Stroke]) -> Verdict {
        let asked = moments.map { $0.map(\.key) }, played = strokes.map(\.key), count = notes.count
        // The best that the first moments and the first keys give; `from`: where the keys of the last of these moments begin, nothing where a key belongs to none.
        var best = Array(repeating: Array(repeating: 0, count: played.count + 1), count: asked.count + 1), from = best.map { $0.map { _ in Int?.none } }
        for (index, moment) in asked.enumerated() {
            for end in 0...played.count {
                if end > 0 { best[index + 1][end] = best[index + 1][end - 1] }
                for begin in max(0, end - moment.count - 2)...end {
                    let hits = best[index][begin] + Set(moment).intersection(played[begin..<end]).count
                    if hits > best[index + 1][end] { (best[index + 1][end], from[index + 1][end]) = (hits, begin) }
                }
            }
        }
        var hits: [[Bool]] = [], fits = played.map { _ in false }, end = played.count, isTogether = true
        for (index, moment) in asked.enumerated().reversed() {
            while end > 0, from[index + 1][end] == nil { end -= 1 }
            let begin = from[index + 1][end] ?? end
            hits.insert(moment.map { played[begin..<end].contains($0) }, at: 0)
            for key in Set(moment) { if let index = played[begin..<end].firstIndex(of: key) { fits[index] = true } }
            if moment.count > 1, strokes[begin..<end].contains(where: { $0.up ?? end < end }) { isTogether = false }
            end = begin
        }
        var out = Verdict(hits: Array(hits.joined()), fits: fits)
        out.share = 2 * Double(out.hits.filter { $0 }.count) / Double(max(1, count + played.count))
        let isWhole = out.share == 1
        out.isRight = isPiece ? out.share >= Self.enough : isWhole && isTogether
        out.isApart = isWhole && !out.isRight
        if !isWhole, played.count == count {
            var at = 0
            out.isShifted = true
            for moment in asked {
                if Set(played[at..<at + moment.count].map { $0 % 12 }) != Set(moment.map { $0 % 12 }) { out.isShifted = false }
                at += moment.count
            }
        }
        return out
    }

    /// The keys as they were struck: in a row each by itself, else together what came within a quarter of a second.
    func gathered(_ strokes: [Stroke]) -> [[Int]] {
        var out: [[Int]] = []
        for (index, stroke) in strokes.enumerated() {
            if !isLine, index > 0, stroke.on - strokes[index - 1].on < 0.25 { out[out.count - 1].append(stroke.key) } else { out.append([stroke.key]) }
        }
        return out
    }

    /// The played moments beside those that were asked for. In a row they stand one beside the other, and a note too many or too few does not make all after it wrong;
    /// else what was asked for comes after all that was played.
    func pairs(_ groups: [[Int]], _ judged: Verdict) -> [PlayedAnswer.Pair] {
        var from = 0
        let wrong = groups.map { keys in
            defer { from += keys.count }
            return Set(keys.enumerated().filter { !judged.fits[from + $0.offset] }.map(\.element))
        }
        if isLine { return PlayedAnswer.lineUp(groups.map { $0[0] }, moments.count) { groups[$0][0] == moments[$1][0].key }.pairs.filter { !judged.isRight || $0.played != nil } }
        let all: [PlayedAnswer.Pair] = groups.indices.map { ($0, nil, wrong[$0].isEmpty ? nil : wrong[$0]) }
        return judged.isRight ? all : all + moments.indices.map { (nil, $0, []) }
    }

    /// What an answer says of each note; the one that stood there says nothing.
    func tally(_ played: [Int], _ judged: Verdict?, _ hits: [Bool]? = nil) -> [(String, Bool)] {
        guard let judged else { return notes.map { ("\($0)", false) } }
        let own = zip(notes, hits ?? (isLine ? zip(notes, played).map { $0 == $1 } : judged.hits)).map { ("\($0)", $1) }
        return Array(own.dropFirst(isGiven && notes.count > 1 ? 1 : 0))
    }

    /// Which notes were right by the player's own verdict: of a row those in the places that were not marked, of what sounds together those that were not; where
    /// no mark is on one of them, none.
    func hits(_ mine: OwnVerdict.Mine, _ played: [Int]) -> [Bool] {
        let places = mine.marks.compactMap(\.note), wrong = notes.indices.filter { note in places.contains { isLine ? $0 == note : played[$0] == notes[note] } }
        return notes.indices.map { mine.isCorrect || !wrong.isEmpty && !wrong.contains($0) }
    }

    /// What was played, so that of a row each note is as right as `hits` says.
    func told(_ played: [Int], _ hits: [Bool]?) -> [Int] {
        guard isLine, let hits else { return played }
        return zip(zip(notes, played), hits).map { $1 ? $0.0 : $0.1 == $0.0 ? -1 : $0.1 }
    }

    // MARK: The path

    /// What has several notes at once, by the beginning of its items.
    static let together = ["p": "Pairs in a row", "m": "Notes and chords in one hand", "b": "Both hands at once", "r": "Bars of pieces"]
    /// Beside them, by hand: notes one after the other.
    static let single = "x"
    static func isTogether(_ item: String) -> Bool { together[String(item.prefix { $0 != ":" })] != nil }

    /// What has to be firm before it comes in: so many notes, items of Ear, and items of Playing by ear, where such things are learned one by one.
    static func needs(_ item: String) -> (notes: Int, items: [String]) {
        let parts = item.split(separator: ":").map(String.init), count = parts.last.flatMap { Int($0) } ?? 0, chords = ["chord::0", "chord:m:0"], thirds = ["interval:t3", "interval:t4"]
        // One shorter comes before.
        func shorter(_ least: Int, _ first: [String]) -> [String] { count > least ? ["\(parts[0]):\(parts[1]):\(parts[0] == "m" && count == 6 ? 4 : count - 1)"] : first }
        switch parts[0] {
        case "p":
            let rows = ["x\(count)"]
            switch parts[1] {
            case "third": return (12, rows + shorter(2, []) + thirds)
            case "octave": return (19, rows + shorter(2, []) + ["interval:t12"])
            case "sixth": return (12, rows + shorter(2, ["p:third:2"]) + ["interval:t8", "interval:t9"])
            default: return (19, rows + shorter(2, ["p:third:2", "p:octave:2", "p:sixth:2"]) + thirds + ["interval:t5", "interval:t7", "interval:t8", "interval:t9", "interval:t12"])
            }
        case "m": return (12, ["x\(count)"] + shorter(3, parts[1] == "pair" ? ["p:third:2"] : ["m:pair:3"]) + (parts[1] == "pair" ? thirds : chords))
        case "b":
            let before = ["12": ["p:third:2", "m:pair:3"], "13": ["b:12:1", "m:chord:3"], "22": ["b:12:1", "p:mixed:2"], "23": ["b:13:1", "b:22:1"], "33": ["b:23:1"]][parts[1]] ?? []
            return (19, shorter(1, before) + ["voices:1"] + (parts[1].hasSuffix("3") ? chords : thirds))
        case "r": return (24, (count == 1 ? ["b:12:2", "b:13:2", "b:22:1"] : count == 2 ? ["r:1"] : ["r:2"]) + ["voices:1"] + chords)
        // Two notes in a row are no choice as long as there are only two.
        default: return (parts[0].hasPrefix("x") ? 3 : 0, [])
        }
    }

    static func name(_ item: String) -> String {
        if let note = Int(item) { return "\(keyNames[note % 12])\(note / 12 - 1)" }
        let parts = item.split(separator: ":").map(String.init), count = parts.last.flatMap { Int($0) } ?? 0
        switch parts[0] {
        case "p": return "\(count) \(["third": "thirds", "octave": "octaves", "sixth": "sixths"][parts[1]] ?? "pairs") in a row"
        case "m": return "Notes and \(parts[1])s, \(count) in a row"
        case "b": return "Both hands, " + (["12": "a note and a pair", "13": "a note and a chord", "22": "two pairs", "23": "a pair and a chord", "33": "two chords"][parts[1]] ?? "") + (count > 1 ? ", \(count) in a row" : "")
        case "r": return count == 1 ? "A bar of a piece" : "\(count) bars of a piece"
        default: return "\(item.dropFirst()) notes in a row"
        }
    }

    // MARK: Made up

    /// One hand goes on from each to the next without a leap of more than an octave between the notes that are nearest.
    static func isNear(_ moments: [[Int]]) -> Bool {
        zip(moments, moments.dropFirst()).allSatisfy { $1.min()! - $0.max()! <= 12 && $0.min()! - $1.max()! <= 12 }
    }

    /// Two and more notes at once, in a major key whose notes are known. Nothing where these notes do not give it.
    static func made(_ item: String, from pool: [Int]) -> EarRow? {
        let parts = item.split(separator: ":").map(String.init), known = Set(pool)
        guard parts.count == 3, let count = Int(parts[2]), pool.count > 4 else { return nil }
        // The left hand below middle C, or in the lower half.
        let sorted = known.sorted(), split = sorted.filter { $0 < 60 }.count > 4 && sorted.last! > 64 ? 60 : sorted[sorted.count / 2]
        for go in 0..<600 {
            let sharps = Int.random(in: -5...6), tonic = (7 * sharps % 12 + 12) % 12, scale = (12...119).filter { [0, 2, 4, 5, 7, 9, 11].contains(($0 - tonic + 12) % 12) }
            /// So many letters above a note of the scale.
            func above(_ key: Int, _ letters: Int) -> Int { scale[min(scale.count - 1, max(0, scale.firstIndex(of: key)! + letters))] }
            let open = scale.filter(known.contains)
            guard open.count > 4 else { continue }
            // Long rows in a small range: where chance does not find one, only from notes that have what goes with them, and only that.
            func fitting(_ all: [[Int]]) -> [[Int]] { go < 300 ? all : all.filter { $0.allSatisfy(known.contains) } }
            func line(_ count: Int, _ with: (Int) -> [[Int]]) -> [Int] {
                let own = go < 300 ? open : open.filter { !fitting(with($0)).isEmpty }
                return own.isEmpty ? [] : Steps.row(count, from: own)
            }
            /// The triads with this note on top, and the pairs.
            func triads(_ top: Int) -> [[Int]] { [[above(top, -4), above(top, -2), top], [above(top, -5), above(top, -3), top], [above(top, -5), above(top, -2), top]] }
            func pairs(_ top: Int) -> [[Int]] { [-2, -2, -5].map { [above(top, $0), top] } }
            var moments: [[Int]] = []
            switch parts[0] {
            case "p":
                let wide = ["third": [2], "octave": [7], "sixth": [5]][parts[1]]
                func wider(_ low: Int) -> [[Int]] { (wide ?? [7, 2, 4, 5, 3]).map { [low, above(low, $0)] } }
                // At once an octave sounds most often, then thirds, fifths, sixths and fourths.
                moments = line(count, wider).map { low in Steps.draw((wide ?? [7, 2, 4, 5, 3]).filter { !fitting([[low, above(low, $0)]]).isEmpty }) { [7: 32, 2: 29, 4: 12, 5: 13, 3: 8][$0]! }.map { [low, above(low, $0)] } ?? [low] }
                if wide == nil, Set(moments.map { $0[1] - $0[0] }).count < 2 { continue }
            case "m":
                let own = (count == 1 ? ["2"] : count == 2 ? ["21", "12"] : count == 3 ? ["211", "211", "121", "121", "112", "112", "212", "122", "221"] : count == 4 ? ["2111", "1112", "1121", "1211", "2121", "1212"]
                    : ["211", "112", "121", "2121"].map { String(repeating: $0, count: count / 3 + 1) }).randomElement()!
                let with = parts[1] == "chord" ? triads : pairs
                moments = zip(line(count, with), own).map { top, size in size == "1" ? [top] : fitting(with(top)).randomElement() ?? [top] }
            default:
                let sizes = parts[1].compactMap(\.wholeNumberValue), low = scale.filter { $0 < split && known.contains($0) }, high = scale.filter { $0 >= split && known.contains($0) }
                guard !low.isEmpty, !high.isEmpty else { continue }
                let turned = Bool.random(), left = turned ? sizes[1] : sizes[0], right = turned ? sizes[0] : sizes[1]
                func lower(_ bass: Int, _ wide: Int) -> [Int] { left == 1 ? [bass] : left == 3 ? [bass, above(bass, 2), above(bass, 4)] : [bass, above(bass, wide)] }
                // Of the triad on the bass note, the right hand takes neighbours.
                func upper(_ lower: [Int]) -> [Int] { high.filter { [0, 2, 4].contains(((scale.firstIndex(of: $0)! - scale.firstIndex(of: lower[0])!) % 7 + 7) % 7) && $0 > lower.last! } }
                func wides(_ bass: Int) -> [Int] { [7, 2, 4].filter { go < 300 || !fitting([lower(bass, $0)]).isEmpty && upper(lower(bass, $0)).count >= right } }
                let basses = low.filter { !wides($0).isEmpty }
                guard !basses.isEmpty else { continue }
                for bass in Steps.row(count, from: basses) {
                    let lower = lower(bass, Steps.draw(wides(bass)) { [7: 43, 2: 20, 4: 18][$0]! }!), tones = upper(lower)
                    guard tones.count >= right else { break }
                    let from = Int.random(in: 0...tones.count - right)
                    moments.append(lower + tones[from..<from + right])
                }
            }
            guard moments.count == count, count == 1 || Set(moments).count > 1, moments.allSatisfy({ $0.allSatisfy(known.contains) }), isNear(moments) else { continue }
            let key = MusicKey(rawValue: sharps + 7)
            return EarRow(moments.map { $0.map { key.written($0).note } }, item: item)
        }
        return nil
    }
}

extension Question {
    /// `duration`, `spacing`: of the notes one after the other. Bars of a piece go in their own time, but two moments of them are about as far apart.
    init(_ row: EarRow, duration: Double, spacing: Double) {
        self.init(item: row.item, kind: .melody, key: MusicKey(rawValue: 7))
        (self.row, answer) = (row, row.moments)
        let starts = Set(row.sounds.map { ($0.on * 100).rounded() / 100 }).sorted(), last = starts.last ?? 0
        let pace = last > 0 ? min(1.5, max(0.5, (duration + spacing) * Double(starts.count - 1) / last)) : 1
        sounds = row.sounds.map { .init(key: $0.key, on: $0.on * pace, off: $0.off * pace) }
    }
}

/// Real music for the rows of Ear: the tunes of the app, and what one hand or both play in its extracts.
@MainActor final class EarMusic {
    static let shared = EarMusic()

    struct Line: Sendable { let title: String, keys: [Int] }
    /// An extract by its moments. `hands`: what the right hand strikes in each, and the left one. `bars`: which moments are in each bar, and when it begins, in quarter notes.
    struct Piece {
        struct Moment { let at: Double; var hands: [[Int]] = [[], []]; var all: [Int] { hands[1] + hands[0] } }
        let id: Int, title: String, sharps: Int, moments: [Moment], bars: [Range<Int>], sounds: [Sheet.Sounding], starts: [Double]
    }

    /// The tunes phrase by phrase.
    nonisolated static func lines(of book: LeadBook) -> [Line] { book.tunes.flatMap { tune -> [Line] in
        guard let song = tune.song else {
            return tune.extracts.map { own in Line(title: tune.title, keys: Song(time: own.time, sharps: own.sharps, bars: own.bars, order: Array(own.bars.indices), phrases: [0], swing: own.swing).line.map(\.key)) }
        }
        let line = song.line
        return song.parts.map { part in Line(title: tune.title, keys: line.filter { part.contains($0.start) }.map(\.key)) }
    }.filter { $0.keys.count > 2 } }

    private(set) var lines: [Line] = []
    private(set) var pieces: [Piece] = []
    /// Nothing until it was read.
    var library: Library?
    /// The extracts that are not hard to read, the easy ones first.
    private var easy: [Int] = [], isAsked = false, areAsked = false, task: Task<Void, Never>?
    var isLooking: Bool { task != nil }
    /// So many extracts are at hand; the oldest go as others come.
    private static let kept = 200
    /// Which extract was asked for which item: another one comes as long as there is one.
    private var used: Set<String> = []

    /// Reads the tunes, and the list of the extracts if they are wanted, beside the page.
    func prepare(pieces: Bool) {
        if !isAsked, LeadBook.isThere {
            isAsked = true
            Task.detached(priority: .utility) { let own = Self.lines(of: .shared); await MainActor.run { self.lines = own } }
        }
        guard pieces, !areAsked, library == nil, Library.isThere else { return }
        areAsked = true
        Task.detached(priority: .utility) { let easy = Self.easy(Library.shared); await MainActor.run { self.take(.shared, easy) } }
    }

    nonisolated static func easy(_ library: Library) -> [Int] {
        library.extracts.indices.filter { library.extracts[$0].layout == .two && library.work($0).style != Reading.unknown }.map { ($0, library.level($0, sharps: 0)) }.filter { $0.1 <= 5 }.sorted { $0.1 < $1.1 }.map(\.0)
    }

    /// The checks have the files elsewhere.
    func take(_ lines: [Line]) { self.lines = lines }
    func take(_ library: Library, _ easy: [Int]) { (self.library, self.easy) = (library, easy) }

    /// Looks ahead between two pictures of the page, an extract at a time, until each of these items has some for its next questions.
    func refill(_ items: [(item: String, most: Int)], from pool: [Int]) {
        guard library != nil, task == nil else { return }
        let known = Set(pool)
        task = Task {
            for (item, most) in items {
                var there = 0
                for (number, piece) in pieces.enumerated() where there < 3 && !used.contains("\(item) \(piece.id)") {
                    if find(item, in: piece, known, most) != nil { there += 1 }
                    if number % 10 == 9 { try? await Task.sleep(for: .milliseconds(10)) }
                }
                for _ in 0..<40 where there < 3 {
                    if let own = gather(for: item), find(item, in: own, known, most) != nil { there += 1 }
                    try? await Task.sleep(for: .milliseconds(30))
                }
            }
            task = nil
        }
    }

    /// Reads one more extract, most often one of the easiest; for bars of a piece one that has as many.
    @discardableResult private func gather(for item: String) -> Piece? {
        guard let library, !easy.isEmpty else { return nil }
        let bars = item.hasPrefix("r:") ? Int(item.dropFirst(2)) ?? 1 : 1, ease = bars > 1 ? 3 : 1.5
        guard let index = (0..<30).lazy.map({ _ in self.easy[Int(pow(Double.random(in: 0..<1), ease) * Double(self.easy.count))] }).first(where: { library.extracts[$0].bars >= bars }),
              !pieces.contains(where: { $0.id == index }), let music = try? library.music(index), let sheet = try? Sheet(music.root), let own = Piece(sheet, id: index, title: library.title(index)) else { return nil }
        pieces.append(own)
        if pieces.count > Self.kept { pieces.removeFirst() }
        return own
    }

    // MARK: What fits

    /// Part of a tune, moved so that all of its notes are known and `note` is among them. From three notes in a row and five known ones on.
    func row(_ count: Int, from pool: [Int], with note: Int?, after last: Int?) -> EarRow? {
        guard count > 2, pool.count > 4, !lines.isEmpty else { return nil }
        let known = Set(pool)
        for _ in 0..<300 {
            let line = lines.randomElement()!
            guard line.keys.count >= count else { continue }
            let from = Bool.random() ? 0 : Int.random(in: 0...line.keys.count - count), part = line.keys[from..<from + count]
            let shift = (note ?? pool.randomElement()!) - part.randomElement()!, keys = part.map { $0 + shift }
            if keys[0] != last, Set(keys).count > 1, keys.allSatisfy(known.contains) { return EarRow(keys, title: "“\(line.title)”") }
        }
        return nil
    }

    /// Several notes at once, from an extract as far as one has it with the notes that are known, else made up. `most`: notes in bars of a piece.
    func row(_ item: String, from pool: [Int], most: Int = 12) -> EarRow? {
        let known = Set(pool), isPiece = item.hasPrefix("r:")
        func taken(_ piece: Piece, _ most: Int) -> EarRow? {
            guard let own = find(item, in: piece, known, most) else { return nil }
            used.insert("\(item) \(piece.id)")
            return own
        }
        /// Reads on for so many seconds.
        func search(_ seconds: Double, _ most: Int) -> EarRow? {
            let end = ProcessInfo.processInfo.systemUptime + seconds
            while library != nil, !easy.isEmpty, ProcessInfo.processInfo.systemUptime < end { if let own = gather(for: item).flatMap({ taken($0, most) }) { return own } }
            return nil
        }
        for piece in pieces.filter({ !used.contains("\(item) \($0.id)") }).shuffled() { if let own = taken(piece, most) { return own } }
        if let own = search(0.15, most) { return own }
        // One that was there before; of a piece also bars with more notes, for nothing can stand in for them.
        for piece in pieces.shuffled() { if let own = taken(piece, isPiece ? 99 : most) { return own } }
        if isPiece, let own = search(3, 99) { return own }
        // Without pieces: what they are made of.
        return EarRow.made(isPiece ? "b:12:3" : item, from: pool).map { var own = $0; own.item = item; return own }
    }

    /// One of the places in this extract where the item stands, with known notes only.
    private func find(_ item: String, in piece: Piece, _ known: Set<Int>, _ most: Int) -> EarRow? {
        windows(piece, item.split(separator: ":").map(String.init), most: most).shuffled().lazy.compactMap { self.moved($0.moments, of: piece, $0.hand, item, known) }.first
    }

    /// The moments of a piece that are of this kind, one hand's or both.
    private func windows(_ piece: Piece, _ parts: [String], most: Int) -> [(moments: [Piece.Moment], hand: Int?)] {
        let count = parts.last.flatMap { Int($0) } ?? 1
        func runs(_ own: [Piece.Moment]) -> [[Piece.Moment]] { own.count < count ? [] : (0...own.count - count).map { Array(own[$0..<$0 + count]) } }
        if parts[0] == "r" {
            return piece.bars.count < count ? [] : (0...piece.bars.count - count).compactMap { first in
                let own = Array(piece.moments[piece.bars[first].lowerBound..<piece.bars[first + count - 1].upperBound]), notes = own.reduce(0) { $0 + $1.all.count }
                guard notes <= most, notes >= 3 * count, own.count >= 2 * count, own.contains(where: { !$0.hands[0].isEmpty }), own.contains(where: { !$0.hands[1].isEmpty }), own.contains(where: { $0.all.count > 1 }) else { return nil }
                return (own, nil)
            }
        }
        if parts[0] == "b" {
            let want = parts[1].compactMap(\.wholeNumberValue)
            return runs(piece.moments).filter { own in
                let sizes = own.map { $0.hands.map { min(3, $0.count) }.sorted() }
                return own.allSatisfy { $0.hands.allSatisfy { $0.count < 5 } } && sizes.contains(want) && sizes.allSatisfy { $0[0] <= want[0] && $0[1] <= want[1] }
            }.map { ($0, nil) }
        }
        return [0, 1].flatMap { hand in
            runs(piece.moments.filter { !$0.hands[hand].isEmpty }).filter { own in
                let keys = own.map { $0.hands[hand] }
                guard EarRow.isNear(keys) else { return false }
                if parts[0] == "m" { return keys.contains { $0.count == 1 } && keys.contains { parts[1] == "pair" ? $0.count == 2 : $0.count > 2 } && keys.allSatisfy { $0.count < (parts[1] == "pair" ? 3 : 5) } }
                guard keys.allSatisfy({ $0.count == 2 }) else { return false }
                let sizes = keys.map { $0[1] - $0[0] }
                return parts[1] == "mixed" ? Set(sizes).count > 1 && sizes.allSatisfy { $0 <= 12 } : sizes.allSatisfy((["third": [3, 4], "octave": [12], "sixth": [8, 9]][parts[1]] ?? []).contains)
            }.map { ($0, hand) }
        }
    }

    /// In the key that is nearest to its own in which all notes are known.
    private func moved(_ moments: [Piece.Moment], of piece: Piece, _ hand: Int?, _ item: String, _ known: Set<Int>) -> EarRow? {
        let keys = moments.map { moment in hand.map { moment.hands[$0] } ?? moment.all }
        guard moments.count == 1 || Set(keys).count > 1, let shift = [0, -1, 1, -2, 2, -3, 3, -4, 4, -5, 5, 6, -12, 12].first(where: { shift in keys.allSatisfy { $0.allSatisfy { known.contains($0 + shift) } } }) else { return nil }
        var sharps = piece.sharps + 7 * shift
        while sharps > 6 { sharps -= 12 }
        while sharps < -6 { sharps += 12 }
        let key = MusicKey(rawValue: sharps + 7)
        var own = EarRow(keys.map { $0.sorted().map { key.written($0 + shift).note } }, item: item, title: piece.title)
        if item.hasPrefix("r:"), let first = piece.bars.firstIndex(where: { $0.contains(piece.moments.firstIndex { $0.at == moments[0].at }!) }) {
            let begin = moments[0].at, count = Int(item.dropFirst(2))!, end = first + count < piece.starts.count ? piece.starts[first + count] : .infinity
            own.sounds = piece.sounds.filter { $0.on > begin - 0.01 && $0.on < end - 0.01 }.map { .init(key: $0.key + shift, on: $0.on - begin, off: min($0.off, end) - begin) }
        }
        return own
    }
}

extension EarMusic.Piece {
    /// Nothing for music with ornaments, whose notes have no time of their own.
    init?(_ sheet: Sheet, id: Int, title: String) {
        guard !sheet.bars.contains(where: { $0.voices.contains { $0.events.contains(where: \.isGrace) } }) else { return nil }
        // At 60 quarter notes a minute a second is one of them.
        let hands = [0, 1].map { sheet.sounding(tempo: 60, staff: $0, .plain) }
        var moments: [Moment] = [], starts: [Double] = [], at = 0.0
        for (hand, note) in hands.enumerated().flatMap({ hand, notes in notes.map { (hand, $0) } }).sorted(by: { ($0.1.on, $0.1.key) < ($1.1.on, $1.1.key) }) {
            if moments.last.map({ note.on - $0.at > 0.02 }) ?? true { moments.append(Moment(at: note.on)) }
            // A key that both hands have is one key.
            if !moments[moments.count - 1].all.contains(note.key) { moments[moments.count - 1].hands[hand].append(note.key) }
        }
        for bar in sheet.bars.indices { starts.append(at); at += Double(sheet.ticks(of: bar)) / 480 }
        guard !moments.isEmpty else { return nil }
        let bars = starts.indices.map { bar in
            let from = moments.firstIndex { $0.at > starts[bar] - 0.02 } ?? moments.count, to = bar + 1 < starts.count ? moments.firstIndex { $0.at > starts[bar + 1] - 0.02 } ?? moments.count : moments.count
            return from..<max(from, to)
        }
        self.init(id: id, title: title, sharps: sheet.sharps(at: 0), moments: moments, bars: bars, sounds: hands.flatMap { $0 }, starts: starts)
    }
}
