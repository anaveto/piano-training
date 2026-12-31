import Foundation

/// A part of the practice that is worked on by itself, a little every day: single notes by ear, one kind of question, one rhythm, a way of playing
/// progressions, a group of Technique, a passage.
struct Area: Hashable, Identifiable {
    let subject: Subject
    /// Empty for a training that is not divided.
    let part: String
    var id: String { part.isEmpty ? subject.rawValue : "\(subject.rawValue).\(part)" }
    /// Under which training it stands, and whose minutes it counts for: an exercise made in Technique is practised like a passage.
    @MainActor var home: Subject { subject == .passages && Pieces.shared.isExercise(part) ? .technique : subject }
    /// Bars that the user added: they are practised every day, each by itself, whatever else had its turn.
    @MainActor var isOwn: Bool { subject == .passages && Pieces.shared.isOwn(part) }
    /// It never comes in automatic practice.
    @MainActor func isOff(_ settings: Settings) -> Bool { settings.practiceWithoutAreas.contains(id) || settings.practiceWithout.contains(home.rawValue) }

    @MainActor var name: String {
        switch subject {
        case .keys where part == Area.free: "Free tempo"
        case .notes where part.isEmpty: "Single notes"
        case .chords, .keys, .transposing: subject.title
        case .notes, .byEar, .shift, .theory: Quiz.Kind(rawValue: part)?.title ?? part
        case .rhythm: Skill.named[part]?.name ?? Ratio(part)?.name ?? part
        case .harmony: Voicing(rawValue: part)?.name ?? Style.Step(part: part)?.name ?? part
        case .solo: SoloWay(rawValue: part)?.name ?? part
        case .leads: LeadWay(rawValue: part)?.name ?? Style.Step(part: part)?.name ?? part
        case .spare: SpareStep(rawValue: part)?.name ?? part
        case .others: OthersStep(rawValue: part)?.name ?? part
        case .mistakes: Finding.Step(rawValue: part)?.name ?? part
        case .technique: part
        case .fingers: Fingering.Stage(rawValue: part)?.name ?? part
        case .passages: Pieces.shared.find(part + ":heart").map { $0.piece.name($0.excerpt) } ?? part
        case .performing: Performing.Step(rawValue: part)?.name ?? part
        }
    }

    /// What is trained in it.
    @MainActor var about: String? {
        switch subject {
        case .keys: part == Area.free ? "harder music than in time: it waits until each note is right" : "new music at your level, played in time"
        case .notes where part.isEmpty: "a note sounds, and you play it"
        case .chords: "a symbol such as Cm7 stands there, and you play the chord"
        case .transposing: "new music at your level, played in another key than it is written"
        case .notes, .byEar, .shift, .theory: Quiz.Kind(rawValue: part)?.details
        case .spare: SpareStep(rawValue: part)?.task()
        case .rhythm: Skill.named[part]?.about ?? Ratio(part)?.about
        case .harmony: Voicing(rawValue: part)?.details
        case .solo: SoloWay(rawValue: part)?.details
        case .mistakes: Finding.Step(rawValue: part)?.about
        case .performing: Performing.Step(rawValue: part)?.about
        case .others: OthersStep(rawValue: part)?.details
        case .fingers: Fingering.Stage(rawValue: part)?.task
        case .leads: LeadWay(rawValue: part)?.details
        case .technique: part == Area.dynamics ? "scales and exercises at an easy tempo, played loud, soft, louder or softer as the signs say" : Drill.Family(rawValue: part)?.about
        case .passages: Pieces.shared.isExercise(part) ? "an exercise that you made" : "a passage that you learn in “\(subject.title)”"
        }
    }

    /// The area of Technique whose exercises ask for a loudness, at an easy tempo.
    static let dynamics = "Dynamics"
    /// The area of Sight reading without a beat: harder music than in time.
    static let free = "free"
}

extension Course {
    /// The part of the training to which an item belongs.
    func part(of item: String) -> String {
        switch subject {
        case .chords, .keys, .transposing: ""
        case .notes: Quiz.kind(item)?.rawValue ?? ""
        case .leads: Self.part(way: Leads.group(item))
        case .byEar, .shift, .theory, .rhythm, .fingers, .passages, .spare, .mistakes, .others, .performing: String(item.prefix { $0 != ":" })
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
        case .byEar: item
        case .rhythm: isRatio(part(of: item)) ? "ratio" : part(of: item)
        case .transposing: String(item.prefix { $0 != ":" })
        case .keys: String(item.prefix { $0 != ":" })
        default: part(of: item)
        }
    }

