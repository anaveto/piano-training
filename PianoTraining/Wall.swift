import Foundation

/// A tempo that an exercise does not get past, though all is clean below it: how it is told from too little practice, where it stops, what to change there, and the days after that.
/// What the app hears is a place; it never says why it stops there.
struct Wall: Codable, Equatable {
    /// When there is one, and what comes then. Per cent, but for turns and days.
    struct Rule: Codable, Equatable {
        var isOn = true
        /// In so many turns of an exercise, however many days lie between them, the fastest clean tempo has risen by less than this.
        var turns = 7, gain = 3
        /// In so many of them it broke at the same place, at this share of the wall or faster.
        var days = 5, near = 90
        /// Below this share of the wall so many of 100 tries were clean: it is learned.
        var below = 85, clean = 85
        /// The wall is below this share of the goal: it is not nearly done.
        var share = 97
        /// Of the wall: how fast the groups of the trial are, where both ways begin, and how fast the whole comes meanwhile.
        var trial = 115, slow = 60, cap = 85
        /// Clean ones with each way at each tempo; the days on which the place has to be clean at the tempo of the trial; the turns that are left out after changes that did not help.
        var again = 3, sure = 2, rest = 14
    }

    /// What was played of an exercise in one key on a day: the tempos that were clean, and for each time that was not [tempo, place, hand, place, hand…].
    struct Turn: Codable, Equatable {
        let day: Int
        var clean: [Int] = [], missed: [[Int]] = []
        /// In the key of the day: the tempo that its level asked for.
        var goal: Int?
    }

    /// `seldom`: every change that there is for it was tried. `past`: it was got over, and what helped is kept.
    enum Step: String, Codable { case trial, ways, groups, whole, rest, seldom, past }
    /// `all`: no place is slower than the rest.
    enum Answer: String, Codable { case place, joining, all }
    /// One thing that is done in another way: a movement, or other fingers.
    struct Change: Codable, Equatable { let kind: Kind; var fingers: Fingering.Numbers? }

    /// Of an exercise whose notes are others each time it is 100, or 100 and its place (Drill.shape).
    let key: Int
    /// The tempo of it, and the note, chord or time at which it broke most often, with the hand; 2 for both.
    let tempo: Int, place: Int, hand: Int
    var step = Step.trial
    /// The next step comes on this day; only turns after `since` tell of a new wall.
    var due: Int, since: Int
    /// The days from one time that the place comes to the next, where it is not every day: in the key of the day the whole exercise comes between them.
    var every: Int?
    var answer: Answer?
    /// The group in which it stops, in ticks, and the step from note to note: which moment of the hand it goes to.
    var ticks: [Int]?, at: Int?, side: Int?
    var kinds: [Kind] = []
    /// The changes that there are for it, one after the other: which of them is compared now or was last, the one that was better, and its words.
    var table: [Change] = [], change = 0, kept: Int?, words: String?
    /// Over how many octaves the exercise went at the trial: on a keyboard that has fewer keys the wall waits.
    var octaves: Int?
    /// The fingers of this group, where the exercise has none of its own.
    var fingers: Fingering.Numbers?
    /// The bars or notes of the trial, where an exercise has other ones each time: the days after it take the same.
    var bars: RhythmExercise.Bars?, drawn: Drill.Drawn?
    /// The days on which the place was clean at the tempo of the trial.
    var sure: [Int] = []
    var hasRested = false
    /// The player was told of the rest, or that it comes seldom.
    var isSaid = true

    init(key: Int, tempo: Int, place: Int, hand: Int, day: Int) { (self.key, self.tempo, self.place, self.hand, due, since) = (key, tempo, place, hand, day, day) }

    /// Ticks from one place to the next in a passage; in an exercise each of its notes or chords is one.
    static let grid = 120
    /// So many turns of each exercise are kept.
    static let kept = 60
    /// In the key of the day an exercise comes once a day at most: the place on one day, all of it on the next.
    static let everyInKeys = 2

    /// The usual number of days from one turn to the next: one for who plays it every day, three for who plays it every third day. A holiday does not change it.
    static func gap(_ days: [Int]) -> Int {
        let between = zip(days.dropFirst(), days).map { $0 - $1 }.sorted()
        return max(1, between.isEmpty ? 1 : between[between.count / 2])
    }

    // MARK: Is it one?

    /// An exercise whose notes are others each time has few places, and by chance alone one of them comes often: `share` says how often. Those that are up to `near` apart count as one.
    struct Odds {
        var near = 0
        let share: (Int) -> Double
        static func among(_ places: Int) -> Odds { .init { _ in 1 / Double(max(1, places)) } }
    }

