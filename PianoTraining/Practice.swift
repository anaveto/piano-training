import Foundation
import Observation

/// Automatic practice: many short sessions, each in another field than the two before it (Fields.swift). A session is about five minutes long: one thing is worked from its
/// beginning to its end, and what is short is followed by something else of the same field. The daily targets play no part in it.
@MainActor @Observable
final class Practice {
    /// A check-up, an area on its turn of the day, what comes again on the same day because it is other music or other questions each time, or a step of a piece that is learned in cycles.
    enum Kind { case checkUp, area, free, piece }

    struct Block: Identifiable, Equatable {
        let id: Int
        let subject: Subject
        /// The area; nothing for all of the training.
        var part: String?
        var kind = Kind.area
        /// Why it comes now.
        let reason: String
        /// It belongs to the same session as the one before it.
        var goesOn = false
        var piece: PieceTurns.Step?
        /// As in the statistics: with the count-offs, without the pauses.
        var seconds = 0.0
        /// The share of right answers, and what has become firm or known.
        var share: Double?
        var learned: [String] = []
        @MainActor var title: String { piece.map { "\(home.title): \($0.name)" } ?? part.map { Area(subject: subject, part: $0) }.flatMap { $0.part.isEmpty || $0.name == subject.title ? nil : "\(home.title): \($0.name)" } ?? subject.title }
        @MainActor var home: Subject { Area(subject: subject, part: part ?? "").home }
        @MainActor var field: Field { Field(Area(subject: subject, part: part ?? "")) }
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
    /// What was firm before it.
    @ObservationIgnored private var firm: Set<String> = []
    /// The exercises that were put away before it began.
    @ObservationIgnored private var turns = 0
    /// Why the block ended by itself.
    @ObservationIgnored private var ending: String?
    /// What is played of the piece at hand, and where that stood before: each bar's results, and its place in the cycle.
    private(set) var part: SightReader.Part?
    @ObservationIgnored private var stood: (plays: [Int: [Work.Play]], turn: PieceTurns.Turn?) = ([:], nil)
    /// What was skipped before anything of it was finished, and how often: it keeps its turn, and comes after all others once more in this session.
    @ObservationIgnored private var skipped: [String: Int] = [:]
    private static let late = "its time is over"
    /// What follows in the same session, once the block ended for it.
    @ObservationIgnored private var ahead: Need?
    /// The training with easier or harder things, asked for with "Too hard" or "Too easy": it comes as soon as what stands open is done with.
    @ObservationIgnored private var beside: Need?
    /// How often it was asked for something new, and how long the session had gone before the block.
    @ObservationIgnored private var asked = 0
    @ObservationIgnored private var before = 0.0
    /// The shortest of what could follow, in seconds.
    @ObservationIgnored private var shortest: Double?
    /// It goes on after the app was closed: its turn is counted already.
    @ObservationIgnored private var resumes = false
    @ObservationIgnored private let turnsOfDay: Turns
    /// In the seconds of the block: when the last thing began that it has: a round of questions, a piece of music or an exercise, with all its tries.
    @ObservationIgnored private var begun = 0.0
    /// How much had been asked, and left before its end, when that began.
    @ObservationIgnored private var counted = 0
    @ObservationIgnored private var lefts = 0
    /// The block waits for the pedal.
    @ObservationIgnored private(set) var waits = false
    @ObservationIgnored var now: () -> Date = { .now }

    /// `subjects`: the trainings that can be had.
    init(_ courses: [Subject: Course], _ statistics: Statistics, _ settings: Settings, _ turns: Turns? = nil) {
        (self.courses, self.statistics, turnsOfDay) = (courses, statistics, turns ?? .shared)
        self.settings = Self.steered(settings)
        without = Self.notToday
    }

    func start() {
        guard blocks.isEmpty else { return }
        courses.values.forEach { $0.hasOneKey = true }
        write("start", strengths: strengths)
        if let own = Self.stopped(courses, without) {
            blocks = [own]
            resumes = turnsOfDay.sessions(day).last?.field == blocks[0].field
            return write("choice", reason: "stopped before")
        }
        if let data = UserDefaults.standard.data(forKey: "openBlock") { log.notice("the block that was open does not go on, off today are \(self.without.map(\.rawValue).sorted(), privacy: .public): \(String(decoding: data, as: UTF8.self), privacy: .public)") }
        go()
    }

