import Foundation
import Observation

/// What is heard besides single notes, tunes, and Theory: something sounds, or is asked in words, and the keys that answer it are judged one by one.
@MainActor @Observable
final class Asker {
    /// `shown`: from the right answer, or a wrong one where the answer is shown, to the next question.
    enum Phase { case stopped, playing, answering, shown }

    private(set) var phase = Phase.stopped
    private(set) var question: Question?
    /// So many moments of the answer are right; all of its notes stand there.
    private(set) var done = 0
    private(set) var helps = false
    private(set) var incorrect = false
    /// The last wrong answer had the right notes, but another one as the lowest.
    private(set) var isTurned = false
    /// The automatic mode brings it in: its name and its notes stand there, and playing it is no answer yet.
    private(set) var isNew = false
    /// A chord that is met for the first time, in a passage: playing its coloured notes is no answer yet, either.
    private(set) var isMet = false
    /// Nothing but what was played stands on the page, and the name of what is asked only once it was found.
    private var isByEar: Bool { course.subject != .theory }
    private(set) var isFound = false
    /// By ear, what was played last until the next try, one after the other or together, and whether each key belongs to the answer.
    private(set) var tried: [[(key: Int, isRight: Bool)]] = []
    /// What is new stands there with its name: by ear once it was found, in Theory at once.
    var isNamed: Bool { isNew && (isFound || !isByEar) }
    /// The answer stands there.
    var isAnswerShown: Bool { isByEar ? isFound : phase == .shown || helps || isNamed }
    private(set) var score = Score()
    private var attempt: Attempt?
    private var misses = 0
    /// What to say of a question that stood open and went, as the settings no longer ask for it; until the next key.
    var gone: String?
    /// The question that stood open when it was stopped: it comes once more, and what was counted of it stays.
    @ObservationIgnored private var kept: (question: Question, isNew: Bool, helps: Bool, misses: Int, isCounted: Bool)?
    /// A question waits that had a wrong answer.
    var isMissed: Bool { kept.map { $0.isCounted || $0.misses > 0 } == true }
    /// The question sounds, for the first time or again, or the answer; and it has sounded.
    private var isSounding = false
    private var wasHeard = false
    private(set) var strays = 0
    @ObservationIgnored private var sounds: Task<Void, Never>?
    /// When the keyboard's turn began; nothing once the first answer was given. And when a key came down or went up last.
    @ObservationIgnored private var asked: Double?
    @ObservationIgnored private var struck = 0.0
    @ObservationIgnored private var down: Set<Int> = []
    /// After a wrong answer, until the question is put once more: what is right counts at once, and what is wrong is no further mistake.
    @ObservationIgnored private var searches = false
    /// A chord that is judged in a moment, when no other key comes down. `rest`: what is left of one, when no other key goes up.
    @ObservationIgnored private var pending: (verdict: Attempt.Verdict, rest: Bool, task: Task<Void, Never>)?
    @ObservationIgnored private var keys = KeyDeck()
    /// Without the automatic mode: what has not been asked yet.
    @ObservationIgnored private var deck: [String] = []
    @ObservationIgnored private var phrases: Set<String> = []
    @ObservationIgnored private var settings = Settings()
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private let player: Player
    @ObservationIgnored private let statistics: Statistics
    let course: Course
    /// Asked before each question: automatic practice goes on to another training.
    @ObservationIgnored var isOver: (() -> Bool)?
    /// Told what comes next; true when it is a question that another trainer asks (EarTrainer.swift).
    @ObservationIgnored var isOther: ((String) -> Bool)?
    /// Told of a question that has a beat; true when it is played in time, by another trainer.
    @ObservationIgnored var onRow: ((Question, _ isNew: Bool) -> Bool)?

    init(_ player: Player, _ statistics: Statistics, _ course: Course) { (self.player, self.statistics, self.course) = (player, statistics, course) }

    /// Counts anew.
    func enter() {
        score = Score()
        statistics.begin(course.subject)
        course.begin(SkillMap.shared.gaps(course.subject))
    }

    /// The settings were changed: the open question stays with its misses, unless they no longer ask for it.
    func adopt(_ settings: Settings) {
        guard settings != self.settings else { return }
        course.adopt(settings)
        let runs = phase != .stopped, stays = question.map { fits($0, settings) } ?? true
        if runs, !stays { stop() }
        take(settings)
        if runs, !stays { start(settings) }
    }