    /// By the turns up to now; `best`: the fastest clean tempo ever before them. Nothing as long as one of the four conditions does not hold.
    static func found(_ turns: [Turn], since: Int = .min, best: Int = 0, goal: Int, odds: Odds? = nil, _ rule: Rule) -> (tempo: Int, place: Int, hand: Int)? {
        let own = turns.filter { $0.day > since }.suffix(max(2, rule.turns)), old = turns.filter { $0.day < own.first?.day ?? 0 }
        guard rule.isOn, own.count == max(2, rule.turns) else { return nil }
        let before = max(best, old.flatMap(\.clean).max() ?? 0), now = own.flatMap(\.clean).max() ?? 0, wall = max(before, now)
        // It still grows, or it is nearly done.
        guard before > 0, 100 * now < (100 + rule.gain) * before, 100 * wall < rule.share * goal else { return nil }
        // Not learned yet.
        let slow = Double(rule.below * wall) / 100, clean = own.flatMap(\.clean).filter { Double($0) <= slow }.count, all = clean + own.flatMap(\.missed).filter { Double($0[0]) <= slow }.count
        guard all == 0 || 100 * clean >= rule.clean * all else { return nil }
        // Slips fall anywhere.
        let broken = own.map { turn in turn.missed.filter { 100 * $0[0] > rule.near * wall }.map(places) }, near = odds?.near ?? 1
        func days(_ place: Int) -> Int { broken.filter { $0.contains { $0.contains { abs($0.place - place) <= near } } }.count }
        func times(_ place: Int) -> Int { broken.joined().filter { $0.contains { abs($0.place - place) <= (odds == nil ? 0 : near) } }.count }
        guard let top = Set(broken.joined().joined().map(\.place)).max(by: { (days($0), times($0), -$0) < (days($1), times($1), -$1) }), days(top) >= rule.days else { return nil }
        // Half way from what chance gives it to all of them.
        if let share = odds?.share(top) { guard share < 1, Double(2 * times(top)) >= (1 + share) * Double(broken.joined().count) - 1e-9 else { return nil } }
        let hands = broken.joined().joined().filter { abs($0.place - top) <= near }.map(\.hand), left = Double(hands.reduce(0, +)) / Double(hands.count)
        return (wall, top, left < 0.2 ? 0 : left > 0.8 ? 1 : 2)
    }
    private static func places(_ missed: [Int]) -> [(place: Int, hand: Int)] { stride(from: 1, to: missed.count - 1, by: 2).map { (missed[$0], missed[$0 + 1]) } }

    // MARK: What comes next

    /// Something is to be done for it, beside the exercise itself.
    var isAtWork: Bool { [.trial, .ways, .groups].contains(step) }
    func isDue(_ day: Int) -> Bool { !isSaid || isAtWork && due <= day }
    var days: Int { every ?? 1 }
    /// Something was done for it on this day.
    func isWorked(on day: Int) -> Bool { since == day || step == .ways && due == day || step == .groups && due == day + days }
    /// The whole exercise goes no faster meanwhile: it stays clean, and is not learned wrongly.
    func most(_ goal: Int, _ rule: Rule) -> Int { isAtWork ? max(Climb.slowest, min(goal, tempo * rule.cap / 100)) : goal }
    /// The tempo that the place has to reach.
    func top(_ rule: Rule) -> Int { tempo * rule.trial / 100 }

    mutating func answered(_ result: Trial, _ day: Int) {
        (answer, step, due) = (result.answer, .ways, day)
    }

    /// Both ways were played. The new one is kept; or a second one is compared at once; else the place is practised as it was. What is changed in all of it needs no place by itself.
    mutating func compared(isBetter: Bool, words: String, _ day: Int) {
        if isBetter { (kept, self.words) = (change, words) } else if answer != .all, change == 0, table.count > 1 { return change = 1 }
        if answer == .all { (step, since) = (.whole, day) } else { (step, due) = (.groups, day + days) }
    }

    /// The place was played by itself, and was clean up to this tempo.
    mutating func played(_ reached: Int, _ rule: Rule, _ day: Int) {
        if 100 * reached >= 99 * top(rule), !sure.contains(day) { sure.append(day) }
        if sure.count >= rule.sure { (step, since) = (.whole, day) } else { due = day + days }
    }

    /// The whole of it is clean at this tempo.
    mutating func passed(_ reached: Int, _ rule: Rule) {
        if 100 * reached >= (100 + rule.gain) * tempo { step = .past }
    }

    /// It stands at the same tempo again. The second change comes, then a rest, and after each rest one more change until none is left; of what is changed in all of it each one has a rest after it.
    /// Then it comes seldom, and when it stands once more, a new trial begins. `gap`: the usual days from one turn to the next.
    mutating func again(_ rule: Rule, _ day: Int, gap: Int) {
        (since, sure) = (day, [])
        if change + 1 < table.count, hasRested || change == 0 && answer != .all { (change, step, due, hasRested) = (change + 1, .ways, day, false) }
        else if !hasRested { (hasRested, step, due, isSaid) = (true, .rest, day + rule.rest * gap, false) } else { (step, due, isSaid) = (.seldom, day + max(2, rule.turns) * gap, false) }
    }
    /// What was changed helped at its place, and now it stands at another one. `inKeys`: it comes in another key each time.
    func isElsewhere(_ next: Wall, near: Int, inKeys: Bool = false) -> Bool { !inKeys && key != next.key || kept != nil && answer != .all && abs(place - next.place) > near }
    /// The days for which it stays away: of the rest, and later from one time to the next.
    var away: Int { max(1, due - since) }
}

// MARK: The trial

extension Wall {
    /// Each group of the exercise by itself, a beat and the first note after it, twice at the most. One place, or two, fail: it stops there, and each hand plays that group alone. None fails:
    /// it is the joining. More: no place is slower than the rest. Where the notes are others each time many groups have the same place: it stops there if two of three faults are at it.
    struct Trial: Equatable {
        /// From the first to the last tick at which something is struck.
        let groups: [ClosedRange<Int>]
        /// Which place each tick of a hand is, where a place comes in many groups; those up to `near` apart are one.
        let places: [[Int: Int]]?, near: Int
        /// Those in which both hands play.
        let both: Set<Int>
        private(set) var tries: [[Bool]]
        /// The moment of a group at which it went wrong first, with the hand.
        private(set) var faults: [Int: [Fault]] = [:]
        struct Fault: Equatable { let tick: Int, hand: Int }
        /// Each hand by itself, in the group that failed.
        private(set) var alone: [[Bool]] = [[], []]