    /// The block at hand, kept until it ends.
    private struct Open: Codable { let day: String, subject: String, part: String?, isFree: Bool, isCheckUp: Bool, seconds: Double; var piece: PieceTurns.Kind? }
    private static func open() -> Open? {
        UserDefaults.standard.data(forKey: "openBlock").flatMap { try? JSONDecoder().decode(Open.self, from: $0) }.flatMap { $0.day == Statistics.name(.practice) ? $0 : nil }
    }
    /// The app was closed by the system or replaced in the middle of a block: it goes on, while something is left of it.
    private static func stopped(_ courses: [Subject: Course], _ without: Set<Subject>) -> Block? {
        guard let open = open(), let subject = Subject(rawValue: open.subject), let course = courses[subject], comes(Area(subject: subject, part: open.part ?? ""), without) else { return nil }
        let work = open.part.flatMap { Pieces.shared[String($0.dropFirst(Area.whole.count))] }, piece = open.piece.flatMap { kind in work.map { PieceTurns.shared.step(kind, of: $0, course.settings) } }
        let own = Block(id: 0, subject: subject, part: open.part, kind: open.piece != nil ? .piece : open.isFree ? .free : open.isCheckUp ? .checkUp : .area, reason: "Goes on where it stopped", goesOn: true, piece: piece, seconds: open.seconds)
        return canBegin(own, course) ? own : nil
    }
    /// There is something to ask or to play in it, and it is not switched off.
    private static func canBegin(_ block: Block, _ course: Course) -> Bool {
        let area = Area(subject: block.subject, part: block.part ?? "")
        guard !area.isOff(course.settings), block.kind == .piece || block.part.map(course.parts.contains) ?? true else { return false }
        return switch block.kind {
        case .checkUp: course.awaitsPlacement
        case .area: course.isMidway(area.part) || course.hasWork(area.part)
        case .free: !course.isSpent
        case .piece: block.piece.map(PieceTurns.shared.canPlay) ?? false
        }
    }
    private func keep() {
        guard stage == .training, let block else { return UserDefaults.standard.removeObject(forKey: "openBlock") }
        let open = Open(day: Statistics.name(.practice), subject: block.subject.rawValue, part: block.part, isFree: block.kind == .free, isCheckUp: block.kind == .checkUp, seconds: block.seconds, piece: block.piece?.kind)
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
        (settings.autoFinding, settings.autoOthers, settings.readsFree, settings.readsWhole, settings.spare.isFree, settings.leavesAreas) = (true, true, false, false, false, true)
        settings.push.keys = 1
        return settings
    }

    // MARK: What is needed most

    struct Need: Equatable {
        let subject: Subject, part: String?, kind: Kind
        /// How firm it is, 0 to 1.
        var strength: Double, reason: String
        /// The number of its last turn (Fields.swift).
        var last = -1
        /// It was begun today and is not put away; it goes on in the session that was broken off.
        var isMidway = false, goesOn = false
        /// It was never worked on.
        var isNew = false
        var piece: PieceTurns.Step?
        @MainActor var title: String { Block(id: 0, subject: subject, part: part, reason: "", piece: piece).title }
        var id: String { "\(subject.rawValue).\(part ?? "")" }
        var area: Area { Area(subject: subject, part: part ?? "") }
    }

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

    /// All that waits for its turn today: first the check-ups, without which nobody knows what is weak, then what waited longest. `all`: also the trainings that were left out for
    /// today, for what waits for them.
    static func needs(_ courses: [Subject: Course], all: [Subject: Course]? = nil, without: Set<Subject> = []) -> [Need] {
        guard let settings = courses.values.first?.settings else { return [] }
        return Rota(courses: courses, all: all ?? courses, turns: .shared, settings: settings, without: without).waiting
    }

    /// A training that is left out today leaves the bars that the user added: each of those is left out by itself.
    private static func comes(_ area: Area, _ without: Set<Subject>) -> Bool { area.isOwn || !without.contains(area.home) }
    private func comes(_ area: Area) -> Bool { Self.comes(area, without) }

    /// What a session would begin with now.
    var needed: Need? { choose() }

    /// Without what was put off for today.
    static func needed(_ courses: [Subject: Course]) -> Need? {
        guard let settings = courses.values.first?.settings else { return nil }
        let without = notToday
        if let own = stopped(courses, without) { return Need(subject: own.subject, part: own.part, kind: own.kind, strength: 0, reason: own.reason, piece: own.piece) }
        return arranged(courses, without) { Rota(courses: courses.filter { $0.key == .passages || !without.contains($0.key) }, all: courses, turns: .shared, settings: settings, without: without).next() }
    }

