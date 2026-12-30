import Foundation
import Observation

/// The answers since a training was entered, and how many of them were right.
struct Score {
    private(set) var right = 0
    private(set) var answers = 0
    mutating func add(_ correct: Bool) {
        answers += 1
        if correct { right += 1 }
    }
    static func + (one: Score, other: Score) -> Score { Score(right: one.right + other.right, answers: one.answers + other.answers) }
}

/// Single notes by ear: plays a random sequence, compares it with what the keyboard sends, then goes on or repeats it.
@MainActor @Observable
final class Trainer {
    /// `shown`: from a correct answer to the next question, and after a wrong one if so set; the sheet music stands then.
    enum Phase { case stopped, playing, answering, shown }

    private(set) var phase = Phase.stopped
    /// The last answer to the current question was wrong.
    private(set) var incorrect = false
    /// The notes were right, but lay in another octave.
    private(set) var isShifted = false
    private(set) var question: [Int] = []
    private(set) var played: [Int] = []
    private(set) var score = Score()
    /// The question is a note that the automatic mode brings in: playing it is no answer yet.
    private(set) var isNew = false
    /// The new note was found: its name is told.
    private(set) var isNamed = false
    /// What was played last, until the next try, and whether it was right: all that the page shows.
    private(set) var tried: [(key: Int, isRight: Bool)] = []
    /// What to say of a question that stood open and went, as the settings no longer ask for it; until the next key.
    var gone: String?
    /// The question that stood open when it was stopped: it comes once more, and what was counted of it stays.
    @ObservationIgnored private var kept: (question: [Int], isNew: Bool, isCounted: Bool)?
    /// A question waits that had a wrong answer.
    var isMissed: Bool { kept?.isCounted == true }
    /// When the keyboard's turn began; nothing once the first answer to the question was given.
    @ObservationIgnored private var asked: Double?
    /// The last keys, as many as were asked.
    @ObservationIgnored private var tail: [Int] = []
    /// The question sounds, for the first time or again, or the answer. The keys may answer already; the first one ends it.
    private var isSounding = false
    private(set) var strays = 0
    @ObservationIgnored private var sounds: Task<Void, Never>?
    /// A question has sounded since it was started.
    private var isAsked = false
    @ObservationIgnored private var settings = Settings()
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private let player: Player

    @ObservationIgnored private let statistics: Statistics
    let course: Course
    /// Asked before each question: automatic practice goes on to another training.
    @ObservationIgnored var isOver: (() -> Bool)?
    /// Told what comes next; true when it is a question that another trainer asks (EarTrainer.swift).
    @ObservationIgnored var isOther: ((String) -> Bool)?
    /// Told of a row; true when it is played in time, by another trainer.
    @ObservationIgnored var onRow: ((Question, _ isNew: Bool) -> Bool)?

    init(_ player: Player, _ statistics: Statistics, _ course: Course) {
        (self.player, self.statistics, self.course) = (player, statistics, course)
    }

    /// Counts anew.
    func enter() {
        score = Score()
        statistics.begin(.notes)
        course.begin(SkillMap.shared.gaps(course.subject))
    }

    /// The settings were changed: the open question stays, unless they no longer ask for it.
    func adopt(_ settings: Settings) {
        guard settings != self.settings else { return }
        course.adopt(settings)
        let runs = phase != .stopped, stays = question.isEmpty || fits(question, settings)
        if runs, !stays { stop() }
        take(settings)
        if runs, !stays { start(settings) }
    }

    private func take(_ settings: Settings) {
        if let own = kept, settings != self.settings, !fits(own.question, settings) {
            say(own.question, settings)
            kept = nil
        }
        self.settings = settings
    }

    private func say(_ question: [Int], _ settings: Settings) {
        log.notice("the open question \(question, privacy: .public) goes: \(settings.changes(since: self.settings), privacy: .public)")
        gone = "“\(question.map { course.name("\($0)") }.joined(separator: " "))” is gone: the new settings ask for something else."
    }

    /// The settings were changed while another trainer plays a row of this one: whether they still ask for it.
    func keeps(_ row: Question, _ settings: Settings) -> Bool {
        course.adopt(settings)
        let stays = fits(row.notes, settings)
        if !stays { say(row.notes, settings) }
        self.settings = settings
        return stays
    }

