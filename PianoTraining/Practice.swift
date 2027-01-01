import Foundation
import Observation

/// Automatic practice: a bit of everything each day. Each training has one turn a day, on the area (Areas.swift) that needs it most, since what was practised settles in
/// sleep; then come all the bars that the user added, each of them. What time is left goes to what can be practised without end, as reading new music. What a short
/// day did not reach comes first on the next one. The daily targets play no part in it.
@MainActor @Observable
final class Practice {
    /// A check-up, an area on its turn of the day, or what can be practised without end.
    enum Kind { case checkUp, area, free }

    struct Block: Identifiable, Equatable {
        let id: Int
        let subject: Subject
        /// The area; nothing for all of the training.
        var part: String?
        var kind = Kind.area
        /// Why it comes now.
        let reason: String
        /// As in the statistics: with the count-offs, without the pauses.
        var seconds = 0.0
        /// The share of right answers, and what has become firm or known.
        var share: Double?
        var learned: [String] = []
        @MainActor var title: String { part.map { Area(subject: subject, part: $0) }.flatMap { $0.part.isEmpty || $0.name == subject.title ? nil : "\(home.title): \($0.name)" } ?? subject.title }
        @MainActor var home: Subject { Area(subject: subject, part: part ?? "").home }
    }

    enum Stage: Equatable { case card, training, done }

    /// How far a block is: the part of it that is done, where that can be said, and in words how much is left.
    struct Left: Equatable {
        var share: Double?
        var text: String
    }
    /// Of an exercise that is pushed; it takes as long as it takes.
    var climb: Left?

    private(set) var stage = Stage.card
    private(set) var blocks: [Block] = []
    var block: Block? { blocks.last }
    /// Trainings that the user wants no more of today.
    private(set) var without: Set<Subject>
    /// Ends the training that is open: an answer that waits for the player's own verdict counts before the block does.
    @ObservationIgnored var settle: (() -> Void)?
    /// Seconds that "More of this" adds to the block.
    private(set) var more = 0.0
    @ObservationIgnored private let courses: [Subject: Course]
    @ObservationIgnored private let statistics: Statistics
    private(set) var settings: Settings
    /// The user switched the area of the block off while it runs.
    @ObservationIgnored private var isLeft = false
    /// The trainings that are not at work have not heard of a change yet.
    @ObservationIgnored private var isChanged = false
    /// What the block is for, what was firm before it, and when something was gained last, in its seconds.
    @ObservationIgnored private var aims: Set<String> = []
    @ObservationIgnored private var firm: Set<String> = []
    @ObservationIgnored private var gain = (steps: 0, at: 0.0)
    /// The exercises that were put away before it began.
    @ObservationIgnored private var turns = 0
    /// Why the block ended by itself.
    @ObservationIgnored private var ending: String?
    /// The areas that were skipped before their least time, and how often: they keep their turn, and come after all others once more in this session.
    @ObservationIgnored private var skipped: [String: Int] = [:]
    private static let late = "its time is over"
    /// In the seconds of the block: when it was opened, and when the last thing began that it has: a question, a piece of music or an exercise, with all its tries.
    @ObservationIgnored private var opened = 0.0
    @ObservationIgnored private var begun = 0.0
    /// The block waits for the pedal.
    @ObservationIgnored private(set) var waits = false
    @ObservationIgnored var now: () -> Date = { .now }

    /// `subjects`: the trainings that can be had.
    init(_ courses: [Subject: Course], _ statistics: Statistics, _ settings: Settings) {
        (self.courses, self.statistics) = (courses, statistics)
        self.settings = Self.steered(settings)
        without = Self.notToday
    }

    func start() {
        guard blocks.isEmpty else { return }
        write("start", strengths: strengths)
        if let own = Self.stopped(courses, without) {
            blocks = [own]
            return write("choice", reason: "stopped before")
        }
        if let data = UserDefaults.standard.data(forKey: "openBlock") { log.notice("the block that was open does not go on, off today are \(self.without.map(\.rawValue).sorted(), privacy: .public): \(String(decoding: data, as: UTF8.self), privacy: .public)") }
        go()
    }

