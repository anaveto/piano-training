import Foundation

/// Short pieces for one take: extracts of Sight reading that follow each other in a real piece, joined to eight bars and more.
@MainActor final class Shorts {
    static let shared = Shorts()

    /// The extracts one after the other, and how hard the hardest of them is in its easiest key.
    struct Own: Equatable { let extracts: [Int], bars: Int, level: Double }

    private let library: Library
    init(_ library: Library = .shared) { self.library = library }

    /// The extracts of each piece, on two staves, without swing and in one metre.
    private lazy var works: [Int: [Int]] = {
        var all: [Int: [Int]] = [:]
        for (index, own) in library.extracts.enumerated() where own.layout == .two && own.swing == 0 && !own.changes { all[own.work, default: []].append(index) }
        return all
    }()

    /// Stretches of a piece without a gap: each as long as the piece goes on, else 16 or 8 bars.
    func stretches(_ work: Int, _ bars: ClosedRange<Int>) -> [Own] {
        var out: [Own] = [], run: [Int] = [], count = 0, ends: [(extracts: Int, bars: Int)] = []
        func close() {
            if let best = ends.last(where: { $0.bars == count }) ?? ends.last(where: { $0.bars % 8 == 0 }) ?? ends.last {
                let extracts = Array(run.prefix(best.extracts))
                out.append(Own(extracts: extracts, bars: best.bars, level: extracts.map { index in (-7...7).map { library.level(index, sharps: $0) }.min()! }.max()!))
            }
            (run, count, ends) = ([], 0, [])
        }
        for index in (works[work] ?? []).sorted(by: { library.extracts[$0].bar < library.extracts[$1].bar }) {
            let extract = library.extracts[index]
            if let last = run.last.map({ library.extracts[$0] }), last.bar + last.bars != extract.bar || last.isMinor != extract.isMinor { close() }
            run.append(index)
            count += extract.bars
            if bars.contains(count) { ends.append((run.count, count)) }
        }
        close()
        return out
    }

    /// One about as hard as wanted, and none that was played before; the nearest of some hundreds where nothing fits.
    func next(level: Double, bars: ClosedRange<Int>, not seen: Set<String>) -> Own? {
        let aim = max(1, level)
        var best: Own?
        for work in works.keys.shuffled().prefix(600) {
            for own in stretches(work, bars).shuffled() where !seen.contains(id(own)) {
                if abs(own.level - aim) <= 0.3 { return own }
                if best.map({ abs(own.level - aim) < abs($0.level - aim) }) ?? true { best = own }
            }
        }
        return best
    }

    /// "classical/123:1-16", the same in every version of the app.
    func id(_ own: Own) -> String { "\(library.work(own.extracts[0]).id):\(library.extracts[own.extracts[0]].bar)-\(own.bars)" }
    func title(_ own: Own) -> String {
        let work = library.work(own.extracts[0]), first = library.extracts[own.extracts[0]].bar
        return "\(work.composer): \(work.title), bars \(first) to \(first + own.bars - 1)"
    }

    /// The music in its own key; nothing where a part of it cannot be read.
    func sheet(_ own: Own) -> Sheet? {
        var out: Sheet?
        for index in own.extracts {
            do {
                let next = try Sheet(library.music(index).root)
                if out == nil { out = next } else { out!.join(next) }
            } catch { log.error("\(self.library.id(index), privacy: .public): \(error, privacy: .public)"); return nil }
        }
        let work = library.work(own.extracts[0])
        out?.title = work.title
        out?.composer = work.composer
        return out
    }
}

extension Sheet {
    /// Puts other music after it. What holds already is not written once more.
    mutating func join(_ other: Sheet) {
        guard !bars.isEmpty else { return self = other }
        for var bar in other.bars {
            let last = bars.count - 1
            if bar.sharps == sharps(at: last) { bar.sharps = nil }
            if bar.time == time(at: last) { bar.time = nil }
            bar.clefs = bar.clefs.filter { clef in
                guard clef.tick == 0 else { return true }
                var before = bars[last].clefs.last { $0.staff == clef.staff } ?? self.clef(clef.staff, at: last)
                before.tick = 0
                return before != clef
            }
            bars.append(bar)
        }
    }
}