    private func fits(_ question: [Int], _ new: Settings) -> Bool {
        new.autoNotes == settings.autoNotes && (new.autoNotes ? question.allSatisfy { course.asks("\($0)") } && (question.count == 1 || course.asks("x\(question.count)")) : question.count == new.count && question.allSatisfy(new.notes.contains))
    }

    /// Starts with a new question, or with the one that stood open.
    func start(_ settings: Settings) {
        take(settings)
        log.notice("notes starts")
        guard settings.autoNotes || !settings.notes.isEmpty else {
            log.notice("no question: no note is chosen")
            return stop()
        }
        (isNew, isNamed, tried) = (false, false, [])
        phase = .playing
        incorrect = false
        played = []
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

    func stop() {
        if phase != .stopped { log.notice("notes stops") }
        task?.cancel()
        hush()
        if phase == .playing && isAsked || phase == .answering { kept = (question, isNew, phase == .answering && asked == nil) }
        (phase, incorrect, isNew, isNamed, isAsked) = (.stopped, false, false, false, false)
    }

    /// A question is open: it sounds or waits for its answer.
    var isAttended: Bool { phase == .playing }

    var turn: Turn? { phase == .stopped ? nil : phase == .playing || isSounding ? .listen : phase == .answering ? .play : nil }

    /// Plays the question again; a sequence is then answered from its first note.
    func replay() {
        guard phase == .answering else { return }
        log.notice("question played again")
        task?.cancel()
        played = []
        sound()
    }

    func key(_ note: Int, _ down: Bool) {
        guard down, phase == .answering else {
            if down {
                log.notice("no effect \(note): notes is \("\(self.phase)", privacy: .public)")
                if turn == .listen { strays += 1 }
            }
            return
        }
        if gone != nil { gone = nil }
        if played.isEmpty {
            // An answer need not wait for the end of what is heard.
            task?.cancel()
            if isSounding { hush() }
            (incorrect, isShifted, tried) = (false, false, [])
        }
        played.append(note)
        tried.append((note, note == question[played.count - 1]))
        tail = Array((tail + [note]).suffix(question.count))
        // After a wrong answer the right one counts wherever it begins.
        if asked == nil, tail == question { (played, tried) = (tail, tail.map { ($0, true) }) }
        guard played.count == question.count else { return }
        let right = played == question
        log.notice("played \(self.played, privacy: .public) correct=\(right)")
        (incorrect, isShifted) = (!right, !right && played.map { $0 % 12 } == question.map { $0 % 12 })
        if isNew {
            isNamed = right
            if right {
                course.shown("\(question[0])")
                phase = .shown
            } else {
                played = []
            }
            return run {
                try await pause(self.settings.spacing)
                self.sound()
                guard right else { return }
                // Found by ear: it sounds once more with its name.
                try await pause(self.times.end + self.settings.spacing)
                try await self.ask()
            }
        }
        // Only the first answer counts, and tells what is known: the next ones come after the question was heard again.
        let seconds = asked.map { now - $0 }
        if let seconds {
            course.answer(question, played, seconds: seconds)
            score.add(right)
            statistics.add(.notes, zip(question, played).map { ("\($0)", $0 == $1) })
        }
        asked = nil
        statistics.notes.add(NoteLog.Answer(kind: "ear", notes: question, played: played, velocities: statistics.notes.velocities(played),
                                            right: right, seconds: seconds, automatic: settings.autoNotes))
        let show = right || settings.showAnswer
        if show { phase = .shown } else { played = [] }
        run {
            try await pause(self.settings.spacing)
            if show {
                if !right || self.settings.repeatCorrect {
                    self.sound()
                    try await pause(self.times.end + self.settings.spacing)
                }
                try await self.ask()
            } else {
                self.sound()
            }
        }
    }

    /// The question is left, and the next one comes. Nothing of it counts.
    func skip() {
        if isCheckUp { return pass() }
        guard phase != .stopped, !question.isEmpty else { return }
        log.notice("notes \(self.question, privacy: .public) skipped")
        player.stop()
        (asked, played, tried, incorrect, isShifted, phase) = (nil, [], [], false, false, .playing)
        run { try await self.ask() }
    }
    var isCheckUp: Bool { settings.autoNotes && course.isPlacing }

    /// "I don't know", in a check-up: the answer sounds, and the next question comes.
    func pass() {
        guard phase == .answering, course.isPlacing else { return }
        if asked != nil {
            course.pass(question.count > 1 ? "x\(question.count)" : "\(question[0])")
            score.add(false)
            statistics.add(.notes, question.map { ("\($0)", false) })
            statistics.notes.add(NoteLog.Answer(kind: "ear", notes: question, played: [], velocities: [], right: false, seconds: nil, automatic: settings.autoNotes))
        }
        (asked, played, tried, phase, incorrect, isShifted) = (nil, [], [], .shown, false, false)
        run {
            self.sound()
            try await pause(self.times.end + self.settings.spacing)
            try await self.ask()
        }
    }

    private func ask(_ again: (question: [Int], isNew: Bool, isCounted: Bool)? = nil, item: String? = nil) async throws {
        if again == nil, item == nil, isOver?() == true { return stop() }
        let item = item ?? (again == nil && settings.autoNotes ? course.next(not: question.last.map { "\($0)" }) : nil)
        if let item, isOther?(item) == true { return stop() }
        let next = again.map { ($0.question, $0.isNew) } ?? (settings.autoNotes ? course.question(item, after: question) : (nextQuestion(from: settings.notes, count: settings.count, after: question), false))
        if next.0.count > 1, onRow?(Question(row: next.0), false) == true {
            (phase, question) = (.stopped, next.0)
            return stop()
        }
        kept = nil
        phase = .playing
        played = []
        (incorrect, isNamed, tried) = (false, false, [])
        (question, isNew) = next
        tail = []
        log.notice("question \(self.question, privacy: .public)\(self.isNew ? " new" : "", privacy: .public)")
        isAsked = true
        sound()
        try await pause(times.lastStart)
        asked = again?.isCounted == true ? nil : now
        phase = .answering
    }

    private var times: (lastStart: Double, end: Double) {
        player.times(question.count, duration: settings.duration, spacing: settings.spacing)
    }

    private func sound() {
        log.notice("sound \(self.question, privacy: .public) duration=\(self.settings.duration) spacing=\(self.settings.spacing)")
        do { try player.play(question.map { [$0] }, duration: settings.duration, spacing: settings.spacing) } catch {
            log.error("sound failed: \(error, privacy: .public)")
        }
        sounds?.cancel()
        isSounding = true
        sounds = Task { if (try? await pause(times.end)) != nil { isSounding = false } }
    }

    private func hush() {
        sounds?.cancel()
        isSounding = false
        player.stop()
    }

    private func run(_ work: @escaping () async throws -> Void) {
        task?.cancel()
        task = Task { try? await work() }
    }
}

/// Chord training: shows a chord symbol until the keys held down are the notes of that chord, in any octave and order.
@MainActor @Observable
final class ChordTrainer {
    private(set) var chord: Chord?
    /// The chord as it is written this time.
    private(set) var symbol = ""
    private(set) var correct: Bool?
    /// The last wrong answer had the right notes, but another one as the lowest.
    private(set) var isTurned = false
    /// What the sheet music shows until the next chord: the right answer as it was played, or after a wrong one, if so
    /// set, the chord as it is written.
    private(set) var answer: [Written] = []
    /// The automatic mode brings this chord in. Its notes come up at a wrong answer, or when none comes for a while.
    private(set) var isNew = false
    /// The chord is not new, but this way of writing it is: the name of the way for the course.
    private(set) var newWriting: String?
    private(set) var help: [Written] = []
    private(set) var score = Score()
    /// When the chord was asked; nothing once the first answer to it was given.
    @ObservationIgnored private var asked: Double?
    /// The wrong answer is counted: once, until all keys are up.
    @ObservationIgnored private var counted = false
    /// It runs. Stopped with a chord that stands open, this one comes once more, and what was counted of it stays.
    private var isOn = false
    /// What to say of a question that stood open and went, as the settings no longer ask for it; until the next key.
    private(set) var gone: String?
    @ObservationIgnored private var kept: (chord: Chord, symbol: String, isNew: Bool, newWriting: String?, help: [Written], isCounted: Bool)?
    /// Keys still down from the chord before that the new one does not have; they are no answer to it.
    @ObservationIgnored private var left: Set<Int> = []
    @ObservationIgnored private var held: Set<Int> = []
    @ObservationIgnored private var pressed = false
    /// The most notes that sounded together since all keys were up.
    @ObservationIgnored private var fullest = 0
    /// An answer that is judged in a moment, when no other key comes down: a chord's keys never come all at once.
    /// `rest`: it is what is left when a key went up.
    @ObservationIgnored private var pending: (judgement: Judgement, rest: Bool, task: Task<Void, Never>)?
    @ObservationIgnored private var settings = Settings()
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private let player: Player

