import Foundation

/// A piece for the user and a partner, by what tools/make-duets.py found in it.
struct DuetPiece: Decodable {
    struct Change: Decodable {
        let bar: Int, tick: Int, what: String
        init(from decoder: Decoder) throws {
            var all = try decoder.unkeyedContainer()
            (bar, tick, what) = (try all.decode(Int.self), try all.decode(Int.self), try all.decode(String.self))
        }
        init(bar: Int, tick: Int, what: String) { (self.bar, self.tick, self.what) = (bar, tick, what) }
    }
    /// Bars that go with a step. `count`: how many bars the one or the other has alone, how many notes both have at a time, or how many phrases.
    struct Cut: Decodable {
        var kind: String, bars: Range<Int>
        let level: Double, count: Int
        /// The signs of its key, and those of the key that the user chose where it is another one.
        var sharps: Int?, key: Int?
        /// For who has the tune: where the piano is alone that one counts, and the other way round.
        var turned: Cut { var out = self; out.kind = ["entry": "wait", "wait": "entry"][kind] ?? kind; return out }
        init(from decoder: Decoder) throws {
            var all = try decoder.unkeyedContainer()
            kind = try all.decode(String.self)
            let from = try all.decode(Int.self), to = try all.decode(Int.self)
            (bars, level, count) = (from..<max(from + 1, to), Double(try all.decode(Int.self)) / 10, try all.decode(Int.self))
            sharps = all.isAtEnd ? nil : try all.decode(Int.self)
        }
        init(_ kind: String, _ bars: Range<Int>, level: Double, count: Int) { (self.kind, self.bars, self.level, self.count) = (kind, bars, level, count) }
    }
    let id: String, title: String, composer: String, kind: String, tempo: Int, bars: Int, changes: [Change], cuts: [Cut], own: [Int], other: [Int], at: Int, size: Int
    var side: String?
    /// Who the partner is, in a sonata, and where several play with the piano with what each of them is heard, the highest first.
    var by: String?
    var with: [Sheet.Instrument]?
    /// Written for those who begin to play with another one: it comes before others that are as near.
    var begins: Bool?
    /// The user has the tune, and the app the piano's part.
    var isTurned: Bool?
    /// How long each bar takes in real performances, in hundredths of a second.
    var timing: [[Int]]?

    /// The partner is a singer, or sounds as one: a hymn's tune, a violin.
    var isSung: Bool { hasTune && isTurned != true }
    var hasTune: Bool { ["song", "hymn", "sonata", "trio"].contains(kind) }
    /// With whose sound the partner is heard.
    var instrument: Sheet.Instrument {
        if isTurned == true { return .piano }
        if let first = with?.first { return first }
        return switch partner { case "the violin": .violin; case "the cello": .cello; case "the flute": .flute; default: isSung ? .singer : .piano }
    }
    var group: Partner { switch kind { case "song": .singer; case "hymn", "low": .hymn; case "sonata": instrument == .cello ? .cello : instrument == .flute ? .flute : .violin; case "trio": .several; default: .pianist } }
    var partner: String { isTurned == true ? "the pianist" : by ?? ["song": "the singer", "hymn": "the congregation", "low": "the upper voices", "sonata": "the violin", "trio": "the ensemble"][kind] ?? "the other player" }
    var name: String { (composer.isEmpty ? "" : "\(composer): ") + heading }
    /// Its title, and which part of it the user has.
    var heading: String { title + (side.map { " (\($0) part)" } ?? (isTurned == true ? " (the tune)" : kind == "low" ? " (lower voices)" : "")) }
}

/// All pieces with a partner: every file NAME.duets.
final class Duets {
    static let shared = Duets()
    private(set) var pieces: [DuetPiece] = []
    private var files: [(data: Data, base: Int, from: Int)] = []
    /// Lengths of bars from real performances, as parts of what is usual in the bars around, for songs that nobody recorded.
    private(set) lazy var curves: [[Double]] = pieces.flatMap { piece in (piece.timing ?? []).map { row in Duets.parts(row) } }.filter { $0.count >= 8 }

