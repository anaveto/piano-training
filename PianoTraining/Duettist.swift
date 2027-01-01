import Foundation
import Observation

/// Playing with others: the app plays the other part, and says how far the two were apart.
@MainActor @Observable
final class Duettist {
    let verdict = OwnVerdict()
    /// `ready`: until the pedal is pressed. `said`: between two pieces, with what there is to say of the last one.
    enum Phase { case stopped, ready, playing, said }

    private(set) var phase = Phase.stopped
    private(set) var exercise: OthersExercise?
    /// It is the first time of this step: nothing counts.
    /// Beats that are left of the count-off; nil once the music goes.
    private(set) var countdown: Int?
    /// The bar on the page that sounds, and whether the user leads there.
    private(set) var bar = 0
    private(set) var isLeading = false
    /// The bar that the partner plays alone before the page begins, and how many there are.
    struct Wait: Equatable { let bar: Int, of: Int }
    private(set) var waiting: Wait?
    /// When the partner breathes in, and when it comes in, by the host clock.
    private(set) var breath: ClosedRange<Double>?
    /// The partner has just done something that is not on the page.
    private(set) var surprise: String?
    private(set) var pressed: [Int: Bool] = [:]
    private(set) var report: String?
    private(set) var isGood = false
    private(set) var points = 0.0
    private(set) var count = 0
    var accuracy: Double? { count == 0 ? nil : points / Double(count) }

    @ObservationIgnored private var item: String?
    @ObservationIgnored private var run: OthersRun?
    /// There is no music for what is chosen, or none that lies on the keys.
    private(set) var isEmpty = false
    /// What the player is told on few keys.
    var octaves: String? { exercise.flatMap { Room.octaves($0.lift(on: settings.room)) } }
    @ObservationIgnored private var tallies: [String: Tally] = [:]
    /// What was played last: in the pause the next one is there already.
    @ObservationIgnored private var last: (exercise: OthersExercise?, item: String?, tried: Int)?
    /// How often this music came by now; it comes again until it is good.
    @ObservationIgnored private var tried = 0
    /// The tempos that the player set since the page opened, as a share of what the app gave, by step and stage.
    @ObservationIgnored private var byHand: [String: Double] = [:]
    /// The player changed a setting on the page of the music, and it is to be kept.
    @ObservationIgnored var onSetting: ((@escaping (inout Settings) -> Void) -> Void)?
    @ObservationIgnored private var turn = Int.random(in: 0..<1000)
    @ObservationIgnored private var settings = Settings()
    @ObservationIgnored private var task: Task<Void, Never>?
    /// What was played and waits for the player's own verdict: only then it counts.
    @ObservationIgnored private var open: (run: OthersRun, result: OthersRun.Result)?
    /// This piece was over when the player was asked: the next one comes.
    @ObservationIgnored private var isPast = false
    /// The bars of the page that the app found wrong, in the player's own verdict.
    private(set) var faults: [Int: Mark] = [:]
    @ObservationIgnored private let player: Player
    @ObservationIgnored private let statistics: Statistics
    let course: Course
    /// Asked before each piece: automatic practice goes on to another training.
    @ObservationIgnored var isOver: (() -> Bool)?
    /// Nothing that it trains can be played: automatic practice goes on to another training, too.
    @ObservationIgnored var onEmpty: (() -> Void)?
    /// What had no music since the start: it makes room for the others. And what is to be taken for such, by a test.
    @ObservationIgnored private var missing: Set<String> = []
    @ObservationIgnored var lacks: (String) -> Bool = { _ in false }

    init(_ player: Player, _ statistics: Statistics, _ course: Course) { (self.player, self.statistics, self.course) = (player, statistics, course) }

    /// Counts anew.
    func enter() {
        (points, count, tallies, report) = (0, 0, [:], nil)
        statistics.begin(.others)
        course.begin(SkillMap.shared.gaps(.others))
        Task.detached { _ = Duets.shared.curves.count }
    }

