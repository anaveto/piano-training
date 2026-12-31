import Foundation
import Observation

/// An answer that is taken as a whole, for the player's own verdict: what was played at each moment of the question, and what of it was right. As long as it is
/// right, a chord ends as in an `Attempt` alone. After a wrong key only the hands say where the next one begins: with keys that come down when some of this
/// chord go up, just before or just after. Single notes are judged together, and are taken so in any case. To a chord symbol all belongs that comes down until
/// the keys are up again.
struct Taken {
    /// `low`: its lowest key, where only that one is wrong. `found`: a chord that fits the tune.
    struct Moment { var keys: Set<Int> = [], wrong: Set<Int> = [], low: Int?, isRight = false, found: Harmonising.Found? }

    let question: Question, exact: Bool
    private(set) var moments: [Moment] = []
    private var events: [(note: Int, isDown: Bool, time: Double)] = []
    /// Of single notes: how it went, and how many keys had come down before this answer.
    private(set) var heard: EarRow.Verdict?
    private var before = 0
    /// Of a chord symbol: its keys that were down already.
    private let start: Set<Int>
    /// Keys that come down or go up within this time do so together.
    private static let together = 0.25

    init(_ question: Question, exact: Bool, down: Set<Int> = []) { (self.question, self.exact, start) = (question, exact, question.sign?.own(down) ?? []) }

    private var answer: [[Written]] { question.answer }
    /// Only notes one after the other.
    private var isSingle: Bool { answer.allSatisfy { $0.count == 1 } }
    var played: [Int] { question.sign == nil ? events.filter(\.isDown).dropFirst(before).map(\.note) : moments.flatMap { $0.keys.sorted() } }
    /// When the last key came down.
    var last: Double { events.last { $0.isDown }?.time ?? 0 }
    var isRight: Bool { heard?.isRight ?? (moments.count == answer.count && moments.allSatisfy(\.isRight)) }
    /// All notes were right, but not all of the lowest ones.
    var isTurned: Bool { !isRight && moments.count == answer.count && moments.allSatisfy { $0.isRight || $0.wrong.isEmpty && $0.low != nil } }
    /// As much was played as was asked for. Chords have no fixed number of keys: the last one is there when all keys are up. Where the page does not say how
    /// many notes there are, only a rest ends them.
    var isWhole: Bool {
        if question.row != nil { return played.count == question.notes.count }
        return !question.hidesCount && moments.count == answer.count && (isSingle || held(events.count).isEmpty)
    }
    /// Right so far, and not all of it, where only a rest ended it: it may not have been meant as the end. Bars of a piece that were hardly begun are no answer.
    var isUnfinished: Bool {
        if let row = question.row { return row.isPiece && 2 * played.count < question.notes.count }
        return question.hidesCount && moments.count < answer.count && moments.allSatisfy(\.isRight)
    }
    var isAtRest: Bool { !moments.isEmpty && held(events.count).isEmpty }

