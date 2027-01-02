import Foundation
import Observation

/// Leads through a passage of Fingering: it is found, told on five keys, answered, compared at speed and kept; one that was kept is played without numbers, faster and faster.
@MainActor @Observable
final class Fingerer {
    /// `find`: nothing counts. `tell`: the fingers of a hand on five keys. `reach`: an interval is held, or it is too wide. `groups`: a run in parts, then joined. `compare`: both ways at speed.
    /// `play`: one that came back, or that of a check-up. `said`: between two passages, with what there is to say of the last one.
    enum Phase: Equatable { case stopped, find, tell(Int), reach(Int, low: Int, high: Int), answer, groups, compare, play, said }

    private(set) var phase = Phase.stopped
    /// Switched by the pedal: nothing is heard while it is off.
    private(set) var isOn = false
    private(set) var line: Fingering.Line?
    private(set) var plate: Plate?
    private(set) var told: Fingering.Numbers = [[], []]
    private(set) var telling: Fingering.Telling?
    private(set) var answer: Fingering.Answer?
    /// The other way of the comparison is the one without stretching.
    private(set) var takesLoose = false
    private(set) var walk: Fingering.Walk?
    private(set) var trial: Fingering.Trial?
    private(set) var climb: Climb?
    private let rounds: RoundPlayer
    var passage: Passage? { rounds.passage }
    var beat: Int? { rounds.beat }
    let verdict = OwnVerdict()
    /// The round that the player judges first; it counts when both verdicts were seen, or when the page is left before.
    @ObservationIgnored private var asked: Passage?
    private(set) var tempo = 60
    private(set) var report: String?
    /// The numbers of a passage that came back were asked for.
    private(set) var isShown = false
    private(set) var pressed: Set<Int> = []
    private(set) var points = 0.0
    private(set) var count = 0
    /// There is nothing to play: no passages for what is chosen.
    private(set) var isEmpty = false
    /// Nobody played: the round waits for a key.
    private(set) var isResting = false
    var accuracy: Double? { count == 0 ? nil : points / Double(count) }

    @ObservationIgnored private var settings = Settings()
    /// As they were handed over: automatic practice takes some of its own.
    @ObservationIgnored private var handed = Settings()
    @ObservationIgnored private var item: String?
    @ObservationIgnored private var tallies: [String: Tally] = [:]
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var loading: Task<Void, Never>?
    @ObservationIgnored private let statistics: Statistics
    let course: Course
    /// Asked before each passage: automatic practice goes on to another training.
    @ObservationIgnored var isOver: (() -> Bool)?
    /// Nothing that it trains can be played: automatic practice goes on to another training, too.
    @ObservationIgnored var onEmpty: (() -> Void)?
    /// What had no music since the start: it makes room for the others. And what is to be taken for such, by a test.
    @ObservationIgnored private var missing: Set<String> = []
    @ObservationIgnored var lacks: (String) -> Bool = { _ in false }
    /// The passage that comes next was chosen by hand, and whether one was when the page opened: then no other one comes by itself.
    @ObservationIgnored private var picked: Fingering.Line?
    private let isPicked: Bool

    init(_ player: Player, _ statistics: Statistics, _ course: Course, _ picked: Fingering.Line? = nil) {
        (rounds, self.statistics, self.course, self.picked, isPicked) = (RoundPlayer(player, statistics), statistics, course, picked, picked != nil)
    }

    /// Counts anew.
    func enter() {
        (points, count, tallies, report) = (0, 0, [:], nil)
        statistics.begin(.fingers)
        course.begin()
    }

    var isPlacing: Bool { settings.autoFingers && course.isPlacing }
    /// The passage that came back, for the trial of a wall.
    var stands: (id: String, key: Int, tempo: Int)? { phase == .play && !isPlacing && settings.wall.isOn ? item.map { (Course.id(fingers: $0), 0, tempo) } : nil }
    /// On few keys: so many half steps above the page all of it lies there, and what the player is told of that.
    private var lift: Int { line.map(\.ends).flatMap { $0.isEmpty ? nil : settings.room.lift($0[0], $0[1]) } ?? 0 }
    var octaves: String? { [.find, .groups, .compare, .play].contains(phase) ? Room.octaves(lift) : nil }
    var guide: Guide? { line.flatMap { Guide.of(.fingers, "\($0.stage.rawValue):1", settings, .init(isPractice: false, isCheckUp: isPlacing)) } }
    /// It is played, not counted off.
    var isAttended: Bool { [.compare, .play].contains(phase) && (beat ?? 0) < 0 }

    func start(_ settings: Settings, waiting: Bool) {
        isOn = false
        settle()
        take(settings)
        if phase == .stopped { log.notice("fingering starts\(waiting ? ", waits for the pedal" : "")") }
        course.skipped.subtract(missing)
        missing = []
        if line == nil { choose() }
        isOn = !waiting
        if isOn { go() }
    }

