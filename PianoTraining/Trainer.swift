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

/// An answer as it was played. It stands on the page for the player's own verdict; what was right in it shows when the app has said so.
struct PlayedAnswer {
    struct Note {
        var written: Written
        /// None: it was asked for, and not played.
        var place: OwnVerdict.Place?
        /// Nothing before the app's verdict.
        var isRight: Bool?
    }
    private(set) var moments: [[Note]] = []
    /// It was wrong, although no note in it was: some were missing.
    private(set) var isIncomplete = false

    init(_ played: [[Written]]) {
        var number = 0
        for (tick, notes) in played.enumerated() {
            moments.append(notes.indices.map { Note(written: notes[$0], place: .init(note: number + $0, tick: tick)) })
            number += notes.count
        }
    }

    private var played: [Note] { moments.joined().filter { $0.place != nil } }
    var mistakes: [OwnVerdict.Place] { played.filter { $0.isRight == false }.compactMap(\.place) }
    func places(_ key: Int) -> [OwnVerdict.Place] { played.filter { $0.written.key == key }.compactMap(\.place) }

    /// A moment beside the one that was asked for there; either may be missing. `wrong`: its wrong keys, or nothing where all of it was right.
    typealias Pair = (played: Int?, asked: Int?, wrong: Set<Int>?)

    /// Notes one after the other beside what was asked for, with the least mistakes: a note too many or too few does not make all after it wrong.
    static func lineUp(_ keys: [Int], _ count: Int, isRight: (_ played: Int, _ asked: Int) -> Bool) -> (cost: Int, pairs: [Pair]) {
        // The least mistakes for the first i keys and the first j notes.
        var costs = (0...keys.count).map { i in (0...count).map { i + $0 } }
        for i in keys.indices { for j in 0..<count { costs[i + 1][j + 1] = min(costs[i][j] + (isRight(i, j) ? 0 : 1), costs[i][j + 1] + 1, costs[i + 1][j] + 1) } }
        var pairs: [Pair] = [], i = keys.count, j = count
        while i > 0 || j > 0 {
            if i > 0, j > 0, costs[i][j] == costs[i - 1][j - 1] + (isRight(i - 1, j - 1) ? 0 : 1) {
                (i, j) = (i - 1, j - 1)
                pairs.append((i, j, isRight(i, j) ? nil : [keys[i]]))
            } else if i > 0, costs[i][j] == costs[i - 1][j] + 1 {
                i -= 1
                pairs.append((i, nil, [keys[i]]))
            } else {
                j -= 1
                pairs.append((nil, j, []))
            }
        }
        return (costs[keys.count][count], pairs.reversed())
    }

    /// The app's verdict. Where it was wrong, what was asked for stands behind it, if it is to be told.
    mutating func judge(_ pairs: [Pair], _ answer: [[Written]], tells: Bool) {
        let before = moments
        moments = []
        for (played, asked, wrong) in pairs {
            let own = asked.map { answer[$0] } ?? []
            if let played {
                moments.append(before[played].map { note in
                    let key = note.written.key, isRight = wrong?.contains(key) != true
                    // What is right is written as the question writes it.
                    let name = isRight ? own.first { ($0.key - key) % 12 == 0 } : nil
                    return Note(written: name.map { Written(step: $0.step + (key - $0.key) / 12 * 7, alter: $0.alter) } ?? note.written, place: note.place, isRight: isRight)
                })
            }
            if tells, wrong != nil, !own.isEmpty { moments.append(own.map { Note(written: $0) }) }
        }
        isIncomplete = mistakes.isEmpty && pairs.contains { $0.wrong != nil }
    }
}

/// Single notes by ear: plays a random sequence, compares it with what the keyboard sends, then goes on or repeats it.
@MainActor @Observable
final class Trainer {
    let verdict = OwnVerdict()
    /// `shown`: from a correct answer to the next question, and after a wrong one if so set; the sheet music stands then.
    enum Phase { case stopped, playing, answering, shown }

