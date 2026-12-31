import AVFoundation

/// Which device plays the questions and which the user's keys.
enum Output: String, CaseIterable {
    case separate = "Questions on the iPad, your keys on the keyboard"
    case keyboard = "Everything on the keyboard"
    case iPad = "Everything on the iPad"
}

/// Plays the questions, on the iPad or on the keyboard, and the user's keys when the iPad plays everything.
/// The samples are the Salamander Grand Piano, one every 3 semitones from A0; when the iPad plays everything, questions
/// and keys go through one sampler with Piano.sf2, so that they sound the same.
@MainActor @Observable
final class Player {
    var output = Output(rawValue: UserDefaults.standard.string(forKey: "output") ?? "") ?? .separate {
        didSet {
            UserDefaults.standard.set(output.rawValue, forKey: "output")
            askPiano()
        }
    }

    @ObservationIgnored private let midi: Midi
    @ObservationIgnored private var engine = AVAudioEngine()
    @ObservationIgnored private var node = AVAudioPlayerNode()
    /// One for each that plays. Files: Piano.sf2, Voice.sf2 (tools/make-voice.py), and Band.sf2 (tools/cut-band.py) for the drums, the bass and the strings.
    /// Without that file the drums are those of Drums.sf2 (tools/make-drums.py), the bass is the piano's and the strings are the singer's.
    @ObservationIgnored private var samplers = [Sheet.Instrument: AVAudioUnitSampler](uniqueKeysWithValues: Sheet.Instrument.allCases.map { ($0, AVAudioUnitSampler()) })
    @ObservationIgnored private var loaded: Set<Sheet.Instrument> = []
    @ObservationIgnored private let band = Bundle.main.url(forResource: "Band", withExtension: "sf2")
    /// The metronome: beats on one node, subdivisions on the other, each with its own volume.
    @ObservationIgnored private var clicker = AVAudioPlayerNode()
    @ObservationIgnored private var subClicker = AVAudioPlayerNode()
    @ObservationIgnored private var clicks = false
    /// Who plays with the piano now, beside the drums.
    @ObservationIgnored private var second: Sheet.Instrument?
    /// How loud the clicks are beside each other: the first of a bar, the others, those between.
    @ObservationIgnored private var shares: [Float] = MetronomeClick.allCases.map { $0.share(weak: 0.6, between: 0.6) }
    @ObservationIgnored private var playsKeys = false
    /// The last question on the sampler.
    @ObservationIgnored private var striking: Task<Void, Never>?
    /// The last question sent to the keyboard, and when it ends.
    @ObservationIgnored private var sent: (notes: [Int], second: [Int], end: Date) = ([], [], .distantPast)
    @ObservationIgnored private let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
    /// Milliseconds in which a note of the recordings fades out.
    var fading = UserDefaults.standard.object(forKey: "fading") as? Int ?? 20 {
        didSet { UserDefaults.standard.set(fading, forKey: "fading") }
    }
    private var fade: Double { Double(fading) / 1000 }
    /// How hard the keyboard and the sampler strike the notes that the app plays: at first piano (mezzo-forte is 80).
    var velocity = UserDefaults.standard.object(forKey: "velocity") as? Int ?? 49 {
        didSet { UserDefaults.standard.set(velocity, forKey: "velocity") }
    }
    private var strength: UInt8 { UInt8(min(127, max(1, velocity))) }
    /// The recordings, by themselves as loud as mezzo-forte is meant here, change by as much as the sampler.
    private var softer: Float { pow(Float(strength) / 80, 2) }

