import AVFoundation
import os

/// The sound of the iPad in the place of AVAudioEngine: what the player hears of it is written down, with the time at which it is heard.
/// As on the iPad, nothing sounds while the engine is off, from a piano that is not loaded, or after the sound service began again and nothing was made anew.
@MainActor final class Speaker: PlayerRun {
    /// A click: the file that it plays, and how loud beside a full one.
    struct Tick: Equatable { let at: Double, sound: String, loudness: Double }
    /// A key of the piano, or a note of somebody else, goes down or up.
    struct Key: Equatable { let key: Int, down: Bool, at: Double; var force = 0, by = Sheet.Instrument.piano }
    /// How much later than the piano's each sound of the iPad is heard after its stroke: measured with tools/measure-band.swift.
    private static let slow: [Sheet.Instrument: Double] = [.singer: 0.07, .violin: 0.04, .cello: 0.075, .flute: 0.035, .bass: 0.005]

    private(set) var ticks: [Tick] = []
    /// By how much one was handed over after its time.
    private(set) var tooLate: [Double] = []
    /// The questions from the recordings.
    private(set) var recordings: [(at: Double, sound: [Float])] = []
    var keys: [Key] { state.withLock { $0.keys } }
    /// Those that are down, all but the piano's below zero.
    var held: Set<Int> { Set(state.withLock { $0.held }.map { $0.by == .piano ? $0.key : -$0.key }) }
    /// This iPad has the sounds of the bass and the strings (Band.sf2).
    var withBand = true
    /// Where the pedals stand, by their numbers.
    var pedals: [Int: Int] { state.withLock { $0.pedals } }
    var isOn: Bool { state.withLock { $0.isOn } }
    /// Headphones bring the sound so much later.
    var late: Double {
        get { state.withLock { $0.late } }
        set { state.withLock { $0.late = newValue } }
    }
    /// A question from the recordings goes on.
    var asks: Bool { recordingEnds > Clock.now }

    /// To four digits, as a test writes it.
    nonisolated static func round(_ value: Double) -> Double { (value * 10000).rounded() / 10000 }

    // MARK: What happens to the iPad

    /// The engine cannot start, as while someone calls.
    var isBusy = false
    /// The first time takes a while: 30 ms to load the piano or another sound, 80 ms until the engine is on.
    var isSlow = false
    private func passes(_ seconds: Double) { if isSlow { Clock.now += seconds } }
    /// A plug that goes in or out, or a call, stops it.
    func isStopped() { stopEngine() }
    /// The sound service ends and begins again.
    func isLost() {
        isStopped()
        (isMade, volumes) = (false, (1, 1))
        state.withLock { $0.loaded = [] }
    }

    // MARK: Pieces and questions, which are played beside the page

    /// So far they are played; what comes later waits until it is let go or broken off. Without it all of it comes at once, each note with its own time.
    func plays(to time: Double) { state.withLock { $0.end = time } }
    /// Something comes from there: it is waited for, ten seconds at most.
    func wait(_ isSo: () -> Bool) async {
        let end = ContinuousClock.now + .seconds(10)
        while !isSo(), .now < end { await Task.yield() }
    }
    /// The last one goes on to its end, or has been broken off.
    func ends() async {
        let all = state.withLock { state in
            defer { (state.end, state.waiting) = (.infinity, [:]) }
            return state.waiting.values.map { $0 }
        }
        all.forEach { $0.resume() }
        await striking?.value
    }

    // MARK: What the app asks for

    private struct Held: Hashable { let key: Int, by: Sheet.Instrument }
    private struct State {
        var isOn = false, loaded: Set<Sheet.Instrument> = [], late = 0.0
        var keys: [Key] = [], held: Set<Held> = [], pedals: [Int: Int] = [:]
        /// How far each task has come.
        var times: [Int: Double] = [:], end = Double.infinity, waiting: [UUID: CheckedContinuation<Void, any Error>] = [:]
    }
    private let state = OSAllocatedUnfairLock(uncheckedState: State())
    private struct Busy: Error {}
    private var isMade = true, isTicking = false, volumes: (beat: Float, between: Float) = (1, 1)
    private var recordingEnds = 0.0

    override var latency: Double { late }
    override func startEngine() throws {
        guard !isOn else { return }
        if isBusy || !isMade { throw Busy() }
        passes(0.08)
        state.withLock { $0.isOn = true }
    }
    override func stopEngine() {
        stopTicks()
        stopRecording()
        state.withLock { $0.isOn = false }
    }
    override func renew() { isMade = true }
    override var hasBand: Bool { withBand }
    override func load(_ instrument: Sheet.Instrument) throws {
        guard isMade, !state.withLock({ $0.loaded.contains(instrument) }) else { return }
        passes(0.03)
        state.withLock { _ = $0.loaded.insert(instrument) }
    }
    override func resetPiano() { state.withLock { ($0.held, $0.pedals) = ([], [:]) } }

