import Foundation
import Observation

/// An answer that is taken as a whole, for the player's own verdict: what was played at each moment of the question, and what of it was right. As long as it is
/// right, a chord ends as in an `Attempt` alone. After a wrong key only the hands say where the next one begins: with keys that come down when some of this
/// chord go up, just before or just after.
struct TakenAnswer {
    /// `low`: its lowest key, where only that one is wrong. `found`: a chord that fits the tune.
    struct Moment { var keys: Set<Int> = [], wrong: Set<Int> = [], low: Int?, isRight = false, found: Harmonising.Found? }

    let question: Question, exact: Bool
    private(set) var moments: [Moment] = []
    private var events: [(note: Int, isDown: Bool, time: Double)] = []
    /// Keys that come down or go up within this time do so together.
    private static let together = 0.25

    init(_ question: Question, exact: Bool) { (self.question, self.exact) = (question, exact) }

    private var answer: [[Written]] { question.answer }
    /// Only notes one after the other.
    private var isSingle: Bool { answer.allSatisfy { $0.count == 1 } }
    var played: [Int] { events.filter(\.isDown).map(\.note) }
    /// When the last key came down.
    var last: Double { events.last { $0.isDown }?.time ?? 0 }
    var isRight: Bool { moments.count == answer.count && moments.allSatisfy(\.isRight) }
    /// All notes were right, but not all of the lowest ones.
    var isTurned: Bool { !isRight && moments.count == answer.count && moments.allSatisfy { $0.isRight || $0.wrong.isEmpty && $0.low != nil } }
    /// As much was played as was asked for. Chords have no fixed number of keys: the last one is there when all keys are up. Where the page does not say how
    /// many notes there are, only a rest ends them.
    var isWhole: Bool { !question.hidesCount && moments.count == answer.count && (isSingle || held(events.count).isEmpty) }
    /// Right so far, and not all of it, where only a rest ended it: it may not have been meant as the end.
    var isUnfinished: Bool { question.hidesCount && moments.count < answer.count && moments.allSatisfy(\.isRight) }
    var isAtRest: Bool { !moments.isEmpty && held(events.count).isEmpty }

    mutating func key(_ note: Int, _ down: Bool, _ time: Double) {
        events.append((note, down, time))
        var attempt = Attempt(question, exact: exact), start = 0
        moments = []
        if isSingle {
            for note in played {
                let isRight = moments.count < answer.count && attempt.key(note, true) != .wrong
                if !isRight { _ = attempt.advance() }
                moments.append(Moment(keys: [note], wrong: isRight ? [] : [note], isRight: isRight))
            }
        } else {
            while moments.count < answer.count, let (own, end) = moment(from: start, &attempt) {
                moments.append(own)
                start = end
            }
        }
    }

    /// The keys that are down before an event.
    private func held(_ index: Int) -> Set<Int> {
        var keys: Set<Int> = []
        for event in events[..<index] { if event.isDown { keys.insert(event.note) } else { keys.remove(event.note) } }
        return keys
    }

    /// The keys belong there, each by itself.
    private func fit(_ notes: some Sequence<Int>, _ place: Int) -> Bool {
        var empty = Attempt(question, exact: exact)
        for _ in 0..<place { _ = empty.advance() }
        return notes.allSatisfy { note in
            var other = empty
            return other.key(note, true) != .wrong
        }
    }

