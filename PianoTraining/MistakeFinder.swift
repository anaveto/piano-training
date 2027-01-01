import Foundation
import Observation

/// Asks the questions of Finding mistakes: a passage sounds twice, or once, and the player says which one is wrong, where, and what it is.
@MainActor @Observable
final class MistakeFinder {
    /// The player judges here all the time; the question after an answer, whether it was right, is not asked.
    let verdict = OwnVerdict()
    /// `shown`: from the answer to the next question.
    enum Phase { case stopped, asking, shown }

    private(set) var phase = Phase.stopped
    private(set) var question: Slipped?
    /// The first time with a kind of mistake: the answer stands there, and nothing counts.
    private(set) var isNew = false
    /// Which of the versions sounds now, and whether all of them have.
    private(set) var sounding: Int?
    private(set) var isHeard = false
    /// Of two the one that the player says is wrong; of one 0 for incorrect, 1 for correct.
    private(set) var version: Int?
    private(set) var marks: [Slipped.Mark] = []
    /// The kind that the pedals have come to.
    private(set) var pointed: Finding.Kind?
    private(set) var isCorrect: Bool?
    private(set) var score = Score()
    /// After the answer the beat was played as it should be.
    private(set) var isFixed = false
    /// There was nothing to ask.
    private(set) var isWithout = false
    var isOut: Bool { isWithout }
    private(set) var gone: String?
    @ObservationIgnored private var pressed: Set<Int> = []
    @ObservationIgnored private var struck = 0.0
    /// The key that made the last mark, and which of its notes: the same key once more moves it on.
    @ObservationIgnored private var last: (key: Int, place: Int)?
    /// The question that stood open when it was stopped.
    @ObservationIgnored private var kept: (question: Slipped, isNew: Bool)?
    @ObservationIgnored private var asked: Double?
    @ObservationIgnored private var deck: [String] = []
    @ObservationIgnored private var settings = Settings()
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private let player: Player
    @ObservationIgnored private let statistics: Statistics
    let course: Course
    @ObservationIgnored var isOver: (() -> Bool)?
    /// Nothing that it trains can be asked: automatic practice goes on to another training, too.
    @ObservationIgnored var onEmpty: (() -> Void)?
    /// What could not be made into a question since the start: it makes room for the others. And what is to be taken for such, by a test.
    @ObservationIgnored private var missing: Set<String> = []
    @ObservationIgnored var lacks: (String) -> Bool = { _ in false }

    init(_ player: Player, _ statistics: Statistics, _ course: Course) { (self.player, self.statistics, self.course) = (player, statistics, course) }

    private var own: Finding { settings.finding }
    var step: Finding.Step? { question?.step }
    /// The answer stands there.
    var isOpen: Bool { phase == .shown || isNew }
    /// What is wrong, or where, is still to be said.
    var isMarking: Bool { phase == .asking && !isNew && version != nil }

    /// What the buttons offer: the mistakes in the notes and their time; those of how it is played once the course has come to them.
    var kinds: [Finding.Kind] {
        let begun = !settings.autoFinding || course.path.contains { Finding.split($0)?.step == .played && course[$0].stage != .waiting }
        return Finding.Kind.allCases.filter { kind in !kind.isPlayed || begun || (step ?? .which) >= .played }
    }

    // MARK: The course of a session

    func enter() {
        score = Score()
        statistics.begin(course.subject)
        course.begin(SkillMap.shared.gaps(course.subject))
    }

    /// The settings were changed: the open question stays, unless they no longer ask for it.
    func adopt(_ settings: Settings) {
        guard settings != self.settings else { return }
        course.adopt(settings)
        let runs = phase != .stopped, stays = question.map { stays($0, settings) } ?? true
        if runs, !stays { stop() }
        take(settings)
        if runs, !stays { start(settings) }
    }

    private func stays(_ question: Slipped, _ settings: Settings) -> Bool {
        settings.autoFinding == self.settings.autoFinding && (settings.autoFinding ? question.item == Finding.own || course.path.contains(question.item) : course.swaps.of(settings.finding).contains(question.item))
    }