    /// So many areas, the weakest at the top; those that do not come today any more stand after all that still waits.
    static func weakest(_ courses: [Subject: Course], _ count: Int) -> [Need] {
        let without = notToday, waiting = arranged(courses, without) { needs(courses, without: without).filter { comes($0.area, without) }.sorted { ($0.kind == .checkUp ? 0 : 1, $0.strength) < ($1.kind == .checkUp ? 0 : 1, $1.strength) } }
        let listed = Set(waiting.map(\.id)), others = courses.values.filter { !$0.awaitsPlacement && !waits($0.subject, courses) }.flatMap { course in
            course.parts.map { Area(subject: course.subject, part: $0) }.filter { (course.isTrained($0.part) || course.isAtWork($0.part)) && !course.isInKeys($0.part) }.filter { !$0.isOff(course.settings) }.map { area in
                Need(subject: course.subject, part: area.part, kind: .area, strength: course.strength(area.part), reason: "\(SkillReport.percent(course.strength(area.part))) learned; "
                     + (course.isTrained(area.part) ? "it had its turn today" : "it comes on another day"))
            }.filter { !listed.contains($0.id) }
        }
        return Array((waiting + others.sorted { ($0.strength, $0.id) < ($1.strength, $1.id) }).prefix(count))
    }

    private var day: Int { courses.values.first?.today() ?? 0 }
    /// An exercise made in Technique goes with Technique.
    private var choice: Rota { Rota(courses: courses.filter { $0.key == .passages || !without.contains($0.key) }, all: courses, turns: turnsOfDay, settings: settings, without: without, skipped: skipped) }
    /// What may follow in the same session.
    private var following: Rota {
        var own = choice
        own.steps = blocks.suffix(from: blocks.lastIndex { !$0.goesOn } ?? 0).compactMap(\.piece)
        return own
    }
    private var waiting: [Need] { choice.waiting }
    private func choose() -> Need? { choice.next() }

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