        init(_ groups: [ClosedRange<Int>], both: Set<Int>, places: [[Int: Int]]? = nil, near: Int = 0) { (self.groups, self.both, self.places, self.near, tries) = (groups, both, places, near, groups.map { _ in [] }) }

        private static func isOpen(_ tries: [Bool]) -> Bool { !tries.contains(true) && tries.count < 2 }
        /// The next group, and the hand that plays it alone.
        var next: (group: Int, hand: Int?)? {
            if let group = tries.firstIndex(where: Self.isOpen) { return (group, nil) }
            guard answer == .place, let group = failed.first?.first, both.contains(group), let hand = alone.firstIndex(where: Self.isOpen) else { return nil }
            return (group, hand)
        }
        mutating func count(_ isClean: Bool, _ fault: Fault?) {
            guard let (group, hand) = next else { return }
            if let hand { return alone[hand].append(isClean) }
            tries[group].append(isClean)
            if !isClean, let fault { faults[group, default: []].append(fault) }
        }

        var played: Int { tries.filter { !Self.isOpen($0) }.count }
        private var broken: [Int] { tries.indices.filter { tries[$0] == [false, false] } }
        /// The groups that failed, those beside each other as one; where a place comes in many of them, those that failed at it.
        var failed: [[Int]] {
            if let places {
                func place(_ fault: Fault) -> Int? { places[fault.hand][fault.tick] }
                let all = broken.flatMap { faults[$0] ?? [] }.compactMap(place)
                func times(_ own: Int) -> (near: Int, exact: Int) { (all.filter { abs($0 - own) <= near }.count, all.filter { $0 == own }.count) }
                guard let top = Set(all).max(by: { (times($0).near, times($0).exact, -$0) < (times($1).near, times($1).exact, -$1) }), 3 * times(top).near >= 2 * all.count else { return [] }
                return broken.filter { faults[$0]?.compactMap(place).contains { abs($0 - top) <= near } == true }.map { [$0] }
            }
            return broken.reduce(into: []) { out, group in if out.last?.last == group - 1 { out[out.count - 1].append(group) } else { out.append([group]) } }
        }
        var answer: Answer {
            if broken.isEmpty { return groups.count > 1 ? .joining : .all }
            return !failed.isEmpty && (places != nil || failed.count < 3 && failed.allSatisfy { $0.count < 3 }) ? .place : .all
        }
        /// The hand that fails alone; 2 where each of them can do it, and it is the two together.
        func hand(_ usual: Int) -> Int {
            guard let group = failed.first?.first, both.contains(group) else { return usual }
            let bad = [0, 1].filter { alone[$0] == [false, false] }
            return bad.count == 1 ? bad[0] : bad.isEmpty ? 2 : usual < 2 ? usual : 0
        }
    }

    /// The groups of an exercise: from a beat to the first note after the next one. Two beats or more where a beat has few notes, or where there would be too many.
    static func groups(_ moments: [[Fingering.Moment]], beat: Int) -> [ClosedRange<Int>] {
        let ticks = Set(moments.joined().map(\.tick)).sorted()
        guard let first = ticks.first, let last = ticks.last, first < last else { return [] }
        var size = max(60, beat)
        while size < last, ticks.count * size < 3 * (last - first) || (last - first) / size >= 12 { size *= 2 }
        return groups(moments, at: Array(stride(from: first / size * size, to: last, by: size)))
    }
    /// From each of these ticks to the first note after the next one.
    static func groups(_ moments: [[Fingering.Moment]], at edges: [Int]) -> [ClosedRange<Int>] {
        let ticks = Set(moments.joined().map(\.tick)).sorted()
        return edges.indices.compactMap { index in
            let to = index + 1 < edges.count ? edges[index + 1] : Int.max, own = ticks.filter { $0 >= edges[index] && $0 < to }
            guard let start = own.first, let end = ticks.first(where: { $0 >= to }) ?? (own.count > 1 ? own.last : nil) else { return nil }
            return start...end
        }
    }
}

// MARK: What stands there

extension Wall {
    /// What the hand has to do from one note to the next, the rarest first: it says most. The last two say how the parts fit together.
    enum Kind: String, Codable, CaseIterable {
        case octaves, chords, shake, leap, turn, same, wide, direction, black, fingers, joining, together
        /// Of a rhythm, where no movement is named; from one chord to the next, where they share keys; and at any place other groups than those that are written.
        case beat, common, grouped