    private func take(_ settings: Settings) {
        let before = own.list
        if let old = kept, settings != self.settings, !fits(old.question, settings) {
            say(old.question, settings)
            (kept, question) = (nil, nil)
        }
        self.settings = settings
        if own.list != before { deck = [] }
    }

    private func say(_ question: Question, _ settings: Settings) {
        log.notice("the open question \(question.item, privacy: .public) goes: \(settings.changes(since: self.settings), privacy: .public)")
        gone = "“\(course.name(question.item))” is gone: the new settings ask for something else."
    }

    /// The settings were changed while another trainer plays a question of this one: whether they still ask for it.
    func keeps(_ row: Question, _ settings: Settings) -> Bool {
        course.adopt(settings)
        let stays = fits(row, settings)
        if !stays { say(row, settings) }
        take(settings)
        return stays
    }

    private func fits(_ question: Question, _ new: Settings) -> Bool {
        let quiz = new[quiz: course.subject], automatic = new[autoQuiz: course.subject]
        return automatic == isAutomatic && (automatic ? course.asks(question.item) : quiz.list.contains(question.item)) && quiz.keys(for: question.item, all: automatic && !quiz.limited).contains(question.key)
    }

    func start(_ settings: Settings) {
        take(settings)
        log.notice("\(self.course.subject.rawValue) starts")
        down = []
        (phase, incorrect, isTurned, isNew, helps, question, attempt, done) = (.playing, false, false, false, false, kept?.question, nil, 0)
        (isFound, tried) = (false, [])
        // The settings may still be changing.
        run {
            try await pause(self.settings.firstWait)
            try await self.ask(self.kept)
        }
    }

    /// The other trainer hands over: this comes now.
    func ask(_ item: String, _ settings: Settings) {
        self.settings = settings
        run { try await self.ask(item: item) }
    }

    /// The other trainer is done with its question: the next one.
    func goOn(_ settings: Settings) {
        self.settings = settings
        run { try await self.ask() }
    }

    /// A question is open: it sounds or waits for its answer.
    var isAttended: Bool { phase == .playing }

    /// It can be heard: in Theory only a passage or a tune, all else is read.
    private var sings: Bool { course.subject != .theory || question?.tune != nil || question?.example != nil }

    var turn: Turn? {
        guard phase != .stopped, sings else { return nil }
        if isSounding || phase == .playing && course.subject != .theory { return .listen }
        return phase == .answering && (wasHeard || course.subject != .theory) ? .play : nil
    }

    /// What is asked for in the question at hand.
    func guide(_ settings: Settings) -> Guide? {
        question.flatMap { Guide.of(course.subject, $0.item, settings, .init(isCheckUp: settings[autoQuiz: course.subject] && course.isPlacing, isOpen: isAnswerShown, asked: $0.key)) }
    }

    func stop() {
        if phase != .stopped { log.notice("\(self.course.subject.rawValue) stops") }
        task?.cancel()
        drop()
        hush()
        if kept == nil, phase == .playing || phase == .answering, let question { kept = (question, isNew, helps, misses, misses > 0 || phase == .answering && asked == nil) }
        (phase, question, attempt, done, incorrect) = (.stopped, kept?.question, nil, 0, false)
    }

    /// Plays the question again; it is then answered from its beginning.
    func replay() {
        guard phase == .answering, sings else { return }
        log.notice("question played again")
        task?.cancel()
        if question?.tune == nil { begin() }
        sound()
    }

    /// One of the answers in words is tapped: as its key.
    func choose(_ number: Int) {
        key(Question.keys[number], true)
        key(Question.keys[number], false)
    }

