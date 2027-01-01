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
    private(set) var beat = -1.0
    private(set) var left: Int?
    /// Where it begins, or goes on: the bar in which it was paused.
    private(set) var from = 0.0
    /// The keys that are down, with whether they fit; and those that the app plays.
    private(set) var pressed: [Int: Mark] = [:]
    private(set) var sounding: Set<Int> = []
    private(set) var report: String?
    /// Said until a key is struck: what the new settings no longer ask for.
    private(set) var gone: String?
    private(set) var strays = 0
    private(set) var points = 0.0
    private(set) var count = 0
    /// Once the app has said its verdict beside the player's: the chords of the progression over which something was wrong, or only half right.
    private(set) var faults: [Int: Mark] = [:]
    var accuracy: Double? { count == 0 ? nil : points / Double(count) }

    /// A round in free tempo: the app plays what it has to play, and then the player has all the time.
    private(set) var isFree = false
    private(set) var asksDone = false
    private(set) var awaitsKey = false
    /// What is to be copied or answered stays until it is right once.
    @ObservationIgnored private var reading: AtSight?
    /// The line that is looked for in free tempo.
    @ObservationIgnored private var follower: Follower?

    private typealias Own = (exercise: SoloExercise, item: String?, tempo: Int, shows: Bool, turn: Int, reading: AtSight?, isFree: Bool)
    private var own: Own? { exercise.map { ($0, item, tempo, shows, number, reading, isFree) } }
    /// The key that was over last, and the one that waits while that is played once more.
    private var last: Own?
    @ObservationIgnored private var waiting: Own?
    /// Something of what is at hand was played, or heard.
    private var isBegun = false

    /// The key at hand is played in free tempo as the player wished, in place of the beat.
    private var isLoose = false
    /// The player changed a setting on the page of the exercise, and it is to be kept.
    @ObservationIgnored var onSetting: ((@escaping (inout Settings) -> Void) -> Void)?

    @ObservationIgnored private var item: String?
    @ObservationIgnored private var hits: [SoloExercise.Hit] = []
    @ObservationIgnored private(set) var struck: [(time: Double, key: Int, velocity: Int, lasted: Double, end: Double?)] = []
    @ObservationIgnored private var tallies: [String: Tally] = [:]
    /// It is over, and the player has not said yet how it went.
    @ObservationIgnored private var open: SoloExercise?
    /// What stands on the page was asked about, and the next one is not chosen yet.
    @ObservationIgnored private var isPast = false
    /// When the first bar began, by the host clock.
    @ObservationIgnored private var begin = 0.0
    @ObservationIgnored private var deck: [(progression: Progression, way: SoloWay, key: MusicKey)] = []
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
        (points, count, tallies, report, gone) = (0, 0, [:], nil, nil)
        statistics.begin(.solo)
        course.begin(SkillMap.shared.gaps(.solo))
    }

    func start(_ settings: Settings, waiting: Bool) {
        self.settings = settings
        log.notice("improvisation starts\(waiting ? ", waits for the pedal" : "")")
        close()
        if exercise == nil {
            // The first one is already the check-up's.
            course.begin(SkillMap.shared.gaps(.solo))
            choose()
        } else if isPast { goesOn() }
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
        func place(_ own: SoloExercise) -> Int? { list.firstIndex { $0.progression.id == own.progression.id && $0.way == own.way && $0.key == own.key } }
        func stays(_ own: Own) -> Bool { new.autoSolo == wasAutomatic && (new.autoSolo ? own.item.map(course.asks) ?? true : own.tempo == new.solo.tempo && place(own.exercise) != nil) }
        func again(_ own: Own) -> Own {
            let reading = new.once ? nil : own.reading, isFree = (reading != nil || isLoose) && own.isFree
            return (made(own.exercise.progression, own.exercise.way, own.exercise.key, turn: own.turn, tempo: own.tempo, isFree: isFree, isAgain: reading?.isNew == false), own.item, own.tempo, new.solo.shows && !(own.item.map(course.isFirm) ?? false), own.turn, reading, isFree)
        }
        waiting = waiting.flatMap { stays($0) ? again($0) : nil }
        if act >= .choice { deck = exercise.flatMap(place).map { list[($0 + 1)...].reversed() } ?? [] }
        guard let own, !isPast else { return }
        let runs = phase == .playing || phase == .said, name = "\(own.exercise.progression.name ?? own.exercise.progression.title) in \(own.exercise.key.name)"
        halt()
        if stays(own) { take(again(own)) } else {
            (gone, report) = ("“\(name)” is gone: the new settings ask for another key or another tempo", nil)
            choose()
        }
        anew()
        log.notice("settings \(paths, privacy: .public): \(name, privacy: .public) \(stays(own) ? "begins again" : "is gone", privacy: .public)")
        runs ? play() : (phase = .ready)
    }

    /// The pedal: begins, and stops; it goes on with the bar in which it was stopped.
    func toggle() {
        guard phase != .stopped else { return }
        if phase == .ready { return play() }
        // The beats before the user's part are counted anew; a round in free tempo begins anew.
        if phase == .playing, beat >= from, !isFree, let exercise {
            let bars = beat < 0 ? -exercise.lead : 0
            (from, isBegun) = (beat < 0 && beat >= -Double(exercise.count) ? 0 : bars + 4 * ((beat - bars) / 4).rounded(.down), true)
        }
        struck.indices.filter { struck[$0].end == nil }.forEach { release($0, at: now) }
        log.notice("improvisation stopped by the pedal, goes on at beat \(self.from)")
        halt()
        phase = .ready
    }

    // MARK: The tempo by hand

    /// The beat of the key at hand. A round in free tempo that only leads to it has none, but the tempo that comes.
    var timing: Timing? { phase == .stopped || exercise == nil || verdict.isOpen || isPast ? nil : Timing(tempo: tempo, isFree: isLoose) }

    /// The key at hand begins again with this tempo, and what was played of it counts for nothing. The app goes on from there.
    func set(tempo beats: Int) {
        let beats = min(Timing.range.upperBound, max(Timing.range.lowerBound, beats))
        guard let now = timing, !now.isFree, now.tempo != beats, let own = exercise else { return }
        let runs = phase != .ready
        halt()
        tempo = beats
        if let item { course.set(tempo: Double(beats), for: item) } else if waiting == nil {
            settings.solo.tempo = beats
            course.swaps.setTempo()
            onSetting? { $0.solo.tempo = beats }
        }
        again(own, runs, "at \(beats)")
    }

    /// The key at hand without a beat: the player says when it is over. And with it again.
    func set(free: Bool) {
        guard let now = timing, now.isFree != free, let own = exercise else { return }
        let runs = phase != .ready
        halt()
        (isLoose, isFree) = (free, free)
        again(own, runs, free ? "in free tempo" : "with the metronome")
    }

    private func again(_ own: SoloExercise, _ runs: Bool, _ why: String) {
        exercise = made(own.progression, own.way, own.key, turn: number, tempo: tempo, isFree: isFree, isAgain: reading?.isNew == false)
        anew()
        log.notice("by hand: \(own.progression.id, privacy: .public) \(why, privacy: .public)")
        runs ? play() : (phase = .ready)
    }

    // MARK: What the player chooses in a break

    /// What "Once more" brings: the key at hand, or the one before where nothing of it was played yet.
    var repeated: SoloExercise? { phase != .ready ? nil : isBegun ? exercise : last?.exercise }

    /// From its beginning. One that was over is judged once more, and changes nothing of what comes next.
    func onceMore() {
        guard repeated != nil else { return }
        if !isBegun, let last {
            waiting = own
            isLoose = false
            take((last.exercise, nil, last.tempo, last.shows, last.turn, nil, false))
        }
        anew()
        log.notice("improvisation once more: \(self.exercise?.progression.id ?? "", privacy: .public) in \(self.exercise?.key.name ?? "", privacy: .public)")
    }

    private func take(_ own: Own) { (exercise, item, tempo, shows, number, reading, isFree) = own }

    private func anew() {
        (hits, struck, faults, isPast, isBegun) = ([], [], [:], false, false)
        from = exercise?.first ?? 0
        (beat, left) = (from - 1, nil)
    }

    var guide: Guide? { exercise.flatMap { Guide.of(.solo, "\($0.progression.id):\($0.way.rawValue)", settings, .init(shown: shows ? .notes : .symbols, isCheckUp: settings.autoSolo && course.isPlacing)) } }

    /// The app counts off or plays alone, and no key is waited for.
    var isAttended: Bool { [.playing, .said].contains(phase) && beat < max(exercise?.opens ?? 0, from) }

    /// The app plays something alone that is to be answered.
    var takesTurns: Bool { exercise.map { $0.isHeard || $0.way == .fours } ?? false }
    var turn: Turn? {
        guard phase == .playing, takesTurns, let exercise else { return nil }
        if asksDone { return .play }
        // Counted off where it goes on.
        if beat < from, let left { return from >= 0 && exercise.isUsers(from) ? .soon(left) : .listen }
        return exercise.left(at: beat).map { .soon($0) } ?? (beat >= 0 && exercise.isUsers(beat) ? .play : .listen)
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
        (beat, left, sounding, pressed, asksDone, awaitsKey) = (from - 1, nil, [], [:], false, false)
    }

    func key(_ note: Int, _ down: Bool, at time: Double, velocity: Int = 0) {
        guard phase == .playing, let exercise else { return pressed[note] = nil }
        // Struck again, it ends what it still held.
        if let index = struck.lastIndex(where: { $0.key == note }), struck[index].end == nil { release(index, at: time) }
        guard down else { return pressed[note] = nil }
        if gone != nil { gone = nil }
        if asksDone {
            struck.append((time, note, velocity, 0, nil))
            awaitsKey = false
            return follow(note, at: time, velocity, exercise)
        }
        let at = place(time)
        pressed[note] = exercise.mark(note, at: from > 0 ? max(from, at) : at, after: hits)
        // Half a beat around the user's part belongs to it.
        if takesTurns, at < earliest || !exercise.isUsers(max(0, at - 0.55)) && !exercise.isUsers(max(0, at + 0.55)) { strays += 1 }
        guard at > earliest else { return }
        hits.append(.init(key: note, beat: at))
        struck.append((time, note, velocity, 0, nil))
    }

    /// In free tempo only what fits has a colour: the line where the hands are in it, in any octave, or what goes with a chord of the player's bars.
    private func follow(_ note: Int, at time: Double, _ velocity: Int, _ exercise: SoloExercise) {
        guard follower != nil else {
            let own = exercise.moments.filter { $0.from >= exercise.opens && exercise.isUsers($0.from) }
            if own.contains(where: { $0.scale.union($0.more).contains(note % 12) }) { pressed[note] = .right }
            return
        }
        follower!.hear([note % 12], at: time, velocity: velocity)
        guard follower!.isSure else { return }
        if follower!.fits { pressed[note] = .right }
        beat = exercise.line[min(follower!.next, exercise.line.count - 1)].on
    }

    private func release(_ index: Int, at time: Double) { (struck[index].lasted, struck[index].end) = (time - struck[index].time, place(time)) }

    /// The beat at a time, without the swing.
    private func place(_ time: Double) -> Double {
        let beat = (time - begin) * Double(tempo) / 60
        return exercise?.isSwung == true ? SoloExercise.straight(beat, settings.solo.swing) : beat
    }

    /// From here on a key belongs to what begins, or goes on, with the bar at `from`.
    private var earliest: Double { from > 0 ? from - 0.25 : -0.55 }

    private func seconds(_ beat: Double) -> Double { (exercise?.isSwung == true ? SoloExercise.swung(beat, settings.solo.swing) : beat) * 60 / Double(tempo) }

    private func choose() {
        let own = settings.solo
        (faults, isPast, isBegun) = ([:], false, false)
        if let own = waiting {
            (waiting, isLoose) = (nil, false)
            take(own)
            return from = own.exercise.first
        }
        (number, reading, isFree, isLoose) = (number + 1, nil, false, false)
        var chosen: (progression: Progression, way: SoloWay, key: MusicKey)?
        if settings.autoSolo {
            guard !course.isEmpty else { return exercise = nil }
            let next = course.next(not: item)
            chosen = Solo.split(next).flatMap { parts in Harmony.key(next).map { (parts.progression, parts.way, $0) } }
            (item, tempo) = (next, max(20, Int(course.tempo(harmony: Harmony.group(next)).rounded())))
            // Once it is firm the chord symbols are enough. They do not tell the two notes.
            shows = own.shows && (chosen?.way == .few || !course.isFirm(next))
        } else {
            if deck.isEmpty { deck = course.swaps.of(own).filter { _ in !settings.room.isPart || SoloExercise.lies(on: settings.room) }.reversed() }
            chosen = deck.popLast()
            (item, tempo, shows) = (nil, course.swaps.tempo(own.tempo, course.least), own.shows)
        }
        exercise = chosen.map { made($0.progression, $0.way, $0.key, turn: number, tempo: tempo) }
        from = exercise?.first ?? 0
        if exercise?.isAnswered == true, !settings.once, !isCheckUp { reading = AtSight(bars: settings.bars) }
    }

    /// The same line or the same fours for the same `turn`; the player's own line comes only the first time.
    private func made(_ progression: Progression, _ way: SoloWay, _ key: MusicKey, turn: Int, tempo: Int, isFree: Bool = false, isAgain: Bool = false) -> SoloExercise {
        let own = settings.solo
        var out = SoloExercise(progression, way, in: key, bars: own.bars, turn: turn, chords: own.chords, bass: own.bass,
                            plan: .init(listens: own.listens || isFree, matches: own.matches, frees: isAgain ? 0 : own.frees, along: own.along, rest: own.rest),
                            // After a line that was heard as between two rounds in one key; in free tempo there is no beat to keep.
                            count: isFree && !settings.countsFree ? 0 : counted(way != .fours && (own.listens || isFree) ? settings.gapSame : settings.countdown, tempo), on: settings.room)
        out.lie(on: settings.room)
        if !settings.room.holdsBoth || settings.room.isPart && (out.line + out.phrases).contains(where: { $0.key < out.middle }) { out.middle = 0 }
        return out
    }

    /// As many beats as fill a time that is set in beats at 60 a minute; for none a bar.
    private func counted(_ set: Int, _ tempo: Int) -> Int { set == 0 ? 4 : (set * tempo + 59) / 60 }

    /// It is worked: another round of it follows.
    private var stays: Bool { reading?.isOver == false }

    /// The next round of what stays, in free tempo and with the beat in turn, or the next one. What nobody played comes as it was.
    private func goesOn() {
        guard stays, let own = exercise else { return choose() }
        if !reading!.isNew { isFree.toggle() }
        exercise = made(own.progression, own.way, own.key, turn: number, tempo: tempo, isFree: isFree, isAgain: !reading!.isNew)
        (faults, isPast, isBegun, from) = ([:], false, false, exercise!.first)
    }

    /// Counts off, as sheet music does, and goes. `set`: what is set for the beats between two exercises, a time in beats at 60 a minute. What the app plays
    /// needs no count.
    private func play(after set: Int? = nil) {
        guard let exercise else {
            log.error("no exercise for improvisation: \(self.item ?? "\(self.settings.solo.list.count) chosen", privacy: .public)")
            stop()
            return report = "Nothing of what is chosen can be played here"
        }
        halt()
        // A message that waits comes before the count.
        if Notices.shared.gap() { return phase = .ready }
        // Between two what was said of the last one stays while it counts.
        phase = set == nil ? .playing : .said
        // What was played before the bar in which it goes on stays.
        let kept = hits.prefix { $0.beat < earliest }.count
        (hits, struck) = (Array(hits.prefix(kept)), Array(struck.prefix(kept)))
        follower = nil
        player.startClicks(settings)
        let count = [.listen, .app].contains(exercise.stage(at: from)) ? 0 : counted(set ?? settings.countdown, tempo)
        // There is time to read what was said.
        let wait = max(0.1, set == nil ? settings.countWait : 2 - Double(count) * 60 / Double(tempo))
        let first = from - Double(count), lead = -seconds(from)
        let sounds = (exercise.backing + exercise.phrases).filter { $0.on >= from && (!isFree || $0.on < exercise.opens) }.map { note in
            Sheet.Sounding(key: note.key, on: lead + seconds(note.on), off: lead + seconds(note.off), velocity: Int(Double(player.velocity) * note.force))
        }
        begin = now + wait - seconds(first)
        log.notice("solo\(self.isFree ? " in free tempo" : "", privacy: .public) \(exercise.progression.id, privacy: .public):\(exercise.way.rawValue, privacy: .public) in \(exercise.key.name, privacy: .public) bars=\(exercise.bars) tempo=\(self.tempo) from=\(self.from) counted=\(self.from - first) swing=\(exercise.isSwung ? self.settings.solo.swing : 50)")
        func list(_ notes: Set<Int>) -> String { notes.sorted().map { "\($0)" }.joined(separator: ",") }
        for own in exercise.moments { log.debug("over \(own.symbol, privacy: .public) from=\(own.from) to=\(own.to) tones=\(list(own.tones), privacy: .public) scale=\(list(own.scale), privacy: .public) guide=\(list(own.guide), privacy: .public)") }
        do { if !sounds.isEmpty { begin = try player.perform(sounds, at: begin - lead) + lead } } catch { log.error("sound failed: \(error, privacy: .public)") }
        func row<Value>(_ values: [Value]) -> String { values.map { "\($0)" }.joined(separator: ",") }
        log.debug("improvise begin=\(self.begin) from=\(self.from) motif=\(row(exercise.motif?.beats ?? []), privacy: .public) steps=\(row(exercise.motif?.steps ?? []), privacy: .public) copied=\(exercise.line.isEmpty ? 0 : exercise.copied) line=\(exercise.line.map { "\($0.key)@\($0.on):\($0.off)" }.joined(separator: ","), privacy: .public)")
        task = Task { try? await run(exercise, first) }
    }

    private func run(_ exercise: SoloExercise, _ first: Double) async throws {
        let end = isFree ? exercise.opens : exercise.beats
        for half in Int(2 * first)..<Int(2 * end) {
            let own = Double(half) / 2, at = begin + seconds(own)
            if half % 2 == 0 {
                try await pause(at - 0.1 - now)
                let number = (half / 2 % 4 + 4) % 4
                // Counted off on every beat before the player's part, not before or under a line that the app plays; then as a drummer does in jazz, on two and four, but on each where slow beats have ticks
                // between: a beat sounds as a beat.
                let isCounted = own < from || exercise.stage(at: own) == .count
                let isHeard = isCounted || settings.earMetronome && (own < 0 || !exercise.isSwung || number % 2 == 1), parts = isCounted || settings.earMetronome ? Ticks.parts(60 / Double(tempo), [2], settings) : 1
                if isHeard || parts > 1 { player.click(at: at, strong: number == 0) }
                for part in 1..<parts { player.click(at: begin + seconds(own + Double(part) / Double(parts)), strong: false, between: true) }
            }
            try await pause(at - now)
            // The last beat before belongs to the hands already; after what the app plays alone the last beats are counted.
            if phase == .said, own >= from - 1 { phase = .playing }
            let left = Int(((own < from ? from : 0) - own).rounded(.up))
            (beat, self.left) = (own, left > 0 && (own < from || left <= exercise.count) ? left : nil)
            sounding = own < from ? [] : Set(exercise.phrases.filter { $0.on < own + 0.5 && $0.off > own }.map(\.key))
        }
        try await pause(begin + seconds(end) - now)
        if isFree {
            (phase, beat, left, sounding, asksDone, awaitsKey) = (.playing, end, nil, [], true, struck.isEmpty)
            let line = exercise.line
            if !line.isEmpty { follower = Follower(line.indices.map { [$0] }, names: line.map { $0.key % 12 }, sides: line.map { _ in 0 }, starts: Set(line.indices.filter { $0 == 0 || Int(line[$0].on / 4) > Int(line[$0 - 1].on / 4) })) }
            // Whoever began a little before the app was done is in it already.
            for own in struck {
                follow(own.key, at: own.time, own.velocity, exercise)
                if own.end != nil { pressed[own.key] = nil }
            }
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
        report = "Now in time"
        // By the player's wish it was all in free tempo: the next key comes.
        if isLoose { (isLoose, reading, report) = (false, nil, "Free tempo") }
        goOn()
    }

    /// The next one, or the next round, counted off: with it the page changes, and the tempo.
    private func goOn() {
        guard let exercise else { return stop() }
        if !stays, isOver?() == true { return stop() }
        // "Once more" is with the beat.
        if !isFree { last = own }
        goesOn()
        play(after: self.exercise?.key.sharps == exercise.key.sharps ? settings.gapSame : settings.gap)
    }

    /// The exercise is left, and nothing of it counts: the next one comes. In a check-up it is "I can't play this". `level`: it was too easy or too hard, and what comes next goes by that (Levels.swift).
    func skip(_ level: Level? = nil) {
        guard phase != .stopped, level != nil || !verdict.isOpen, !isCheckUp || verdict.yields() else { return }
        let waits = phase == .ready
        log.notice("improvisation \(self.exercise?.progression.id ?? "", privacy: .public) \(level?.rawValue ?? "skipped", privacy: .public)")
        verdict.drop()
        open = nil
        halt()
        // One that is played once more was answered already.
        if isCheckUp { if let item { course.pass(item, isEasy: level == .easy) } } else if let level, let own = exercise { say(level, "\(own.progression.id):\(own.way.rawValue):\(own.key.rawValue)") }
        if isOver?() == true { return stop() }
        choose()
        anew()
        if !waits { play() }
    }
    var isCheckUp: Bool { settings.autoSolo && course.isPlacing }

    private func say(_ level: Level, _ item: String) {
        let undo = course.wayBack(), said = course.say(level, of: item)
        (waiting, reading) = (nil, nil)
        func bring(_ next: String?) { if !settings.autoSolo, let next, let (progression, way) = Solo.split(next), let key = Harmony.key(next) { deck.append((progression, way, key)) } }
        if !settings.autoSolo {
            let next = course.swaps.put(said, course)
            deck.removeAll { "\($0.progression.id):\($0.way.rawValue)" == course.group(item) && level == .easy }
            bring(next == nil ? level == .hard ? item : nil : said.next)
        }
        statistics.note(said, course)
        course.tell(said) { [weak self] in
            undo()
            self?.course.wanted = item
            bring(item)
            self?.skip()
        }
    }

    /// The player says first how it went. A mark is on a chord of the progression, in whichever round something was wrong over it, as the page shows
    /// one round.
    private func ask(_ exercise: SoloExercise) {
        (phase, open, isPast) = (.said, exercise, true)
        (pressed, sounding) = ([:], [])
        let hits = lasting(exercise), result = exercise.judged(hits)
        let played = zip(hits.filter { $0.beat < exercise.beats && exercise.isUsers(max(0, $0.beat)) }, result.fits).map { (key: $0.key, place: exercise.place(at: $0.beat), fits: $1 > 0) }
        verdict.ask(.solo, settings, .init { key in
            // In the octave where it was played, else in any.
            let own = [played.filter { $0.key == key }, played.filter { ($0.key - key) % 12 == 0 }].first { !$0.isEmpty } ?? [], odd = own.filter { !$0.fits }
            return (odd.isEmpty ? own : odd).map(\.place).reduce(into: []) { if !$0.contains($1) { $0.append($1) } }.sorted { $0.tick < $1.tick }
        } judge: { [weak self] in
            guard let self else { return .init(isCorrect: true, mistakes: []) }
            let wrong = Set(result.wrong.map(exercise.place(at:))), half = Set(result.half.map(exercise.place(at:))).subtracting(wrong)
            // The limit by which it counts: a check-up has its own.
            let isCorrect = result.share >= (item != nil && course.isPlacing ? Double(settings.placeShare) / 100 : course.hard)
            close()
            faults = Dictionary((wrong.map { ($0.note!, Mark.wrong) }) + half.map { ($0.note!, .off) }) { first, _ in first }
            // What still counts a half is a mistake only where nothing else is wrong.
            return .init(isCorrect: isCorrect, mistakes: Array(wrong.isEmpty ? half : wrong), hasMore: !wrong.isEmpty || !half.isEmpty) { ($0 / 480, $0 / 1920) }
        } goOn: { [weak self] in
            guard let self else { return }
            report = [verdict.said, report].compactMap { $0 }.joined(separator: "\n")
            self.goOn()
        })
    }

    /// The verdict on what is over.
    private func close() {
        guard let own = open else { return }
        open = nil
        finish(own)
    }

    /// The keys as long as they were down; one that is still down sounds to the end.
    private func lasting(_ exercise: SoloExercise) -> [SoloExercise.Hit] {
        zip(hits, struck).map { SoloExercise.Hit(key: $0.key, beat: $0.beat, end: $1.end ?? exercise.beats) }
    }

    private func finish(_ exercise: SoloExercise) {
        guard exercise.isPlayed(hits) else {
            guard reading != nil, hits.contains(where: { $0.beat > -0.55 && exercise.isUsers(max(0, $0.beat)) }) else { return report = "Nothing was played" }
            reading!.bars = settings.bars
            reading!.breakOff()
            return report = ["Broken off", reading!.words].compactMap { $0 }.joined(separator: ": ")
        }
        let hits = lasting(exercise), result = exercise.judged(hits, isWritten: settings.solo.writes), share = result.share, group = "\(exercise.progression.id):\(exercise.way.rawValue)", isFirst = reading?.isNew ?? true
        reading?.bars = settings.bars
        reading?.count(result.line ?? share)
        // What it was the first time counts.
        if isFirst {
            (points, count) = (points + result.right, count + result.count)
            tallies[group] = tallies[group, default: Tally()] + Tally(points: result.right, count: result.count)
            statistics.set(.solo, tallies)
        }
        report = ["\(exercise.key.name): \(AtSight.percent(share))% right", result.text, reading?.words].compactMap { $0 }.joined(separator: " · ")
        log.notice("report \(self.report!, privacy: .public)")
        let own = hits.enumerated().filter { $0.element.beat < exercise.beats && exercise.isUsers(max(0, $0.element.beat)) }
        let notes = zip(own, result.fits).map { hit, fit in [Int(hit.element.beat * 480), hit.element.key, 0, Int(2 * fit), 0, Int(struck[hit.offset].lasted * Double(tempo) * 8), struck[hit.offset].velocity] }
        statistics.notes.add(NoteLog.Exercise(kind: "solo", exercise: "\(group):\(shows ? "notes" : "symbols")", key: exercise.key.rawValue, tempo: tempo, beat: 480, hand: nil, share: share, notes: notes, wrong: [], automatic: settings.autoSolo, again: isFirst ? nil : true))
        if let item, isFirst { course.played(harmony: item, share: share) }
    }
}

extension SoloExercise {
    /// The chord of the progression that sounds at a beat, as a place for a mark: its number, and where it begins in the round that stands on the page.
    func place(at beat: Double) -> OwnVerdict.Place { place(of: moment(at: max(0, beat)) % progression.chords.count) }
    func place(of chord: Int) -> OwnVerdict.Place { OwnVerdict.Place(note: chord, tick: Int(480 * moments[chord].from)) }
}