    func start(_ settings: Settings, waiting: Bool) {
        self.settings = settings
        log.notice("playing with others starts\(waiting ? ", waits for the pedal" : "", privacy: .public)")
        close()
        course.skipped.subtract(missing)
        missing = []
        if exercise == nil || isPast { choose() }
        waiting && exercise != nil ? phase = .ready : play()
    }

    /// The settings were changed: the music begins anew where it is judged or heard by other rules, and gives its place to another one where they ask for that.
    func adopt(_ new: Settings) {
        guard new != settings else { return }
        let act = new.changes(since: settings).map { Effect.of($0, in: .others, isAutomatic: new.autoOthers && settings.autoOthers) }.max() ?? .none
        course.adopt(new)
        settings = new
        // One that is over waits for the player's verdict, and the next one comes by the new settings.
        guard phase != .stopped, act >= .rules, !isPast else { return }
        let runs = phase == .playing || phase == .said
        halt()
        if act == .made || act == .choice && !(new.autoOthers && item.map(course.asks) == true) {
            log.notice("playing with others: \(self.exercise?.mark ?? "", privacy: .public) is gone by the new settings")
            (exercise, last, tried) = (nil, nil, 0)
            choose()
        }
        runs || exercise == nil ? play() : (phase = .ready)
    }

    /// The pedal: begins, and stops; the piece then begins anew.
    func toggle() {
        guard phase != .stopped else { return }
        if phase == .ready { return play() }
        log.notice("playing with others stopped by the pedal")
        halt()
        phase = .ready
    }

    func stop() {
        if phase != .stopped { log.notice("playing with others stops") }
        // Left before the player's verdict: it counts all the same.
        close()
        halt()
        phase = .stopped
    }

    private func halt() {
        task?.cancel()
        player.stop()
        player.stopClicks()
        (countdown, bar, breath, surprise, pressed, isLeading, waiting) = (nil, 0, nil, nil, [:], false, nil)
    }

    var guide: Guide? { exercise.flatMap { Guide.of(.others, "\($0.step.rawValue):\($0.stage)", settings, .init(isCheckUp: settings.autoOthers && course.isPlacing, isSwung: $0.isSwung)) } }
    /// The partner plays, and the user counts or waits for it.
    var isAttended: Bool { phase == .playing && (countdown != nil || run.map { !$0.waitsForStart } ?? false) }

    func key(_ note: Int, _ down: Bool, at time: Double, velocity: Int = 0) {
        guard phase == .playing, run != nil else { return pressed[note] = nil }
        guard down else {
            pressed[note] = nil
            run!.release(note, at: time)
            return
        }
        // Before the first beat the hands find their place.
        if !run!.waitsForStart, run!.tick(time) < (run!.exercise.moments.first?.tick ?? 0) - 1.25 * run!.exercise.beat { return }
        pressed[note] = run!.press(note, velocity, at: time)
    }

    /// Where the music is on the page, by a time of the host clock.
    func position(_ time: Double) -> Double? {
        guard phase == .playing, let run, run.isBegun else { return nil }
        return run.exercise.page(run.place(time))
    }

    // MARK: Which music

    private func choose() {
        let own = settings.others
        defer { isEmpty = exercise == nil }
        turn += 1
        (faults, isPast) = ([:], false)
        if settings.autoOthers {
            guard !course.isEmpty else { return exercise = nil }
            let last = item, next = course.next(not: item)
            // Until it is good, but for things that go wrong: they come once.
            if let exercise, next == last, tried > 0, tried < own.tries, !isGood, exercise.step != .trouble { return }
            (item, tried) = (next, 0)
            guard let (step, stage) = OthersStep.split(next) else { return exercise = nil }
            exercise = lacks(next) ? nil : made(step, stage, level: course.duetLevel(step), share: [0.8, 0.9, 1][stage - 1])
            if let own = exercise, let share = byHand[next], settings.others.fixed == 0 { exercise = own.at(own.tempo * share) }
            if exercise == nil, leavesOut(next) { return choose() }
        } else {
            if exercise != nil, tried > 0, tried < own.tries, !isGood, own.step != .trouble { return }
            (item, tried) = (nil, 0)
            let (step, stage) = course.swaps.of(["\(own.step.rawValue):\(own.stage)"]).first.flatMap(OthersStep.split) ?? (own.step, own.stage)
            exercise = made(step, stage, level: min(10, max(1, own.level + course.swaps.levels)), share: Double(own.share) / 100)
        }
    }