    /// On to the next block, `next` in the same session, or to the end.
    private func go(_ next: Need? = nil) {
        let over = settings.practiceLength > 0 && total >= Double(settings.practiceLength) * 60
        // Bars that went wrong a moment ago may have become an exercise.
        courses[.passages]?.adopt(settings)
        // What was switched off or on since comes no more, or again.
        if isChanged { courses.values.forEach { $0.adopt(settings) } }
        isChanged = false
        for subject in [Subject.chords, .harmony, .leads, .solo] { courses[subject]?.arrange = { [weak self] in self.map { Self.arrange($0.courses, $0.without) } } }
        Self.arrange(courses, without)
        guard let own = next ?? (over ? nil : choose()) else {
            log.notice("no further block: \(over ? "the time is over" : "nothing waits", privacy: .public); \(Int(self.total)) s of \(self.settings.practiceLength) min, left out \(self.without.map(\.rawValue).sorted(), privacy: .public)")
            return end()
        }
        blocks.append(Block(id: blocks.count, subject: own.subject, part: own.part, kind: own.kind, reason: own.reason, goesOn: next.map { Field($0.area) == blocks.last?.field } ?? own.goesOn, piece: own.piece))
        stage = .card
        keep()
        let all = waiting.map { (Area(subject: $0.subject, part: $0.part ?? "").id, $0.strength) }
        write("choice", reason: own.reason, needs: Dictionary(all) { first, _ in first })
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
        let before = courses.mapValues { ($0.later, $0.sooner, $0.knows, $0.sequences, $0.hasOneKey) }
        defer { for (subject, own) in before { if let course = courses[subject] { (course.later, course.sooner, course.knows, course.sequences, course.hasOneKey) = own } } }
        courses.values.forEach { $0.hasOneKey = true }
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

    /// Only a new session waits for the pedal: what follows in one comes as the next exercise of a training does.
    var asksPedal: Bool { settings.waitForPedal && !(blocks.count > 1 && block?.goesOn == true) }

    /// The card was seen: the training stands there, and begins with the pedal. "every session starts paused and you press the middle pedal to start a session": also where the pedal has opened it.
    func begin() {
        guard stage == .card, let block, let course = courses[block.subject] else { return }
        part = block.piece.flatMap { PieceTurns.shared.part(of: $0, settings) }
        if let step = block.piece {
            guard part != nil else { return nameAnother() }
            Pieces.shared.stepped = nil
            stood = (Pieces.shared[step.id]?.plays ?? [:], PieceTurns.shared.turns[step.id])
        }
        waits = asksPedal
        course.adopt(settings)
        course.focus(on: block.piece == nil ? block.part : nil)
        course.turnTo = { [weak self] in self?.turn(to: $0) ?? false }
        course.passTo = { [weak self] in self?.pass(to: $0, $1) }
        course.steer(Double(settings.practiceLow) / 100...Double(settings.practiceHigh) / 100, gently: blocks.count == 1)
        firm = Set(course.path.filter(course.isFirm))
        _ = course.takeCall()
        isLeft = false
        (more, turns, ending, climb, ahead, beside, asked) = (0, course.turnsDone, nil, nil, nil, nil, 0)
        count(from: block.seconds)
        if !resumes { turnsOfDay.begin(block.field, line(block), Area(subject: block.subject, part: block.part ?? "").id, isNew: !block.goesOn, day) }
        resumes = false
        before = (turnsOfDay.sessions(day).last?.seconds ?? block.seconds) - block.seconds
        look()
        stage = .training
        keep()
        write("begin")
    }

    private func need(_ block: Block) -> Need { Need(subject: block.subject, part: block.part, kind: block.kind, strength: 0, reason: block.reason, piece: block.piece) }
    private func line(_ block: Block) -> String { Rota.line(need(block)) }

    /// "Too easy" at the end of an area: the block goes on with the next one, where the next step is. That was the turn of the first one; of exercises only if one was worked to its end, or what was too easy would be the new one of the day. Not to an area that is off or left out today.
    private func turn(to part: String) -> Bool {
        guard stage == .training, let block, block.kind == .area || block.kind == .free && block.part != nil, let course = courses[block.subject], course.parts.contains(part), !Area(subject: block.subject, part: part).isOff(settings) else { return false }
        if let own = block.part, block.kind == .area, !course.worksOneByOne || course.turnsDone > turns { course.train(own) }
        blocks[blocks.count - 1].part = part
        course.focus(on: part)
        turnsOfDay.begin(block.field, line(blocks[blocks.count - 1]), Area(subject: block.subject, part: part).id, isNew: false, day)
        // A round of questions goes on, with others.
        turns = course.turnsDone
        if step(block) == 1 { count(from: block.seconds) }
        look()
        keep()
        write("turn", reason: "nothing harder was left in \(block.part ?? "it")")
        return true
    }

    /// "Too hard" on the easiest of a training, or "Too easy" on the hardest: another training has what is easier or harder, and comes next. What leads back from there.
    private func pass(to subject: Subject, _ level: Level) -> (() -> Void)? {
        guard stage == .training, let block, var next = choice.first(of: subject, below: level == .hard ? courses[block.subject]?.levelOf.values.min() : nil) else { return nil }
        next.reason = "\(level == .hard ? "Easier" : "Harder") than \(block.subject.title)"
        beside = next
        let own = need(block), id = block.id
        return { [weak self] in self?.goBack(to: own, id) }
    }
    private func goBack(to own: Need, _ id: Int) {
        if block?.id == id { return beside = nil }
        switch stage {
        case .card:
            blocks.removeLast()
            go(own)
        case .training:
            beside = own
            skip(statistics)
        case .done: break
        }
    }

    /// A sign of practice: the time since the last one counts for the block as it does for the day.
    func practise() {
        guard stage == .training, let block else { return }
        spend(statistics.practise(block.home, now: now()))
    }

    /// A pause began: it does not count from its first second on.
    func rest() {
        guard stage == .training else { return }
        spend(statistics.rest(now: now()))
        turnsOfDay.keep()
        keep()
    }

    private func spend(_ seconds: Double) {
        blocks[blocks.count - 1].seconds += seconds
        let own = blocks[blocks.count - 1]
        turnsOfDay.spend(seconds, own.field, day, part: own.kind == .checkUp ? nil : courses[own.subject]?.readingArea)
    }

    /// Asked before each new question, piece of music or exercise, and not before the further tries at one: the block is over.
    /// `after`: so many seconds later, for what comes after exercises that stand on the page; `isFollowing`: the first one of the block stands there already.
    func isOver(after: Double = 0, isFollowing: Bool = false) -> Bool {
        guard stage == .training, let block, let course = courses[block.subject] else { return true }
        // A step of a piece ends by itself.
        if block.piece != nil { return false }
        // Nobody knows beforehand how long four bars in free tempo take: what stands on the page takes as long as others did.
        let isFree = block.part == Area.free && block.kind != .checkUp
        let time = max(block.seconds + after, after > 0 && isFree ? begun + Double(max(1, asked - counted)) * length(need(block)) : 0)
        // Pages with sheet music bring the first one without this question, and may ask for the next one before a key was struck.
        if asked == 0, isFollowing || time - begun >= 1 { asked = 1 }
        if ends(block, course, time) { return true }
        // In rapid fire nothing may stand between two questions.
        if asked % step(block) == 0, block.subject != .rapid {
            // While something stands on the page nothing is over: then it is known at the end how long all of it took.
            if after < 1 { learn(block, until: block.seconds) }
            look()
        }
        asked += 1
        return false
    }

    /// So many questions are one thing, like one piece of music or one exercise.
    private func step(_ block: Block) -> Int { block.kind != .checkUp && Rota.isBrief(block.subject, settings) ? max(1, settings.plan.round) : 1 }

    private func ends(_ block: Block, _ course: Course, _ time: Double) -> Bool {
        if over(isLeft, "it was switched off") || over(beside != nil, "another training has what was asked for") { return true }
        // Asked only when all of it was played.
        if block.subject == .performing { return over(true, "it was played") && follows(time) }
        if block.subject == .rapid { return over(before + time >= end(block), "its minutes are over") && follows(time) }
        // Whatever it is, one of it comes.
        if block.kind == .checkUp { return over(course.waitsForKeys, "it waits for a keyboard with more keys") || over(!course.awaitsPlacement, "the check-up is done") && follows(time) || asked > 0 && over(time + length(block, until: time) / 2 >= longest(block), Self.late) }
        // What never runs out, as melodies by ear, would come again.
        if course.isPassed { without.insert(block.home) }
        // "Too easy" and "Too hard" bring the next step of this area at once while something new may begin; what is taken back had begun.
        if let call = course.takeCall(), call == .back || before + time < most { return false }
        // What is begun is worked to its end: a rhythm, a progression, a round of questions as long as there are any.
        guard asked > 0, course.isSpent || asked % step(block) == 0, !course.isPushing || course.turnsDone > turns else { return false }
        // Real music with the pattern of an exercise comes right after it, while there is time.
        if before + time < most, course.owedPiece(in: block.part) != nil { return false }
        guard let next = next(time) else { return over(true, before + time >= most / 2 ? Self.late : "nothing is left of it today") }
        guard (next.subject, next.part) != (block.subject, block.part) else { return false }
        ahead = next
        return over(true, "something else of the same field follows")
    }

    /// The check-up is done: is there something else to follow it?
    private func follows(_ time: Double) -> Bool {
        ahead = next(time)
        return true
    }

    /// What comes after this in the same session; the same again where it has no end of its own, or where the user wants more of it.
    private func next(_ time: Double) -> Need? {
        guard let block, let course = courses[block.subject], let session = turnsOfDay.sessions(day).last else { return nil }
        let own = need(block), spent = before + time
        // A rhythm that was put away does not come again in other bars.
        let isDone = block.kind == .checkUp || block.piece != nil || [.rhythm, .performing, .rapid].contains(block.subject) || course.isSpent || course.climbs && block.part != Area.dynamics && !course.hasWork(block.part ?? "")
        if !isDone, isAlike(block) { return spent + length(ofNext: block, at: time) / 2 < most ? own : nil }
        return following.follow(session, spent, most: most, but: isDone && block.piece == nil ? own : nil, length: length)
    }

    /// The time of a session, in seconds.
    private var most: Double { Double(settings.practiceBlock) * 60 + more }
    /// Rapid fire has minutes of its own, whatever came before it.
    private func end(_ block: Block) -> Double { block.subject == .rapid ? before + Double(settings.rapid.minutes) * 60 + more : most }
    /// A check-up has a time of its own.
    private func longest(_ block: Block) -> Double { block.kind == .checkUp ? Double(settings.practiceCheckUp) * 60 + more : most }

    /// How long one thing takes the player with all its tries, in seconds: as those before it, and the one at hand counts for a fifth.
    private func length(_ block: Block, until time: Double) -> Double {
        let own = max(0, time - begun) / Double(max(1, things(block)))
        return Self.lengths[kind(need(block))].map { $0 + (own - $0) / 5 } ?? own
    }
    private func learn(_ block: Block, until time: Double) {
        // What was left says nothing of how long it takes.
        if time - begun >= 1, lefts == statistics.notes.lefts { for _ in 0..<things(block) { Self.lengths[kind(need(block))] = length(block, until: time) } }
        count(from: time)
    }
    private func things(_ block: Block) -> Int { (asked - counted) / step(block) }
    private func count(from time: Double) { (begun, counted, lefts) = (time, asked, statistics.notes.lefts) }
    /// More of the same follows: improvisation, lead sheets and playing with others have no end of their own.
    private func isAlike(_ block: Block) -> Bool { more > 0 || [.solo, .leads, .others].contains(block.subject) }
    /// The next one of these takes as long as those before; after the first one ever as long as that took, if it was longer than expected.
    private func length(ofNext block: Block, at time: Double) -> Double { Self.lengths[kind(need(block))] ?? max(length(need(block)), length(block, until: time)) }
    private func length(_ need: Need) -> Double { need.kind == .checkUp ? 150 : need.subject == .rapid ? Double(settings.rapid.minutes) * 60 : need.piece?.seconds ?? Self.lengths[kind(need)] ?? Rota.usual[kind(need)] ?? 120 }
    /// What is of one kind takes about as long.
    private func kind(_ need: Need) -> String {
        (need.kind == .checkUp ? "check-up " : Rota.isBrief(need.subject, settings) ? "round " : "") + need.subject.rawValue + (need.area.isReading || [Area.dynamics, Area.keys].contains(need.part) ? " \(need.part!)" : "")
    }
    private static var lengths: [String: Double] {
        get { UserDefaults.standard.dictionary(forKey: "playedLengths") as? [String: Double] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "playedLengths") }
    }