    private(set) var phase = Phase.stopped
    /// The last answer to the current question was wrong.
    private(set) var incorrect = false
    /// The notes were right, but lay in another octave.
    private(set) var isShifted = false
    /// The notes were right, but those of one moment were not down together.
    private(set) var isApart = false
    /// How much of the bars of a piece was right in the last answer.
    private(set) var share = 0.0
    private(set) var row = EarRow([Int]())
    var question: [Int] { row.notes }
    private(set) var strokes: [EarRow.Stroke] = []
    var played: [Int] { strokes.map(\.key) }
    private(set) var score = Score()
    /// The question is a note that the automatic mode brings in: playing it is no answer yet.
    var isNew: Bool { row.isNew }
    /// The new note was tried by ear: from then on it stands on the staff with its name.
    private(set) var isNamed = false
    /// The answer, from the moment that the player is asked for a verdict on it until the next question.
    private(set) var given: PlayedAnswer?
    /// The app's verdict on an answer that is whole, until the player has said something. Who leaves before that has answered all the same.
    @ObservationIgnored private var judging: (() -> OwnVerdict.Judged)?
    /// When the answer has sounded.
    @ObservationIgnored private var heard = 0.0
    /// The question that stood open when it was stopped: it comes once more, and what was counted of it stays.
    @ObservationIgnored private var kept: (row: EarRow, isNamed: Bool, isCounted: Bool)?
    /// When the keyboard's turn began; nothing once the first answer to the question was given.
    @ObservationIgnored private var asked: Double?
    /// All keys since the question came.
    @ObservationIgnored private var all: [EarRow.Stroke] = []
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

    init(_ player: Player, _ statistics: Statistics, _ course: Course) {
        (self.player, self.statistics, self.course) = (player, statistics, course)
    }

    /// Counts anew.
    func enter() {
        score = Score()
        statistics.begin(.notes)
        course.begin(SkillMap.shared.gaps(course.subject))
        EarMusic.shared.prepare(pieces: false)
    }

