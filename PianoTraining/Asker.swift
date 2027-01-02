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
    /// `told`: by ear, after a second wrong answer the right one stands there and sounds, and is played. `shown`: from the right answer, or in Theory a wrong one where the answer is shown, to the next question.
    enum Phase { case stopped, playing, answering, told, shown }
    /// The keys are an answer, or play the one that stands there.
    private var isAnswering: Bool { phase == .answering || phase == .told }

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
    @ObservationIgnored private var ends = 0.0
    private var misses = 0
    /// By ear the answer stands there, until the next question.
    private var wasTold = false
    /// What to say of a question that stood open and went, as the settings no longer ask for it; until the next key.
    var gone: String?
    private(set) var isOut = false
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
    @ObservationIgnored private var hands = KeysDown()
    @ObservationIgnored private let counts = AfterPicture()
    /// An answer stood there and was not played: until then a key belongs to it, and not to the question that came.
    @ObservationIgnored private var early = -Double.infinity
    /// An answer stood there and was not played, and the question after it is not open yet. Handed on where the other trainer asks that one.
    @ObservationIgnored var isUnplayed = false
    private var down: Set<Int> { hands.down }
    /// After a wrong answer, until the question is put once more: what is right counts at once, and what is wrong is no further mistake.
    @ObservationIgnored private var searches = false
    /// A chord that is judged in a moment, when no other key comes down. `rest`: what is left of one, when no other key goes up.
    @ObservationIgnored private var pending: (verdict: Attempt.Verdict, rest: Bool, task: Task<Void, Never>)?
    @ObservationIgnored private var keys = KeyDeck()
    /// Without the automatic mode: what has not been asked yet.
    @ObservationIgnored private var deck: [String] = []
    /// Its verdict was taken back: by hand it comes at once.
    @ObservationIgnored private var isBack: String?
    @ObservationIgnored private var phrases: Set<String> = []
    @ObservationIgnored private var settings = Settings()
    /// The tune that is being learned: its steps, the one at hand, and what comes in between because it was lost.
    @ObservationIgnored private var walk: (item: String, tune: WholeTune, steps: [WholeTune.Step], at: Int, extra: [WholeTune.Step], misses: Int)?
    /// Where it is played in another key: the one in which it is heard, and the tune without the change of key in its middle.
    @ObservationIgnored private var heardIn: (key: MusicKey, plain: WholeTune, isKnown: Bool)?
    /// Playing in one's own way: what was played, and the wait for its end.
    @ObservationIgnored private var strokes: [Recall.Stroke] = []
    @ObservationIgnored private var rest: Task<Void, Never>?
    /// The tune was asked from memory, and was played again all the same.
    @ObservationIgnored private var isReminded = false
    /// What the last one lacked.
    private(set) var heard: Recall.Heard?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private let player: Player
    @ObservationIgnored private let statistics: Statistics
    let course: Course
    /// Asked before each question: automatic practice goes on to another training.
    @ObservationIgnored var isOver: (() -> Bool)?
    /// Nothing that it trains can be asked: automatic practice goes on to another training, too.
    @ObservationIgnored var onEmpty: (() -> Void)?
    /// What could not be asked in any key since the start: it makes room for the others. And what is to be taken for such, by a test.
    @ObservationIgnored private var missing: Set<String> = []
    @ObservationIgnored var lacks: (String, MusicKey) -> Bool = { _, _ in false }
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
        if settings[quiz: course.subject].begins != own.begins { walk = nil }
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
        course.skipped.subtract(missing)
        (hands, missing) = (KeysDown(), [])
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
        return isAnswering && (wasHeard || course.subject != .theory) ? .play : nil
    }

    /// What is asked for in the question at hand.
    func guide(_ settings: Settings) -> Guide? {
        question.flatMap { Guide.of(course.subject, $0.item, settings, .init(isCheckUp: settings[autoQuiz: course.subject] && course.isPlacing, isOpen: isAnswerShown, asked: $0.key)) }
    }

    func stop() {
        if phase != .stopped { log.notice("\(self.course.subject.rawValue) stops") }
        settle()
        task?.cancel()
        drop()
        rest?.cancel()
        strokes = []
        hush()
        kept = kept ?? open
        // It stands in the record once, however often its page is left and opened again.
        if let kept, asked != nil, left != kept.question.notes { leave(kept.question, "not answered"); left = kept.question.notes }
        (phase, question, attempt, done, incorrect) = (.stopped, kept?.question, nil, 0, false)
        (taken, given, isUnplayed) = (nil, nil, false)
    }

    @ObservationIgnored private var left: [Int]?
    /// What was asked and not answered stands in the record, too.
    private func leave(_ question: Question, _ how: String) {
        statistics.notes.add(NoteLog.Left(training: course.subject.rawValue, how: how, notes: question.notes, chord: question.item, symbol: "\(question.key.rawValue)", source: question.origin, says: question.says, automatic: isAutomatic))
    }

    private func settle() {
        defer { counts.settle() }
        counts.settle()
        if isOut { (isOut, gone) = (false, nil) }
        verdict.drop()
        if taken?.isUnfinished == true || (question?.want.map { 2 * strokes.count < $0.line.count }) == true { judging = nil }
        judging?().count(nil)
    }

    /// What stands open.
    private var open: (question: Question, isNew: Bool, helps: Bool, misses: Int, isCounted: Bool)? {
        phase == .playing || isAnswering ? question.map { ($0, isNew, helps, misses, misses > 0 || asked == nil) } : nil
    }

    /// It could be asked with these settings, too.
    private func stays(_ question: Question, _ settings: Settings) -> Bool {
        let old = own, new = settings[quiz: course.subject], automatic = settings[autoQuiz: course.subject]
        return automatic == isAutomatic && settings.room == self.settings.room && (new.first, new.bassLevel, new.chordLevel) == (old.first, old.bassLevel, old.chordLevel) && (!isTapped || question.isTapped)
            && (automatic ? course.asks(question.item) : new.list.contains(question.item) && new.begin(question.item) == old.begin(question.item)) && new.keys(for: question.item, all: automatic && !new.limited).contains(question.key)
            && (question.heardIn == nil || course.keeps(question.key, question.item, heard: question.heardIn))
    }

    /// Not in a check-up, which asks all kinds.
    func hasTapped(_ settings: Settings) -> Bool {
        let automatic = settings[autoQuiz: course.subject]
        return course.subject == .theory && !(automatic && course.awaitsPlacement) && (automatic ? course.path : settings[quiz: .theory].list).contains(where: Quiz.isTapped)
    }

    /// Plays the question again; it is then answered from its beginning.
    func replay() {
        if phase == .told {
            sound()
            return awaitKeys(after: sounding.end)
        }
        guard phase == .answering, !verdict.isOpen, sings else { return }
        log.notice("question played again")
        task?.cancel()
        rest?.cancel()
        (strokes, isReminded) = ([], true)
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
        hands.key(note, down)
        // Who knows the tune need not hear all of it.
        if down, phase == .playing, question?.part?.form == .listen {
            hush()
            return right()
        }
        if phase == .answering, !verdict.isOpen, question?.want != nil {
            if down { gone = nil }
            return play(note, down)
        }
        guard isAnswering, question != nil, attempt != nil, !down || now >= early, !verdict.isOpen else {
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
        guard isAnswering, attempt != nil else { return }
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
        // Of notes that are as right as others the one that was played stands there.
        if verdict == .moment || verdict == .right, let question, question.isLine, !question.others.isEmpty || !question.ways.isEmpty { self.question!.stand(attempt!.played.suffix(done).map { [$0] }) }
        switch verdict {
        case .open, .moment: if phase == .told, down { awaitKeys() }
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
            (incorrect, isTurned, isFound) = (!right, taken.isTurned, right && question.goal.isEmpty)
            if !right { misses += 1 }
            if right || self.own.shows && !isNew && !isByEar { (phase, done) = (.shown, right || !isByEar ? question.answer.count : 0) } else if !isByEar, misses >= self.own.help { helps = true }
            if let tune = question.tune {
                // The tune is heard with the chords that were found.
                if right {
                    self.question?.sounds = tune.sounds(found.map(\.notes), tempo: self.own.tempo)
                    Harmonised.keep(tune, found)
                }
                own.judge(taken.pairs, zip(taken.moments, question.answer).map { $0.found?.notes ?? $1 }, tells: false)
            } else { own.judge(taken.pairs, question.answered(taken.moments.map(\.keys)), tells: isAnswerShown) }
            given = own
            return .init(isCorrect: right, mistakes: own.mistakes, part: { place in question.tune.map { ($0.places[place].from, $0.bar(of: place)) } ?? (place, place) }, count: { [self] in count($0, right, taken.played, seconds) })
        }
        askVerdict(marks: marks, goesOn: question.hidesCount, stood: stood) { key in
            question.tune == nil ? own.places(key) : taken.moments.indices.filter { taken.moments[$0].keys.contains(key) }.map { .init(note: $0, tick: $0) }
        }
    }

    /// The same for what is played in one's own way. Its notes stand nowhere, so there is nothing to mark.
    private func askVerdictOnTune() {
        guard phase == .answering, let question, let want = question.want else { return }
        // A few notes are a search.
        guard strokes.count >= min(4, want.line.count) else { return (strokes, done) = ([], 0) }
        task?.cancel()
        let played = strokes, seconds = asked.map { played.last!.on - $0 }, stood = isMet || isNamed || helps
        judging = { [self] in
            judging = nil
            let heard = hear(played, question, want), right = heard.isRight
            (strokes, incorrect, isTurned, isFound, done) = ([], !right, false, right, right ? question.answer.count : 0)
            if !right { misses += 1 }
            if right || question.part != nil || own.shows && !isNew || misses >= own.help { phase = .shown }
            return .init(isCorrect: right, mistakes: [], count: { [self] in
                count($0, right, played.map(\.key), seconds)
                if !($0?.isCorrect ?? right), question.part != nil { lose(heard) }
            })
        }
        askVerdict(marks: false, goesOn: true, stood: stood) { _ in [] }
    }

    /// What the answer counts for: `mine` where the player says that the app is wrong, and then the next question comes.
    private func count(_ mine: OwnVerdict.Mine?, _ right: Bool, _ played: [Int], _ seconds: Double?) {
        guard let question else { return }
        // Where it was heard it counts for nothing yet: it comes in the other key then.
        let right = mine?.isCorrect ?? right, isHalf = right && !question.goal.isEmpty
        if !isHalf {
            if !isNew, !isMet { count(right, played, seconds) } else if right { course.shown(question.item) }
            if right { advance() }
        }
        if mine != nil { (phase, incorrect, ends) = (.shown, !right, 0) }
    }

    /// `stood`: the notes of the answer stood there before it.
    private func askVerdict(marks: Bool, goesOn: Bool, stood: Bool, places: @escaping (Int) -> [OwnVerdict.Place]) {
        // Found by ear: it sounds once more with its name.
        let isHeard = isNew ? isByEar : own.repeats
        verdict.ask(course.subject, settings, .init(marks: marks, goesOn: goesOn, counts: !stood, places: places, judge: { [self] in
            let judged = judging!()
            ends = 0
            if phase == .shown, incorrect || isHeard && question?.goal.isEmpty == true {
                sound()
                ends = now + sounding.end + own.spacing
            }
            return judged
        }, goOn: { [self] in
            run {
                guard self.phase == .shown else { return self.tells ? self.tell() : self.again() }
                // A right answer sounds to its end; after a wrong one the player says when it goes on.
                if !self.incorrect { try await pause(max(0, self.ends - now)) }
                if !self.incorrect, let goal = self.question?.goal.first { return self.turn(to: goal) }
                try await self.restIfNotes()
                try await self.ask()
            }
        }))
    }

    /// Once more, after a wrong answer; what is moved to another key from where it was heard.
    private func again() {
        if !isNew, own.goesBack, let first = question?.back.first { (question, incorrect) = (first, false) }
        begin()
        if course.subject == .theory { question.map { say($0, 0) } } else { sound() }
    }

    /// It is there where it was heard: now in the other key.
    private func turn(to goal: Question) {
        (question, helps, misses, phase) = (goal, false, 1, .answering)
        begin()
        say(goal, 0)
    }

    private var asks: Bool { settings.asksVerdict(course.subject) }

    /// A key of what is played in one's own way. It is over when the hands rest: soon after the end of the tune, later in the middle of it.
    private func play(_ note: Int, _ down: Bool) {
        rest?.cancel()
        if down {
            if strokes.isEmpty {
                task?.cancel()
                hush()
                (incorrect, heard) = (false, nil)
            }
            // The verdict had been asked for, and the playing goes on.
            judging = nil
            strokes.append(.init(key: note, on: now))
        } else if let index = strokes.lastIndex(where: { $0.key == note && $0.off == nil }) { strokes[index].off = now }
        done = strokes.count
        guard self.down.isEmpty, !strokes.isEmpty else { return }
        rest = Task {
            // The wait would tell how it went: before the player's own verdict it is always the same.
            if self.asks {
                guard (try? await pause(2)) != nil, !Task.isCancelled else { return }
                return self.askVerdictOnTune()
            }
            guard (try? await pause(1.5)) != nil, !Task.isCancelled else { return }
            if self.judge(isEnd: false) { return }
            // Who has played little of it is looking for it.
            guard (try? await pause(2 * self.strokes.count < self.question?.want?.line.count ?? 0 ? 8.5 : 3.5)) != nil, !Task.isCancelled else { return }
            _ = self.judge(isEnd: true)
        }
    }

    /// True when it was counted.
    private func judge(isEnd: Bool) -> Bool {
        guard phase == .answering, let question, let want = question.want else { return true }
        let heard = Recall.listen(strokes, to: want)
        guard isEnd || heard.isRight else { return false }
        // A few notes are a search.
        if strokes.count < min(4, want.line.count) {
            (strokes, done) = ([], 0)
            return true
        }
        let played = strokes
        hear(played, question, want)
        strokes = []
        if heard.isRight {
            right(played)
            return true
        }
        count(false, played.map(\.key), asked.map { now - $0 })
        (incorrect, isTurned, misses, done) = (true, false, misses + 1, 0)
        if question.part == nil, !own.shows, misses < own.help {
            // Once more, as with the other questions.
            run {
                try await pause(self.own.spacing)
                self.sound()
            }
            return true
        }
        phase = .shown
        if question.part != nil { lose(heard) }
        next(playing: true)
        return true
    }

    /// What it was, and what it lacked.
    @discardableResult private func hear(_ strokes: [Recall.Stroke], _ question: Question, _ want: Recall.Want) -> Recall.Heard {
        let heard = Recall.listen(strokes, to: want)
        log.notice("quiz \(question.item, privacy: .public) in one's own way: tune \(heard.share), bass \(heard.low), lost \(heard.lost), chords off \(heard.off.count) of \(want.chords.count)")
        self.heard = heard
        attempt = Attempt(question, exact: false)
        return heard
    }

    /// The phrases that were lost, and those with other chords, come by themselves; then this one again. After three times it goes on, and the whole tune rests until another day.
    private func lose(_ heard: Recall.Heard) {
        guard var walk, let part = question?.part, let kind = question?.kind else { return }
        walk.misses += 1
        let step = WholeTune.Step(form: .free, phrases: part.phrases)
        if walk.misses < 3 || step.phrases.count == walk.tune.parts.count {
            let lost = heard.lost.prefix(3).map { $0 + part.phrases.lowerBound }, off = Set(heard.off.compactMap { walk.tune.phrase(of: $0, in: part.phrases) }).subtracting(lost).sorted().prefix(3)
            walk.extra = part.phrases.count == 1 && heard.off.isEmpty ? [] : lost.map { walk.tune.again(kind, $0, isChord: false) } + off.map { walk.tune.again(kind, $0, isChord: true) }
        } else { (walk.at, walk.extra, walk.misses) = (walk.at + 1, [], 0) }
        self.walk = walk
        keepWalk(walk.item, walk.tune.key, walk.at)
    }

    /// Where a tune goes on the next time. What was begun at a step of one's own choice leaves that as it was.
    private func keepWalk(_ item: String, _ key: MusicKey, _ step: Int) {
        if isAutomatic || own.begin(item) == .left { course.walk(item, .init(key: key.rawValue, step: step)) }
    }

    /// With which step a tune begins.
    private func first(_ steps: [WholeTune.Step], _ item: String, isBuilt: Bool) -> Int {
        let last = steps.count - 1
        guard isAutomatic || own.begin(item) == .left else { return steps.firstIndex { own.begin(item).fits($0) } ?? last }
        return isBuilt ? last : min(course.walk(item)?.step ?? 0, last)
    }

    /// The step is done.
    private func advance() {
        guard var walk, question?.part != nil else { return }
        if walk.extra.isEmpty { (walk.at, walk.misses) = (walk.at + 1, 0) } else { walk.extra.removeFirst() }
        keepWalk(walk.item, walk.tune.key, walk.at)
        self.walk = walk.at < walk.steps.count ? walk : nil
    }

    /// What is asked next of a whole tune: the next step of building it up, or all of it from memory.
    private func part(_ item: String, _ keys: [MusicKey], _ shifted: (key: MusicKey, heard: MusicKey)?) -> Question? {
        guard let kind = Quiz.kind(item), let tune = kind.isShift ? Shift.tune(item) : LeadBook.shared.named[Quiz.rest(item)] else { return nil }
        if let walk, walk.item == item, !course.keeps(walk.tune.key, item, heard: heardIn?.key) { self.walk = nil }
        if walk?.item != item, let shifted {
            guard begin(item, kind, tune, in: shifted.key, heard: shifted.heard) else { return nil }
        } else if walk?.item != item {
            // Its bass and its chords come in the key in which the tune was learned.
            let saved = course.walk(item), key = (saved ?? course.walk("\(Quiz.Kind.whole.rawValue):\(tune.id)")).map { MusicKey(rawValue: $0.key) }.flatMap { course.keeps($0, item) ? $0 : nil }
            let own = tune.song.map { MusicKey(rawValue: $0.sharps + (tune.minor ? 22 : 7)) }
            guard let whole = WholeTune(tune, in: key ?? own.flatMap { keys.contains($0) ? $0 : nil } ?? self.keys.next(kind.rawValue, from: keys), swings: settings.leads.swings[tune.id]) else { return nil }
            let steps = whole.walk(kind), isBuilt = course.isBuilt(item) || saved?.step ?? 0 >= steps.count
            (walk, heardIn) = ((item, whole, steps, first(steps, item, isBuilt: isBuilt), [], 0), nil)
        }
        guard let walk else { return nil }
        let isLast = walk.extra.isEmpty && walk.at == walk.steps.count - 1, step = walk.extra.first ?? walk.steps[walk.at]
        isReminded = false
        func asked(_ tune: WholeTune) -> Question? {
            tune.question(item, step, tempo: own.tempo, given: own.gives(item, course, isCheckUp: isCheckUp) && kind != .song, upper: own.chordLevel, low: own.bassLevel, fromMemory: isLast && (course.isBuilt(item) || walk.misses > 0 || self.heardIn?.isKnown == true))
        }
        guard var question = asked(walk.tune) else { return nil }
        guard let heardIn = self.heardIn else { return question }
        if kind == .song { question.way = Shift.way(from: heardIn.key, to: walk.tune.key) + (walk.tune.turn.map { ", and from phrase \($0.phrase + 1) on \(Shift.way(from: walk.tune.key, to: $0.key)) still" } ?? "") }
        question.hear(in: heardIn.key, walk.tune.turn == nil ? nil : asked(heardIn.plain)?.sounds)
        return question
    }

    /// A tune that is played in another key than the one in which it is heard.
    private func begin(_ item: String, _ kind: Quiz.Kind, _ tune: Tune, in key: MusicKey, heard: MusicKey) -> Bool {
        guard let song = Shift.song(item), let plain = WholeTune(tune, song, in: key, isNumbered: true, swings: settings.leads.swings[tune.id]) else { return false }
        // At the end a song goes up in its middle.
        let turn = kind == .song && course[item].stage == .known && plain.parts.count > 1 ? (phrase: plain.parts.count / 2, key: Shift.moved(key, by: [1, 1, 2].randomElement()!)) : nil
        guard let whole = turn == nil ? plain : WholeTune(tune, song, in: key, turn: turn, isNumbered: true, swings: settings.leads.swings[tune.id]) else { return false }
        let saved = course.walk(item), steps = whole.walk(kind), isKnown = kind == .memory && saved == nil && course.learned[tune.id] != nil, isBuilt = course.isBuilt(item) || isKnown || saved?.step ?? 0 >= steps.count
        (walk, heardIn) = ((item, whole, steps, first(steps, item, isBuilt: isBuilt), [], 0), (heard, plain, isKnown))
        return true
    }

    /// The tune that was begun goes on as long as it is asked for.
    private var begun: String? {
        guard let item = walk?.item, course.focus == nil || course.focus == course.part(of: item), !course.isPlacing, !isAutomatic || !course.isPutAway(item), settings.room.takes(item, of: course.subject) else { return nil }
        return isAutomatic || own.list.contains(item) ? item : nil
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
        if verdict == .right { right() } else if phase == .told { awaitKeys() }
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

    private func right(_ strokes: [Recall.Stroke] = []) {
        drop()
        guard let question else { return }
        if question.part?.form == .listen {
            phase = .shown
            advance()
            return next(playing: false)
        }
        log.notice("quiz \(question.item, privacy: .public) correct")
        if let goal = question.goal.first {
            (phase, incorrect, isTurned, done) = (.shown, false, false, question.answer.count)
            return run {
                try await pause(self.own.spacing)
                self.turn(to: goal)
            }
        }
        if isNew || isMet { course.shown(question.item) } else { count(true, strokes.isEmpty ? attempt?.played ?? [] : strokes.map(\.key), asked.map { now - $0 }) }
        advance()
        // The tune is heard with the chords that were found.
        if let tune = question.tune {
            self.question?.sounds = tune.sounds(found.map(\.notes), tempo: own.tempo)
            Harmonised.keep(tune, found)
        }
        (phase, incorrect, isTurned, done, isFound) = (.shown, false, false, question.answer.count, question.goal.isEmpty)
        tried = tried.suffix(question.answer.count).map { $0.map { ($0.key, true) } }
        // Found by ear: it sounds once more with its name. What was told has sounded already.
        next(playing: isNew ? isByEar : own.repeats && !wasTold)
    }

    /// By ear a second wrong answer is followed by the right one: always in Notes and chords by ear, elsewhere where it is so set.
    private var tells: Bool { isByEar && !isNew && misses > 1 && (course.subject == .notes || own.shows) && question?.want == nil }

    /// "if wrong again, it replays the question note, showing the musical notation, and gives you two seconds to play it yourself".
    private func tell() {
        guard let question else { return }
        (phase, wasTold, isTurned, tried, taken, given, done) = (.told, true, false, [], nil, nil, 0)
        attempt = Attempt(question, exact: own.exact).again(down)
        sound()
        awaitKeys(after: sounding.end)
    }

    /// The time for it, from the end of the sound and from each key on; then the next question comes all the same.
    private func awaitKeys(after length: Double = 0) {
        run {
            try await pause(length + Trainer.answer)
            log.notice("the answer was not played")
            try await self.rest(from: now)
            try await self.ask()
        }
    }

    /// The next question comes so long after the last key was let go, or after `time`.
    private func rest(from time: Double = -.infinity) async throws { try await restAfterKeys(course.subject == .notes ? settings.nextAfter : own.spacing, from: time) { self.hands } }
    private func restIfNotes() async throws { if course.subject == .notes || wasTold { try await rest() } }

    /// The answer as it stands on the staff once it is told, and on it what was played of it, each key right or wrong.
    var told: [[(note: Written, isRight: Bool?)]]? {
        guard wasTold, let question else { return nil }
        return question.answer.enumerated().map { at, notes in
            // Of the moment at hand each key of a chord, and what was wrong; of several chords as long as it is down.
            let struck = at == done ? (tried.last ?? []).filter { question.answer.count == 1 || notes.count == 1 || down.contains($0.key) } : []
            return notes.map { note in (note, at < done || notes.count > 1 && struck.contains { $0.isRight && ($0.key - note.key) % 12 == 0 } ? true : nil) }
                + struck.filter { !$0.isRight }.map { (question.key.written($0.key).note, false) }
        }
    }

    /// So many seconds without a key end a try that has begun.
    private static let silence = 10.0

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
        if phase == .told {
            // What is wrong is no mistake any more: it can be played until it is right.
            let next = attempt.again(down)
            (self.attempt, done) = (next, next.done)
            return awaitKeys()
        }
        if turned, let last = tried.last, let low = last.map(\.key).min() { tried[tried.count - 1] = last.map { ($0.key, $0.key != low) } }
        if own.shows, !isNew, !isByEar {
            (phase, done) = (.shown, question.answer.count)
            return next(playing: true)
        }
        if !isByEar, misses >= own.help { helps = true }
        // Who plays on is not interrupted, however slowly, and need not wait: what is right counts from now on.
        (searches, self.attempt) = (true, attempt.again(down))
        done = self.attempt!.done
        let before = done, rest = max(1, own.spacing)
        run {
            // Not into the next try: all keys are up for a while. Where its first key is there already, which may have been the last one of the wrong answer, nobody plays on after a long silence.
            @MainActor func rests() -> Double { self.hands.moved + (self.done > before ? max(Self.silence, rest) : rest) }
            repeat { try await pause(max(0.05, rests() - now)) } while !self.down.isEmpty || now < rests()
            self.searches = false
            if self.tells { return self.tell() }
            if !self.isNew, self.own.goesBack, let first = question.back.first {
                (self.question, self.incorrect) = (first, false)
                self.begin()
                return self.sound()
            }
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
        counts.settle()
        log.notice("quiz \(question.item, privacy: .public) \(level?.rawValue ?? "skipped", privacy: .public)")
        // Once it was answered it is not left.
        if asked != nil { leave(question, level.how) }
        if let level {
            let undo = course.wayBack(), said = course.say(level, of: question.item)
            if !isAutomatic { deck = (deck + [course.swaps.put(said, course)].compactMap { $0 }) }
            statistics.note(said, course)
            course.tell(said) { [weak self] in
                undo()
                self?.course.wanted = question.item
                self?.deck.append(question.item)
                self?.isBack = question.item
                self?.skip()
            }
        }
        verdict.drop()
        drop()
        hush()
        rest?.cancel()
        // A whole tune goes on from its step another time.
        (self.question, asked, attempt, taken, judging, given, walk, heard, strokes) = (nil, nil, nil, nil, nil, nil, nil, nil, [])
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
            if course.isPlacing { course.pass(question.item) } else { credit(question, false, 0) }
            statistics.notes.add(NoteLog.Answer(kind: course.subject == .theory ? "theory" : "byear", notes: question.notes, chord: question.item, symbol: "\(question.key.rawValue)", played: [], velocities: [],
                                                right: false, seconds: nil, automatic: isAutomatic, source: question.origin, says: question.says))
        }
        (phase, incorrect, isTurned, isPassed, done, tried) = (.shown, false, false, true, isByEar ? 0 : question.answer.count, [])
        rest?.cancel()
        (judging, strokes) = (nil, [])
        // Of a tune the next step comes.
        if question.part != nil { advance() }
        next(playing: question.part?.form != .listen)
    }

    /// Of a tune only the whole one counts for it.
    private func credit(_ question: Question, _ right: Bool, _ seconds: Double) {
        guard let part = question.part else { return course.answer(heard: question.item, right: right, seconds: seconds) }
        if part.phrases.count == part.count, part.form == .free, walk?.extra.isEmpty != false { course.answer(whole: question.item, right: right, isAlone: !isReminded) } else { course.count(of: question.item) }
    }

    /// Only the first answer tells what is known: the next ones come after the question was heard again.
    private func count(_ right: Bool, _ played: [Int], _ seconds: Double?) {
        guard let question, let seconds else { return }
        asked = nil
        let velocities = statistics.notes.velocities(played), isAutomatic = isAutomatic
        counts.put { [self] in book(question, right, played, velocities, seconds, isAutomatic) }
        // Of a tune its next step goes by what was counted.
        if question.part != nil || question.tune != nil { counts.settle() }
    }

    private func book(_ question: Question, _ right: Bool, _ played: [Int], _ velocities: [Int], _ seconds: Double, _ isAutomatic: Bool) {
        score.add(right)
        statistics.add(course.subject, [(question.item, right)])
        credit(question, right, seconds)
        if right, let mark = Songs.mark(title: question.says) { course.see(mark) }
        if right, let tune = question.source { LeadBook.learn(tune) }
        // In place of a chord the item, and the key as its symbol.
        statistics.notes.add(NoteLog.Answer(kind: course.subject == .theory ? "theory" : "byear", notes: question.notes, chord: question.item, symbol: "\(question.key.rawValue)", played: played, velocities: velocities,
                                            right: right, seconds: seconds, automatic: isAutomatic, source: question.origin, says: question.says))
    }

    private func next(playing: Bool) {
        run {
            if playing || self.course.subject != .notes && !self.wasTold { try await pause(self.own.spacing) }
            if playing, self.question != nil {
                self.sound()
                try await pause(self.sounding.end + self.own.spacing)
            }
            try await self.restIfNotes()
            try await self.ask()
        }
    }

    private func begin() {
        guard let question else { return }
        (attempt, done, given, strokes) = (Attempt(question, exact: own.exact), 0, nil, [])
        // What is played in one's own way has no fixed notes, and what is only listened to has no answer.
        taken = asks && question.want == nil && question.part?.form != .listen ? TakenAnswer(question, exact: own.exact) : nil
    }

    private func ask(_ again: (question: Question, isNew: Bool, helps: Bool, misses: Int, isCounted: Bool)? = nil, item given: String? = nil) async throws {
        counts.settle()
        if phase == .told || phase == .shown && (incorrect || isPassed) { isUnplayed = true }
        (kept, wasHeard, isFound, tried, wasTold) = (nil, false, false, [], false)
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
        heard = nil
        if given != nil {} else if let begun { item = begun } else if automatic {
            guard !course.isEmpty else { return end() }
            course.skipped.formUnion(missing)
            item = isTapped ? course.next(not: question?.item, of: Quiz.isTapped) : course.next(not: question?.item)
            if isOther?(item) == true {
                question = nil
                return stop()
            }
        } else {
            if isTapped { deck.removeAll { !Quiz.isTapped($0) } }
            if deck.isEmpty { deck = course.swaps.of(own.list).filter { (!isTapped || Quiz.isTapped($0)) && settings.room.takes($0, of: course.subject) && !missing.contains($0) }.shuffled() }
            guard !deck.isEmpty else { return end() }
            item = isBack.flatMap { deck.contains($0) ? $0 : nil } ?? course.another(of: deck) ?? deck[0]
            isBack = nil
            deck.remove(at: deck.firstIndex(of: item)!)
        }
        guard let kind = Quiz.kind(item) else { return try await leaveOut(item) }
        var keys = own.keys(for: item, all: automatic && !own.limited)
        if automatic {
            // The keys that occur most come first, as many as there would be with so few signs.
            let few = keys.filter { $0.place <= Double(course.signs(for: item)) }
            if !few.isEmpty { keys = few }
        }
        // Of the circle each question goes through all keys by itself.
        let shifted = kind.isShift ? course.keys(shifted: item, among: keys, &self.keys, isAutomatic: automatic) : nil, key = shifted?.key ?? self.keys.next(kind == .circle ? item : kind.rawValue, from: keys)
        isNew = automatic && own.showNew && ![.melody, .voices, .side, .tune, .hands].contains(kind == .familiar ? kind : kind.base) && !kind.isWhole && course.isNew(item)
        // A tune that is known by ear is no new one.
        if kind == .familiar, course.learned[Quiz.rest(item)] != nil { isNew = false }
        isMet = isTheory && automatic && kind == .made && course.isNew(item) && !isTapped
        if kind.isWhole {
            question = lacks(item, key) ? nil : part(item, keys, shifted)?.lying(on: settings.room)
            guard let question else { return try await leaveOut(item) }
            return try await put(question, isCounted: false)
        }
        let gives = own.gives(item, course, isCheckUp: isCheckUp)
        var made: Question?, tried: Set<MusicKey> = []
        // Not every key has real pieces of each level: then another one, first of those that are wanted, then the one with the fewest signs.
        for key in [key] + keys.shuffled() + own.keys(for: item, all: true).sorted(by: { $0.place < $1.place }) where made == nil && tried.insert(key).inserted && !lacks(item, key) {
            let heard = shifted.map { key == $0.key ? $0.heard : Shift.other(than: key, among: keys) }
            var before: Question?
            // No phrase and no passage twice, as long as there are others.
            for _ in 0..<(settings.room.isWhole ? 30 : 60) {
                // Passages of real pieces are easy ones at first, and harder with each step.
                var next = heard != nil ? .shifted(item, in: key, heard: heard!, tempo: own.tempo, given: gives, on: settings.room) : isTheory ? .theory(item, in: key, tempo: own.tempo, met: isMet, most: isMet ? 3 : automatic && !course.isPlacing ? course[item].stage == .known ? 10 : 3 + 2 * Double(course[item].steps) : 6)
                    : kind == .hands ? .hands(item, in: key, tempo: own.tempo, given: gives, on: settings.room) : Question(item, in: key, tempo: own.tempo, given: gives, bass: own.bassLevel, upper: own.chordLevel)
                // Another one, or the same in another key, may lie on the keys that there are.
                if next?.fits(settings.room) == false { continue }
                if kind == .melody || kind == .phrase || next?.example != nil, next.map({ isFresh($0) }) != true { before = next ?? before; continue }
                if !kind.hasBeat, kind.base != .hands, next?.engrave(tempo: own.tempo) == false { continue }
                made = next
                break
            }
            if made == nil, kind.hasBeat || kind.base == .hands || before?.engrave(tempo: own.tempo) == true { made = before }
        }
        question = made?.lying(on: settings.room)
        // In another key it sounds twice until it was right once.
        if shifted != nil, automatic, !isNew, !course.isPlacing, course[item].stage == .learning, course[item].steps == 0 { question?.hearings = 2 }
        guard let question else { return try await leaveOut(item) }
        if kind.hasBeat, onRow?(question, isNew) == true {
            phase = .stopped
            return stop()
        }
        try await put(question, isCounted: false)
    }

    /// What cannot be asked in any key makes room for another one. When there is no other one it ends: without a question and without an end it stood still.
    private func leaveOut(_ item: String) async throws {
        log.error("quiz \(item, privacy: .public) cannot be asked in any key")
        if walk?.item == item { walk = nil }
        question = nil
        guard missing.insert(item).inserted else { return end() }
        try await ask()
    }

    private func end() {
        log.notice("nothing of \(self.course.subject.rawValue, privacy: .public) can be asked; left out: \(self.missing.sorted(), privacy: .public)")
        stop()
        (isOut, gone) = (true, nothingToAsk)
        onEmpty?()
    }

    private func put(_ question: Question, isCounted: Bool) async throws {
        log.notice("quiz \(question.item, privacy: .public) asked in \(question.key.name, privacy: .public)\(question.heardIn.map { ", heard in \($0.name)" } ?? "", privacy: .public)\(self.isNew ? " new" : "", privacy: .public)")
        let given = question.given.map { $0.map(\.key) }, answer = question.answer.map { $0.map(\.key) }
        log.notice("on the page: \(question.asks ?? "no words", privacy: .public), \(question.signature) signs, notes \(isAnswerShown ? answer : given, privacy: .public)\(isAnswerShown ? ", the answer, as \(self.isNew ? "it is new" : "help")" : "", privacy: .public); the answer is \(answer, privacy: .public)\(isCounted ? ", counted already" : "", privacy: .public)")
        begin()
        asked = isCounted ? nil : now
        // A passage with something new is heard before it is answered; the other questions of Theory are read.
        let item = course[question.item], isFirst = question.example != nil && settings[autoQuiz: .theory] && !course.isPlacing && item.steps == 0
        if course.subject == .theory, !isFirst { say(question, 0) } else if question.part?.isFromMemory == true {
            // Nothing sounds before it: that is what is asked.
            hush()
        } else {
            sound()
            let time = question.part?.form == .listen ? sounding.end + own.spacing : sounding.last + 0.15
            self.question?.hearings = 1
            try await pause(time)
            if question.part?.form == .listen { return right() }
        }
        if asked != nil { asked = now }
        early = isUnplayed ? now + KeysDown.reaction : -.infinity
        isUnplayed = false
        phase = .answering
    }

    private func isFresh(_ question: Question) -> Bool {
        if let example = question.example { return phrases.insert("\(example.id) \(example.marked?.lowerBound ?? 0) \(question.kind)").inserted }
        let keys = question.notes
        return phrases.insert("\(question.says) \(keys.map { $0 - keys[0] })").inserted
    }

    /// What sounds of the question at hand: with the answer that one, before it what is asked, and when its last note begins and ends.
    private var sounding: (all: [Sheet.Sounding], last: Double, end: Double) {
        let all = question.map { phase == .shown ? $0.sounds : $0.asked(isNew: isNew) } ?? []
        return (all, (question?.hearings ?? 1 > 1 ? question?.asHeard ?? all : all).map(\.on).max() ?? 0, all.map(\.off).max() ?? 0)
    }

    private func sound() {
        guard let question else { return }
        let sounding = sounding, end = phase == .shown || question.part?.form == .listen ? sounding.end : sounding.last + 0.15
        say(question, sounding.last)
        do { try player.perform(sounding.all) } catch { log.error("sound failed: \(error, privacy: .public)") }
        sounds?.cancel()
        (isSounding, wasHeard) = (true, true)
        // The answer is heard to its end; a question is open as its last note begins.
        sounds = Task { if (try? await pause(end)) != nil { isSounding = false } }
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
    /// Of Notes and chords by ear, of Playing by ear, of Transposing by ear, or of Theory.
    subscript(quiz subject: Subject) -> Quiz {
        get { subject == .theory ? theory : subject == .notes ? heard : subject == .shift ? shifted : byEar }
        set { if subject == .theory { theory = newValue } else if subject == .notes { heard = newValue } else if subject == .shift { shifted = newValue } else { byEar = newValue } }
    }
    subscript(autoQuiz subject: Subject) -> Bool {
        get { subject == .theory ? autoTheory : subject == .notes ? autoNotes : subject == .shift ? autoShift : autoByEar }
        set { if subject == .theory { autoTheory = newValue } else if subject == .notes { autoNotes = newValue } else if subject == .shift { autoShift = newValue } else { autoByEar = newValue } }
    }
}