    /// What has no music makes room for another one, and in a check-up for what is easier; false when there was no other one.
    private func leavesOut(_ next: String) -> Bool {
        if course.isPlacing {
            course.pass(next)
            return true
        }
        course.skipped.insert(next)
        return missing.insert(next).inserted
    }

    private func made(_ step: OthersStep, _ stage: Int, level: Double, share: Double) -> OthersExercise? {
        let set = settings.autoOthers && settings.others.fixed > 0 ? Double(settings.others.fixed) : nil
        let own = settings.others, room = settings.room
        var ways = [(own: own, tries: room.isWhole ? 12 : own.part == .any ? 6 : 60)], tune = own
        tune.part = .tune
        // Most piano parts go farther than few keys do: the user then has the tune, and the app the piano. Automatic practice goes on with any tune where the chosen music has none.
        if !room.isWhole, own.part == .any { ways.append((tune, 12)) }
        (tune.partners, tune.pieces, tune.tunes) = ([], [], [])
        if !room.isWhole, settings.autoOthers { ways.append((tune, 40)) }
        for (chosen, tries) in ways {
            for _ in 0..<tries {
                defer { turn += 1 }
                guard var made = made(step, stage, chosen, level: level, share: share, at: set), made.fits(room) else { continue }
                made.isInstead = chosen.part != own.part
                return made
            }
        }
        log.error("nothing to play for \(step.rawValue, privacy: .public):\(stage)")
        return nil
    }

    /// What is chosen by hand has the tempo that is set there.
    private var least: Int { settings.autoOthers ? settings.others.slowest : 0 }
    /// One try, with what is chosen.
    private func made(_ step: OthersStep, _ stage: Int, _ own: Others, level: Double, share: Double, at set: Double?) -> OthersExercise? {
        if step == .band { return OthersExercise.band(stage, own, of: .shared, tempo: max((100 * share).rounded(), Double(least)), turn: turn, swings: settings.leads.swings, at: set, on: settings.room, isSeen: course.isSeen) }
        guard let (number, cut) = Duets.shared.choose(step, stage, level: level, turn: turn, own, isSeen: course.isSeen) else { return nil }
        do {
            let (piece, music) = try Duets.shared.taken(number, cut, own)
            if let made = OthersExercise(step, stage, piece, cut, music, curves: Duets.shared.curves, turn: turn, tempo: share, least: least, at: set) { return made }
            log.notice("no exercise \(step.rawValue, privacy: .public):\(stage) from \(Duets.mark(piece, cut), privacy: .public)")
        } catch { log.error("\(Duets.shared.pieces[number].id, privacy: .public): \(error, privacy: .public)") }
        return nil
    }

    // MARK: The tempo by hand

    /// The beat of the music that is there, in the pause already of the next one.
    var timing: Timing? { phase == .stopped || verdict.isOpen || isPast ? nil : exercise.map { Timing(tempo: $0.beatsAMinute, isFree: $0.isLoose) } }

    /// The music begins again at this tempo, and what was played of it counts for nothing. What comes after it in this stage is as much slower or faster.
    func set(tempo beats: Int) {
        let beats = min(Timing.range.upperBound, max(Timing.range.lowerBound, beats))
        guard let now = timing, !now.isFree, now.tempo != beats, let old = exercise else { return }
        let own = old.at(Double(beats) * old.beat / 480), first = old.tempo / old.share
        if !settings.autoOthers { keep { $0.others.share = Int((Double($0.others.share) * own.tempo / first).rounded()) } } else if settings.others.fixed > 0 { keep { $0.others.fixed = Int(own.tempo.rounded()) } } else if let item { byHand[item] = own.share }
        change(own, "at \(beats)")
    }
    /// It is kept as the setting of the training, and what is there goes on with it.
    private func keep(_ change: @escaping (inout Settings) -> Void) {
        var new = settings
        change(&new)
        let others = new.others
        settings = new
        onSetting? { ($0.others.share, $0.others.fixed) = (others.share, others.fixed) }
    }