    /// For the page: the shortest of what could follow.
    private func look() {
        shortest = nil
        guard let block, block.kind != .checkUp, let session = turnsOfDay.sessions(day).last else { return }
        shortest = following.shortest(session.field, after: need(block), but: [.rhythm, .performing, .rapid].contains(block.subject) ? need(block) : nil, length: length)
    }

    /// How much of the block is left.
    var left: Left? {
        guard stage == .training, let block, let course = courses[block.subject] else { return nil }
        if block.kind == .checkUp { return course.placingLeft }
        if course.climbs, block.part != Area.dynamics { return climb }
        if course.isPushing, before + block.seconds >= most { return climb ?? Left(share: 1, text: "until this one rests") }
        // The minutes stand at the top of the page.
        return Left(share: min(1, (before + block.seconds) / end(block)), text: "")
    }

    /// The time of the session; `today`: of its training.
    func time(_ today: Double) -> WorkTime? {
        guard stage == .training, let block, let course = courses[block.subject] else { return nil }
        let own = block.seconds + statistics.waited(block.home, now: now()), seconds = before + own
        if block.kind == .checkUp {
            if own >= begun, asked > 0, own + length(block, until: own) / 2 >= longest(block) { return WorkTime(spent: own, today: today, isEndless: true) }
            return .block(own, limit: longest(block), word: "about ", share: course.placingLeft?.share, today: today)
        }
        if block.subject == .rapid { return .block(seconds, limit: end(block), word: "about ", today: today) }
        // What is begun is finished, however long it takes.
        guard let least = isAlike(block) ? length(ofNext: block, at: own) : shortest, seconds + least / 2 < most else { return WorkTime(spent: seconds, today: today, isEndless: true) }
        return .block(seconds, limit: most, word: "about ", today: today)
    }