    /// The next moment and the event after it; nothing while it may still go on.
    private func moment(from start: Int, _ attempt: inout Attempt) -> (Moment, Int)? {
        let want = answer[moments.count], classes = Set(want.map { $0.key % 12 }), before = attempt
        var own = Moment(), down = held(start), ready: Double?
        // Of the chord before; they are no part of this one. For a tune any chord may come, and only the one that is found says what of them belongs to it.
        let earlier = down
        var left = down.filter { question.tune != nil || !classes.contains($0 % 12) }
        func ended(_ attempt: inout Attempt) -> Moment {
            _ = attempt.advance()
            if question.tune != nil { own.found = attempt.found.last }
            if let found = own.found { own.keys = own.keys.union(earlier).filter { key in found.notes.contains { $0.key % 12 == key % 12 } } }
            return own
        }
        for (index, event) in events.enumerated().dropFirst(start) {
            let (note, isDown, time) = event
            if isDown {
                if let ready, time >= ready, moments.count < answer.count - 1 { return (ended(&attempt), index) }
                down.insert(note)
                let verdict = attempt.key(note, true)
                if want.count == 1 {
                    if verdict == .wrong { _ = attempt.advance() }
                    return (Moment(keys: [note], wrong: verdict == .wrong ? [note] : [], isRight: verdict != .wrong), index + 1)
                }
                own.keys.formUnion(down.subtracting(left))
                // Another key may still come down with it.
                if verdict == .complete { (own.isRight, ready) = (true, time + (question.tune == nil ? 0.06 : 0.15)) }
                // What fitted a tune was the beginning of a longer chord.
                if verdict == .open, question.tune != nil { (own.isRight, ready) = (false, nil) }
                if verdict == .wrong {
                    attempt = before
                    return byHands(from: start, &attempt)
                }
            } else {
                let verdict = attempt.key(note, false), wasLeft = left.remove(note) != nil
                down.remove(note)
                // Without its fifth a chord is there once a key goes up.
                if verdict == .complete { own.isRight = true }
                if own.isRight, !wasLeft { ready = time }
                guard !own.keys.isEmpty, down.subtracting(left).isEmpty else { continue }
                if own.isRight { return (ended(&attempt), index + 1) }
                var other = before
                if let end = byHands(from: start, &other) {
                    attempt = other
                    return end
                }
            }
        }
        return nil
    }

    /// The next moment, where something in it is wrong or missing.
    private func byHands(from start: Int, _ attempt: inout Attempt) -> (Moment, Int)? {
        let place = moments.count, least = min(3, answer[place].count)
        /// The keys that come down together from an event on, and until when.
        func together(_ index: Int) -> (keys: [Int], end: Double) {
            var keys: [Int] = [], end = events[index].time
            for event in events[index...] where event.isDown && event.time <= end + Self.together { keys.append(event.note); end = event.time }
            return (keys, end)
        }
        func goesUp(_ keys: Set<Int>, _ index: Int, _ end: Double) -> Bool { events[index...].contains { !$0.isDown && keys.contains($0.note) && $0.time <= end + Self.together } }
        guard let first = events.indices.dropFirst(start).first(where: { events[$0].isDown }) else { return nil }
        // What stays down from the chord before was meant to be in this one, too.
        let end = together(first).end
        var down = held(start).filter { !goesUp([$0], start, end) }, keys = down, most = 0, isLifted = false, last: Double?
        for (index, event) in events.enumerated().dropFirst(start) {
            if event.isDown {
                if let last, most >= least, place < answer.count - 1 {
                    let next = together(index), isLeft = isLifted || event.time > last + Self.together && goesUp(down, index, next.end)
                    // A key that is put right in the same chord.
                    if isLeft, !fit(next.keys, place) || fit(next.keys, place + 1) { return (judged(keys, start..<index, &attempt), index) }
                }
                down.insert(event.note)
                keys.insert(event.note)
                (most, last, isLifted) = (max(most, down.count), event.time, false)
            } else if down.remove(event.note) != nil {
                isLifted = true
                // Let go before it was complete; one or two notes may be a search.
                if down.isEmpty, most >= least { return (judged(keys, start..<(index + 1), &attempt), index + 1) }
                if down.isEmpty { most = 0 }
            }
        }
        return nil
    }

    private func judged(_ keys: Set<Int>, _ part: Range<Int>, _ attempt: inout Attempt) -> Moment {
        let place = moments.count
        var own = Moment(keys: keys, wrong: keys.filter { !fit([$0], place) }), strange: Int?
        for index in part {
            let event = events[index]
            switch attempt.key(event.note, event.isDown) {
            case .complete: own.isRight = true
            case .open where event.isDown && question.tune != nil: own.isRight = false
            case .turned: own.low = held(index + (event.isDown ? 1 : 0)).filter { fit([$0], place) }.min()
            // Each fits, but not together.
            case .wrong where event.isDown: strange = strange ?? event.note
            default: break
            }
        }
        _ = attempt.advance()
        // For a tune it is the chord that fits or not, none of its notes alone.
        if question.tune != nil {
            if strange != nil || !own.isRight { (own.wrong, own.isRight) = (keys, false) } else { (own.wrong, own.found) = ([], attempt.found.last) }
            return own
        }
        if own.wrong.isEmpty, !own.isRight, own.low == nil, let strange { own.wrong = [strange] }
        if !own.wrong.isEmpty { own.isRight = false }
        if own.isRight { own.low = nil }
        return own
    }

