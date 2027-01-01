import Foundation
import Observation

/// Asks the questions of Rapid fire by ear, one right after the other, for the minutes of a round.
@MainActor @Observable
final class RapidTrainer {
    /// Nothing may stand between two questions: the player's own verdict is not asked for here.
    let verdict = OwnVerdict()
    /// `bearing`: a C sounds and stands there before the first question. `asking`: the question sounds and its time runs. `missed`: the keys come up before it is heard again. `told`: the answer
    /// stands there until it was played. `right`: until the right keys are lifted.
    enum Phase { case stopped, bearing, asking, missed, told, right }
    enum Mark { case plain, right, wrong }

    private(set) var phase = Phase.stopped
    private(set) var item: String?
    /// The notes that are asked.
    private(set) var question: [Written] = []
    /// What stands on the staff: nothing of the answer before it is told.
    private(set) var staff: [(note: Written, mark: Mark)] = []
    /// So many tries at the question failed.
    private(set) var misses = 0
    private(set) var score = Score()
    /// The minutes of the round are over.
    private(set) var isAtEnd = false
    private(set) var isOut = false
    let gone: String? = nil
    @ObservationIgnored private var tried: RapidTry?
    @ObservationIgnored private var down: Set<Int> = []
    /// The keys that were the answer: the next question comes when none of them is down.
    @ObservationIgnored private var answer: Set<Int> = []
    /// A right answer counts once no other key can belong to it any more.
    @ObservationIgnored private var isSettled = true
    /// The end of its sound at the first try, and when the right keys were down.
    @ObservationIgnored private var first = 0.0
    @ObservationIgnored private var answered: Double?
    /// Seconds of the round before this question, and since when it is there.
    @ObservationIgnored private var spent = 0.0
    @ObservationIgnored private var since: Double?
    /// The question that stood open when it was stopped.
    @ObservationIgnored private var kept: (item: String, notes: [Written], misses: Int)?
    @ObservationIgnored private var settings = Settings()
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private let player: Player
    @ObservationIgnored private let statistics: Statistics
    let course: Course
    @ObservationIgnored var isOver: (() -> Bool)?
    @ObservationIgnored var onEmpty: (() -> Void)?

    /// Asked again from the history: only these, and what is new or known in the course stays as it is.
    @ObservationIgnored private let only: [String]
    /// The notes that were left open when it was stopped: in the record once, however often it is stopped.
    @ObservationIgnored private var left: [Int]?

    init(_ player: Player, _ statistics: Statistics, _ course: Course, only: [String] = []) { (self.player, self.statistics, self.course, self.only) = (player, statistics, course, only) }

    private var own: Rapid { settings.rapid }

    // MARK: The course of a round

    func enter() {
        (score, spent, isAtEnd) = (Score(), 0, false)
        statistics.begin(course.subject)
        course.begin(SkillMap.shared.gaps(course.subject))
    }

    func adopt(_ settings: Settings) {
        guard settings != self.settings else { return }
        course.adopt(settings)
        // Of other keys the open question may have none.
        let stays = settings.room == self.settings.room && (item ?? kept?.item).map(course.path.contains) ?? true, runs = phase != .stopped
        if runs, !stays { stop() }
        if !stays { kept = nil }
        self.settings = settings
        if runs, !stays { start(settings) }
    }

    func start(_ settings: Settings) {
        stop()
        adopt(settings)
        if isAtEnd { enter() }
        // Automatic practice does it by itself.
        if isOver == nil, spent == 0 { course.steer(Double(settings.practiceLow) / 100...Double(settings.practiceHigh) / 100) }
        log.notice("rapid fire starts")
        (isOut, since) = (false, now)
        // The first note of all would have nothing to be heard against.
        let note = Written(key: settings.room.near(60))
        (phase, staff) = (.bearing, [(note, .plain)])
        run {
            try await pause(self.settings.firstWait)
            self.play([note.key], for: 0.5)
            try await pause(1.2)
            if let kept = self.kept { self.put(kept.item, kept.notes, misses: kept.misses) } else { self.ask(not: "\(note.key)") }
        }
    }

    func stop() {
        guard phase != .stopped else { return }
        log.notice("rapid fire stops")
        task?.cancel()
        player.stop()
        settle()
        if [.asking, .missed, .told].contains(phase), let item { kept = (item, question, misses) }
        if phase == .asking, misses == 0, left != question.map(\.key) { leave("not answered"); left = question.map(\.key) }
        spend(since)
        clear()
        (phase, since) = (.stopped, nil)
    }

    private func clear() { (item, question, staff, tried, answer, answered, misses) = (nil, [], [], nil, [], nil, 0) }

    /// The time of a question counts, but not that in which nobody sits there.
    private func spend(_ since: Double?) { if let since { spent += min(now - since, Double(statistics.idle)) } }