    mutating func key(_ note: Int, _ down: Bool, _ time: Double) {
        events.append((note, down, time))
        if let row = question.row { return hear(row) }
        if let sign = question.sign { return gather(sign) }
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

    private var strokes: [EarRow.Stroke] {
        var all: [EarRow.Stroke] = []
        for event in events {
            if event.isDown { all.append(.init(key: event.note, on: event.time)) } else if let index = all.lastIndex(where: { $0.key == event.note && $0.up == nil }) { all[index].up = all.count }
        }
        return all.dropFirst(before).map { .init(key: $0.key, up: $0.up.map { $0 - before }, on: $0.on) }
    }

    private mutating func hear(_ row: EarRow) {
        let strokes = strokes
        (heard, moments) = (row.judge(strokes), row.gathered(strokes).map { Moment(keys: Set($0)) })
    }

    /// One or two notes that are let go are a search, unless two are enough for this chord.
    private mutating func gather(_ sign: ChordSign) {
        let least = sign.least
        var own = Moment(), held = start, most = 0
        for event in events {
            if event.isDown {
                held.insert(event.note)
                most = max(most, Set(held.map { $0 % 12 }).count)
                own.keys = most < least ? held : own.keys.union(held)
                switch sign.judge(held) {
                case .right: own.isRight = true
                case .bass: own.low = held.min()
                default: break
                }
            } else if held.remove(event.note) != nil, held.isEmpty {
                if most >= min(3, least) { break }
                (own, most) = (Moment(), 0)
            }
        }
        own.wrong = own.keys.filter { sign.chord.written([$0]).isEmpty }
        own.isRight = own.isRight && own.wrong.isEmpty
        moments = own.keys.isEmpty ? [] : [own]
    }

    /// The next try begins with the next key.
    mutating func again() { (before, heard, moments) = (events.filter(\.isDown).count, nil, []) }

    /// After a wrong answer the right one counts wherever it begins.
    mutating func seek() {
        let own = self, first = events.filter(\.isDown).count - question.notes.count
        guard let row = question.row, first >= 0 else { return }
        before = first
        hear(row)
        if !isRight { self = own }
    }

    /// The keys that are down before an event.
    private func held(_ index: Int) -> Set<Int> {
        var keys = start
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
        if let row = question.row, let heard { return row.pairs(row.gathered(strokes), heard) }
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

/// Asks what is played by ear, Theory and Chord notation: something sounds, or is asked in words or as a symbol, and the keys that answer it are judged, one by one or, of single notes, together.
@MainActor @Observable
final class Asker {
    let verdict = OwnVerdict()
    /// `shown`: from the right answer, or a wrong one where the answer is shown, to the next question.
    enum Phase { case stopped, playing, answering, shown }

    private(set) var phase = Phase.stopped
    private(set) var question: Question?
    /// So many moments of the answer are right; all of its notes stand there.
    private(set) var done = 0
    /// So many were played, right or not yet judged.
    var reached: Int { question?.row == nil ? taken?.moments.count ?? done : taken?.played.count ?? 0 }
    private(set) var helps = false
    /// How the last answer went.
    private(set) var correct: Bool?
    var incorrect: Bool { correct == false }
    /// The last wrong answer had the right notes, but another one as the lowest.
    private(set) var isTurned = false
    /// What there is to say of the last answer to single notes.
    private(set) var judged: EarRow.Verdict?
    /// The automatic mode brings it in: its name and its notes stand there, and playing it is no answer yet.
    private(set) var isNew = false
    /// A chord that is met for the first time, in a passage: playing its coloured notes is no answer yet, either.
    private(set) var isMet = false
    /// What is new stands there with its name: by ear once it was tried, in Theory at once.
    var isNamed: Bool { isNew && (misses > 0 || phase == .shown || course.subject == .theory) }
    /// The answer, from the moment that the player is asked for a verdict on it until the question is put again or the next one comes.
    private(set) var given: PlayedAnswer?
    private(set) var score = Score()
    private var attempt: Attempt?
    /// In place of the attempt, where the player's own verdict comes first, and for single notes: the answer is taken as a whole.
    private var taken: Taken?
    /// The app's verdict on it, until the player has said something. Who leaves before that has answered all the same.
    @ObservationIgnored private var judging: (() -> OwnVerdict.Judged)?
    /// When the answer has sounded.
    @ObservationIgnored private var ends = 0.0
    private var misses = 0
    /// The question that stood open when it was stopped: it comes once more, and what was counted of it stays.
    @ObservationIgnored private var kept: (question: Question, isNew: Bool, helps: Bool, misses: Int, isCounted: Bool)?
    /// When the keyboard's turn began; nothing once the first answer was given. And when a key came down last.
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

    init(_ player: Player, _ statistics: Statistics, _ course: Course) { (self.player, self.statistics, self.course) = (player, statistics, course) }

    /// Counts anew.
    func enter() {
        score = Score()
        statistics.begin(course.subject)
        course.begin(SkillMap.shared.gaps(course.subject))
        if course.subject == .notes { EarMusic.shared.prepare(pieces: false) }
    }

    func start(_ settings: Settings) {
        settle()
        let before = own.list
        if settings != self.settings { kept = nil }
        if settings[quiz: course.subject].begins != self.settings[quiz: course.subject].begins { walk = nil }
        self.settings = settings
        log.notice("\(self.course.subject.rawValue) starts")
        if own.list != before { deck = [] }
        (phase, correct, isTurned, isNew, helps, question, attempt, done) = (.playing, nil, false, false, false, kept?.question, nil, 0)
        (taken, given, judged, down) = (nil, nil, nil, [])
        player.stop()
        // The settings may still be changing.
        run {
            if self.course.subject != .chords { try await pause(self.settings.firstWait) }
            try await self.ask(self.kept)
        }
    }

    /// A question is open: it sounds or waits for its answer.
    var isAttended: Bool { phase == .playing }

    /// The question at hand is one of single notes, or the first one will be.
    func asksNotes(_ settings: Settings) -> Bool { question.map { $0.row != nil } ?? (course.subject == .notes && (settings.autoNotes || settings.asksNotes)) }

    /// What is asked for in the question at hand.
    func guide(_ settings: Settings) -> Guide? {
        if asksNotes(settings) || course.subject == .chords { return .of(course.subject, "", settings, .init(isCheckUp: settings[autoQuiz: course.subject] && course.isPlacing)) }
        return question.flatMap { Guide.of(course.subject, $0.item, settings, .init(isCheckUp: settings[autoQuiz: course.subject] && course.isPlacing, isOpen: isNamed || helps || phase == .shown, asked: $0.key)) }
    }

    func stop() {
        if phase != .stopped { log.notice("\(self.course.subject.rawValue) stops") }
        settle()
        task?.cancel()
        drop()
        rest?.cancel()
        strokes = []
        player.stop()
        if kept == nil, phase == .playing || phase == .answering, let question { kept = (question, isNew, helps, misses, misses > 0 || phase == .answering && asked == nil) }
        (phase, question, attempt, done, correct) = (.stopped, kept?.question, nil, 0, nil)
        (taken, given) = (nil, nil)
    }

    private func settle() {
        verdict.drop()
        if taken?.isUnfinished == true || (question?.want.map { 2 * strokes.count < $0.line.count }) == true { judging = nil }
        judging?().count(nil)
    }

    /// Plays the question again; it is then answered from its beginning.
    func replay() {
        guard phase == .answering, !verdict.isOpen, course.subject != .theory || question?.tune != nil || question?.example != nil else { return }
        log.notice("question played again")
        task?.cancel()
        rest?.cancel()
        (strokes, isReminded) = ([], true)
        if question?.tune == nil { begin() }
        sound()
    }

    /// One of the answers in words is tapped: as its key.
    func choose(_ number: Int) {
        key(Question.keys[number], true)
        key(Question.keys[number], false)
    }

    func key(_ note: Int, _ down: Bool) {
        if down {
            struck = now
            self.down.insert(note)
        } else { self.down.remove(note) }
        // Who knows the tune need not hear all of it.
        if down, phase == .playing, question?.part?.form == .listen {
            player.stop()
            return right()
        }
        if phase == .answering, !verdict.isOpen, question?.want != nil { return play(note, down) }
        guard phase == .answering, question != nil, attempt != nil, !verdict.isOpen else {
            if !down { taken?.key(note, false, now) }
            // Keys of a chord symbol that come down a moment later belong to the answer.
            if down, correct == true, !verdict.isOpen, question?.sign?.chord.written([note]).isEmpty == false { return stand(Array(self.down)) }
            if down { log.notice("no effect \(note): \(self.course.subject.rawValue, privacy: .public) is \("\(self.phase)", privacy: .public)") }
            return
        }
        if taken != nil { return take(note, down) }
        // A key goes up: the chord was meant as it stood.
        if !down, let pending, pending.verdict == .complete, !pending.rest, attempt?.isNew(note) != false { goOn() } else if self.down.isEmpty, pending?.verdict == .turned { wrong(turned: true) }
        guard phase == .answering, attempt != nil else { return }
        // A chord symbol waits with its help, and what was wrong is so until all keys are up.
        let isSign = question?.sign != nil
        if down, attempt!.played.isEmpty, !isSign || !searches {
            // An answer need not wait for the end of what was heard before.
            if !searches, !isSign { task?.cancel() }
            player.stop()
            (correct, isTurned) = (nil, false)
        }
        let verdict = attempt!.key(note, down)
        if down || pending?.rest == true || verdict == .complete { drop() }
        done = attempt!.done
        // Of notes that are as right as others the one that was played stands there.
        if verdict == .moment || verdict == .right, let question, question.isLine, !question.others.isEmpty || !question.ways.isEmpty { self.question!.stand(attempt!.played.suffix(done).map { [$0] }) }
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
        if isSign, searches, self.down.isEmpty { (searches, attempt) = (false, attempt?.again([])) }
    }

    private func take(_ note: Int, _ down: Bool) {
        drop()
        let row = question?.row
        if down {
            if taken!.played.isEmpty {
                if question?.sign == nil { task?.cancel() }
                // A single note is known before it has sounded to its end.
                if row == nil { player.stop() }
                (correct, isTurned, judged) = (nil, false, nil)
            }
            // The verdict had been asked for, and the answer goes on.
            (judging, given) = (nil, nil)
        }
        taken!.key(note, down, now)
        if let row, !asks { return down ? judge(row) : () }
        if taken!.isWhole { return askVerdict() }
        // Bars of a piece are over when nothing comes any more, however they went.
        guard taken!.isAtRest, let rest = question?.hidesCount == true ? 1.0 : row?.isPiece == true ? 2 : nil else { return }
        pending = (.open, true, Task {
            guard (try? await pause(rest)) != nil, !Task.isCancelled else { return }
            askVerdict()
        })
    }

    /// Single notes: the answer is there with as many as were asked for. Bars of a piece may lack some: once enough is right, they are over when nothing comes any more.
    private func judge(_ row: EarRow) {
        if asked == nil { taken!.seek() }
        if taken!.isWhole { return answered() }
        if row.isPiece, taken!.isRight { run { try await pause(2); self.answered() } }
    }

    private func answered() {
        judged = taken?.heard
        taken?.isRight == true ? right() : wrong()
    }

    /// The answer is whole, and the player says first how it went. One note alone is not shown: it would tell.
    private func askVerdict() {
        drop()
        guard let question, let taken else { return }
        task?.cancel()
        let played = taken.played, seconds = asked.map { taken.last - $0 }, marks = played.count > 1
        // Written alike whether they are right or not.
        var own = question.tune.map { PlayedAnswer(chords(for: $0), byChord: true) } ?? PlayedAnswer(taken.moments.map { $0.keys.sorted().map(question.written) })
        if marks { given = own }
        // Here the notes of the answer stood there before it.
        let stood = isMet || question.tune == nil && (isNamed || helps)
        judging = { [self] in
            judging = nil
            let right = taken.isRight, isOpen = helps
            (correct, isTurned, judged) = (right, taken.isTurned, taken.heard)
            report(right, played)
            if !right { misses += 1 } else { stand(played) }
            if right || self.own.shows && !isNew { (phase, done) = (.shown, question.answer.count) } else if misses >= self.own.help { helps = true }
            if question.tune != nil { own.judge(taken.pairs, zip(taken.moments, question.answer).map { $0.found?.notes ?? $1 }, tells: false) } else {
                own.judge(taken.pairs, question.answered(taken.moments.map(\.keys)), tells: phase == .shown || helps || isNamed)
            }
            given = own
            // Of bars of a piece most is enough: then what is red is there to be read.
            return .init(isCorrect: right, mistakes: right ? [] : own.mistakes, hasMore: right && !own.mistakes.isEmpty, part: { place in question.tune.map { ($0.places[place].from, $0.bar(of: place)) } ?? (place, place) }, count: { [self] mine in
                count(mine, right, played, seconds, hits: mine.flatMap { question.row?.hits($0, taken.moments.flatMap { $0.keys.sorted() }) }, isOpen: isOpen)
            })
        }
        askVerdict(marks: marks, goesOn: question.hidesCount || question.row?.isPiece == true, stood: stood) { key in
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
            (strokes, correct, isTurned, done) = ([], right, false, right ? question.answer.count : 0)
            if !right { misses += 1 }
            if right || question.part != nil || own.shows && !isNew || misses >= own.help { phase = .shown }
            return .init(isCorrect: right, mistakes: [], count: { [self] in
                count($0, right, played.map(\.key), seconds)
                if !($0?.isCorrect ?? right), question.part != nil { lose(heard) }
            })
        }
        askVerdict(marks: false, goesOn: true, stood: stood) { _ in [] }
    }

    /// What the answer counts for: `mine` where the player says that the app is wrong, and then the next question comes. `isOpen`: the notes of a chord symbol stood there before.
    private func count(_ mine: OwnVerdict.Mine?, _ right: Bool, _ played: [Int], _ seconds: Double?, hits: [Bool]? = nil, isOpen: Bool? = nil) {
        guard let question else { return }
        // Where it was heard it counts for nothing yet: it comes in the other key then.
        let right = mine?.isCorrect ?? right, isHalf = right && !question.goal.isEmpty
        if !isHalf {
            count(right, played, seconds, hits: hits, isOpen: isOpen)
            if right { advance() }
        }
        guard mine != nil else { return }
        (phase, correct, ends) = (.shown, right, 0)
        if let sign = question.sign { self.question!.answer = [sign.chord.notes] }
    }

    /// `stood`: the notes of the answer stood there before it.
    private func askVerdict(marks: Bool, goesOn: Bool, stood: Bool, places: @escaping (Int) -> [OwnVerdict.Place]) {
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
                guard self.phase == .shown else { return self.again() }
                // A right answer sounds to its end; after a wrong one the player says when it goes on.
                if !self.incorrect { try await pause(max(0, self.ends - now)) }
                if !self.incorrect, let goal = self.question?.goal.first { return self.turn(to: goal) }
                try await self.ask()
            }
        }))
    }

    /// Once more, after a wrong answer; what is moved to another key from where it was heard.
    private func again() {
        if !isNew, let first = question?.back.first { (question, correct) = (first, nil) }
        begin()
        if question?.sign != nil { return }
        if course.subject == .theory { question.map { say($0, 0) } } else { sound() }
    }

    /// It is there where it was heard: now in the other key.
    private func turn(to goal: Question) {
        (question, helps, misses, phase, correct) = (goal, false, 1, .answering, nil)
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
                player.stop()
                (correct, heard) = (nil, nil)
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
        (correct, isTurned, misses, done) = (false, false, misses + 1, 0)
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
        keep(walk.item, walk.tune.key, walk.at)
    }

    /// Where a tune goes on the next time. What was begun at a step of one's own choice leaves that as it was.
    private func keep(_ item: String, _ key: MusicKey, _ step: Int) {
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
        keep(walk.item, walk.tune.key, walk.at)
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
            tune.question(item, step, tempo: own.tempo, given: own.given && kind != .song, upper: own.chordLevel, low: own.bassLevel, fromMemory: isLast && (course.isBuilt(item) || walk.misses > 0 || self.heardIn?.isKnown == true))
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
        guard let item = walk?.item, course.focus == nil || course.focus == course.part(of: item), !course.isPlacing, !isAutomatic || !course.isPutAway(item) else { return nil }
        return isAutomatic || own.list.contains(item) ? item : nil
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

    /// What is set for the question at hand; single notes and chord symbols have rows of their own among the settings.
    private var own: Quiz {
        var own = settings[quiz: course.subject]
        if question?.row != nil { (own.spacing, own.shows, own.repeats, own.help) = (settings.spacing, settings.showAnswer, settings.repeatCorrect, .max) }
        if let sign = question?.sign { (own.spacing, own.shows, own.repeats, own.help) = (settings.chordSpacing, settings.chordShowAnswer && !sign.isHelped, settings.chordRepeat, sign.isHelped ? 1 : .max) }
        return own
    }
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
            (phase, correct) = (.shown, true)
            advance()
            return next(playing: false)
        }
        report(true, played)
        if let goal = question.goal.first {
            (phase, correct, isTurned, done) = (.shown, true, false, question.answer.count)
            return run {
                try await pause(self.own.spacing)
                self.turn(to: goal)
            }
        }
        count(true, strokes.isEmpty ? played : strokes.map(\.key), asked.map { now - $0 })
        advance()
        stand(played)
        (phase, correct, isTurned, done) = (.shown, true, false, question.answer.count)
        next(playing: isHeard)
    }

    /// A right answer sounds once more: what is new with its name, where it was found by ear.
    private var isHeard: Bool { isNew ? misses == 0 && course.subject != .theory : own.repeats }

    /// The answer to a chord symbol stands there as it was played, and a tune is heard with the chords that were found.
    private func stand(_ played: [Int]) {
        if let sign = question?.sign { question!.answer = [sign.chord.written(Set(played))] }
        if let tune = question?.tune {
            question!.sounds = tune.sounds(found.map(\.notes), tempo: own.tempo)
            Harmonised.keep(tune, found)
        }
    }

    /// The keys of the answer at hand.
    private var played: [Int] { taken?.played ?? attempt?.played ?? [] }

    private func report(_ right: Bool, _ played: [Int]) {
        guard let question else { return }
        if question.row != nil { log.notice("played \(played, privacy: .public) correct=\(right)") } else {
            log.notice("quiz \(question.item, privacy: .public) \(right ? "correct" : "incorrect after \(self.done), \(played)", privacy: .public)")
        }
    }

    private func wrong(turned: Bool = false) {
        drop()
        guard let question, let attempt else { return }
        if searches {
            log.notice("quiz \(question.item, privacy: .public) not it: \(attempt.played, privacy: .public), another try")
            let next = attempt.again(down)
            (self.attempt, correct, isTurned, done) = (next, next.played.isEmpty ? false : nil, turned, next.done)
            return
        }
        report(false, played)
        count(false, played, asked.map { now - $0 })
        (correct, isTurned, misses) = (false, turned, misses + 1)
        if own.shows, !isNew {
            (phase, done) = (.shown, question.answer.count)
            return next(playing: true)
        }
        if misses >= own.help { helps = true }
        if question.row != nil {
            taken!.again()
            return run { try await pause(self.own.spacing); self.sound() }
        }
        if question.sign != nil { return (searches, self.attempt) = (!down.isEmpty, attempt.again(down)) }
        // Who plays on is not interrupted, however slowly, and need not wait: what is right counts from now on.
        (searches, self.attempt) = (true, attempt.again(down))
        done = self.attempt!.done
        let before = done
        run {
            repeat { try await pause(max(0.05, self.struck + self.own.spacing - now)) } while now < self.struck + self.own.spacing || self.done > before
            self.searches = false
            if !self.isNew, self.own.goesBack, let first = question.back.first {
                (self.question, self.correct) = (first, nil)
                self.begin()
                return self.sound()
            }
            self.attempt = self.attempt?.again(self.down)
            self.done = self.attempt?.done ?? 0
            if self.course.subject == .theory { self.question.map { self.say($0, 0) } } else { self.sound() }
        }
    }

    /// "I don't know": the answer stands there and sounds, and the next question comes. That counts as a miss; of a tune the next step comes.
    func pass() {
        guard phase == .answering || phase == .playing && question?.part?.form == .listen, !verdict.isOpen, let question else { return }
        drop()
        rest?.cancel()
        (strokes, judged) = ([], nil)
        if question.part?.form == .listen { return right() }
        if !course.isPlacing {
            report(false, [])
            if isNew || isMet { course.shown(question.item) } else { count(false, [], asked.map { now - $0 }) }
            advance()
        } else if asked != nil {
            asked = nil
            score.add(false)
            statistics.add(course.subject, question.row?.tally([], nil) ?? [(question.item, false)])
            course.pass(question.item)
            note(false, [], nil)
        }
        (phase, correct, isTurned, done) = (.shown, nil, false, question.answer.count)
        next(playing: true)
    }

    /// Only the first answer tells what is known: the next ones come after the question was heard again.
    /// `hits`: which of the single notes were right, where the player says so.
    private func count(_ right: Bool, _ played: [Int], _ seconds: Double?, hits: [Bool]? = nil, isOpen: Bool? = nil) {
        guard let question else { return }
        if isNew || isMet { return right ? course.shown(question.item) : () }
        // Playing the notes that stand there is no answer.
        if question.sign != nil, isOpen ?? helps { return log.notice("not counted: the notes of the chord stood there") }
        asked = nil
        // Of single notes and chord symbols the later answers are in the log, too.
        if seconds != nil || question.row != nil || question.sign != nil { note(right, played, seconds) }
        if right, let way = question.sign?.newWriting { course.see(writing: way) }
        guard let seconds else { return }
        score.add(right)
        statistics.add(course.subject, question.row?.tally(played, judged, hits) ?? [(question.item, right)])
        if let row = question.row { return course.answer(row, row.told(played, hits), isRight: right, seconds: max(0, seconds)) }
        if question.sign != nil { return course.answer(chord: question.item, right: right, seconds: seconds) }
        if let part = question.part {
            // Only the whole tune counts for it.
            if part.phrases.count == part.count, part.form == .free, walk?.extra.isEmpty != false { course.answer(whole: question.item, right: right, isAlone: !isReminded) } else { course.count(of: question.item) }
        } else { course.answer(heard: question.item, right: right, seconds: seconds) }
        if right, let mark = Songs.mark(title: question.says) { course.see(mark) }
        if right, let tune = question.source { LeadBook.learn(tune) }
    }

    /// For the log. In place of a chord the item, and the key as its symbol.
    private func note(_ right: Bool, _ played: [Int], _ seconds: Double?) {
        guard let question else { return }
        let row = question.row, sign = question.sign
        statistics.notes.add(NoteLog.Answer(kind: row != nil ? "ear" : sign != nil ? "chord" : course.subject == .theory ? "theory" : "byear", notes: sign == nil ? question.notes : nil,
                                            chord: row.map { EarRow.isTogether($0.item) } == false ? nil : question.item, symbol: sign?.symbol ?? (row == nil ? "\(question.key.rawValue)" : nil), played: played, velocities: statistics.notes.velocities(played), right: right, seconds: seconds, automatic: isAutomatic))
    }

    private func next(playing: Bool) {
        run {
            try await pause(self.own.spacing)
            if playing, self.question != nil {
                self.sound()
                try await pause(self.sounding.end + self.own.spacing)
            }
            try await self.ask()
        }
    }

    private func begin() {
        guard let question else { return }
        (attempt, done, given, strokes) = (Attempt(question, exact: own.exact, down: down), 0, nil, [])
        // What is played in one's own way has no fixed notes, and what is only listened to has no answer.
        taken = question.row != nil || asks && question.want == nil && question.part?.form != .listen ? Taken(question, exact: own.exact, down: down) : nil
    }

    private func ask(_ again: (question: Question, isNew: Bool, helps: Bool, misses: Int, isCounted: Bool)? = nil) async throws {
        kept = nil
        if let again {
            log.notice("the open question once more")
            (question, isNew, helps, misses, asked) = (again.question, again.isNew, again.helps, again.misses, nil)
            return try await put(again.question, isCounted: again.isCounted)
        }
        if isOver?() == true {
            question = nil
            return stop()
        }
        // A message holds the work: when it is gone the page starts it again.
        if Notices.shared.gap() { return }
        let own = own, automatic = isAutomatic, isTheory = course.subject == .theory
        (phase, correct, isTurned, judged, isNew, helps, misses, asked) = (.playing, nil, false, nil, false, false, 0, nil)
        if course.subject == .chords { return try await askSign() }
        var item = ""
        heard = nil
        if let begun { item = begun } else if automatic { item = course.next(not: question?.row.map { "\($0.notes.last!)" } ?? question?.item) } else if course.subject != .notes || !settings.asksNotes {
            if deck.isEmpty { deck = own.list.shuffled() }
            guard !deck.isEmpty else {
                log.notice("no question: nothing is chosen in \(self.course.subject.rawValue, privacy: .public)")
                return question = nil
            }
            item = deck.removeLast()
        }
        if course.subject == .notes, Quiz.kind(item) == nil { return try await askNotes(item) }
        guard let kind = Quiz.kind(item) else { return log.error("no question: \(item, privacy: .public) is of no kind") }
        var keys = own.keys(for: item, all: automatic && !own.limited)
        if automatic {
            // The keys that occur most come first, as many as there would be with so few signs.
            let few = keys.filter { $0.place <= Double(course.signs(for: item)) }
            if !few.isEmpty { keys = few }
        }
        let shifted = kind.isShift ? course.keys(shifted: item, among: keys, &self.keys, isAutomatic: automatic) : nil, key = shifted?.key ?? self.keys.next(kind.rawValue, from: keys)
        isNew = automatic && own.showNew && ![.melody, .voices, .side, .tune, .hands].contains(kind == .familiar ? kind : kind.base) && !kind.isWhole && course.isNew(item)
        // A tune that is known by ear is no new one.
        if kind == .familiar, course.learned[Quiz.rest(item)] != nil { isNew = false }
        isMet = isTheory && automatic && kind == .made && course.isNew(item)
        if kind.isWhole {
            question = part(item, keys, shifted)
            guard let question else { return log.error("quiz \(item, privacy: .public) cannot be asked") }
            return try await put(question, isCounted: false)
        }
        // No phrase twice, as long as there are others.
        for _ in 0..<30 {
            // Passages of real pieces are easy ones at first, and harder with each step.
            var next = shifted != nil ? .shifted(item, in: key, heard: shifted!.heard, tempo: own.tempo, given: own.given) : isTheory ? .theory(item, in: key, tempo: own.tempo, met: isMet, most: isMet ? 3 : automatic && !course.isPlacing ? course[item].stage == .known ? 10 : 3 + 2 * Double(course[item].steps) : 6)
                : kind == .hands ? .hands(item, in: key, tempo: own.tempo, given: own.given) : Question(item, in: key, tempo: own.tempo, given: own.given, bass: own.bassLevel, upper: own.chordLevel)
            if kind == .melody || kind == .phrase || next?.example != nil, next.map({ isFresh($0) }) != true { question = next?.example == nil ? next : nil; continue }
            if kind.base != .hands, next?.engrave(tempo: own.tempo) == false { continue }
            question = next
            break
        }
        // In another key it sounds twice until it was right once.
        if shifted != nil, automatic, !isNew, !course.isPlacing, course[item].stage == .learning, course[item].steps == 0 { question?.hearings = 2 }
        guard let question else { return log.error("quiz \(item, privacy: .public) cannot be asked in \(key.name, privacy: .public)") }
        try await put(question, isCounted: false)
    }

    /// Single notes: of the course, or from those that are chosen.
    private func askNotes(_ item: String) async throws {
        let before = question?.row?.notes ?? []
        question = nil
        if !isAutomatic, settings.notes.isEmpty {
            log.notice("no question: no note is chosen")
            return stop()
        }
        try await course.readAhead()
        let row = isAutomatic ? course.question(item, after: before) : course.row(after: before), own = Question(row, duration: settings.duration, spacing: settings.spacing)
        (question, isNew) = (own, row.isNew)
        try await put(own, isCounted: false)
    }

    /// Chord notation: of the course, or one that is set.
    private func askSign() async throws {
        let next = isAutomatic ? Chord(id: course.next(not: question?.item)) : settings.chord(after: question?.sign?.chord)
        question = next.map { Question(ChordSign($0, settings, course)) }
        guard let question else { return log.error("no chord to ask: \(self.isAutomatic ? "chosen by the course" : self.settings.byFrequency ? "the \(self.settings.frequentCount) most frequent" : "\(self.settings.chords.count) kinds on \(self.settings.roots.count) roots", privacy: .public)") }
        try await put(question, isCounted: false)
    }

    /// A chord symbol is read. Its notes come up when it is new and no answer comes for a while.
    private func put(_ sign: ChordSign, _ item: String, isCounted: Bool) async throws {
        log.notice("chord \(sign.symbol, privacy: .public) asked \(item, privacy: .public)")
        begin()
        (asked, phase) = (isCounted ? nil : now, .answering)
        guard sign.isHelped, !helps else { return }
        try await pause(settings.chordHelpAfter)
        // An answer that has begun is taken whole.
        while taken?.played.isEmpty == false { try await pause(0.1) }
        guard phase == .answering, !helps else { return }
        log.notice("chord \(sign.symbol, privacy: .public) shown")
        // A new way of writing says nothing about the chord.
        if sign.isNew { course.answer(chord: item, right: false, seconds: nil) }
        if let way = sign.newWriting { course.see(writing: way) }
        (asked, helps) = (nil, true)
    }

    private func put(_ question: Question, isCounted: Bool) async throws {
        if let sign = question.sign { return try await put(sign, question.item, isCounted: isCounted) }
        if let row = question.row { log.notice("question \(row.notes, privacy: .public)\(self.isNew ? " new" : "", privacy: .public) \(row.item, privacy: .public)") } else {
            log.notice("quiz \(question.item, privacy: .public) asked in \(question.key.name, privacy: .public)\(question.heardIn.map { ", heard in \($0.name)" } ?? "", privacy: .public)\(self.isNew ? " new" : "", privacy: .public)")
            let isOpen = isNamed || helps, given = question.given.map { $0.map(\.key) }, answer = question.answer.map { $0.map(\.key) }
            log.notice("on the page: \(question.asks ?? "no words", privacy: .public), \(question.signature) signs, notes \(isOpen ? answer : given, privacy: .public)\(isOpen ? ", the answer, as \(self.isNew ? "it is new" : "help")" : "", privacy: .public); the answer is \(answer, privacy: .public)\(isCounted ? ", counted already" : "", privacy: .public)")
        }
        begin()
        // A passage with something new is heard before it is answered; the other questions of Theory are read.
        let item = course[question.item], isFirst = question.example != nil && settings[autoQuiz: .theory] && !course.isPlacing && item.stage == .learning && item.steps == 0
        if course.subject == .theory, !isFirst { say(question, 0) } else if question.part?.isFromMemory == true {
            // Nothing sounds before it: that is what is asked.
            player.stop()
        } else {
            sound()
            let time = question.part?.form == .listen ? sounding.end + own.spacing : sounding.last
            self.question?.hearings = 1
            if question.row != nil, course.wantsPieces { EarMusic.shared.prepare(pieces: true); course.lookAhead() }
            try await pause(time)
            if question.part?.form == .listen { return right() }
        }
        asked = isCounted ? nil : now
        phase = .answering
        guard question.row?.isTwice == true else { return }
        // Once more for whoever has not begun; the time counts from there.
        try await pause(sounding.end - sounding.last + 1)
        log.notice("a second time")
        play()
        if asked != nil { asked = now + sounding.last }
    }

    private func isFresh(_ question: Question) -> Bool {
        if let example = question.example { return phrases.insert("\(example.id) \(example.marked?.lowerBound ?? 0) \(question.kind)").inserted }
        let keys = question.notes
        return phrases.insert("\(question.says) \(keys.map { $0 - keys[0] })").inserted
    }

    /// Notes that come evenly, and the answer to a chord symbol.
    private var even: (moments: [[Int]], duration: Double, spacing: Double)? {
        guard let question, question.sign != nil || question.row?.sounds.isEmpty == true else { return nil }
        let moments = question.answer.map { $0.map(\.key) }
        return question.sign == nil ? (moments, settings.duration, settings.spacing) : (moments, settings.chordDuration, 0)
    }

    /// What sounds of the question at hand: with the answer that one, before it what is asked, and when its last note begins and ends. Nothing for notes that come evenly.
    private var sounding: (all: [Sheet.Sounding], last: Double, end: Double) {
        if let even {
            let own = player.times(even.moments.count, duration: even.duration, spacing: even.spacing)
            return ([], own.lastStart, own.end)
        }
        let all = question.map { phase == .shown ? $0.sounds : $0.asked(isNew: isNew) } ?? []
        // `perform` begins a little later.
        let late = player.times(1, duration: 0, spacing: 0).lastStart + 0.15
        return (all, ((question?.hearings ?? 1 > 1 ? question?.asHeard ?? all : all).map(\.on).max() ?? 0) + late, (all.map(\.off).max() ?? 0) + late)
    }

    private func sound() {
        guard let question else { return }
        say(question, sounding.last)
        play()
    }

    private func play() {
        do {
            if let even { try player.play(even.moments, duration: even.duration, spacing: even.spacing) } else { try player.perform(sounding.all) }
        } catch { log.error("sound failed: \(error, privacy: .public)") }
    }

    private func say(_ question: Question, _ last: Double) {
        if question.row?.isLine == true { return log.notice("sound \(question.notes, privacy: .public) duration=\(self.settings.duration) spacing=\(self.settings.spacing)") }
        if question.sign != nil { return log.notice("chord sound \(question.notes, privacy: .public)") }
        log.notice("heard \(question.answer.map { $0.map { "\($0.key)" }.joined(separator: "+") }.joined(separator: " "), privacy: .public) last=\(last)")
    }

    private func run(_ work: @escaping () async throws -> Void) {
        task?.cancel()
        if phase != .answering { searches = false }
        task = Task { try? await work() }
    }
}