    /// How firm what stands at each place of a list is, each weighing as much as it is `often` in music; where that was not counted, with the beginning, which comes
    /// most often, weighing most.
    static func weighed(_ shares: some Sequence<Double>, often: [Double] = []) -> Double {
        var sum = 0.0, all = 0.0
        for (place, share) in shares.enumerated() {
            let weight = often.isEmpty ? 1 / Double(place + 10) : often[place]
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
        if subject == .keys { return reader.map { max(0, $0 - 1) / 9 } ?? Self.weighed(path.map(share)) }
        if subject == .technique, part == Area.dynamics { return Self.weighed(Shades.all.map { min(1, Double(Shades.shared.marks[$0.id]?.streak ?? 0) / 3) }) }
        let ways = climbs ? exercises(in: part).filter { !$0.isOnce } : []
        let share = climbs ? Self.weighed(ways.map(strength), often: ways.compactMap(often)) : Self.weighed((members[part] ?? []).prefix(isEndless(part) ? 40 : .max).map(share))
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
        if subject == .keys && part == Area.free { return last(part) != nil }
        if subject == .technique && part == Area.dynamics { return !Shades.shared.marks.isEmpty || !trained.isEmpty }
        // A ratio that the check-up took as learned comes as a new one, or all of them would come at once.
        if climbs || subject == .rhythm && isRatio(part) && !isPlayed(part) { return last(part) != nil }
        return last(part) != nil || (members[part] ?? []).contains { self[$0].shown }
    }

    /// An exercise of it was begun today and is not put away: it is worked to its end before anything else.
    func isMidway(_ part: String) -> Bool {
        if climbs { return part != Area.dynamics && exercises(in: part).contains { isOpenToday($0) || smaller($0).map(isOpenToday) == true } }
        return begun(in: part) != nil
    }

    /// There is something to do in it today: something being learned, due, or new.
    func hasWork(_ part: String) -> Bool {
        if subject == .technique && part == Area.dynamics || subject == .keys && part == Area.free { return true }
        if climbs { return exercises(in: part).contains { isOpen($0) || smaller($0).map(isOpen) ?? false } }
        return (members[part] ?? []).contains { !isPutAway($0) && !isLater($0) && isReached($0) && !waits($0) && !isTooSoon($0) && (self[$0].stage != .known || self[$0].due <= today()) }
    }

    /// What is left of it today was learned and comes back: nothing new, and nothing that a right answer would bring further.
    func hasOnlyBack(_ part: String) -> Bool {
        if subject == .technique && part == Area.dynamics || subject == .keys && part == Area.free { return false }
        if climbs { return !exercises(in: part).contains { isOpen($0) && !isDone($0) || smaller($0).map(isOpen) ?? false } }
        return !(members[part] ?? []).contains { !isPutAway($0) && !later.contains($0) && (self[$0].stage == .learning ? self[$0].steps < needed($0) - 1 || self[$0].due <= today() : self[$0].stage == .waiting && hasKey($0)) }
    }

    /// The areas that can come now. Those at work that were not trained today; and the weakest of those that were not begun, `new` a day,
    /// while fewer than `most` of those at work are still weak, in Technique always. How weak it is the check-up has found; of equal ones the first of the path comes.
    /// `rank`: by what they stand in line, the smallest first: in how many days one should come again, by the days since it came. So the weakest come most often, and the
    /// firm ones now and then. How firm one is that never had a turn is only guessed: it has its first one among the weak. What goes wrong in music counts as not learned.
    /// What was begun today and is not put away goes before all, and so does what failed on its last day.
    func areas(new: Int, most: Int, since: Int? = nil) -> [(area: Area, strength: Double, isNew: Bool, waited: Int, rank: Double)] {
        open(new: new, most: most).map {
            let part = $0.area.part, waited = waited(part, since: $0.area.isOwn ? Pieces.shared.added(part) : since)
            let gap = gap(call(part) != nil ? 0 : $0.isNew ? min($0.strength, Self.weak) : $0.strength) * turns(part)
            return ($0.area, $0.strength, $0.isNew, waited, isMidway(part) || isAtWall(part) ? 0 : gap / Double(waited))
        }
    }

    /// The days since it was at work. What never had a turn waits since the first day of the practice, `since`; bars of the user's own since they were added.
    func waited(_ part: String, since: Int?) -> Int { max(1, today() - (last(part) ?? since.map { $0 - 1 } ?? today())) }
    /// The same of the training: since any of its areas was at work.
    func waited(since: Int?) -> Int { max(1, today() - (lastDay ?? since.map { $0 - 1 } ?? today())) }
    /// Nothing learned: every day; at the border of the weak ones: so many days as are set; the firmer, the longer.
    func gap(_ strength: Double) -> Double { 1 + strength / Self.weak * Double(max(1, settings.practiceGap) - 1) }

    /// How many turns of the usual length its last one took: what takes longer comes the more rarely, or it would leave no time for the others.
    func turns(_ part: String) -> Double { max(1, ahead(part) / Double(max(1, settings.practiceBlock) * 60)) }

    /// Keys of one of its exercises failed: they come again the next day, before all others.
    func isAtWall(_ part: String) -> Bool {
        subject == .technique && exercises(in: part).contains { Speeds.shared.failed($0.id, $0.keys) && !isDone($0) && (isOpen($0) || smaller($0).map(isOpen) ?? false) }
    }

    private func open(new: Int, most: Int) -> [(area: Area, strength: Double, isNew: Bool)] {
        let every = parts.filter { !Area(subject: subject, part: $0).isOff(settings) }, own = every.filter(isOwn), wanted = every.filter { !isOwn($0) }, open = wanted.filter { !isTrained($0) && hasWork($0) }
        // Of the user's own all come, however many are new or weak.
        let work = (own.filter { !isTrained($0) && hasWork($0) } + open.filter { isAtWork($0) || call($0) != nil }).map { (Area(subject: subject, part: $0), strength($0), false) }
        let fresh = begunToday < new ? open.filter { !isAtWork($0) && call($0) == nil } : []
        // The groups of Technique and whole tunes take months: others stand beside them, or most would not come for weeks. Single notes stand beside the chords.
        guard let first = fresh.first, subject == .technique || wanted.filter({ isAtWork($0) && strength($0) < Self.weak && !(subject == .notes && $0.isEmpty) && !isEndless($0) }).count < most else { return work }
        // Where it goes item by item, nothing was shown of these yet.
        let next = climbs || subject == .keys ? fresh.map { (part: $0, strength: strength($0)) }.min { ($0.strength * 100).rounded() < ($1.strength * 100).rounded() }! : (part: first, strength: 0)
        return work + [(Area(subject: subject, part: next.part), next.strength, true)]
    }

    /// Below this an area at work is weak.
    static let weak = 0.25
}