    override var strike: @Sendable (_ status: UInt8, _ first: UInt8, _ second: UInt8, _ by: Sheet.Instrument) -> Void {
        { [state] status, first, second, by in
            let task = withUnsafeCurrentTask { $0?.hashValue }
            state.withLock { state in
                let at = Self.round((task.flatMap { state.times[$0] } ?? Clock.now) + state.late + (Self.slow[by] ?? 0)), key = Int(first)
                guard state.loaded.contains(by) else { return }
                switch status {
                case 0xB0: state.pedals[key] = Int(second)
                case 0x90 where second > 0:
                    guard state.isOn else { return }
                    state.keys.append(Key(key: key, down: true, at: at, force: Int(second), by: by))
                    state.held.insert(Held(key: key, by: by))
                // One that is up already does not go up. Also where the engine is off: else it would sound again with the engine.
                default: if state.held.remove(Held(key: key, by: by)) != nil { state.keys.append(Key(key: key, down: false, at: at, by: by)) }
                }
            }
        }
    }

    override var until: @Sendable (_ time: Double) async throws -> Void {
        { [state] time in
            let task = withUnsafeCurrentTask { $0?.hashValue } ?? 0, id = UUID()
            do {
                try await withTaskCancellationHandler {
                    try await withCheckedThrowingContinuation { (go: CheckedContinuation<Void, any Error>) in
                        let isCancelled = Task.isCancelled
                        let waits = state.withLock { state in
                            guard !isCancelled, time > state.end else { return false }
                            state.waiting[id] = go
                            return true
                        }
                        if !waits { if isCancelled { go.resume(throwing: CancellationError()) } else { go.resume() } }
                    }
                } onCancel: { state.withLock { $0.waiting.removeValue(forKey: id) }?.resume(throwing: CancellationError()) }
                state.withLock { $0.times[task] = time }
            } catch {
                state.withLock { $0.times[task] = Clock.now }
                throw error
            }
        }
    }

    /// One after the other, where the one before is not stopped.
    override func sound(_ recording: AVAudioPCMBuffer) {
        guard isOn else { return }
        let at = max(Clock.now, recordingEnds)
        recordings.append((Self.round(at), Self.samples(recording)))
        recordingEnds = at + Double(recording.frameLength) / recording.format.sampleRate
    }
    override func stopRecording() { recordingEnds = 0 }

    override func setVolumes(beat: Float, between: Float) { volumes = (beat, between) }
    override func startTicks() { isTicking = isOn }
    /// Those that were handed over and have not sounded yet do not come.
    override func stopTicks() {
        isTicking = false
        ticks.removeAll { $0.at > Clock.now + late }
    }
    /// What comes too late sounds at once.
    override func tick(_ sound: AVAudioPCMBuffer, isBetween: Bool, at time: Double) {
        guard isTicking else { return }
        if Clock.now - time > 0.0001 { tooLate.append(Clock.now - time) }
        let (name, share) = Self.file(sound)
        ticks.append(Tick(at: Self.round(max(time, Clock.now) + late), sound: name, loudness: Self.round(Double(share * (isBetween ? volumes.between : volumes.beat)))))
    }

    // MARK: Which file it is

    static func samples(_ sound: AVAudioPCMBuffer) -> [Float] { Array(UnsafeBufferPointer(start: sound.floatChannelData![0], count: Int(sound.frameLength))) }

    private static let files: [(name: String, samples: [Float])] = MetronomeSound.allCases.flatMap { [$0.resourceNames.beat, $0.resourceNames.subdivision] }.map { name in
        let file = try! AVAudioFile(forReading: Bundle.main.url(forResource: name, withExtension: "wav")!)
        let sound = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
        try! file.read(into: sound)
        return (name, samples(sound))
    }
    private static var known: [(sound: AVAudioPCMBuffer, name: String, share: Float)] = []

    /// The file that the app has made softer by a share of it, and that share.
    private static func file(_ sound: AVAudioPCMBuffer) -> (String, Float) {
        if let own = known.first(where: { $0.sound === sound }) { return (own.name, own.share) }
        let own = samples(sound), top = own.indices.max { abs(own[$0]) < abs(own[$1]) } ?? 0
        var found = ("no sound", Float(0))
        for (name, file) in files where file.count == own.count && !own.isEmpty && own[top] != 0 && file[top] != 0 {
            let share = own[top] / file[top]
            if zip(own, file).allSatisfy({ abs($0 - share * $1) < 0.0001 }) { found = (name, share) }
        }
        known.append((sound, found.0, found.1))
        return found
    }
}