    /// What the app finds. Of notes one after the other as many as possible are right.
    var pairs: [PlayedAnswer.Pair] {
        let isExact = Attempt(question, exact: exact).exact
        guard isSingle, question.side == nil, !isRight else {
            return answer.indices.map { index in
                let own = moments[index]
                return (index, index, own.isRight ? nil : own.wrong.isEmpty ? own.low.map { [$0] } ?? [] : own.wrong)
            }
        }
        let keys = moments.map { $0.keys.first! }, wanted = answer.map { $0[0].key }, isBound = isExact || question.isLine
        // A line may lie octaves away, all of it.
        let shifts = isExact || !question.isLine ? [0] : Set(keys.flatMap { key in wanted.map { key - $0 } }.filter { $0 % 12 == 0 } + [0]).sorted { (abs($0), $0) < (abs($1), $1) }
        var best: (cost: Int, pairs: [PlayedAnswer.Pair]) = (.max, [])
        for shift in shifts {
            let own = PlayedAnswer.lineUp(keys, wanted.count) { isBound ? keys[$0] - wanted[$1] == shift : (keys[$0] - wanted[$1]) % 12 == 0 }
            if own.cost < best.cost { best = own }
        }
        return best.pairs
    }
}

/// What is heard besides single notes, tunes, and Theory: something sounds, or is asked in words, and the keys that answer it are judged one by one.
@MainActor @Observable
final class Asker {
    var verdict = OwnVerdict()
    /// `shown`: from the right answer, or a wrong one where the answer is shown, to the next question.
    enum Phase { case stopped, playing, answering, shown }

    private(set) var phase = Phase.stopped
    private(set) var question: Question?
    /// So many moments of the answer are right; all of its notes stand there.
    private(set) var done = 0
    /// So many were played, right or not yet judged.
    var reached: Int { taken?.moments.count ?? done }
    private(set) var helps = false
    private(set) var incorrect = false
    /// The last wrong answer had the right notes, but another one as the lowest.
    private(set) var isTurned = false
    /// The answer was asked for, and not given.
    private(set) var isPassed = false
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
    /// The answer, from the moment that the player is asked for a verdict on it until the question is put again or the next one comes.
    private(set) var given: PlayedAnswer?
    private(set) var score = Score()
    private var attempt: Attempt?
    /// In place of the attempt, where the player's own verdict comes first: the answer is taken as a whole.
    private var taken: TakenAnswer?
    /// The app's verdict on it, until the player has said something. Who leaves before that has answered all the same.
    @ObservationIgnored private var judging: (() -> OwnVerdict.Judged)?
    /// When the answer has sounded.
    @ObservationIgnored private var heard = 0.0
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
    /// There is no keyboard: only what is answered by a tap comes.
    @ObservationIgnored var isTapped = false

    init(_ player: Player, _ statistics: Statistics, _ course: Course) { (self.player, self.statistics, self.course) = (player, statistics, course) }

    /// Counts anew.
    func enter() {
        score = Score()
        statistics.begin(course.subject)
        course.begin(SkillMap.shared.gaps(course.subject))
    }

    /// The settings were changed: the open question stays with its misses, unless they no longer ask for it. It comes once more where the player's own verdict was switched on or off.
    func adopt(_ settings: Settings) {
        guard settings != self.settings else { return }
        course.adopt(settings)
        let runs = phase != .stopped, stays = question.map { stays($0, settings) && settings.asksVerdict(course.subject) == self.settings.asksVerdict(course.subject) } ?? true
        if runs, !stays { stop() }
        take(settings)
        if runs, !stays { start(settings) }
    }

    private func take(_ settings: Settings) {
        let before = own.list, tempo = own.tempo
        if let old = kept, !stays(old.question, settings) {
            say(old.question, settings)
            (kept, question) = (nil, nil)
        }
        self.settings = settings
        kept?.question.slow(by: Double(tempo) / Double(own.tempo))
        if own.list != before { deck = [] }
    }