    private func take(_ settings: Settings) {
        (self.settings, handed) = (settings, settings)
        // What a hand reached since the page opened.
        let kept = Store.shared.settings.fingering
        (self.settings.fingering.reach, self.settings.fingering.tooWide, self.settings.fingering.speed) = (kept.reach, kept.tooWide, course.fastness())
        // What was chosen by hand does not hold where the app chooses.
        if settings.autoFingers { let first = Fingering(); (self.settings.fingering.hands, self.settings.fingering.keys, self.settings.fingering.beats) = (first.hands, first.keys, first.beats) }
    }

    /// The settings were changed: what was found and told of the passage stays, unless they no longer ask for it. A round at speed is counted off anew where it is judged or heard by other rules.
    func adopt(_ new: Settings) {
        guard new != handed else { return }
        let old = handed.fingering, act = new.changes(since: handed).map { Effect.of($0, in: .fingers, isAutomatic: new.autoFingers && handed.autoFingers) }.max() ?? .none
        course.adopt(new)
        guard phase != .stopped, act >= .rules, let line else { return take(new) }
        let own = new.fingering, stays = isPicked || (new.autoFingers ? item.map(course.asks) ?? true : stages(own).contains(line.stage) && own.hands == old.hands && (own.keys.contains(line.key) || !old.keys.contains(line.key)))
        settle()
        halt()
        take(new)
        if act >= .choice, act == .made || !stays {
            log.notice("fingering: \(line.source, privacy: .public) is gone by the new settings")
            choose()
        }
        go()
    }

    /// The pedal, or another page: the round at hand begins anew when it goes on.
    func hold() {
        isOn = false
        halt()
    }

    func stop() {
        if phase != .stopped { log.notice("fingering stops") }
        isOn = false
        settle()
        halt()
    }

    private func halt() {
        task?.cancel()
        pressed = []
        rounds.halt(forgets: [.compare, .play].contains(phase))
    }

    /// What runs by itself: a round at speed, or the time to read what was said.
    private func go() {
        isResting = false
        guard isOn else { return }
        task?.cancel()
        switch phase {
        case .compare, .play: task = Task { try? await round() }
        case .said where !isPicked: task = Task {
            guard (try? await pause(settings.fingering.wait)) != nil else { return }
            next()
        }
        default: break
        }
    }

    // MARK: What comes

    private func choose() {
        // The goal grows with the player.
        settings.fingering.speed = course.fastness()
        let own = settings.fingering, last = line?.source
        var line: Fingering.Line?
        (told, telling, answer, takesLoose, walk, trial, climb, isShown, plate, item, refusal) = ([[], []], nil, nil, false, nil, nil, nil, false, nil, nil, nil)
        rounds.clear()
        if settings.autoFingers {
            guard !course.isEmpty else { return leave() }
            let next = course.next(not: self.line?.item)
            guard let (stage, slot) = Fingering.split(next) else { return leave() }
            // A check-up asks with passages of its own.
            line = lacks(next) ? nil : own.line(stage, slot, item: course.isPlacing ? nil : next, not: last, on: settings.room)
            if line == nil {
                // What has no passage makes room for another one, and in a check-up for what is easier.
                let isPlacing = course.isPlacing
                if isPlacing { course.pass(next) } else { course.skipped.insert(next) }
                if isPlacing || missing.insert(next).inserted { return choose() }
            }
            item = next
        } else {
            let first = course.swaps.takeFirst().flatMap(Fingering.Stage.init)
            line = picked ?? (first ?? stages(own).randomElement()).flatMap { own.line($0, Int.random(in: 1...max(1, own.count)), not: last, on: settings.room) }
            // Its fingers are kept under a name of its own, but for one that the automatic mode has.
            (item, picked) = (line.map { Fingering.Shelf.shared.item(of: $0) }, nil)
        }
        guard let line else { return leave() }
        (self.line, isEmpty) = (line, false)
        log.notice("fingering \(line.stage.rawValue, privacy: .public) \(line.source, privacy: .public) from=\(line.from) bars=\(line.sheet.bars.count) hand=\(line.hand ?? 2) printed=\(line.printed.joined().joined().contains { $0 > 0 }) goal=\(own.tempo(line))")
        let sheet = line.sheet
        loading = Task { [weak self] in
            let plate = await Task.detached(priority: .userInitiated) { try? Plate(sheet) }.value
            // A note may have gone to the other hand meanwhile.
            guard let self, self.line?.sheet == line.sheet else { return }
            if plate == nil { log.error("fingering not engraved: \(line.source, privacy: .public)") }
            self.plate = plate
        }
        if let item, !isPlacing, let found = Fingering.Shelf.shared[item], found.source == line.source {
            (told, climb, phase) = (found.fingers, course.climb(fingers: item, tempo: found.tempo, goal: own.tempo(line)), .play)
            (isShown, tempo) = (!own.hides, climb?.tempo ?? (own.beats > 0 ? own.beats : found.tempo))
        } else { phase = .find }
    }