        /// A hand can be drawn for it.
        var isDrawn: Bool { ![.together, .beat, .common, .grouped].contains(self) }
        /// How it is tried before it is played at speed.
        var steps: [String] {
            switch self {
            case .grouped: ["Only one group, up to the beat, and stop there.", "Group after group, with a rest on each beat.", "All of it slowly, without the rests."]
            case .beat: ["Say it in time, without the piano.", "Only the last notes before the strong beat, and that beat.", "The whole group, slowly."]
            case .common: ["Hold the keys that both chords have, let go of the others, and touch the new ones without a sound.", "The two chords, slowly, as often as you like.", "The same without looking at your hand."]
            default: ["Only the movement, two notes long: on the closed lid, or in the air.", "The same two notes on the keys.", "The whole group, slowly. The movement may be larger than it will be later."]
            }
        }
        /// "The hand turns there."
        var text: String {
            switch self {
            case .octaves: "Octaves follow each other there."
            case .chords: "Several notes at once follow each other there."
            case .shake: "Two notes go to and fro there."
            case .leap: "The hand leaps there."
            case .turn: "The hand turns there: the thumb goes under, or a finger over it."
            case .same: "The same key comes again there."
            case .wide: "It is a wide step."
            case .direction: "The line turns round there."
            case .black: "It goes from a white key to a black one, or back."
            case .fingers: "Neighbouring fingers play neighbouring keys there."
            case .joining: "Each group goes by itself. It stops where one group goes over into the next."
            case .together: "Each hand can do it alone. It stops where both play together."
            case .beat: "It is the same place in other bars, too."
            case .common: "The two chords share a key."
            case .grouped: "The notes go from beat to beat there."
            }
        }
        /// What to do in another way.
        var change: String {
            switch self {
            case .octaves: "Take 1 and 5 for every octave, on black keys, too; other teachers take 4 there. The hand goes in one curve over the whole group, instead of up and down for each octave."
            case .chords: "Between two chords the hand lets go for a moment."
            case .shake: "Forearm and finger turn to the same side, a little. The turn plays the note, not the finger alone."
            case .leap: "The note before the leap sends the hand off: play it to its end, and look at the key where you will land before you go. It is the last note of its group; the next group begins where you land."
            case .turn: "The thumb does not reach under the hand. It stays behind the finger that plays, and the arm carries the hand on, until the thumb is over its key. Where a finger goes over the thumb, the thumb stays on its key like a hinge, and the hand turns over it to its new place."
            case .same: "Another finger each time the key comes again: begin the group with the thumb, 1 3 2 or 1 4 3 2."
            case .wide: "The hand does not stay open. It closes after each note and moves to the next one. The wide step lies between two groups, not inside one."
            case .direction: "The group ends on the note where the line turns, and the next one begins there."
            case .black: "The hand goes in towards the black keys before a short finger needs one, and out again after it."
            case .fingers: "The arm stands behind the finger that plays. Hand and forearm turn a little towards it together, without a bend at the wrist. The group ends on the next beat."
            case .joining: "Play each group with the first note of the next one. Touch that last key without a sound first; then play it and go on from there."
            case .together: "Play only the notes that fall together, with both hands; then all the others with them."
            case .beat: "The group does not begin on the strong beat: it goes there. Say its notes aloud up to the next strong beat, with the weight on that one, then play them like that."
            case .common: "The keys that both chords have stay down. Only the others move, each to the nearest key of the next chord."
            case .grouped: "The groups do not begin on the beat. Each one begins with the note after it and goes to the next beat. Hear it in these groups, and play it like that."
            }
        }
        /// The same in a few words, for the line above the exercise.
        var short: String {
            switch self {
            case .octaves: "one curve over the octaves"
            case .chords: "the hand lets go between the chords"
            case .shake: "forearm and finger turn together"
            case .leap: "the note before the leap sends the hand off"
            case .turn: "the thumb stays behind the finger that plays"
            case .same: "another finger each time the key comes again"
            case .wide: "the hand closes after each note"
            case .direction: "a new group where the line turns"
            case .black: "in before the black key, out after it"
            case .fingers: "the arm stands behind the finger that plays"
            case .joining: "each group goes on to the first note of the next"
            case .together: "first the notes that fall together"
            case .beat: "the group goes on to the next strong beat"
            case .common: "common keys stay, the others go to the nearest key"
            case .grouped: "each group goes to the next beat"
            }
        }
        /// How it is noticed without the app.
        var sign: String {
            switch self {
            case .octaves: "The wrist is loose after the group."
            case .chords: "All notes of a chord sound at once."
            case .shake: "Both notes are equally loud."
            case .leap: "The note where you land is no louder than the one before."
            case .turn: "The thumb’s note is no louder than the others."
            case .same: "Each time the key is up before it goes down again."
            case .wide: "Between the two notes the hand feels small."
            case .direction: "The note where it turns has no accent of its own."
            case .black: "No finger has to bend to find its key."
            case .fingers: "The note of each finger is as loud as the others."
            case .joining: "No gap is heard at the beat."
            case .together: "Both hands sound like one key."
            case .beat: "The next strong beat comes by itself."
            case .common: "No gap is heard between the chords."
            case .grouped: "The note on the beat is where you arrive, not where you begin."
            }
        }
        /// Where it was looked up, and by whom: most of it Neil Stannard, who studied with Dorothy Taubman.
        var source: (name: String, page: URL) {
            let (name, page) = switch self {
            case .turn: ("Neil Stannard, pianotechniques.org", "https://www.pianotechniques.org/2015/07/speed-at-piano.html")
            case .same: ("Neil Stannard, pianotechniques.org", "https://www.pianotechniques.org/2013/07/fingering-repost.html")
            case .direction, .joining, .wide: ("Neil Stannard, pianotechniques.org", "https://www.pianotechniques.org/2011/07/on-grouping-notes.html")
            case .octaves, .fingers: ("Neil Stannard, pianotechniques.org", "https://www.pianotechniques.org/2026/12/weak-fourth-finger-and-what-about.html")
            case .leap: ("Neil Stannard, pianotechniques.org", "https://www.pianotechniques.org/search?q=leaps&max-results=20")
            case .black: ("Golandsky Institute, on the Taubman approach", "https://www.golandskyinstitute.org/resources/")
            case .shake: ("Taubman Technique: Basic Principles", "https://static1.squarespace.com/static/5bce3b37755be226157218fc/t/625cfb936748d17246ec1564/1650260883971/Taubman+Technique:+Basic+Principles+(Handout.English).2022_ASOTA.pdf")
            case .chords: ("University of Nebraska, for small hands", "https://digitalcommons.unl.edu/musicpresentations/1/")
            case .common: ("Open Music Theory, jazz voicings", "https://viva.pressbooks.pub/openmusictheory/chapter/jazz-voicings/")
            case .together: ("Melissa Harris Piano Studio", "https://www.melissaharrispianostudio.com/post/how-to-get-the-hands-to-work-together")
            case .beat, .grouped: ("The Well-Tempered Clavier, a walk through the fugue in C minor", "https://www.informance.biz/content/pages/10-the-well-tempered-clavier-part-1/55-walkthrough-prelude-and-fugue-no-2-in-c-minor-2")
            }
            return (name, URL(string: page)!)
        }
        /// Two groups share the note at which they meet, or the second one begins with it.
        var shares: Bool { self == .direction || self == .joining }
    }

