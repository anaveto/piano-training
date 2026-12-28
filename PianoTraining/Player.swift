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
    @ObservationIgnored private var piano = AVAudioUnitSampler()
    /// The metronome.
    @ObservationIgnored private var clicker = AVAudioPlayerNode()
    @ObservationIgnored private var clicks = false
    @ObservationIgnored private var pianoLoaded = false
    @ObservationIgnored private var playsKeys = false
    /// The last question on the sampler.
    @ObservationIgnored private var striking: Task<Void, Never>?
    /// The last question sent to the keyboard, and when it ends.
    @ObservationIgnored private var sent: (notes: [Int], end: Date) = ([], .distantPast)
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
                (self.engine, self.node, self.piano, self.clicker, self.pianoLoaded) = (.init(), .init(), .init(), .init(), false)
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
        engine.attach(piano)
        engine.attach(clicker)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        engine.connect(piano, to: engine.mainMixerNode, format: nil)
        engine.connect(clicker, to: engine.mainMixerNode, format: format)
    }

    private func loadPiano() throws {
        guard !pianoLoaded else { return }
        let start = Date()
        try piano.loadSoundBankInstrument(at: Bundle.main.url(forResource: "Piano", withExtension: "sf2")!, program: 0,
                                          bankMSB: UInt8(kAUSampler_DefaultMelodicBankMSB), bankLSB: 0)
        pianoLoaded = true
        log.notice("piano loaded in \(Date().timeIntervalSince(start)) s")
    }

    /// While on, the iPad plays the keys and pedals, and the keyboard's own sound is off.
    func playKeys(_ on: Bool) {
        guard on != playsKeys else { return }
        do {
            if on {
                try loadPiano()
                try startEngine()
            }
        } catch {
            log.error("sound failed: \(error, privacy: .public)")
            return
        }
        playsKeys = on
        let strike = strike
        midi.listener.withLock { $0 = on ? strike : nil }
        midi.silent = on
        if !on {
            stop()
            piano.reset()
        }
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
            sent = (notes, Date() + times(moments.count, duration: duration, spacing: spacing).end)
            return
        }
        if playsKeys {
            try startEngine()
            let strike = strike, velocity = strength, before = striking, start = ContinuousClock.now
            before?.cancel()
            striking = Task.detached(priority: .high) {
                await before?.value
                defer { Set(notes).forEach { strike(0x80, UInt8($0), 0) } }
                for (index, moment) in moments.enumerated() {
                    let from = start + .seconds(Double(index) * (duration + spacing))
                    guard (try? await Task.sleep(until: from, tolerance: .zero)) != nil else { return }
                    moment.forEach { strike(0x90, UInt8($0), velocity) }
                    guard (try? await Task.sleep(until: from + .seconds(duration), tolerance: .zero)) != nil else { return }
                    moment.forEach { strike(0x80, UInt8($0), 0) }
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
        guard let last = notes.map(\.off).max() else { return 0 }
        let now = AVAudioTime.seconds(forHostTime: mach_absolute_time()), late = onKeyboard ? 0 : AVAudioSession.sharedInstance().outputLatency
        let begin = time.map { max(0.02, $0 - now - late) } ?? 0.15
        // The same key again needs a moment between.
        var next: [Int: Double] = [:]
        let notes = notes.sorted { $0.on > $1.on }.map { note in
            defer { next[note.key] = note.on }
            return Sheet.Sounding(key: note.key, on: note.on, off: max(note.on + 0.03, min(note.off, (next[note.key] ?? .infinity) - 0.04)), velocity: note.velocity)
        }
        func force(_ note: Sheet.Sounding) -> UInt8 { note.velocity.map { UInt8(min(127, max(1, $0))) } ?? strength }
        if onKeyboard {
            for note in notes.reversed() {
                midi.send([0x90, UInt8(note.key), force(note)], after: begin + note.on)
                midi.send([0x80, UInt8(note.key), 64], after: begin + note.off)
            }
            sent = ((follows ? sent.notes : []) + notes.map(\.key), Date() + begin + last)
            return now + begin
        }
        #if !targetEnvironment(simulator)
        try loadPiano()
        try startEngine()
        #endif
        var events: [(time: Double, status: UInt8, key: UInt8, force: UInt8)] = []
        for note in notes { events += [(note.on, 0x90, UInt8(note.key), force(note)), (note.off, 0x80, UInt8(note.key), 0)] }
        events.sort { ($0.time, $0.status) < ($1.time, $1.status) }
        let strike = strike, before = striking, start = ContinuousClock.now, all = events
        striking = Task.detached(priority: .high) {
            if !follows { await before?.value }
            await withTaskCancellationHandler {
                defer { Set(all.map(\.key)).forEach { strike(0x80, $0, 0) } }
                for event in all {
                    guard (try? await Task.sleep(until: start + .seconds(begin + event.time), tolerance: .zero)) != nil else { return }
                    strike(event.status, event.key, event.force)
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
    func startClicks(_ level: Float, weak: Float, between: Float) {
        clicks = true
        loadTicks([1, weak, weak * between])
        clicker.volume = level
        do {
            try startEngine()
            playClicker()
        } catch {
            log.error("sound failed: \(error, privacy: .public)")
        }
    }

    /// Sounds one beat at a time of the host clock, tick and tock in turn, or what is `between` two beats, by a sound of its own. Always
    /// from the iPad: the keyboard has no such sound. Headphones play late, Bluetooth ones by 0.1 to 0.2 s: the beat goes out that much earlier.
    func click(at time: Double, strong: Bool, between: Bool = false) {
        log.debug("click at \(time) \(between ? "between" : "strong=\(strong)", privacy: .public)")
        if !between { beat += 1 }
        #if !targetEnvironment(simulator)
        let start = time - AVAudioSession.sharedInstance().outputLatency
        clicker.scheduleBuffer(ticks[between ? 2 : beat % 2][strong ? 0 : 1], at: AVAudioTime(hostTime: AVAudioTime.hostTime(forSeconds: start)))
        #endif
    }

    func stopClicks() {
        clicks = false
        clicker.stop()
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

    /// Plays a note or a pedal on the sampler. Audio units take MIDI on any thread.
    private var strike: @Sendable (UInt8, UInt8, UInt8) -> Void {
        nonisolated(unsafe) let unit = piano.audioUnit
        return { status, first, second in MusicDeviceMIDIEvent(unit, UInt32(status), UInt32(first), UInt32(second), 0) }
    }

    private func endSent() {
        guard sent.end > Date() else { return }
        midi.cancel()
        Set(sent.notes).forEach { midi.send([0x80, UInt8($0), 64]) }
        sent = ([], .distantPast)
    }

    private func startEngine() throws {
        #if !targetEnvironment(simulator) // The simulator plays on the Mac's speakers.
        guard !engine.isRunning else { return }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback)
        try session.setPreferredIOBufferDuration(0.005)
        try session.setActive(true)
        try engine.start()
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