    /// Without a beat the partner waits for each note of the player's. And with it again.
    func set(free: Bool) {
        guard let now = timing, now.isFree != free, var own = exercise else { return }
        own.isLoose = free
        change(own, free ? "in free tempo" : "with the beat")
    }

    private func change(_ new: OthersExercise, _ why: String) {
        let runs = phase == .playing
        if runs { halt() }
        exercise = new
        log.notice("by hand: \(new.mark, privacy: .public) \(why, privacy: .public)")
        if runs { play() }
    }

    // MARK: Playing

    private func play() {
        guard let exercise else {
            stop()
            onEmpty?()
            return
        }
        halt()
        // A message that waits comes before the count.
        if Notices.shared.gap() { return phase = .ready }
        phase = .playing
        var own = exercise
        own.loose = Double(settings.others.close) / 100
        run = OthersRun(own, lift: settings.room.isWhole ? nil : own.lift(on: settings.room))
        let base = Double(player.velocity * settings.others.loud) / 100
        player.startClicks(settings, with: exercise.notes.first { $0.by != .piano }?.by)
        log.notice("others \(exercise.step.rawValue, privacy: .public):\(exercise.stage) \(exercise.mark, privacy: .public) level=\(exercise.level) tempo=\(exercise.tempo) from=\(exercise.from) to=\(exercise.total) moments=\(exercise.moments.count) notes=\(exercise.notes.count) drums=\(exercise.groove, privacy: .public):\(exercise.strokes.count) again=\(self.tried)")
        task = Task { do { try await go(exercise, base) } catch is CancellationError {} catch { log.error("sound failed: \(error, privacy: .public)") } }
    }

    private func sounding(_ all: [(note: OthersExercise.Note, on: Double, off: Double)], _ base: Double, from: Double) -> [Sheet.Sounding] {
        all.map { Sheet.Sounding(key: $0.note.key, on: $0.on - from, off: $0.off - from, velocity: Int((base * $0.note.force).rounded()), by: $0.note.by) }
    }