    /// The block at hand, kept until it ends.
    private struct Open: Codable { let day: String, subject: String, part: String?, isFree: Bool, isCheckUp: Bool, seconds: Double }
    private static func open() -> Open? {
        UserDefaults.standard.data(forKey: "openBlock").flatMap { try? JSONDecoder().decode(Open.self, from: $0) }.flatMap { $0.day == Statistics.name(.practice) ? $0 : nil }
    }
    /// The app was closed by the system or replaced in the middle of a block: it goes on, while something is left of it.
    private static func stopped(_ courses: [Subject: Course], _ without: Set<Subject>) -> Block? {
        guard let open = open(), let subject = Subject(rawValue: open.subject), let course = courses[subject], comes(Area(subject: subject, part: open.part ?? ""), without) else { return nil }
        let own = Block(id: 0, subject: subject, part: open.part, kind: open.isFree ? .free : open.isCheckUp ? .checkUp : .area, reason: "Goes on where it stopped", seconds: open.seconds)
        return canBegin(own, course) ? own : nil
    }
    /// There is something to ask or to play in it, and it is not switched off.
    private static func canBegin(_ block: Block, _ course: Course) -> Bool {
        let area = Area(subject: block.subject, part: block.part ?? "")
        guard !area.isOff(course.settings), block.part.map(course.parts.contains) ?? true else { return false }
        return switch block.kind {
        case .checkUp: course.awaitsPlacement
        case .area: course.isMidway(area.part) || course.hasWork(area.part)
        case .free: !course.isSpent
        }
    }
    private func keep() {
        guard stage == .training, let block else { return UserDefaults.standard.removeObject(forKey: "openBlock") }
        let open = Open(day: Statistics.name(.practice), subject: block.subject.rawValue, part: block.part, isFree: block.kind == .free, isCheckUp: block.kind == .checkUp, seconds: block.seconds)
        Kept.set(open, "openBlock")
    }

    /// The user changed the settings while the session runs: they hold at once, steered as before. The block, its time and what is reached in it stay.
    func adopt(_ settings: Settings) {
        let old = self.settings, new = Self.steered(settings)
        guard new != old else { return }
        (self.settings, isChanged) = (new, true)
        if stage == .card, let block, let course = courses[block.subject] {
            course.adopt(new)
            if !Self.canBegin(block, course) { nameAnother() }
            return
        }
        guard stage == .training, let block, let course = courses[block.subject] else { return }
        course.steer(Double(new.practiceLow) / 100...Double(new.practiceHigh) / 100, gently: blocks.count == 1)
        let area = Area(subject: block.subject, part: block.part ?? "")
        isLeft = area.isOff(new) && (isLeft || !area.isOff(old))
        log.notice("the settings of the session: \(new.changes(since: old), privacy: .public)\(self.isLeft ? "; this area ends with what stands open" : "", privacy: .public)")
    }

    /// The settings of a session: every training by itself.
    private static func steered(_ settings: Settings) -> Settings {
        var settings = settings
        (settings.autoSolo, settings.autoTheory, settings.autoNotes, settings.autoByEar, settings.autoShift, settings.autoChords, settings.autoKeys, settings.autoTechnique, settings.autoRhythm, settings.autoHarmony, settings.autoLeads, settings.autoFingers, settings.autoSpare, settings.autoTransposing) = (true, true, true, true, true, true, true, true, true, true, true, true, true, true)
        (settings.autoFinding, settings.autoOthers, settings.readsFree, settings.spare.isFree, settings.leavesAreas) = (true, true, false, false, true)
        settings.push.keys = 1
        return settings
    }

    // MARK: What is needed most

    struct Need: Equatable {
        let subject: Subject, part: String?, kind: Kind
        /// How firm it is, 0 to 1, and by what it stands in line.
        let strength: Double, reason: String
        var rank = 0.0
        @MainActor var title: String { Block(id: 0, subject: subject, part: part, reason: "").title }
        var id: String { "\(subject.rawValue).\(part ?? "")" }
        var area: Area { Area(subject: subject, part: part ?? "") }
    }

    /// The trainings in the order in which they have their check-up.
    private static let order: [Subject] = [.notes, .chords, .theory, .rhythm, .byEar, .shift, .keys, .spare, .mistakes, .technique, .fingers, .harmony, .leads, .transposing, .solo, .others, .passages, .performing]