    @ObservationIgnored private let statistics: Statistics
    let course: Course
    /// Asked before each question: automatic practice goes on to another training.
    @ObservationIgnored var isOver: (() -> Bool)?

    init(_ player: Player, _ statistics: Statistics, _ course: Course) {
        (self.player, self.statistics, self.course) = (player, statistics, course)
    }

    /// Counts anew.
    func enter() {
        score = Score()
        statistics.begin(.chords)
        course.begin(SkillMap.shared.gaps(course.subject))
    }

    /// The settings were changed: the open chord stays, unless they no longer ask for it.
    func adopt(_ settings: Settings) {
        guard settings != self.settings else { return }
        course.adopt(settings)
        let runs = isOn && chord.map { fits($0, settings) } == false
        if runs { stop() }
        if let own = kept, !fits(own.chord, settings) {
            log.notice("the open chord \(own.symbol, privacy: .public) goes: \(settings.changes(since: self.settings), privacy: .public)")
            gone = "“\(own.symbol)” is gone: the new settings ask for something else."
            (kept, chord, help) = (nil, nil, [])
        }
        self.settings = settings
        if runs { start(settings) }
    }

    private func fits(_ chord: Chord, _ new: Settings) -> Bool {
        guard new.autoChords == settings.autoChords else { return false }
        if new.autoChords { return course.asks(chord.id) }
        return new.byFrequency ? new.frequent.prefix(new.frequentCount).contains { $0.id == chord.id } : new.chords.contains(chord.type) && new.roots.contains(chord.root)
    }

