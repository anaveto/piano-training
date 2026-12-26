import Foundation
import Observation

/// Automatic practice: leads from one training to the next. It takes the one with the highest need, ends a block when its
/// aim is reached or nothing is gained any more, and has each training keep the share of right answers in the band that
/// is set. The daily targets play no part in it.
@MainActor @Observable
final class Practice {
    struct Block: Identifiable, Equatable {
        let id: Int
        let subject: Subject
        /// Why it comes now.
        let reason: String
        var seconds = 0.0
        /// The share of right answers, and what has become firm or known.
        var share: Double?
        var learned: [String] = []
    }

    enum Stage: Equatable { case card, training, done }

    private(set) var stage = Stage.card
    private(set) var blocks: [Block] = []
    var block: Block? { blocks.last }
    /// Trainings that the user wants no more of today.
    private(set) var without: Set<Subject>
    /// Seconds that "More of this" adds to the block.
    private(set) var more = 0.0
    @ObservationIgnored private let courses: [Subject: Course]
    @ObservationIgnored private let statistics: Statistics
    @ObservationIgnored private(set) var settings: Settings
    /// What the block is for, what was firm before it, and when something was gained last, in its seconds.
    @ObservationIgnored private var aims: Set<String> = []
    @ObservationIgnored private var firm: Set<String> = []
    @ObservationIgnored private var gain = (steps: 0, at: 0.0)
    /// Why the block ended by itself.
    @ObservationIgnored private var ending: String?
    @ObservationIgnored private var active: Date?
    /// The block is a check-up: it lasts until that is over.
    @ObservationIgnored private var isPlacing = false
    @ObservationIgnored var now: () -> Date = { .now }

    /// `subjects`: the trainings that can be had.
    init(_ courses: [Subject: Course], _ statistics: Statistics, _ settings: Settings) {
        (self.courses, self.statistics) = (courses, statistics)
        self.settings = Self.steered(settings)
        without = Self.notToday
    }

    func start() {
        if blocks.isEmpty { go() }
    }

    /// The settings of a session: every training by itself, and the band in place of the target of sight reading.
    private static func steered(_ settings: Settings) -> Settings {
        var settings = settings
        (settings.autoSolo, settings.autoTheory, settings.autoNotes, settings.autoByEar, settings.autoChords, settings.autoKeys, settings.autoTechnique, settings.autoRhythm, settings.autoHarmony, settings.autoLeads, settings.waitForPedal) = (true, true, true, true, true, true, true, true, true, true, false)
        (settings.target, settings.margin) = ((settings.practiceLow + settings.practiceHigh) / 2, max(1, (settings.practiceHigh - settings.practiceLow) / 2))
        (settings.techniqueTarget, settings.techniqueMargin) = (settings.target, settings.margin)
        (settings.rhythmTarget, settings.rhythmMargin) = (settings.target, settings.margin)
        (settings.harmonyTarget, settings.harmonyMargin) = (settings.target, settings.margin)
        (settings.leadsTarget, settings.leadsMargin) = (settings.target, settings.margin)
        (settings.soloTarget, settings.soloMargin) = (settings.target, settings.margin)
        (settings.passageTarget, settings.passageMargin) = (settings.target, settings.margin)
        return settings
    }

    // MARK: What is needed most

    struct Need { let subject: Subject, value: Double, reason: String }

