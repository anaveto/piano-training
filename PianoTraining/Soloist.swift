import Foundation
import Observation

/// Improvisation: the app plays the chords, one key after the other, and looks at which notes fit.
@MainActor @Observable
final class Soloist {
    let verdict = OwnVerdict()
    /// `ready`: until the pedal is pressed. `said`: between two keys, with what there is to say of the last one.
    enum Phase { case stopped, ready, playing, said }

    private(set) var phase = Phase.stopped
    private(set) var exercise: SoloExercise?
    private(set) var tempo = 80
    /// The notes that fit stand on the keyboard on the page.
    private(set) var shows = true
    /// The last half beat that began; before `from` it is counted off, and `left` are the beats left of that.
    private(set) var beat = -4.0
    private(set) var left: Int?
    /// Where it begins, or goes on: the bar in which it was paused.
    private(set) var from = 0.0
    /// The keys that are down, with whether they fit; and those that the app plays.
    private(set) var pressed: [Int: Bool] = [:]
    private(set) var sounding: Set<Int> = []
    private(set) var report: String?
    private(set) var strays = 0
    private(set) var points = 0.0
    private(set) var count = 0
    /// Once the app has said its verdict beside the player's: the chords of the progression over which something was wrong, or only half right.
    private(set) var faults: [Int: Mark] = [:]
    var accuracy: Double? { count == 0 ? nil : points / Double(count) }

    /// A round in free tempo: the app plays what it has to play, and then the player has all the time.
    private(set) var isFree = false
    private(set) var asksDone = false
    /// What is to be copied or answered stays until it is right once.
    @ObservationIgnored private var reading: AtSight?
    /// The line that is looked for in free tempo.
    @ObservationIgnored private var follower: Follower?

    /// What an exercise is made of: the same line or the same fours for the same `number`, over the same idea, by other settings or as another round.
    private struct Recipe { let item: String; var step: SoloStep, notes: Int, bars: Int; let number: Int; var idea: Idea?, tunes = 1 }
    @ObservationIgnored private var recipe: Recipe?

    private typealias Own = (exercise: SoloExercise, recipe: Recipe, item: String?, tempo: Int, shows: Bool, reading: AtSight?, isFree: Bool)
    private var own: Own? { exercise.flatMap { exercise in recipe.map { (exercise, $0, item, tempo, shows, reading, isFree) } } }
    /// The key that was over last, and the one that waits while that is played once more.
    private var last: Own?
    @ObservationIgnored private var waiting: Own?
    /// Something of what is at hand was played, or heard.
    private var isBegun = false

    @ObservationIgnored private var item: String?
    @ObservationIgnored private var hits: [SoloExercise.Hit] = []
    @ObservationIgnored private var struck: [(time: Double, key: Int, velocity: Int, lasted: Double, end: Double?)] = []
    @ObservationIgnored private var tallies: [String: Tally] = [:]
    /// It is over, and the player has not said yet how it went.
    @ObservationIgnored private var open: SoloExercise?
    /// What stands on the page was asked about, and the next one is not chosen yet.
    @ObservationIgnored private var isPast = false
    /// When the first bar began, by the host clock.
    @ObservationIgnored private var begin = 0.0
    @ObservationIgnored private var deck: [String] = []
    @ObservationIgnored private var number = Int.random(in: 0..<1000)
    @ObservationIgnored private var settings = Settings()
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private let player: Player
    @ObservationIgnored private let statistics: Statistics
    let course: Course
    /// Asked before each key: automatic practice goes on to another training.
    @ObservationIgnored var isOver: (() -> Bool)?

    init(_ player: Player, _ statistics: Statistics, _ course: Course) { (self.player, self.statistics, self.course) = (player, statistics, course) }

    /// Counts anew.
    func enter() {
        (points, count, tallies, report) = (0, 0, [:], nil)
        statistics.begin(.solo)
        course.begin(SkillMap.shared.gaps(.solo))
        // Opened before the first song is wanted.
        if !Songs.all.isEmpty { Task.detached { _ = LeadBook.shared } }
    }

    func start(_ settings: Settings, waiting: Bool) {
        self.settings = settings
        log.notice("improvisation starts\(waiting ? ", waits for the pedal" : "")")
        close()
        if exercise == nil { choose() } else if isPast { goesOn() }
        waiting ? phase = .ready : play()
    }