    private func say(_ question: Question, _ settings: Settings) {
        log.notice("the open question \(question.item, privacy: .public) goes: \(settings.changes(since: self.settings), privacy: .public)")
        // Without new settings it is the keyboard that is missing.
        if settings != self.settings { gone = "“\(course.name(question.item))” is gone: the new settings ask for something else." }
    }

    /// The settings were changed while another trainer plays a question of this one: whether they still ask for it.
    func keeps(_ row: Question, _ settings: Settings) -> Bool {
        course.adopt(settings)
        let stays = stays(row, settings)
        if !stays { say(row, settings) }
        take(settings)
        return stays
    }
    func start(_ settings: Settings) {
        settle()
        kept = kept ?? open
        take(settings)
        log.notice("\(self.course.subject.rawValue) starts")
        down = []
        (phase, incorrect, isTurned, isNew, helps, question, attempt, done) = (.playing, false, false, false, false, kept?.question, nil, 0)
        (taken, given, isFound, tried) = (nil, nil, false, [])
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
        guard phase != .stopped, !verdict.isOpen, sings else { return nil }
        if isSounding || phase == .playing && course.subject != .theory { return .listen }
        return phase == .answering && (wasHeard || course.subject != .theory) ? .play : nil
    }

    /// What is asked for in the question at hand.
    func guide(_ settings: Settings) -> Guide? {
        question.flatMap { Guide.of(course.subject, $0.item, settings, .init(isCheckUp: settings[autoQuiz: course.subject] && course.isPlacing, isOpen: isAnswerShown, asked: $0.key)) }
    }

    /// Nothing of what is chosen can be asked, and the page says so.
    private func end() {
        stop()
        gone = nothingToAsk
    }

    func stop() {
        if phase != .stopped { log.notice("\(self.course.subject.rawValue) stops") }
        settle()
        task?.cancel()
        drop()
        hush()
        kept = kept ?? open
        (phase, question, attempt, done, incorrect) = (.stopped, kept?.question, nil, 0, false)
        (taken, given) = (nil, nil)
    }

    private func settle() {
        verdict.drop()
        if taken?.isUnfinished == true { judging = nil }
        _ = judging?()
    }

    /// What stands open.
    private var open: (question: Question, isNew: Bool, helps: Bool, misses: Int, isCounted: Bool)? {
        phase == .playing || phase == .answering ? question.map { ($0, isNew, helps, misses, misses > 0 || asked == nil) } : nil
    }

    /// It could be asked with these settings, too.
    private func stays(_ question: Question, _ settings: Settings) -> Bool {
        let old = own, new = settings[quiz: course.subject], automatic = settings[autoQuiz: course.subject]
        return automatic == isAutomatic && settings.room == self.settings.room && (new.first, new.bassLevel, new.chordLevel) == (old.first, old.bassLevel, old.chordLevel) && (!isTapped || question.isTapped)
            && (automatic ? course.asks(question.item) : new.list.contains(question.item)) && new.keys(for: question.item, all: automatic && !new.limited).contains(question.key)
    }

    /// Not in a check-up, which asks all kinds.
    func hasTapped(_ settings: Settings) -> Bool {
        let automatic = settings[autoQuiz: course.subject]
        return course.subject == .theory && !(automatic && course.awaitsPlacement) && (automatic ? course.path : settings[quiz: .theory].list).contains(where: Quiz.isTapped)
    }

    /// Plays the question again; it is then answered from its beginning.
    func replay() {
        guard phase == .answering, !verdict.isOpen, sings else { return }
        log.notice("question played again")
        task?.cancel()
        if question?.tune == nil { begin() }
        sound()
    }

    /// One of the answers in words is tapped, or a place of the circle: as its key.
    func choose(_ number: Int) {
        let note = question?.fifths?.ask == .find ? Fifths.key(number) : Question.keys[number]
        taps = true
        key(note, true)
        key(note, false)
        taps = false
    }
    @ObservationIgnored private var taps = false