    /// The trainings by need: how much of the basics is missing, what is due and what is not firm yet; the time each had in the past 7 days against the
    /// others, so that none gets too much or too little; and the days since it was practised.
    static func needs(_ courses: [Subject: Course], _ statistics: Statistics, _ gaps: [SkillReport.Gap] = [], now: Date = .now) -> [Need] {
        let days = Statistics.last(7, now: now)
        let times = courses.mapValues { course in days.reduce(0) { $0 + statistics.seconds(course.subject, on: $1) } }
        // A few passages do not fill as much time as a whole training.
        let weights = courses.mapValues(\.weight), mean = times.values.reduce(0, +) / max(1, weights.values.reduce(0, +))
        return Subject.allCases.compactMap { subject -> Need? in
            guard let course = courses[subject], let time = times[subject], let weight = weights[subject], weight > 0 else { return nil }
            let due = course.due.count, weak = course.drilled.filter { course[$0].shown }.count
            let away = days.reversed().firstIndex { statistics.seconds(subject, on: $0) > 0 }.map { days.count - 1 - days.distance(from: days.startIndex, to: $0) }
            let names = [Subject.notes: ("note", "notes"), .byEar: ("item", "items"), .theory: ("question", "questions"), .chords: ("chord", "chords"), .harmony: ("progression", "progressions"), .leads: ("lead sheet exercise", "lead sheet exercises"), .keys: ("key", "keys"), .technique: ("exercise", "exercises"), .rhythm: ("rhythm", "rhythms"), .passages: ("passage", "passages"), .solo: ("improvisation", "improvisations")][subject]!
            func count(_ number: Int, _ text: String) -> String { "\(number) \(number == 1 ? names.0 + " is" : names.1 + " are") \(text)" }
            let (firm, all) = course.basics
            let parts = [(0.5 * weight * Double(all - firm) / Double(max(1, all)), "\(firm) of the first \(all) \(names.1) are firm"),
                         (0.25 * min(1, Double(due) / 12), count(due, "due today")), (0.25 * min(1, Double(weak) / 4), count(weak, "not firm yet")),
                         (0.25 * weight * min(1, gaps.filter { $0.ability.subject == subject }.reduce(0) { $0 + 4 * ($1.rest - $1.share) }), gaps.first { $0.ability.subject == subject }?.text ?? ""),
                         (max(-1, min(1, (mean * weight - time) / max(mean, 600))), "The least time in the past 7 days"),
                         (0.25 * weight * Double(min(4, away ?? 4)) / 4, away.map { "Not practised for \($0) days" } ?? "Not practised in the past 7 days")]
            let best = parts.max { $0.0 < $1.0 }!
            if course.awaitsPlacement { return Need(subject: subject, value: parts.reduce(course.isPlacing ? 1 : 0) { $0 + $1.0 }, reason: "Check-up: finds where to begin") }
            return Need(subject: subject, value: parts.reduce(0) { $0 + $1.0 }, reason: best.0 > 0 ? best.1 : "To keep it in practice")
        }.sorted { $0.value > $1.value }
    }

    /// What a session would begin with now.
    var needed: Need? { Self.needed(courses, statistics, now: now()) }

    /// Without what was put off for today.
    static func needed(_ courses: [Subject: Course], _ statistics: Statistics, now: Date = .now) -> Need? {
        let without = notToday
        return needs(courses, statistics, SkillMap.shared.report.gaps, now: now).first { !without.contains($0.subject) }
    }

    private func choose() -> Need? {
        let all = Self.needs(courses, statistics, SkillMap.shared.report.gaps, now: now()).filter { !without.contains($0.subject) }
        return all.first { $0.subject != block?.subject } ?? all.first
    }

    // MARK: The session

    /// On to the next block, or to the end.
    private func go() {
        let over = settings.practiceLength > 0 && total >= Double(settings.practiceLength) * 60
        guard !over, let next = choose() else {
            log.notice("practice ends: \(over ? "its time is over" : "nothing is left", privacy: .public)")
            return end()
        }
        blocks.append(Block(id: blocks.count, subject: next.subject, reason: next.reason))
        stage = .card
        log.notice("practice \(next.subject.rawValue, privacy: .public): \(next.reason, privacy: .public)")
        let all = Self.needs(courses, statistics, SkillMap.shared.report.gaps, now: now())
        log.debug("practice chose from \(all.map { "\($0.subject.rawValue) \((100 * $0.value).rounded() / 100) (\($0.reason))" }.joined(separator: ", "), privacy: .public)\(self.without.isEmpty ? "" : ", not today: \(self.without.map(\.rawValue).sorted())", privacy: .public)")
        statistics.notes.add(NoteLog.Step(event: "choice", training: next.subject.rawValue, reason: next.reason, rule: "need", needs: Dictionary(uniqueKeysWithValues: all.map { ($0.subject.rawValue, $0.value) })))
    }

    var total: Double { blocks.reduce(0) { $0 + $1.seconds } }

    /// The card was seen: the training begins.
    func begin() {
        guard stage == .card, let block, let course = courses[block.subject] else { return }
        course.adopt(settings)
        course.steer(Double(settings.practiceLow) / 100...Double(settings.practiceHigh) / 100, gently: blocks.count == 1)
        aims = Set(course.drilled + course.due.prefix(20))
        firm = Set(course.path.filter(course.isFirm))
        (gain, more, active, isPlacing, ending) = ((steps(course), 0), 0, now(), course.awaitsPlacement, nil)
        stage = .training
        statistics.notes.add(NoteLog.Step(event: "begin", training: block.subject.rawValue))
        log.notice("practice \(block.subject.rawValue, privacy: .public) begins, for \(self.aims.count) items")
    }