    private func go(_ exercise: OthersExercise, _ base: Double) async throws {
        // It was halted before it began: the performance that is there now is another one.
        try Task.checkCancellation()
        let plan = exercise.plan, pulse = exercise.pulse(exercise.from + 1), count = exercise.isLoose && !settings.countsFree ? [] : exercise.countOff(settings.countdown), beats = count.count, waits = exercise.waitsForStart, begin = now + 0.6 + Double(beats) * pulse
        for beat in 0..<beats { player.click(at: begin + Double(beat - beats) * pulse, strong: count[beat]) }
        /// The first tick of the performance is then.
        let zero = begin - plan.time(exercise.from)
        if !waits {
            run!.begin(at: zero)
            if !run!.follows {
                let all = run!.due(begin, until: .infinity), own = run!
                let drums: [(beat: Style.Beat, time: Double)] = settings.harmony.drums ? exercise.strokes.map { ($0, own.time(Double($0.tick))) } : []
                let start = (all.map(\.on) + drums.map(\.time)).min() ?? begin
                // A stroke ends by itself.
                try player.perform(sounding(all, base, from: start) + drums.map { beat, time in
                    Sheet.Sounding(key: beat.key, on: time - start, off: time - start + 0.05, velocity: Int((127 * beat.force * Double(settings.harmony.drumming) / 100).rounded()), by: .drums)
                }, at: start)
            }
        } else { player.stop() }
        let isBand = exercise.step == .band && !settings.harmony.drums
        if isBand || settings.others.clicks, !run!.follows { tick(exercise, halves: isBand) }
        // For the stand-in keyboard of the page tests: when it begins, and each moment in seconds from there.
        let first = exercise.moments.first.map { waits ? plan.time($0.tick) : 0 } ?? 0, start = waits ? begin : zero
        log.debug("duet begin=\(start)")
        let lift = run!.lift ?? 0
        for from in stride(from: 0, to: exercise.moments.count, by: 16) {
            log.debug("duet \(exercise.moments[from..<min(from + 16, exercise.moments.count)].map { "\(((plan.time($0.tick) - first) * 1000).rounded() / 1000):\($0.keys.sorted().map { String($0 + lift) }.joined(separator: "+"))" }.joined(separator: " "), privacy: .public)")
        }
        for beat in 0..<beats {
            try await pause(begin + Double(beat - beats) * pulse - now)
            countdown = beats - beat
        }
        try await pause(begin - now)
        countdown = nil
        var next = 0
        let ahead = player.ahead(for: Set(exercise.notes.map(\.by)))
        while true {
            try await pause(0.025)
            try Task.checkCancellation()
            guard var own = run else { return }
            let time = now
            if own.isBegun {
                if own.follows {
                    let all = own.due(time, until: time + ahead)
                    run = own
                    if !all.isEmpty {
                        let start = all.map(\.on).min()!
                        try player.perform(sounding(all, base, from: start), at: start, follows: true)
                    }
                }
                show(own, time)
                // At a jump the first stage says what the partner did, a bar later.
                if next < exercise.jumps.count, own.tick(time) > exercise.jumps[next].at + exercise.firstBar {
                    if exercise.stage == 1 { surprise = "\(exercise.partner.prefix(1).uppercased())\(exercise.partner.dropFirst()) \(exercise.jumps[next].what)" }
                    next += 1
                }
                if own.isOver(time) { break }
            }
        }
        if exercise.isLoose {
            // Without a beat nothing of it counts, and the next one comes.
            log.notice("in free tempo by hand: \(exercise.mark, privacy: .public)")
            (report, isGood, tried) = ("Free tempo", false, max(1, settings.others.tries))
            course.see(pages: [exercise.mark])
            return try await goOn()
        }
        guard let played = run else { return }
        let result = played.result(volume: Int(base), latest: now)
        if asks, result.isPlayed { return ask(played, result) }
        finish(played, result)
        try await goOn()
    }

    /// The next one, after a while: with it the page changes.
    private func goOn() async throws {
        guard let exercise else { return stop() }
        if isOver?() == true { return stop() }
        clear()
        let pulse = exercise.pulse(exercise.from + 1)
        last = (exercise, item, tried)
        choose()
        try await pause(max(3, Double(settings.gap) * pulse))
        play()
    }

    /// Whether the user may have this music once more, or the next one: not in a check-up, and not before the verdict.
    var isOpen: Bool { phase != .stopped && !verdict.isOpen && !course.isPlacing }

    /// The music that is there, and in the pause the one that is just over, from its beginning.
    func again() {
        guard isOpen else { return }
        if phase == .said, let last { (exercise, item, tried) = last }
        play()
    }
    /// The one that comes next, at once; what is played now is left out.
    func next() {
        guard isOpen else { return }
        let isChosen = phase == .said && tried == 0
        halt()
        if isOver?() == true { return stop() }
        if !isChosen {
            tried = max(1, settings.others.tries)
            choose()
        }
        play()
    }

    /// The music is over.
    private func clear() {
        phase = .said
        (countdown, breath, surprise, pressed, isLeading) = (nil, nil, nil, [:], false)
    }

    /// Whether the player says first how it went, in a check-up as well.
    var asks: Bool { settings.asksVerdict(.others) }