    private func take(_ settings: Settings) {
        if let old = kept, !stays(old.question, settings) {
            log.notice("the open question \(old.question.item, privacy: .public) goes: \(settings.changes(since: self.settings), privacy: .public)")
            (gone, kept, question) = ("“\(course.name(old.question.item))” is gone: the new settings ask for something else.", nil, nil)
        }
        if settings.finding.list != own.list { deck = [] }
        self.settings = settings
    }

    func start(_ settings: Settings) {
        if phase == .asking, let question { kept = (question, isNew) }
        take(settings)
        log.notice("finding mistakes starts")
        clear()
        course.skipped.subtract(missing)
        (isWithout, missing) = (false, [])
        (phase, question) = (.asking, kept?.question)
        run {
            try await self.wait(self.settings.firstWait)
            try await self.ask()
        }
    }

    func stop() {
        if phase != .stopped { log.notice("finding mistakes stops") }
        task?.cancel()
        player.stop()
        if phase == .asking, let question { kept = (question, isNew) }
        clear()
        (phase, question) = (.stopped, kept?.question)
    }

    private func clear() { (version, marks, pointed, isCorrect, sounding, isHeard, isNew, isFixed, last, pressed) = (nil, [], nil, nil, nil, false, false, false, nil, []) }

    private func ask() async throws {
        if let kept {
            log.notice("the open question once more")
            (self.kept, asked) = (nil, nil)
            return try await put(kept.question, isNew: kept.isNew)
        }
        if isOver?() == true {
            question = nil
            return stop()
        }
        // A message that waits holds the page, and the question comes after it.
        if Notices.shared.gap() { return question = nil }
        // A question that cannot be made gives way to another one.
        while true {
            let item: String
            if settings.autoFinding {
                guard !course.isEmpty else { return end() }
                course.skipped.formUnion(missing)
                item = course.next()
            } else {
                if deck.isEmpty { deck = course.swaps.of(own).filter { !missing.contains($0) && settings.room.takes($0, of: .mistakes) }.shuffled() }
                guard !deck.isEmpty else { return end() }
                item = deck.removeLast()
            }
            if let next = lacks(item) ? nil : make(item) { return try await put(next, isNew: settings.autoFinding && own.showNew && item != Finding.own && course.isNew(item)) }
            log.error("no question for \(item, privacy: .public)")
            let isFirst = missing.insert(item).inserted
            // Nothing else can come there, and a check-up ends by itself.
            if settings.autoFinding, course.isPlacing { course.pass(item) } else if !isFirst { return end() }
        }
    }

    /// Without a question and without an end Automatic practice stood still.
    private func end() {
        log.notice("no mistakes can be asked for; left out: \(self.missing.sorted(), privacy: .public)")
        question = nil
        stop()
        isWithout = true
        onEmpty?()
    }

    private func make(_ item: String) -> Slipped? {
        if item == Finding.own {
            while let take = OwnPlaying.shared.next(own, besides: course.seen) {
                course.see(take.name)
                if let question = Slipped.own(take) { return question }
            }
            return nil
        }
        guard let step = Finding.split(item)?.step else { return nil }
        guard settings.autoFinding else { return .new(item, level: own.levels, done: 3, tempo: own.tempo, seen: course.seen, bars: own.bars == 0 ? nil : own.bars, keys: own.keys) }
        let state = course[item], done = state.stage == .known ? 6 : course.isPlacing ? 2 : state.steps
        // Easy music first, and harder with what was right.
        return .new(item, level: 1...min(10, step.level + 0.5 * Double(done)), done: done, tempo: own.tempo, seen: course.seen, isSure: course.isPlacing)
    }

    private func put(_ question: Slipped, isNew: Bool) async throws {
        clear()
        (self.question, self.isNew, phase) = (question, isNew, .asking)
        course.see("find " + question.id)
        // One's own playing has mistakes, that is why it comes.
        if question.step == .own { version = 0 }
        log.notice("finding \(question.item, privacy: .public) asked\(isNew ? " new" : "", privacy: .public) in \(question.id, privacy: .public)")
        try await sound()
        guard isNew else { return }
        course.shown(question.item)
        phase = .shown
        try await goOn()
    }

