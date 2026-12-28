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
    /// The singer (tools/make-voice.py).
    @ObservationIgnored private var singer = AVAudioUnitSampler()
    /// The drums of a style (tools/make-drums.py).
    @ObservationIgnored private var drummer = AVAudioUnitSampler()
    /// Who plays a note.
    private enum Part: CaseIterable { case piano, singer, drums }
    /// The metronome.
    @ObservationIgnored private var clicker = AVAudioPlayerNode()
    @ObservationIgnored private var clicks = false
    @ObservationIgnored private var pianoLoaded = false
    @ObservationIgnored private var singerLoaded = false
    @ObservationIgnored private var drummerLoaded = false
    /// How loud the clicks are: the first of a bar, the others, those between.
    @ObservationIgnored private var forces: [UInt8] = [100, 80, 40]
    @ObservationIgnored private var playsKeys = false
    /// The last question on the sampler.
    @ObservationIgnored private var striking: Task<Void, Never>?
    /// The last question sent to the keyboard, and when it ends.
    @ObservationIgnored private var sent: (notes: [Int], sung: [Int], end: Date) = ([], [], .distantPast)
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
    /// How long before a note sounds it has to go out where one plays along that nobody can foresee: a slice of the music, and what headphones need.
    var ahead: Double { 0.07 + (onKeyboard ? 0 : AVAudioSession.sharedInstance().outputLatency) }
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
                (self.engine, self.node, self.piano, self.singer, self.drummer, self.clicker, self.pianoLoaded, self.singerLoaded, self.drummerLoaded) = (.init(), .init(), .init(), .init(), .init(), .init(), false, false, false)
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
        engine.attach(singer)
        engine.attach(drummer)
        engine.attach(clicker)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        engine.connect(piano, to: engine.mainMixerNode, format: nil)
        engine.connect(singer, to: engine.mainMixerNode, format: nil)
        engine.connect(drummer, to: engine.mainMixerNode, format: nil)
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

    private func loadSinger() throws {
        guard !singerLoaded else { return }
        try singer.loadSoundBankInstrument(at: Bundle.main.url(forResource: "Voice", withExtension: "sf2")!, program: 0,
                                           bankMSB: UInt8(kAUSampler_DefaultMelodicBankMSB), bankLSB: 0)
        singerLoaded = true
    }

    private func loadDrummer() throws {
        guard !drummerLoaded else { return }
        try drummer.loadSoundBankInstrument(at: Bundle.main.url(forResource: "Drums", withExtension: "sf2")!, program: 0,
                                            bankMSB: UInt8(kAUSampler_DefaultMelodicBankMSB), bankLSB: 0)
        drummerLoaded = true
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
        @Sendable func key(_ status: UInt8, _ first: UInt8, _ second: UInt8) { strike(status, first, second, .piano) }
        midi.listener.withLock { $0 = on ? key : nil }
        midi.silent = on
        if !on {
            stop()
            piano.reset()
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
        // The same key again needs a moment between; the singer's is another one, and so is that of the drums.
        var next: [Int: Double] = [:]
        let notes = notes.sorted { $0.on > $1.on }.map { note in
            let own = note.isSung ? -note.key : note.isDrum ? 1000 + note.key : note.key
            defer { next[own] = note.on }
            return Sheet.Sounding(key: note.key, on: note.on, off: max(note.on + 0.03, min(note.off, (next[own] ?? .infinity) - 0.04)), velocity: note.velocity, isSung: note.isSung, isDrum: note.isDrum)
        }
        func force(_ note: Sheet.Sounding) -> UInt8 { note.velocity.map { UInt8(min(127, max(1, $0))) } ?? strength }
        // The singer sounds from the piano if that has a voice to spare, else from the iPad.
        // So do the drums from its drum sounds, on the channel of the metronome.
        let drumsThere = clicksOnKeyboard && midi.kawai.state == .signedIn
        func isThere(_ note: Sheet.Sounding) -> Bool { onKeyboard && (note.isSung ? midi.kawai.sings : note.isDrum ? drumsThere : true) }
        let there = notes.filter(isThere), here = notes.filter { !isThere($0) }
        if onKeyboard {
            for note in there.reversed() {
                let channel: UInt8? = note.isSung ? 1 : note.isDrum ? 9 : nil
                midi.send([0x90, UInt8(note.key), force(note)], after: begin + note.on, channel: channel)
                midi.send([0x80, UInt8(note.key), 64], after: begin + note.off, channel: channel)
            }
            sent = ((follows ? sent.notes : []) + there.filter { !$0.isSung && !$0.isDrum }.map(\.key), (follows ? sent.sung : []) + there.filter(\.isSung).map(\.key), Date() + begin + last)
        }
        let isSung = here.contains(where: \.isSung)
        if !follows, notes.contains(where: \.isSung) { log.notice("the singer sounds from \(isSung ? "the iPad" : "the piano", privacy: .public)") }
        guard !here.isEmpty else { return now + begin }
        #if !targetEnvironment(simulator)
        if here.contains(where: { !$0.isSung && !$0.isDrum }) { try loadPiano() }
        if isSung { try loadSinger() }
        if here.contains(where: \.isDrum) { try loadDrummer() }
        try startEngine()
        #endif
        let earlier = onKeyboard ? AVAudioSession.sharedInstance().outputLatency : 0
        var events: [(time: Double, status: UInt8, key: UInt8, force: UInt8, part: Part)] = []
        for note in here {
            let part = note.isSung ? Part.singer : note.isDrum ? .drums : .piano
            events += [(note.on - earlier, 0x90, UInt8(note.key), force(note), part), (note.off - earlier, 0x80, UInt8(note.key), 0, part)]
        }
        events.sort { ($0.time, $0.status) < ($1.time, $1.status) }
        let strike = strike, before = striking, start = ContinuousClock.now, all = events
        striking = Task.detached(priority: .high) {
            if !follows { await before?.value }
            await withTaskCancellationHandler {
                defer { for part in Part.allCases { Set(all.filter { $0.part == part }.map(\.key)).forEach { strike(0x80, $0, 0, part) } } }
                for event in all {
                    guard (try? await Task.sleep(until: start + .seconds(begin + event.time), tolerance: .zero)) != nil else { return }
                    strike(event.status, event.key, event.force, event.part)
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
    /// `sings`: a singer comes too.
    func startClicks(_ settings: Settings, sings: Bool = false) {
        let level = Float(settings.clickLevel) / 100, weak = Float(settings.weakBeat) / 100, between = Float(settings.betweenBeat) / 100
        clicks = true
        loadTicks([1, weak, weak * between])
        forces = [level, level * weak, level * weak * between].map { UInt8(min(127, max(1, 100 * $0.squareRoot()))) }
        if onKeyboard, clicksOnKeyboard || sings { midi.kawai.begin(voice: sings) }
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

    /// Plays a note or a pedal on the sampler, or on the singer's or the drums'. Audio units take MIDI on any thread.
    private var strike: @Sendable (_ status: UInt8, _ first: UInt8, _ second: UInt8, _ part: Part) -> Void {
        nonisolated(unsafe) let unit = piano.audioUnit, voice = singer.audioUnit, drums = drummer.audioUnit
        return { status, first, second, part in MusicDeviceMIDIEvent(part == .singer ? voice : part == .drums ? drums : unit, UInt32(status), UInt32(first), UInt32(second), 0) }
    }

    private func endSent() {
        guard sent.end > Date() else { return }
        midi.cancel()
        Set(sent.notes).forEach { midi.send([0x80, UInt8($0), 64]) }
        Set(sent.sung).forEach { midi.send([0x80, UInt8($0), 64], channel: 1) }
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