    func key(_ note: Int, _ down: Bool) {
        struck = now
        if down { self.down.insert(note) } else { self.down.remove(note) }
        guard phase == .answering, question != nil, attempt != nil else {
            if down {
                log.notice("no effect \(note): \(self.course.subject.rawValue, privacy: .public) is \("\(self.phase)", privacy: .public)")
                if turn == .listen { strays += 1 }
            }
            return
        }
        // A key goes up: the chord was meant as it stood.
        if !down, let pending, pending.verdict == .complete, !pending.rest, attempt?.isNew(note) != false { goOn() }
        guard phase == .answering, attempt != nil else { return }
        if down, gone != nil { gone = nil }
        if down, attempt!.played.isEmpty {
            // An answer need not wait for the end of what was heard before.
            if !searches { task?.cancel() }
            hush()
            (incorrect, isTurned, tried) = (false, false, [])
        } else if down, isSounding { hush() }
        let asks = attempt!.done, verdict = attempt!.key(note, down)
        if down, isByEar { keep(note, verdict, asks) }
        if down || pending?.rest == true { drop() }
        done = attempt!.done
        switch verdict {
        case .open, .moment: break
        case .right: right()
        case .wrong: wrong()
        case .complete, .turned:
            pending = (verdict, !down, Task {
                guard (try? await pause(verdict != .complete || !down ? 0.3 : self.question?.tune == nil ? 0.06 : 0.15)) != nil, !Task.isCancelled else { return }
                verdict == .complete ? goOn() : wrong(turned: true)
            })
        }
    }

    /// Keeps a key for the page: a note by itself, or one more of the chord whose keys are down.
    private func keep(_ note: Int, _ verdict: Attempt.Verdict, _ moment: Int) {
        guard let question, moment < question.answer.count else { return }
        let want = question.answer[moment].map(\.key)
        if want.count == 1 { return tried.append([(note, verdict != .wrong)]) }
        tried = [(tried.last ?? []).filter { down.contains($0.key) && $0.key != note } + [(note, verdict != .wrong || (own.exact ? want.contains(note) : want.contains { ($0 - note) % 12 == 0 }))]]
    }

    /// The chord is right.
    private func goOn() {
        drop()
        let verdict = attempt?.advance()
        done = attempt?.done ?? 0
        if verdict == .right { right() }
    }

    private func drop() {
        pending?.task.cancel()
        pending = nil
    }

    private var own: Quiz { settings[quiz: course.subject] }
    private var isAutomatic: Bool { settings[autoQuiz: course.subject] }

    /// The chords that were found for a tune, as far as the user is.
    var found: [Harmonising.Found] { attempt?.found ?? [] }

    private func right() {
        drop()
        guard let question else { return }
        log.notice("quiz \(question.item, privacy: .public) correct")
        if isNew || isMet { course.shown(question.item) } else { count(true) }
        // The tune is heard with the chords that were found.
        if let tune = question.tune { self.question?.sounds = tune.sounds(found.map(\.notes), tempo: own.tempo) }
        (phase, incorrect, isTurned, done, isFound) = (.shown, false, false, question.answer.count, true)
        tried = tried.suffix(question.answer.count).map { $0.map { ($0.key, true) } }
        // Found by ear: it sounds once more with its name.
        next(playing: isNew ? isByEar : own.repeats)
    }

    private func wrong(turned: Bool = false) {
        drop()
        guard let question, let attempt else { return }
        if searches {
            log.notice("quiz \(question.item, privacy: .public) not it: \(attempt.played, privacy: .public), another try")
            let next = attempt.again(down)
            (self.attempt, incorrect, isTurned, done) = (next, next.played.isEmpty, turned, next.done)
            return
        }
        log.notice("quiz \(question.item, privacy: .public) incorrect after \(attempt.done), \(attempt.played, privacy: .public)")
        if !isNew, !isMet { count(false) }
        (incorrect, isTurned, misses) = (true, turned, misses + 1)
        if turned, let last = tried.last, let low = last.map(\.key).min() { tried[tried.count - 1] = last.map { ($0.key, $0.key != low) } }
        if own.shows, !isNew {
            (phase, done) = (.shown, isByEar ? 0 : question.answer.count)
            return next(playing: true)
        }
        if !isByEar, misses >= own.help { helps = true }
        // Who plays on is not interrupted, however slowly, and need not wait: what is right counts from now on.
        (searches, self.attempt) = (true, attempt.again(down))
        done = self.attempt!.done
        let before = done, rest = max(1, own.spacing)
        run {
            // Not into the next try: all keys are up for a while.
            repeat { try await pause(max(0.05, self.struck + rest - now)) } while !self.down.isEmpty || now < self.struck + rest || self.done > before
            self.searches = false
            self.attempt = self.attempt?.again(self.down)
            self.done = self.attempt?.done ?? 0
            if self.course.subject == .theory { self.question.map { self.say($0, 0) } } else { self.sound() }
        }
    }