    /// The kinds of the step to a moment of a hand, the rarest first. Without fingers a turn is certain only after five notes in one direction.
    static func kinds(_ moments: [Fingering.Moment], at: Int, _ hand: Int, fingers: [[Int]]?) -> [Kind] {
        guard moments.indices.contains(at), at > 0 else { return [.fingers] }
        let now = moments[at].keys, last = moments[at - 1].keys
        var out: Set<Kind> = []
        func isBlack(_ keys: [Int]) -> Bool { keys.contains(where: Fingers.isBlack) }
        func isOctave(_ keys: [Int]) -> Bool { keys.count > 1 && keys.max()! - keys.min()! == 12 }
        // A key that two chords share keeps its finger: another one each time is for a single key.
        if now.count == 1, now == last { out.insert(.same) }
        if max(now.max()!, last.max()!) - min(now.min()!, last.min()!) > (now.count + last.count > 2 ? 14 : 12) { out.insert(.leap) }
        if now.count > 1, last.count > 1 { out.insert(isOctave(now) && isOctave(last) ? .octaves : .chords) }
        if now.count == 1, last.count == 1 {
            // The single notes that lead there.
            var row = [now[0], last[0]]
            for moment in moments[..<(at - 1)].reversed() { if moment.keys.count == 1 { row.append(moment.keys[0]) } else { break } }
            let step = row[0] - row[1]
            if (8...12).contains(abs(step)) { out.insert(.wide) }
            if row.count > 3, step != 0, row[2] == row[0], row[3] == row[1] { out.insert(.shake) } else if row.count > 2, step != 0, (row[1] - row[2]) * step < 0 { out.insert(.direction) }
            if fingers == nil, row.count > 5, step != 0, (0..<5).allSatisfy({ (row[$0] - row[$0 + 1]) * step > 0 }) { out.insert(.turn) }
        }
        if let fingers, Fingering.needs(moments, fingers, hand)[at].contains(.turn) { out.insert(.turn) }
        // A long finger lies on a black key by itself: the hand goes in for the thumb and the fifth finger.
        if isBlack(now) != isBlack(last), fingers.map({ !Set($0[isBlack(now) ? at : at - 1]).isDisjoint(with: [0, 1, 5]) }) ?? true { out.insert(.black) }
        return out.isEmpty ? [.fingers] : Kind.allCases.filter(out.contains)
    }
}

// MARK: The record

extension Speeds {
    /// A turn of an exercise in a key: clean, or where it broke. `goal`: what its level asks for in the key of the day.
    func tried(_ id: String, _ key: Int, at tempo: Int, _ isClean: Bool, _ places: [(place: Int, hand: Int)], goal: Int? = nil) {
        let name = "\(id):\(key)", today = today()
        var own = turns[name] ?? []
        if own.last?.day != today { own = own.suffix(Wall.kept - 1) + [.init(day: today)] }
        if isClean { own[own.count - 1].clean.append(tempo) } else {
            var met: Set<[Int]> = []
            own[own.count - 1].missed.append([tempo] + places.map { [$0.place, $0.hand] }.filter { met.insert($0).inserted }.prefix(8).joined())
        }
        if let goal { own[own.count - 1].goal = goal }
        turns[name] = own
        keepWalls()
    }

    /// The usual days from one turn of an exercise to the next, in whichever key, of so many of its last ones.
    func gap(_ id: String, _ last: Int) -> Int {
        Wall.gap(Set(turns.filter { $0.key.hasPrefix(id + ":") && !$0.key.dropFirst(id.count + 1).contains(":") }.flatMap { $0.value.map(\.day) }).sorted().suffix(max(2, last)))
    }

    /// The key of an exercise that is at a wall now.
    func wall(_ id: String, _ keys: [Int], goal: Int, odds: Wall.Odds? = nil, _ rule: Wall.Rule) -> Wall? {
        let since = stops[id]?.since ?? .min
        return keys.lazy.compactMap { key -> Wall? in
            let all = self.turns["\(id):\(key)"] ?? [], best = self.best["\(id):\(key)"].flatMap { best in all.contains { $0.clean.contains(best.tempo) } ? nil : best.tempo } ?? 0
            guard all.last?.day == self.today() else { return nil }
            // Where each place has turns of its own, only that one can be found in them.
            return Wall.found(all, since: since, best: best, goal: goal, odds: odds, rule).flatMap { key > Drill.marked && $0.place != key - Drill.marked ? nil : Wall(key: key, tempo: $0.tempo, place: $0.place, hand: $0.hand, day: self.today()) }
        }.first
    }

    /// The turns of an exercise in all its keys, one after the other.
    func turns(inKeys id: String) -> [Wall.Turn] {
        turns.filter { $0.key.hasPrefix(id + ":") && !$0.key.dropFirst(id.count + 1).contains(":") }.sorted { $0.key < $1.key }.flatMap(\.value).sorted { $0.day < $1.day }
    }