    private func leave() {
        log.error("fingering: nothing to play")
        (line, plate, phase, isEmpty) = (nil, nil, .stopped, true)
        onEmpty?()
    }

    /// On to the next passage, unless another training comes.
    func next() {
        task?.cancel()
        halt()
        if isOver?() == true { return stop() }
        // A message that waits comes first; then the pause between two passages begins anew.
        if Notices.shared.gap() { return }
        let last = line?.source
        choose()
        // The course has no other one: it stands there again only when it is due.
        if last == line?.source, phase == .find { log.notice("fingering: the same passage again") }
        go()
    }

    /// "Another passage", at any time: this one is not kept, and its item takes another one; one that was found before stays as it is. A round that waits for the player's verdict counts.
    func leaveOut() {
        log.notice("fingering: another passage instead of \(self.line?.source ?? "", privacy: .public)")
        leave("skipped")
        settle()
        halt()
        choose()
        go()
    }
    /// The steps that are chosen by hand, with what came in their place.
    private func stages(_ own: Fingering) -> [Fingering.Stage] { course.swaps.of(Fingering.stagesThere.filter(own.stages.contains).map(\.rawValue)).compactMap(Fingering.Stage.init) }

    /// Another passage comes; in a check-up it is "I can't play this". `level`: this one was too easy or too hard, and nothing of the round at hand counts.
    func skip(_ level: Level? = nil) {
        guard phase != .stopped, let line, !isPlacing || verdict.yields() else { return }
        if isPlacing, level != .easy { return pass() }
        guard let level else { return leaveOut() }
        log.notice("fingering \(line.source, privacy: .public) \(level.rawValue, privacy: .public)")
        leave(level.rawValue.lowercased())
        verdict.drop()
        asked = nil
        halt()
        if isPlacing { if let item { course.pass(item, isEasy: true) } } else { say(level, line) }
        if isOver?() == true { return stop() }
        choose()
        go()
    }
    private func leave(_ how: String) {
        guard let line else { return }
        statistics.notes.add(NoteLog.Left(training: Subject.fingers.rawValue, how: how, exercise: "\(line.stage.rawValue):\(line.source)", key: line.key.rawValue, hand: line.hand, title: line.title, automatic: settings.autoFingers))
    }
    private func say(_ level: Level, _ line: Fingering.Line) {
        // By hand steps are chosen: all of one is too easy, or too hard from its first passage on.
        let item = settings.autoFingers ? item : nil, slots = course.path.filter { course.part(of: $0) == line.stage.rawValue }.sorted { (Fingering.split($0)?.slot ?? 0) < (Fingering.split($1)?.slot ?? 0) }
        guard let own = item ?? (level == .easy ? slots.last : slots.first) else { return }
        let undo = course.wayBack(), said = course.say(level, of: own)
        if item == nil { _ = course.swaps.put(said, course) }
        statistics.note(said, course)
        course.tell(said) { [weak self] in
            undo()
            guard let self, phase != .stopped else { return }
            if item == nil { picked = line } else { course.wanted = own }
            leaveOut()
        }
    }
    /// The same passage once more, where the app does not choose.
    var repeats: Bool { phase == .said && !settings.autoFingers }
    func again() {
        guard repeats else { return }
        halt()
        picked = line
        choose()
        go()
    }

    /// "I can't play this", in a check-up.
    func pass() {
        guard isPlacing, !verdict.isOpen, let item else { return }
        halt()
        course.pass(item)
        (phase, report) = (.said, nil)
        next()
    }

    // MARK: Finding and telling

    /// A note may go to the other hand while its fingers are looked for, where both hands play.
    var divides: Bool { phase == .find && line?.hand == nil && line?.hands.count == 2 || phase == .find && line?.moved.isEmpty == false }
    /// Why a note stayed where it was.
    private(set) var refusal: String?
    func move(_ hand: Int, _ moment: Int, _ key: Int) {
        guard divides, let line else { return }
        guard let next = line.moving(hand, moment, key) else { return refusal = "The \(["left", "right"][hand]) hand would have more than five keys there, or this one twice." }
        (self.line, refusal) = (next, nil)
        rounds.clear()
        log.notice("fingering note \(key) at \(line.moments[hand][moment].tick) goes to hand \(1 - hand); \(next.moved.count) in the other hand")
    }

    /// The passage was tried: which fingers was it?
    func tell() {
        guard let line, let hand = line.hands.first else { return }
        // Also for a passage whose fingers were found before: the ones that win take their place.
        if phase == .play { halt() }
        told = [[], []]
        rounds.clear()
        begin(telling: hand)
    }

