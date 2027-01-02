import Foundation
import Observation

/// Asks the questions of Rapid fire by ear, one right after the other, for the minutes of a round.
@MainActor @Observable
final class RapidTrainer {
    /// Nothing may stand between two questions: the player's own verdict is not asked for here.
    let verdict = OwnVerdict()
    /// `starting`: before the first question. `asking`: the question sounds and its time runs. `missed`: the keys come up before it is heard again, or its answer. `told`: the answer stands there, and
    /// its time runs. `right`: until the keys are let go. `resting`: from then on until the next question.
    enum Phase { case stopped, starting, asking, missed, told, right, resting }
    enum Mark { case plain, right, wrong }

    private(set) var phase = Phase.stopped
    private(set) var item: String?
    /// The notes that are asked.
    private(set) var question: [Written] = []
    /// What stands on the staff: each key that was struck, right or wrong, and nothing else of the answer before it is told.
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
    /// The keys that were the answer, and what was struck after it: the next question comes when none of them is down.
    @ObservationIgnored private var answer: Set<Int> = []
    /// What the first answer was, until it is counted: only once the keys are let go, as the page then needs its time for the lists, and what is played has to be seen at once.
    @ObservationIgnored private var said: (isRight: Bool, seconds: Double, struck: [Int])?
    /// The answer stood there and was not played: until then a key belongs to it, and not to the question that came.
    @ObservationIgnored private var early = -Double.infinity
    /// A key was struck in this question, and so many before it had none.
    @ObservationIgnored private var isAnswered = false
    @ObservationIgnored private var silent = 0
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
        (phase, isOut, since) = (.starting, false, now)
        run {
            try await pause(self.settings.firstWait)
            if let kept = self.kept { self.put(kept.item, kept.notes, misses: kept.misses) } else { self.ask() }
        }
    }

    func stop() {
        guard phase != .stopped else { return }
        log.notice("rapid fire stops")
        task?.cancel()
        player.stop()
        settle()
        book()
        if [.asking, .missed, .told].contains(phase), let item { kept = (item, question, misses) }
        if phase == .asking, misses == 0, left != question.map(\.key) { leave("not answered"); left = question.map(\.key) }
        spend(since)
        clear()
        (phase, since) = (.stopped, nil)
    }

    private func clear() { (item, question, staff, tried, answer, answered, misses, said, isAnswered) = (nil, [], [], nil, [], nil, 0, nil, false) }

    /// The time of a question counts, but not that in which nobody sits there.
    private func spend(_ since: Double?) { if let since { spent += min(now - since, Double(statistics.idle)) } }

    private func ask() {
        let last = question.map(\.key)
        silent = isAnswered || item == nil ? 0 : silent + 1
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
        guard !course.isEmpty, case let item = course.another(of: only) ?? course.next(), let notes = Rapid.notes(item, steps: course[item].stage == .known ? course.needed(item) : course[item].steps, met: course.path.filter { course[$0].stage != .waiting }.compactMap { Int($0) }, after: last, on: settings.room) else {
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
        phase = .asking
        tried = RapidTry(Set(keys), isAnyOctave: !settings.room.hasOctaves(keys), end: now + own.sound + own.answer, down: down)
        if misses == 0 { first = now + own.sound }
        sound(keys, for: own.sound)
        run {
            try await pause(self.own.sound + self.own.answer)
            self.miss()
        }
    }

    /// What is to be answered.
    private func sound(_ keys: [Int], for seconds: Double) {
        play(keys, for: seconds)
        log.notice("heard \(keys.map(String.init).joined(separator: "+"), privacy: .public) last=0")
    }

    private func play(_ keys: [Int], for seconds: Double) {
        do { try player.play([keys], duration: seconds, spacing: 0) } catch { log.error("sound failed: \(error, privacy: .public)") }
    }

    // MARK: The answer

    func key(_ note: Int, _ isDown: Bool) {
        if isDown { down.insert(note) } else { down.remove(note) }
        if isDown, item != nil { isAnswered = true }
        switch phase {
        case .stopped, .starting: return
        case .asking where isDown && now < early: return
        case .asking, .missed, .told: isDown ? press(note) : lift(note)
        case .right, .resting:
            guard isDown else {
                tried?.lift(note, at: now)
                return phase == .right ? rest() : ()
            }
            _ = tried?.press(note, at: now)
            show(note, tried?.isAsked(note) == true)
            // One more key in the same moment: that was another chord.
            if !isSettled, tried?.isAsked(note) == false { return miss() }
            // Nothing of it belongs to the next question, which waits for it.
            (phase, answer) = (.right, answer.union([note]))
            if isSettled { task?.cancel() }
        }
    }

    private func press(_ note: Int) {
        guard var own = tried else { return }
        // The keys of the try before stand there until the next one.
        if phase == .asking, own.struck.isEmpty { staff = [] }
        let verdict = own.press(note, at: now)
        tried = own
        show(note, phase == .asking ? verdict != .wrong : own.isAsked(note))
        // Between two tries the right keys are an answer, and the wrong ones are those of the last one.
        switch verdict {
        case .right: right(own.whole(at: now) ?? [])
        case .wrong: if phase == .asking { miss() }
        case .open: if phase == .told { awaitKeys() }
        }
    }

    private func lift(_ note: Int) {
        tried?.lift(note, at: now)
        if phase == .missed, misses < 2, down.isEmpty { hear() }
    }

    /// A key that was struck, in the moment in which it was: right or wrong.
    private func show(_ note: Int, _ isRight: Bool) {
        // On few keys it may lie in another octave than the answer that stands there.
        if isRight, let index = staff.firstIndex(where: { $0.note.key == note }) ?? staff.firstIndex(where: { $0.mark == .plain && ($0.note.key - note) % 12 == 0 }) { return staff[index].mark = .right }
        guard !staff.contains(where: { $0.note.key == note }) else { return }
        staff.append((question.first { $0.key == note } ?? Written(key: note), isRight ? .right : .wrong))
    }

    private func right(_ keys: Set<Int>) {
        let wasTold = phase == .told
        (phase, answer, answered, isSettled) = (.right, keys, now, wasTold)
        staff = question.map { ($0, .right) }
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
        if misses == 0 { say(true) }
    }
    private func say(_ isRight: Bool) { said = (isRight, max(0, (answered ?? now) - first), tried?.struck ?? []) }

    /// The keys of the answer are let go: what it was is counted, and after the set time the next question comes.
    private func rest(isPlayed: Bool = true) {
        guard answer.isDisjoint(with: down) else { return }
        settle()
        phase = .resting
        book()
        run {
            try await pause(self.own.nextAfter)
            self.early = isPlayed ? -.infinity : now + KeysDown.reaction
            self.ask()
        }
    }

    private func book() {
        guard let item, let (isRight, seconds, struck) = said else { return }
        said = nil
        score.add(isRight)
        statistics.add(course.subject, [(item, isRight)])
        if only.isEmpty { course.answer(heard: item, right: isRight, seconds: seconds) }
        statistics.notes.add(NoteLog.Answer(kind: "rapid", notes: question.map(\.key), chord: Int(item) == nil ? item : nil, played: struck, velocities: [], right: isRight, seconds: seconds, automatic: true))
        log.notice("rapid fire \(item, privacy: .public) \(isRight ? "correct" : "incorrect", privacy: .public) after \(seconds)")
    }

    /// What was asked and not answered stands in the record, too.
    private func leave(_ how: String) {
        statistics.notes.add(NoteLog.Left(training: course.subject.rawValue, how: how, notes: question.map(\.key), chord: item.flatMap { Int($0) == nil ? $0 : nil }, automatic: true))
    }

    /// Wrong, not whole or too late: once more, and after the second time the answer.
    private func miss() {
        guard let item, phase != .missed else { return }
        if misses == 0 { say(false) }
        log.notice("rapid fire \(item, privacy: .public) missed: \(self.tried?.struck.map(String.init).joined(separator: "+") ?? "", privacy: .public)")
        let isLate = tried?.struck.isEmpty != false
        (misses, isSettled, answer, answered) = (misses + 1, true, [], nil)
        if misses > 1, isLate { return tell() }
        phase = .missed
        again()
        if misses < 2, down.isEmpty { return hear() }
        // What the keys of the miss still sound would lie over it, and a wrong key is to be seen before the answer stands there.
        run {
            try await pause(Rapid.lifting)
            self.misses < 2 ? self.hear() : self.tell()
        }
    }

    /// The answer stands there and sounds, and then it is played.
    private func tell() {
        let length = max(own.sound, settings.duration)
        (phase, staff) = (.told, question.map { ($0, .plain) })
        again()
        sound(question.map(\.key), for: length)
        awaitKeys(after: length)
    }

    /// The time of an answer, from the end of the sound and from each key on; then the next question comes all the same. Where nobody sits there it waits.
    private func awaitKeys(after length: Double = 0) {
        guard isAnswered || silent + 1 < Rapid.silent else { return }
        run {
            try await pause(length + self.own.answer)
            log.notice("rapid fire: the answer was not played")
            (self.phase, self.answer) = (.right, Set(self.tried?.struck ?? []))
            self.rest(isPlayed: false)
        }
    }

    /// From now on keys are struck anew, and a wrong one is no end of it.
    private func again() {
        let keys = question.map(\.key)
        tried = RapidTry(Set(keys), isAnyOctave: !settings.room.hasOctaves(keys), end: nil, down: down)
    }

    /// "I don't know": the answer stands there, and it counts as a miss.
    func pass() {
        guard canPass else { return }
        if misses == 0 { say(false) }
        // Who asks for the answer sits there.
        (misses, isAnswered) = (2, true)
        tell()
    }
    var canPass: Bool { phase == .asking || phase == .missed && misses < 2 }

    /// The question is left, and the next one comes. Nothing of it counts. `level`: it was too easy or too hard.
    func skip(_ level: Level? = nil) {
        guard phase != .stopped, let item else { return }
        settle()
        book()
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

    /// The lists beside the question would say what to listen for; and they change in the pause before the next one, as what is played has to be seen at once.
    var isTold: Bool { phase == .stopped || phase == .resting }
    /// The app plays, or the time of an answer runs; what waits for the player is no practice without a key.
    var isAttended: Bool { phase == .starting || canPass }
    var isCorrect: Bool? { [.right, .resting].contains(phase) ? answered != nil : misses > 0 ? false : nil }

    var prompt: String {
        switch phase {
        case .missed where misses > 1: " "
        case .asking, .missed: misses > 0 ? "Once more" : question.count > 1 ? "Play the \(question.count) notes" : "Play the note"
        case .told: question.count > 1 ? "Play these notes" : "Play this note"
        case .starting, .right, .resting: " "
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