    /// Why the block ends by itself.
    private func over(_ isOver: Bool, _ reason: String) -> Bool {
        if isOver { ending = reason }
        return isOver
    }

    /// The training has ended by itself, or was skipped. `isEmpty`: it found nothing to play, and does not come again in this session.
    /// `isSkipped`: the player went on to another training.
    func finish(share: Double?, isEmpty: Bool = false, isSkipped: Bool = false) {
        guard stage == .training, let block, let course = courses[block.subject] else { return }
        if isEmpty {
            log.error("\(block.title, privacy: .public): nothing to play")
            log.notice("nothing to play of \(block.part ?? "all", privacy: .public) in \(block.subject.rawValue, privacy: .public): \(course.path.count) items, \(course.learning.count) being learned, \(course.due.count) due, \(course.items(.waiting).count) waiting\(course.isSpent ? ", nothing left today" : "", privacy: .public)\(course.awaitsPlacement ? ", before its check-up" : "", privacy: .public)")
            if block.piece != nil { skipped[need(block).id, default: 0] += 1 } else if !isOwn(block) { without.insert(block.home) }
        }
        rest()
        var isPlayed = false
        if let step = block.piece, !isEmpty {
            Returning.shared.count(isBack: stood.turn.map { $0.returns > 0 } ?? false)
            PieceTurns.shared.finish(step, since: stood.plays, settings)
            isPlayed = PieceTurns.shared.turns[step.id] != stood.turn
            if isPlayed, !isSkipped { (ending, ahead) = ("the step is over", next(blocks[blocks.count - 1].seconds)) }
        }
        if ending != nil, !isLeft, asked > 0, asked % step(block) == 0 { learn(block, until: blocks[blocks.count - 1].seconds) }
        if block.kind == .area { course.putAwayLeft(in: block.part, until: course.today()) }
        blocks[blocks.count - 1].share = share
        // Skipped or late: what was passed until then counts, and the training begins without the rest of it. With a smaller keyboard it stays as it is until the larger one is back.
        if block.kind == .checkUp, !course.waitsForKeys { if !course.awaitsPlacement { course.finishPlacing() } else if isEmpty || !without.contains(block.home) { course.leaveCheckUp() } }
        blocks[blocks.count - 1].learned = block.kind == .checkUp ? course.awaitsPlacement || course.waitsForKeys ? [] : [course.begins] : course.path.filter { course.isFirm($0) && !firm.contains($0) }.map(course.name)
        // Skipped before anything of it was finished it has not had its turn; nor where of exercises all were skipped or too easy, and nothing of it is left. Once its time is over it had one.
        if block.kind != .checkUp, !isEmpty, !isPlayed, course.worksOneByOne && block.kind == .area ? course.turnsDone == turns && ending != Self.late : ending == nil && asked <= step(block) {
            skipped[need(block).id, default: 0] += 1
            turnsOfDay.giveBack()
        } else if block.kind == .area, !isEmpty || isOwn(block) { course.train(block.part ?? "") }
        course.steer(nil)
        course.focus(on: nil)
        (course.turnTo, course.passTo) = (nil, nil)
        write("end", reason: ending ?? "skipped", seconds: block.seconds, share: share, learned: blocks[blocks.count - 1].learned)
        // Skipped, or left out for today: another field.
        go(isLeft ? nil : beside ?? (ending == nil || isEmpty ? nil : ahead.flatMap { comes($0.area) ? $0 : nil }))
    }