    /// All versions, one after the other. The answer need not wait for the end.
    private func sound() async throws {
        guard let question else { return }
        // With the answer the right one can be heard beside one that was alone.
        let versions = phase == .shown && question.versions.count == 1 && !question.mistakes.isEmpty ? [question.played, question.right] : question.versions
        for (number, strokes) in versions.enumerated() {
            if number > 0 { try await wait(0.7) }
            sounding = number
            if number == versions.count - 1 {
                isHeard = true
                asked = now
                say(question)
            }
            try await play(strokes)
            sounding = nil
        }
    }

    private func play(_ strokes: [Slips.Stroke]) async throws {
        guard let end = strokes.map(\.off).max() else { return }
        do { try player.perform(strokes.map { .init(key: $0.key, on: $0.on, off: $0.off, velocity: $0.velocity) }) } catch { log.error("sound failed: \(error, privacy: .public)") }
        try await wait(end + 0.15)
    }

    /// For the record of a test: what is right, by the keys that mark it.
    private func say(_ question: Slipped) {
        guard !isNew, phase == .asking else { return }
        let marks = question.mistakes.map { mistake -> String in
            guard mistake.kind.hasPlace, question.step.asksPlace, let key = question.right.first(where: { $0.note == mistake.note })?.key else { return "\(mistake.kind.rawValue):0:0:0" }
            let places = question.places(key, on: settings.room)
            return "\(mistake.kind.rawValue):\(key):\((places.firstIndex { $0.note == mistake.note } ?? 0) + 1):\(places.count)"
        }
        log.notice("mistakes version=\(question.step.isPair ? question.wrong : question.mistakes.isEmpty ? 1 : 0) step=\(question.step.rawValue, privacy: .public) kinds=\(self.kinds.map(\.rawValue).joined(separator: ","), privacy: .public) \(marks.joined(separator: " "), privacy: .public)")
    }

    // MARK: The answer

    /// Which of two is wrong; or of one, whether it is. It can be said while the music sounds, which stops then.
    func choose(_ version: Int) {
        guard phase == .asking, !isNew, self.version == nil, let question else { return }
        gone = nil
        quiet()
        self.version = version
        if !question.step.asksPlace || !question.step.isPair && version == 1 { finish() }
    }

    func back() {
        guard isMarking, step != .own else { return }
        (version, marks, pointed, last) = (nil, [], nil, nil)
    }

    /// A tap on a note. Of two versions one has one mistake: with its place and its kind the answer is there.
    func tap(_ place: OwnVerdict.Place) {
        guard isMarking, let question, question.step.asksPlace else { return }
        last = nil
        if !question.step.isPair, let index = marks.firstIndex(where: { $0.place == place }) { marks.remove(at: index) } else { put(place) }
        if question.step.isPair, isWhole { finish() }
    }

    /// The mark that is being made: the last one, unless all of it is said and another one can come.
    private func put(_ place: OwnVerdict.Place) {
        if let end = marks.indices.last, step?.isPair == true || !isDone(marks[end]) || last != nil { marks[end].place = place } else { marks.append(.init(place: place, kind: nil)) }
    }

    private func isDone(_ mark: Slipped.Mark) -> Bool { (mark.kind != nil || step?.asksKind == false) && (mark.place != nil || mark.kind?.hasPlace == false) }
    /// All that was marked is said in full.
    var isWhole: Bool { !marks.isEmpty && marks.allSatisfy(isDone) }

    func take(_ kind: Finding.Kind) {
        guard isMarking, let question, question.step.asksKind else { return }
        (pointed, last) = (nil, nil)
        if let end = marks.indices.last, question.step.isPair || !isDone(marks[end]) { marks[end].kind = kind } else { marks.append(.init(place: nil, kind: kind)) }
        if !kind.hasPlace { marks[marks.count - 1].place = nil }
        if question.step.isPair, isWhole { finish() }
    }

