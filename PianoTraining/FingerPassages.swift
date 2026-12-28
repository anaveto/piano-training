import Foundation

/// The passages of Fingering, from the app's extracts and the user's own pieces, and those whose fingers were found.
extension Fingering {
    private static let files = Bundle.main.urls(forResourcesWithExtension: "fingers", subdirectory: nil) ?? []
    static let isThere = !files.isEmpty && Fingers.Model.shared != nil
    /// The passages of each stage: tools/count-fingers.swift finds them, tools/make-fingers.py chooses among them.
    @MainActor static let book = RhythmBook(files)

    /// A passage whose fingers were found: where it is from, whose way was kept, and the tempo at which that was clean. The music itself of the user's own pieces: they may change.
    struct Found: Codable, Equatable {
        let source: String, from: Int, bars: Int, hand: Int?
        var fingers: Numbers, tempo: Int, day: Int
        /// The player's own way won, or was as good.
        var isOwn = true
        var sheet: Sheet?, title: String?
        /// Notes a minute at which it was clean, as fast as a scale would go then.
        var notes: Double?
        /// What the player gave to the other hand.
        var moved: [Moved]?
    }

    /// All of them, by the item of the course. The checks set one that is not kept.
    @MainActor final class Shelf {
        static var shared = Shelf()
        private(set) var all: [String: Found]
        private let isKept: Bool
        init(isKept: Bool = true) { (self.isKept, all) = (isKept, isKept ? Kept.defaults([String: Found].self, "fingers") ?? [:] : [:]) }
        subscript(_ item: String) -> Found? {
            get { all[item] }
            set {
                all[item] = newValue
                if isKept { Kept.set(all, "fingers") }
            }
        }
    }

    /// The passage that was found for an item, or a new one of its stage, the higher its number the harder. `item`: nothing without the automatic mode.
    @MainActor func line(_ stage: Stage, _ slot: Int, item: String? = nil, not last: String? = nil) -> Line? {
        if let item, let found = Shelf.shared[item], let line = Self.line(found, stage, item) { return line }
        let used = Set(Shelf.shared.all.values.map(\.source) + [last].compactMap { $0 })
        // Hard pieces: in turns the user's own.
        if stage == .page, slot % 2 == 0, let own = Self.own(item, not: used) { return own }
        let level = Self.level(stage, slot, of: max(1, count)), rows = Self.book.all(stage.rawValue).filter { !used.contains($0.id) }.sorted { (abs($0.level - level), $0.id) < (abs($1.level - level), $1.id) }
        // Printed fingers are rare: every other passage has them, as far as there are such at its level.
        let near = rows.filter { abs($0.level - level) <= 1 }, printed = near.filter { !$0.printed.isEmpty }
        for row in [slot % 2 == 1 ? printed.randomElement() : nil, near.randomElement()].compactMap({ $0 }) + rows.prefix(5) {
            if let line = Self.line(row, stage, item) { return line }
        }
        return nil
    }

    /// How hard the passages of a stage are, from its easiest rows up to two levels more.
    @MainActor static func level(_ stage: Stage, _ slot: Int, of count: Int) -> Double {
        let rows = book.all(stage.rawValue), least = rows.isEmpty ? 1 : rows[min(rows.count - 1, rows.count / 20)].level
        return min(rows.last?.level ?? 10, least + 0.5 + 2.5 * Double(slot - 1) / Double(max(1, count - 1)))
    }

    @MainActor static func line(_ row: RhythmBook.Row, _ stage: Stage, _ item: String?, _ library: Library = .shared) -> Line? {
        guard let music = try? library.music(row.extract), var sheet = try? Sheet(music.root), row.from + row.bars <= sheet.bars.count else { return nil }
        sheet.isMinor = library.extracts[row.extract].isMinor
        let hand = row.hands == 3 ? nil : row.hands - 1, line = Line(sheet.excerpt(row.from..<row.from + row.bars), stage, item: item, source: row.id, from: row.from, title: library.title(row.extract), level: row.level, hand: hand, printed: row.printed)
        return line.hands.isEmpty ? nil : line
    }

    @MainActor private static func line(_ found: Found, _ stage: Stage, _ item: String, _ library: Library = .shared) -> Line? {
        let line: Line?
        if let sheet = found.sheet { line = Line(sheet, stage, item: item, source: found.source, from: found.from, title: found.title ?? "", level: 0, hand: found.hand) } else {
            line = library.index(of: found.source).flatMap { index in
                Self.line(.init(id: found.source, extract: index, level: 0, isPlain: true, key: .init(rawValue: 7), density: 1, hands: found.hand.map { $0 + 1 } ?? 3, from: found.from, bars: found.bars), stage, item, library)
            }
        }
        // The library of another version may read it otherwise.
        return line.map { line in found.moved.map(line.with) ?? line }.flatMap { line in zip(line.moments, found.fingers).allSatisfy { $0.map(\.keys.count) == $1.map(\.count) } ? line : nil }
    }

    /// Up to four bars of one of the user's own pieces, first those that go wrong.
    @MainActor private static func own(_ item: String?, not used: Set<String>) -> Line? {
        var all: [(work: Work, bars: Range<Int>, isWeak: Bool)] = []
        for work in Pieces.shared.all {
            for bars in work.weak { all.append((work, bars, true)) }
            for first in stride(from: 0, to: work.sheet.bars.count - 1, by: 2) { all.append((work, first..<min(work.sheet.bars.count, first + 2), false)) }
        }
        let open = all.filter { !used.contains("own/\($0.work.id)/\($0.bars.lowerBound)") }.shuffled()
        for (work, bars, _) in open.filter(\.isWeak) + open.filter({ !$0.isWeak }).prefix(30) {
            let sheet = work.sheet.excerpt(bars), line = Line(sheet, .page, item: item, source: "own/\(work.id)/\(bars.lowerBound)", from: bars.lowerBound, title: "\(work.title), \(work.sheet.name(bars))", level: 0, hand: nil)
            guard line.isFit, line.hands.contains(where: { line.moments[$0].count > 5 }) else { continue }
            return line.hands.count == 1 ? Line(sheet, .page, item: item, source: line.source, from: bars.lowerBound, title: line.title, level: 0, hand: line.hands[0]) : line
        }
        return nil
    }
}
