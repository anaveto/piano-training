import AVFoundation

/// Plays the questions, on the iPad or on the keyboard, and the user's keys when the iPad plays everything.
/// The samples are the Salamander Grand Piano, one every 3 semitones from A0; when the iPad plays everything, questions
/// and keys go through one sampler with Piano.sf2, so that they sound the same.
/// What it plays and when is decided in PlayerRun.swift; here are the sounds of the iPad.
@MainActor
final class Player: PlayerRun {
    private var engine = AVAudioEngine()
    private var node = AVAudioPlayerNode()
    /// One for each that plays. Files: Piano.sf2, Voice.sf2 (tools/make-voice.py), and Band.sf2 (tools/cut-band.py) for the drums, the bass and the strings.
    /// Without that file the drums are those of Drums.sf2 (tools/make-drums.py), the bass is the piano's and the strings are the singer's.
    private var samplers = [Sheet.Instrument: AVAudioUnitSampler](uniqueKeysWithValues: Sheet.Instrument.allCases.map { ($0, AVAudioUnitSampler()) })
    private var loaded: Set<Sheet.Instrument> = []
    private let band = Bundle.main.url(forResource: "Band", withExtension: "sf2")
    /// The metronome: beats on one node, subdivisions on the other, each with its own volume.
    private var clicker = AVAudioPlayerNode()
    private var subClicker = AVAudioPlayerNode()

    override init(_ midi: Midi) {
        super.init(midi)
        connect()
        // What sounds, and where, from the pedal on that pauses or goes on.
        midi.onMoved = { [weak self] in
            self?.tell("at the pedal")
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { self?.tell("5 s after the pedal") }
        }
        NotificationCenter.default.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.tell("on another output") }
        }
        NotificationCenter.default.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.beginAnew() }
        }
        for name in [Notification.Name.AVAudioEngineConfigurationChange, AVAudioSession.interruptionNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.goOn() }
            }
        }
    }

    override func renew() {
        (engine, node, clicker, subClicker, loaded) = (.init(), .init(), .init(), .init(), [])
        samplers = samplers.mapValues { _ in .init() }
        connect()
    }

    private func connect() {
        #if targetEnvironment(simulator)
        // Nothing sounds there, so the engine asks for no output. With one it waited at the start of the app for the sound service of the simulator, and on a full Mac the system ended the app after
        // 45 seconds (_ReportRPCTimeout, 2 January 2027); and the service looked for the Mac's output once a second in every test.
        try! engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4096)
        #endif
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

    override var hasBand: Bool { band != nil }
    override func load(_ instrument: Sheet.Instrument) throws {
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

    /// For the record: what the app has on, and what the iPad says of its outputs.
    private func tell(_ moment: String) {
        let session = AVAudioSession.sharedInstance()
        log.notice("""
            sound \(moment, privacy: .public): engine \(self.engine.isRunning ? "on" : "off", privacy: .public), metronome \(self.clicks ? "on" : "off", privacy: .public), \(self.output.rawValue, privacy: .public), \
            the piano's own sound \(self.midi.silent ? "off" : "on", privacy: .public), output \(session.currentRoute.outputs.map { "\($0.portType.rawValue) \($0.portName)" }, privacy: .public), \
            other app plays \(session.isOtherAudioPlaying), volume \(session.outputVolume)
            """)
    }

    override var latency: Double { AVAudioSession.sharedInstance().outputLatency }
    override func stopEngine() { engine.stop() }
    override func resetPiano() { samplers[.piano]!.reset() }

    override func sound(_ recording: AVAudioPCMBuffer) {
        node.scheduleBuffer(recording)
        node.play()
    }
    override func stopRecording() { node.stop() }
    override func play(sound name: String, _ level: Float) throws {
        log.debug("sound of the hall: \(name, privacy: .public)")
        #if !targetEnvironment(simulator)
        let file = try AVAudioFile(forReading: Bundle.main.url(forResource: name, withExtension: "m4a")!), buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
        try file.read(into: buffer)
        for frame in 0..<Int(buffer.frameLength) { buffer.floatChannelData![0][frame] *= level }
        try startEngine()
        stopRecording()
        sound(buffer)
        #endif
    }

    override func setVolumes(beat: Float, between: Float) { (clicker.volume, subClicker.volume) = (beat, between) }
    override func startTicks() {
        #if !targetEnvironment(simulator)
        clicker.play()
        subClicker.play()
        #endif
    }
    override func stopTicks() {
        clicker.stop()
        subClicker.stop()
    }
    override func tick(_ sound: AVAudioPCMBuffer, isBetween: Bool, at time: Double) {
        (isBetween ? subClicker : clicker).scheduleBuffer(sound, at: AVAudioTime(hostTime: AVAudioTime.hostTime(forSeconds: time)))
    }

    override var until: @Sendable (_ time: Double) async throws -> Void { { try await Task.sleep(until: .now + .seconds($0 - Clock.now), tolerance: .zero) } }
    /// Plays a note or a pedal on somebody's sampler. Audio units take MIDI on any thread.
    override var strike: @Sendable (_ status: UInt8, _ first: UInt8, _ second: UInt8, _ by: Sheet.Instrument) -> Void {
        nonisolated(unsafe) let units = samplers.mapValues(\.audioUnit)
        return { status, first, second, by in MusicDeviceMIDIEvent(units[by]!, UInt32(status), UInt32(first), UInt32(second), 0) }
    }

    override func startEngine() throws {
        #if !targetEnvironment(simulator) // The simulator plays on the Mac's speakers.
        guard !engine.isRunning else { return }
        let session = AVAudioSession.sharedInstance(), clock = ContinuousClock(), begun = clock.now
        var active = begun
        do {
            try session.setCategory(.playback)
            try session.setPreferredIOBufferDuration(0.005)
            try session.setActive(true)
            active = clock.now
            try engine.start()
        } catch {
            tell("does not begin")
            throw error
        }
        // Which of the two holds the page for half a second at the first sound (the iPad's log, 31 December and 1 January 2027).
        let ofSession = Int((active - begun) / .milliseconds(1)), ofEngine = Int((clock.now - active) / .milliseconds(1))
        log.notice("engine on \(session.currentRoute.outputs.map { "\($0.portType.rawValue) \($0.portName)" }, privacy: .public) latency=\(session.outputLatency) buffer=\(session.ioBufferDuration) session=\(ofSession) engine=\(ofEngine) ms")
        #endif
    }
}
