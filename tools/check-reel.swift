// Whether the notes heard beside a video come to its own seconds: after an advertisement, a wait for the internet and a jump back.
//   swiftc -parse-as-library PianoTraining/Reel.swift STROKE.swift tools/check-reel.swift     STROKE.swift: the line "struct Stroke" of Alike.swift
import Foundation

/// The second of the video at a second of the recording, or nothing while it stands.
func shown(_ heard: Double) -> Double? {
    switch heard {
    case ..<14.2: nil                       // an advertisement
    case ..<60: heard - 14.2                // from its beginning
    case ..<63.4: nil                       // it waits for the internet
    case ..<100: heard - 14.2 - 3.4
    case ..<150: heard - 14.2 - 3.4 - 20    // moved back by 20 s
    default: nil                            // stopped
    }
}
@main struct Check {
    static func main() {
        var reel = Reel(), last = 0.0, random = SystemRandomNumberGenerator(), time = 0.0
        while time < 156 { if let now = shown(time) { last = now }; reel.mark(time, last + Double.random(in: -0.1...0.1, using: &random)); time += Double.random(in: 0.25...0.32, using: &random) }
        let strokes = stride(from: 0.5, to: 156, by: 0.13).map { Stroke(key: 60, on: $0, off: $0 + 0.1, velocity: 60) }
        let wanted = strokes.compactMap { shown($0.on) }.sorted(), got = reel.laid(strokes).map(\.on)
        let far = got.map { one in wanted.map { abs($0 - one) }.min()! }.max() ?? 9, lost = wanted.count { one in !got.contains { abs($0 - one) < 0.2 } }
        print("stretches", reel.stretches.map { String(format: "%.1f-%.1f %+.2f", $0.from, $0.to, $0.ahead) }, "notes", got.count, "of", wanted.count, "farthest off", String(format: "%.2f s", far), "lost", lost)
        // At each of the five edges up to half a second of what sounds beside the video may come in: a mark comes four times a second.
        guard reel.stretches.count == 3, got.count - wanted.count < 20, far < 1, lost == 0 else { print("WRONG"); exit(1) }
        print("right")
    }
}