    /// Nobody plays from chord symbols who cannot read them: these trainings come as soon as the chords of their first exercise are firm in Chord notation. And notes are
    /// left out, and music is played with others, by those who read music for two hands, past the first steps of Sight reading.
    static func waits(_ subject: Subject, _ courses: [Subject: Course]) -> Bool {
        // Nor plays in another key what cannot be found in its own.
        if subject == .shift, let tunes = courses[.byEar] {
            let phrases = tunes.path.filter { Quiz.kind($0) == .melody }
            return tunes.awaitsPlacement || !phrases.isEmpty && !phrases.contains(where: tunes.isFirm)
        }
        if [.spare, .others].contains(subject), let keys = courses[.keys] { return keys.awaitsPlacement || keys.ownLevel.map { $0 < FirstSteps.end } ?? false }
        guard [.harmony, .leads, .solo].contains(subject), let chords = courses[.chords], let own = courses[subject] else { return false }
        return chords.awaitsPlacement || !Together.isReady(chords, own)
    }

    /// All that waits for its turn today: first the check-ups, without which nobody knows what is weak; then each training that had none, on the area that stands first in
    /// it (Areas.swift); then the bars that the user added. What did not come on the day before goes before all others.
    /// `all`: also those that were left out for today, for what waits for them.
    static func needs(_ courses: [Subject: Course], all: [Subject: Course]? = nil) -> [Need] {
        let open = order.filter { !waits($0, all ?? courses) }.compactMap { courses[$0] }, placed = open.filter { !$0.awaitsPlacement }
        let first = (all ?? courses).values.compactMap(\.firstDay).min(), isClosed = !Returning.shared.isOpen
        let areas = placed.flatMap { course in
            let all = course.areas(new: course.settings.practiceNew, most: course.settings.practiceOpen, since: first), days = course.waited(since: first)
            // What was learned and comes back has had its share of the day (Returning.swift): it goes on when nothing else waits.
            let late = { (area: Area) -> Double in isClosed && course.hasOnlyBack(area.part) ? 10_000 : 0 }
            let turn = course.hadTurn ? nil : all.filter { !$0.area.isOwn }.min { $0.rank + late($0.area) < $1.rank + late($1.area) }
            return (turn.map { [(course, $0, rank: rank($0.rank * Double($0.waited) / Double(days), days, 1) + late($0.area))] } ?? [])
                + all.filter(\.area.isOwn).map { (course, $0, rank: rank($0.rank, $0.waited, 2) + late($0.area)) }
        }
        // One that was switched off while the session is open has none either.
        return open.filter { $0.awaitsPlacement && !Area(subject: $0.subject, part: "").isOff($0.settings) }.map { Need(subject: $0.subject, part: nil, kind: .checkUp, strength: 0, reason: "Check-up: finds where to begin") }
            + areas.map { course, own, rank in
                Need(subject: course.subject, part: own.area.part, kind: .area, strength: own.strength,
                     reason: own.area.isOwn ? "Added by you: " + (own.strength < 0.005 ? "not learned yet" : "\(SkillReport.percent(own.strength)) learned") : course.isAtWall(own.area.part) ? "The keys that failed last time" : course.call(own.area.part).map { "Goes wrong in music: \($0.ability.name.replacingOccurrences(of: "In music: ", with: "")), \(SkillReport.percent($0.share)) right" } ?? (own.strength < 0.005 ? "New: not learned yet" : (own.isNew ? "New, and among the weakest: " : own.strength < Course.weak ? "Among the weakest: " : "") + "\(SkillReport.percent(own.strength)) learned" + (own.waited > 1 && !own.isNew ? ", last worked on \(own.waited) days ago" : "")), rank: rank)
            }.sorted { $0.rank < $1.rank }
    }

    /// `place`: 1 for a training, 2 for bars that the user added, 0 for what did not come on the day before or was begun today and is not put away.
    private static func rank(_ rank: Double, _ waited: Int, _ place: Int) -> Double { rank + (rank == 0 || waited > 1 ? 0 : 1000 * Double(place)) }

    /// A training that is left out today leaves the bars that the user added: each of those is left out by itself.
    private static func comes(_ area: Area, _ without: Set<Subject>) -> Bool { area.isOwn || !without.contains(area.home) }
    private func comes(_ area: Area) -> Bool { Self.comes(area, without) }

    /// Reading and transposing take always other music, a lead sheet another tune, a melody by ear and a mistake to find another phrase, in whatever key, and what is made up is never the same.
    /// In this order: between the two ways of reading stands another training.
    private static let endless: [(subject: Subject, part: String?)] = [(.keys, nil), (.byEar, Quiz.Kind.melody.rawValue), (.keys, Area.free), (.shift, Quiz.Kind.phrase.rawValue), (.spare, nil), (.transposing, nil), (.leads, nil), (.byEar, Quiz.Kind.whole.rawValue), (.shift, Quiz.Kind.memory.rawValue), (.mistakes, nil), (.solo, nil), (.others, nil)]