    private func begin(telling hand: Int) {
        guard let line else { return }
        (telling, phase) = (Fingering.Telling(line.moments[hand], hand), .tell(hand))
        log.debug("fingering tell hand=\(hand) counts=\(line.moments[hand].map { "\($0.keys.count)" }.joined(separator: ","), privacy: .public)")
    }

    /// The moment that a note of the page belongs to is told once more; the next key, or one of the buttons, says its finger.
    func mend(_ moment: Int) { telling?.mend(moment) }
    func tell(finger: Int) { telling?.tell(finger) }
    func tellAgain() { telling?.clear() }

    /// "That's it".
    func confirm() {
        guard let line, case .tell(let hand) = phase, let telling, telling.isDone else { return }
        told[hand] = telling.fingers
        log.notice("fingering told hand=\(hand) \(Fingering.text(self.told), privacy: .public)")
        if let other = line.hands.first(where: { $0 > hand }) { return begin(telling: other) }
        self.telling = nil
        // Nothing is explained in a check-up: it is played once.
        if isPlacing {
            (phase, tempo) = (.play, settings.fingering.tempos(line)[settings.fingering.rounds / 2])
            return go()
        }
        measure()
    }

    private func measure() {
        guard let line else { return }
        if let next = settings.fingering.asks(line) {
            phase = .reach(next.hand, low: next.low, high: next.high)
            return log.debug("fingering reach hand=\(next.hand) low=\(next.low) high=\(next.high)")
        }
        (phase, answer) = (.answer, nil)
        let own = settings.fingering, told = told
        Task { [weak self] in
            let answer = await Task.detached(priority: .userInitiated) { own.answer(line, told) }.value
            guard let self, self.line == line, self.phase == .answer else { return }
            self.answer = answer
            log.notice("fingering answer \("\(answer.kind)", privacy: .public) other=\(answer.other.map(Fingering.text) ?? "", privacy: .public) loose=\(answer.loose.map(Fingering.text) ?? "", privacy: .public): \(answer.text, privacy: .public)")
        }
    }

    /// The interval was held, or it is too wide. The app keeps it for each hand.
    func measured(isHeld: Bool) {
        guard case .reach(let hand, let low, let high) = phase else { return }
        settings.fingering.measured(hand, [low, high], isHeld: isHeld)
        // Automatic practice has settings of its own: only the reach goes into the ones that are kept.
        (Store.shared.settings.fingering.reach, Store.shared.settings.fingering.tooWide) = (settings.fingering.reach, settings.fingering.tooWide)
        log.notice("reach hand=\(hand) \(isHeld ? "held" : "too wide", privacy: .public) \(Fingering.span([low, high]))")
        measure()
    }

    // MARK: Comparing

    /// The way beside the player's own.
    var other: Fingering.Numbers? { takesLoose ? answer?.loose : answer?.other }
    var groups: [Range<Int>] { phase == .answer ? line.map { settings.fingering.groups($0, told) } ?? [] : [] }

    func inGroups() {
        guard let line, let hand = line.hands.first, !groups.isEmpty else { return }
        walk = Fingering.Walk(line.moments[hand].map(\.keys), groups, lift: settings.room.isWhole ? nil : lift)
        phase = .groups
    }

    func leaveGroups() { (walk, phase) = (nil, .answer) }

    /// Both ways, or where there is no other one the own one alone, slowly and then faster.
    func compare(loose: Bool = false) {
        guard let line, let answer else { return }
        takesLoose = loose
        let isTwo = (loose ? answer.loose : answer.other) != nil
        trial = Fingering.Trial(settings.fingering.tempos(line), ways: isTwo ? 2 : 1, ahead: settings.fingering.ahead)
        (phase, tempo) = (.compare, trial!.next!.tempo)
        go()
    }

    /// The numbers that stand on the page in a round.
    var numbers: Fingering.Numbers? {
        switch phase {
        case .compare: trial?.next?.way == 1 ? other : told
        case .play: isShown ? told : nil
        case .said: told
        default: nil
        }
    }
    func show() { isShown = true }

    // MARK: At speed