    private func ask(not other: String? = nil) {
        let last = question.map(\.key), before = item
        clear()
        left = nil
        spend(since)
        since = now
        if isOver?() ?? (spent >= Double(60 * own.minutes)) {
            // In Automatic practice something else follows.
            isAtEnd = isOver == nil
            log.notice("the round is over: \(self.score.right) of \(self.score.answers)")
            return stop()
        }
        guard !course.isEmpty, case let item = only.filter { $0 != before }.randomElement() ?? only.first ?? course.next(not: other), let notes = Rapid.notes(item, steps: course[item].stage == .known ? course.needed(item) : course[item].steps, met: course.path.filter { course[$0].stage != .waiting }.compactMap { Int($0) }, after: last, on: settings.room) else {
            stop()
            isOut = true
            onEmpty?()
            return
        }
        put(item, settings.room.lying(notes), misses: 0)
    }

    private func put(_ item: String, _ notes: [Written], misses: Int) {
        clear()
        (kept, self.item, question, self.misses) = (nil, item, notes, misses)
        log.notice("question \(item, privacy: .public) of rapid fire")
        if misses > 1 { tell() } else { hear() }
    }

    /// The question sounds, and from its end on the time of the answer runs.
    private func hear() {
        let keys = question.map(\.key)
        (phase, staff) = (.asking, [])
        tried = RapidTry(Set(keys), isAnyOctave: !settings.room.hasOctaves(keys), begin: now, end: now + own.sound + own.answer, down: down)
        if misses == 0 { first = now + own.sound }
        sound(keys, for: own.sound)
        watch()
    }

    /// What is to be answered.
    private func sound(_ keys: [Int], for seconds: Double) {
        play(keys, for: seconds)
        log.notice("heard \(keys.map(String.init).joined(separator: "+"), privacy: .public) last=0")
    }

    private func play(_ keys: [Int], for seconds: Double) {
        do { try player.play([keys], duration: seconds, spacing: 0) } catch { log.error("sound failed: \(error, privacy: .public)") }
    }

    private func watch() {
        guard let end = tried?.missed else { return }
        run {
            try await pause(max(0, end - now))
            self.miss()
        }
    }

    // MARK: The answer

    func key(_ note: Int, _ isDown: Bool) {
        if isDown { down.insert(note) } else { down.remove(note) }
        switch phase {
        case .stopped, .bearing: return
        case .asking, .missed, .told: isDown ? press(note) : lift(note)
        case .right:
            if isDown { _ = tried?.press(note, at: now) } else { tried?.lift(note, at: now) }
            // One more key in the same moment: that was another chord.
            if isDown, !isSettled, tried?.isAsked(note) == false {
                show(note)
                miss()
            } else if answer.isDisjoint(with: down) {
                settle()
                ask()
            }
        }
    }

    private func press(_ note: Int) {
        guard var own = tried else { return }
        let said = own.press(note, at: now)
        tried = own
        if phase != .missed, own.struck.last == note { show(note) }
        // Between two tries the right keys are an answer, and the wrong ones are those of the last one.
        switch said {
        case .right: right(own.whole(at: now) ?? [])
        case .wrong: if phase == .asking { miss() }
        case .open: if phase == .asking { watch() }
        }
    }

    private func lift(_ note: Int) {
        tried?.lift(note, at: now)
        if phase == .asking { watch() } else if phase == .missed, down.isEmpty { hear() }
    }

    /// The keys that were struck. Which of them are right is not said while another try follows.
    private func show(_ note: Int) {
        let own = question.first { $0.key == note } ?? Written(key: note)
        if phase == .told {
            guard tried?.isAsked(note) == true else { return staff.append((own, .wrong)) }
            // On few keys it may lie in another octave.
            if let index = staff.firstIndex(where: { $0.note.key == note }) ?? staff.firstIndex(where: { $0.mark == .plain && ($0.note.key - note) % 12 == 0 }) { staff[index].mark = .right }
        } else if !staff.contains(where: { $0.note.key == note }) { staff.append((own, .plain)) }
    }

    private func right(_ keys: Set<Int>) {
        let wasTold = phase == .told
        (phase, answer, answered, isSettled) = (.right, keys, now, wasTold)
        staff = staff.filter { $0.mark != .wrong }.map { ($0.note, .right) }
        task?.cancel()
        // After its answer was told another key is no mistake any more.
        if wasTold { return }
        run {
            try await pause(Rapid.together)
            self.settle()
        }
    }

    /// Only the first answer counts, as in every training: for the second one the question was heard twice.
    private func settle() {
        guard phase == .right, !isSettled else { return }
        isSettled = true
        if misses == 0 { count(true) }
    }