    /// What a session would begin with now.
    var needed: Need? { Self.needed(courses) }

    /// Without what was put off for today.
    static func needed(_ courses: [Subject: Course]) -> Need? {
        let without = notToday
        if let own = stopped(courses, without) { return Need(subject: own.subject, part: own.part, kind: own.kind, strength: 0, reason: own.reason) }
        return arranged(courses, without) { needs(courses).first { comes($0.area, without) } ?? free(courses.filter { !without.contains($0.key) }, all: courses) }
    }

    /// So many areas, the weakest at the top; those that do not come today any more stand after all that still waits.
    static func weakest(_ courses: [Subject: Course], _ count: Int) -> [Need] {
        let without = notToday, waiting = arranged(courses, without) { needs(courses).filter { comes($0.area, without) }.sorted { ($0.kind == .checkUp ? 0 : 1, $0.strength) < ($1.kind == .checkUp ? 0 : 1, $1.strength) } }
        let listed = Set(waiting.map(\.id)), others = courses.values.filter { !$0.awaitsPlacement && !waits($0.subject, courses) }.flatMap { course in
            course.parts.map { Area(subject: course.subject, part: $0) }.filter { course.isTrained($0.part) || course.isAtWork($0.part) }.filter { !$0.isOff(course.settings) }.map { area in
                Need(subject: course.subject, part: area.part, kind: .area, strength: course.strength(area.part), reason: "\(SkillReport.percent(course.strength(area.part))) learned; "
                     + (course.isTrained(area.part) ? "it had its turn today" : course.hadTurn && !area.isOwn ? "\(course.subject.title) had its turn today" : "it comes on another day"))
            }.filter { !listed.contains($0.id) }
        }
        return Array((waiting + others.sorted { ($0.strength, $0.id) < ($1.strength, $1.id) }).prefix(count))
    }

    /// They take turns, from one session to the next, too: what had its turn longest ago comes.
    private static func free(_ courses: [Subject: Course], all: [Subject: Course]) -> Need? {
        endless.compactMap { own -> (need: Need, turn: Int)? in
            // Who cannot read chord symbols yet improvises on two notes, the same over all chords.
            let isEarly = own.subject == .solo && waits(.solo, all), part = isEarly ? SoloWay.few.rawValue : own.part
            guard isEarly || !waits(own.subject, all), let course = courses[own.subject], !course.isSpent, !Area(subject: own.subject, part: "").isOff(course.settings) else { return nil }
            // What is off does not come here either: one of its areas, or all of them.
            let off = course.settings.practiceWithoutAreas, parts = course.parts.filter { !off.contains(Area(subject: own.subject, part: $0).id) }
            guard part.map(parts.contains) ?? parts.contains(where: { $0 != Area.free }), !isEarly || course.hasWork(SoloWay.few.rawValue) else { return nil }
            return (Need(subject: own.subject, part: part, kind: .free, strength: course.strength, reason: "Everything had its turn today; this one never runs out"), course.turn(free: name(own.subject, part)))
        }.min { $0.turn < $1.turn }?.need
    }

    /// By this name the turns are counted: Improvisation is one, on two notes and on all.
    private static func name(_ subject: Subject, _ part: String?) -> String { subject == .solo ? "" : part ?? "" }
    private func tookFree(_ block: Block) { courses[block.subject]?.took(free: Self.name(block.subject, block.part), 1 + (courses.values.map(\.lastFree).max() ?? 0)) }

    /// All that waits, without what is put off for today: an exercise made in Technique goes with Technique.
    private var waiting: [Need] { Self.needs(courses.filter { $0.key == .passages || !without.contains($0.key) }, all: courses).filter { comes($0.area) } }

    private func id(_ block: Block) -> String { Need(subject: block.subject, part: block.part, kind: block.kind, strength: 0, reason: "").id }

    /// The first in line, and not the same training twice in a row while another one waits.
    private func choose() -> Need? {
        let open = courses.filter { !without.contains($0.key) }, waiting = self.waiting.filter { need in skipped[need.id] == nil || block.map(id) != need.id }
        let all = (0...1).flatMap { times in waiting.filter { skipped[$0.id, default: 0] == times } }
        // Without another training that waits for the same turn: what was learned does not go before it.
        let now = all.first.map { first in all.filter { ($0.rank < 10_000) == (first.rank < 10_000) } } ?? []
        return now.first { $0.kind == .checkUp } ?? now.first { $0.subject != block?.subject } ?? now.first ?? Self.free(open, all: courses)
    }