    func start(_ settings: Settings) {
        let again = kept.flatMap { settings == self.settings || fits($0.chord, settings) ? $0 : nil }
        (self.settings, kept, isOn) = (settings, nil, true)
        log.notice("chords starts")
        task?.cancel()
        player.stop()
        held = []
        ask(again)
    }

    func stop() {
        if isOn { log.notice("chords stops") }
        task?.cancel()
        drop()
        player.stop()
        if isOn, answer.isEmpty, let chord { kept = (chord, symbol, isNew, newWriting, help, asked == nil) } else { (chord, help) = (nil, []) }
        (isOn, correct, answer) = (false, nil, [])
    }

    /// A chord is open.
    var isAttended: Bool { false }

    func key(_ note: Int, _ down: Bool) {
        guard isOn else { return }
        // A key goes up: the chord was meant as it stood.
        if !down, let pending, pending.judgement == .right, !pending.rest { right() }
        if down {
            if gone != nil { gone = nil }
            if held.isEmpty, correct == false, answer.isEmpty { (correct, isTurned) = (nil, false) }
            held.insert(note)
            pressed = true
        } else {
            held.remove(note)
            left.remove(note)
        }
        let held = self.held.subtracting(left)
        drop()
        guard let chord, pressed else { return }
        if self.held.isEmpty {
            // Let go before it was complete.
            if correct == nil, answer.isEmpty, fullest > 2 {
                log.notice("chord \(self.symbol, privacy: .public) let go before it was complete, \(self.fullest) notes at the most")
                wrong()
            }
            (fullest, counted) = (0, false)
        }
        guard !held.isEmpty else { return }
        fullest = max(fullest, Set(held.map { $0 % 12 }).count)
        let judgement = chord.judge(held, omissions: settings.omissions, rootless: settings.rootless, rootLowest: settings.rootLowest)
        if correct == true {
            // Keys of the same chord that come down a moment later belong to the answer.
            if down, judgement != .wrong { answer = chord.written(held) }
        } else if answer.isEmpty {
            switch judgement {
            // Keys never go up all at once either: what is left counts only when it is held.
            case .right: wait(down ? 0.06 : 0.3, for: judgement, rest: !down)
            case .bass where down: wait(0.3, for: judgement)
            case .wrong where down: wrong()
            default: break
            }
        }
    }

