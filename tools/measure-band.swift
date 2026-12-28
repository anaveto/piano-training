// measure-band.swift: how much later than the iPad's piano each of its other sounds is heard after the stroke, and how much louder or softer it is: the numbers
// of `measured` in Player.swift. The same samplers play into the memory; nothing is heard on the Mac.
//   xcrun swiftc -O tools/measure-band.swift -o OUT; OUT PianoTraining
import AVFoundation
let root = URL(fileURLWithPath: CommandLine.arguments[1]), band = root.appending(path: "Band.sf2")
/// A phrase as (second, key, velocity, length).
typealias Phrase = [(at: Double, key: UInt8, velocity: UInt8, length: Double)]
func line(_ keys: [Int], _ velocity: UInt8, _ beat: Double, held: Double = 0.95) -> Phrase { keys.enumerated().map { (0.1 + Double($0) * beat, UInt8($1), velocity, beat * held) } }
func sound(_ file: URL, _ program: UInt8, _ phrase: Phrase, gain: Float = 0) throws -> [Float] {
    let engine = AVAudioEngine(), sampler = AVAudioUnitSampler(), format = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 1)!
    try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 256)
    engine.attach(sampler); engine.connect(sampler, to: engine.mainMixerNode, format: nil)
    try sampler.loadSoundBankInstrument(at: file, program: program, bankMSB: UInt8(kAUSampler_DefaultMelodicBankMSB), bankLSB: 0)
    sampler.overallGain = gain
    try engine.start()
    var events = phrase.flatMap { [($0.at, $0.key, $0.velocity), ($0.at + $0.length, $0.key, UInt8(0))] }.sorted { ($0.0, $0.2) < ($1.0, $1.2) }[...], out: [Float] = []
    let end = phrase.map { $0.at + $0.length }.max()! + 0.3, buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 256)!
    while Double(engine.manualRenderingSampleTime) / 48000 < end {
        while let next = events.first, next.0 <= Double(engine.manualRenderingSampleTime) / 48000 { if next.2 > 0 { sampler.startNote(next.1, withVelocity: next.2, onChannel: 0) } else { sampler.stopNote(next.1, onChannel: 0) }; events.removeFirst() }
        guard try engine.renderOffline(256, to: buffer) == .success else { fatalError("not rendered") }
        out += UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength))
    }
    return out
}
/// Loudness by ITU-R BS.1770-4: K-weighted at 48 kHz, blocks of 400 ms, gated.
func loudness(_ x: [Float]) -> (lufs: Double, peak: Double) {
    func filtered(_ x: [Double], _ b: [Double], _ a: [Double]) -> [Double] { var (p, q, r, s) = (0.0, 0.0, 0.0, 0.0); return x.map { let y = b[0] * $0 + b[1] * p + b[2] * q - a[0] * r - a[1] * s; (q, p, s, r) = (p, $0, r, y); return y } }
    let y = filtered(filtered(x.map(Double.init), [1.53512485958697, -2.69169618940638, 1.19839281085285], [-1.69065929318241, 0.73248077421585]), [1, -2, 1], [-1.99004745483398, 0.99007225036621])
    let blocks = stride(from: 0, to: max(1, y.count - 19200), by: 4800).map { from in y[from..<min(y.count, from + 19200)].reduce(0) { $0 + $1 * $1 } / 19200 }
    func mean(_ all: [Double]) -> Double { all.isEmpty ? 1e-12 : all.reduce(0, +) / Double(all.count) }
    func level(_ power: Double) -> Double { -0.691 + 10 * log10(power + 1e-12) }
    let first = blocks.filter { level($0) > -70 }, gate = level(mean(first)) - 10
    return (level(mean(first.filter { level($0) > gate })), 20 * log10(Double(x.map(abs).max() ?? 0) + 1e-9))
}
/// Milliseconds from the stroke until the sound is within 6 dB of its loudest 50 ms in the first half second: the middle one of all keys, and the longest.
func late(_ file: URL, _ program: UInt8, _ keys: [Int]) throws -> (middle: Int, longest: Int) {
    let all = try Set(keys).map { key in
        let x = try sound(file, program, [(0.1, UInt8(key), 80, 0.6)]), w = 240
        let power = stride(from: 4800, to: min(x.count, 28800) - w, by: w).map { from in x[from..<from + w].reduce(0) { $0 + Double($1 * $1) } / Double(w) }
        let loudest = power.indices.dropLast(9).map { power[$0..<$0 + 10].reduce(0, +) / 10 }.max() ?? 0
        return (power.firstIndex { $0 > loudest / 4 } ?? 0) * 5
    }.sorted()
    return (all[all.count / 2], all.last!)
}
let piano = root.appending(path: "Piano.sf2"), voice = root.appending(path: "Voice.sf2")
let tune = [67, 69, 71, 72, 74, 72, 71, 69, 67, 64, 67, 72, 76, 74, 72, 67], low = [48, 50, 52, 55, 57, 55, 52, 48, 50, 53, 57, 60, 59, 55, 50, 48], bass = [36, 43, 36, 43, 41, 36, 43, 38, 40, 33, 38, 43, 36, 31, 36, 43]
/// Each beside the piano with the same notes; the flute lies a fourth higher.
for (name, file, program, keys, own) in [("singer", voice, UInt8(0), tune, tune), ("violin", band, 40, tune, tune), ("cello", band, 42, low, low), ("flute", band, 73, tune, tune.map { $0 + 5 }), ("bass", band, 32, bass, bass)] {
    let own49 = line(own, 49, 0.5), first = loudness(try sound(piano, 0, line(keys, 49, 0.5))).lufs, second = loudness(try sound(file, program, own49)).lufs
    let gain = Float(((first - second) * 10).rounded() / 10), level = loudness(try sound(file, program, own49, gain: gain)), hard = loudness(try sound(file, program, line(own, 110, 0.5), gain: gain)).peak
    let after = try late(file, program, own), before = try late(piano, 0, keys)
    print(name, String(format: "gain %+.1f dB (piano %.1f, its own %.1f, with the gain %.1f LUFS; highest at 110: %.1f dB)", gain, first, second, level.lufs, hard), "later than the piano by \(after.middle - before.middle) ms, at most \(after.longest - before.longest) ms")
}