    // MARK: What is written down of it

    private func write(_ event: String, reason: String? = nil, seconds: Double? = nil, share: Double? = nil, learned: [String]? = nil, needs: [String: Double]? = nil, strengths: [String: Double]? = nil) {
        let block = strengths == nil ? block : nil
        statistics.notes.add(NoteLog.Step(event: event, training: block?.subject.rawValue, area: block?.part, title: block?.title, reason: reason, seconds: seconds, share: share, learned: learned,
                                          rule: needs == nil ? nil : "turns", needs: needs, strengths: strengths))
        log.notice("practice \(event, privacy: .public)\(block.map { ": " + $0.title } ?? "", privacy: .public)\(reason.map { ", " + $0 } ?? "", privacy: .public)\(seconds.map { ", \(Int($0)) s" } ?? "", privacy: .public)\(share.map { ", right \($0)" } ?? "", privacy: .public)")
        let list = needs ?? strengths ?? [:]
        if !list.isEmpty { log.debug("practice \(needs == nil ? "strengths" : "waiting", privacy: .public): \(list.sorted { $0.value < $1.value }.map { "\($0.key) \((1000 * $0.value).rounded() / 1000)" }.joined(separator: ", "), privacy: .public)") }
        if let learned, !learned.isEmpty { log.notice("practice learned: \(learned.joined(separator: ", "), privacy: .public)") }
    }

    /// Of all areas at work.
    private var strengths: [String: Double] {
        var all: [String: Double] = [:]
        for course in courses.values where !course.awaitsPlacement {
            for part in course.parts where course.isAtWork(part) { all[Area(subject: course.subject, part: part).id] = course.strength(part) }
        }
        return all
    }

    // MARK: The session

    /// On to the next block, or to the end.
    private func go() {
        let over = settings.practiceLength > 0 && total >= Double(settings.practiceLength) * 60
        // Bars that went wrong a moment ago may have become an exercise.
        courses[.passages]?.adopt(settings)
        // What was switched off or on since comes no more, or again.
        if isChanged { courses.values.forEach { $0.adopt(settings) } }
        isChanged = false
        for subject in [Subject.chords, .harmony, .leads, .solo] { courses[subject]?.arrange = { [weak self] in self.map { Self.arrange($0.courses, $0.without) } } }
        Self.arrange(courses, without)
        guard !over, let next = choose() else {
            log.notice("no further block: \(over ? "the time is over" : "nothing waits", privacy: .public); \(Int(self.total)) s of \(self.settings.practiceLength) min, left out \(self.without.map(\.rawValue).sorted(), privacy: .public)")
            return end()
        }
        blocks.append(Block(id: blocks.count, subject: next.subject, part: next.part, kind: next.kind, reason: next.reason))
        stage = .card
        keep()
        let all = waiting.map { (Area(subject: $0.subject, part: $0.part ?? "").id, $0.strength) }
        write("choice", reason: next.reason, needs: Dictionary(all) { first, _ in first })
    }

    /// A common progression comes before a rare chord, and no progression before its chords, while both trainings come today; no song comes before its chords. No tune comes before its chords
    /// either, unless Chord notation is off or has its check-up still to come. A progression that is firm gets a tune in Lead sheets.
    private static func arrange(_ courses: [Subject: Course], _ without: Set<Subject>) {
        Songs.arrange(courses, isStrict: true)
        courses[.leads]?.sequences = courses[.harmony].flatMap { harmony in harmony.awaitsPlacement ? nil : { Together.sequences(harmony) } }
        guard let chords = courses[.chords] else { return }
        if let leads = courses[.leads] {
            // A style is learned on a common sequence before a song has it.
            let first = without.contains(.harmony) ? nil : courses[.harmony]
            (leads.later, leads.knows) = chords.awaitsPlacement ? ([], nil) : (Together.later(chords, leads: leads, harmony: first), Together.knows(chords))
        }
        guard let harmony = courses[.harmony] else { return }
        let isBoth = !without.contains(.chords) && !without.contains(.harmony) && !harmony.awaitsPlacement && !waits(.harmony, courses)
        (chords.later, harmony.later) = isBoth ? Together.later(chords, harmony) : ([], [])
        // Beside the songs whose chords are not firm yet.
        if let solo = courses[.solo], !without.contains(.chords), !without.contains(.solo), !solo.awaitsPlacement, !waits(.solo, courses) { solo.later.formUnion(Together.waiting(chords, solo)) }
    }

