import Foundation
import Observation

/// Improvisation: the app plays the chords, one key after the other, and looks at which notes fit.
@MainActor @Observable
final class Soloist {
    /// `ready`: until the pedal is pressed. `said`: between two keys, with what there is to say of the last one.
    enum Phase { case stopped, ready, playing, said }

    private(set) var phase = Phase.stopped
    private(set) var exercise: SoloExercise?
    private(set) var tempo = 80
    /// The notes that fit stand on the keyboard on the page.
    private(set) var shows = true
    /// The last half beat that began; before 0 it is counted off.
    private(set) var beat = -1.0
    /// The keys that are down, with whether they fit; and those that the app plays.
    private(set) var pressed: [Int: Mark] = [:]
    private(set) var sounding: Set<Int> = []
    private(set) var report: String?
    private(set) var strays = 0
    private(set) var points = 0.0
    private(set) var count = 0
    var accuracy: Double? { count == 0 ? nil : points / Double(count) }

    /// A round in free tempo: the app plays what it has to play, and then the player has all the time.
    private(set) var isFree = false
    private(set) var asksDone = false
    @ObservationIgnored private var reading: AtSight?
    /// What is played now, and the line that is looked for in free tempo.
    @ObservationIgnored private var chosen: (progression: Progression, way: SoloWay, key: MusicKey)?
    @ObservationIgnored private var follower: Follower?