    private var onKeyboard: Bool { output == .keyboard && midi.receives }
    /// How long before a note sounds it has to go out where one plays along that nobody can foresee: a slice of the music, and from the iPad what headphones
    /// and the slowest of its sounds need.
    func ahead(for all: Set<Sheet.Instrument>) -> Double {
        0.07 + (all.map(sound).filter { !isThere($0) }.map { AVAudioSession.sharedInstance().outputLatency + (Self.measured[$0]?.late ?? 0) }.max() ?? 0)
    }
    /// The iPad's sounds against its piano, as tools/measure-band.swift finds them: how many seconds later each is heard after the stroke, and what it takes
    /// in dB to be as loud. The singer stays below the piano.
    private static let measured: [Sheet.Instrument: (late: Double, gain: Float)] = [
        .singer: (0.07, 0), .violin: (0.04, 3.9), .cello: (0.075, 3.5), .flute: (0.035, -4), .bass: (0.005, 1.5)
    ]
    /// When everything sounds from the keyboard, the metronome too: a Kawai plays the chosen sound as its GM2 drum voice on channel 10,
    /// also in its headphones. Off, or where the piano does not answer: the iPad plays the chosen sound.
    var clicksOnKeyboard = MetronomeSound.pianoClicks(stored: UserDefaults.standard.object(forKey: "clicksOnKeyboard") as? Bool) {
        didSet {
            UserDefaults.standard.set(clicksOnKeyboard, forKey: "clicksOnKeyboard")
            askPiano()
        }
    }
    /// The volumes of the beat clicks and of the subdivision clicks, each per cent, from the iPad and from the piano. Each holds at once.
    var beatLevel = MetronomeLevels.load().beat {
        didSet {
            let fixed = MetronomeGain.clamp(beatLevel)
            if fixed != beatLevel { beatLevel = fixed; return }
            saveLevels()
            setLevel()
        }
    }
    var subdivisionLevel = MetronomeLevels.load().subdivision {
        didSet {
            let fixed = MetronomeGain.clamp(subdivisionLevel)
            if fixed != subdivisionLevel { subdivisionLevel = fixed; return }
            saveLevels()
            setLevel()
        }
    }
    static let clickLevels = MetronomeGain.levels
    /// The tempo and time signature of the listen button, saved; changing either while listening restarts its bar at once.
    var listenTempo = MetronomeAudition.load().tempo {
        didSet {
            let fixed = MetronomeAudition.clamp(listenTempo)
            if fixed != listenTempo { listenTempo = fixed; return }
            saveListen()
            if isListening { beginListenSchedule() }
        }
    }
    var listenMetre = MetronomeAudition.load().metre {
        didSet {
            saveListen()
            if isListening { beginListenSchedule() }
        }
    }
    /// The piano's drum note for a beat and for a subdivision on channel 10: any of the Standard Set's 61 percussion sounds. The next click uses it.
    var keyboardBeatSound = MetronomeSounds.load().keyboardBeat {
        didSet { saveSounds() }
    }
    var keyboardSubdivisionSound = MetronomeSounds.load().keyboardSubdivision {
        didSet { saveSounds() }
    }
    /// One sound for both, in place of the two pairs while it is on.
    var sameSound = SameSound.load() {
        didSet {
            sameSound.save()
            if clicks || isListening { loadTicks() }
        }
    }
    private(set) var hiddenKeyboard = HiddenSounds<PianoDrumSound>.load() {
        didSet { hiddenKeyboard.save() }
    }
    private(set) var hiddenIPad = HiddenSounds<MetronomeSound>.load() {
        didSet { hiddenIPad.save() }
    }
    /// The arrows go through the hidden sounds, to hear them and bring them back. Afterwards a choice that is still hidden is again what it was before.
    var showsHidden = false {
        didSet {
            guard showsHidden != oldValue else { return }
            if showsHidden { beforeHidden = (Self.keyboardChoices.map { self[keyPath: $0] }, Self.ipadChoices.map { self[keyPath: $0] }) } else {
                settle(Self.keyboardChoices, beforeHidden.keyboard, hiddenKeyboard)
                settle(Self.ipadChoices, beforeHidden.ipad, hiddenIPad)
            }
        }
    }
    @ObservationIgnored private var beforeHidden: (keyboard: [PianoDrumSound], ipad: [MetronomeSound]) = ([], [])
    private static let keyboardChoices: [ReferenceWritableKeyPath<Player, PianoDrumSound>] = [\.keyboardBeatSound, \.keyboardSubdivisionSound, \.sameSound.keyboard]
    private static let ipadChoices: [ReferenceWritableKeyPath<Player, MetronomeSound>] = [\.ipadBeatSound, \.ipadSubdivisionSound, \.sameSound.ipad]
    /// The iPad's WAV sound for a beat and for a subdivision; they may differ. The next click uses it.
    var ipadBeatSound = MetronomeSounds.load().ipadBeat {
        didSet {
            saveSounds()
            if clicks || isListening { loadTicks() }
        }
    }
    var ipadSubdivisionSound = MetronomeSounds.load().ipadSubdivision {
        didSet {
            saveSounds()
            if clicks || isListening { loadTicks() }
        }
    }
    /// Whether the listen button is playing the beat and subdivision sounds at the chosen tempo and time signature.
    var isListening = false
    @ObservationIgnored private var listenTask: Task<Void, Never>?
    /// The rule that decides the listen preview's subdivisions: the settings' ticks between slow beats, taken when Listen is tapped, and used at every tempo.
    @ObservationIgnored private var listenSubdivision = MetronomeSubdivision.first