    /// The settings were changed: the key that stands open begins again by them, unless they no longer ask for it. One that is over is judged as it was played.
    func adopt(_ new: Settings) {
        guard new != settings else { return }
        let paths = new.changes(since: settings), act = paths.map { Effect.of($0, in: .solo, isAutomatic: new.autoSolo && settings.autoSolo) }.max() ?? .none, wasAutomatic = settings.autoSolo
        course.adopt(new)
        settings = new
        guard act != .none, phase != .stopped else { return }
        let list = new.solo.list
        func stays(_ own: Own) -> Bool { new.autoSolo == wasAutomatic && (new.autoSolo ? own.item.map(course.asks) ?? true : own.tempo == new.solo.tempo && list.contains(own.recipe.item)) }
        func again(_ own: Own) -> Own? {
            let reading = new.once ? nil : own.reading, isFree = reading != nil && own.isFree
            // Of so many notes another idea.
            let recipe = new.autoSolo ? own.recipe : chosen(own.recipe.item, number: own.recipe.number, idea: own.recipe.notes == new.solo.few ? own.recipe.idea : nil)
            return made(recipe, isFree: isFree, isAgain: (reading?.runs ?? 0) > 0).map { ($0, recipe, own.item, own.tempo, shows(recipe.item), reading, isFree) }
        }
        waiting = waiting.flatMap { stays($0) ? again($0) : nil }
        if act >= .choice { deck = recipe.flatMap { list.firstIndex(of: $0.item) }.map { list[($0 + 1)...].reversed() } ?? [] }
        guard let own, !isPast else { return }
        let runs = phase == .playing || phase == .said, name = "\(own.exercise.progression.name ?? own.exercise.progression.title) in \(own.exercise.key.name)"
        halt()
        let next = stays(own) ? again(own) : nil
        if let next { take(next) } else {
            report = "“\(name)” is gone: the new settings ask for another key or another tempo"
            choose()
        }
        anew()
        log.notice("settings \(paths, privacy: .public): \(name, privacy: .public) \(next != nil ? "begins again" : "is gone", privacy: .public)")
        runs ? play() : (phase = .ready)
    }

    /// The pedal: begins, and stops; it goes on with the bar in which it was stopped.
    func toggle() {
        guard phase != .stopped else { return }
        if phase == .ready { return play() }
        // The bar before the user's part is counted anew; a round in free tempo begins anew.
        if phase == .playing, beat >= from, !isFree, let exercise {
            (from, isBegun) = (exercise.stage(at: beat) == .count ? -exercise.modelled : max(exercise.first, exercise.bar * (beat / exercise.bar).rounded(.down)), true)
        }
        struck.indices.filter { struck[$0].end == nil }.forEach { release($0, at: now) }
        log.notice("improvisation stopped by the pedal, goes on at beat \(self.from)")
        halt()
        phase = .ready
    }

    // MARK: What the player chooses in a break

    /// What "Once more" brings: the key at hand, or the one before where nothing of it was played yet.
    var repeated: SoloExercise? { phase != .ready ? nil : isBegun ? exercise : last?.exercise }

    /// From its beginning. One that was over is judged once more, and changes nothing of what comes next.
    func onceMore() {
        guard repeated != nil else { return }
        if !isBegun, let last {
            waiting = own
            take((last.exercise, last.recipe, nil, last.tempo, last.shows, nil, false))
        }
        anew()
        log.notice("improvisation once more: \(self.exercise?.progression.id ?? "", privacy: .public) in \(self.exercise?.key.name ?? "", privacy: .public)")
    }

    private func take(_ own: Own) { (exercise, recipe, item, tempo, shows, reading, isFree) = own }

    private func anew() {
        (hits, struck, faults, isPast, isBegun) = ([], [], [:], false, false)
        from = exercise?.first ?? 0
        (beat, left) = (from - 4, nil)
    }

    var guide: Guide? { exercise.flatMap { Guide.of(.solo, "\($0.progression.id):\($0.way.rawValue)", settings, .init(shown: shows ? .notes : .symbols, step: $0.step, isCheckUp: settings.autoSolo && course.isPlacing)) } }