    /// Starts with a new question.
    func start(_ settings: Settings) {
        settle()
        if settings != self.settings { kept = nil }
        self.settings = settings
        log.notice("notes starts")
        guard settings.autoNotes || !settings.notes.isEmpty else {
            log.notice("no question: no note is chosen")
            return stop()
        }
        (row.isNew, isNamed) = (false, false)
        phase = .playing
        incorrect = false
        (strokes, given) = ([], nil)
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

    func stop() {
        if phase != .stopped { log.notice("notes stops") }
        settle()
        task?.cancel()
        player.stop()
        if phase == .playing && isAsked || phase == .answering { kept = (row, isNamed, phase == .answering && asked == nil) }
        (phase, incorrect, row.isNew, isNamed, row.isGiven, isAsked, given) = (.stopped, false, false, false, false, false, nil)
    }

    private func settle() {
        verdict.drop()
        // Bars of a piece that were hardly begun are no answer.
        if row.isPiece, 2 * strokes.count < question.count { judging = nil }
        _ = judging?()
    }

    /// A question is open: it sounds or waits for its answer.
    var isAttended: Bool { phase == .playing }

    /// Plays the question again; a sequence is then answered from its first note.
    func replay() {
        guard phase == .answering, !verdict.isOpen else { return }
        log.notice("question played again")
        task?.cancel()
        strokes = []
        sound()
    }

    func key(_ note: Int, _ down: Bool) {
        guard phase == .answering, !verdict.isOpen else {
            if down { log.notice("no effect \(note): notes is \("\(self.phase)", privacy: .public)") }
            return
        }
        if !down {
            if let index = strokes.lastIndex(where: { $0.key == note && $0.up == nil }) { strokes[index].up = strokes.count }
            if let index = all.lastIndex(where: { $0.key == note && $0.up == nil }) { all[index].up = all.count }
            // Bars of a piece are over when nothing comes any more, however they went.
            if asks, row.isPiece, !strokes.isEmpty, strokes.allSatisfy({ $0.up != nil }) { run { try await pause(2); self.askVerdict() } }
            return
        }
        if strokes.isEmpty {
            // An answer need not wait for the replay of a question that was heard before.
            task?.cancel()
            (incorrect, isShifted, isApart) = (false, false, false)
        }
        // The verdict had been asked for, and the answer goes on.
        (judging, given) = (nil, nil)
        strokes.append(.init(key: note, on: now))
        all.append(.init(key: note))
        if asks {
            task?.cancel()
            return strokes.count == question.count ? askVerdict() : ()
        }
        // After a wrong answer the right one counts wherever it begins.
        if asked == nil, all.count >= question.count {
            let before = all.count - question.count, last = all[before...].map { EarRow.Stroke(key: $0.key, up: $0.up.map { $0 - before }) }
            if row.judge(last).isRight { strokes = last }
        }
        guard strokes.count == question.count else {
            // Bars of a piece may lack some notes: once enough is right, they are over when nothing comes any more.
            if row.isPiece, row.judge(strokes).isRight { run { try await pause(2); self.answered() } }
            return
        }
        answered()
    }

    private var asks: Bool { settings.asksVerdict(course.subject) && !isNew }

    /// The answer has as many notes as the question, or has come to its end.
    private func answered() {
        let right = judge(asked.map { now - $0 }).isRight
        if isNew {
            let byEar = right && !isNamed
            isNamed = true
            if right {
                course.shown("\(question[0])")
                phase = .shown
            } else {
                strokes = []
            }
            return run {
                try await pause(self.settings.spacing)
                if !right || byEar { self.sound() }
                // Found by ear: it sounds once more with its name.
                if byEar { try await pause(self.times.end + self.settings.spacing) }
                if right { try await self.ask() }
            }
        }
        run {
            try await pause(self.settings.spacing)
            if self.phase == .shown {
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

    /// The app's verdict, and what it counts for: whether the answer was right.
    private func judge(_ seconds: Double?) -> EarRow.Verdict {
        let judged = row.judge(strokes), right = judged.isRight
        log.notice("played \(self.played, privacy: .public) correct=\(right)")
        (incorrect, isShifted, isApart, share) = (!right, judged.isShifted, judged.isApart, judged.share)
        guard !isNew else { return judged }
        // Only the first answer counts, and tells what is known: the next ones come after the question was heard again.
        if let seconds {
            course.answer(row, played, isRight: right, seconds: max(0, seconds))
            score.add(right)
            statistics.add(.notes, (row.isLine ? zip(question, played).map { ("\($0)", $0 == $1) } : zip(question, judged.hits).map { ("\($0)", $1) }).dropFirst(row.isGiven && question.count > 1 ? 1 : 0).map { $0 })
        }
        asked = nil
        statistics.notes.add(NoteLog.Answer(kind: "ear", notes: question, chord: EarRow.isTogether(row.item) ? row.item : nil, played: played, velocities: statistics.notes.velocities(played),
                                            right: right, seconds: seconds, automatic: settings.autoNotes))
        if right || settings.showAnswer { phase = .shown } else { strokes = [] }
        return judged
    }

    /// The answer is whole, and the player says first how it went. One note alone is not shown: it would tell.
    private func askVerdict() {
        guard phase == .answering, let last = strokes.last else { return }
        task?.cancel()
        let row = row, groups = row.gathered(strokes), seconds = asked.map { last.on - $0 }, marks = strokes.count > 1
        var own = PlayedAnswer(groups.map { $0.map { Written(key: $0) } })
        if marks { given = own }
        judging = { [self] in
            judging = nil
            let judged = judge(seconds)
            own.judge(row.pairs(groups, judged), row.moments, tells: phase == .shown)
            given = own
            // Of bars of a piece most is enough: then what is red is there to be read.
            return .init(isCorrect: judged.isRight, mistakes: judged.isRight ? [] : own.mistakes, hasMore: judged.isRight && !own.mistakes.isEmpty)
        }
        verdict.ask(course.subject, settings, .init(marks: marks, goesOn: row.isPiece, places: { own.places($0) }, judge: { [self] in
            let judged = judging!()
            heard = 0
            if phase == .shown, incorrect || settings.repeatCorrect {
                sound()
                heard = now + times.end + settings.spacing
            }
            return judged
        }, goOn: { [self] in
            run {
                guard self.phase == .shown else {
                    self.given = nil
                    return self.sound()
                }
                // A right answer sounds to its end; after a wrong one the player says when it goes on.
                if !self.incorrect { try await pause(max(0, self.heard - now)) }
                try await self.ask()
            }
        }))
    }

    /// "I don't know", in a check-up: the answer stands there and sounds, and the next question comes.
    func pass() {
        guard phase == .answering, course.isPlacing, !verdict.isOpen else { return }
        if asked != nil {
            course.pass(row.item)
            score.add(false)
            statistics.add(.notes, question.map { ("\($0)", false) })
            statistics.notes.add(NoteLog.Answer(kind: "ear", notes: question, chord: EarRow.isTogether(row.item) ? row.item : nil, played: [], velocities: [], right: false, seconds: nil, automatic: settings.autoNotes))
        }
        (asked, strokes, phase, incorrect, isShifted, isApart) = (nil, [], .shown, false, false, false)
        run {
            self.sound()
            try await pause(self.times.end + self.settings.spacing)
            try await self.ask()
        }
    }

    private func ask(_ again: (row: EarRow, isNamed: Bool, isCounted: Bool)? = nil, item: String? = nil) async throws {
        if again == nil, item == nil {
            if isOver?() == true { return stop() }
            // A message holds the work: when it is gone the page starts it again.
            if Notices.shared.gap() { return }
        }
        let item = item ?? (again == nil && settings.autoNotes ? course.next(not: question.last.map { "\($0)" }) : nil)
        if let item, isOther?(item) == true { return stop() }
        if again == nil, settings.autoNotes { try await course.readAhead() }
        kept = nil
        phase = .playing
        (strokes, given) = ([], nil)
        (incorrect, isShifted, isApart) = (false, false, false)
        isNamed = again?.isNamed ?? false
        row = again?.row ?? (settings.autoNotes ? course.question(item, after: question) : EarRow(nextQuestion(from: settings.notes, count: settings.count, after: question)))
        all = []
        log.notice("question \(self.question, privacy: .public)\(self.isNew ? " new" : "", privacy: .public) \(self.row.item, privacy: .public)")
        isAsked = true
        sound()
        if settings.autoNotes, course.wantsPieces { EarMusic.shared.prepare(pieces: true); course.lookAhead() }
        try await pause(times.lastStart)
        asked = again?.isCounted == true ? nil : now
        phase = .answering
        guard row.isTwice else { return }
        // Once more for whoever has not begun; the time counts from there.
        try await pause(times.end - times.lastStart + 1)
        log.notice("a second time")
        play()
        if asked != nil { asked = now + times.lastStart }
    }

    /// Seconds between two moments of a piece are at least those between two notes of a row.
    private var pace: Double {
        let starts = Set(row.sounds.map { ($0.on * 100).rounded() / 100 }).sorted()
        guard let last = starts.last, last > 0 else { return 1 }
        return min(1.5, max(0.5, (settings.duration + settings.spacing) * Double(starts.count - 1) / last))
    }

    private var times: (lastStart: Double, end: Double) {
        let own = player.times(row.moments.count, duration: settings.duration, spacing: settings.spacing)
        guard !row.sounds.isEmpty else { return own }
        // `perform` begins a little later.
        let late = player.times(1, duration: 0, spacing: 0).lastStart + 0.15
        return ((row.sounds.map(\.on).max() ?? 0) * pace + late, (row.sounds.map(\.off).max() ?? 0) * pace + late)
    }

    private func sound() {
        if row.isLine { log.notice("sound \(self.question, privacy: .public) duration=\(self.settings.duration) spacing=\(self.settings.spacing)") } else {
            log.notice("heard \(self.row.moments.map { $0.map { "\($0.key)" }.joined(separator: "+") }.joined(separator: " "), privacy: .public) last=\(self.times.lastStart)")
        }
        play()
    }

    private func play() {
        do {
            if row.sounds.isEmpty { try player.play(row.moments.map { $0.map(\.key) }, duration: settings.duration, spacing: settings.spacing) } else {
                let pace = pace
                try player.perform(row.sounds.map { .init(key: $0.key, on: $0.on * pace, off: $0.off * pace) })
            }
        } catch { log.error("sound failed: \(error, privacy: .public)") }
    }

    private func run(_ work: @escaping () async throws -> Void) {
        task?.cancel()
        task = Task { try? await work() }
    }
}

/// Chord training: shows a chord symbol until the keys held down are the notes of that chord, in any octave and order.
@MainActor @Observable
final class ChordTrainer {
    let verdict = OwnVerdict()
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
    /// The answer, from the moment that the player is asked for a verdict on it until the chord is asked again or the next one comes.
    private(set) var given: PlayedAnswer?
    private(set) var score = Score()
    /// The app's verdict on an answer that is whole, until the player has said something. Who leaves before that has answered all the same.
    @ObservationIgnored private var judging: (() -> OwnVerdict.Judged)?
    /// The answer that is taken as a whole: its keys, the best that stood there, its lowest key where that was the wrong one, and when the last key came down.
    @ObservationIgnored private var taken: (keys: Set<Int>, best: Judgement, low: Int?, last: Double) = ([], .open, nil, 0)
    /// When the chord has sounded.
    @ObservationIgnored private var heard = 0.0
    /// When the chord was asked; nothing once the first answer to it was given.
    @ObservationIgnored private var asked: Double?
    /// The wrong answer is counted: once, until all keys are up.
    @ObservationIgnored private var counted = false
    /// It runs. Stopped with a chord that stands open, this one comes once more, and what was counted of it stays.
    private var isOn = false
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

    func start(_ settings: Settings) {
        settle()
        let again = settings == self.settings ? kept : nil
        (self.settings, kept, isOn) = (settings, nil, true)
        log.notice("chords starts")
        task?.cancel()
        player.stop()
        held = []
        ask(again)
    }

    func stop() {
        if isOn { log.notice("chords stops") }
        settle()
        task?.cancel()
        drop()
        player.stop()
        if isOn, answer.isEmpty, let chord { kept = (chord, symbol, isNew, newWriting, help, asked == nil) } else { (chord, help) = (nil, []) }
        (isOn, correct, answer, given) = (false, nil, [], nil)
    }

    private func settle() {
        verdict.drop()
        _ = judging?()
    }

    /// A chord is open.
    var isAttended: Bool { false }

    func key(_ note: Int, _ down: Bool) {
        guard isOn else { return }
        // A key goes up: the chord was meant as it stood.
        if !down, let pending, pending.judgement == .right, !pending.rest { right() }
        if down {
            if held.isEmpty, correct == false, answer.isEmpty { (correct, isTurned) = (nil, false) }
            held.insert(note)
            pressed = true
        } else {
            held.remove(note)
            left.remove(note)
        }
        let held = self.held.subtracting(left)
        drop()
        guard let chord, pressed, !verdict.isOpen else { return }
        // Playing the notes that stand there is no answer.
        if settings.asksVerdict(course.subject), help.isEmpty, answer.isEmpty { return take(down, held, chord) }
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
        let judgement = judge(held, as: chord)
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

    private func judge(_ keys: Set<Int>, as chord: Chord) -> Judgement {
        chord.judge(keys, omissions: settings.omissions, rootless: settings.rootless, rootLowest: settings.rootLowest)
    }

    /// For the player's own verdict: the answer is all that comes down until the keys are up again. One or two notes that are let go are a search, unless
    /// two are enough for this chord.
    private func take(_ down: Bool, _ held: Set<Int>, _ chord: Chord) {
        // With so many different notes a strange one among them is a mistake.
        let strange = (0..<12).sorted { chord.written([$0]).count < chord.written([$1]).count }, least = (1...12).first { judge(Set(strange.prefix($0)), as: chord) == .wrong } ?? 3
        if down {
            fullest = max(fullest, Set(held.map { $0 % 12 }).count)
            (taken.keys, taken.last) = (fullest < least ? held : taken.keys.union(held), now)
            switch judge(held, as: chord) {
            case .right: taken.best = .right
            case .bass where taken.best != .right: (taken.best, taken.low) = (.bass, held.min())
            default: break
            }
        } else if held.isEmpty {
            if fullest >= min(3, least) { askVerdict(chord) }
            (fullest, taken) = (0, ([], .open, nil, 0))
        }
    }

    private func askVerdict(_ chord: Chord) {
        task?.cancel()
        let (all, best, low, last) = taken, keys = all.sorted(), seconds = asked.map { last - $0 }
        let strange = Set(keys.filter { chord.written([$0]).isEmpty }), right = strange.isEmpty && best == .right, turned = strange.isEmpty && best == .bass
        // Written alike whether they belong to the chord or not.
        let isFlat = chord.notes.contains { $0.alter < 0 }
        var own = PlayedAnswer([keys.map { key in
            let note = Written(key: key)
            return isFlat && note.alter > 0 ? Written(step: note.step + 1, alter: -1) : note
        }])
        given = own
        judging = { [self] in
            judging = nil
            log.notice("chord \(self.symbol, privacy: .public) \(right ? "correct" : "incorrect \(keys)", privacy: .public)\(turned ? ", the lowest note" : "", privacy: .public)")
            (correct, isTurned) = (right, turned)
            count(right, keys, seconds)
            if right { answer = chord.written(all) } else { tell(chord) }
            own.judge([(0, 0, right ? nil : turned ? low.map { [$0] } : strange)], [chord.notes], tells: !answer.isEmpty || !help.isEmpty)
            given = own
            return .init(isCorrect: right, mistakes: own.mistakes)
        }
        verdict.ask(course.subject, settings, .init(places: { own.places($0) }, judge: { [self] in
            let judged = judging!()
            heard = 0
            if !answer.isEmpty, !judged.isCorrect || settings.chordRepeat { heard = now + sound() }
            return judged
        }, goOn: { [self] in
            guard !answer.isEmpty else { return given = nil }
            task = Task {
                // A right chord sounds to its end; after a wrong one the player says when it goes on.
                if correct == true { guard (try? await pause(max(0, heard - now))) != nil else { return } }
                ask()
            }
        }))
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
        count(true, held.subtracting(left).sorted(), asked.map { now - $0 })
        answer = chord.written(held.subtracting(left))
        goOn(playing: settings.chordRepeat)
    }

    private func wrong(turned: Bool = false) {
        drop()
        guard let chord else { return }
        log.notice("chord \(self.symbol, privacy: .public) incorrect \(self.held.subtracting(self.left).sorted(), privacy: .public)\(turned ? ", the lowest note" : "", privacy: .public)")
        (correct, isTurned) = (false, turned)
        if !counted { count(false, held.subtracting(left).sorted(), asked.map { now - $0 }) }
        counted = true
        tell(chord)
        if !answer.isEmpty { goOn(playing: true) }
    }

    /// After a wrong answer: the notes of a new chord, to be played, or the right answer, if so set.
    private func tell(_ chord: Chord) {
        if isNew || newWriting != nil, settings.chordHelp { help = chord.notes } else if settings.chordShowAnswer { answer = chord.notes }
    }

    /// "I don't know", in a check-up: the notes stand there and sound, and the next chord comes.
    func pass() {
        guard isOn, course.isPlacing, answer.isEmpty, !verdict.isOpen, let chord, let item else { return }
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
    private func count(_ right: Bool, _ keys: [Int], _ seconds: Double?) {
        guard let item, help.isEmpty else { return log.notice("not counted: the notes of the chord stood there") }
        // Only the first answer counts.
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
                if playing { try await pause(sound()) }
                ask()
            } catch {}
        }
    }

    /// The answer sounds: the seconds until it has, with the pause after it.
    private func sound() -> Double {
        let keys = answer.map(\.key)
        log.notice("chord sound \(keys, privacy: .public)")
        do { try player.play([keys], duration: settings.chordDuration, spacing: 0) } catch {
            log.error("sound failed: \(error, privacy: .public)")
        }
        return player.times(1, duration: settings.chordDuration, spacing: 0).end + settings.chordSpacing
    }

    private func ask(_ again: (chord: Chord, symbol: String, isNew: Bool, newWriting: String?, help: [Written], isCounted: Bool)? = nil) {
        if again == nil, isOver?() == true {
            chord = nil
            return stop()
        }
        // A message holds the work: when it is gone the page starts it again.
        if again == nil, Notices.shared.gap() { return }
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
        (answer, given) = ([], nil)
        pressed = false
        (fullest, taken) = (0, ([], .open, nil, 0))
        counted = false
        left = held.filter { chord?.pitchClasses.contains($0 % 12) != true }
        asked = again?.isCounted == true ? nil : now
        log.notice("chord \(self.chord == nil ? "-" : self.symbol, privacy: .public) asked \(self.item ?? "", privacy: .public)")
        if chord == nil { log.error("no chord to ask: \(self.settings.autoChords ? "chosen by the course" : self.settings.byFrequency ? "the \(self.settings.frequentCount) most frequent" : "\(self.settings.chords.count) kinds on \(self.settings.roots.count) roots", privacy: .public)") }
        guard isNew || newWriting != nil, settings.chordHelp, help.isEmpty else { return }
        task = Task {
            do {
                try await pause(settings.chordHelpAfter)
                // An answer that has begun is taken whole.
                while !taken.keys.isEmpty { try await pause(0.1) }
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