    private func round() async throws {
        await loading?.value
        guard let line, let plate, !Task.isCancelled else { return }
        tempo = speed
        let own = settings.fingering, wide = line.hands.flatMap { hand in line.moments[hand].filter { own.isTooWide($0, hand) }.map { (staff: hand, tick: $0.tick) } }
        var judged = settings
        (judged.options.rhythmOnly, judged.options.accompanied, judged.options.transposes, judged.options.hidesPlayed, judged.options.sings, judged.options.hands) = (false, false, false, false, false, 2)
        let passage = Passage(plate.engraving.piece.divided(line.moved).rolled(wide), judged, tempo: tempo, hand: line.hand, item: line.item, extract: (line.source, Subject.fingers.title, line.level), strict: settings.strict)
        began = now
        if let free {
            log.notice("fingering \(free, privacy: .public)")
            return try await rounds.wait(passage.practice(isFree: true, keepsSecret: true, round: free), settings, look: max(settings.countWait, settings.fingering.look))
        }
        log.notice("fingering round tempo=\(self.tempo) way=\(self.trial?.next?.way ?? 0) hand=\(line.hand ?? 2)")
        // Time to read whose fingers come.
        passage.isWithheld = settings.asksVerdict(.fingers)
        try await rounds.play(passage, settings, look: max(settings.countWait, settings.fingering.look))
        asked = passage
        guard passage.isWithheld, passage.isPlayed else { return settle() }
        verdict.ask(.fingers, settings, .init(places: passage.places) {
            passage.isWithheld = false
            var judged = passage.judged
            judged.count = { if let mine = $0 { passage.overrule(mine) } }
            return judged
        } goOn: { [weak self] in self?.settle() })
    }

    /// Begun by the host clock: how long an exercise was worked.
    @ObservationIgnored private var began = 0.0
    /// Of a passage that came back: the rounds in free tempo before it is graded.
    var free: String? { rounds.isLoose ? "in free tempo" : phase == .play ? climb?.free : nil }
    var asksDone: Bool { rounds.isFree }
    var awaitsNotes: Bool { rounds.awaitsNotes }
    /// The player is done with the round in free tempo.
    func done() {
        guard asksDone else { return }
        rounds.done()
        rounds.isLoose ? leaveLoose() : climbed(.free)
    }

    // MARK: The tempo by hand

    @ObservationIgnored var onSetting: ((@escaping (inout Settings) -> Void) -> Void)?
    /// Of the round at hand, in quarter notes.
    private var speed: Int { phase == .compare ? trial?.next?.tempo ?? tempo : climb?.tempo ?? tempo }
    /// The beat of what comes at speed; a round in free tempo that only leads there has the tempo that comes.
    var timing: Timing? { isAtSpeed && !verdict.isOpen ? Timing(tempo: metre.count(speed), isFree: rounds.isLoose) : nil }
    var isAtSpeed: Bool { [.compare, .play].contains(phase) }
    private var metre: Metre { plate?.engraving.piece.metre ?? Metre([4], 4) }

    /// The round begins again at this tempo, and what was played of it counts for nothing. The app goes on from there.
    func set(tempo beats: Int) {
        let beats = min(Timing.range.upperBound, max(Timing.range.lowerBound, beats))
        guard let now = timing, !now.isFree, now.tempo != beats else { return }
        tempo = max(1, Int((Double(beats) * metre.quarters).rounded()))
        if phase == .compare { trial!.set(tempo) } else { climb?.set(tempo) }
        // A round in free tempo that leads there goes on.
        changed("at \(beats)", isRound: !asksDone)
    }
    /// What comes at speed without a beat, until the player is done with it. And with it again.
    func set(free: Bool) {
        guard let now = timing, now.isFree != free else { return }
        rounds.isLoose = free
        if !free { climb?.beginBeat() }
        changed(free ? "in free tempo" : "with the metronome", isRound: true)
    }
    private func changed(_ why: String, isRound: Bool) {
        keepClimb()
        log.notice("by hand: \(self.line?.source ?? "", privacy: .public) \(why, privacy: .public)")
        guard isRound else { return }
        halt()
        report = nil
        go()
    }
    private func keepClimb() { if let item, let climb { _ = Speeds.shared.keep(climb, of: Course.id(fingers: item), clean: nil) } }

    /// Done with it in free tempo: no mistake and no try. The other way comes after this one, and a passage that came back rests until tomorrow.
    private func leaveLoose() {
        let (isOver, words) = rounds.loosely(course.hard, settings.tries)
        report = words
        guard isOver else { return go() }
        if phase == .compare {
            trial!.skip()
            return trial!.next == nil ? decide() : go()
        }
        if let item, climb != nil {
            climb!.skip()
            keepClimb()
            course.left(fingers: item)
        }
        said()
    }

    private func settle() {
        guard let passage = asked else { return }
        (asked, passage.isWithheld) = (nil, false)
        finish(passage)
    }