    /// It is played, not counted off.
    var isAttended: Bool { [.playing, .said].contains(phase) && beat < max(-(exercise?.modelled ?? 0), from) }

    /// The app plays something alone that is to be answered.
    var takesTurns: Bool { exercise.map { $0.listened > 0 || $0.way == .fours && $0.step == .own } ?? false }
    var turn: Turn? {
        guard phase == .playing, takesTurns, let exercise else { return nil }
        if asksDone { return .play }
        // Counted off where it goes on.
        if beat < from, let left { return [.copy, .own].contains(exercise.stage(at: from)) ? .soon(left) : .listen }
        return exercise.left(at: beat).map { .soon($0) } ?? ([.copy, .own].contains(exercise.stage(at: beat)) ? .play : .listen)
    }

    func stop() {
        if phase != .stopped { log.notice("improvisation stops") }
        // Left before the player's verdict: it counts all the same.
        close()
        halt()
        phase = .stopped
    }

    private func halt() {
        task?.cancel()
        player.stop()
        player.stopClicks()
        (beat, left, sounding, pressed, asksDone) = (from - 4, nil, [], [:], false)
    }

    func key(_ note: Int, _ down: Bool, at time: Double, velocity: Int = 0) {
        guard phase == .playing, let exercise else { return pressed[note] = nil }
        guard down else {
            pressed[note] = nil
            if let index = struck.lastIndex(where: { $0.key == note }), struck[index].end == nil { release(index, at: time) }
            return
        }
        if asksDone { return follow(note, at: time, velocity, exercise) }
        let at = place(time)
        pressed[note] = exercise.isRight(note, at: max(-exercise.modelled, from, at))
        // Half a beat around the user's part belongs to it.
        if takesTurns, at < earliest || !exercise.isUsers(max(0, at - 0.55)) && !exercise.isUsers(max(0, at + 0.55)) { strays += 1 }
        guard at > earliest else { return }
        hits.append(.init(key: note, beat: at))
        struck.append((time, note, velocity, 0, nil))
    }

    /// In free tempo only what fits has a colour: the line where the hands are in it, in any octave, or what goes with a chord of the player's bars.
    private func follow(_ note: Int, at time: Double, _ velocity: Int, _ exercise: SoloExercise) {
        struck.append((time, note, velocity, 0, nil))
        guard follower != nil else {
            let own = exercise.moments.filter { $0.from >= exercise.opens && exercise.isUsers($0.from) }
            if own.contains(where: { $0.scale.contains(note % 12) }) { pressed[note] = true }
            return
        }
        follower!.hear([note % 12], at: time, velocity: velocity)
        guard follower!.isSure else { return }
        if follower!.fits { pressed[note] = true }
        beat = exercise.line[min(follower!.next, exercise.line.count - 1)].on
    }

    private func release(_ index: Int, at time: Double) { (struck[index].lasted, struck[index].end) = (time - struck[index].time, place(time)) }

    /// The beat at a time, without the swing.
    private func place(_ time: Double) -> Double {
        let beat = (time - begin) * Double(tempo) / 60
        return exercise?.isSwung == true ? SoloExercise.straight(beat, settings.solo.swing) : beat
    }

    /// From here on a key belongs to what begins, or goes on, with the bar at `from`.
    private var earliest: Double { let first = -(exercise?.modelled ?? 0); return from > first ? from - 0.25 : first - 0.55 }

    private func seconds(_ beat: Double) -> Double { (exercise?.isSwung == true ? SoloExercise.swung(beat, settings.solo.swing) : beat) * 60 / Double(tempo) }

    private func choose() {
        let own = settings.solo
        (faults, isPast, isBegun) = ([:], false, false)
        if let own = waiting {
            waiting = nil
            take(own)
            return from = own.exercise.first
        }
        (number, reading, isFree) = (number + 1, nil, false)
        if settings.autoSolo {
            let next = course.next(not: item)
            (item, tempo) = (next, max(20, Int(course.tempo(harmony: Harmony.group(next)).rounded())))
            // Eight bars of a tune until that is firm, then sixteen, and all of it once it is known.
            recipe = recipe(next, course.step(solo: next), notes: course.notes(solo: next), bars: course[next].stage == .known ? 0 : course.isFirm(next) ? 16 : 8)
        } else {
            if deck.isEmpty { deck = own.list.reversed() }
            (item, tempo) = (nil, own.tempo)
            recipe = deck.popLast().map { chosen($0, number: number) }
        }
        if let recipe { shows = shows(recipe.item) }
        exercise = recipe.flatMap { made($0) }
        from = exercise?.first ?? 0
        if exercise?.isAnswered == true, !settings.once, !isCheckUp { reading = AtSight() }
    }