    @ObservationIgnored private var item: String?
    /// What stands open was made of it.
    @ObservationIgnored private var hits: [SoloExercise.Hit] = []
    @ObservationIgnored private(set) var struck: [(time: Double, key: Int, velocity: Int, lasted: Double)] = []
    @ObservationIgnored private var tallies: [String: Tally] = [:]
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
        (points, count, tallies, report) = (0, 0, [:], nil)
        statistics.begin(.solo)
        course.begin(SkillMap.shared.gaps(.solo))
    }

    func start(_ settings: Settings, waiting: Bool) {
        self.settings = settings
        log.notice("improvisation starts\(waiting ? ", waits for the pedal" : "")")
        if exercise == nil {
            // The first one is already the check-up's.
            course.begin(SkillMap.shared.gaps(.solo))
            choose()
        }
        waiting ? phase = .ready : play()
    }

    /// The settings were changed: the key that stands open begins again by them, unless they no longer ask for it.
    func adopt(_ new: Settings) {
        guard new != settings else { return }
        let paths = new.changes(since: settings), act = paths.map { Act.of($0, in: .solo, isAutomatic: new.autoSolo && settings.autoSolo) }.max() ?? .none, wasAutomatic = settings.autoSolo
        course.adopt(new)
        settings = new
        guard act != .none, let chosen, phase != .stopped else { return }
        let runs = phase == .playing || phase == .said, own = new.solo
        halt()
        let stays = new.autoSolo == wasAutomatic && (new.autoSolo ? item.map(course.asks) ?? true : tempo == own.tempo && own.list.contains { $0.progression.id == chosen.progression.id && $0.way == chosen.way && $0.key == chosen.key })
        if stays {
            shows = own.shows && !(item.map(course.isFirm) ?? false)
            make()
        } else {
            report = "“\(chosen.progression.name ?? chosen.progression.title) in \(chosen.key.name)” is gone: the new settings ask for another key or another tempo"
            deck = []
            choose()
        }
        log.notice("settings \(paths, privacy: .public): \(chosen.progression.id, privacy: .public) in \(chosen.key.name, privacy: .public) \(stays ? "begins again" : "is gone", privacy: .public)")
        runs ? play() : (phase = .ready)
    }

    /// The pedal: begins, and stops; the key then begins anew.
    func toggle() {
        guard phase != .stopped else { return }
        if phase == .ready { return play() }
        log.notice("improvisation stopped by the pedal")
        halt()
        phase = .ready
    }

    var guide: Guide? { exercise.flatMap { Guide.of(.solo, "\($0.progression.id):\($0.way.rawValue)", settings, .init(shown: shows ? .notes : .symbols, isCheckUp: settings.autoSolo && course.isPlacing)) } }

    /// The app counts off or plays alone, and no key is waited for.
    var isAttended: Bool { phase == .playing && beat < (exercise?.opens ?? 0) }

    /// The app plays something alone that is to be answered.
    var takesTurns: Bool { exercise.map { $0.isHeard || $0.way == .fours } ?? false }
    var turn: Turn? {
        guard phase == .playing, takesTurns, let exercise else { return nil }
        if asksDone { return .play }
        return exercise.left(at: beat).map { .soon($0) } ?? (beat >= 0 && exercise.isUsers(beat) ? .play : .listen)
    }

    func stop() {
        if phase != .stopped { log.notice("improvisation stops") }
        halt()
        phase = .stopped
    }

    private func halt() {
        task?.cancel()
        player.stop()
        player.stopClicks()
        (beat, sounding, pressed, asksDone) = (-1, [], [:], false)
    }

    func key(_ note: Int, _ down: Bool, at time: Double, velocity: Int = 0) {
        guard phase == .playing, let exercise else { return pressed[note] = nil }
        // Struck again, it ends what it still held.
        if let index = struck.lastIndex(where: { $0.key == note && $0.lasted == 0 }) { struck[index].lasted = time - struck[index].time }
        guard down else { return pressed[note] = nil }
        if asksDone { return follow(note, at: time, velocity, exercise) }
        let at = place(time)
        pressed[note] = exercise.mark(note, at: at, after: hits)
        // Half a beat around the user's part belongs to it.
        if takesTurns, at < -0.55 || !exercise.isUsers(max(0, at - 0.55)) && !exercise.isUsers(max(0, at + 0.55)) { strays += 1 }
        guard at > -0.55 else { return }
        hits.append(.init(key: note, beat: at))
        struck.append((time, note, velocity, 0))
    }

    /// In free tempo only what fits has a colour: the line where the hands are in it, in any octave, or what goes with a chord of the player's bars.
    private func follow(_ note: Int, at time: Double, _ velocity: Int, _ exercise: SoloExercise) {
        struck.append((time, note, velocity, 0))
        guard follower != nil else {
            let own = exercise.moments.filter { $0.from >= exercise.opens && exercise.isUsers($0.from) }
            if own.contains(where: { $0.scale.contains(note % 12) }) { pressed[note] = .right }
            return
        }
        follower!.hear([note % 12], at: time, velocity: velocity)
        guard follower!.isSure else { return }
        if follower!.fits { pressed[note] = .right }
        beat = exercise.line[min(follower!.next, exercise.line.count - 1)].on
    }

    /// The beat at a time, without the swing.
    private func place(_ time: Double) -> Double {
        let beat = (time - begin) * Double(tempo) / 60
        return exercise?.isSwung == true ? SoloExercise.straight(beat, settings.solo.swing) : beat
    }

    private func seconds(_ beat: Double) -> Double { (exercise?.isSwung == true ? SoloExercise.swung(beat, settings.solo.swing) : beat) * 60 / Double(tempo) }

    private func choose() {
        let own = settings.solo
        number += 1
        if settings.autoSolo {
            let next = course.next(not: item)
            chosen = Solo.split(next).flatMap { parts in Harmony.key(next).map { (parts.progression, parts.way, $0) } }
            (item, tempo) = (next, max(20, Int(course.tempo(harmony: Harmony.group(next)).rounded())))
            // Once it is firm the chord symbols are enough. They do not tell the two notes.
            shows = own.shows && (chosen?.way == .few || !course.isFirm(next))
        } else {
            if deck.isEmpty { deck = own.list.reversed() }
            chosen = deck.popLast()
            (item, tempo, shows) = (nil, own.tempo, own.shows)
        }
        (reading, isFree) = (nil, false)
        make()
        // What is to be copied or answered stays until it is right once.
        if exercise?.isAnswered == true, !settings.once, !isCheckUp { reading = AtSight(bars: settings.bars(.solo)) }
    }

    /// The same line or the same fours each time; the player's own line comes only the first time. `set`: what is set for the beats before it, a time in beats at 60 a minute.
    private func make(counting set: Int? = nil) {
        let own = settings.solo, isAgain = reading?.isNew == false
        // After a line that was heard as between two rounds in one key; for none a bar.
        let set = chosen?.way != .fours && (own.listens || isFree) ? settings.gapSame : set ?? settings.countdown, count = set == 0 ? 4 : (set * tempo + 59) / 60
        exercise = chosen.map { SoloExercise($0.progression, $0.way, in: $0.key, bars: own.bars, turn: number, chords: own.chords, bass: own.bass,
                                               plan: .init(listens: own.listens || isFree, matches: own.matches, frees: isAgain ? 0 : own.frees, along: own.along, rest: own.rest), count: count) }
    }

    private func play(counting set: Int? = nil) {
        make(counting: set)
        guard let exercise else {
            log.error("no exercise for improvisation: \(self.item ?? "\(self.settings.solo.list.count) chosen", privacy: .public)")
            return stop()
        }
        halt()
        (phase, hits, struck, beat, follower) = (.playing, [], [], -exercise.lead, nil)
        player.startClicks(weak: Float(settings.weakBeat) / 100, between: Float(settings.betweenBeat) / 100)
        // The app's part may begin long before the first bar.
        let lead = -seconds(-exercise.lead)
        let sounds = (exercise.backing + exercise.phrases).filter { !isFree || $0.on < exercise.opens }.map { note in
            Sheet.Sounding(key: note.key, on: lead + seconds(note.on), off: lead + seconds(note.off), velocity: Int(Double(player.velocity) * note.force))
        }
        begin = now + 0.4 + lead
        log.notice("solo\(self.isFree ? " in free tempo" : "", privacy: .public) \(exercise.progression.id, privacy: .public):\(exercise.way.rawValue, privacy: .public) in \(exercise.key.name, privacy: .public) bars=\(exercise.bars) tempo=\(self.tempo) swing=\(exercise.isSwung ? self.settings.solo.swing : 50)")
        func list(_ notes: Set<Int>) -> String { notes.sorted().map { "\($0)" }.joined(separator: ",") }
        for own in exercise.moments { log.debug("over \(own.symbol, privacy: .public) from=\(own.from) to=\(own.to) tones=\(list(own.tones), privacy: .public) scale=\(list(own.scale), privacy: .public) guide=\(list(own.guide), privacy: .public)") }
        do { if !sounds.isEmpty { begin = try player.perform(sounds, at: begin - lead) + lead } } catch { log.error("sound failed: \(error, privacy: .public)") }
        func row<Value>(_ values: [Value]) -> String { values.map { "\($0)" }.joined(separator: ",") }
        log.debug("improvise begin=\(self.begin) motif=\(row(exercise.motif?.beats ?? []), privacy: .public) steps=\(row(exercise.motif?.steps ?? []), privacy: .public) copied=\(exercise.line.isEmpty ? 0 : exercise.copied) line=\(exercise.line.map { "\($0.key)@\($0.on):\($0.off)" }.joined(separator: ","), privacy: .public)")
        task = Task { try? await run(exercise) }
    }

    private func run(_ exercise: SoloExercise) async throws {
        for half in -Int(2 * exercise.lead)..<Int(2 * (isFree ? exercise.opens : exercise.beats)) {
            let own = Double(half) / 2, at = begin + seconds(own)
            if half % 2 == 0 {
                try await pause(at - 0.1 - now)
                let number = (half / 2 % 4 + 4) % 4
                // Counted off on every beat before the player's part, not before or under a line that the app plays; then as a drummer does in jazz, on two and four, but on each where slow beats have ticks
                // between: a beat sounds as a beat.
                let isCounted = exercise.stage(at: own) == .count
                let isHeard = isCounted || settings.earMetronome && (own < 0 || !exercise.isSwung || number % 2 == 1), parts = isCounted || settings.earMetronome ? Ticks.parts(60 / Double(tempo), [2], settings) : 1
                if isHeard || parts > 1 { player.click(at: at, strong: number == 0) }
                for part in 1..<parts { player.click(at: begin + seconds(own + Double(part) / Double(parts)), strong: false, between: true) }
            }
            try await pause(at - now)
            (beat, sounding) = (own, Set(exercise.phrases.filter { $0.on < own + 0.5 && $0.off > own }.map(\.key)))
        }
        try await pause(begin + seconds(isFree ? exercise.opens : exercise.beats) - now)
        if isFree {
            (beat, sounding, asksDone) = (exercise.opens, [], true)
            if !exercise.line.isEmpty { follower = Follower(exercise.line.indices.map { [$0] }, names: exercise.line.map { $0.key % 12 }, sides: exercise.line.map { _ in 0 }, starts: Set(exercise.line.indices.filter { $0 == 0 || Int(exercise.line[$0].on / 4) > Int(exercise.line[$0 - 1].on / 4) })) }
            return
        }
        finish(exercise)
        try await goOn(after: exercise)
    }

    /// The player is done with the round in free tempo: the same comes with the beat.
    func done() {
        guard asksDone, let exercise else { return }
        log.notice("done with it in free tempo, \(self.struck.count) notes")
        statistics.notes.add(NoteLog.Exercise(kind: "practice round", exercise: "\(exercise.progression.id):\(exercise.way.rawValue):\(shows ? "notes" : "symbols")", key: exercise.key.rawValue, tempo: tempo, beat: 480, hand: nil, share: nil, notes: struck.map { [0, $0.key, 0, -1, 0, 0, $0.velocity] }, wrong: [], automatic: settings.autoSolo))
        (asksDone, follower, report) = (false, nil, "Now in time")
        task = Task { try? await goOn(after: exercise) }
    }

    private func goOn(after exercise: SoloExercise) async throws {
        let stays = reading?.isOver == false
        if !stays, isOver?() == true { return stop() }
        // Time to read what was said, and to look at the next key.
        phase = .said
        (pressed, sounding) = ([:], [])
        let last = exercise.key.sharps
        if !stays { choose() } else if !reading!.isNew {
            isFree.toggle()
            make()
        }
        let set = self.exercise?.key.sharps == last ? settings.gapSame : settings.gap
        try await pause(2)
        play(counting: set)
    }

    /// The exercise is left, and nothing of it counts: the next one comes. In a check-up it is "I can't play this".
    func skip() {
        guard phase != .stopped else { return }
        let waits = phase == .ready
        log.notice("improvisation \(self.exercise?.progression.id ?? "", privacy: .public) skipped")
        halt()
        if isCheckUp, let item { course.pass(item) }
        if isOver?() == true { return stop() }
        choose()
        if !waits { play() }
    }
    var isCheckUp: Bool { settings.autoSolo && course.isPlacing }

    private func finish(_ exercise: SoloExercise) {
        guard exercise.isPlayed(hits) else {
            guard reading != nil, hits.contains(where: { $0.beat > -0.55 && exercise.isUsers(max(0, $0.beat)) }) else { return report = "Nothing was played" }
            reading!.bars = settings.bars(.solo)
            reading!.breakOff()
            return report = ["Broken off", reading!.words].compactMap { $0 }.joined(separator: ": ")
        }
        // A key that is still down sounds to the end.
        let hits = zip(hits, struck).map { SoloExercise.Hit(key: $0.key, beat: $0.beat, end: $1.lasted > 0 ? place($1.time + $1.lasted) : exercise.beats) }
        let result = exercise.judged(hits, isWritten: settings.solo.writes), share = result.share, group = "\(exercise.progression.id):\(exercise.way.rawValue)", isFirst = reading?.isNew ?? true
        reading?.bars = settings.bars(.solo)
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