    /// The same for an exercise of the key of the day. It comes in another key each time, and in one and the same only after weeks: its turns stand together, and the wall is in the key of today.
    /// One that ended at the tempo of an easier level tells nothing of a faster one.
    func wall(inKeys id: String, _ key: Int, goal: Int, _ rule: Wall.Rule) -> Wall? {
        let all = turns(inKeys: id).filter { turn in turn.goal.map { $0 >= goal || turn.clean.max() ?? 0 < $0 } ?? true }
        guard all.last?.day == today(), let own = Wall.found(all, since: stops[id]?.since ?? .min, goal: goal, rule) else { return nil }
        var wall = Wall(key: key, tempo: own.tempo, place: own.place, hand: own.hand, day: today())
        wall.every = Wall.everyInKeys
        return wall
    }

    func stop(_ wall: Wall?, _ id: String) {
        stops[id] = wall
        keepWalls()
    }

    /// The days before the app kept the turns stand in the log of the notes: read once, beside what else goes on.
    func readTurns(_ settings: Settings, _ folder: URL = .applicationSupportDirectory.appending(path: "notes")) {
        guard UserDefaults.standard.object(forKey: "turns") == nil else { return }
        keepWalls()
        let today = today()
        Task {
            let old = await Task.detached(priority: .utility) { Wall.turns(folder, today: today, settings) }.value
            guard !old.isEmpty else { return }
            turns.merge(old) { own, old in old.filter { $0.day < own.first?.day ?? .max } + own }
            keepWalls()
            log.notice("turns read from the log: \(old.count) exercises")
        }
    }
}

extension Wall {
    /// The turns of the last days of practice as the log of the notes tells them (NoteLog.swift): of an exercise in its usual shape, of a passage, a rhythm and a progression.
    nonisolated static func turns(_ folder: URL, today: Int, _ settings: Settings = Settings()) -> [String: [Turn]] {
        struct Line: Decodable { let at: Double, kind: String?, exercise: String?, key: Int?, tempo: Int?, hand: Int?, share: Double?, notes: [[Int]]?, wrong: [[Int]]?, uneven: [String]?, automatic: Bool? }
        let calendar = Calendar.current, first = DateComponents(calendar: calendar, year: 2026, month: 1, day: 1).date!
        var out: [String: [Turn]] = [:]
        for file in ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).filter({ $0.pathExtension == "jsonl" }).sorted(by: { $0.lastPathComponent < $1.lastPathComponent }).suffix(kept) {
            for text in (try? Data(contentsOf: file))?.split(separator: UInt8(ascii: "\n")) ?? [] {
                guard let own = try? JSONDecoder().decode(Line.self, from: text), own.automatic == true, own.hand == nil || own.kind == "rhythm", own.share != nil, let id = own.exercise, let key = own.key, let tempo = own.tempo, let notes = own.notes else { continue }
                let parts = id.split(separator: ":").map(String.init)
                // [tick, key, staff, 2 for right…], and [tick, key, staff] of a key that was not asked for.
                let faults = notes.filter { $0.count > 3 && (0...1).contains($0[3]) }.map { [$0[0], $0[2]] } + (own.wrong ?? []).filter { $0.count > 2 }.map { [$0[0], $0[2]] }
                // Where it went wrong first, by the nearest note, for music that is another one each time.
                let nearest = faults.map { $0[0] }.min().flatMap { first in notes.map { $0[0] }.min { abs($0 - first) < abs($1 - first) } }
                func begun(_ place: (Int) -> Int?) -> [[Int]] { nearest.flatMap(place).map { place in Set(faults.filter { $0[0] == faults.map { $0[0] }.min()! }.map { $0[1] }).sorted().map { [place, $0] } } ?? [] }
                var name: String, tick = grid, speed = tempo, line = 0, places: [[Int]]?, isClean = faults.isEmpty && own.uneven?.isEmpty != false
                switch own.kind {
                case "technique":
                    // "major:run:2o4" and no more: two octaves, four notes to a beat. Anything after it is another way of playing it.
                    guard parts.count == 3, let figure = parts[2].split(separator: "o").last.flatMap({ Int($0) }), figure > 0, Drill("\(parts[0]):\(parts[1])")?.isDrawn != true else { continue }
                    (name, tick, speed, line) = ("\(parts[0]):\(parts[1])", 480 / figure, tempo * figure, key)
                case "passage": (name, line) = (id, key)
                case "rhythm":
                    // A varied one has the same name; it comes only once it is firm.
                    guard let starts = Rhythm.starts(id, to: notes.map { $0[0] }.max() ?? 0), let own = Rhythm.split(id) else { continue }
                    (name, speed, places) = (Course.id(rhythm: id), own.skill?.metres.allSatisfy { $0.parts.allSatisfy { $0 == 720 } } == true ? tempo * 2 / 3 : tempo, begun { Rhythm.place($0, starts) })
                case "progression":
                    // "I-V-vi-IV:close:symbols:held": the same in another pattern, or with numerals only, has a tempo of its own.
                    guard parts.count == 4, parts[3] == "held", parts[2] != "numerals" else { continue }
                    name = Course.id(harmony: "\(parts[0]):\(parts[1])")
                    places = begun { Harmony.place(name.replacingOccurrences(of: "harmony/", with: ""), $0, rounds: settings.harmony.rounds) }
                default: continue
                }
                let day = calendar.dateComponents([.day], from: first, to: Date(timeIntervalSince1970: own.at).ofPractice).day ?? 0
                guard day <= today else { continue }
                var turns = out["\(name):\(line)"] ?? [], met: Set<[Int]> = []
                if turns.last?.day != day { turns.append(Turn(day: day)) }
                if isClean { turns[turns.count - 1].clean.append(speed) } else { turns[turns.count - 1].missed.append([speed] + (places ?? faults.map { [$0[0] / tick, $0[1]] }).filter { met.insert($0).inserted }.prefix(8).joined()) }
                out["\(name):\(line)"] = turns
            }
        }
        return out
    }
}