    /// The same for one question from outside of a session; what was set stays as it was.
    private static func arranged<Answer>(_ courses: [Subject: Course], _ without: Set<Subject>, _ answer: () -> Answer) -> Answer {
        let before = courses.mapValues { ($0.later, $0.sooner, $0.knows, $0.sequences) }
        defer { for (subject, own) in before { if let course = courses[subject] { (course.later, course.sooner, course.knows, course.sequences) = own } } }
        arrange(courses, without)
        return answer()
    }

    /// What the card names is what begins: with other settings or another keyboard that may be gone, and another one stands there at once.
    private func nameAnother() {
        let named = blocks.removeLast(), before = blocks
        log.notice("\(named.title, privacy: .public) can no longer begin")
        go()
        if stage == .done { blocks = before }
    }

    var total: Double { blocks.reduce(0) { $0 + $1.seconds } }

    /// The card was seen: the training stands there, and begins with the pedal unless this has `started` it on the card.
    func begin(started: Bool = false) {
        guard stage == .card, let block, let course = courses[block.subject] else { return }
        waits = settings.waitForPedal && !started
        course.adopt(settings)
        course.focus(on: block.part)
        course.steer(Double(settings.practiceLow) / 100...Double(settings.practiceHigh) / 100, gently: blocks.count == 1)
        aims = course.readsFree ? [] : Set(course.drilled + course.due.prefix(20))
        firm = Set(course.path.filter(course.isFirm))
        isLeft = false
        (gain, more, turns, ending, climb) = ((steps(course), 0), 0, course.turnsDone, nil, nil)
        (opened, begun) = (block.seconds, block.seconds)
        stage = .training
        keep()
        write("begin")
    }

    private func steps(_ course: Course) -> Int { course.items(.learning).reduce(course.items(.known).reduce(course.walked) { $0 + course.needed($1) }) { $0 + course[$1].steps } }

    /// A sign of practice: the time since the last one counts for the block as it does for the day.
    func practise() {
        guard stage == .training, let block else { return }
        blocks[blocks.count - 1].seconds += statistics.practise(block.home, now: now())
    }

    /// A pause began: it does not count from its first second on.
    func rest() {
        guard stage == .training else { return }
        blocks[blocks.count - 1].seconds += statistics.rest(now: now())
        keep()
    }

    /// Asked before each new question, piece of music or exercise, and not before the further tries at one: the block is over.
    /// `after`: so many seconds later, for what comes after exercises that stand on the page.
    func isOver(after: Double = 0) -> Bool {
        guard stage == .training, let block, let course = courses[block.subject] else { return true }
        let time = block.seconds + after
        if ends(block, course, time) { return true }
        learn(block, until: time)
        begun = time
        return false
    }

    private func ends(_ block: Block, _ course: Course, _ time: Double) -> Bool {
        if over(isLeft, "it was switched off") { return true }
        // Asked only when all of it was played.
        if block.subject == .performing { return over(true, "it was played") }
        // Whatever it is, one of it comes, also where it goes on after its time.
        let isFirst = time - opened < 1, isLate = !isFirst && isLate(block, time)
        if block.kind == .checkUp { return over(course.waitsForKeys, "it waits for a keyboard with more keys") || over(!course.awaitsPlacement, "the check-up is done") || over(isLate, Self.late) }
        if isFirst { return false }
        if course.climbs, block.part != Area.dynamics { return course.turnsDone > turns && over(!course.hasWork(block.part ?? ""), "nothing is left of it today") || over(isLate, Self.late) }
        // Of Rhythm an area is one pattern: put away, it does not come again in other bars.
        if block.subject == .rhythm, block.kind == .area, over(course.turnsDone > turns, "rests until another day") { return true }
        // A progression that is begun is worked to its end.
        if course.isPushing, course.turnsDone == turns { return false }
        if over(isLate, Self.late) { return true }
        if course.isPushing { return false }
        if over(course.isSpent, "nothing is left of it today") { return true }
        let steps = steps(course), short = min(longest(block), Double(settings.practiceShort) * 60 + more)
        // It came while there was time for what comes back: that is over now, and other areas have more to do.
        if block.kind == .area, block.seconds >= short, !Returning.shared.isOpen, course.hasOnlyBack(block.part ?? ""), over(true, "what comes back has had its share of the day") { return true }
        if steps > gain.steps { gain = (steps, block.seconds) }
        guard block.kind == .area else { return false }
        if !aims.isEmpty, block.seconds >= short, aims.allSatisfy({ course.isFirm($0) && !(Returning.shared.isOpen && course.due.contains($0)) }) { return over(true, "all of it is learned") }
        return over(block.seconds >= short && block.seconds - gain.at >= Double(60 * settings.practiceStall), "nothing gained for \(counted(settings.practiceStall, "minute"))")
    }