    /// The notes that fit stand there; once it is firm the chord symbols are enough, and over a song they are from the beginning on. They do not tell the two notes.
    private func shows(_ item: String) -> Bool { settings.solo.shows && (!settings.autoSolo || Solo.way(item) == .few || !course.isFirm(item) && Songs.split(item) == nil) }

    /// By what the player chose. `idea`: the one that it had.
    private func chosen(_ item: String, number: Int, idea: Idea? = nil) -> Recipe {
        let own = settings.solo
        guard let idea else { return recipe(item, own.goal, notes: own.few, bars: own.length, number: number) }
        return Recipe(item: item, step: own.goal, notes: own.few, bars: own.length, number: number, idea: idea)
    }

    private func recipe(_ item: String, _ step: SoloStep, notes: Int, bars: Int, number: Int? = nil) -> Recipe {
        var out = Recipe(item: item, step: step, notes: notes, bars: bars, number: number ?? self.number)
        // A tune that was not met yet sounds twice.
        if let (song, _) = Songs.split(item) { out.tunes = course.isSeen(Songs.mark(song.id)) || course.sooner.contains(song.item(.half)) ? 1 : 2 }
        guard let (progression, way) = Solo.split(item) else { return out }
        // The first one that was not played yet and is what the way asks for; one of the others once all were.
        let all = Ideas.order(progression, way, notes: way == .tones ? notes : 0), open = all.filter { !course.isSeen($0.id) }
        out.idea = (open.isEmpty ? all.shuffled() : open).first { idea in
            var next = out
            next.idea = idea
            return made(next)?.source != nil
        }
        return out
    }

    /// What it was the first time, copied alone the other times: the player's own line comes only once.
    private func made(_ recipe: Recipe, isFree: Bool = false, isAgain: Bool = false) -> SoloExercise? {
        let own = settings.solo, step = !isAgain || recipe.step == .own ? recipe.step : .copy
        var plan = SoloExercise.Plan(listens: isFree || own.hears(step), matches: own.matches, frees: isAgain ? 0 : own.frees, along: own.along, rest: own.rest, tunes: recipe.tunes, writes: own.writes, step: step, notes: recipe.notes)
        if let (song, way) = Songs.split(recipe.item) {
            plan.listens = own.listens
            let exercise = LeadBook.shared.tunes.first { $0.id == song.id }.flatMap { SoloExercise($0, way, in: Harmony.key(recipe.item), bars: recipe.bars, chords: own.chords, bass: own.bass, plan: plan) }
            if exercise == nil { log.error("no exercise over \(recipe.item, privacy: .public)") }
            return exercise
        }
        guard let (progression, way) = Solo.split(recipe.item), let key = Harmony.key(recipe.item) else { return nil }
        plan.change = SoloChange.allCases[recipe.number % SoloChange.allCases.count]
        // Only an idea of one bar can be taken to the other chords.
        if step == .change, plan.change == .place, recipe.idea?.isBar == false { plan.change = .rhythm }
        return SoloExercise(progression, way, in: key, bars: own.bars, turn: recipe.number, chords: own.chords, bass: own.bass, plan: plan, idea: recipe.idea)
    }

    /// It is worked: another round of it follows.
    private var stays: Bool { reading?.isOver == false }

    /// The next round of what stays, in free tempo and with the beat in turn, or the next one. What nobody played comes as it was.
    private func goesOn() {
        guard stays, let recipe else { return choose() }
        if reading!.runs > 0 { isFree.toggle() }
        exercise = made(recipe, isFree: isFree, isAgain: reading!.runs > 0)
        (faults, isPast, isBegun, from) = ([:], false, false, exercise!.first)
    }