    private func steps(_ course: Course) -> Int { course.items(.learning).reduce(course.items(.known).count * course.needed) { $0 + course[$1].steps } }

    /// A key or pedal moved: the time since the last one counts unless it was too long.
    func practise() {
        guard stage == .training else { return }
        let time = now(), gap = active.map { time.timeIntervalSince($0) } ?? 0
        if gap > 0, gap <= Double(statistics.idle) { blocks[blocks.count - 1].seconds += gap }
        active = time
    }

    /// A pause began.
    func rest() { active = nil }

    /// Asked between two questions or exercises: the block is over.
    func isOver() -> Bool {
        guard stage == .training, let block, let course = courses[block.subject] else { return true }
        if isPlacing { return over(!course.awaitsPlacement, "the check-up is done") || over(block.seconds >= 900, "15 minutes of check-up") }
        let steps = steps(course)
        if steps > gain.steps { gain = (steps, block.seconds) }
        let long = Double(settings.practiceLong) * 60 + more, short = min(long, Double(settings.practiceShort) * 60 + more)
        if over(block.seconds >= long, "its longest time") { return true }
        guard block.seconds >= short else { return false }
        let reached = aims.allSatisfy { course.isFirm($0) && !course.due.contains($0) }
        return over(reached, "all is firm") || over(block.seconds - gain.at >= 120, "nothing gained for 2 minutes")
    }

    /// Why the block ends by itself.
    private func over(_ isOver: Bool, _ reason: String) -> Bool {
        if isOver { ending = reason }
        return isOver
    }

    /// The training has ended by itself, or was skipped.
    func finish(share: Double?) {
        guard stage == .training, let block, let course = courses[block.subject] else { return }
        blocks[blocks.count - 1].share = share
        // Broken off: what was passed until then counts.
        course.finishPlacing()
        blocks[blocks.count - 1].learned = isPlacing ? [course.begins] : course.path.filter { course.isFirm($0) && !firm.contains($0) }.map(course.name)
        course.steer(nil)
        let ending = ending ?? "skipped", learned = blocks[blocks.count - 1].learned
        log.notice("practice \(block.subject.rawValue, privacy: .public) over after \(Int(block.seconds)) s, right \(share ?? -1): \(ending, privacy: .public); learned \(learned, privacy: .public)")
        statistics.notes.add(NoteLog.Step(event: "end", training: block.subject.rawValue, reason: ending, seconds: block.seconds, share: share, learned: learned))
        go()
    }

    func addMore() {
        more += Double(settings.practiceLong) * 60
        log.notice("practice: more of this")
        statistics.notes.add(NoteLog.Step(event: "more", training: block?.subject.rawValue))
    }

    /// No more of this training today.
    func leaveOut() {
        guard let block else { return }
        without.insert(block.subject)
        statistics.notes.add(NoteLog.Step(event: "not today", training: block.subject.rawValue))
        UserDefaults.standard.set([Statistics.name(.now): without.map(\.rawValue)], forKey: "notToday")
    }

    private static var notToday: Set<Subject> {
        Set((UserDefaults.standard.dictionary(forKey: "notToday")?[Statistics.name(.now)] as? [String] ?? []).compactMap(Subject.init))
    }

    func end() {
        // Broken off in the middle of a block by "End".
        if stage == .training, let block {
            log.notice("practice \(block.subject.rawValue, privacy: .public) broken off after \(Int(block.seconds)) s")
            statistics.notes.add(NoteLog.Step(event: "end", training: block.subject.rawValue, reason: "the session was ended", seconds: block.seconds))
        }
        if stage == .card, !blocks.isEmpty { blocks.removeLast() }
        if stage != .done {
            log.notice("practice over after \(Int(self.total)) s in \(self.blocks.count) blocks")
            statistics.notes.add(NoteLog.Step(event: "over", seconds: total))
        }
        courses.values.forEach { $0.steer(nil) }
        stage = .done
    }

    /// The trainings go by their own settings again.
    func leave(_ settings: Settings) {
        if stage != .done { end() }
        courses.values.forEach { course in
            course.steer(nil)
            course.adopt(settings)
        }
    }
}
