import Foundation

/// A part of the practice that is worked on by itself, a little every day: single notes by ear, one kind of question, one rhythm, a way of playing
/// progressions, a group of Technique, a passage.
struct Area: Hashable, Identifiable {
    let subject: Subject
    /// Empty for a training that is not divided.
    let part: String
    var id: String { part.isEmpty ? subject.rawValue : "\(subject.rawValue).\(part)" }

    @MainActor var name: String {
        switch subject {
        case .keys where part == Area.free: "Free tempo"
        case .notes where part.isEmpty: "Single notes"
        case .chords, .keys: subject.title
        case .notes, .byEar, .shift, .theory: Quiz.Kind(rawValue: part)?.title ?? part
        case .rhythm: Skill.named[part]?.name ?? Ratio(part)?.name ?? part
        case .harmony: Voicing(rawValue: part)?.name ?? Style.Step(part: part)?.name ?? part
        case .solo: SoloWay(rawValue: part)?.name ?? part
        case .leads: LeadWay(rawValue: part)?.name ?? Style.Step(part: part)?.name ?? part
        case .spare: SpareStep(rawValue: part)?.name ?? part
        case .mistakes: Finding.Step(rawValue: part)?.name ?? part
        case .technique: part
        case .passages: Pieces.shared.find(part + ":heart").map { $0.piece.name($0.excerpt) } ?? part
        }
    }

    /// The area of Technique whose exercises ask for a loudness, at an easy tempo.
    static let dynamics = "Dynamics"
    /// The area of Sight reading where the music waits for the notes: harder music than in time.
    static let free = "free"
}

extension Course {
    /// The part of the training to which an item belongs.
    func part(of item: String) -> String {
        switch subject {
        case .chords, .keys: ""
        case .notes: Quiz.kind(item)?.rawValue ?? ""
        case .leads: Self.part(way: Leads.group(item))
        case .byEar, .shift, .theory, .rhythm, .passages, .spare, .mistakes: String(item.prefix { $0 != ":" })
        case .harmony, .solo: item.split(separator: ":").dropFirst().first.map(String.init).map(Self.part(way:)) ?? ""
        case .technique: Drill.split(item).flatMap { Drill($0.group)?.family.rawValue } ?? ""
        }
    }

    /// The rhythms of a style have one part together.
    private static func part(way: String) -> String { Style.named[way]?.step.part ?? way }

    /// What the check-up asks about one by one: a kind of chord, or all of them over another bass note; notes by their octave, the first one, up to C5, by
    /// its colour; what sounds together in one hand, in two, and bars of pieces; all ratios of the two hands; else the area.
    func kind(of item: String) -> String {
        switch subject {
        case .chords: item.contains("|") ? "|" : String(item.drop { $0 != ":" }.dropFirst())
        case .notes: Int(item).map { $0 == 72 ? "5" : "\($0 / 12)" + ($0 / 12 == 5 && [1, 3, 6, 8, 10].contains($0 % 12) ? "b" : "") } ?? String(item.prefix { $0 != ":" })
        case .rhythm: isRatio(part(of: item)) ? "ratio" : part(of: item)
        case .keys: String(item.prefix { $0 != ":" })
        default: part(of: item)
        }
    }

    /// How firm what stands at each place of a list is, with its beginning, which comes most often in music, weighing most.
    static func weighed(_ shares: some Sequence<Double>) -> Double {
        var sum = 0.0, all = 0.0
        for (place, share) in shares.enumerated() {
            let weight = 1 / Double(place + 10)
            (sum, all) = (sum + weight * share, all + weight)
        }
        return all == 0 ? 0 : sum / all
    }

    /// How much of an item is there: the steps done, and all once it is known. While it is overdue it fades, by half in twice its distance.
    private func share(_ item: String) -> Double {
        let state = self[item]
        switch state.stage {
        case .waiting: return 0
        case .learning: return min(1, Double(state.steps) / Double(max(1, needed(item))))
        case .known: return pow(2, -Double(max(0, today() - state.due)) / Double(2 * max(1, state.gap)))
        }
    }

    /// How firm a part is, 0 to 1: this is by what the areas are compared. What was not trained for long fades by two per cent a day.
    func strength(_ part: String) -> Double {
        if subject == .keys, part == Area.free { return (freeLevel - 1) / 9 * pow(0.98, Double(max(0, today() - (trained[part] ?? today()) - 1))) }
        if subject == .keys { return levels.isEmpty ? Self.weighed(path.map(share)) : max(0, levels.values.reduce(0, +) / Double(levels.count) - 1) / 9 }
        if subject == .technique, part == Area.dynamics { return Self.weighed(Shades.all.map { min(1, Double(Shades.shared.marks[$0.id]?.streak ?? 0) / 3) }) }
        let share = climbs ? Self.weighed(exercises(in: part).filter { !$0.isOnce }.map(strength)) : Self.weighed((members[part] ?? []).prefix(isEndless(part) ? 40 : .max).map(share))
        var own = share * pow(0.98, Double(max(0, today() - (trained[part] ?? today()) - 1)))
        // What goes wrong in music is weak, however firm it is by itself.
        if call(part) != nil { own = min(own, Self.weak - 0.01) }
        // A ratio such as 3 against 2 that the check-up took as learned and that was never played is no firmer than the weakest one that was.
        guard subject == .rhythm, isRatio(part), !isPlayed(part) else { return own }
        return min(own, parts.filter { isRatio($0) && isPlayed($0) }.map(strength).min() ?? own)
    }

