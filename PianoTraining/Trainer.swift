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
    let verdict = OwnVerdict()
    /// `told`: after a second wrong answer the right one stands there and sounds, and is played. `shown`: from a right answer to the next question.
    enum Phase { case stopped, playing, answering, told, shown }
    /// So long there is for playing the answer that stands there: "gives you two seconds to play it yourself".
    static let answer = 2.0
    /// So long a second wrong answer stands there at least before the right one does, and so long at most its keys may sound on.
    static let lifting = 0.3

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
    /// So many half steps above the question they were struck, on a keyboard on which that does not count.
    @ObservationIgnored private var octaves = 0
    private(set) var score = Score()
    /// The question is a note that the automatic mode brings in: playing it is no answer yet.
    var isNew: Bool { row.isNew }
    /// The new note was found: its name is told.
    private(set) var isNamed = false
    /// What was played last, until the next try, and whether it was right: all that the page shows; and the same by the moments in which it was struck.
    var tried: [(key: Int, isRight: Bool)] { tries.flatMap(\.self) }
    private(set) var tries: [[(key: Int, isRight: Bool)]] = []
    /// The answer, from the moment that the player is asked for a verdict on it until the next question.
    private(set) var given: PlayedAnswer?
    /// The app's verdict on an answer that is whole, until the player has said something. Who leaves before that has answered all the same.
    @ObservationIgnored private var judging: (() -> OwnVerdict.Judged)?
    /// When the answer has sounded.
    @ObservationIgnored private var heard = 0.0
    /// What to say of a question that stood open and went, as the settings no longer ask for it; until the next key.
    var gone: String?
    private(set) var isOut = false
    /// The question that stood open when it was stopped: it comes once more, and what was counted of it stays.
    @ObservationIgnored private var kept: (row: EarRow, isCounted: Bool)?
    /// A question waits that had a wrong answer.
    var isMissed: Bool { kept?.isCounted == true }
    /// When the keyboard's turn began; nothing once the first answer to the question was given.
    @ObservationIgnored private var asked: Double?
    /// So many answers to it were wrong.
    @ObservationIgnored private var misses = 0
    /// From a wrong answer until the question is heard again: what is right counts at once, and what is wrong is no further mistake.
    @ObservationIgnored private var searches = false
    @ObservationIgnored private var hands = KeysDown()
    @ObservationIgnored private let counts = AfterPicture()
    /// Until then a key belongs to the answer that stood there before.
    @ObservationIgnored private var early = -Double.infinity
    /// An answer stood there and was not played, and the question after it is not open yet. Handed on where the other trainer asks that one.
    @ObservationIgnored var isUnplayed = false
    /// All keys since the question came.
    @ObservationIgnored private var all: [EarRow.Stroke] = []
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
    @ObservationIgnored var onEmpty: (() -> Void)?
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
        EarMusic.shared.prepare(pieces: false)
    }

    /// The settings were changed: the open question stays, unless they no longer ask for it. It comes once more where the player's own verdict was switched on or off.
    func adopt(_ settings: Settings) {
        guard settings != self.settings else { return }
        course.adopt(settings)
        let runs = phase != .stopped, stays = question.isEmpty || stays(row, settings) && settings.asksVerdict(course.subject) == self.settings.asksVerdict(course.subject)
        if runs, !stays { stop() }
        take(settings)
        if runs, !stays { start(settings) }
    }

    private func take(_ settings: Settings) {
        if let own = kept, !stays(own.row, settings) {
            say(own.row.notes, settings)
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
        let stays = stays(EarRow(row.notes), settings)
        if !stays { say(row.notes, settings) }
        self.settings = settings
        return stays
    }
    /// Starts with a new question, or with the one that stood open.
    func start(_ settings: Settings) {
        settle()
        kept = kept ?? open
        take(settings)
        log.notice("notes starts")
        guard settings.autoNotes || !settings.notes.isEmpty else {
            log.notice("no question: no note is chosen")
            return stop()
        }
        (row.isNew, isNamed, isAsked, tries) = (false, false, false, [])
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

    /// The other trainer is done with its question: the next one.
    func goOn(_ settings: Settings) {
        self.settings = settings
        run { try await self.ask() }
    }

    func stop() {
        if phase != .stopped { log.notice("notes stops") }
        settle()
        if open != nil, asked != nil, left != question { leave("not answered"); left = question }
        task?.cancel()
        hush()
        kept = open ?? kept
        (phase, incorrect, row.isNew, isNamed, row.isGiven, isAsked, given, isUnplayed) = (.stopped, false, false, false, false, false, nil, false)
    }

    /// What was heard and not answered stands in the record, too; on a page that is left and opened again only once.
    private func leave(_ how: String) {
        statistics.notes.add(NoteLog.Left(training: course.subject.rawValue, how: how, notes: question, chord: EarRow.isTogether(row.item) ? row.item : nil, source: row.source, says: row.title, automatic: settings.autoNotes))
    }
    @ObservationIgnored private var left: [Int]?

    private func settle() {
        defer { counts.settle() }
        counts.settle()
        if isOut { (isOut, gone) = (false, nil) }
        verdict.drop()
        // Bars of a piece that were hardly begun are no answer.
        if row.isPiece, 2 * strokes.count < question.count { judging = nil }
        judging?().count(nil)
    }

    /// What stands open.
    private var open: (row: EarRow, isCounted: Bool)? { phase == .playing && isAsked || isAnswering ? (row, isAnswering && asked == nil) : nil }
    /// The keys are an answer, or play the one that stands there.
    private var isAnswering: Bool { phase == .answering || phase == .told }

    /// It could be asked with these settings, too.
    private func stays(_ row: EarRow, _ settings: Settings) -> Bool {
        guard settings.room == self.settings.room else { return false }
        let question = row.notes
        if EarRow.isTogether(row.item) { return settings.autoNotes == self.settings.autoNotes && (settings.autoNotes ? course.asks(row.item) : settings.rowItems.contains(row.item)) }
        return settings.autoNotes == self.settings.autoNotes && (settings.autoNotes ? question.allSatisfy { course.asks("\($0)") } && (question.count == 1 || course.asks("x\(question.count)")) : question.count == settings.count && question.allSatisfy(settings.notes.contains))
    }

    /// A question is open: it sounds or waits for its answer.
    var isAttended: Bool { phase == .playing }

    var turn: Turn? { phase == .stopped || verdict.isOpen ? nil : phase == .playing || isSounding ? .listen : isAnswering ? .play : nil }

    /// Plays the question again; a sequence is then answered from its first note.
    func replay() {
        guard isAnswering, !verdict.isOpen else { return }
        log.notice("question played again")
        task?.cancel()
        (strokes, searches) = ([], false)
        sound()
        if phase == .told { awaitKeys(after: times.end) }
    }

    func key(_ note: Int, _ down: Bool) {
        hands.key(note, down)
        guard isAnswering, !down || now >= early, !verdict.isOpen else {
            if down {
                log.notice("no effect \(note): notes is \("\(self.phase)", privacy: .public)")
                if turn == .listen { strays += 1 }
            }
            return
        }
        if !down {
            let note = note - octaves
            if let index = strokes.lastIndex(where: { $0.key == note && $0.up == nil }) { strokes[index].up = strokes.count }
            if let index = all.lastIndex(where: { $0.key == note && $0.up == nil }) { all[index].up = all.count }
            // Bars of a piece are over when nothing comes any more, however they went.
            if asks, phase == .answering, row.isPiece, !strokes.isEmpty, strokes.allSatisfy({ $0.up != nil }) { run { try await pause(2); self.askVerdict() } }
            return
        }
        if gone != nil { gone = nil }
        if strokes.isEmpty, !searches {
            // An answer need not wait for the end of what is heard.
            task?.cancel()
            if isSounding { hush() }
            (incorrect, isShifted, isApart, tries) = (false, false, false, [])
        }
        // The verdict had been asked for, and the answer goes on.
        (judging, given) = (nil, nil)
        findOctave(note)
        let note = note - octaves
        strokes.append(.init(key: note, on: now))
        all.append(.init(key: note, on: now))
        if asks, phase == .answering {
            // Its colour would tell before the player's own verdict.
            task?.cancel()
            return strokes.count == question.count ? askVerdict() : ()
        }
        // After a wrong answer the right one counts wherever it begins.
        if asked == nil, all.count >= question.count {
            let before = all.count - question.count, last = all[before...].map { EarRow.Stroke(key: $0.key, up: $0.up.map { $0 - before }, on: $0.on) }
            if row.judge(last).isRight { strokes = last }
        }
        show()
        if phase == .told { return copied() }
        if searches, strokes.count < question.count || !row.judge(strokes).isRight { return strokes = [] }
        guard strokes.count == question.count else {
            // Bars of a piece may lack some notes: once enough is right, they are over when nothing comes any more.
            if row.isPiece, row.judge(strokes).isRight { run { try await pause(2); self.answered() } }
            return
        }
        answered()
    }

    /// On few keys only the tones count: all of them as far away as those of the first moment, which come in any order.
    private func findOctave(_ note: Int) {
        guard strokes.count < row.moments.first?.count ?? 0 else { return }
        guard !settings.room.hasOctaves(question) else { return octaves = 0 }
        let first = row.moments[0].map(\.key), struck = strokes.map { $0.key + octaves } + [note]
        let next = (0...8).map { 12 * ($0 % 2 == 0 ? $0 / 2 : -($0 + 1) / 2) }.first { by in struck.allSatisfy { first.contains($0 - by) } } ?? 12 * Int((Double(struck[0] - first[0]) / 12).rounded())
        let off = octaves - next
        func moved(_ all: some Sequence<EarRow.Stroke>) -> [EarRow.Stroke] { all.map { .init(key: $0.key + off, up: $0.up, on: $0.on) } }
        if off != 0 { (strokes, all) = (moved(strokes), all.dropLast(strokes.count) + moved(all.suffix(strokes.count))) }
        octaves = next
    }

    private var asks: Bool { settings.asksVerdict(course.subject) }

    /// Puts what was played on the page, each key right or wrong. Of what sounds together right is what belongs there by now.
    private func show() {
        let fits = row.isLine ? strokes.indices.map { $0 < question.count && strokes[$0].key == question[$0] } : row.judge(strokes).fits
        var at = 0
        tries = row.gathered(strokes).map { keys in
            defer { at += keys.count }
            return keys.indices.map { (keys[$0], fits[at + $0]) }
        }
    }

    /// The answer has as many notes as the question, or has come to its end.
    private func answered() {
        searches = false
        let played = played, seconds = asked.map { now - $0 }, judged = judge(), right = judged.isRight
        count(right, hits(judged, played), played, seconds)
        if isNew {
            name(right)
            return run {
                try await pause(self.settings.spacing)
                self.sound()
                guard right else { return }
                // Found by ear: it sounds once more with its name.
                try await pause(self.times.end + self.settings.spacing)
                try await self.rest()
                try await self.ask()
            }
        }
        if !right { return again() }
        run {
            if self.settings.repeatCorrect {
                try await pause(self.settings.spacing)
                self.sound()
                try await pause(self.times.end + self.settings.spacing)
            }
            try await self.rest()
            try await self.ask()
        }
    }

    /// The next question comes so long after the last key was let go, or after `time`.
    private func rest(from time: Double = -.infinity) async throws { try await restAfterKeys(settings.nextAfter, from: time) { self.hands } }

    /// "if you get it wrong, it replays the question note. then you replay a note … if wrong again, it replays the question note, showing the musical notation".
    private func again() {
        searches = true
        run {
            let end = now + max(self.settings.spacing, Self.lifting)
            try await pause(self.settings.spacing)
            while now < end - 0.001, self.misses > 1 || !self.hands.down.isEmpty { try await pause(min(0.02, end - now)) }
            self.searches = false
            self.misses > 1 ? self.tell() : self.sound()
        }
    }

    /// The answer stands there and sounds, and then it is played.
    private func tell() {
        (phase, strokes, all, tries, given, isShifted, isApart) = (.told, [], [], [], nil, false, false)
        sound()
        awaitKeys(after: times.end)
    }

    /// The time for it, from the end of the sound and from each key on; then the next question comes all the same.
    private func awaitKeys(after length: Double = 0) {
        run {
            try await pause(length + Self.answer)
            log.notice("the answer was not played")
            try await self.rest(from: now)
            try await self.ask()
        }
    }

    /// A key of the answer that stands there. What is wrong is no mistake any more: it can be played until it is right.
    private func copied() {
        let isWhole = strokes.count >= question.count
        guard isWhole || row.isPiece, row.judge(strokes).isRight else {
            if isWhole { strokes = [] }
            return awaitKeys()
        }
        log.notice("the answer was played")
        phase = .shown
        run {
            try await self.rest()
            try await self.ask()
        }
    }

    /// What stands on the staff: what was played, each key right or wrong; once the answer is told that one, and on it what was played.
    var staff: [[(note: Written, isRight: Bool?)]] {
        guard isAnswerTold else { return tries.isEmpty && row.isGiven ? [[(row.moments[0][0], nil)]] : tries.map { $0.map { (Written(key: $0.key), $0.isRight) } } }
        return row.moments.enumerated().map { at, notes in
            let struck = tries.indices.contains(at) ? tries[at] : []
            return notes.map { note in (note, struck.contains { $0.key == note.key } ? true : nil) } + struck.filter { key in !notes.contains { $0.key == key.key } }.map { (Written(key: $0.key), false) }
        }
    }
    /// The answer stands there, until the next question.
    private var isAnswerTold: Bool { phase == .told || phase == .shown && misses > 1 }

    /// A new note was tried, and has its name once it was found.
    private func name(_ right: Bool) {
        isNamed = right
        if right { phase = .shown } else { strokes = [] }
    }

    /// The app's verdict: whether the answer was right.
    private func judge() -> EarRow.Verdict {
        let judged = row.judge(strokes), right = judged.isRight
        log.notice("played \(self.played, privacy: .public) correct=\(right)")
        (incorrect, isShifted, isApart, share) = (!right, judged.isShifted, judged.isApart, judged.share)
        guard !isNew else { return judged }
        if right { phase = .shown } else { (strokes, misses) = ([], misses + 1) }
        return judged
    }

    /// Which notes of the question came: in a row each in its place.
    private func hits(_ judged: EarRow.Verdict, _ played: [Int]) -> [Bool] { row.isLine ? zip(question, played).map { $0 == $1 } : judged.hits }

    /// What an answer counts for. A new note is known by its name from now on.
    private func count(_ right: Bool, _ hits: [Bool], _ played: [Int], _ seconds: Double?) {
        guard !isNew else {
            if right { course.shown("\(question[0])") }
            return
        }
        // Only the first answer counts, and tells what is known: the next ones come after the question was heard again.
        asked = nil
        let row = row, question = question, isAutomatic = settings.autoNotes, velocities = statistics.notes.velocities(played.map { $0 + octaves })
        counts.put { [self] in
            if let seconds {
                // Of a row each note counts, by what was played for it.
                course.answer(row, row.isLine ? zip(zip(question, played), hits).map { $1 ? $0.0 : $0.1 == $0.0 ? -1 : $0.1 } : played, isRight: right, seconds: max(0, seconds))
                score.add(right)
                statistics.add(.notes, zip(question, hits).map { ("\($0)", $1) }.dropFirst(row.isGiven && question.count > 1 ? 1 : 0).map { $0 })
            }
            statistics.notes.add(NoteLog.Answer(kind: "ear", notes: question, chord: EarRow.isTogether(row.item) ? row.item : nil, played: played, velocities: velocities,
                                                right: right, seconds: seconds, automatic: isAutomatic, source: row.source, says: row.title))
        }
    }

    /// The answer is whole, and the player says first how it went. One note alone is not shown: it would tell.
    private func askVerdict() {
        guard phase == .answering, let last = strokes.last else { return }
        task?.cancel()
        let row = row, groups = row.gathered(strokes), played = played, seconds = asked.map { last.on - $0 }, marks = strokes.count > 1
        var own = PlayedAnswer(groups.map { $0.map { Written(key: $0) } })
        if marks { given = own }
        judging = { [self] in
            judging = nil
            let judged = judge(), hits = hits(judged, played)
            if isNew { name(judged.isRight) }
            own.judge(row.pairs(groups, judged), row.moments, tells: false)
            given = own
            // Of bars of a piece most is enough: then what is red is there to be read.
            return .init(isCorrect: judged.isRight, mistakes: judged.isRight ? [] : own.mistakes, hasMore: judged.isRight && !own.mistakes.isEmpty, count: { [self] mine in
                guard let mine else { return count(judged.isRight, hits, played, seconds) }
                // Of a row the notes in the places that were marked are wrong, of a chord those that were marked; where that is none of them all of it.
                let all = groups.joined().map { $0 }, places = mine.marks.compactMap(\.note), wrong = question.indices.filter { note in places.contains { row.isLine ? $0 == note : all[$0] == question[note] } }
                count(mine.isCorrect, question.indices.map { mine.isCorrect || !wrong.isEmpty && !wrong.contains($0) }, played, seconds)
                (phase, incorrect, heard) = (.shown, !mine.isCorrect, 0)
            })
        }
        // A new note that was found by ear sounds once more with its name.
        let isHeard = isNew || settings.repeatCorrect
        verdict.ask(course.subject, settings, .init(marks: marks, goesOn: row.isPiece, places: { own.places($0) }, judge: { [self] in
            let judged = judging!()
            heard = 0
            if phase == .shown, incorrect || isHeard {
                sound()
                heard = now + times.end + settings.spacing
            }
            return judged
        }, goOn: { [self] in
            run {
                guard self.phase == .shown else {
                    self.given = nil
                    return self.misses > 1 ? self.tell() : self.sound()
                }
                // A right answer sounds to its end; after a wrong one the player says when it goes on.
                if !self.incorrect { try await pause(max(0, self.heard - now)) }
                try await self.rest()
                try await self.ask()
            }
        }))
    }

    /// The question is left, and the next one comes. Nothing of it counts. `level`: it was too easy or too hard, and what comes next goes by that (Levels.swift).
    func skip(_ level: Level? = nil) {
        if isCheckUp {
            guard verdict.yields() else { return }
            return level == .easy ? tooEasy() : pass()
        }
        guard phase != .stopped, !question.isEmpty else { return }
        counts.settle()
        log.notice("notes \(self.question, privacy: .public) \(level?.rawValue ?? "skipped", privacy: .public)")
        // Once it was answered it is not left.
        if asked != nil { leave(level.how) }
        if let level {
            let item = item, undo = course.wayBack()
            var said = course.say(level, of: item)
            if !settings.autoNotes, let own = course.swaps.put(said, course) { said.next = own }
            statistics.note(said, course)
            course.tell(said) { [weak self] in
                undo()
                self?.course.wanted = item
                self?.skip()
            }
        }
        verdict.drop()
        hush()
        (asked, isAsked, judging, strokes, tries, incorrect, isShifted, isApart, phase) = (nil, false, nil, [], [], false, false, false, .playing)
        run { try await self.ask() }
    }
    var isCheckUp: Bool { settings.autoNotes && course.isPlacing }
    /// As the course names it; of what is chosen by hand the note, or the number of them.
    private var item: String { !row.item.isEmpty ? row.item : question.count > 1 ? "x\(question.count)" : "\(question[0])" }

    /// In a check-up it is as good as a right answer, and the next question comes.
    private func tooEasy() {
        guard isOpen else { return }
        course.pass(item, isEasy: true)
        hush()
        (asked, isAsked, judging, strokes, tries, incorrect, isShifted, isApart, phase) = (nil, false, nil, [], [], false, false, false, .playing)
        run { try await self.ask() }
    }

    /// It sounds or waits for its answer.
    var isOpen: Bool { (phase == .answering || phase == .playing && isAsked) && !verdict.isOpen }

    /// "I don't know": the answer sounds, and the next question comes. It counts as a miss.
    func pass() {
        guard isOpen else { return }
        if isNew { course.shown("\(question[0])") } else if asked != nil {
            if course.isPlacing { course.pass(row.item) } else { course.answer(row, question.map { _ in -1 }, isRight: false, seconds: 0) }
            score.add(false)
            statistics.add(.notes, question.map { ("\($0)", false) })
            statistics.notes.add(NoteLog.Answer(kind: "ear", notes: question, chord: EarRow.isTogether(row.item) ? row.item : nil, played: [], velocities: [], right: false, seconds: nil, automatic: settings.autoNotes, source: row.source, says: row.title))
        }
        // What was played before is no answer any more.
        (asked, judging, strokes, tries, phase, incorrect, isShifted, isApart) = (nil, nil, [], [], .shown, false, false, false)
        hush()
        run {
            self.sound()
            try await pause(self.times.end + self.settings.spacing)
            try await self.rest()
            try await self.ask()
        }
    }

    private func ask(_ again: (row: EarRow, isCounted: Bool)? = nil, item: String? = nil) async throws {
        counts.settle()
        if phase == .told || phase == .shown && tries.isEmpty { isUnplayed = true }
        if again == nil, item == nil {
            if isOver?() == true { return stop() }
            // A message holds the work: when it is gone the page starts it again.
            if Notices.shared.gap() { return }
        }
        if settings.autoNotes, course.isEmpty {
            settle()   // what waits for its verdict is judged against its own question
            row = EarRow([Int]())
            stop()
            (isOut, gone) = (true, nothingToAsk)
            onEmpty?()
            return
        }
        let item = item ?? (again == nil && settings.autoNotes ? course.next(not: question.last.map { "\($0)" }) : nil)
        if let item, isOther?(item) == true { return stop() }
        if again == nil { try await course.readAhead() }
        let next = again?.row ?? (settings.autoNotes ? course.question(item, after: question) : course.row(after: question))
        // What is heard at once, in both hands or out of a piece has no beat of the page.
        if next.isLine, next.notes.count > 1, !EarRow.isTogether(next.item), onRow?(Question(row: next.notes), false) == true {
            (phase, row) = (.stopped, next)
            return stop()
        }
        kept = nil
        phase = .playing
        (strokes, given) = ([], nil)
        (incorrect, isShifted, isApart, isNamed, tries) = (false, false, false, false, [])
        // One that comes once more had a wrong answer before: this is its second try.
        (misses, searches, hands) = (again?.isCounted == true ? 1 : 0, false, KeysDown())
        row = next
        all = []
        log.notice("question \(self.question, privacy: .public)\(self.isNew ? " new" : "", privacy: .public) \(self.row.item, privacy: .public)")
        isAsked = true
        asked = again?.isCounted == true ? nil : now
        sound()
        if course.wantsPieces { EarMusic.shared.prepare(pieces: true); course.lookAhead() }
        try await pause(times.lastStart)
        if asked != nil { asked = now }
        early = isUnplayed ? now + KeysDown.reaction : -.infinity
        isUnplayed = false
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

    /// Where the question sounds: on few keys, where any octave is right, on those as they are now.
    private var place: (Int) -> Int { settings.room.hasOctaves(question) ? { $0 } : settings.room.lying(question) }

    private func sound() {
        if row.isLine { log.notice("sound \(self.question.map(self.place), privacy: .public) duration=\(self.settings.duration) spacing=\(self.settings.spacing)") } else {
            log.notice("heard \(self.row.moments.map { $0.map { "\(self.place($0.key))" }.joined(separator: "+") }.joined(separator: " "), privacy: .public) last=\(self.times.lastStart)")
        }
        play()
    }

    private func play() {
        do {
            let place = place
            if row.sounds.isEmpty { try player.play(row.moments.map { $0.map { place($0.key) } }, duration: settings.duration, spacing: settings.spacing) } else {
                let pace = pace
                try player.perform(row.sounds.map { .init(key: place($0.key), on: $0.on * pace, off: $0.off * pace) })
            }
        } catch { log.error("sound failed: \(error, privacy: .public)") }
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
        task = Task {
            // Broken off before its first step: nothing of it is heard.
            guard !Task.isCancelled else { return }
            try? await work()
        }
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
    /// What to say of a question that stood open and went, as the settings no longer ask for it; until the next key.
    private(set) var gone: String?
    private(set) var isOut = false
    /// It runs. Stopped with a chord that stands open, this one comes once more, and what was counted of it stays.
    private var isOn = false
    @ObservationIgnored private var kept: (chord: Chord, symbol: String, isNew: Bool, newWriting: String?, help: [Written], isCounted: Bool)?
    /// Keys still down from the chord before that the new one does not have; they are no answer to it.
    @ObservationIgnored private var left: Set<Int> = []
    /// Until then a key belongs to the answer that stood there before.
    @ObservationIgnored private var early = -Double.infinity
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
    @ObservationIgnored var onEmpty: (() -> Void)?

    init(_ player: Player, _ statistics: Statistics, _ course: Course) {
        (self.player, self.statistics, self.course) = (player, statistics, course)
    }

    /// Counts anew.
    func enter() {
        score = Score()
        statistics.begin(.chords)
        course.begin(SkillMap.shared.gaps(course.subject))
    }

    /// The settings were changed: the open chord stays, unless they no longer ask for it, or comes once more as in `Trainer`.
    func adopt(_ settings: Settings) {
        guard settings != self.settings else { return }
        course.adopt(settings)
        let runs = isOn && chord.map { stays($0, symbol, settings) && settings.asksVerdict(course.subject) == self.settings.asksVerdict(course.subject) } == false
        if runs { stop() }
        if let own = kept, !stays(own.chord, own.symbol, settings) {
            log.notice("the open chord \(own.symbol, privacy: .public) goes: \(settings.changes(since: self.settings), privacy: .public)")
            gone = "“\(own.symbol)” is gone: the new settings ask for something else."
            (kept, chord, help) = (nil, nil, [])
        }
        self.settings = settings
        if runs { start(settings) }
    }

    func start(_ settings: Settings) {
        settle()
        let again = (kept ?? open).flatMap { stays($0.chord, $0.symbol, settings) ? $0 : nil }
        (self.settings, kept, isOn) = (settings, nil, true)
        log.notice("chords starts")
        task?.cancel()
        player.stop()
        held = []
        ask(again)
    }

    /// Nothing of what is chosen can be asked, and the page says so.
    private func end() {
        (chord, isOn) = (nil, false)
        (isOut, gone) = (true, nothingToAsk)
        onEmpty?()
    }

    func stop() {
        if isOn { log.notice("chords stops") }
        settle()
        task?.cancel()
        drop()
        player.stop()
        if let open { kept = open } else { (chord, help) = (nil, []) }
        (isOn, correct, answer, given) = (false, nil, [], nil)
    }

    private func settle() {
        if isOut { (isOut, gone) = (false, nil) }
        verdict.drop()
        judging?().count(nil)
    }

    private var open: (chord: Chord, symbol: String, isNew: Bool, newWriting: String?, help: [Written], isCounted: Bool)? { isOn && answer.isEmpty ? chord.map { ($0, symbol, isNew, newWriting, help, asked == nil) } : nil }

    /// It could be asked with these settings, too, and written like this.
    private func stays(_ chord: Chord, _ symbol: String, _ settings: Settings) -> Bool {
        guard settings.autoChords == self.settings.autoChords, settings.otherWritings > 0 || symbol == Chord(root: chord.root, type: chord.type, bass: chord.bass).symbol else { return false }
        if settings.autoChords { return course.asks(chord.id) }
        return settings.byFrequency ? settings.frequent.prefix(settings.frequentCount).contains { $0.id == chord.id } : settings.roots.contains(chord.root) && settings.chords.contains(chord.type)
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
            if now < early { left.insert(note) }
            pressed = true
        } else {
            held.remove(note)
            left.remove(note)
        }
        let held = self.held.subtracting(left)
        drop()
        guard let chord, pressed, !verdict.isOpen else { return }
        if settings.asksVerdict(course.subject), answer.isEmpty { return take(down, held, chord) }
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
            let isOpen = !help.isEmpty
            if right { answer = chord.written(all) } else { tell(chord) }
            own.judge([(0, 0, right ? nil : turned ? low.map { [$0] } : strange)], [chord.notes], tells: !answer.isEmpty || !help.isEmpty)
            given = own
            return .init(isCorrect: right, mistakes: own.mistakes, count: { [self] mine in
                count(mine?.isCorrect ?? right, keys, seconds, isOpen: isOpen)
                if let mine { (correct, answer, heard) = (mine.isCorrect, chord.notes, 0) }
            })
        }
        verdict.ask(course.subject, settings, .init(counts: help.isEmpty, places: { own.places($0) }, judge: { [self] in
            let judged = judging!()
            heard = 0
            if !answer.isEmpty, !judged.isCorrect || settings.chordRepeat { heard = now + sound() }
            return judged
        }, goOn: { [self] in
            guard !answer.isEmpty else { return given = nil }
            task = Task {
                guard !Task.isCancelled else { return }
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

    /// Its notes, on the keys that there are.
    private func lying(_ chord: Chord) -> [Written] { settings.room.lying(chord.notes) }

    /// After a wrong answer: the notes of a new chord, to be played, or the right answer, if so set.
    private func tell(_ chord: Chord) {
        if isNew || newWriting != nil, settings.chordHelp { help = lying(chord) } else if settings.chordShowAnswer { answer = lying(chord) }
    }

    /// The chord is left, and the next one comes. Nothing of it counts. `level`: it was too easy or too hard, and what comes next goes by that (Levels.swift).
    func skip(_ level: Level? = nil) {
        if isCheckUp {
            guard verdict.yields() else { return }
            return level == .easy ? tooEasy() : pass()
        }
        guard isOn, let chord else { return }
        log.notice("chord \(chord.id, privacy: .public) \(level?.rawValue ?? "skipped", privacy: .public)")
        if asked != nil { statistics.notes.add(NoteLog.Left(training: course.subject.rawValue, how: level.how, chord: chord.id, symbol: symbol, automatic: settings.autoChords)) }
        if let level {
            let undo = course.wayBack(), said = course.say(level, of: chord.id)
            if !settings.autoChords, course.swaps.put(said, course) != nil { brought = said.next }
            statistics.note(said, course)
            course.tell(said) { [weak self] in
                undo()
                self?.course.wanted = chord.id
                self?.brought = chord.id
                self?.skip()
            }
        }
        verdict.drop()
        task?.cancel()
        drop()
        player.stop()
        // Where a message holds the next one, this one does not come again.
        (asked, judging, correct, isTurned, answer) = (nil, nil, nil, false, lying(chord))
        ask()
    }
    var isCheckUp: Bool { settings.autoChords && course.isPlacing }
    /// The chord that comes next where they are chosen by hand.
    @ObservationIgnored private var brought: String?

    /// In a check-up it is as good as a right answer, and the next chord comes.
    private func tooEasy() {
        guard isOpen, let item else { return }
        course.pass(item, isEasy: true)
        task?.cancel()
        drop()
        player.stop()
        (asked, judging, correct, isTurned) = (nil, nil, nil, false)
        ask()
    }

    /// A chord waits for its answer, which can be shown.
    var isOpen: Bool { isOn && chord != nil && answer.isEmpty && !verdict.isOpen }

    /// "I don't know": the notes stand there and sound, and the next chord comes. It counts as a miss.
    func pass() {
        guard isOpen, let chord, let item else { return }
        drop()
        if asked != nil {
            if course.isPlacing { course.pass(item) } else { course.answer(chord: item, right: false, seconds: nil) }
            score.add(false)
            statistics.add(.chords, [(item, false)])
            statistics.notes.add(NoteLog.Answer(kind: "chord", chord: item, symbol: symbol, played: [], velocities: [], right: false, seconds: nil, automatic: settings.autoChords))
        }
        (asked, judging, correct, isTurned, answer) = (nil, nil, nil, false, lying(chord))
        goOn(playing: true)
    }

    /// Playing the notes that stand there is no answer.
    private func count(_ right: Bool, _ keys: [Int], _ seconds: Double?, isOpen: Bool? = nil) {
        guard let item, !(isOpen ?? !help.isEmpty) else { return log.notice("not counted: the notes of the chord stood there") }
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
                // Whoever plays the answer that stands there plays it to its end.
                while correct != true, !held.isEmpty { try await pause(0.05) }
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
        if settings.autoChords, course.isEmpty { return end() }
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
            let given = brought.flatMap(Chord.init(id:)).flatMap { $0.lies(on: settings.room) ? $0 : nil }
            chord = given ?? (0..<(settings.room.keys < 24 ? 500 : 1)).lazy.compactMap { [self] _ in settings.byFrequency ? frequent() : chosen() }.first { [settings] in $0.lies(on: settings.room) }
            brought = nil
            write(other: true)
        }
        early = correct != true && !answer.isEmpty ? now + KeysDown.reaction : -.infinity
        (correct, isTurned) = (nil, false)
        (answer, given) = ([], nil)
        pressed = false
        (fullest, taken) = (0, ([], .open, nil, 0))
        counted = false
        left = held.filter { chord?.pitchClasses.contains($0 % 12) != true }
        asked = again?.isCounted == true ? nil : now
        log.notice("chord \(self.chord == nil ? "-" : self.symbol, privacy: .public) asked \(self.item ?? "", privacy: .public)")
        if chord == nil {
            log.error("no chord to ask: \(self.settings.autoChords ? "chosen by the course" : self.settings.byFrequency ? "the \(self.settings.frequentCount) most frequent" : "\(self.settings.chords.count) kinds on \(self.settings.roots.count) roots", privacy: .public)")
            return end()
        }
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
                help = lying(chord)
            } catch {}
        }
    }

    /// One of the most frequent chords, not the last one again.
    private func frequent() -> Chord? {
        let choices = course.swaps.of(frequent: settings.frequent.prefix(settings.frequentCount).map(\.id))
        return (choices.filter { $0 != item }.randomElement() ?? choices.randomElement()).flatMap(Chord.init(id:))
    }

    /// One of the chosen kinds on one of the chosen roots; one of three with a bass note where such ones are wanted.
    private func chosen() -> Chord? {
        let types = course.swaps.of(settings.chords.map(\.rawValue)).compactMap(ChordType.init), choices = settings.roots.flatMap { root in types.map { (root, $0) } }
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

var now: Double { Clock.now }

/// What is played has to be seen at once, and what the page changes beside it, the score, the lists and the course, keeps an iPad busy for 0.15 s: so this comes a moment later, or as soon as somebody asks for it.
@MainActor final class AfterPicture {
    static let moment = 0.05
    private var work: (() -> Void)?, task: Task<Void, Never>?

    func put(_ work: @escaping () -> Void) {
        settle()
        self.work = work
        task = Task { if (try? await pause(Self.moment)) != nil { settle() } }
    }
    func settle() {
        task?.cancel()
        let own = work
        (work, task) = (nil, nil)
        own?()
    }
}

/// The keys that are down, and when one of them moved last.
struct KeysDown {
    /// Nobody answers a question sooner than this after it came: the fastest right answers took 0.36 s. A key within it, after an answer that stood there and was not played, belongs to that one.
    static let reaction = 0.25
    private(set) var down: Set<Int> = [], moved = -Double.infinity
    mutating func key(_ note: Int, _ isDown: Bool) {
        if isDown { down.insert(note) } else { down.remove(note) }
        moved = now
    }
}

/// Until so many seconds have gone by since the last key was let go, or since `time`.
@MainActor func restAfterKeys(_ seconds: Double, from time: Double = -.infinity, _ hands: () -> KeysDown) async throws {
    while case let own = hands(), case let left = max(own.moved, time) + seconds - now, !own.down.isEmpty || left > 0.001 { try await pause(max(0.02, left)) }
}

/// Without a tolerance it ends up to a twentieth later, and a key on the last note of a long row was lost. Where it is stopped in the moment in which it
/// ends, nothing comes after it either: a chord was asked after the page had stopped.
@MainActor func pause(_ seconds: Double) async throws {
    try await Clock.wait(seconds)
    try Task.checkCancellation()
}