    private func longest(_ block: Block) -> Double { Double(block.kind == .checkUp ? settings.practiceCheckUp : settings.practiceBlock) * 60 + more }

    /// At this time of the block nothing new begins: with one more of the usual length it would end farther from the time of an area than without it.
    private func isLate(_ block: Block, _ time: Double) -> Bool { time + length(block, until: time) / 2 >= longest(block) }

    /// How long a question, a piece of music or an exercise takes the player with all its tries, in seconds: as those before it, and the one at hand counts for a fifth.
    private func length(_ block: Block, until time: Double) -> Double {
        let own = max(0, time - begun)
        return Self.lengths[kind(block)].map { $0 + (own - $0) / 5 } ?? own
    }
    private func learn(_ block: Block, until time: Double) { if time - begun >= 1 { Self.lengths[kind(block)] = length(block, until: time) } }
    /// What is of one kind takes about as long.
    private func kind(_ block: Block) -> String { (block.kind == .checkUp ? "check-up " : "") + block.subject.rawValue + ([Area.free, Area.dynamics].contains(block.part) ? " \(block.part!)" : "") }
    private static var lengths: [String: Double] {
        get { UserDefaults.standard.dictionary(forKey: "usualLengths") as? [String: Double] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "usualLengths") }
    }

    /// How much of the block is left.
    var left: Left? {
        guard stage == .training, let block, let course = courses[block.subject] else { return nil }
        if block.kind == .checkUp { return course.placingLeft }
        if course.climbs, block.part != Area.dynamics { return climb }
        if course.isPushing, block.seconds >= longest(block) { return climb ?? Left(share: 1, text: "until this one rests") }
        // The minutes stand at the top of the page.
        return Left(share: min(1, block.seconds / longest(block)), text: "")
    }

    /// The time of the block; `today`: of its training.
    func time(_ today: Double) -> WorkTime? {
        guard stage == .training, let block, let course = courses[block.subject] else { return nil }
        let seconds = block.seconds + statistics.waited(block.home, now: now()), limit = longest(block)
        // What is begun is finished, however long it takes; of Rhythm an area is one pattern.
        if seconds >= begun && isLate(block, seconds) || block.subject == .rhythm && block.kind == .area { return WorkTime(spent: seconds, today: today, isEndless: true) }
        return .block(seconds, limit: limit, word: "about ", share: block.kind == .checkUp ? course.placingLeft?.share : nil, today: today)
    }

    /// Why the block ends by itself.
    private func over(_ isOver: Bool, _ reason: String) -> Bool {
        if isOver { ending = reason }
        return isOver
    }

    /// The training has ended by itself, or was skipped. `isEmpty`: it found nothing to play, and does not come again in this session.
    func finish(share: Double?, isEmpty: Bool = false) {
        guard stage == .training, let block, let course = courses[block.subject] else { return }
        if isEmpty {
            log.error("\(block.title, privacy: .public): nothing to play")
            log.notice("nothing to play of \(block.part ?? "all", privacy: .public) in \(block.subject.rawValue, privacy: .public): \(course.path.count) items, \(course.learning.count) being learned, \(course.due.count) due, \(course.items(.waiting).count) waiting\(course.isSpent ? ", nothing left today" : "", privacy: .public)\(course.awaitsPlacement ? ", before its check-up" : "", privacy: .public)")
            if !isOwn(block) { without.insert(block.home) }
        }
        rest()
        if ending != nil, !isLeft { learn(block, until: blocks[blocks.count - 1].seconds) }
        if block.kind == .area { course.putAwayLeft(in: block.part, until: course.today()) }
        blocks[blocks.count - 1].share = share
        // Skipped or late: what was passed until then counts, and the training begins without the rest of it. With a smaller keyboard it stays as it is until the larger one is back.
        if block.kind == .checkUp, !course.waitsForKeys { if !course.awaitsPlacement { course.finishPlacing() } else if isEmpty || !without.contains(block.home) { course.leaveCheckUp() } }
        blocks[blocks.count - 1].learned = block.kind == .checkUp ? course.awaitsPlacement || course.waitsForKeys ? [] : [course.begins] : course.path.filter { course.isFirm($0) && !firm.contains($0) }.map(course.name)
        if block.kind == .area, !isEmpty || isOwn(block) {
            // Skipped before the least time it has not had its turn.
            let seconds = blocks[blocks.count - 1].seconds
            if isEmpty || ending != nil || seconds >= Double(settings.practiceShort) * 60 { course.train(block.part ?? "", seconds: seconds) } else { skipped[id(block), default: 0] += 1 }
        }
        if block.kind == .free, !isEmpty { tookFree(block) }
        course.steer(nil)
        course.focus(on: nil)
        write("end", reason: ending ?? "skipped", seconds: block.seconds, share: share, learned: blocks[blocks.count - 1].learned)
        go()
    }

    /// Asked before each question whether its time is over; and where the training has nothing that could be asked, the next one comes.
    func attend(_ trainer: some Asking) {
        (trainer.isOver, trainer.onEmpty) = ends { [weak trainer] in trainer.flatMap { $0.score.answers == 0 ? nil : Double($0.score.right) / Double($0.score.answers) } }
    }
    func attend(_ trainer: some Graded) { (trainer.isOver, trainer.onEmpty) = ends { [weak trainer] in trainer?.accuracy } }

    private func ends(_ share: @escaping () -> Double?) -> (isOver: () -> Bool, onEmpty: () -> Void) {
        let own = block?.id, over = { [weak self] (isEmpty: Bool) in
            // The page changes when the question at hand is done with. What was ended meanwhile does not end the one after it.
            _ = Task {
                guard let self, self.block?.id == own else { return }
                let share = share()
                self.finish(share: share, isEmpty: isEmpty && share == nil)
            }
        }
        return ({ [weak self] in
            guard self?.isOver() == true else { return false }
            over(false)
            return true
        }, { over(true) })
    }

    func addMore() {
        more += Double(settings.practiceBlock) * 60
        ending = nil
        write("more")
    }

    private func isOwn(_ block: Block) -> Bool { Area(subject: block.subject, part: block.part ?? "").isOwn }

    /// No more of this training today; of bars that the user added, no more of these.
    func leaveOut() {
        guard let block else { return }
        if isOwn(block) { courses[block.subject]?.train(block.part ?? "") } else { putOff(block.home) }
        write("not today")
    }

    private func putOff(_ subject: Subject) {
        without.insert(subject)
        UserDefaults.standard.set([Statistics.name(.practice): without.map(\.rawValue)], forKey: "notToday")
    }

    private static var notToday: Set<Subject> {
        Set((UserDefaults.standard.dictionary(forKey: "notToday")?[Statistics.name(.practice)] as? [String] ?? []).compactMap(Subject.init))
    }

    func end() {
        // Broken off in the middle of a block by "End".
        rest()
        if stage == .training, let block {
            let isLong = block.seconds >= Double(settings.practiceShort) * 60, part = block.part ?? ""
            if block.kind == .free, isLong { tookFree(block) }
            // That was its turn, unless an exercise is not worked to its end: it goes on today, and tomorrow it does not go before what had none.
            if block.kind == .area, let course = courses[block.subject] {
                if course.turnsDone > turns || isLong && !course.isMidway(part) {
                    course.putAwayLeft(in: part, until: course.today())
                    course.train(part, seconds: block.seconds)
                } else if isLong { course.breakOff(part) }
            }
            write("end", reason: "the session was ended", seconds: block.seconds)
        }
        if stage == .card, !blocks.isEmpty { blocks.removeLast() }
        courses.values.forEach {
            $0.steer(nil)
            $0.focus(on: nil)
        }
        courses.values.forEach { ($0.arrange, $0.later, $0.knows, $0.sequences) = (nil, [], nil, nil) }
        if stage != .done { write("over", seconds: total, strengths: strengths) }
        stage = .done
        keep()
    }

    /// The trainings go by their own settings again.
    func leave(_ settings: Settings) {
        if stage != .done { end() }
        courses.values.forEach { course in
            course.steer(nil)
            course.focus(on: nil)
            course.adopt(settings)
        }
    }
}