    private func saveSounds() {
        MetronomeSounds(keyboardBeat: keyboardBeatSound, keyboardSubdivision: keyboardSubdivisionSound,
                        ipadBeat: ipadBeatSound, ipadSubdivision: ipadSubdivisionSound).save()
    }

    private func saveLevels() {
        MetronomeLevels(beat: beatLevel, subdivision: subdivisionLevel).save()
    }

    private func saveListen() {
        MetronomeAudition(tempo: listenTempo, metre: listenMetre).save()
    }

    /// A choice that is hidden becomes what it was before, or the next shown sound.
    private func settle<Sound: ListedSound>(_ choices: [ReferenceWritableKeyPath<Player, Sound>], _ before: [Sound], _ hidden: HiddenSounds<Sound>) {
        for (place, choice) in choices.enumerated() where hidden.hidden.contains(self[keyPath: choice]) {
            let earlier = place < before.count ? before[place] : self[keyPath: choice]
            self[keyPath: choice] = hidden.hidden.contains(earlier) ? hidden.next(after: earlier) : earlier
        }
    }

    /// Hides a sound, or brings it back. What played it goes on to the next one; among the hidden ones it stays to be heard.
    func hide(_ sound: PianoDrumSound, _ isHidden: Bool) {
        if isHidden { hiddenKeyboard.hide(sound) } else { hiddenKeyboard.show(sound) }
        if !showsHidden { settle(Self.keyboardChoices, [], hiddenKeyboard) }
    }
    func hide(_ sound: MetronomeSound, _ isHidden: Bool) {
        if isHidden { hiddenIPad.hide(sound) } else { hiddenIPad.show(sound) }
        if !showsHidden { settle(Self.ipadChoices, [], hiddenIPad) }
    }

    /// Every sound is in the lists again, and the beat and the subdivision have their own.
    func resetSounds() {
        (hiddenKeyboard, hiddenIPad, showsHidden) = (.init(), .init(), false)
        (keyboardBeatSound, keyboardSubdivisionSound, ipadBeatSound, ipadSubdivisionSound) = (.defaultBeat, .defaultSubdivision, .default, .default)
        sameSound = SameSound(isOn: false, keyboard: .defaultBeat, ipad: .default)
    }

    /// The listen button: starts the beat and subdivision sounds at the chosen tempo and time signature, a second tap stops them.
    func toggleListening(weak: Float = 0.6, between: Float = 0.6, subdivision: MetronomeSubdivision = .first) {
        isListening ? stopListening() : startListening(weak: weak, between: between, subdivision: subdivision)
    }

    func startListening(weak: Float = 0.6, between: Float = 0.6, subdivision: MetronomeSubdivision = .first) {
        guard !isListening else { return }
        isListening = true
        listenSubdivision = subdivision
        shares = MetronomeClick.allCases.map { $0.share(weak: weak, between: between) }
        loadTicks()
        setLevel()
        askPiano()
        do {
            try startEngine()
            if !clicks { playClicker() }
        } catch {
            log.error("sound failed: \(error, privacy: .public)")
            endListening()
            if !clicks { midi.kawai.end() }
            return
        }
        beginListenSchedule()
    }

    /// Schedules one bar after another from 0.25 s ahead, waking 80 ms before each click; a change of tempo or time signature restarts here.
    private func beginListenSchedule() {
        listenTask?.cancel()
        let audition = MetronomeAudition(tempo: listenTempo, metre: listenMetre)
        let clicks = audition.clicks(listenSubdivision), barSeconds = audition.barSeconds
        let start = AVAudioTime.seconds(forHostTime: mach_absolute_time()) + 0.25
        listenTask = Task { @MainActor [weak self] in
            var bar = 0
            while !Task.isCancelled {
                let barStart = start + Double(bar) * barSeconds
                for click in clicks {
                    let at = barStart + click.at
                    let wait = at - 0.08 - AVAudioTime.seconds(forHostTime: mach_absolute_time())
                    if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
                    guard !Task.isCancelled, let self, self.isListening else { return }
                    self.click(at: at, strong: click.strong, between: click.between)
                }
                bar += 1
            }
        }
    }

