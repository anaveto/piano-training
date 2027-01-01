import Foundation

// What may be chosen on the pages before Progressions, Lead sheets, Rhythm and Technique, and what a tap there makes of it
// (HarmonyView.swift, LeadView.swift, RhythmView.swift, TechniqueView.swift).

/// The progressions of one group, the most frequent ones first, with one button for all of them.
struct ProgressionRow {
    let all: [Progression]
    private let ids: Set<String>

    init(_ group: Progression.Group, _ source: ChordSource) {
        all = Progression.order(source).filter { $0.group == group }
        ids = Set(all.map(\.id))
    }

    func button(_ chosen: Set<String>) -> String { ids.isSubset(of: chosen) ? "None" : "All" }
    func turned(_ chosen: Set<String>) -> Set<String> { ids.isSubset(of: chosen) ? chosen.subtracting(ids) : chosen.union(ids) }
}

extension Progression {
    /// The numerals of a long one do not fit beside its name.
    var chip: String { title.count > 24 ? name ?? title : label }
}

extension Settings {
    /// A left hand that was taken from a piece goes, from Progressions and from Lead sheets.
    mutating func remove(_ hand: Accompaniment) {
        harmony.own.removeAll { $0.id == hand.id }
        if harmony.chosenOwn == hand.id { harmony.chosenOwn = nil }
        if leads.accompaniment == hand.id { leads.accompaniment = nil }
    }
}

extension LeadBook {
    /// The tunes of the chosen styles in which the word stands, by their titles.
    func found(_ own: Leads, _ search: String) -> [Tune] {
        tunes.filter { (own.styles.isEmpty || !own.styles.isDisjoint(with: $0.styles)) && (search.isEmpty || $0.title.localizedStandardContains(search) || $0.by.localizedStandardContains(search)) }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }
}

extension Tune {
    /// Who made it, and when, as far as that is known.
    var byline: String { [by, year ?? ""].filter { !$0.isEmpty }.joined(separator: ", ") }
}

extension Leads {
    /// A key by its signs, as short as it stands on the button.
    static func chip(_ sharps: Int) -> String { sharps == 0 ? "–" : "\(abs(sharps))\(sharps > 0 ? "♯" : "♭")" }
}

extension Rhythm {
    static let pairs = [(3, 2), (2, 3), (4, 3), (3, 4), (5, 3), (3, 5), (5, 4), (4, 5), (7, 4), (4, 7), (8, 3), (3, 8), (11, 12), (22, 12)].map { Ratio(right: $0, left: $1) }
    func isOn(_ pair: Ratio) -> Bool { ratio.right == pair.right && ratio.left == pair.left }
    /// Very many notes have the time of a whole bar.
    mutating func take(_ pair: Ratio) { ratio = Ratio(right: pair.right, left: pair.left, beats: pair.right > 10 ? 4 : 1) }

    /// In a real piece the other hand has its own notes, and not the beat.
    var handsInPiece: Hands { hands.alone == nil ? .both : hands }

    /// What is chosen and stands in no real piece.
    var lacking: String? { on == .pieces ? Self.lacking(inPieces.lacking.compactMap { id in Skill.named[id]?.name ?? Ratio(id)?.name }, hand: chosenHands.alone) : nil }
    static func lacking(_ names: [String], hand: Int?) -> String? {
        guard let last = names.last else { return nil }
        return "No real piece here has \(names.count == 1 ? last : names.dropLast().joined(separator: ", ") + " or " + last)" + (hand.map { [" in the right hand.", " in the left hand."][$0] } ?? ".")
    }

    var allMetres: [Metre] { Metre.common + own }
    /// Put together by the player: it is there from now on, and chosen.
    mutating func add(_ metre: Metre) {
        if !allMetres.contains(metre) { own.append(metre) }
        metres.insert(metre)
    }
    mutating func removeOwn() {
        metres.subtract(own)
        own = []
    }
}

extension Metre {
    /// While it is put together.
    var draft: String { groups.isEmpty ? "Tap the groups" : name }
    var isFull: Bool { beats > 20 }
}

/// Which lists stand on the page before Rhythm; `isAll`: also those that do not come as things are.
struct RhythmLists: Equatable {
    var skills = true, ratios = true, metres = true
}
extension Settings {
    func rhythmLists(isAll: Bool) -> RhythmLists {
        if isAll { return RhythmLists() }
        if autoRhythm { return RhythmLists(skills: rhythm.chosen, ratios: rhythm.chosen, metres: false) }
        return RhythmLists(skills: rhythm.kind != .against, ratios: false, metres: rhythm.kind != .against)
    }
}

extension Technique {
    /// Ways of playing that go with at least one of the chosen materials.
    var possible: Set<Drill.Form> { Set(Material.all.filter { materials.contains($0.id) }.flatMap(Drill.forms)) }
    /// The short finger patterns, the player's own ones, and Hanon's.
    var allPatterns: [Pattern] { Pattern.short + patterns.sorted().compactMap { id in Pattern.ready.contains { $0.id == id } ? nil : Pattern.named(id) } + Pattern.hanon }
    /// Of the four notes in every order there are always four: the one that was chosen first makes room.
    mutating func take(note: Int) {
        guard !drill.four.contains(note) else { return }
        drill.four = Array((drill.four + [note]).suffix(4))
    }
}

extension Pattern {
    /// "1 3 2 4", "1,3,2,4" or "1324"; nothing while it is none.
    static func typed(_ text: String) -> Pattern? { named("p" + text.filter { !" ,-".contains($0) }) }
}