extension Settings {
    /// Of Notes and chords by ear, of Playing by ear, of Transposing by ear, or of Theory.
    subscript(quiz subject: Subject) -> Quiz {
        get { subject == .theory ? theory : subject == .notes ? heard : subject == .shift ? shifted : byEar }
        set { if subject == .theory { theory = newValue } else if subject == .notes { heard = newValue } else if subject == .shift { shifted = newValue } else { byEar = newValue } }
    }
    subscript(autoQuiz subject: Subject) -> Bool {
        get { subject == .theory ? autoTheory : subject == .notes ? autoNotes : subject == .shift ? autoShift : subject == .chords ? autoChords : autoByEar }
        set { if subject == .theory { autoTheory = newValue } else if subject == .notes { autoNotes = newValue } else if subject == .shift { autoShift = newValue } else if subject == .chords { autoChords = newValue } else { autoByEar = newValue } }
    }

    /// Without the automatic mode: one of the most frequent chords, or of the chosen kinds on the chosen roots, not the last one again. One of three has a bass
    /// note where such ones are wanted.
    @MainActor func chord(after last: Chord?) -> Chord? {
        if byFrequency {
            let choices = frequent.prefix(frequentCount).map(\.id)
            return (choices.filter { $0 != last?.id }.randomElement() ?? choices.randomElement()).flatMap(Chord.init(id:))
        }
        let choices = roots.flatMap { root in chords.map { (root, $0) } }
        let others = choices.filter { $0.0 != last?.root || $0.1 != last?.type }
        guard let (root, type) = others.randomElement() ?? choices.randomElement() else { return nil }
        let low = frequent.filter { $0.root == root && $0.type == type && $0.bass != nil }.randomElement()?.bass
        return Chord(root: root, type: type, bass: Int.random(in: 0..<3) == 0 ? low : nil)
    }
}