    private func finish(_ passage: Passage) {
        guard let line else { return }
        // Nobody was there.
        guard passage.isPlayed else {
            log.notice("fingering round not played")
            (report, isResting) = ("Nothing was played. Any key goes on.", true)
            return
        }
        let score = passage.score, share = score.count == 0 ? 1 : score.points / Double(score.count), isClean = passage.isClean
        (points, count) = (points + score.points, count + score.count)
        tallies[line.stage.rawValue + ":1"] = tallies[line.stage.rawValue + ":1", default: Tally()] + Tally(points: score.points, count: score.count)
        statistics.set(.fingers, tallies)
        let way = phase == .compare && trial?.next?.way == 1 ? other ?? told : told
        statistics.notes.add(NoteLog.Exercise(kind: "fingers", exercise: "\(line.stage.rawValue):\(line.source)", key: line.key.rawValue, tempo: passage.tempo, beat: Int((1 / passage.pace * 60 / Double(passage.tempo)).rounded()), hand: line.hand, share: share,
                                              notes: passage.played, wrong: passage.extras.map { [Int($0.tick), $0.key, $0.staff] }, uneven: passage.evenly?.problems, even: passage.evenShare, fingers: Fingering.text(way), automatic: settings.autoFingers,
                                              title: line.title, ends: passage.dueEnds, metre: passage.metre))
        log.notice("fingering round right \(share) \(isClean ? "clean" : "not clean", privacy: .public) at \(passage.tempo)")
        if phase == .compare {
            trial!.count(isClean, share)
            guard trial!.next == nil else { return go() }
            return decide()
        }
        if isPlacing, let item {
            // Fingers that nobody would choose are a part of the answer: then it is half right at most.
            let isCareless = settings.fingering.doubt(line, told) > Fingering.careless
            log.notice("fingering check-up right \(share)\(isCareless ? ", fingers not chosen" : "", privacy: .public)")
            course.placed(item, isCareless ? min(0.5, share) : share)
            report = "\(share.formatted(.percent.precision(.fractionLength(0)))) right"
            return said()
        }
        // Its tempo is done for today; it was asked for all the same.
        guard let item, let climb else {
            report = "\(share.formatted(.percent.precision(.fractionLength(0)))) right"
            return said()
        }
        let id = Course.id(fingers: item)
        Speeds.shared.tried(id, 0, at: climb.tempo, isClean, isClean ? [] : passage.faulty.map { ($0.tick / Wall.grid, $0.staff) })
        if !isClean { Speeds.shared.note(passage.faulty.compactMap { fault in line.moments[fault.staff].lastIndex { $0.tick <= fault.tick }.map { ($0, fault.staff) } }, of: id, 0) }
        climbed(isClean ? .clean : .mistake)
    }

    /// Counts a round of a passage that came back, and goes on.
    private func climbed(_ turn: Climb.Turn) {
        guard let line, let item, var climb else { return }
        let id = Course.id(fingers: item), before = climb.tempo
        climb.seconds += now - began
        report = climb.count(turn, settings.push, isLate: settings.push.minutes > 0 && climb.seconds >= Double(60 * settings.push.minutes)).capitalizedFirst
        self.climb = climb
        _ = Speeds.shared.keep(climb, of: id, clean: turn == .clean ? before : nil)
        if turn != .free || climb.isOver { course.played(fingers: item, climb: climb, goal: settings.fingering.tempo(line)) }
        log.notice("push \(id, privacy: .public) \("\(turn)", privacy: .public): \(self.report!, privacy: .public)\(climb.isOver ? "; put away" : "", privacy: .public)")
        if climb.isOver {
            var found = Fingering.Shelf.shared[item]
            found?.tempo = max(climb.fastest ?? 0, Climb.slowest)
            if let reached = climb.fastest { found?.notes = notes(line, reached) }
            Fingering.Shelf.shared[item] = found
            return said()
        }
        go()
    }

    /// The comparison is over: the way that was clean more often is kept; without a difference it is the player's own.
    private func decide() {
        guard let line, let trial else { return }
        let isTwo = other != nil && trial.rounds.contains { $0.way == 1 }, winner = trial.winner, way = winner == 1 ? other! : told
        func times(_ way: Int) -> Int { trial.rounds.filter { $0.way == way && $0.isClean == true }.count }
        func say(_ count: Int) -> String { ["not once", "once", "twice"].indices.contains(count) ? ["not once", "once", "twice"][count] : "\(count) times" }
        let clean = [trial.clean(winner == 1 ? 1 : 0), winner == nil && isTwo ? trial.clean(1) : nil].compactMap { $0 }.max()
        report = trial.isSkipped ? other == nil ? "Kept, in free tempo." : "Your fingers stay: without a beat the two ways are not compared." : !isTwo ? clean.map { "Clean at \($0): kept." } ?? "Kept. It was not clean yet, so the next day begins slower."
            : winner == 1 ? "The other way is kept: clean \(say(times(1))), yours \(say(times(0)))." : winner == 0 ? "Your fingers stay: clean \(say(times(0))), the other way \(say(times(1)))."
            : clean == nil ? "Neither way was clean yet. Your fingers stay, and the next day begins slower." : "No difference: your fingers stay."
        if item != nil { report! += settings.autoFingers ? " It comes back tomorrow, without numbers." : " It stands in the list of passages, and comes back without numbers when you tap it." }
        log.notice("fingering kept \(winner == 1 ? "the other way" : "the own way", privacy: .public): \(self.report!, privacy: .public)")
        told = way
        if let item {
            let tempo = clean ?? max(Climb.slowest, settings.fingering.tempos(line)[0] * 3 / 4)
            Fingering.Shelf.shared[item] = .init(source: line.source, from: line.from, bars: line.sheet.bars.count, hand: line.hand, fingers: way, tempo: tempo, day: course.today(), isOwn: winner != 1, ends: line.ends,
                                                 sheet: line.source.hasPrefix("own/") || line.isMoved ? line.sheet : nil, title: line.source.hasPrefix("own/") || line.isMoved ? line.title : nil, notes: clean.map { notes(line, $0) }, moved: line.moved.isEmpty ? nil : line.moved, isMoved: line.isMoved ? true : nil)
            course.found(item, tempo: tempo, goal: settings.fingering.tempo(line))
        }
        said()
    }