    func stopListening() {
        guard isListening else { return }
        endListening()
        if !clicks {
            midi.kawai.end()
            clicker.stop()
            subClicker.stop()
            if !playsKeys { engine.stop() }
        }
    }

    private func endListening() {
        isListening = false
        listenTask?.cancel()
        listenTask = nil
    }

    init(_ midi: Midi) {
        self.midi = midi
        connect()
        // The app ended while the hidden ones were looked at.
        settle(Self.keyboardChoices, [], hiddenKeyboard)
        settle(Self.ipadChoices, [], hiddenIPad)
        // What sounds, and where, from the pedal on that pauses or goes on.
        midi.onMoved = { [weak self] in
            self?.tell("at the pedal")
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { self?.tell("5 s after the pedal") }
        }
        NotificationCenter.default.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.tell("on another output") }
        }
        // The system's sound service has ended and begun again: nothing that was made before it works any more.
        NotificationCenter.default.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                log.notice("sound is set up anew")
                let keys = self.playsKeys
                self.playKeys(false)
                (self.engine, self.node, self.clicker, self.subClicker, self.loaded) = (.init(), .init(), .init(), .init(), [])
                self.samplers = self.samplers.mapValues { _ in .init() }
                self.connect()
                self.playKeys(keys)
                if self.clicks || self.isListening { do { try self.startEngine(); self.setLevel(); self.playClicker() } catch { log.error("sound failed: \(error, privacy: .public)") } }
            }
        }
        // Headphones plugged in or out stop the engine.
        for name in [Notification.Name.AVAudioEngineConfigurationChange, AVAudioSession.interruptionNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, self.playsKeys || self.clicks || self.isListening else { return }
                    do {
                        try self.startEngine()
                        self.playClicker()
                    } catch { log.error("sound failed: \(error, privacy: .public)") }
                }
            }
        }
    }

    private func connect() {
        engine.attach(node)
        engine.attach(clicker)
        engine.attach(subClicker)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        engine.connect(clicker, to: engine.mainMixerNode, format: format)
        engine.connect(subClicker, to: engine.mainMixerNode, format: format)
        for sampler in samplers.values {
            engine.attach(sampler)
            engine.connect(sampler, to: engine.mainMixerNode, format: nil)
        }
    }

    /// Whose sound it has when the iPad plays it.
    private func own(_ instrument: Sheet.Instrument) -> Sheet.Instrument {
        guard band == nil else { return instrument }
        return switch instrument { case .bass: .piano; case .violin, .cello, .flute: .singer; default: instrument }
    }

    /// A second sound comes from the piano if that has one to spare, else from the iPad. So do the drums from its drum sounds, on the channel of the metronome.
    private func isThere(_ instrument: Sheet.Instrument) -> Bool {
        guard onKeyboard else { return false }
        return switch instrument {
        case .piano: true
        case .drums: clicksOnKeyboard && midi.kawai.state == .signedIn
        default: midi.kawai.sings(Self.second(instrument))
        }
    }
    /// Whose sound it has. The bass is the piano's own if it has no other; and it has one second sound at a time: where several play with the piano, they all have that.
    private func sound(_ instrument: Sheet.Instrument) -> Sheet.Instrument {
        if isThere(instrument) || instrument == .drums { return instrument }
        if onKeyboard, instrument == .bass { return .piano }
        return second.flatMap { isThere($0) ? $0 : nil } ?? own(instrument)
    }

    private func load(_ instrument: Sheet.Instrument) throws {
        guard loaded.insert(instrument).inserted else { return }
        let start = Date()
        func file(_ name: String) -> URL { Bundle.main.url(forResource: name, withExtension: "sf2")! }
        let (url, program): (URL, UInt8) = switch instrument {
        case .piano: (file("Piano"), 0)
        case .singer: (file("Voice"), 0)
        case .drums: (band ?? file("Drums"), 0)
        case .bass: (band!, 32)
        case .violin: (band!, 40)
        case .cello: (band!, 42)
        case .flute: (band!, 73)
        }
        do {
            try samplers[instrument]!.loadSoundBankInstrument(at: url, program: program, bankMSB: UInt8(kAUSampler_DefaultMelodicBankMSB), bankLSB: 0)
        } catch {
            loaded.remove(instrument)
            throw error
        }
        samplers[instrument]!.overallGain = Self.measured[instrument]?.gain ?? 0
        log.notice("\(String(describing: instrument), privacy: .public) loaded in \(Date().timeIntervalSince(start)) s")
    }

    /// While on, the iPad plays the keys and pedals, and the keyboard's own sound is off.
    func playKeys(_ on: Bool) {
        guard on != playsKeys else { return }
        do {
            if on {
                try load(.piano)
                try startEngine()
            }
        } catch {
            log.error("sound failed: \(error, privacy: .public)")
            return
        }
        playsKeys = on
        let strike = strike
        @Sendable func key(_ status: UInt8, _ first: UInt8, _ second: UInt8) { strike(status, first, second, .piano) }
        midi.listener.withLock { $0 = on ? key : nil }
        midi.silent = on
        if !on {
            stop()
            samplers[.piano]!.reset()
        }
    }

    @ObservationIgnored private var restsFromKeys = false
    /// While the microphone listens the iPad plays nothing: its engine would take the sound for itself and end the recording.
    func rest(_ on: Bool) {
        if on, playsKeys { restsFromKeys = true; playKeys(false) } else if !on, restsFromKeys { restsFromKeys = false; playKeys(true) }
    }

    /// Seconds until the last note of a sequence starts and until it ends.
    func times(_ count: Int, duration: Double, spacing: Double) -> (lastStart: Double, end: Double) {
        let steps = Double(count - 1) * (duration + spacing)
        if onKeyboard { return (steps, steps + duration) }
        let lastStart = steps + AVAudioSession.sharedInstance().outputLatency
        return (lastStart, lastStart + duration + fade)
    }

    /// The notes of a moment sound together, one moment after the other.
    func play(_ moments: [[Int]], duration: Double, spacing: Double) throws {
        log.detail("app plays \(moments) on \(onKeyboard ? "the keyboard" : playsKeys ? "the iPad, with the keys" : "the iPad")")
        let notes = moments.flatMap { $0 }
        if onKeyboard {
            endSent()
            for (index, moment) in moments.enumerated() {
                let start = Double(index) * (duration + spacing)
                moment.forEach { midi.send([0x90, UInt8($0), strength], after: start) }
                moment.forEach { midi.send([0x80, UInt8($0), 64], after: start + duration) }
            }
            sent = (notes, [], Date() + times(moments.count, duration: duration, spacing: spacing).end)
            return
        }
        if playsKeys {
            try startEngine()
            let strike = strike, velocity = strength, before = striking, start = ContinuousClock.now
            before?.cancel()
            striking = Task.detached(priority: .high) {
                await before?.value
                defer { Set(notes).forEach { strike(0x80, UInt8($0), 0, .piano) } }
                for (index, moment) in moments.enumerated() {
                    let from = start + .seconds(Double(index) * (duration + spacing))
                    guard (try? await Task.sleep(until: from, tolerance: .zero)) != nil else { return }
                    moment.forEach { strike(0x90, UInt8($0), velocity, .piano) }
                    guard (try? await Task.sleep(until: from + .seconds(duration), tolerance: .zero)) != nil else { return }
                    moment.forEach { strike(0x80, UInt8($0), 0, .piano) }
                }
            }
            return
        }
        #if !targetEnvironment(simulator)
        try startEngine()
        node.stop()
        node.scheduleBuffer(try render(moments, duration: duration, spacing: spacing))
        node.play()
        #endif
    }

    /// Plays a piece, its times in seconds, and says when it began by the host clock: at once, or at a time that is given. `follows`: what sounds goes on to its end.
    @discardableResult func perform(_ notes: [Sheet.Sounding], at time: Double? = nil, follows: Bool = false) throws -> Double {
        if !follows { stop() }
        guard let last = notes.map(\.off).max() else {
            log.notice("the app plays nothing: no notes")
            return 0
        }
        let now = AVAudioTime.seconds(forHostTime: mach_absolute_time()), late = onKeyboard ? 0 : AVAudioSession.sharedInstance().outputLatency
        let begin = time.map { max(0.02, $0 - now - late) } ?? 0.15
        let sounds = Dictionary(uniqueKeysWithValues: Set(notes.map(\.by)).map { ($0, sound($0)) })
        // The same key again needs a moment between; that of another instrument is another one.
        var next: [Sheet.Instrument: [Int: Double]] = [:]
        let notes = notes.sorted { $0.on > $1.on }.map { note in
            let by = sounds[note.by]!
            defer { next[by, default: [:]][note.key] = note.on }
            return Sheet.Sounding(key: note.key, on: note.on, off: max(note.on + 0.03, min(note.off, (next[by]?[note.key] ?? .infinity) - 0.04)), velocity: note.velocity, by: by)
        }
        func force(_ note: Sheet.Sounding) -> UInt8 { note.velocity.map { UInt8(min(127, max(1, $0))) } ?? strength }
        let there = notes.filter { isThere($0.by) }, here = notes.filter { !isThere($0.by) }
        if onKeyboard {
            for note in there.reversed() {
                let channel: UInt8? = note.by == .piano ? nil : note.by == .drums ? 9 : 1
                midi.send([0x90, UInt8(note.key), force(note)], after: begin + note.on, channel: channel)
                midi.send([0x80, UInt8(note.key), 64], after: begin + note.off, channel: channel)
            }
            sent = ((follows ? sent.notes : []) + there.filter { $0.by == .piano }.map(\.key), (follows ? sent.second : []) + there.filter { $0.by != .piano && $0.by != .drums }.map(\.key), Date() + begin + last)
        }
        if !follows {
            func names(_ notes: [Sheet.Sounding]) -> String { Sheet.Instrument.allCases.filter { one in notes.contains { $0.by == one } }.map { "\($0)" }.joined(separator: ", ") }
            log.notice("from the piano: \(names(there), privacy: .public); from the iPad: \(names(here), privacy: .public)")
        }
        guard !here.isEmpty else { return now + begin }
        #if !targetEnvironment(simulator)
        try Set(here.map(\.by)).forEach(load)
        try startEngine()
        #endif
        let earlier = onKeyboard ? AVAudioSession.sharedInstance().outputLatency : 0
        var events: [(time: Double, status: UInt8, key: UInt8, force: UInt8, by: Sheet.Instrument)] = []
        for note in here {
            let sooner = earlier + (Self.measured[note.by]?.late ?? 0)
            events += [(note.on - sooner, 0x90, UInt8(note.key), force(note), note.by), (note.off - sooner, 0x80, UInt8(note.key), 0, note.by)]
        }
        events.sort { ($0.time, $0.status) < ($1.time, $1.status) }
        let strike = strike, before = striking, start = ContinuousClock.now, all = events
        striking = Task.detached(priority: .high) {
            if !follows { await before?.value }
            await withTaskCancellationHandler {
                defer { for one in Sheet.Instrument.allCases { Set(all.filter { $0.by == one }.map(\.key)).forEach { strike(0x80, $0, 0, one) } } }
                for event in all {
                    guard (try? await Task.sleep(until: start + .seconds(begin + event.time), tolerance: .zero)) != nil else { return }
                    strike(event.status, event.key, event.force, event.by)
                }
            } onCancel: { if follows { before?.cancel() } }
        }
        return now + begin + late
    }

    /// A sound of a hall (tools/make-hall.py), always from the iPad. `level`: 1 for as loud as it was recorded.
    func play(sound name: String, _ level: Float) throws {
        log.debug("sound of the hall: \(name, privacy: .public)")
        #if !targetEnvironment(simulator)
        let file = try AVAudioFile(forReading: Bundle.main.url(forResource: name, withExtension: "m4a")!), buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
        try file.read(into: buffer)
        for frame in 0..<Int(buffer.frameLength) { buffer.floatChannelData![0][frame] *= level }
        try startEngine()
        node.stop()
        node.scheduleBuffer(buffer)
        node.play()
        #endif
    }

    func stop() {
        endSent()
        striking?.cancel()
        node.stop()
        if !playsKeys && !clicks { engine.stop() }
    }

    /// How much softer the beats after the first of a bar and the ticks between beats are, the settings say. `with`: who plays with the piano, beside the drums.
    func startClicks(_ settings: Settings, with second: Sheet.Instrument? = nil) {
        let weak = Float(settings.weakBeat) / 100, between = Float(settings.betweenBeat) / 100
        endListening()
        (clicks, self.second, shares) = (true, second, MetronomeClick.allCases.map { $0.share(weak: weak, between: between) })
        loadTicks()
        setLevel()
        askPiano()
        do {
            try startEngine()
            playClicker()
        } catch {
            log.error("sound failed: \(error, privacy: .public)")
        }
    }

    private func askPiano() {
        let wanted = (clicks || isListening) && onKeyboard
        if wanted, clicksOnKeyboard || second != nil { midi.kawai.begin(voice: second.flatMap(Self.second)) }
        else if wanted || midi.kawai.state != .out { midi.kawai.end() }
    }

    /// The same square curve and ceiling for the iPad's clicks and for the piano's drum clicks, each kind at its own level.
    private func setLevel() {
        clicker.volume = MetronomeGain.playerVolume(beatLevel)
        subClicker.volume = MetronomeGain.playerVolume(subdivisionLevel)
    }

    /// How hard the piano strikes a click: its loudness goes by the square of that.
    private func force(_ kind: MetronomeClick) -> UInt8 {
        let level = kind == .subdivision ? subdivisionLevel : beatLevel
        return MetronomeGain.keyboardForce(share: shares[kind.rawValue], level: level)
    }

    /// Sounds one beat at a time of the host clock, or what is `between` two beats, by the chosen sound: from the piano's drum voice when everything
    /// sounds there and it has answered, else from the iPad.
    func click(at time: Double, strong: Bool, between: Bool = false) {
        log.debug("click at \(time) \(between ? "between" : "strong=\(strong)", privacy: .public)")
        let kind = MetronomeClick(strong: strong, between: between)
        guard onKeyboard, clicksOnKeyboard else { return tick(at: time, kind.rawValue) }
        midi.kawai.whenKnown { [weak self] byPiano in
            guard let self else { return }
            guard byPiano else { return self.tick(at: time, kind.rawValue) }
            // The chosen GM2 drum note on channel 10: the keyboard beat sound, or the subdivision sound between beats.
            let key: UInt8 = self.sameSound.isOn ? self.sameSound.keyboard.note : between ? self.keyboardSubdivisionSound.note : self.keyboardBeatSound.note
            let late = max(0, time - AVAudioTime.seconds(forHostTime: mach_absolute_time()))
            self.midi.send([0x90, key, self.force(kind)], after: late, channel: 9)
            self.midi.send([0x80, key, 0], after: late + 0.04, channel: 9)
        }
    }

    /// Headphones play late, Bluetooth ones by 0.1 to 0.2 s: the beat goes out that much earlier.
    private func tick(at time: Double, _ kind: Int) {
        #if !targetEnvironment(simulator)
        let start = time - AVAudioSession.sharedInstance().outputLatency, late = AVAudioTime.seconds(forHostTime: mach_absolute_time()) - start
        if late > 0 { log.notice("a beat comes \(Int(1000 * late)) ms late") }
        let node = kind == MetronomeClick.subdivision.rawValue ? subClicker : clicker
        node.scheduleBuffer(ticks[kind], at: AVAudioTime(hostTime: AVAudioTime.hostTime(forSeconds: start)))
        #endif
    }

    func stopClicks() {
        endListening()
        clicks = false
        clicker.stop()
        subClicker.stop()
        if midi.kawai.state == .signedIn {
            // The clicks sent ahead do not come any more.
            if sent.end > Date() { endSent() } else { midi.cancel() }
        }
        midi.kawai.end()
        if !playsKeys { engine.stop() }
    }

    /// For the record: what the app has on, and what the iPad says of its outputs.
    private func tell(_ moment: String) {
        let session = AVAudioSession.sharedInstance()
        log.notice("""
            sound \(moment, privacy: .public): engine \(self.engine.isRunning ? "on" : "off", privacy: .public), metronome \(self.clicks ? "on" : "off", privacy: .public), \(self.output.rawValue, privacy: .public), \
            the piano's own sound \(self.midi.silent ? "off" : "on", privacy: .public), output \(session.currentRoute.outputs.map { "\($0.portType.rawValue) \($0.portName)" }, privacy: .public), \
            other app plays \(session.isOtherAudioPlaying), volume \(session.outputVolume)
            """)
    }

    private func playClicker() {
        #if !targetEnvironment(simulator)
        if clicks || isListening { clicker.play(); subClicker.play() }
        #endif
    }

    /// Three clicks: the first beat of a bar, the other beats, and what is between two beats. The last two are the same voice, the subdivision
    /// slightly higher and shorter (tools/make-metronomes.py); the mechanical pair comes from tools/make-ticks.py, or from `ClickOnBeat`/`ClickBetween`
    /// where a copy has them (README.md).
    @ObservationIgnored private var ticks: [AVAudioPCMBuffer] = []
    @ObservationIgnored private var loadedFiles: [String] = []
    @ObservationIgnored private var loadedShares: [Float] = []

    private func loadTicks() {
        // The same sound is the same file.
        let beat = (sameSound.isOn ? sameSound.ipad : ipadBeatSound).files().beat
        let subdivision = sameSound.isOn ? beat : ipadSubdivisionSound.files().subdivision
        guard loadedFiles != [beat, subdivision] || loadedShares != shares else { return }
        (loadedFiles, loadedShares) = ([beat, subdivision], shares)
        let urls = MetronomeClick.allCases.map { $0 == .subdivision ? subdivision : beat }.map { Bundle.main.url(forResource: $0, withExtension: "wav")! }
        ticks = zip(urls, shares).map { url, share in
            let file = try! AVAudioFile(forReading: url)
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(file.length))!
            try! file.read(into: buffer)
            for frame in 0..<Int(buffer.frameLength) { buffer.floatChannelData![0][frame] *= share }
            return buffer
        }
    }

    /// Plays a note or a pedal on somebody's sampler. Audio units take MIDI on any thread.
    private var strike: @Sendable (_ status: UInt8, _ first: UInt8, _ second: UInt8, _ by: Sheet.Instrument) -> Void {
        nonisolated(unsafe) let units = samplers.mapValues(\.audioUnit)
        return { status, first, second, by in MusicDeviceMIDIEvent(units[by]!, UInt32(status), UInt32(first), UInt32(second), 0) }
    }

    /// The sound of a Kawai piano for each that plays on its second channel.
    private static func second(_ instrument: Sheet.Instrument) -> [UInt8]? {
        switch instrument { case .piano, .drums: nil; case .singer: Kawai.voice; case .bass: Kawai.bass; case .violin: Kawai.violin; case .cello: Kawai.cello; case .flute: Kawai.flute }
    }

    private func endSent() {
        guard sent.end > Date() else { return }
        midi.cancel()
        Set(sent.notes).forEach { midi.send([0x80, UInt8($0), 64]) }
        Set(sent.second).forEach { midi.send([0x80, UInt8($0), 64], channel: 1) }
        sent = ([], [], .distantPast)
    }

    private func startEngine() throws {
        #if !targetEnvironment(simulator) // The simulator plays on the Mac's speakers.
        guard !engine.isRunning else { return }
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback)
            try session.setPreferredIOBufferDuration(0.005)
            try session.setActive(true)
            try engine.start()
        } catch {
            tell("does not begin")
            throw error
        }
        log.notice("engine on \(session.currentRoute.outputs.map { "\($0.portType.rawValue) \($0.portName)" }, privacy: .public) latency=\(session.outputLatency) buffer=\(session.ioBufferDuration)")
        #endif
    }

    func render(_ moments: [[Int]], duration: Double, spacing: Double) throws -> AVAudioPCMBuffer {
        let rate = format.sampleRate
        let step = Int((duration + spacing) * rate), held = Int(duration * rate), tail = Int(fade * rate)
        let length = step * (moments.count - 1) + held + tail
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(length))!
        buffer.frameLength = buffer.frameCapacity
        let out = buffer.floatChannelData![0]
        out.update(repeating: 0, count: length)
        for (index, note) in moments.enumerated().flatMap({ index, moment in moment.map { (index, $0) } }) {
            let sampled = 21 + Int((Double(note - 21) / 3).rounded()) * 3
            let ratio = pow(2, Double(note - sampled) / 12)
            let file = try AVAudioFile(forReading: Bundle.main.url(forResource: "\(sampled)", withExtension: "m4a")!)
            let sample = AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                          frameCapacity: AVAudioFrameCount(Double(held + tail) * ratio) + 2)!
            try file.read(into: sample, frameCount: sample.frameCapacity)
            let data = sample.floatChannelData![0], count = Int(sample.frameLength)
            for frame in 0..<(held + tail) {
                let position = Double(frame) * ratio, whole = Int(position)
                guard whole + 1 < count else { break }
                let part = Float(position - Double(whole))
                let gain = frame < held ? 1 : 1 - Float(frame - held) / Float(tail)
                out[index * step + frame] += (data[whole] * (1 - part) + data[whole + 1] * part) * gain
            }
        }
        // Many notes at once are no louder than one can be.
        let peak = (0..<length).reduce(Float(0)) { max($0, abs(out[$1])) }, level = min(softer * min(1, 0.95 / peak), 0.95 / peak)
        for frame in 0..<length { out[frame] *= level }
        return buffer
    }
}