    private func wait(_ seconds: Double, for judgement: Judgement, rest: Bool = false) {
        pending = (judgement, rest, Task {
            guard (try? await pause(seconds)) != nil, !Task.isCancelled else { return }
            judgement == .right ? right() : wrong(turned: true)
        })
    }

    private func drop() {
        pending?.task.cancel()
        pending = nil
    }

    private func right() {
        drop()
        guard let chord else { return }
        log.notice("chord \(self.symbol, privacy: .public) correct")
        (correct, isTurned) = (true, false)
        count(true)
        answer = chord.written(held.subtracting(left))
        goOn(playing: settings.chordRepeat)
    }

    private func wrong(turned: Bool = false) {
        drop()
        guard let chord else { return }
        log.notice("chord \(self.symbol, privacy: .public) incorrect \(self.held.subtracting(self.left).sorted(), privacy: .public)\(turned ? ", the lowest note" : "", privacy: .public)")
        (correct, isTurned) = (false, turned)
        if !counted { count(false) }
        counted = true
        if isNew || newWriting != nil, settings.chordHelp {
            help = chord.notes
        } else if settings.chordShowAnswer {
            answer = chord.notes
            goOn(playing: true)
        }
    }

    /// The chord is left, and the next one comes. Nothing of it counts.
    func skip() {
        if isCheckUp { return pass() }
        guard isOn, let chord else { return }
        log.notice("chord \(chord.id, privacy: .public) skipped")
        task?.cancel()
        drop()
        player.stop()
        (asked, correct, isTurned, answer) = (nil, nil, false, [])
        ask()
    }
    var isCheckUp: Bool { settings.autoChords && course.isPlacing }

    /// "I don't know", in a check-up: the notes stand there and sound, and the next chord comes.
    func pass() {
        guard isOn, course.isPlacing, answer.isEmpty, let chord, let item else { return }
        drop()
        if asked != nil {
            course.pass(item)
            score.add(false)
            statistics.add(.chords, [(item, false)])
            statistics.notes.add(NoteLog.Answer(kind: "chord", chord: item, symbol: symbol, played: [], velocities: [], right: false, seconds: nil, automatic: settings.autoChords))
        }
        (asked, correct, isTurned, answer) = (nil, nil, false, chord.notes)
        goOn(playing: true)
    }

    /// Playing the notes that stand there is no answer.
    private func count(_ right: Bool) {
        guard let item, help.isEmpty else { return log.notice("not counted: the notes of the chord stood there") }
        // Only the first answer counts.
        let seconds = asked.map { now - $0 }, keys = held.subtracting(left).sorted()
        if let seconds {
            course.answer(chord: item, right: right, seconds: seconds)
            score.add(right)
            statistics.add(.chords, [(item, right)])
        }
        asked = nil
        statistics.notes.add(NoteLog.Answer(kind: "chord", chord: item, symbol: symbol, played: keys, velocities: statistics.notes.velocities(keys),
                                            right: right, seconds: seconds, automatic: settings.autoChords))
        if right, let newWriting { course.see(writing: newWriting) }
    }

    private var item: String? { chord?.id }

    private func goOn(playing: Bool) {
        task?.cancel()
        task = Task {
            do {
                try await pause(settings.chordSpacing)
                if playing {
                    let keys = answer.map(\.key)
                    log.notice("chord sound \(keys, privacy: .public)")
                    do { try player.play([keys], duration: settings.chordDuration, spacing: 0) } catch {
                        log.error("sound failed: \(error, privacy: .public)")
                    }
                    try await pause(player.times(1, duration: settings.chordDuration, spacing: 0).end + settings.chordSpacing)
                }
                ask()
            } catch {}
        }
    }