    /// How fast a scale would go for whom this one is clean at a tempo.
    private func notes(_ line: Fingering.Line, _ tempo: Int) -> Double { Double(tempo) * line.density / Fingering.Speed.ease(line.stage) }

    private func said() {
        phase = .said
        go()
    }

    // MARK: Keys

    func key(_ key: Int, _ down: Bool, at time: Double, velocity: Int = 0) {
        guard isOn else { return pressed = [] }
        if down { pressed.insert(key) } else { pressed.remove(key) }
        if isResting {
            if down { go() }
            return
        }
        switch phase {
        case .tell where down:
            // Of the white keys five say a finger; when all is told, a black one says that this is it.
            if telling?.isDone == true, Fingers.isBlack(key) { confirm() } else { telling?.press(key) }
        case .reach(_, let low, let high):
            // Held in any octave, and wider is as good.
            if down, pressed.count == 2, Fingering.span(Array(pressed)) >= Fingering.span([low, high]) - 0.3 { measured(isHeld: true) }
        case .groups where down:
            walk?.press(key)
            if walk?.isOver == true { leaveGroups() }
        case .compare, .play: rounds.key(key, down, at: time, velocity: velocity)
        default: break
        }
    }

    func sustain(_ down: Bool, _ time: Double) { rounds.sustain(down, time) }
}

/// Plays a passage at its tempo, counted off and with the metronome, and judges it: a round of Fingering, or a group of notes at a wall. In free tempo it only shows what was struck.
@MainActor @Observable
final class RoundPlayer {
    private(set) var passage: Passage?
    /// Beats until the music begins, 0 and more once it has.
    private(set) var beat: Int?
    /// It is played in free tempo until the player says that it is over.
    private(set) var isFree = false
    /// Not all of its notes were struck in order yet.
    var awaitsNotes: Bool { isFree && passage?.isThrough == false }
    /// The player left out the beat of what comes at speed, and played it so many times.
    var isLoose = false { didSet { times = 0 } }
    @ObservationIgnored private var times = 0
    @ObservationIgnored private var held: [Int: Int] = [:]
    @ObservationIgnored private var isPedalDown = false
    @ObservationIgnored private let player: Player
    @ObservationIgnored private let statistics: Statistics

    init(_ player: Player, _ statistics: Statistics) { (self.player, self.statistics) = (player, statistics) }

    /// `forgets`: what was begun leaves no colours.
    func halt(forgets: Bool) {
        player.stopClicks()
        (beat, isFree, held) = (nil, false, [:])
        if forgets, passage?.isScheduled == true { passage = nil }
    }
    func clear() { (passage, isFree, isLoose) = (nil, false, false) }
    /// The player is done with it in free tempo. With enough of its notes, or after as many times as one tries a thing on a day, that was all of it.
    func loosely(_ enough: Double, _ most: Int) -> (isOver: Bool, words: String) {
        let share = passage?.found ?? 0, words = "Free tempo: \(AtSight.percent(share))% of the notes"
        times += 1
        log.notice("in free tempo by hand: \(share) of its notes, time \(self.times)")
        guard share >= enough || times >= most else { return (false, words + ", once more") }
        times = 0
        return (true, words)
    }

    /// Without a beat: it waits for the first key, at once or after a count-off where that is set.
    func wait(_ passage: Passage, _ settings: Settings, look: Double) async throws {
        (self.passage, beat, isFree, held) = (passage, nil, false, [:])
        if settings.countsFree {
            let (before, start) = countOff(passage, settings, look)
            for number in (-before)..<0 { try await go(to: number, of: passage, from: start, settings) }
            try await pause(start - now)
            player.stopClicks()
            beat = nil
        }
        isFree = true
        passage.free()
    }
    func done() {
        passage?.finish(at: now)
        isFree = false
    }