    /// Counts off, as sheet music does, and goes. `beats`: those between two exercises. What the app plays alone at the very start needs no count.
    private func play(after beats: Int? = nil) {
        guard let exercise else {
            log.error("no exercise for improvisation: \(self.item ?? "\(self.settings.solo.list.count) chosen", privacy: .public)")
            return stop()
        }
        halt()
        // A message that waits comes before the count.
        if Notices.shared.gap() { return phase = .ready }
        // Between two what was said of the last one stays while it counts.
        phase = beats == nil ? .playing : .said
        // What was played before the bar in which it goes on stays.
        let kept = hits.prefix { $0.beat < earliest }.count
        (hits, struck) = (Array(hits.prefix(kept)), Array(struck.prefix(kept)))
        follower = nil
        player.startClicks(settings)
        let isSong = exercise.tune != nil, hears = from == exercise.first && exercise.listened > 0
        // Over a song a bar of its own metre is counted.
        let first = from - (isSong ? beats == nil && hears ? 0 : exercise.counted : Double(beats ?? (hears ? 0 : settings.countdown))), lead = -seconds(from)
        let sounds = (exercise.backing + exercise.phrases).filter { $0.on >= from && (!isFree || $0.on < exercise.opens) }.map { note in
            Sheet.Sounding(key: note.key, on: lead + seconds(note.on), off: lead + seconds(note.off), velocity: Int(Double(player.velocity) * note.force))
        }
        begin = now + (beats == nil ? max(0.1, settings.countWait) : 0.1) - seconds(first)
        log.notice("solo\(self.isFree ? " in free tempo" : "", privacy: .public) \(exercise.progression.id, privacy: .public):\(exercise.way.rawValue, privacy: .public) in \(exercise.key.name, privacy: .public) bars=\(exercise.bars) tempo=\(self.tempo) from=\(self.from) counted=\(self.from - first) swing=\(exercise.isSwung ? self.settings.solo.swing : 50)")
        func list(_ notes: Set<Int>) -> String { notes.sorted().map { "\($0)" }.joined(separator: ",") }
        for own in exercise.moments { log.debug("over \(own.symbol, privacy: .public) from=\(own.from) to=\(own.to) tones=\(list(own.tones), privacy: .public) scale=\(list(own.scale), privacy: .public) guide=\(list(own.guide), privacy: .public)") }
        do { if !sounds.isEmpty { begin = try player.perform(sounds, at: begin - lead) + lead } } catch { log.error("sound failed: \(error, privacy: .public)") }
        func row<Value>(_ values: [Value]) -> String { values.map { "\($0)" }.joined(separator: ",") }
        log.debug("improvise begin=\(self.begin) from=\(self.from) motif=\(row(exercise.motif?.beats ?? []), privacy: .public) steps=\(row(exercise.motif?.steps ?? []), privacy: .public) copied=\(exercise.line.isEmpty ? 0 : exercise.copied) half=\(exercise.half) modelled=\(exercise.modelled) goal=\(exercise.step.rawValue, privacy: .public) notes=\(exercise.notes) change=\(exercise.change.rawValue, privacy: .public) line=\(exercise.line.map { "\($0.key)@\($0.on):\($0.off)" }.joined(separator: ","), privacy: .public)")
        task = Task { try? await run(exercise, first) }
    }