    /// Asked before each question whether its time is over; and where the training has nothing that could be asked, the next one comes.
    func attend(_ trainer: some Asking) {
        trainer.isOver = { [weak self, weak trainer] in self?.closes { trainer?.score.share } == true }
        trainer.onEmpty = { [weak self, weak trainer] in self?.leaves { trainer?.score.share } }
    }
    func attend(_ trainer: some Graded) {
        trainer.isOver = { [weak self, weak trainer] in self?.closes { trainer?.accuracy } == true }
        trainer.onEmpty = { [weak self, weak trainer] in self?.leaves { trainer?.accuracy } }
    }

    func addMore() {
        more += Double(settings.practiceBlock) * 60
        (ending, ahead) = (nil, nil)
        look()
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
            let part = block.part ?? ""
            // That was its turn, unless an exercise is not worked to its end: it goes on today, and tomorrow it does not go before what had none. What was skipped does not go on, and was no turn.
            if block.kind == .area, let course = courses[block.subject] {
                if course.turnsDone > turns || asked > step(block) && !course.isMidway(part) {
                    course.putAwayLeft(in: part, until: course.today())
                    course.train(part)
                } else if course.isMidway(part), course.hasWork(part) { course.breakOff(part) }
            }
            write("end", reason: "the session was ended", seconds: block.seconds)
        }
        if stage == .card, !blocks.isEmpty { blocks.removeLast() }
        courses.values.forEach {
            $0.steer(nil)
            $0.focus(on: nil)
        }
        courses.values.forEach { ($0.arrange, $0.later, $0.knows, $0.sequences, $0.hasOneKey, $0.turnTo, $0.passTo) = (nil, [], nil, nil, false, nil, nil) }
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