    /// Ends when the last note is over. `look`: seconds before the count.
    func play(_ passage: Passage, _ settings: Settings, look: Double) async throws {
        self.passage = passage
        let piece = passage.piece, (before, start) = countOff(passage, settings, look)
        passage.schedule(start: start, tick: passage.pace)
        passage.tell(piece.notes.filter { $0.touch != .grace })
        for number in (-before)... {
            let own = passage.beats[number]
            guard own.tick < piece.ticks else { break }
            // After a fermata the beat waits for the next key.
            while let stop = passage.fermatas.first, stop <= own.tick {
                try await pause(max(0.01, passage.start + passage.sounds(stop) * passage.pace - 0.02 - now))
                _ = passage.stand(at: now, isStruck: false)
            }
            try await go(to: number, of: passage, from: passage.start, settings)
            passage.advance(to: now)
            passage.score(at: now)
        }
        // A last note may still come late, and a key may still be down.
        try await pause(passage.end + 0.7 - now)
        passage.advance(to: now)
        passage.score(at: passage.end + 1)
        passage.judge()
        _ = passage.express(touch: 0)
        player.stopClicks()
        beat = nil
        try Task.checkCancellation()
    }

    /// How many beats come before the music, as many as fill the time that is set, and when the music begins.
    private func countOff(_ passage: Passage, _ settings: Settings, _ look: Double) -> (beats: Int, start: Double) {
        let beats = max(1, passage.beats.counted(settings.countdown, at: passage.pace))
        player.startClicks(settings)
        (beat, held) = (-beats, [:])
        return (beats, now + 0.4 + look - passage.sounds(passage.beats[-beats].tick) * passage.pace)
    }

    /// Ends when that beat begins. Those before the music always sound.
    private func go(to number: Int, of passage: Passage, from start: Double, _ settings: Settings) async throws {
        let own = passage.beats[number], at = start + passage.sounds(own.tick) * passage.pace
        try await pause(at - 0.1 - now)
        if number < 0 || settings.metronome {
            player.click(at: at, strong: own.isStrong)
            for tick in passage.ticks(after: number, settings) where tick < passage.fermatas.first ?? .max { player.click(at: start + passage.sounds(tick) * passage.pace, strong: false, between: true) }
        }
        try await pause(at - now)
        beat = number
    }

    func key(_ key: Int, _ down: Bool, at time: Double, velocity: Int) {
        guard let passage, passage.isScheduled, isFree || beat != nil else { return }
        let struck = velocity > 0 ? velocity : statistics.notes.velocities([key]).first ?? 64
        if isFree {
            if down { passage.follow(passage.own(key, at: time), at: time, velocity: struck) }
            return
        }
        if down { _ = passage.stand(at: time, isStruck: true) }
        passage.keep(key, down, struck, at: time)
        passage.advance(to: time)
        guard down else {
            if let due = held.removeValue(forKey: key) { passage.release(due, at: time, pedal: isPedalDown) }
            return
        }
        let own = passage.own(key, at: time)
        if let match = passage.match(own, at: time) {
            passage.press(match.due, late: match.late, velocity: struck)
            held[key] = match.due
        } else if time > passage.start - passage.reach { passage.pressWrong(own, at: time) }
    }

    func sustain(_ down: Bool, _ time: Double) {
        isPedalDown = down
        if let passage, passage.isScheduled, beat != nil { passage.keep(pedal: down, at: time) }
    }
}

extension Fingerer: Engine {
    var usesRightPedal: Bool { true }
    var isOut: Bool { isEmpty }
    func guide(_ settings: Settings) -> Guide? { guide }
}

extension Piece {
    /// The same, with these notes in the other hand: they stay on their staff.
    func divided(_ moved: [Fingering.Moved]) -> Piece {
        guard !moved.isEmpty else { return self }
        let own = notes.map { note in
            guard moved.contains(where: { $0.holds(note) }) else { return note }
            return Note(key: note.key, start: note.start, end: note.end, staff: 1 - note.staff, voice: note.voice, touch: note.touch, row: note.row ?? note.staff, ties: note.ties, marks: note.marks)
        }
        return Piece(exercise: exercise, key: key, beats: beats, unit: unit, upbeat: upbeat, ticks: ticks, notes: own, lines: lines, signs: signs, sung: sung, swings: swings, extras: extras, counted: counted)
    }

    /// The same, with these moments of a hand rolled: their notes may come one after the other.
    func rolled(_ moments: [(staff: Int, tick: Int)]) -> Piece {
        guard !moments.isEmpty else { return self }
        let own = notes.map { note in
            guard note.key > 0, [.plain, .legato, .tenuto, .portato].contains(note.touch), moments.contains(where: { $0.staff == note.staff && $0.tick == note.start }) else { return note }
            return Note(key: note.key, start: note.start, end: note.end, staff: note.staff, voice: note.voice, touch: .rolled, row: note.row, ties: note.ties, marks: note.marks)
        }
        return Piece(exercise: exercise, key: key, beats: beats, unit: unit, upbeat: upbeat, ticks: ticks, notes: own, lines: lines, signs: signs, sung: sung, swings: swings, extras: extras, counted: counted)
    }
}