    /// The question is left, and the next one comes. Nothing of it counts.
    func skip() {
        if isCheckUp { return pass() }
        guard phase != .stopped, let question else { return }
        log.notice("quiz \(question.item, privacy: .public) skipped")
        drop()
        player.stop()
        (asked, attempt, done, incorrect, isTurned, phase, tried) = (nil, nil, 0, false, false, .playing, [])
        run { try await self.ask() }
    }
    var isCheckUp: Bool { isAutomatic && course.isPlacing }

    /// "I don't know", in a check-up: the answer sounds, in Theory it stands there, and the next question comes.
    func pass() {
        guard phase == .answering, course.isPlacing, let question else { return }
        drop()
        if asked != nil {
            asked = nil
            score.add(false)
            statistics.add(course.subject, [(question.item, false)])
            course.pass(question.item)
            statistics.notes.add(NoteLog.Answer(kind: course.subject == .theory ? "theory" : "byear", notes: question.notes, chord: question.item, symbol: "\(question.key.rawValue)", played: [], velocities: [],
                                                right: false, seconds: nil, automatic: isAutomatic))
        }
        (phase, incorrect, isTurned, done, tried) = (.shown, false, false, isByEar ? 0 : question.answer.count, [])
        next(playing: true)
    }

    /// Only the first answer tells what is known: the next ones come after the question was heard again.
    private func count(_ right: Bool) {
        guard let question, let attempt, let asked else { return }
        let seconds = now - asked
        self.asked = nil
        score.add(right)
        statistics.add(course.subject, [(question.item, right)])
        course.answer(heard: question.item, right: right, seconds: seconds)
        // In place of a chord the item, and the key as its symbol.
        statistics.notes.add(NoteLog.Answer(kind: course.subject == .theory ? "theory" : "byear", notes: question.notes, chord: question.item, symbol: "\(question.key.rawValue)", played: attempt.played, velocities: statistics.notes.velocities(attempt.played),
                                            right: right, seconds: seconds, automatic: isAutomatic))
    }

    private func next(playing: Bool) {
        run {
            try await pause(self.own.spacing)
            if playing, let question = self.question {
                self.sound()
                try await pause(question.end + self.own.spacing)
            }
            try await self.ask()
        }
    }

    private func begin() {
        guard let question else { return }
        (attempt, done) = (Attempt(question, exact: own.exact), 0)
    }

    private func ask(_ again: (question: Question, isNew: Bool, helps: Bool, misses: Int, isCounted: Bool)? = nil, item given: String? = nil) async throws {
        (kept, wasHeard, isFound, tried) = (nil, false, false, [])
        if let again {
            log.notice("the open question once more")
            (question, isNew, helps, misses, asked) = (again.question, again.isNew, again.helps, again.misses, nil)
            return try await put(again.question, isCounted: again.isCounted)
        }
        if given == nil, isOver?() == true {
            question = nil
            return stop()
        }
        let own = own, automatic = isAutomatic, isTheory = course.subject == .theory
        (phase, incorrect, isTurned, isNew, helps, misses, asked) = (.playing, false, false, false, false, 0, nil)
        var item = given ?? ""
        if given != nil {} else if automatic {
            item = course.next(not: question?.item)
            if isOther?(item) == true {
                question = nil
                return stop()
            }
        } else {
            if deck.isEmpty { deck = own.list.shuffled() }
            guard !deck.isEmpty else {
                log.notice("no question: nothing is chosen in \(self.course.subject.rawValue, privacy: .public)")
                return question = nil
            }
            item = deck.removeLast()
        }
        guard let kind = Quiz.kind(item) else { return log.error("no question: \(item, privacy: .public) is of no kind") }
        var keys = own.keys(for: item, all: automatic && !own.limited)
        if automatic {
            // The keys that occur most come first, as many as there would be with so few signs.
            let few = keys.filter { $0.place <= Double(course.signs(for: item)) }
            if !few.isEmpty { keys = few }
        }
        let key = self.keys.next(kind.rawValue, from: keys)
        isNew = automatic && own.showNew && ![.voices, .side, .tune].contains(kind) && course.isNew(item)
        isMet = isTheory && automatic && kind == .made && course.isNew(item)
        // No passage twice, as long as there are others.
        for _ in 0..<30 {
            // Passages of real pieces are easy ones at first, and harder with each step.
            var next = isTheory ? .theory(item, in: key, tempo: own.tempo, met: isMet, most: isMet ? 3 : automatic && !course.isPlacing ? course[item].stage == .known ? 10 : 3 + 2 * Double(course[item].steps) : 6)
                : Question(item, in: key, tempo: own.tempo, given: own.gives(item, course, isCheckUp: isCheckUp), bass: own.bassLevel, upper: own.chordLevel)
            if let own = next, own.example != nil, !isFresh(own) { question = nil; continue }
            if next?.engrave(tempo: own.tempo) == false { continue }
            question = next
            break
        }
        guard let question else { return log.error("quiz \(item, privacy: .public) cannot be asked in \(key.name, privacy: .public)") }
        if kind.hasBeat, onRow?(question, isNew) == true {
            phase = .stopped
            return stop()
        }
        try await put(question, isCounted: false)
    }

