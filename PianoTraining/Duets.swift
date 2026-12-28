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
        let kind: String, bars: Range<Int>, level: Double, count: Int
        /// The signs of its key.
        var sharps: Int?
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
    /// How long each bar takes in real performances, in hundredths of a second.
    var timing: [[Int]]?

    /// The partner is a singer, or sounds as one: a hymn's tune, a violin.
    var isSung: Bool { ["song", "hymn", "sonata", "trio"].contains(kind) }
    /// With whose sound the partner is heard.
    var instrument: Sheet.Instrument {
        if let first = with?.first { return first }
        switch partner { case "the violin": .violin; case "the cello": .cello; case "the flute": .flute; default: isSung ? .singer : .piano }
    }
    var group: Partner { switch kind { case "song": .singer; case "hymn", "low": .hymn; case "sonata": instrument == .cello ? .cello : instrument == .flute ? .flute : .violin; case "trio": .several; default: .pianist } }
    var partner: String { by ?? ["song": "the singer", "hymn": "the congregation", "low": "the upper voices", "sonata": "the violin", "trio": "the ensemble"][kind] ?? "the other player" }
    var name: String { (composer.isEmpty ? "" : "\(composer): ") + title + (side.map { " (\($0) part)" } ?? kind == "low" ? " (lower voices)" : "") }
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

    /// Each bar against the middle one of the nine around it.
    static func parts(_ row: [Int]) -> [Double] {
        row.indices.map { bar in
            let near = row[max(0, bar - 4)..<min(row.count, bar + 5)].sorted()
            return min(1.8, max(0.6, Double(row[bar]) / Double(max(1, near[near.count / 2]))))
        }
    }

    private var found: [String: Bool] = [:]
    /// Whether there is music for a step with the partners and keys that were chosen.
    func has(_ step: OthersStep, _ stage: Int, _ own: Others) -> Bool {
        let id = "\(step):\(stage) \(own.partners.map(\.rawValue).sorted()) \(own.keys.sorted())"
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
        for (number, piece) in pieces.enumerated() {
            // With a partner of the user's own choice comes what there is with that one.
            guard own.partners.isEmpty ? Self.fits(piece, step, stage) : own.partners.contains(piece.group) else { continue }
            for cut in piece.cuts where Self.fits(cut, step, stage, turn, piece) && own.takes(cut.sharps) { all.append(Choice(piece: number, cut: cut, far: max(0, abs(cut.level - level + (cut.level > level ? 0.2 : 0)) - (step == .free && piece.timing != nil ? 0.5 : piece.begins == true && [.strict, .goesOn].contains(step) ? 1 : 0)))) }
        }
        guard !all.isEmpty else { return nil }
        // The nearest thirty, or all that are near.
        let near = all.sorted { ($0.far, $0.piece, $0.cut.bars.lowerBound) < ($1.far, $1.piece, $1.cut.bars.lowerBound) }.prefix(max(30, all.count(where: { $0.far <= 0.4 })))
        let open = near.filter { !isSeen(Self.mark(pieces[$0.piece], $0.cut)) }, left = open.isEmpty ? Array(near) : open
        let next = left[abs(turn &* 7919) % left.count]
        return (next.piece, next.cut)
    }
    static func mark(_ piece: DuetPiece, _ cut: DuetPiece.Cut) -> String { "w:\(piece.id):\(cut.bars.lowerBound)" }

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