    func confirm() { if isMarking, isWhole { finish() } }

    /// The pedals: two are the buttons, two move along the kinds, and one takes what stands there. `false`: it has no use here now.
    func act(_ act: Act) -> Bool {
        guard phase == .asking, !isNew, let question else { return false }
        switch act {
        case .no where version == nil: choose(0)
        case .yes where version == nil: choose(1)
        case .earlier where version != nil && question.step.asksKind: point(-1)
        case .later where version != nil && question.step.asksKind: point(1)
        case .take:
            guard version != nil, let pointed else { return false }
            take(pointed)
        case .confirm where version != nil && isWhole: finish()
        case .back where version != nil && step != .own: back()
        default: return false
        }
        return true
    }

    /// The first one of them that it has a use for.
    func act(_ acts: [Act]) -> Bool { acts.contains { act($0) } }

    /// One kind on or back, and round the ends.
    private func point(_ by: Int) {
        let all = kinds, now = pointed.flatMap(all.firstIndex)
        pointed = all[now.map { ($0 + by + all.count) % all.count } ?? (by < 0 ? all.count - 1 : 0)]
    }

    func key(_ note: Int, _ down: Bool) {
        guard down, let question else { return }
        struck = now
        if phase == .shown {
            player.stop()
            pressed.insert(note)
            isFixed = isFixed || wanted.map { question.has($0, in: pressed, on: settings.room) } == true
        } else if isMarking, question.step.asksPlace {
            let places = question.places(note, on: settings.room)
            guard !places.isEmpty else { return }
            if last?.key != note { last = nil }
            let place = last.map { ($0.place + 1) % places.count } ?? 0
            put(places[place])
            last = (note, place)
            // Where the key stands only once on the page nothing is left to say.
            if question.step.isPair, places.count == 1, isWhole { finish() }
        }
    }

    /// "Again": all versions, the right one too. What was marked stays.
    func replay() {
        guard question != nil, phase != .stopped, !isNew else { return }
        log.notice("finding: once more")
        let isShown = phase == .shown
        run {
            let first = self.asked
            try await self.sound()
            if first != nil { self.asked = first }
            if isShown { try await self.goOn() }
        }
    }

    /// "I don't know": the answer stands there, and it counts as a miss.
    func pass() {
        guard canPass, let question else { return }
        quiet()
        count(question, false, isKnown: !isCheckUp)
        if isCheckUp { course.pass(question.item) }
        show(false)
    }
    var canPass: Bool { phase == .asking && !isNew && question != nil }
    var isCheckUp: Bool { settings.autoFinding && course.isPlacing }
    /// The lists beside the question would say what to look for.
    var isTold: Bool { !canPass }

    /// The question is left, and the next one comes. Nothing of it counts. `level`: its step was too easy or too hard.
    func skip(_ level: Level? = nil) {
        guard phase != .stopped, let question else { return }
        if isCheckUp {
            guard level == .easy else { return pass() }
            guard canPass else { return }
            course.pass(question.item, isEasy: true)
        } else if let level { say(level, question.item) }
        log.notice("finding \(question.item, privacy: .public) \(level?.rawValue ?? "skipped", privacy: .public)")
        // Once it was answered it is not left.
        if phase == .asking { statistics.notes.add(NoteLog.Left(training: Subject.mistakes.rawValue, how: level.how, notes: question.mistakes.map(\.tick), chord: question.item, symbol: question.id, says: question.title, automatic: settings.autoFinding)) }
        quiet()
        clear()
        (self.question, asked, phase) = (nil, nil, .asking)
        run { try await self.ask() }
    }

