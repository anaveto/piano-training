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
        /// Its lowest and its highest key: it waits for a keyboard that has them.
        var ends: [Int]?
        var sheet: Sheet?, title: String?
        /// Notes a minute at which it was clean, as fast as a scale would go then.
        var notes: Double?
        /// What the player gave to the other hand.
        var moved: [Moved]?
        /// It stands in another key than in the piece.
        var isMoved: Bool?
    }

    /// All of them, by the item of the course. The checks set one that is not kept.
    @MainActor final class Shelf {
        static var shared = Shelf()
        private(set) var all: [String: Found]
        private let isKept: Bool
        init(isKept: Bool = true) { (self.isKept, all) = (isKept, isKept ? Kept.defaults([String: Found].self, "fingers", "the fingers that you found") ?? [:] : [:]) }
        subscript(_ item: String) -> Found? {
            get { all[item] }
            set {
                all[item] = newValue
                if isKept { Kept.set(all, "fingers") }
            }
        }
        /// The name under which this passage stands there, for this hand and in this key, or would stand there if it was chosen by hand.
        func item(of line: Line) -> String { all.filter { $0.value.source == line.source && $0.value.from == line.from && $0.value.hand == line.hand && ($0.value.isMoved == true) == line.isMoved && (!line.isMoved || $0.value.sheet == line.sheet) }.keys.min() ?? line.id }
    }

    /// The passage that was found for an item, or a new one of its stage that lies on the keys, the higher its number the harder. `item`: nothing without the automatic mode.
    @MainActor func line(_ stage: Stage, _ slot: Int, item: String? = nil, not last: String? = nil, on room: Room = .whole) -> Line? {
        if let item, let found = Shelf.shared[item], let line = Self.line(found, stage, item) { return line }
        let used = Set(Shelf.shared.all.values.map(\.source) + [last].compactMap { $0 })
        // Hard pieces: in turns the user's own.
        if stage == .page, slot % 2 == 0, let own = own(item, not: used, on: room) { return own }
        // Those of the hand that was chosen, and written in one of the keys, as long as there are such; once all were found any of them.
        func some(_ rows: [RhythmBook.Row], _ fits: (RhythmBook.Row) -> Bool) -> [RhythmBook.Row] { let own = rows.filter(fits); return own.isEmpty ? rows : own }
        let there = Self.book.all(stage.rawValue).filter { row in alone.map { row.hands & 1 << $0 != 0 } ?? true }, fresh = some(some(there) { $0.id != last }) { !used.contains($0.id) }
        let level = Self.level(stage, slot, of: max(1, count)), rows = some(fresh) { keys.contains($0.key) }.sorted { (abs($0.level - level), $0.id) < (abs($1.level - level), $1.id) }
        // Printed fingers are rare: every other passage has them, as far as there are such at its level.
        let near = rows.filter { abs($0.level - level) <= 1 }, printed = near.filter { !$0.printed.isEmpty }
        // On few keys most of them may be too wide.
        let more = room.isWhole ? Array(rows.prefix(5)) : near.shuffled() + rows
        for row in [slot % 2 == 1 ? printed.randomElement() : nil, near.randomElement()].compactMap({ $0 }) + more {
            if let line = Self.line(row, stage, item)?.asked(alone, keys), room.fits(line.ends) { return line }
        }
        return nil
    }
    /// The hand that was chosen to play alone.
    var alone: Int? { hands < 2 ? hands : nil }

    /// One of the list: a row of a stage, bars of one of the user's own pieces, or one whose fingers were found.
    enum Listed: Identifiable {
        case row(RhythmBook.Row, Stage), own(Work, Range<Int>), found(String, Found)
        var id: String {
            switch self {
            case .row(let row, let stage): "\(stage.rawValue) \(row.id) \(row.from) \(row.hands)"
            case .own(let work, let bars): "own \(work.id) \(bars)"
            case .found(let item, _): "found \(item)"
            }
        }
    }
    /// The passages behind a stage for the hand that was chosen, the easiest first.
    @MainActor func listed(_ stage: Stage) -> [Listed] { Self.book.all(stage.rawValue).filter { row in alone.map { row.hands & 1 << $0 != 0 } ?? true }.map { .row($0, stage) } }
    /// Those of one of the user's own pieces: they belong to the last stage.
    @MainActor func listed(_ work: Work) -> [Listed] { Self.bars(work).filter { Self.line(work, $0, nil)?.asked(alone, keys) != nil }.map { .own(work, $0) } }
    /// Those whose fingers were found, the last ones first; of one stage, or all.
    @MainActor static func found(_ stage: Stage? = nil) -> [Listed] {
        Shelf.shared.all.filter { item, _ in split(item).map { stage == nil || $0.stage == stage } == true }.sorted { ($1.value.day, $0.key) < ($0.value.day, $1.key) }.map { .found($0.key, $0.value) }
    }
    /// The music of one of them, for the hand and in the key that were chosen; one that was found as it was found.
    @MainActor func line(_ listed: Listed) -> Line? {
        switch listed {
        case .row(let row, let stage): Self.line(row, stage, nil)?.asked(alone, keys)
        case .own(let work, let bars): Self.line(work, bars, nil)?.asked(alone, keys)
        case .found(let item, let found): Self.split(item).flatMap { Self.line(found, $0.stage, item) }
        }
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
        if let sheet = found.sheet { line = Line(sheet, stage, item: item, source: found.source, from: found.from, title: found.title ?? "", level: 0, hand: found.hand, isMoved: found.isMoved == true) } else {
            line = library.index(of: found.source).flatMap { index in
                Self.line(.init(id: found.source, extract: index, level: 0, hands: found.hand.map { $0 + 1 } ?? 3, isPlain: true, key: .init(rawValue: 7), metre: "", reach: 0, density: 1, from: found.from, bars: found.bars), stage, item, library)
            }
        }
        // The library of another version may read it otherwise.
        return line.map { line in found.moved.map(line.with) ?? line }.flatMap { line in zip(line.moments, found.fingers).allSatisfy { $0.map(\.keys.count) == $1.map(\.count) } ? line : nil }
    }

    /// Up to four bars of the user's own pieces: those that go wrong, and all others two by two.
    @MainActor private static var owns: [(work: Work, bars: Range<Int>, isWeak: Bool)] {
        Pieces.shared.all.filter { !$0.isAside }.flatMap { work -> [(work: Work, bars: Range<Int>, isWeak: Bool)] in work.weak.map { (work: work, bars: $0, isWeak: true) } + bars(work).map { (work: work, bars: $0, isWeak: false) } }
    }
    private static func bars(_ work: Work) -> [Range<Int>] { stride(from: 0, to: work.sheet.bars.count - 1, by: 2).map { $0..<min(work.sheet.bars.count, $0 + 2) } }
    /// One of them, first of those that go wrong.
    @MainActor private func own(_ item: String?, not used: Set<String>, on room: Room) -> Line? {
        let open = Self.owns.filter { !used.contains("own/\($0.work.id)/\($0.bars.lowerBound)") }.shuffled()
        return (open.filter(\.isWeak) + open.filter { !$0.isWeak }.prefix(30)).lazy.compactMap { Self.line($0.work, $0.bars, item)?.asked(alone, keys) }.first { room.fits($0.ends) }
    }
    /// Nothing where fingers cannot be told for it, or where it has only a few notes.
    @MainActor private static func line(_ work: Work, _ bars: Range<Int>, _ item: String?) -> Line? {
        let sheet = work.sheet.excerpt(bars), line = Line(sheet, .page, item: item, source: "own/\(work.id)/\(bars.lowerBound)", from: bars.lowerBound, title: "\(work.title), \(work.sheet.name(bars))", level: 0, hand: nil)
        guard line.isFit, line.hands.contains(where: { line.moments[$0].count > 5 }) else { return nil }
        return line.hands.count == 1 ? Line(sheet, .page, item: item, source: line.source, from: bars.lowerBound, title: line.title, level: 0, hand: line.hands[0]) : line
    }
}