extension ChordSign {
    /// Written in the usual way, or by chance in another one, with the other name of the root, too.
    @MainActor init(_ usual: Chord, _ settings: Settings, _ course: Course) {
        self.init(chord: usual, symbol: usual.symbol, omissions: settings.omissions, rootless: settings.rootless, rootLowest: settings.rootLowest, helps: settings.chordHelp)
        // In a check-up nobody has to guess: after the same wait the notes are shown.
        isNew = settings.autoChords && (course.isNew(usual.id) || course.isPlacing)
        // Another way of writing it only when the chord itself is no trouble any more.
        guard !settings.autoChords || course.isFirm(usual.id) else { return }
        func chance(_ part: Int) -> Bool { Int.random(in: 0..<100 * part) < settings.otherWritings }
        // C♭ and B♯ are rarer than C♯ and D♭.
        chord = Chord(root: usual.root, type: usual.type, bass: usual.bass, otherRoot: chance(blackKeys.contains(usual.root) ? 1 : 8))
        let kind = chance(1) ? usual.type.writings.randomElement() : nil
        symbol = chord.written(as: kind ?? usual.type.rawValue)
        guard let kind, settings.autoChords else { return }
        let way = "\(usual.type.rawValue) \(kind)"
        if course.isUnseen(writing: way) { newWriting = way }
    }
}