    private func say(_ level: Level, _ item: String) {
        // One's own playing is no step: another passage of it comes, or another question.
        guard item != Finding.own, let own = course.things[course.thing(item)]?.first else { return }
        let undo = course.wayBack(), said = course.say(level, of: course.path.contains(item) ? item : own)
        if !settings.autoFinding {
            let next = course.swaps.put(said, course), list = course.swaps.of(self.own).filter { settings.room.takes($0, of: .mistakes) && !missing.contains($0) }
            deck = list.shuffled()
            // The next one is of the step that was named.
            if let next = next ?? (level == .hard ? course.part(of: item) : nil), let at = deck.firstIndex(where: { $0.hasPrefix(next + ":") }) { deck.append(deck.remove(at: at)) }
        }
        statistics.note(said, course)
        course.tell(said) { [weak self] in
            undo()
            guard let self else { return }
            if settings.autoFinding { course.wanted = item } else { deck.append(item) }
            skip()
        }
    }

    private func finish() {
        guard phase == .asking, let question, let version else { return }
        quiet()
        let isRight = question.isRight(version, marks, settings.verdictNear)
        count(question, isRight)
        show(isRight)
    }

    private func quiet() {
        task?.cancel()
        player.stop()
        (sounding, isHeard) = (nil, true)
    }

    private func count(_ question: Slipped, _ isRight: Bool, isKnown: Bool = true) {
        score.add(isRight)
        statistics.add(course.subject, [(question.item, isRight)])
        let seconds = asked.map { max(0, now - $0) } ?? 0
        asked = nil
        if isKnown { course.answer(heard: question.item, right: isRight, seconds: seconds) }
        statistics.notes.add(NoteLog.Answer(kind: "finding", notes: question.mistakes.map(\.tick), chord: question.item, symbol: question.id, played: marks.compactMap(\.place?.tick), velocities: [], right: isRight, seconds: seconds,
                                            automatic: settings.autoFinding, source: question.id, says: question.title))
        log.notice("finding \(question.item, privacy: .public) \(isRight ? "correct" : "incorrect", privacy: .public): \(question.mistakes.map(\.words).joined(separator: "; "), privacy: .public); said \(self.version ?? -1) \(self.marks.map { "\($0.kind?.rawValue ?? "-")@\($0.place?.tick ?? -1)" }.joined(separator: " "), privacy: .public)")
    }

    private func show(_ isRight: Bool) {
        (phase, isCorrect, pressed, isFixed, pointed) = (.shown, isRight, [], false, nil)
        run {
            // After a wrong answer the place is heard once more, first as it was played and then as it should be.
            if !isRight, let question = self.question, let mistake = question.mistakes.first(where: \.kind.hasPlace) {
                try await self.wait(0.8)
                for strokes in [question.played, question.right] where self.pressed.isEmpty {
                    try await self.play(question.around(mistake, strokes))
                    try await self.wait(0.5)
                }
            }
            try await self.goOn()
        }
    }

    /// The keys that play the beat as it should be, once the answer stands there; nothing where no key is wrong.
    var wanted: Set<Int>? {
        guard isOpen, own.fix > 0, let question, question.step >= .what, let mistake = question.mistakes.first(where: { [.missed, .extra, .wrong].contains($0.kind) }) else { return nil }
        return question.keys(for: mistake)
    }

    /// The answer stays a while, and longer while the beat is played as it should be.
    private func goOn() async throws {
        try await wait(own.spacing)
        if wanted != nil, !isNew {
            let begin = now
            while !isFixed, now < max(begin + own.fix - own.spacing, pressed.isEmpty ? 0 : struck + own.fix), now < begin + 30 { try await wait(0.1) }
            if isFixed { try await wait(0.8) }
        }
        try await ask()
    }

    private func wait(_ seconds: Double) async throws { try await pause(seconds) }

    private func run(_ work: @escaping () async throws -> Void) {
        task?.cancel()
        task = Task { try? await work() }
    }

    func guide(_ settings: Settings) -> Guide? {
        question.flatMap { Guide.of(course.subject, $0.item, settings, .init(isCheckUp: settings.autoFinding && course.isPlacing, isOpen: isOpen)) }
    }

    /// Something sounds, or the answer is read.
    var isAttended: Bool { sounding != nil || phase == .shown }
}