// MARK: Notes that are others each time

/// Leaps, and four notes in every order: which notes come says nothing, but the same leap and the same step come again in all of them.
extension Drill {
    var isDrawn: Bool { form == .reach || form == .orders }
    /// Added to a place where the record has it in the stead of a key.
    static let marked = 100
    /// From one group of four to the next.
    static let seam = 60

    /// Of each note of a hand the way to it: how many half steps the hand goes, from its middle to its middle; or from which of the five places under the hand to which, 34 for the third and
    /// the fourth, there or back. Nothing for the first note, and where the hand rests.
    func shapes(_ staff: Int, in key: MusicKey) -> [Int?] {
        let line = hands(in: key)[staff]
        if form == .orders {
            return line.indices.map { index in
                guard index > 0 else { return nil }
                guard index % 4 > 0 else { return Self.seam }
                let row = row(index / 4, of: line.count / 4), two = [row[index % 4 - 1], row[index % 4]].sorted()
                return 10 * two[0] + two[1]
            }
        }
        return Self.ways(line)
    }
    private static func ways(_ line: [[Tone]]) -> [Int?] {
        var last: Double?
        return line.map { tones in
            guard !tones.isEmpty else { return nil }
            let middle = Double(tones[0].key + tones.last!.key) / 2
            defer { last = middle }
            return last.map { Int(abs(middle - $0).rounded()) }
        }
    }
    func shape(at tick: Int, _ staff: Int, in key: MusicKey) -> Int? {
        let all = shapes(staff, in: key)
        return origin(at: tick, staff, in: key).flatMap { all.indices.contains($0) ? all[$0] : nil }
    }
    /// The names under which a try of it stands in the record: each step of four notes has its own, since not all of them come in every order.
    func marks(in key: MusicKey) -> [Int] {
        guard form == .orders else { return [Self.marked] }
        let all = shapes(hands == 1 ? 1 : 0, in: key)
        return Set((cut.map { Array(all[$0.clamped(to: all.indices)].dropFirst()) } ?? all).compactMap { $0 }).sorted().map { Self.marked + $0 }
    }
    static let everyMark = [12, 13, 14, 15, 23, 24, 25, 34, 35, 45, seam].map { marked + $0 }

    /// How often each place comes by chance: of leaps counted in twenty times, of four notes at most one step of four.
    func odds(in key: MusicKey) -> Wall.Odds {
        guard form == .reach else { return .init { _ in 0.25 } }
        return .init(near: 1) { place in
            var own = self
            let all = (0..<20).flatMap { seed -> [Int] in own.seed = seed; return own.hands(in: key).flatMap { Self.ways($0).compactMap { $0 } } }
            return Double(all.filter { abs($0 - place) < 2 }.count) / Double(max(1, all.count))
        }
    }

    /// What is drawn for a trial.
    struct Drawn: Codable, Equatable { var seed = 0, order = 0, four = [1, 2, 3, 4] }
    /// Notes for a trial of this place: it comes in some of them, and in the others not. Four notes have another order in each group.
    func drawn(for place: Int, _ hand: Int, in key: MusicKey) -> Drawn {
        let near = form == .reach ? 1 : 0, all: [Drawn] = form == .reach ? (0..<60).map { Drawn(seed: $0) } : (source.isChord ? [[1, 2, 3, 4]] : [[1, 2, 3, 4], [1, 2, 3, 5]]).flatMap { four in (0..<24).map { Drawn(order: $0, four: four) } }
        func share(_ own: Drawn) -> Double {
            let shapes = with(own).shapes(hand == 1 ? 1 : 0, in: key), size = form == .reach ? 1 : 4, groups = stride(from: 0, to: form == .reach ? shapes.count : shapes.count / 2, by: size).map { shapes[$0..<min(shapes.count, $0 + size)].compactMap { $0 } }.filter { !$0.isEmpty }
            return Double(groups.filter { $0.contains { abs($0 - place) <= near } }.count) / Double(max(1, groups.count))
        }
        return all.map { ($0, abs(share($0) - 0.4)) }.min { $0.1 < $1.1 }!.0
    }
    func with(_ drawn: Drawn) -> Drill {
        var own = self
        if form == .reach { own.seed = drawn.seed } else { (own.order, own.four, own.isMixed) = (drawn.order, drawn.four, true) }
        return own
    }
}

// MARK: The hand in the moving drawing

/// A hand that plays a few notes, over and over: where it stands at a moment, in white keys. Drawn for the notes and the fingers that stand on the page.
struct HandMotion: Equatable {
    let keys: [[Int]], fingers: [[Int]], isLeft: Bool
    /// The seconds at which they are struck.
    let times: [Double]
    let at: Int
    let kind: Wall.Kind
    /// Where the third finger lies at each of them, how far apart two fingers are, and how far in the hand is, towards the black keys.
    private var middles: [Double] = [], spreads: [Double] = [], depths: [Double] = []