    private func count(_ isRight: Bool) {
        guard let item else { return }
        score.add(isRight)
        statistics.add(course.subject, [(item, isRight)])
        let seconds = max(0, (answered ?? now) - first)
        if only.isEmpty { course.answer(heard: item, right: isRight, seconds: seconds) }
        statistics.notes.add(NoteLog.Answer(kind: "rapid", notes: question.map(\.key), chord: Int(item) == nil ? item : nil, played: tried?.struck ?? [], velocities: [], right: isRight, seconds: seconds, automatic: true))
        log.notice("rapid fire \(item, privacy: .public) \(isRight ? "correct" : "incorrect", privacy: .public) after \(seconds)")
    }

    /// What was asked and not answered stands in the record, too.
    private func leave(_ how: String) {
        statistics.notes.add(NoteLog.Left(training: course.subject.rawValue, how: how, notes: question.map(\.key), chord: item.flatMap { Int($0) == nil ? $0 : nil }, automatic: true))
    }

    /// Wrong, not whole or too late: once more, and after the second time the answer.
    private func miss() {
        guard let item, phase == .asking || phase == .right else { return }
        if misses == 0 { count(false) }
        log.notice("rapid fire \(item, privacy: .public) missed: \(self.tried?.struck.map(String.init).joined(separator: "+") ?? "", privacy: .public)")
        (misses, isSettled, answer, answered) = (misses + 1, true, [], nil)
        if misses > 1 { return tell() }
        (phase, staff) = (.missed, staff.map { ($0.note, .wrong) })
        again()
        afterLifting { self.hear() }
    }

    /// The answer stands there and sounds, and then it is played.
    private func tell() {
        (phase, staff) = (.told, question.map { ($0, .plain) })
        again()
        afterLifting { self.sound(self.question.map(\.key), for: max(self.own.sound, self.settings.duration)) }
    }

    /// From now on keys are struck anew, with all the time for them.
    private func again() {
        let keys = question.map(\.key)
        tried = RapidTry(Set(keys), isAnyOctave: !settings.room.hasOctaves(keys), begin: now, end: nil, down: down)
    }

    /// What the keys of the miss still sound would lie over it.
    private func afterLifting(_ work: @escaping () -> Void) {
        task?.cancel()
        if down.isEmpty { return work() }
        run {
            try await pause(Rapid.lifting)
            work()
        }
    }

    /// "I don't know": the answer stands there, and it counts as a miss.
    func pass() {
        guard canPass else { return }
        if misses == 0 { count(false) }
        misses = 2
        tell()
    }
    var canPass: Bool { phase == .asking || phase == .missed }

    /// The question is left, and the next one comes. Nothing of it counts. `level`: it was too easy or too hard.
    func skip(_ level: Level? = nil) {
        guard phase != .stopped, let item else { return }
        settle()
        // Once it was answered it is not left.
        if phase == .asking, misses == 0 { leave(level.how) }
        if let level {
            let undo = course.wayBack(), said = course.say(level, of: item)
            statistics.note(said, course)
            course.tell(said) { [weak self] in
                undo()
                self?.course.wanted = item
                self?.skip()
            }
        }
        log.notice("rapid fire \(item, privacy: .public) \(level?.rawValue ?? "skipped", privacy: .public)")
        player.stop()
        ask()
    }

    private func run(_ work: @escaping () async throws -> Void) {
        task?.cancel()
        task = Task {
            guard !Task.isCancelled else { return }
            try? await work()
        }
    }

    // MARK: What the page says

    /// The lists beside the question would say what to listen for.
    var isTold: Bool { !canPass && phase != .bearing }
    /// The app plays, or the time of an answer runs; what waits for the player is no practice without a key.
    var isAttended: Bool { phase == .bearing || canPass }
    var isCorrect: Bool? { phase == .right && misses < 2 ? true : misses > 0 ? false : nil }

    var prompt: String {
        switch phase {
        case .bearing: "This is \(staff.first.map { Rapid.name("\($0.note.key)") ?? "" } ?? "")"
        case .asking, .missed: misses > 0 ? "Once more" : question.count > 1 ? "Play the \(question.count) notes" : "Play the note"
        case .told: question.count > 1 ? "Play these notes" : "Play this note"
        case .right: " "
        case .stopped: isAtEnd ? ended : " "
        }
    }

    /// The staves for all that can be asked now, so that they stand still from one question to the next.
    var room: StaffLayout.Room {
        let notes = course.path.filter { course[$0].stage != .waiting }.compactMap { Int($0) } + [60, 72] + staff.map(\.note.key), steps = notes.map { Written(key: $0).step }
        return .init(steps: (steps.min() ?? 28)...(steps.max() ?? 35), count: 1, chords: true)
    }

    /// What the round was.
    private var ended: String { "\(counted(score.answers, "question")) in \(counted(own.minutes, "minute"))\(score.share.map { ", \(SkillReport.percent($0)) right at once" } ?? "")" }

    func guide(_ settings: Settings) -> Guide? { .of(.rapid, "", settings, .init(isCheckUp: false, isOpen: !canPass)) }
}
