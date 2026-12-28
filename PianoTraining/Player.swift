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
        didSet { UserDefaults.standard.set(output.rawValue, forKey: "output") }
    }

    @ObservationIgnored private let midi: Midi
    @ObservationIgnored private var engine = AVAudioEngine()
    @ObservationIgnored private var node = AVAudioPlayerNode()
    /// One for each that plays. Files: Piano.sf2, Voice.sf2 (tools/make-voice.py), and Band.sf2 (tools/cut-band.py) for the drums, the bass and the strings.
    /// Without that file the drums are those of Drums.sf2 (tools/make-drums.py), the bass is the piano's and the strings are the singer's.
    @ObservationIgnored private var samplers = [Sheet.Instrument: AVAudioUnitSampler](uniqueKeysWithValues: Sheet.Instrument.allCases.map { ($0, AVAudioUnitSampler()) })
    @ObservationIgnored private var loaded: Set<Sheet.Instrument> = []
    @ObservationIgnored private let band = Bundle.main.url(forResource: "Band", withExtension: "sf2")
    /// The metronome.
    @ObservationIgnored private var clicker = AVAudioPlayerNode()
    @ObservationIgnored private var clicks = false
    /// Who plays with the piano now, beside the drums.
    @ObservationIgnored private var second: Sheet.Instrument?
    /// How loud the clicks are: the first of a bar, the others, those between.
    @ObservationIgnored private var forces: [UInt8] = [100, 80, 40]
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
    /// When everything sounds from the keyboard, the metronome too: a Kawai piano has one that it plays on being told, also in its headphones.
    var clicksOnKeyboard = UserDefaults.standard.object(forKey: "clicksOnKeyboard") as? Bool ?? true {
        didSet { UserDefaults.standard.set(clicksOnKeyboard, forKey: "clicksOnKeyboard") }
    }

    init(_ midi: Midi) {
        self.midi = midi
        connect()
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
                (self.engine, self.node, self.clicker, self.loaded) = (.init(), .init(), .init(), [])
                self.samplers = self.samplers.mapValues { _ in .init() }
                self.connect()
                self.playKeys(keys)
                if self.clicks { do { try self.startEngine(); self.playClicker() } catch { log.error("sound failed: \(error, privacy: .public)") } }
            }
        }
        // Headphones plugged in or out stop the engine.
        for name in [Notification.Name.AVAudioEngineConfigurationChange, AVAudioSession.interruptionNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, self.playsKeys || self.clicks else { return }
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
        engine.connect(node, to: engine.mainMixerNode, format: format)
        engine.connect(clicker, to: engine.mainMixerNode, format: format)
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

    /// `level`: 1 for as loud as the recordings are. `weak`: the beats after the first of a bar, as a part of that; `between`: the ticks between beats, as a part of those.
    /// `with`: who plays with the piano, beside the drums.
    func startClicks(_ settings: Settings, with second: Sheet.Instrument? = nil) {
        let level = Float(settings.clickLevel) / 100, weak = Float(settings.weakBeat) / 100, between = Float(settings.betweenBeat) / 100
        (clicks, self.second) = (true, second)
        loadTicks([1, weak, weak * between])
        forces = [level, level * weak, level * weak * between].map { UInt8(min(127, max(1, 100 * $0.squareRoot()))) }
        if onKeyboard, clicksOnKeyboard || second != nil { midi.kawai.begin(voice: second.flatMap(Self.second)) }
        clicker.volume = level
        do {
            try startEngine()
            playClicker()
        } catch {
            log.error("sound failed: \(error, privacy: .public)")
        }
    }

    /// Sounds one beat at a time of the host clock, tick and tock in turn, or what is `between` two beats, by a sound of its own: from the piano when
    /// everything sounds there and it has answered, else from the iPad.
    func click(at time: Double, strong: Bool, between: Bool = false) {
        log.debug("click at \(time) \(between ? "between" : "strong=\(strong)", privacy: .public)")
        if !between { beat += 1 }
        let turn = beat
        guard onKeyboard, clicksOnKeyboard else { return tick(at: time, turn, strong: strong, between: between) }
        midi.kawai.whenKnown { [weak self] byPiano in
            guard let self else { return }
            guard byPiano else { return self.tick(at: time, turn, strong: strong, between: between) }
            // The bell and the click of its metronome (A♯0 and A0 of the drum sounds), and the closed hi-hat for what is between.
            let key: UInt8 = between ? 42 : strong ? 34 : 33, late = max(0, time - AVAudioTime.seconds(forHostTime: mach_absolute_time()))
            self.midi.send([0x90, key, self.forces[between ? 2 : strong ? 0 : 1]], after: late, channel: 9)
            self.midi.send([0x80, key, 0], after: late + 0.04, channel: 9)
        }
    }

    /// Headphones play late, Bluetooth ones by 0.1 to 0.2 s: the beat goes out that much earlier.
    private func tick(at time: Double, _ beat: Int, strong: Bool, between: Bool) {
        #if !targetEnvironment(simulator)
        let start = time - AVAudioSession.sharedInstance().outputLatency, late = AVAudioTime.seconds(forHostTime: mach_absolute_time()) - start
        if late > 0 { log.notice("a beat comes \(Int(1000 * late)) ms late") }
        clicker.scheduleBuffer(ticks[between ? 2 : beat % 2][strong ? 0 : 1], at: AVAudioTime(hostTime: AVAudioTime.hostTime(forSeconds: start)))
        #endif
    }

    func stopClicks() {
        clicks = false
        clicker.stop()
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
        if clicks { clicker.play() }
        #endif
    }

    @ObservationIgnored private var beat = 0
    /// A mechanical metronome (tools/make-ticks.py): tick and tock, each for the first beat of a bar and for the others, and a small, high one for what is between.
    @ObservationIgnored private var ticks: [[AVAudioPCMBuffer]] = []
    @ObservationIgnored private var levels: [Float] = []

    private func loadTicks(_ levels: [Float]) {
        guard levels != self.levels else { return }
        self.levels = levels
        ticks = [("Tick", levels.prefix(2)), ("Tock", levels.prefix(2)), ("Between", [levels[2], levels[2]])].map { name, levels in levels.map { level in
            let file = try! AVAudioFile(forReading: Bundle.main.url(forResource: name, withExtension: "wav")!)
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(file.length))!
            try! file.read(into: buffer)
            for frame in 0..<Int(buffer.frameLength) { buffer.floatChannelData![0][frame] *= level }
            return buffer
        } }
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
