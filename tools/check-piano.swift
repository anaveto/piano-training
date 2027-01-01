// Checks of Piano.sf2 on the Mac, computed without any sound output: load time, pitch, loudness by velocity,
// release, pedal, and a chord's peak.
//   tools/session/build.sh OUT tools/check-piano.swift
//   check-piano PIANO_SF2
import AVFoundation

let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
let engine = AVAudioEngine(), piano = AVAudioUnitSampler()
engine.attach(piano)
engine.connect(piano, to: engine.mainMixerNode, format: nil)
try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4096)
let begin = Date()
reading(CommandLine.arguments[1]) { try piano.loadSoundBankInstrument(at: CommandLine.file(1), program: 0,
                                  bankMSB: UInt8(kAUSampler_DefaultMelodicBankMSB), bankLSB: 0) }
print(String(format: "loaded in %.0f ms", Date().timeIntervalSince(begin) * 1000))
try engine.start()

func event(_ status: UInt32, _ first: Int, _ second: Int) { MusicDeviceMIDIEvent(piano.audioUnit, status, UInt32(first), UInt32(second), 0) }
func render(_ seconds: Double) -> [Float] {
    var out: [Float] = []
    let buffer = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 512)!
    while out.count < Int(seconds * 44100) {
        _ = try! engine.renderOffline(512, to: buffer)
        out += UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength))
    }
    return out
}
func peak(_ x: ArraySlice<Float>) -> Double { 20 * log10(Double(x.map(abs).max() ?? 0) + 1e-9) }
/// Strongest frequency near `hertz`, in cents from it.
func cents(_ x: [Float], _ hertz: Double) -> Double {
    var best = (0.0, 0.0)
    for c in stride(from: -80.0, through: 80, by: 2) {
        let w = 2 * Double.pi * hertz * pow(2, c / 1200) / 44100
        var re = 0.0, im = 0.0
        for (i, v) in x.enumerated() { let h = Double(v) * (1 - cos(2 * .pi * Double(i) / Double(x.count))); re += h * cos(w * Double(i)); im += h * sin(w * Double(i)) }
        if re * re + im * im > best.0 { best = (re * re + im * im, c) }
    }
    return best.1
}

for note in [40, 60, 61, 62, 63, 71, 84, 96, 109, 120, 127] {
    event(0x90, note, 80)
    let x = render(0.7)
    event(0x80, note, 0); _ = render(1)
    let first = x.firstIndex { abs($0) > 0.005 } ?? -1
    print(String(format: "note %d: peak %.1f dB, first sound at %.1f ms, pitch %+.0f cents", note, peak(x[...]), Double(first) / 44.1,
                 cents(Array(x[4410...]), 440 * pow(2, Double(note - 69) / 12))))
}
for velocity in [10, 25, 40, 55, 56, 70, 80, 95, 96, 110, 127] {
    event(0x90, 60, velocity); let x = render(0.5); event(0x80, 60, 0); _ = render(1)
    print(String(format: "velocity %d: peak %.1f dB", velocity, peak(x[...])))
}
event(0x90, 60, 80); _ = render(0.5); event(0x80, 60, 0)
let released = render(1); print(String(format: "release: %.0f dB at once, %.0f dB after 0.3 s", peak(released[0..<2000]), peak(released[13230..<15000])))
event(0xB0, 64, 127); event(0x90, 60, 80); _ = render(0.3); event(0x80, 60, 0); let held = render(1)
event(0xB0, 64, 0); let after = render(1)
print(String(format: "pedal down, key up: %.0f dB after 0.9 s; pedal up: %.0f dB after 0.9 s", peak(held[40000...]), peak(after[40000...])))
for n in [36, 48, 52, 55, 60, 64, 67, 72] { event(0x90, n, 100) }
print(String(format: "8 keys at velocity 100: peak %.1f dB", peak(render(1)[...])))