    private func run(_ exercise: SoloExercise, _ first: Double) async throws {
        let end = isFree ? exercise.opens : exercise.beats
        for half in Int(2 * first)..<Int(2 * end) {
            let own = Double(half) / 2, at = begin + seconds(own)
            let place = own - (own / exercise.bar).rounded(.down) * exercise.bar, isCompound = exercise.pulse > 1
            if place.truncatingRemainder(dividingBy: exercise.pulse) == 0 {
                try await pause(at - 0.1 - now)
                let number = Int(place / exercise.pulse)
                // Counted off on every beat; then as a drummer does in jazz, on two and four, but on each where slow beats have ticks between: a beat sounds as a beat.
                let isCounted = own < max(0, from), isHeard = isCounted || settings.metronome && (!exercise.isSwung || exercise.bar != 4 || number % 2 == 1)
                let parts = isCounted || settings.metronome ? Ticks.parts(60 * exercise.pulse / Double(tempo), [isCompound ? 3 : 2], isCompound: isCompound, settings) : 1
                if isHeard || parts > 1 { player.click(at: at, strong: number == 0) }
                for part in 1..<parts { player.click(at: begin + seconds(own + exercise.pulse * Double(part) / Double(parts)), strong: false, between: true) }
            }
            try await pause(at - now)
            // The last beat before belongs to the hands already; of what the app plays alone the last bar is counted.
            if phase == .said, own >= from - 1 { phase = .playing }
            let left = own < from ? Int(((from - own) / exercise.pulse).rounded(.up)) : own < 0 ? exercise.left(at: own) : nil
            (beat, self.left) = (own, left)
            sounding = own < from ? [] : Set(exercise.phrases.filter { $0.on < own + 0.5 && $0.off > own }.map(\.key))
        }
        try await pause(begin + seconds(end) - now)
        if isFree {
            (phase, beat, left, sounding, asksDone) = (.playing, end, nil, [], true)
            let line = exercise.line
            if !line.isEmpty { follower = Follower(line.indices.map { [$0] }, names: line.map { $0.key % 12 }, sides: line.map { _ in 0 }, starts: Set(line.indices.filter { $0 == 0 || Int(line[$0].on / 4) > Int(line[$0 - 1].on / 4) })) }
            return
        }
        if settings.asksVerdict(.solo), exercise.isPlayed(hits) { return ask(exercise) }
        finish(exercise)
        goOn()
    }

    /// The player is done with the round in free tempo: the same comes with the beat.
    func done() {
        guard asksDone, let exercise else { return }
        log.notice("done with it in free tempo, \(self.struck.count) notes")
        statistics.notes.add(NoteLog.Exercise(kind: "practice round", exercise: "\(exercise.progression.id):\(exercise.way.rawValue):\(shows ? "notes" : "symbols")", key: exercise.key.rawValue, tempo: tempo, beat: 480, hand: nil, share: nil,
                                              notes: struck.map { [0, $0.key, 0, -1, 0, 0, $0.velocity] }, wrong: [], automatic: settings.autoSolo))
        report = "Now with the metronome"
        goOn()
    }

    /// The next one, or the next round, counted off: with it the page changes, and the tempo.
    private func goOn() {
        guard let exercise else { return stop() }
        if !stays, isOver?() == true { return stop() }
        // "Once more" is with the beat.
        if !isFree { last = own }
        goesOn()
        play(after: settings.beats(isSame: self.exercise?.key.sharps == exercise.key.sharps, bar: 4))
    }

    /// The exercise is left, and nothing of it counts: the next one comes. In a check-up it is "I can't play this".
    func skip() {
        guard phase != .stopped, !verdict.isOpen else { return }
        let waits = phase == .ready
        log.notice("improvisation \(self.exercise?.progression.id ?? "", privacy: .public) skipped")
        verdict.drop()
        open = nil
        halt()
        // One that is played once more was answered already.
        if isCheckUp, let item { course.pass(item) }
        if isOver?() == true { return stop() }
        choose()
        anew()
        if !waits { play() }
    }
    var isCheckUp: Bool { settings.autoSolo && course.isPlacing }

    /// The player says first how it went. A mark is on a chord of the progression, in whichever round something was wrong over it, as the page shows
    /// one round.
    private func ask(_ exercise: SoloExercise) {
        (phase, open, isPast) = (.said, exercise, true)
        (pressed, sounding) = ([:], [])
        let hits = lasting(exercise), result = exercise.judged(hits)
        let played = zip(hits.filter { $0.beat > -exercise.early && $0.beat < exercise.beats && exercise.isUsers(max(0, $0.beat)) }, result.fits).map { (key: $0.key, place: exercise.place(at: $0.beat), fits: $1 > 0) }
        verdict.ask(.solo, settings, .init { key in
            // In the octave where it was played, else in any.
            let own = [played.filter { $0.key == key }, played.filter { ($0.key - key) % 12 == 0 }].first { !$0.isEmpty } ?? [], odd = own.filter { !$0.fits }
            return (odd.isEmpty ? own : odd).map(\.place).reduce(into: []) { if !$0.contains($1) { $0.append($1) } }.sorted { $0.tick < $1.tick }
        } judge: { [weak self] in
            guard let self else { return .init(isCorrect: true, mistakes: []) }
            let wrong = Set(result.wrong.map(exercise.place(at:))), half = Set(result.half.map(exercise.place(at:))).subtracting(wrong)
            tell(exercise, result)
            faults = Dictionary((wrong.map { ($0.note!, Mark.wrong) }) + half.map { ($0.note!, .off) }) { first, _ in first }
            // What still counts a half is a mistake only where nothing else is wrong.
            return .init(isCorrect: result.share >= limit, mistakes: Array(wrong.isEmpty ? half : wrong), hasMore: !wrong.isEmpty || !half.isEmpty, part: { ($0 / 480, $0 / 1920) }, count: { [weak self] in self?.close($0) })
        } goOn: { [weak self] in
            guard let self else { return }
            report = [verdict.said, report].compactMap { $0 }.joined(separator: "\n")
            self.goOn()
        })
    }