    private func put(_ question: Question, isCounted: Bool) async throws {
        log.notice("quiz \(question.item, privacy: .public) asked in \(question.key.name, privacy: .public)\(self.isNew ? " new" : "", privacy: .public)")
        let given = question.given.map { $0.map(\.key) }, answer = question.answer.map { $0.map(\.key) }
        log.notice("on the page: \(question.asks ?? "no words", privacy: .public), \(question.signature) signs, notes \(isAnswerShown ? answer : given, privacy: .public)\(isAnswerShown ? ", the answer, as \(self.isNew ? "it is new" : "help")" : "", privacy: .public); the answer is \(answer, privacy: .public)\(isCounted ? ", counted already" : "", privacy: .public)")
        begin()
        // A passage with something new is heard before it is answered; the other questions of Theory are read.
        let item = course[question.item], isFirst = question.example != nil && settings[autoQuiz: .theory] && !course.isPlacing && item.stage == .learning && item.steps == 0
        if course.subject == .theory, !isFirst { say(question, 0) } else {
            sound()
            try await pause(question.last + 0.15)
        }
        asked = isCounted ? nil : now
        phase = .answering
    }

    private func isFresh(_ question: Question) -> Bool {
        phrases.insert("\(question.example!.id) \(question.example!.marked?.lowerBound ?? 0) \(question.kind)").inserted
    }

    private func sound() {
        guard let question else { return }
        say(question, question.last)
        do { try player.perform(question.sounds) } catch { log.error("sound failed: \(error, privacy: .public)") }
        sounds?.cancel()
        (isSounding, wasHeard) = (true, true)
        // The answer is heard to its end; a question is open as its last note begins.
        sounds = Task { if (try? await pause(phase == .shown ? question.end : question.last + 0.15)) != nil { isSounding = false } }
    }

    private func hush() {
        sounds?.cancel()
        isSounding = false
        player.stop()
    }

    private func say(_ question: Question, _ last: Double) {
        log.notice("heard \(question.answer.map { $0.map { "\($0.key)" }.joined(separator: "+") }.joined(separator: " "), privacy: .public) last=\(last)")
    }

    private func run(_ work: @escaping () async throws -> Void) {
        task?.cancel()
        if phase != .answering { searches = false }
        task = Task { try? await work() }
    }
}

extension Settings {
    /// Of Notes and chords by ear, of Playing by ear, or of Theory.
    subscript(quiz subject: Subject) -> Quiz {
        get { subject == .theory ? theory : subject == .notes ? heard : byEar }
        set { if subject == .theory { theory = newValue } else if subject == .notes { heard = newValue } else { byEar = newValue } }
    }
    subscript(autoQuiz subject: Subject) -> Bool {
        get { subject == .theory ? autoTheory : subject == .notes ? autoNotes : autoByEar }
        set { if subject == .theory { autoTheory = newValue } else if subject == .notes { autoNotes = newValue } else { autoByEar = newValue } }
    }
}
