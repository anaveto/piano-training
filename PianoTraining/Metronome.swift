import Foundation

/// The sound of the metronome. The mechanical click is the one that the app had; the others are made by tools/make-metronomes.py, after the
/// two metronomes of metronomes.wav. Each has a beat click and a subdivision click of the same voice, slightly higher and shorter.
enum MetronomeSound: String, CaseIterable, Sendable {
    case kdm3 = "Korg KDM-3"
    case pianoMarvel = "Piano Marvel"
    case mechanical = "Mechanical"
    case woodblock = "Woodblock"
    case beep = "Beep"

    static let `default` = MetronomeSound.kdm3
    static let defaultsKey = "clickSound"

    /// The sound kept from another launch; the default where it is missing or unknown.
    static func stored(_ raw: String?) -> MetronomeSound {
        raw.flatMap(MetronomeSound.init(rawValue:)) ?? .default
    }

    static func load(from defaults: UserDefaults = .standard) -> MetronomeSound {
        stored(defaults.string(forKey: defaultsKey))
    }

    /// Whether the piano plays the clicks when that switch was never saved: yes. The chosen sound plays there too, as its drum voice.
    static func pianoClicks(stored: Bool?) -> Bool {
        stored ?? true
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(rawValue, forKey: Self.defaultsKey)
    }

    /// The files of the beat click and of the subdivision click, without extension.
    var resourceNames: (beat: String, subdivision: String) {
        switch self {
        case .kdm3: return ("KDM3Beat", "KDM3Sub")
        case .pianoMarvel: return ("MarvelBeat", "MarvelSub")
        case .mechanical: return ("Tick", "Between")
        case .woodblock: return ("WoodBeat", "WoodSub")
        case .beep: return ("BeepBeat", "BeepSub")
        }
    }

    /// The two clicks that a copy may keep in place of the mechanical pair (README.md, "Credits and licenses").
    static let privateClicks = (beat: "ClickOnBeat", subdivision: "ClickBetween")

    /// The files this sound plays. A copy with the private pair uses them for the mechanical sound alone.
    func files(privateClicks there: Bool) -> (beat: String, subdivision: String) {
        return self == .mechanical && there ? Self.privateClicks : resourceNames
    }

    /// The two GM2 percussion notes of the piano's Standard Drum Set on MIDI channel 10 for this sound: the beat click and the higher, shorter
    /// subdivision click. Note numbers follow the drum map: the low wood block is 77 and the high 76, the low agogo 68 and the high 67. The device
    /// log shows 31, 33, 34, 37 and 42 sent to the CA701; the other notes follow the CA-series Standard Set map (CN43/CA97 manual).
    var pianoNotes: (beat: UInt8, subdivision: UInt8) {
        switch self {
        case .kdm3: return (33, 32)
        case .pianoMarvel: return (54, 42)
        case .mechanical: return (37, 31)
        case .woodblock: return (77, 76)
        case .beep: return (68, 67)
        }
    }
}

/// How a click of the metronome stands beside the others of its bar.
enum MetronomeClick: Int, CaseIterable, Sendable {
    /// The first beat of a bar.
    case accent = 0
    /// The other beats of the bar.
    case beat = 1
    /// A tick between two beats: two to a beat, three, four, six, seven.
    case subdivision = 2

    init(strong: Bool, between: Bool) {
        guard !between else { self = .subdivision; return }
        self = strong ? .accent : .beat
    }

    /// The share of the metronome's level: the beats after the first of a bar are `weak` of the first; the subdivisions are `between` of those.
    func share(weak: Float, between: Float) -> Float {
        switch self {
        case .accent: 1
        case .beat: weak
        case .subdivision: weak * between
        }
    }
}

/// The loudness of the metronome, from 5 to 100 %. A square law keeps quiet settings quiet, and the ceiling leaves headroom so that the loudest
/// click cannot reach full scale. The same curve drives the clicks of the iPad and the velocity of the piano's drum clicks.
enum MetronomeGain {
    static let levels = 5...100
    /// Peak amplitude of the loudest click (a file is normalised to 0.9) at 100 %, leaving 10 dB of headroom under full scale.
    static let fullScale: Float = 0.35
    /// Velocity of the piano's drum sound at 100 %, its loudness going by the square of it, as the click goes by the square of the setting.
    static let fullForce: Float = 75

    static func clamp(_ level: Int) -> Int {
        min(levels.upperBound, max(levels.lowerBound, level))
    }

    /// The level as a gain in 0..1: 5 % is 0.0025, 50 % is 0.25, 100 % is 1.
    static func amount(_ level: Int) -> Float {
        let share = Float(clamp(level)) / 100
        return share * share
    }

    static func playerVolume(_ level: Int) -> Float {
        fullScale * amount(level)
    }

    /// The velocity of a piano drum click for its share and setting; never above `fullForce`, never below 1.
    static func keyboardForce(share: Float, level: Int) -> UInt8 {
        let amount = Float(clamp(level)) / 100
        return UInt8(min(127, max(1, (fullForce * share.squareRoot() * amount).rounded())))
    }
}
