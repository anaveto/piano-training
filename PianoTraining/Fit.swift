import Foundation

/// How much harder or easier extracts are for the reader than their level says, by what is difficult in them and by the signs
/// in the key: learned from those that were read, the more of them the surer.
struct Fit {
    /// `off`: levels by which it was harder than its own one for someone who reads as well as the reader did then.
    struct Result: Codable { var id: String, marks: Int, sharps: Int, off: Double }
    /// So many of the last extracts count; so many like it bring a difficulty half way to what they say; levels at the most.
    static let kept = 600, stiff = 5.0, most = 2.0

    /// For each difficulty of the library, at last for seven signs in the key.
    private(set) var weights: [Double] = []
    /// Extracts that had each difficulty.
    private(set) var counts: [Int] = []
    private var means: [Double] = [], own: [String: Double] = [:]

    private static func features(_ marks: Int, _ sharps: Int, _ size: Int) -> [Double] {
        (0..<size).map { marks >> $0 & 1 == 1 ? 1 : 0 } + [Double(abs(sharps)) / 7]
    }

    /// `size`: how many difficulties there are.
    init(_ results: [Result], size: Int) {
        guard !results.isEmpty else { return }
        let rows = results.map { Self.features($0.marks, $0.sharps, size) }, all = Double(rows.count), width = size + 1
        means = (0..<width).map { place in rows.reduce(0) { $0 + $1[place] } / all }
        counts = (0..<width).map { place in rows.filter { $0[place] > 0 }.count }
        let middle = results.reduce(0) { $0 + $1.off } / all
        // Least squares, held back towards nothing.
        var table = (0..<width).map { row in (0..<width).map { row == $0 ? Self.stiff : 0 } + [0.0] }
        for (row, result) in zip(rows, results) {
            let x = zip(row, means).map { $0 - $1 }
            for a in 0..<width where x[a] != 0 {
                for b in 0..<width { table[a][b] += x[a] * x[b] }
                table[a][width] += x[a] * (result.off - middle)
            }
        }
        for a in 0..<width {
            for b in a + 1..<width {
                let part = table[b][a] / table[a][a]
                if part != 0 { for c in a...width { table[b][c] -= part * table[a][c] } }
            }
        }
        weights = Array(repeating: 0, count: width)
        for a in (0..<width).reversed() { weights[a] = (table[a][width] - (a + 1..<width).reduce(0) { $0 + table[a][$1] * weights[$1] }) / table[a][a] }
        // What is left of an extract that comes again is its own.
        for (id, same) in Dictionary(grouping: zip(rows, results).map { ($1.id, $1.off - middle - sum($0)) }, by: \.0) {
            own[id] = same.reduce(0) { $0 + $1.1 } / (Double(same.count) + 1)
        }
    }

    private func sum(_ row: [Double]) -> Double { row.indices.reduce(0) { $0 + weights[$1] * (row[$1] - means[$1]) } }

    /// Levels to add to that of an extract.
    func off(_ marks: Int, sharps: Int, id: String? = nil) -> Double {
        guard !weights.isEmpty else { return 0 }
        return min(Self.most, max(-Self.most, sum(Self.features(marks, sharps, weights.count - 1)) + (id.flatMap { own[$0] } ?? 0)))
    }
    func knows(_ id: String) -> Bool { own[id] != nil }
}
