import Foundation

/// What the user says of a piece in place of the list; nothing where the list's word stands.
struct Correction: Codable, Equatable {
    var title: String?, composer: String?, play: Double?, read: Double?
    /// All that it trains, by the names in the file of the list.
    var trains: Set<String>?
}

extension ListedPiece {
    /// What its page says that it trains.
    var trained: Set<Trained> { Set(Trained.allCases.filter { strength($0) >= 75 }) }

    func corrected(_ by: Correction?) -> ListedPiece {
        guard let by else { return self }
        var trains = trains
        if let all = by.trains {
            trains = trains ?? [:]
            for area in Trained.allCases where all.contains(area.rawValue) != trained.contains(area) { trains?[area.rawValue] = all.contains(area.rawValue) ? 100 : 0 }
        }
        return ListedPiece(id: id, c: c, t: by.title ?? t, n: by.title == nil ? n : nil, of: of, also: also, era: era, play: by.play ?? play, sure: by.play == nil ? sure : 0, read: by.read ?? read, rank: rank, lists: lists, bars: bars, trains: trains, tags: tags, scores: scores)
    }
}

extension Repertoire {
    /// A piece of the list as the user has it.
    func work(_ id: String) -> ListedPiece? { list[id].map(shown) }
    func shown(_ work: ListedPiece) -> ListedPiece { work.corrected(corrections[work.id]) }
    func composer(_ work: ListedPiece) -> String { corrections[work.id]?.composer ?? list.composer(work) }

    private func correction(_ own: OwnPiece) -> Correction? { corrections[list[own.id]?.id ?? own.id] }
    func title(_ own: OwnPiece) -> String { correction(own)?.title ?? own.title }
    func composer(_ own: OwnPiece) -> String { correction(own)?.composer ?? own.composer }
    func level(_ own: OwnPiece) -> Double? { work(own.id)?.play ?? own.level }

    /// The search of the list does not know the user's titles.
    func corrected(matching text: String) -> [ListedPiece] {
        let asked = PieceList.split(text)
        guard !asked.isEmpty else { return [] }
        return corrections.filter { $0.value.title != nil || $0.value.composer != nil }.keys.sorted().compactMap(work).filter { work in
            let words = PieceList.split(composer(work) + " " + work.title)
            return asked.allSatisfy { word in words.contains { $0.hasPrefix(word) } }
        }
    }
}

/// The order of a list of pieces, and which of them are shown.
struct PieceOrder: Codable, Equatable {
    enum Sort: String, Codable, CaseIterable { case usual, easiest = "Easiest first", hardest = "Hardest first", shortest = "Shortest first", longest = "Longest first", oldest = "Oldest period first", newest = "Newest period first", title = "By title", composer = "By composer" }
    /// What a piece is sorted by; nothing where it is not known.
    struct Facts { var title = "", composer = "", level: Double?, era: Int?, bars: Int? }

    static let unknown = -1
    /// Where a length ends, in bars: as the tags "short" and "long" have it.
    static let lengths = ["Up to 40 bars", "41 to 149 bars", "150 bars and more"]
    static func length(_ bars: Int) -> Int { bars <= 40 ? 0 : bars < 150 ? 1 : 2 }

    var sort = Sort.usual
    /// None: all. A level goes up to the next one; `unknown` stands for those of which it is not known.
    var levels: Set<Int> = [], eras: Set<Int> = [], sizes: Set<Int> = []
    var isUsual: Bool { self == PieceOrder() }
    var isFiltered: Bool { !(levels.isEmpty && eras.isEmpty && sizes.isEmpty) }

    func takes(_ facts: Facts) -> Bool {
        func fits(_ chosen: Set<Int>, _ own: Int?) -> Bool { chosen.isEmpty || chosen.contains(own ?? Self.unknown) }
        return fits(levels, facts.level.map { min(11, max(0, Int($0))) }) && fits(eras, facts.era) && fits(sizes, facts.bars.map(Self.length))
    }

    /// Of equal ones the order stays; what is not known comes last.
    func arranged<Piece>(_ all: [Piece], _ facts: (Piece) -> Facts) -> [Piece] {
        guard !isUsual else { return all }
        let own = all.map { ($0, facts($0)) }.filter { takes($0.1) }.enumerated()
        func by<Key: Comparable>(_ isUp: Bool = true, _ key: (Facts) -> Key?) -> [Piece] {
            own.map { (key($0.element.1), $0.offset, $0.element.0) }.sorted { a, b in
                guard let one = a.0, let other = b.0 else { return a.0 != nil || b.0 == nil && a.1 < b.1 }
                return one == other ? a.1 < b.1 : (one < other) == isUp
            }.map(\.2)
        }
        switch sort {
        case .usual: return own.map(\.element.0)
        case .easiest: return by { $0.level }
        case .hardest: return by(false) { $0.level }
        case .shortest: return by { $0.bars }
        case .longest: return by(false) { $0.bars }
        case .oldest: return by { $0.era }
        case .newest: return by(false) { $0.era }
        case .title: return by { $0.title.lowercased() }
        case .composer: return by { ($0.composer + " " + $0.title).lowercased() }
        }
    }

    var said: String? {
        func joined(_ chosen: Set<Int>, _ name: (Int) -> String) -> String? { chosen.isEmpty ? nil : chosen.sorted { ($0 == Self.unknown ? 99 : $0) < ($1 == Self.unknown ? 99 : $1) }.map { $0 == Self.unknown ? "not known" : name($0) }.joined(separator: ", ") }
        let parts = [sort == .usual ? nil : sort.rawValue, joined(levels) { "\($0) to \($0 + 1)" }.map { "level " + $0 }, joined(eras) { ListedPiece.Era(rawValue: $0)?.name ?? "" }, joined(sizes) { Self.lengths[$0].lowercased() }].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

extension Repertoire {
    func facts(_ work: ListedPiece) -> PieceOrder.Facts { .init(title: work.title, composer: list.composers[work.c].name, level: work.play, era: work.era?.rawValue, bars: work.bars) }
    func facts(_ bare: PieceList.Bare) -> PieceOrder.Facts { .init(title: bare.title, composer: list.composers[bare.c].name, level: bare.level) }
    func facts(_ own: OwnPiece) -> PieceOrder.Facts {
        let work = work(own.id)
        return .init(title: title(own), composer: composer(own), level: level(own), era: work?.era?.rawValue, bars: work?.bars)
    }
}
