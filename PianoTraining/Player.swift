import AVFoundation

/// Plays the questions, on the iPad or on the keyboard, and the user's keys when the iPad plays everything.
/// The samples are the Salamander Grand Piano, one every 3 semitones from A0; when the iPad plays everything, questions
/// and keys go through one sampler with Piano.sf2, so that they sound the same.
/// What it plays and when is decided in PlayerRun.swift; here are the sounds of the iPad.
@MainActor
final class Player: PlayerRun {
    private var engine = AVAudioEngine()
    private var node = AVAudioPlayerNode()
    private var piano = AVAudioUnitSampler()
    /// The singer (tools/make-voice.py).
    private var singer = AVAudioUnitSampler()
    /// The metronome: beats on one node, subdivisions on the other, each with its own volume.
    private var clicker = AVAudioPlayerNode()
    private var subClicker = AVAudioPlayerNode()
    private var pianoLoaded = false
    private var singerLoaded = false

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
        (engine, node, piano, singer, clicker, subClicker, pianoLoaded, singerLoaded) = (.init(), .init(), .init(), .init(), .init(), .init(), false, false)
        connect()
    }

    private func connect() {
        engine.attach(node)
        engine.attach(piano)
        engine.attach(singer)
        engine.attach(clicker)
        engine.attach(subClicker)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        engine.connect(piano, to: engine.mainMixerNode, format: nil)
        engine.connect(singer, to: engine.mainMixerNode, format: nil)
        engine.connect(clicker, to: engine.mainMixerNode, format: format)
        engine.connect(subClicker, to: engine.mainMixerNode, format: format)
    }

    override func loadPiano() throws {
        guard !pianoLoaded else { return }
        let start = Date()
        try piano.loadSoundBankInstrument(at: Bundle.main.url(forResource: "Piano", withExtension: "sf2")!, program: 0,
                                          bankMSB: UInt8(kAUSampler_DefaultMelodicBankMSB), bankLSB: 0)
        pianoLoaded = true
        log.notice("piano loaded in \(Date().timeIntervalSince(start)) s")
    }

    override func loadSinger() throws {
        guard !singerLoaded else { return }
        try singer.loadSoundBankInstrument(at: Bundle.main.url(forResource: "Voice", withExtension: "sf2")!, program: 0,
                                           bankMSB: UInt8(kAUSampler_DefaultMelodicBankMSB), bankLSB: 0)
        singerLoaded = true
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
    override func resetPiano() { piano.reset() }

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
    /// Plays a note or a pedal on the sampler, or on the singer's. Audio units take MIDI on any thread.
    override var strike: @Sendable (_ status: UInt8, _ first: UInt8, _ second: UInt8, _ isSung: Bool) -> Void {
        nonisolated(unsafe) let unit = piano.audioUnit, voice = singer.audioUnit
        return { status, first, second, isSung in MusicDeviceMIDIEvent(isSung ? voice : unit, UInt32(status), UInt32(first), UInt32(second), 0) }
    }

    override func startEngine() throws {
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
}