    init(_ urls: [URL] = Bundle.main.urls(forResourcesWithExtension: "duets", subdirectory: nil) ?? []) {
        for url in urls.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            do {
                let data = try Data(contentsOf: url, options: .mappedIfSafe)
                guard data.prefix(4) == Data("DUE1".utf8) else { throw CocoaError(.fileReadCorruptFile) }
                let size = Int(UInt32(littleEndian: data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self) }))
                let all = try JSONDecoder().decode([DuetPiece].self, from: try (Data(data[8..<8 + size]) as NSData).decompressed(using: .lzma) as Data)
                files.append((data, 8 + size, pieces.count))
                pieces += all
            } catch { log.error("\(url.lastPathComponent, privacy: .public): \(error, privacy: .public)") }
        }
    }

    /// The user's part, and the partner's; of several partners the highest, and the others by themselves.
    func music(_ number: Int) throws -> (own: Sheet, other: Sheet, more: [Sheet]) {
        guard let file = files.last(where: { $0.from <= number }) else { throw CocoaError(.fileNoSuchFile) }
        let piece = pieces[number], from = file.base + piece.at
        guard let root = Node.read(try (Data(file.data[from..<from + piece.size]) as NSData).decompressed(using: .lzma) as Data) else { throw Sheet.Unfit("not a MusicXML file") }
        let parts = root.all("part")
        func sheet(_ numbers: [Int]) throws -> Sheet { try Sheet(Node("score-partwise", ["version": "4.0"], numbers.filter(parts.indices.contains).map { parts[$0] })) }
        var own = try sheet(piece.own), others = try piece.with == nil ? [sheet(piece.other)] : piece.other.map { try sheet([$0]) }
        (own.title, own.composer, own.tempo) = (piece.title, piece.composer, piece.tempo)
        // Bars without notes at the end were left out of each by itself.
        let count = max(own.bars.count, others.map(\.bars.count).max()!)
        while own.bars.count < count { own.bars.append(Sheet.Bar()) }
        for other in others.indices { while others[other].bars.count < count { others[other].bars.append(Sheet.Bar()) } }
        // One of them may write down how long an upbeat is where the other one has a rest for the whole bar.
        for other in others.indices {
            for bar in 0..<count where own.ticks(of: bar) != others[other].ticks(of: bar) {
                let ticks = min(own.ticks(of: bar), others[other].ticks(of: bar))
                own.bars[bar].ticks = ticks
                for other in others.indices { others[other].bars[bar].ticks = ticks }
            }
        }
        return (own.fitted, others[0].fitted, others.dropFirst().map(\.fitted))
    }

    /// A piece and its music as the user chose them: the tune for the user, and in another key.
    func taken(_ number: Int, _ cut: DuetPiece.Cut, _ own: Others = Others()) throws -> (piece: DuetPiece, music: (own: Sheet, other: Sheet, more: [Sheet])) {
        var piece = pieces[number], music = try music(number)
        if own.part == .tune, piece.hasTune {
            (music.own, music.other) = (music.other, music.own)
            (music.own.title, music.own.composer, music.own.tempo) = (piece.title, piece.composer, piece.tempo)
            (piece.isTurned, piece.with) = (true, piece.with.map { [.piano] + $0.dropFirst() })
        }
        let bars = cut.bars.clamped(to: 0..<music.own.bars.count)
        guard let key = cut.key, !bars.isEmpty, case let steps = key - music.own.sharps(at: bars.lowerBound), steps != 0 else { return (piece, music) }
        // As far up or down as it is best to read for the user; the partner goes along.
        func first(_ sheet: Sheet) -> Int? { sheet.bars.lazy.flatMap(\.voices).flatMap(\.events).compactMap(\.pitches.first?.key).first }
        let here = music.own.excerpt(bars), there = try here.transposed(to: key)
        guard let from = first(here), let to = first(there) else { throw Sheet.Unfit("no notes") }
        func moved(_ sheet: Sheet) -> Sheet {
            var sheet = sheet
            sheet.bars[0].sharps = sheet.sharps(at: 0)
            return sheet.moved(by: steps, to - from)
        }
        return (piece, (moved(music.own), moved(music.other), music.more.map(moved)))
    }

    /// Each bar against the middle one of the nine around it.
    static func parts(_ row: [Int]) -> [Double] {
        row.indices.map { bar in
            let near = row[max(0, bar - 4)..<min(row.count, bar + 5)].sorted()
            return min(1.8, max(0.6, Double(row[bar]) / Double(max(1, near[near.count / 2]))))
        }
    }

    private var found: [String: Bool] = [:]
    /// Whether there is music for a step with what was chosen.
    func has(_ step: OthersStep, _ stage: Int, _ own: Others) -> Bool {
        let id = "\(step):\(stage) \(own.partners.map(\.rawValue).sorted()) \(own.part) \(own.pieces.sorted())"
        if let old = found[id] { return old }
        let isThere = [0, 1].contains { choose(step, stage, level: 5, turn: $0, own, isSeen: { _ in false }) != nil }
        found[id] = isThere
        return isThere
    }

    /// Which bars come: of those that go with the step the ones whose level is nearest, and first what was not played yet.
    func choose(_ step: OthersStep, _ stage: Int, level: Double, turn: Int, _ own: Others = Others(), isSeen: (String) -> Bool) -> (piece: Int, cut: DuetPiece.Cut)? {
        struct Choice { let piece: Int, cut: DuetPiece.Cut, far: Double }
        var all: [Choice] = []
        // For a free singer, those that real singers were measured in may be half a level further off.
        let isOpen = own.partners.isEmpty && own.pieces.isEmpty && own.part == .any, keys = own.keys.sorted()
        for (number, piece) in pieces.enumerated() {
            // With a partner, a part or pieces of the user's own choice comes what there is of them.
            guard isOpen ? Self.fits(piece, step, stage) : own.takes(piece) else { continue }
            for var cut in Self.cuts(piece, step, stage, turn, own) {
                // Music that stands in a chosen key comes first; other music is moved into one of them.
                let isThere = keys.isEmpty || cut.sharps.map(own.keys.contains) == true
                if !isThere { cut.key = keys[abs(turn &+ number) % keys.count] }
                all.append(Choice(piece: number, cut: cut, far: (isThere ? 0 : 0.7) + max(0, abs(cut.level - level + (cut.level > level ? 0.2 : 0)) - (step == .free && piece.timing != nil ? 0.5 : piece.begins == true && [.strict, .goesOn].contains(step) ? 1 : 0))))
            }
        }
        guard !all.isEmpty else { return nil }
        // The nearest thirty, or all that are near; of chosen pieces all.
        let near = all.sorted { ($0.far, $0.piece, $0.cut.bars.lowerBound) < ($1.far, $1.piece, $1.cut.bars.lowerBound) }.prefix(own.pieces.isEmpty ? max(30, all.count(where: { $0.far <= 0.4 })) : all.count)
        let open = near.filter { !isSeen(Self.mark(pieces[$0.piece], $0.cut)) }, left = open.isEmpty ? Array(near) : open
        let next = left[abs(turn &* 7919) % left.count]
        return (next.piece, next.cut)
    }
    static func mark(_ piece: DuetPiece, _ cut: DuetPiece.Cut) -> String { "w:\(piece.id):\(cut.bars.lowerBound)" }

    /// The bars of a piece that go with a step, and as many as the user wants.
    private static func cuts(_ piece: DuetPiece, _ step: OthersStep, _ stage: Int, _ turn: Int, _ own: Others) -> [DuetPiece.Cut] {
        let all = own.part == .tune ? piece.cuts.map(\.turned) : piece.cuts
        var out = all.filter { fits($0, step, stage, turn, piece) }
        // A piece that the user chose comes in every step; only changes of tempo have to be written in it.
        if out.isEmpty, own.pieces.contains(piece.id) {
            let level = all.map(\.level).max() ?? 5
            var one = DuetPiece.Cut("whole", 0..<piece.bars, level: level, count: 0)
            if step == .changes { one = DuetPiece.Cut("change", (piece.changes.first.map { max(0, $0.bar - 3) } ?? 0)..<piece.bars, level: level, count: 0) }
            one.sharps = all.first?.sharps
            out = step == .changes && piece.changes.isEmpty ? [] : [one]
        }
        guard own.bars > 0 else { return out }
        var there: Set<Range<Int>> = []
        return out.map { cut in
            var cut = cut
            // What the step is about stays there: the bars before an entry, a written change, and room to go wrong.
            let before = step != .entries ? 0 : cut.kind == "wait" ? cut.count : cut.kind == "entry" ? 0 : [1 + turn / 2 % 2, 4, 4][stage - 1], least = step == .trouble ? 8 : cut.kind == "entry" ? cut.count + 2 : 2
            let count = min(piece.bars, max(least, own.bars) + before)
            var from = cut.bars.lowerBound
            if step == .changes, let change = piece.changes.first(where: { cut.bars.contains($0.bar) }) { from = max(from, change.bar + 1 - count / 2) }
            if !["entry", "wait"].contains(cut.kind) { from = min(from, piece.bars - count) }
            cut.bars = from..<min(piece.bars, from + count)
            return cut
        }.filter { $0.bars.count > 1 && there.insert($0.bars).inserted }
    }

    private static func fits(_ piece: DuetPiece, _ step: OthersStep, _ stage: Int) -> Bool {
        switch step {
        case .strict, .goesOn: stage > 1 || !["sonata", "trio"].contains(piece.kind)
        case .entries, .trouble: piece.isSung
        case .changes: piece.kind == "song"
        case .free: piece.kind == "song"
        case .balance: piece.isSung && piece.kind != "hymn" && piece.tempo <= 90
        // The one who has the lower part gives the tempo, and the one who plays for the singing in church.
        case .leads: ["hymn", "low"].contains(piece.kind) || piece.side == "lower"
        case .turns: true
        case .band: false
        }
    }
    private static func fits(_ cut: DuetPiece.Cut, _ step: OthersStep, _ stage: Int, _ turn: Int, _ piece: DuetPiece) -> Bool {
        switch step {
        case .strict, .goesOn, .balance: cut.kind == "strict"
        // In turns: alone before the singer, and bars to count.
        case .entries: turn % 2 == 0 ? cut.kind == "entry" && [1...2, 3...4, 1...8][stage - 1].contains(cut.count) : cut.kind == "strict" && cut.bars.count >= [4, 8, 8][stage - 1] || cut.kind == "wait" && stage != 2
        case .changes: cut.kind == "change"
        case .free: cut.kind == "strict" || cut.kind == "turn"
        case .leads: cut.kind == "strict" || cut.kind == "turn"
        case .turns: cut.kind == "turn"
        case .trouble: cut.kind == "whole" || stage < 3 && cut.kind == "turn"
        case .band: false
        }
    }
}

extension Others {
    /// Whether a piece is one of those that the user chose: by itself, by its partner, and by the part that the user has.
    func takes(_ piece: DuetPiece) -> Bool {
        let isPart = switch part { case .any: true; case .upper: piece.side == "upper"; case .lower: piece.side == "lower" || piece.kind == "low"; case .tune: piece.hasTune }
        return isPart && (partners.isEmpty || partners.contains(piece.group)) && (pieces.isEmpty || pieces.contains(piece.id))
    }
}