    init(_ moments: [Fingering.Moment], _ fingers: [[Int]], _ hand: Int, at: Int, _ kind: Wall.Kind, tempo: Double) {
        (keys, self.fingers, isLeft, self.at, self.kind) = (moments.map(\.keys), zip(moments, fingers).map { moment, own in moment.keys.indices.map { own.indices.contains($0) ? min(5, max(1, own[$0])) : 3 } }, hand == 1, min(max(0, at), moments.count - 1), kind)
        times = moments.map { Double($0.tick - moments[0].tick) / 480 * 60 / max(10, tempo) }
        for (keys, fingers) in zip(self.keys, self.fingers) {
            let places = keys.map(Fingers.place), wide = zip(places, fingers).sorted { $0.1 < $1.1 }
            let spread = wide.count > 1 && wide.last!.1 > wide[0].1 ? min(1.9, max(0.7, abs(wide.last!.0 - wide[0].0) / Double(wide.last!.1 - wide[0].1))) : 0.95
            spreads.append(spread)
            middles.append(zip(places, fingers).reduce(0) { $0 + $1.0 - side * Double($1.1 - 3) * spread } / Double(max(1, places.count)))
            depths.append(zip(keys, fingers).map { Fingers.isBlack($0) ? $1 == 1 || $1 == 5 ? 1.5 : 0.7 : 0 }.max() ?? 0)
        }
    }

    /// Upwards from the thumb for the right hand.
    var side: Double { isLeft ? -1 : 1 }
    /// It begins anew after a breath.
    var length: Double { (times.last ?? 0) + 1.4 }
    /// Seen from the front where the forearm turns, or the hand goes in a curve.
    var isFromFront: Bool { [.shake, .octaves].contains(kind) }
    var range: ClosedRange<Double> {
        let all = keys.joined().map(Fingers.place), low = (all.min() ?? 0).rounded(.down) - 2, high = (all.max() ?? 7).rounded(.up) + 2, more = max(0, 10 - (high - low)) / 2
        return low - more.rounded(.down)...high + more.rounded(.up)
    }

    /// The last strike up to a moment, and how much of the way to the next one is over.
    private func place(_ time: Double) -> (from: Int, to: Int, share: Double) {
        guard let from = times.lastIndex(where: { $0 <= time }), from + 1 < times.count else { return (times.count - 1, times.count - 1, 0) }
        return (from, from + 1, (time - times[from]) / max(0.001, times[from + 1] - times[from]))
    }
    private static func smooth(_ share: Double) -> Double { let own = min(1, max(0, share)); return own * own * (3 - 2 * own) }
    private func between(_ values: [Double], _ time: Double, _ way: (Double) -> Double) -> Double {
        let (from, to, share) = place(time)
        return values[from] + (values[to] - values[from]) * way(share)
    }

    /// Where the thumb goes under the arm goes on all the time; else the hand waits on its note and then moves; out of a leap it is sent at once.
    func middle(_ time: Double) -> Double { between(middles, time) { kind == .turn ? $0 : kind == .leap ? 1 - pow(1 - $0, 2) : Self.smooth(($0 - 0.35) / 0.65) } }
    /// In before the black key is struck.
    func depth(_ time: Double) -> Double { between(depths, time) { Self.smooth($0 / 0.7) } }
    /// Between two notes the hand closes.
    func spread(_ time: Double) -> Double {
        let own = between(spreads, time, Self.smooth), share = place(time).share
        return [.wide, .chords, .leap].contains(kind) ? own - (own - 0.72) * sin(.pi * share) : own
    }
    /// Of the forearm, towards the side of the note that is struck, in degrees.
    func turn(_ time: Double) -> Double {
        guard kind == .shake else { return 0 }
        let whole = keys.joined().map(Fingers.place), center = ((whole.min() ?? 0) + (whole.max() ?? 0)) / 2
        return between(keys.map { ($0.map(Fingers.place).reduce(0, +) / Double(max(1, $0.count)) < center ? -11 : 11) }, time, Self.smooth)
    }
    /// The one curve over a group.
    func height(_ time: Double) -> Double { kind == .octaves ? 1.1 * sin(.pi * min(1, time / max(0.1, times.last ?? 1))) : 0 }

    /// The keys that are down.
    func down(_ time: Double) -> [Int] { let own = place(time); return keys[own.from] }
    /// The key at which to look, or that is touched before it sounds.
    func next(_ time: Double) -> [Int] { [.leap, .joining].contains(kind) && at > 0 && time >= times[at - 1] && time < times[at] ? keys[at] : [] }

    /// Where a finger is: on its key from a little before it is struck until the next note, else beside the others. `isDown`: it plays.
    func tip(_ finger: Int, _ time: Double) -> (x: Double, onBlack: Double, isDown: Bool) {
        let rest = middle(time) + side * Double(finger - 3) * spread(time), (from, _, share) = place(time)
        func own(_ moment: Int) -> Int? { fingers[moment].firstIndex(of: finger).map { keys[moment][$0] } }
        if let key = own(from) {
            // It stays until the next one is struck, but for the last moments.
            let gone = from + 1 < times.count ? Self.smooth((share - 0.6) / 0.4) : 0
            let to = from + 1 < times.count ? own(from + 1).map(Fingers.place) ?? rest : Fingers.place(key)
            return (Fingers.place(key) + (to - Fingers.place(key)) * gone, Fingers.isBlack(key) ? 1 - gone : 0, true)
        }
        guard from + 1 < times.count, let key = own(from + 1) else { return (rest, 0, false) }
        let near = Self.smooth(kind == .turn ? share : (share - 0.4) / 0.6)
        return (rest + (Fingers.place(key) - rest) * near, Fingers.isBlack(key) ? near : 0, false)
    }
}