    func key(_ note: Int, _ down: Bool) {
        struck = now
        if down { self.down.insert(note) } else { self.down.remove(note) }
        guard phase == .answering, question != nil, attempt != nil, !verdict.isOpen else {
            if down {
                log.notice("no effect \(note): \(self.course.subject.rawValue, privacy: .public) is \("\(self.phase)", privacy: .public)")
                if turn == .listen { strays += 1 }
            }
            return
        }
        // A key would tell the name, and not where it stands.
        if question?.fifths?.ask == .find, !taps { return }
        if down, gone != nil { gone = nil }
        if taken != nil { return take(note, down) }
        // A key goes up: the chord was meant as it stood.
        if !down, let pending, pending.verdict == .complete, !pending.rest, attempt?.isNew(note) != false { goOn() }
        guard phase == .answering, attempt != nil else { return }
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

    private func take(_ note: Int, _ down: Bool) {
        drop()
        if down {
            if taken!.played.isEmpty {
                task?.cancel()
                (incorrect, isTurned) = (false, false)
            }
            if isSounding { hush() }
            // The verdict had been asked for, and the answer goes on.
            (judging, given) = (nil, nil)
        }
        taken!.key(note, down, now)
        if taken!.isWhole { askVerdict() } else if question?.hidesCount == true, taken!.isAtRest {
            pending = (.open, true, Task {
                guard (try? await pause(1)) != nil, !Task.isCancelled else { return }
                askVerdict()
            })
        }
    }

    /// The answer is whole, and the player says first how it went. One note alone is not shown: it would tell.
    private func askVerdict() {
        drop()
        guard let question, let taken else { return }
        task?.cancel()
        let seconds = asked.map { taken.last - $0 }, marks = taken.played.count > 1
        // Written alike whether they are right or not.
        var own = question.tune.map { PlayedAnswer(chords(for: $0), byChord: true) } ?? PlayedAnswer(taken.moments.map { $0.keys.sorted().map { question.key.written($0).note } })
        if marks { given = own }
        // Here the notes of the answer stood there before it.
        let stood = isMet || question.tune == nil && isAnswerShown
        judging = { [self] in
            judging = nil
            let right = taken.isRight
            log.notice("quiz \(question.item, privacy: .public) \(right ? "correct" : "incorrect, \(taken.played)", privacy: .public)")
            if !isNew, !isMet { count(right, taken.played, seconds) } else if right { course.shown(question.item) }
            (incorrect, isTurned, isFound) = (!right, taken.isTurned, right)
            if !right { misses += 1 }
            if right || self.own.shows && !isNew { (phase, done) = (.shown, right || !isByEar ? question.answer.count : 0) } else if !isByEar, misses >= self.own.help { helps = true }
            if let tune = question.tune {
                // The tune is heard with the chords that were found.
                if right { self.question?.sounds = tune.sounds(found.map(\.notes), tempo: self.own.tempo) }
                own.judge(taken.pairs, zip(taken.moments, question.answer).map { $0.found?.notes ?? $1 }, tells: false)
            } else { own.judge(taken.pairs, question.answer, tells: isAnswerShown) }
            given = own
            return .init(isCorrect: right, mistakes: own.mistakes, part: { place in question.tune.map { ($0.places[place].from, $0.bar(of: place)) } ?? (place, place) })
        }
        let isHeard = isNew ? isByEar : self.own.repeats
        verdict.ask(course.subject, settings, .init(marks: marks, goesOn: question.hidesCount, counts: !stood, places: { key in
            question.tune == nil ? own.places(key) : taken.moments.indices.filter { taken.moments[$0].keys.contains(key) }.map { .init(note: $0, tick: $0) }
        }, judge: { [self] in
            let judged = judging!()
            heard = 0
            if phase == .shown, incorrect || isHeard {
                sound()
                heard = now + (self.question ?? question).end + self.own.spacing
            }
            return judged
        }, goOn: { [self] in
            run {
                guard self.phase == .shown else {
                    self.begin()
                    return self.course.subject == .theory ? self.say(question, 0) : self.sound()
                }
                // A right answer sounds to its end; after a wrong one the player says when it goes on.
                if !self.incorrect { try await pause(max(0, self.heard - now)) }
                try await self.ask()
            }
        }))
    }

    /// Keeps a key for the page: a note by itself, or one more of the chord whose keys are down.
    private func keep(_ note: Int, _ verdict: Attempt.Verdict, _ moment: Int) {
        guard let question, moment < question.answer.count else { return }
        let want = question.answer[moment].map(\.key)
        if want.count == 1 { return tried.append([(note, verdict != .wrong)]) }
        tried = [(tried.last ?? []).filter { down.contains($0.key) && $0.key != note } + [(note, verdict != .wrong || (own.exact && !question.isAfloat ? want.contains(note) : want.contains { ($0 - note) % 12 == 0 }))]]
    }

    /// The chord is right.
    private func goOn() {
        drop()
        let verdict = attempt?.advance()
        // Another chord than the usual one may have been right: it is the one that stands there.
        if let own = attempt?.question { question = own }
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
    var found: [Harmonising.Found] { taken?.moments.compactMap(\.found) ?? attempt?.found ?? [] }

    /// What stands under a tune: the chords that were found, or any that were played, as long as the player's own verdict has not come.
    func chords(for tune: Harmonising) -> [[Written]] { given?.moments.map { $0.map(\.written) } ?? taken?.moments.map { tune.written($0.keys) } ?? found.map(\.notes) }

    /// The app's verdict stands on the page.
    var isTold: Bool { given?.moments.joined().contains { $0.isRight != nil } == true }

    /// Which chord was found at a place of the tune; nothing before the player's own verdict.
    func name(at place: Int) -> String? {
        guard let taken else { return found.indices.contains(place) ? found[place].name : nil }
        return isTold && taken.moments.indices.contains(place) ? taken.moments[place].found?.name : nil
    }

    private func right() {
        drop()
        guard let question else { return }
        log.notice("quiz \(question.item, privacy: .public) correct")
        if isNew || isMet { course.shown(question.item) } else { count(true, attempt?.played ?? [], asked.map { now - $0 }) }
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
        if !isNew, !isMet { count(false, attempt.played, asked.map { now - $0 }) }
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

    /// The question is left, and the next one comes. Nothing of it counts. `level`: it was too easy or too hard, and what comes next goes by that (Levels.swift).
    func skip(_ level: Level? = nil) {
        if isCheckUp {
            guard verdict.yields() else { return }
            return level == .easy ? tooEasy() : pass()
        }
        guard phase != .stopped, let question else { return }
        log.notice("quiz \(question.item, privacy: .public) \(level?.rawValue ?? "skipped", privacy: .public)")
        if let level {
            let undo = course.wayBack(), said = course.say(level, of: question.item)
            if !isAutomatic { deck = (deck + [course.swaps.put(said, course)].compactMap { $0 }) }
            statistics.note(said, course)
            course.tell(said) { [weak self] in
                undo()
                self?.course.wanted = question.item
                self?.deck.append(question.item)
                self?.skip()
            }
        }
        verdict.drop()
        drop()
        hush()
        (self.question, asked, attempt, taken, judging, given) = (nil, nil, nil, nil, nil, nil)
        (done, incorrect, isTurned, isPassed, isFound, tried, phase) = (0, false, false, false, false, [], .playing)
        run { try await self.ask() }
    }
    var isCheckUp: Bool { isAutomatic && course.isPlacing }

    /// In a check-up it is as good as a right answer, and the next question comes.
    private func tooEasy() {
        guard isOpen, let question else { return }
        drop()
        hush()
        course.pass(question.item, isEasy: true)
        (self.question, asked, attempt, taken, judging, given) = (nil, nil, nil, nil, nil, nil)
        (done, incorrect, isTurned, isPassed, isFound, tried, phase) = (0, false, false, false, false, [], .playing)
        run { try await self.ask() }
    }

    /// It sounds or waits for its answer.
    var isOpen: Bool { (phase == .answering || phase == .playing && question != nil && kept == nil) && !verdict.isOpen }

    /// "I don't know": the answer sounds, in Theory it stands there, and the next question comes. It counts as a miss.
    func pass() {
        guard isOpen, let question else { return }
        drop()
        hush()
        if isNew || isMet { course.shown(question.item) } else if asked != nil {
            asked = nil
            score.add(false)
            statistics.add(course.subject, [(question.item, false)])
            if course.isPlacing { course.pass(question.item) } else { course.answer(heard: question.item, right: false, seconds: 0) }
            statistics.notes.add(NoteLog.Answer(kind: course.subject == .theory ? "theory" : "byear", notes: question.notes, chord: question.item, symbol: "\(question.key.rawValue)", played: [], velocities: [],
                                                right: false, seconds: nil, automatic: isAutomatic))
        }
        (phase, incorrect, isTurned, isPassed, done, tried) = (.shown, false, false, true, isByEar ? 0 : question.answer.count, [])
        next(playing: true)
    }

    /// Only the first answer tells what is known: the next ones come after the question was heard again.
    private func count(_ right: Bool, _ played: [Int], _ seconds: Double?) {
        guard let question, let seconds else { return }
        asked = nil
        score.add(right)
        statistics.add(course.subject, [(question.item, right)])
        course.answer(heard: question.item, right: right, seconds: seconds)
        // In place of a chord the item, and the key as its symbol.
        statistics.notes.add(NoteLog.Answer(kind: course.subject == .theory ? "theory" : "byear", notes: question.notes, chord: question.item, symbol: "\(question.key.rawValue)", played: played, velocities: statistics.notes.velocities(played),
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
        (attempt, done, given) = (Attempt(question, exact: own.exact), 0, nil)
        taken = settings.asksVerdict(course.subject) ? TakenAnswer(question, exact: own.exact) : nil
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
        // A message holds the work: when it is gone the page starts it again. The other trainer has asked for one before it handed over.
        if given == nil, Notices.shared.gap() { return }
        let own = own, automatic = isAutomatic, isTheory = course.subject == .theory
        (phase, incorrect, isTurned, isPassed, isNew, helps, misses, asked) = (.playing, false, false, false, false, false, 0, nil)
        var item = given ?? ""
        if given != nil {} else if automatic {
            guard !course.isEmpty else { return end() }
            item = isTapped ? course.next(not: question?.item, of: Quiz.isTapped) : course.next(not: question?.item)
            if isOther?(item) == true {
                question = nil
                return stop()
            }
        } else {
            if isTapped { deck.removeAll { !Quiz.isTapped($0) } }
            if deck.isEmpty { deck = course.swaps.of(own.list).filter { (!isTapped || Quiz.isTapped($0)) && settings.room.takes($0, of: course.subject) }.shuffled() }
            guard !deck.isEmpty else {
                log.notice("no question: nothing is chosen in \(self.course.subject.rawValue, privacy: .public)")
                return end()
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
        // Of the circle each question goes through all keys by itself.
        let row = kind == .circle ? item : kind.rawValue
        var key = self.keys.next(row, from: keys)
        isNew = automatic && own.showNew && ![.voices, .side, .tune].contains(kind) && course.isNew(item)
        isMet = isTheory && automatic && kind == .made && course.isNew(item) && !isTapped
        // No passage twice, as long as there are others.
        for number in 0..<settings.room.draws {
            // Passages of real pieces are easy ones at first, and harder with each step.
            var next = isTheory ? .theory(item, in: key, tempo: own.tempo, met: isMet, most: isMet ? 3 : automatic && !course.isPlacing ? course[item].stage == .known ? 10 : 3 + 2 * Double(course[item].steps) : 6)
                : Question(item, in: key, tempo: own.tempo, given: own.gives(item, course, isCheckUp: isCheckUp), bass: own.bassLevel, upper: own.chordLevel)
            if next?.fits(settings.room) == false {
                // In another key it may lie on the keys that there are; at last in any one.
                (question, key) = (nil, self.keys.next(row, from: number < settings.room.draws / 3 ? keys : own.keys(for: item, all: true)))
                continue
            }
            if let own = next, own.example != nil, !isFresh(own) { question = nil; continue }
            if next?.engrave(tempo: own.tempo) == false { continue }
            next = next?.lying(on: settings.room)
            if let own = next { next?.isAfloat = own.isAfloat || !settings.room.hasOctaves(own.notes) }
            question = next
            break
        }
        guard let question else {
            log.error("quiz \(item, privacy: .public) cannot be asked in \(key.name, privacy: .public)")
            return end()
        }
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
        asked = isCounted ? nil : now
        // A passage with something new is heard before it is answered; the other questions of Theory are read.
        let item = course[question.item], isFirst = question.example != nil && settings[autoQuiz: .theory] && !course.isPlacing && item.stage == .learning && item.steps == 0
        if course.subject == .theory, !isFirst { say(question, 0) } else {
            sound()
            try await pause(question.last + 0.15)
        }
        if asked != nil { asked = now }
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
        task = Task {
            // Broken off before its first step: nothing of it is heard.
            guard !Task.isCancelled else { return }
            try? await work()
        }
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