    /// The player says first how it went, also after a round without a mark. A mark is on a bar of the page.
    private func ask(_ run: OthersRun, _ result: OthersRun.Result) {
        let exercise = run.exercise, room = settings.room
        open = (run, result)
        isPast = true
        clear()
        verdict.ask(.others, settings, .init { key in
            exercise.places(key, on: room)
        } judge: { [weak self] in
            guard let self else { return .init(isCorrect: true, mistakes: []) }
            let lost = result.lost.map { exercise.place($0) }, off = result.off.map { exercise.place($0) }
            (report, isGood) = (result.text(exercise), result.isGood)
            faults = Dictionary((lost.map { ($0.note!, Mark.wrong) }) + off.map { ($0.note!, .off) }) { first, _ in first }
            // A bar that was only not near enough is a mistake where no other was lost.
            return .init(isCorrect: result.isGood, mistakes: lost.isEmpty ? off : lost, hasMore: !lost.isEmpty || !off.isEmpty, count: { [weak self] in self?.close($0) })
        } goOn: { [weak self] in
            guard let self else { return }
            report = [verdict.said, report].compactMap { $0 }.joined(separator: "\n")
            task = Task { try? await self.goOn() }
        })
    }

    /// The verdict on what is over. `mine`: the player says that the app is wrong.
    private func close(_ mine: OwnVerdict.Mine? = nil) {
        guard var own = open else { return }
        open = nil
        if let mine { own.result.overrule(mine, bars: own.run.exercise.sheet.bars.count) }
        finish(own.run, own.result)
    }

    /// The beat by the metronome; with a band whose drums are off its halves, too, or its thirds.
    private func tick(_ exercise: OthersExercise, halves: Bool) {
        guard let run else { return }
        var tick = 0.0
        let parts = halves ? exercise.beat == 720 ? 3 : 2 : 1
        while tick < exercise.total {
            let line = exercise.lines.last { $0.tick <= tick }?.tick ?? 0, isFirst = tick == line
            if !exercise.isStop(tick) {
                player.click(at: run.time(tick), strong: isFirst)
                for part in 1..<parts {
                    let now = tick + exercise.beat * Double(part) / Double(parts)
                    if now < exercise.total, !exercise.isStop(now) { player.click(at: run.time(now), strong: false, between: true) }
                }
            }
            tick += exercise.beat
        }
    }

    private func show(_ run: OthersRun, _ time: Double) {
        let tick = run.place(time), exercise = run.exercise, page = Int(exercise.page(tick)), now = exercise.lines.last { $0.tick <= tick }.map(\.page) ?? 0
        let bars = exercise.sheet.begins, place = max(0, (bars.lastIndex { $0 <= max(now, page) } ?? 0))
        if bar != min(place, exercise.sheet.bars.count - 1) { bar = min(place, exercise.sheet.bars.count - 1) }
        let long = exercise.lines.count > 1 ? exercise.lines[1].tick - exercise.lines[0].tick : 1920, all = Int((-exercise.from / long).rounded())
        let wait = tick < 0 && all > 0 ? Wait(bar: max(1, all - Int(-tick / long)), of: all) : nil
        if waiting != wait { waiting = wait }
        let leads = exercise.leads(at: tick)
        if isLeading != leads { isLeading = leads }
        // The breath: from a beat before the entry on.
        let entry = exercise.showsBreath && settings.others.breath ? exercise.breaths.first { $0 > tick && $0 - exercise.beat <= tick } : nil
        let own = entry.map { run.time($0 - exercise.beat)...run.time($0) }
        if (own == nil) != (breath == nil) { breath = own }
    }

    /// The music is left, and the next one comes; nothing of it counts. In a check-up it is "I can't play this". `level`: it was too easy or too hard.
    func skip(_ level: Level? = nil) {
        guard phase != .stopped, !isCheckUp || verdict.yields() else { return }
        let waits = phase == .ready
        log.notice("playing with others \(self.exercise?.title ?? "", privacy: .public) \(level?.rawValue ?? "skipped", privacy: .public)")
        if let exercise {
            statistics.notes.add(NoteLog.Left(training: Subject.others.rawValue, how: isCheckUp && level != .easy ? "could not play it" : level.how, exercise: "\(exercise.step.rawValue):\(exercise.stage) \(exercise.mark)", key: exercise.sheet.key(at: 0).rawValue, tempo: Int(exercise.tempo),
                                              title: exercise.title, automatic: settings.autoOthers))
        }
        verdict.drop()
        open = nil
        halt()
        if isCheckUp { if let item { course.pass(item, isEasy: level == .easy) } } else if let level { say(level) }
        if isOver?() == true { return stop() }
        (exercise, tried) = (nil, 0)
        choose()
        if !waits || exercise == nil { play() }
    }
    var isCheckUp: Bool { settings.autoOthers && course.isPlacing }