    /// Whole tunes by ear: hundreds, of which the first forty are a repertoire.
    private func isEndless(_ part: String) -> Bool { hasWholes && Quiz.isWhole(part) }

    private func isRatio(_ part: String) -> Bool { members[part]?.first.flatMap(Rhythm.split)?.ratio != nil }
    private func isPlayed(_ part: String) -> Bool { members[part]?.contains(where: wasPlayed) ?? false }

    /// The same of the whole training.
    var strength: Double { parts.count == 1 ? strength(parts[0]) : Self.weighed(parts.map(strength)) }

    /// Something of it was begun, and it is not all firm.
    func isAtWork(_ part: String) -> Bool {
        if subject == .keys && part == Area.free { return trained[part] != nil }
        if subject == .technique && part == Area.dynamics { return !Shades.shared.marks.isEmpty || !trained.isEmpty }
        // A ratio that the check-up took as learned comes as a new one, or all of them would come at once.
        if climbs || subject == .rhythm && isRatio(part) && !isPlayed(part) { return trained[part] != nil }
        return trained[part] != nil || (members[part] ?? []).contains { self[$0].shown }
    }

    /// There is something to do in it today: something being learned, due, or new.
    func hasWork(_ part: String) -> Bool {
        if subject == .technique && part == Area.dynamics || subject == .keys && part == Area.free { return true }
        if climbs { return exercises(in: part).contains { isOpen($0) || smaller($0).map(isOpen) ?? false } }
        return (members[part] ?? []).contains { !isPutAway($0) && !isLater($0) && isReached($0) && !waits($0) && !isTooSoon($0) && (self[$0].stage != .known || self[$0].due <= today()) }
    }

    /// The areas that can come now. Those at work that were not trained today, each by itself; and the weakest of those that were not begun, `new` a day,
    /// while fewer than `most` of those at work are still weak. How weak it is the check-up has found; of equal ones the first of the path comes.
    /// `rank`: by what they stand in line, the strength. But the weak ones take turns: what waited longest goes first, or on short days the
    /// others would never come.
    func areas(new: Int, most: Int) -> [(area: Area, strength: Double, isNew: Bool, rank: Double)] {
        let all = open(new: new, most: most), weak = all.filter { $0.strength < Self.weak }, ranks = weak.map(\.strength).sorted()
        let turns = weak.sorted { (trained[$0.area.part] ?? -1, $0.strength) < (trained[$1.area.part] ?? -1, $1.strength) }
        return zip(turns, ranks).map { ($0.area, $0.strength, $0.isNew, $1) } + all.filter { $0.strength >= Self.weak }.map { ($0.area, $0.strength, $0.isNew, $0.strength) }
    }

    private func open(new: Int, most: Int) -> [(area: Area, strength: Double, isNew: Bool)] {
        let wanted = parts.filter { !settings.practiceWithoutAreas.contains(Area(subject: subject, part: $0).id) }, open = wanted.filter { !isTrained($0) && hasWork($0) }
        let work = open.filter { isAtWork($0) || call($0) != nil }.map { (Area(subject: subject, part: $0), strength($0), false) }
        let fresh = begunToday < new ? open.filter { !isAtWork($0) && call($0) == nil } : []
        // The exercises of Technique and whole tunes take months: after five days others are begun beside them. The loudness stands beside all of it, and so do single notes.
        func isInTheWay(_ part: String) -> Bool { isAtWork(part) && strength(part) < Self.weak && !(subject == .notes && part.isEmpty) && !((subject == .technique || isEndless(part)) && (turns(part) >= 5 || part == Area.dynamics)) }
        guard let first = fresh.first, wanted.filter(isInTheWay).count < most else { return work }
        // Where it goes item by item, nothing was shown of these yet.
        let next = climbs || subject == .keys ? fresh.map { (part: $0, strength: strength($0)) }.min { ($0.strength * 100).rounded() < ($1.strength * 100).rounded() }! : (part: first, strength: 0)
        return work + [(Area(subject: subject, part: next.part), next.strength, true)]
    }

    /// Below this an area at work is weak.
    private static let weak = 0.25
}