    /// The share from which it counts as right: a check-up has its own.
    private var limit: Double { item != nil && course.isPlacing ? Double(settings.placeShare) / 100 : course.hard }

    /// The verdict on what is over. `mine`: the player says that the app is wrong.
    private func close(_ mine: OwnVerdict.Mine? = nil) {
        guard let own = open else { return }
        open = nil
        finish(own, mine)
    }

    /// The keys as long as they were down; one that is still down sounds to the end.
    private func lasting(_ exercise: SoloExercise) -> [SoloExercise.Hit] {
        zip(hits, struck).map { SoloExercise.Hit(key: $0.key, beat: $0.beat, end: $1.end ?? exercise.beats) }
    }

    private func tell(_ exercise: SoloExercise, _ result: SoloExercise.Result, _ words: String? = nil) {
        report = ["\(exercise.tune?.title ?? exercise.key.name): \(AtSight.percent(result.share))% right", result.text, exercise.source, words].compactMap { $0 }.joined(separator: " · ")
    }

    private func finish(_ exercise: SoloExercise, _ mine: OwnVerdict.Mine? = nil) {
        guard exercise.isPlayed(hits) else { return report = "Nothing was played" }
        if let tune = exercise.tune { course.see(Songs.mark(tune.id)) } else if let idea = recipe?.idea { course.see(idea.id) }
        let hits = lasting(exercise), group = "\(exercise.progression.id):\(exercise.way.rawValue)", isFirst = (reading?.runs ?? 0) == 0
        var result = exercise.judged(hits)
        // What the player calls wrong counts as less than enough.
        if let mine { (result.right, result.line) = (Double(result.count) * (mine.isCorrect ? 1 : min(result.share, max(0, limit - 0.01))), nil) }
        let share = result.share
        reading?.count(result.line ?? share)
        // What it was the first time counts.
        if isFirst {
            (points, count) = (points + result.right, count + result.count)
            tallies[group] = tallies[group, default: Tally()] + Tally(points: result.right, count: result.count)
            statistics.set(.solo, tallies)
        }
        tell(exercise, result, reading?.words)
        log.notice("report \(self.report!, privacy: .public)")
        let early = exercise.early, own = hits.enumerated().filter { $0.element.beat > -early && $0.element.beat < exercise.beats && exercise.isUsers(max(0, $0.element.beat)) }
        let notes = zip(own, result.fits).map { hit, fit in [Int(hit.element.beat * 480), hit.element.key, 0, Int(2 * fit), 0, Int(struck[hit.offset].lasted * Double(tempo) * 8), struck[hit.offset].velocity] }
        statistics.notes.add(NoteLog.Exercise(kind: "solo", exercise: "\(group):\(exercise.step == .own ? shows ? "notes" : "symbols" : exercise.step.rawValue)", key: exercise.key.rawValue, tempo: tempo, beat: 480, hand: nil, share: share, notes: notes, wrong: [], automatic: settings.autoSolo, again: isFirst ? nil : true))
        if let item, isFirst { course.played(harmony: item, share: share) }
    }
}

extension SoloExercise {
    /// The chord of the progression that sounds at a beat, as a place for a mark: its number, and where it begins in the round that stands on the page.
    func place(at beat: Double) -> OwnVerdict.Place { place(of: moment(at: max(0, beat)) % progression.chords.count) }
    func place(of chord: Int) -> OwnVerdict.Place { OwnVerdict.Place(note: chord, tick: Int(480 * moments[chord].from)) }
}