    private func say(_ level: Level) {
        guard let exercise else { return }
        let item = item ?? "\(exercise.step.rawValue):\(exercise.stage)", undo = course.wayBack(), said = course.say(level, of: item)
        // By hand one step is chosen. Where it has none after or before it, harder or easier music comes.
        if !settings.autoOthers, course.swaps.put(said, course) == nil { course.swaps.move(level) }
        statistics.note(said, course)
        course.tell(said) { [weak self] in
            undo()
            guard let self else { return }
            if settings.autoOthers { course.wanted = item }
            skip()
        }
    }

    private func finish(_ run: OthersRun, _ result: OthersRun.Result) {
        let exercise = run.exercise
        (report, isGood) = (result.text(exercise), result.isGood)
        guard result.isPlayed else { return }
        tried += 1
        let group = "\(exercise.step.rawValue):\(exercise.stage)"
        log.notice("report \(group, privacy: .public) \(result.isGood ? "good" : "not good", privacy: .public): \(self.report!, privacy: .public); pairs=\(result.pairs) lean=\(result.lean)")
        let notes = run.presses.map { press -> [Int] in
            let own = press.moment.flatMap { run.played[$0] }, off = own.map { Int((1000 * (press.time - $0.partner)).rounded()) } ?? 0
            return [press.moment.map { Int(exercise.moments[$0].tick) } ?? -1, press.key, 0, press.moment == nil ? 0 : 2, off, Int(1000 * ((press.end ?? press.time) - press.time)), press.velocity]
        }
        statistics.notes.add(NoteLog.Exercise(kind: "others", exercise: "\(group) \(exercise.mark)", key: exercise.sheet.key(at: 0).rawValue, tempo: Int(exercise.tempo), beat: 480, hand: nil, share: result.together, notes: notes, wrong: [], automatic: settings.autoOthers, title: exercise.title))
        (points, count) = (points + (result.gap == nil ? result.share : result.together) * Double(max(1, result.pairs)), count + max(1, result.pairs))
        tallies[group] = tallies[group, default: Tally()] + Tally(points: result.together * Double(max(1, result.pairs)), count: max(1, result.pairs))
        statistics.set(.others, tallies)
        if let item { course.played(others: item, mark: exercise.mark, level: exercise.level, isGood: result.isGood, notes: result.share, together: result.together, isSlow: exercise.isSlow, isInstead: exercise.isInstead) }
    }
}

extension OthersExercise {
    /// All that the user has to play lies on these keys, in one of the octaves; and so many half steps above the page.
    func fits(_ room: Room) -> Bool { room.fits(moments.lazy.flatMap(\.keys)) }
    @MainActor func lift(on room: Room) -> Int {
        let keys = moments.flatMap(\.keys)
        return keys.isEmpty ? 0 : room.lift(keys.min()!, keys.max()!)
    }

    /// A bar of the page, by its first tick there, as a place for a mark: its number, and where it begins.
    func place(_ page: Int) -> OwnVerdict.Place { OwnVerdict.Place(note: sheet.begins.lastIndex { $0 <= page } ?? 0, tick: page) }
    /// The bars in which a key is written for the user, one after the other; on few keys in any octave.
    func places(_ key: Int, on room: Room = .whole) -> [OwnVerdict.Place] {
        let isExact = room.hasOctaves(moments.flatMap(\.keys)), begins = sheet.begins, own = moments.filter { $0.keys.contains { isExact ? $0 == key : ($0 - key) % 12 == 0 } }.compactMap { moment in begins.last { $0 <= moment.page } }
        return Set(own).sorted().map(place)
    }
}

extension Duettist: Engine {
    var isOut: Bool { phase == .stopped && isEmpty }
    var usesRightPedal: Bool { true }
    func guide(_ settings: Settings) -> Guide? { guide }
    func hold() { if phase == .playing || phase == .said { toggle() } }
}
