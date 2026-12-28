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
    /// The last half beat that began; before 0 it is counted off.
    private(set) var beat = -4.0
    /// The keys that are down, with whether they fit; and those that the app plays.
    private(set) var pressed: [Int: Bool] = [:]
    private(set) var sounding: Set<Int> = []
    private(set) var report: String?
    private(set) var points = 0.0
    private(set) var count = 0
    var accuracy: Double? { count == 0 ? nil : points / Double(count) }

    @ObservationIgnored private var item: String?
    @ObservationIgnored private var hits: [SoloExercise.Hit] = []
    @ObservationIgnored private var struck: [(time: Double, key: Int, velocity: Int, lasted: Double)] = []
    @ObservationIgnored private var tallies: [String: Tally] = [:]
    /// When the first bar began, by the host clock.
    @ObservationIgnored private var begin = 0.0
    @ObservationIgnored private var deck: [String] = []
    @ObservationIgnored private var turn = Int.random(in: 0..<1000)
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
        if exercise == nil { choose() }
        waiting ? phase = .ready : play()
    }

    /// The pedal: begins, and stops; the key then begins anew.
    func toggle() {
        guard phase != .stopped else { return }
        if phase == .ready { return play() }
        log.notice("improvisation stopped by the pedal")
        halt()
        phase = .ready
    }

    var guide: Guide? { exercise.flatMap { Guide.of(.solo, "\($0.progression.id):\($0.way.rawValue)", settings, .init(shown: shows ? .notes : .symbols, step: $0.step, isCheckUp: settings.autoSolo && course.isPlacing)) } }

    /// It is played, not counted off.
    var isAttended: Bool { phase == .playing && beat < 0 }

    func stop() {
        if phase != .stopped { log.notice("improvisation stops") }
        halt()
        phase = .stopped
    }

    private func halt() {
        task?.cancel()
        player.stop()
        player.stopClicks()
        (beat, sounding, pressed) = (-4, [], [:])
    }

    func key(_ note: Int, _ down: Bool, at time: Double, velocity: Int = 0) {
        guard phase == .playing, let exercise else { return pressed[note] = nil }
        guard down else {
            pressed[note] = nil
            if let index = struck.lastIndex(where: { $0.key == note }) { struck[index].lasted = time - struck[index].time }
            return
        }
        let at = place(time)
        pressed[note] = exercise.isRight(note, at: max(-exercise.modelled, at))
        guard at > -0.55 - exercise.modelled else { return }
        hits.append(.init(key: note, beat: at))
        struck.append((time, note, velocity, 0))
    }

    /// The beat at a time, without the swing.
    private func place(_ time: Double) -> Double {
        let beat = (time - begin) * Double(tempo) / 60
        return exercise?.isSwung == true ? SoloExercise.straight(beat, settings.solo.swing) : beat
    }

    private func seconds(_ beat: Double) -> Double { (exercise?.isSwung == true ? SoloExercise.swung(beat, settings.solo.swing) : beat) * 60 / Double(tempo) }

    private func choose() {
        let own = settings.solo
        turn += 1
        if settings.autoSolo {
            let next = course.next(not: item), isFirm = course.isFirm(next)
            // Once it is firm the chord symbols are enough; over a song they are from the beginning on.
            (item, tempo, shows) = (next, max(20, Int(course.tempo(harmony: Harmony.group(next)).rounded())), own.shows && !isFirm && Songs.split(next) == nil)
            // Eight bars of a tune until that is firm, then sixteen, and all of it once it is known.
            exercise = exercise(next, course.step(solo: next), notes: course.notes(solo: next), bars: course[next].stage == .known ? 0 : isFirm ? 16 : 8)
        } else {
            if deck.isEmpty { deck = own.list.reversed() }
            (item, tempo, shows) = (nil, own.tempo, own.shows)
            exercise = deck.popLast().flatMap { exercise($0, own.goal, notes: own.notes > 2 ? 0 : own.notes, bars: own.length) }
        }
    }

    /// The idea that is played.
    @ObservationIgnored private var idea: String?

    private func exercise(_ item: String, _ step: SoloStep, notes: Int, bars: Int) -> SoloExercise? {
        let own = settings.solo
        var plan = SoloExercise.Plan(listens: own.listens, matches: own.matches, frees: own.frees, along: own.along, rest: own.rest, writes: own.writes)
        if let (song, way) = Songs.split(item) {
            // A tune that was not met yet sounds twice.
            plan.tunes = course.isSeen(Songs.mark(song.id)) || course.sooner.contains(song.item(.half)) ? 1 : 2
            let exercise = LeadBook.shared.tunes.first { $0.id == song.id }.flatMap { SoloExercise($0, way, bars: bars, chords: own.chords, bass: own.bass, plan: plan) }
            if exercise == nil { log.error("no exercise over \(item, privacy: .public)") }
            return exercise
        }
        guard let (progression, way) = Solo.split(item), let key = Harmony.key(item) else { return nil }
        idea = nil
        // The idea is heard where it counts.
        (plan.step, plan.change, plan.listens) = (step, SoloChange.allCases[turn % SoloChange.allCases.count], own.listens || settings.autoSolo && step != .own)
        plan.notes = notes
        func made(_ idea: Idea?) -> SoloExercise { SoloExercise(progression, way, in: key, bars: own.bars, turn: turn, chords: own.chords, bass: own.bass, plan: plan, idea: idea) }
        // The first one that was not played yet and is what the way asks for; one of the others once all were.
        let all = Ideas.order(progression, way, notes: way == .tones ? notes : 0), open = all.filter { !course.isSeen($0.id) }
        for own in open.isEmpty ? all.shuffled() : open {
            // Only an idea of one bar can be taken to the other chords.
            if plan.step == .change, plan.change == .place, !own.isBar { plan.change = .rhythm }
            let exercise = made(own)
            if exercise.source != nil { (idea, plan.change) = (own.id, exercise.change); return exercise }
        }
        return made(nil)
    }

    private func play() {
        guard let exercise else {
            log.error("no exercise for improvisation: \(self.item ?? "\(self.settings.solo.list.count) chosen", privacy: .public)")
            return stop()
        }
        halt()
        (phase, hits, struck) = (.playing, [], [])
        player.startClicks(Float(settings.clickLevel) / 100, weak: Float(settings.weakBeat) / 100, between: Float(settings.betweenBeat) / 100)
        // The app's part may begin long before the first bar.
        let lead = -seconds(-exercise.lead)
        let sounds = (exercise.backing + exercise.phrases).map { note in
            Sheet.Sounding(key: note.key, on: lead + seconds(note.on), off: lead + seconds(note.off), velocity: Int(Double(player.velocity) * note.force))
        }
        begin = now + 0.4 + lead
        log.notice("solo \(exercise.progression.id, privacy: .public):\(exercise.way.rawValue, privacy: .public) in \(exercise.key.name, privacy: .public) bars=\(exercise.bars) tempo=\(self.tempo) swing=\(exercise.isSwung ? self.settings.solo.swing : 50)")
        func list(_ notes: Set<Int>) -> String { notes.sorted().map { "\($0)" }.joined(separator: ",") }
        for own in exercise.moments { log.debug("over \(own.symbol, privacy: .public) from=\(own.from) to=\(own.to) tones=\(list(own.tones), privacy: .public) scale=\(list(own.scale), privacy: .public) guide=\(list(own.guide), privacy: .public)") }
        do { if !sounds.isEmpty { begin = try player.perform(sounds, at: begin - lead) + lead } } catch { log.error("sound failed: \(error, privacy: .public)") }
        func row<Value>(_ values: [Value]) -> String { values.map { "\($0)" }.joined(separator: ",") }
        log.debug("improvise begin=\(self.begin) motif=\(row(exercise.motif?.beats ?? []), privacy: .public) steps=\(row(exercise.motif?.steps ?? []), privacy: .public) copied=\(exercise.line.isEmpty ? 0 : exercise.copied) half=\(exercise.half) modelled=\(exercise.modelled) goal=\(exercise.step.rawValue, privacy: .public) notes=\(exercise.notes) change=\(exercise.change.rawValue, privacy: .public) line=\(exercise.line.map { "\($0.key)@\($0.on):\($0.off)" }.joined(separator: ","), privacy: .public)")
        task = Task { try? await run(exercise) }
    }

    private func run(_ exercise: SoloExercise) async throws {
        for half in -Int(2 * exercise.lead)..<Int(2 * exercise.beats) {
            let own = Double(half) / 2, at = begin + seconds(own)
            let place = own - (own / exercise.bar).rounded(.down) * exercise.bar, isCompound = exercise.pulse > 1
            if place.truncatingRemainder(dividingBy: exercise.pulse) == 0 {
                try await pause(at - 0.1 - now)
                let number = Int(place / exercise.pulse)
                // Counted off on every beat; then as a drummer does in jazz, on two and four, but on each where slow beats have ticks between: a beat sounds as a beat.
                let isHeard = own < 0 || settings.metronome && (!exercise.isSwung || exercise.bar != 4 || number % 2 == 1)
                let parts = own < 0 || settings.metronome ? Ticks.parts(60 * exercise.pulse / Double(tempo), [isCompound ? 3 : 2], isCompound: isCompound, settings) : 1
                if isHeard || parts > 1 { player.click(at: at, strong: number == 0) }
                for part in 1..<parts { player.click(at: begin + seconds(own + exercise.pulse * Double(part) / Double(parts)), strong: false, between: true) }
            }
            try await pause(at - now)
            (beat, sounding) = (own, Set(exercise.phrases.filter { $0.on < own + 0.5 && $0.off > own }.map(\.key)))
        }
        try await pause(begin + seconds(exercise.beats) - now)
        finish(exercise)
        if isOver?() == true { return stop() }
        // Time to read what was said, and to look at the next key.
        phase = .said
        (pressed, sounding) = ([:], [])
        let last = exercise.key.sharps
        choose()
        try await pause(seconds(Double(max(2, self.exercise?.key.sharps == last ? settings.gapSame : settings.gap))))
        play()
    }

    /// "I can't play this", in a check-up: the next one comes.
    func pass() {
        guard phase != .stopped, course.isPlacing, let item else { return }
        halt()
        course.pass(item)
        if isOver?() == true { return stop() }
        choose()
        play()
    }

    private func finish(_ exercise: SoloExercise) {
        guard exercise.isPlayed(hits) else { return report = "Nothing was played" }
        if let tune = exercise.tune { course.see(Songs.mark(tune.id)) } else if let idea { course.see(idea) }
        // A key that is still down sounds to the end.
        let hits = zip(hits, struck).map { SoloExercise.Hit(key: $0.key, beat: $0.beat, end: $1.lasted > 0 ? place($1.time + $1.lasted) : exercise.beats) }
        let result = exercise.judged(hits), share = result.count == 0 ? 1 : result.right / Double(result.count), group = "\(exercise.progression.id):\(exercise.way.rawValue)"
        (points, count) = (points + result.right, count + result.count)
        tallies[group] = tallies[group, default: Tally()] + Tally(points: result.right, count: result.count)
        statistics.set(.solo, tallies)
        report = "\(exercise.tune?.title ?? exercise.key.name): \(share.formatted(.percent.precision(.fractionLength(0)))) right · \(result.text)\(exercise.source.map { " · \($0)" } ?? "")"
        log.notice("report \(self.report!, privacy: .public)")
        let early = exercise.early, own = hits.enumerated().filter { $0.element.beat > -early && $0.element.beat < exercise.beats && exercise.isUsers(max(0, $0.element.beat)) }
        let notes = zip(own, result.fits).map { hit, fit in [Int(hit.element.beat * 480), hit.element.key, 0, Int(2 * fit), 0, Int(struck[hit.offset].lasted * Double(tempo) * 8), struck[hit.offset].velocity] }
        statistics.notes.add(NoteLog.Exercise(kind: "solo", exercise: "\(group):\(exercise.step == .own ? shows ? "notes" : "symbols" : exercise.step.rawValue)", key: exercise.key.rawValue, tempo: tempo, beat: 480, hand: nil, share: share, notes: notes, wrong: [], automatic: settings.autoSolo))
        if let item { course.played(harmony: item, share: share) }
    }
}