    private func ask(_ again: (chord: Chord, symbol: String, isNew: Bool, newWriting: String?, help: [Written], isCounted: Bool)? = nil) {
        if again == nil, isOver?() == true {
            chord = nil
            return stop()
        }
        isNew = false
        newWriting = nil
        help = []
        drop()
        if let again { (chord, symbol, isNew, newWriting, help) = (again.chord, again.symbol, again.isNew, again.newWriting, again.help) } else if settings.autoChords {
            let next = course.next(not: item)
            chord = Chord(id: next)
            // In a check-up nobody has to guess: after the same wait the notes are shown.
            isNew = course.isNew(next) || course.isPlacing
            // Another way of writing it only when the chord itself is no trouble any more.
            write(other: course.isFirm(next))
        } else {
            chord = settings.byFrequency ? frequent() : chosen()
            write(other: true)
        }
        (correct, isTurned) = (nil, false)
        answer = []
        pressed = false
        fullest = 0
        counted = false
        left = held.filter { chord?.pitchClasses.contains($0 % 12) != true }
        asked = again?.isCounted == true ? nil : now
        log.notice("chord \(self.chord == nil ? "-" : self.symbol, privacy: .public) asked \(self.item ?? "", privacy: .public)")
        if chord == nil { log.error("no chord to ask: \(self.settings.autoChords ? "chosen by the course" : self.settings.byFrequency ? "the \(self.settings.frequentCount) most frequent" : "\(self.settings.chords.count) kinds on \(self.settings.roots.count) roots", privacy: .public)") }
        guard isNew || newWriting != nil, settings.chordHelp, help.isEmpty else { return }
        task = Task {
            do {
                try await pause(settings.chordHelpAfter)
                guard let chord, let item, answer.isEmpty, help.isEmpty else { return }
                log.notice("chord \(self.symbol, privacy: .public) shown")
                // A new way of writing says nothing about the chord.
                if isNew { course.answer(chord: item, right: false, seconds: nil) }
                if let newWriting { course.see(writing: newWriting) }
                asked = nil
                help = chord.notes
            } catch {}
        }
    }

    /// One of the most frequent chords, not the last one again.
    private func frequent() -> Chord? {
        let choices = settings.frequent.prefix(settings.frequentCount).map(\.id)
        return (choices.filter { $0 != item }.randomElement() ?? choices.randomElement()).flatMap(Chord.init(id:))
    }

    /// One of the chosen kinds on one of the chosen roots; one of three with a bass note where such ones are wanted.
    private func chosen() -> Chord? {
        let choices = settings.roots.flatMap { root in settings.chords.map { (root, $0) } }
        let others = choices.filter { $0.0 != chord?.root || $0.1 != chord?.type }
        guard let (root, type) = others.randomElement() ?? choices.randomElement() else { return nil }
        let low = settings.frequent.filter { $0.root == root && $0.type == type && $0.bass != nil }.randomElement()?.bass
        return Chord(root: root, type: type, bass: Int.random(in: 0..<3) == 0 ? low : nil)
    }

    /// Sets the symbol: in the usual way, or by chance in another one, with the other name of the root, too.
    private func write(other: Bool) {
        guard let usual = chord else { return symbol = "" }
        symbol = usual.symbol
        guard other else { return }
        func chance(_ part: Int) -> Bool { Int.random(in: 0..<100 * part) < settings.otherWritings }
        // C♭ and B♯ are rarer than C♯ and D♭.
        let named = Chord(root: usual.root, type: usual.type, bass: usual.bass, otherRoot: chance(blackKeys.contains(usual.root) ? 1 : 8))
        let kind = chance(1) ? usual.type.writings.randomElement() : nil
        chord = named
        symbol = named.written(as: kind ?? usual.type.rawValue)
        guard let kind, settings.autoChords else { return }
        let way = "\(usual.type.rawValue) \(kind)"
        if course.isUnseen(writing: way) { newWriting = way }
    }
}

var now: Double { ProcessInfo.processInfo.systemUptime }

/// Without a tolerance it ends up to a twentieth later, and a key on the last note of a long row was lost. Where it is stopped in the moment in which it
/// ends, nothing comes after it either: a chord was asked after the page had stopped.
@MainActor func pause(_ seconds: Double) async throws {
    try await Task.sleep(for: .seconds(seconds), tolerance: .zero)
    try Task.checkCancellation()
}
