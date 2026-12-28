import Foundation

/// How much harder or easier a piece was for the user than its level says, by the practice that it took until it could be played.
struct OwnLevels: Equatable {
    /// So many learned pieces are needed before one can be compared with the others.
    static let least = 4
    /// A level more takes about so many times the tries, as powers of two. A starting value: with it two levels double them.
    private static let slope = 0.5

    /// Levels to add to the piece's own one, from -1 to 1; only what is clear enough to be told.
    private(set) var shift: [String: Double] = [:]

    init() {}

    /// `tries`: of each learned piece its level, and how often each of its bars was played on the way, on average.
    init(tries: [String: (level: Double, count: Double)]) {
        let all = tries.filter { $0.value.count >= 1 }
        guard all.count >= Self.least else { return }
        // What is left over when the level is taken into account; the middle one of all pieces is the usual.
        let rest = all.mapValues { log2($0.count) - Self.slope * $0.level }, usual = rest.values.sorted()[rest.count / 2]
        shift = rest.mapValues { min(1, max(-1, ($0 - usual) / Self.slope / 2)) }.filter { abs($0.value) >= 0.4 }
    }

    @MainActor init(_ own: [OwnPiece], _ list: PieceList, _ pieces: Pieces) {
        self.init(tries: Dictionary(uniqueKeysWithValues: own.compactMap { one in
            guard [.can, .once].contains(one.state), let learned = one.learned, let level = list[one.id]?.play ?? one.level, let work = one.work.flatMap({ pieces[$0] }) else { return nil }
            // Only the days up to the one on which it was learned: what comes back later is no work on it.
            let last = Date.days(since: 2026) - max(0, Calendar.current.dateComponents([.day], from: learned, to: .practice).day ?? 0)
            let counts = work.plays.values.map { $0.filter { $0.day.map { $0 <= last } ?? true }.count }.filter { $0 > 0 }
            guard counts.count * 2 > work.sheet.bars.count else { return nil }
            return (one.id, (level, Double(counts.reduce(0, +)) / Double(counts.count)))
        }))
    }
}
