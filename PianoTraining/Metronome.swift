import Foundation

/// A metronome sound on the iPad, one of the WAV pairs the app plays. The mechanical click is the one that the app had; the others are made by
/// tools/make-metronomes.py, after the two metronomes of metronomes.wav. Each has a beat click and a subdivision click of the same voice, slightly
/// higher and shorter. The saved `clickSound` of older versions still names one of these.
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

    /// The files this sound plays in a bundle: the private pair where a copy has both of them (README.md, "Credits and licenses").
    func files(in bundle: Foundation.Bundle = Bundle.main) -> (beat: String, subdivision: String) {
        files(privateClicks: [Self.privateClicks.beat, Self.privateClicks.subdivision].allSatisfy { bundle.url(forResource: $0, withExtension: "wav") != nil })
    }

    /// The two GM2 percussion notes on MIDI channel 10 that this sound meant when the piano played a chosen sound: the beat click and the higher,
    /// shorter subdivision click. Older saved choices still migrate with this pair (MetronomeSounds.legacy). Note numbers follow the drum map: the low
    /// wood block is 77 and the high 76, the low agogo 68 and the high 67. The device log shows 31, 33, 34, 37 and 42 sent to the CA701; the other
    /// notes follow the CA-series Standard Set map (CN43/CA97 manual).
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

/// One percussion sound of the piano's Standard Drum Set on MIDI channel 10, the GM2 drum map from High Q 27 to Open Surdo 87. These are the
/// piano's sounds that can be used for the metronome without its melodic key sounds. Names and notes follow Kawai's CA-series DRUM SOUND MAPPING
/// (Standard Set, CN43/CA97 manual) and the GM2 map; the CA701's MIDI manual lists the drum sets on channel 10 at bank 120/0 (Pop Set program 1).
struct PianoDrumSound: Hashable, Identifiable, Sendable {
    let note: UInt8
    let name: String

    var id: UInt8 { note }

    init(note: UInt8, name: String) { (self.note, self.name) = (note, name) }

    /// All sounds of the Standard Set, in note order.
    static let all: [PianoDrumSound] = [
        .init(note: 27, name: "High Q"), .init(note: 28, name: "Slap"), .init(note: 29, name: "Scratch Push"), .init(note: 30, name: "Scratch Pull"),
        .init(note: 31, name: "Sticks"), .init(note: 32, name: "Square Click"), .init(note: 33, name: "Metronome Click"), .init(note: 34, name: "Metronome Bell"),
        .init(note: 35, name: "Acoustic Bass Drum"), .init(note: 36, name: "Bass Drum 1"), .init(note: 37, name: "Side Stick"), .init(note: 38, name: "Acoustic Snare"),
        .init(note: 39, name: "Hand Clap"), .init(note: 40, name: "Electric Snare"), .init(note: 41, name: "Low Floor Tom"), .init(note: 42, name: "Closed Hi-hat"),
        .init(note: 43, name: "High Floor Tom"), .init(note: 44, name: "Pedal Hi-hat"), .init(note: 45, name: "Low Tom"), .init(note: 46, name: "Open Hi-hat"),
        .init(note: 47, name: "Low-Mid Tom"), .init(note: 48, name: "High-Mid Tom"), .init(note: 49, name: "Crash Cymbal 1"), .init(note: 50, name: "Hi Tom"),
        .init(note: 51, name: "Ride Cymbal 1"), .init(note: 52, name: "Chinese Cymbal"), .init(note: 53, name: "Ride Bell"), .init(note: 54, name: "Tambourine"),
        .init(note: 55, name: "Splash Cymbal"), .init(note: 56, name: "Cowbell"), .init(note: 57, name: "Crash Cymbal 2"), .init(note: 58, name: "Vibra-slap"),
        .init(note: 59, name: "Ride Cymbal 2"), .init(note: 60, name: "High Bongo"), .init(note: 61, name: "Low Bongo"), .init(note: 62, name: "Mute Hi Conga"),
        .init(note: 63, name: "Open Hi Conga"), .init(note: 64, name: "Low Conga"), .init(note: 65, name: "High Timbale"), .init(note: 66, name: "Low Timbale"),
        .init(note: 67, name: "High Agogo"), .init(note: 68, name: "Low Agogo"), .init(note: 69, name: "Cabasa"), .init(note: 70, name: "Maracas"),
        .init(note: 71, name: "Short Whistle"), .init(note: 72, name: "Long Whistle"), .init(note: 73, name: "Short Guiro"), .init(note: 74, name: "Long Guiro"),
        .init(note: 75, name: "Claves"), .init(note: 76, name: "Hi Wood Block"), .init(note: 77, name: "Low Wood Block"), .init(note: 78, name: "Mute Cuica"),
        .init(note: 79, name: "Open Cuica"), .init(note: 80, name: "Mute Triangle"), .init(note: 81, name: "Open Triangle"), .init(note: 82, name: "Shaker"),
        .init(note: 83, name: "Jingle Bell"), .init(note: 84, name: "Bell Tree"), .init(note: 85, name: "Castanets"), .init(note: 86, name: "Mute Surdo"),
        .init(note: 87, name: "Open Surdo"),
    ]

    /// The note as one of the sounds of the Standard Set; nil outside 27...87.
    init?(note: Int) {
        guard let own = Self.all.first(where: { Int($0.note) == note }) else { return nil }
        self = own
    }

    static let lowWoodBlock = PianoDrumSound(note: 77)!
    static let hiWoodBlock = PianoDrumSound(note: 76)!
    /// What a new choice begins with: the pair the Woodblock option used, 77 for a beat and 76 for a subdivision.
    static let defaultBeat = lowWoodBlock, defaultSubdivision = hiWoodBlock

    /// The list goes round: after the last sound comes the first, before the first the last.
    func shifted(by delta: Int) -> PianoDrumSound {
        guard let index = Self.all.firstIndex(of: self) else { return self }
        let count = Self.all.count
        return Self.all[((index + delta) % count + count) % count]
    }

    var next: PianoDrumSound { shifted(by: 1) }
    var previous: PianoDrumSound { shifted(by: -1) }
}

/// A list that a sound of the metronome is chosen from: the piano's drum sounds, or those of the iPad.
protocol ListedSound: Hashable, Sendable {
    static var list: [Self] { get }
    static var hiddenKey: String { get }
    var name: String { get }
    /// As it is saved among the hidden ones.
    var code: String { get }
}

extension PianoDrumSound: ListedSound {
    static var list: [PianoDrumSound] { all }
    static let hiddenKey = "hiddenKeyboardSounds"
    var code: String { String(note) }
}

extension MetronomeSound: ListedSound {
    static var list: [MetronomeSound] { allCases }
    static let hiddenKey = "hiddenIPadSounds"
    var name: String { rawValue }
    var code: String { rawValue }
}

/// The sounds of a list that are hidden from it, for the beat and the subdivision alike. One always stays.
struct HiddenSounds<Sound: ListedSound>: Equatable, Sendable {
    private(set) var hidden: Set<Sound> = []

    var shown: [Sound] { Sound.list.filter { !hidden.contains($0) } }
    /// In the order of the list.
    var away: [Sound] { Sound.list.filter(hidden.contains) }

    func canHide(_ sound: Sound) -> Bool { !hidden.contains(sound) && shown.count > 1 }

    mutating func hide(_ sound: Sound) { if canHide(sound) { hidden.insert(sound) } }
    mutating func show(_ sound: Sound) { hidden.remove(sound) }

    /// The next shown sound in a direction, or the next hidden one; the list goes round. Without another one it stays.
    func next(after sound: Sound, by delta: Int = 1, among isHidden: Bool = false) -> Sound {
        let list = Sound.list, count = list.count
        guard let index = list.firstIndex(of: sound) else { return shown[0] }
        return (1..<count).lazy.map { list[((index + delta.signum() * $0) % count + count) % count] }.first { hidden.contains($0) == isHidden } ?? sound
    }

    static func load(from defaults: UserDefaults = .standard) -> HiddenSounds {
        let codes = Set(defaults.stringArray(forKey: Sound.hiddenKey) ?? []), hidden = Set(Sound.list.filter { codes.contains($0.code) })
        return hidden.count < Sound.list.count ? HiddenSounds(hidden: hidden) : HiddenSounds()
    }

    func save(to defaults: UserDefaults = .standard) { defaults.set(away.map(\.code), forKey: Sound.hiddenKey) }
}

/// One sound for the beat and the subdivision, each at its own volume. The choice stands beside the pair, which is there again without it.
struct SameSound: Equatable, Sendable {
    var isOn: Bool, keyboard: PianoDrumSound, ipad: MetronomeSound

    static let key = "sameMetronomeSound", keyboardKey = "sameKeyboardSound", ipadKey = "sameIPadSound"

    /// Before the first time: the sounds of the beat.
    static func load(from defaults: UserDefaults = .standard) -> SameSound {
        let pair = MetronomeSounds.load(from: defaults)
        return SameSound(isOn: defaults.bool(forKey: key), keyboard: (defaults.object(forKey: keyboardKey) as? Int).flatMap { PianoDrumSound(note: $0) } ?? pair.keyboardBeat,
                         ipad: defaults.string(forKey: ipadKey).flatMap(MetronomeSound.init(rawValue:)) ?? pair.ipadBeat)
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(isOn, forKey: Self.key)
        defaults.set(Int(keyboard.note), forKey: Self.keyboardKey)
        defaults.set(ipad.rawValue, forKey: Self.ipadKey)
    }
}

/// The four metronome sound choices: beat and subdivision on the piano (channel-10 drum notes) and on the iPad (the app's WAV pairs).
struct MetronomeSounds: Equatable, Sendable {
    var keyboardBeat: PianoDrumSound
    var keyboardSubdivision: PianoDrumSound
    var ipadBeat: MetronomeSound
    var ipadSubdivision: MetronomeSound

    static let keyboardBeatKey = "keyboardBeatSound"
    static let keyboardSubdivisionKey = "keyboardSubdivisionSound"
    static let ipadBeatKey = "ipadBeatSound"
    static let ipadSubdivisionKey = "ipadSubdivisionSound"

    /// Where nothing is saved: the Woodblock pair on the piano (77/76) and the Korg KDM-3 pair on the iPad.
    static let first = MetronomeSounds(keyboardBeat: .defaultBeat, keyboardSubdivision: .defaultSubdivision,
                                       ipadBeat: MetronomeSound.default, ipadSubdivision: MetronomeSound.default)

    /// The four choices that an older version's single chosen sound meant: its piano pair and its iPad pair.
    static func legacy(_ sound: MetronomeSound) -> MetronomeSounds {
        let notes = sound.pianoNotes
        return MetronomeSounds(keyboardBeat: PianoDrumSound(note: Int(notes.beat)) ?? .defaultBeat,
                               keyboardSubdivision: PianoDrumSound(note: Int(notes.subdivision)) ?? .defaultSubdivision,
                               ipadBeat: sound, ipadSubdivision: sound)
    }

    /// The saved choices. A missing or unknown new key takes what the old single sound gave; without that, the first values.
    static func load(from defaults: UserDefaults = .standard) -> MetronomeSounds {
        let old = defaults.string(forKey: MetronomeSound.defaultsKey).flatMap(MetronomeSound.init(rawValue:))
        let base = old.map(legacy) ?? .first
        func note(_ key: String, _ fallback: PianoDrumSound) -> PianoDrumSound {
            guard let saved = defaults.object(forKey: key) as? Int else { return fallback }
            return PianoDrumSound(note: saved) ?? fallback
        }
        func sound(_ key: String, _ fallback: MetronomeSound) -> MetronomeSound {
            guard let saved = defaults.string(forKey: key) else { return fallback }
            return MetronomeSound(rawValue: saved) ?? fallback
        }
        return MetronomeSounds(keyboardBeat: note(keyboardBeatKey, base.keyboardBeat),
                               keyboardSubdivision: note(keyboardSubdivisionKey, base.keyboardSubdivision),
                               ipadBeat: sound(ipadBeatKey, base.ipadBeat),
                               ipadSubdivision: sound(ipadSubdivisionKey, base.ipadSubdivision))
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(Int(keyboardBeat.note), forKey: Self.keyboardBeatKey)
        defaults.set(Int(keyboardSubdivision.note), forKey: Self.keyboardSubdivisionKey)
        defaults.set(ipadBeat.rawValue, forKey: Self.ipadBeatKey)
        defaults.set(ipadSubdivision.rawValue, forKey: Self.ipadSubdivisionKey)
    }
}

/// The beat and subdivision levels of the metronome, each 5...100 % of its own level, saved per output kind. An older single level seeds both.
struct MetronomeLevels: Equatable, Sendable {
    var beat: Int, subdivision: Int

    static let first = MetronomeLevels(beat: 100, subdivision: 100)
    static let beatKey = "clickBeatLevel", subdivisionKey = "clickSubdivisionLevel", legacyKey = "clickLevel"

    init(beat: Int, subdivision: Int) {
        self.beat = MetronomeGain.clamp(beat)
        self.subdivision = MetronomeGain.clamp(subdivision)
    }

    static func load(from defaults: UserDefaults = .standard) -> MetronomeLevels {
        let old = defaults.object(forKey: legacyKey) as? Int
        return MetronomeLevels(beat: (defaults.object(forKey: beatKey) as? Int) ?? old ?? first.beat,
                               subdivision: (defaults.object(forKey: subdivisionKey) as? Int) ?? old ?? first.subdivision)
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(beat, forKey: Self.beatKey)
        defaults.set(subdivision, forKey: Self.subdivisionKey)
    }
}

/// A time signature for the listen metronome: groups of the denominator's notes (4/4 as four groups of one, 6/8 as two of three, 7/8 as 2+2+3),
/// the shared `Metre` (`Metre.swift`) with its beat lengths and strong beats.
typealias MetronomeMetre = Metre

extension MetronomeMetre {
    /// Whether a beat of so many ticks is dotted (6/8, 6/4), in three parts, not two.
    static func isCompound(_ length: Int) -> Bool { length > 0 && 2880 % length == 0 && 1920 % length != 0 }

    static let fourFour = MetronomeMetre([4], 4)
    static let all: [MetronomeMetre] = [
        .fourFour, MetronomeMetre([3], 4), MetronomeMetre([2], 4), MetronomeMetre([2], 2), MetronomeMetre([3], 2), MetronomeMetre([4], 2),
        MetronomeMetre([3, 2], 4), MetronomeMetre([2, 3], 4), MetronomeMetre([3, 3], 4), MetronomeMetre([7], 4), MetronomeMetre([3, 3, 3], 4),
        MetronomeMetre([3, 3, 3, 3], 4), MetronomeMetre([3], 8), MetronomeMetre([3, 3], 8), MetronomeMetre([3, 3, 3], 8),
        MetronomeMetre([3, 3, 3, 3], 8), MetronomeMetre([3, 2], 8), MetronomeMetre([2, 3], 8), MetronomeMetre([2, 2, 3], 8),
        MetronomeMetre([2, 3, 2], 8), MetronomeMetre([3, 2, 2], 8), MetronomeMetre([3, 3, 2], 8), MetronomeMetre([2, 2, 2, 2], 8),
        MetronomeMetre([3, 3, 2, 2], 8), MetronomeMetre([3, 3, 3, 2], 8), MetronomeMetre([2, 2, 2, 3], 8), MetronomeMetre([3, 3, 2, 2, 2], 8),
        MetronomeMetre([5], 16), MetronomeMetre([7], 16),
    ]

    /// The note values that a time signature counts, from the whole note to the 128th, and how many of them.
    static let units = [1, 2, 4, 8, 16, 32, 64, 128], sizes = 1...99

    /// Any time signature, as one writes it: "15/16" as in the list or in its usual groups, "2+2+3/8" and "7/8 (2+2+3)" in these.
    static func named(_ text: String) -> MetronomeMetre? {
        guard let all = text.filter({ !$0.isWhitespace }).wholeMatch(of: #/([0-9+]+)\/([0-9]+)(?:\(([0-9+]+)\))?/#), let unit = Int(all.2), units.contains(unit),
              let first = groups(all.1), sizes.contains(first.reduce(0, +)) else { return nil }
        let beats = first.reduce(0, +)
        if let own = all.3 { return groups(own).flatMap { $0.reduce(0, +) == beats ? MetronomeMetre(grouped: $0, unit) : nil } }
        return first.count > 1 ? MetronomeMetre(grouped: first, unit) : Self.all.first { $0.name == "\(beats)/\(unit)" } ?? MetronomeMetre(beats, unit)
    }
    private static func groups(_ text: Substring) -> [Int]? {
        let all = text.split(separator: "+", omittingEmptySubsequences: false).map { Int($0).flatMap { sizes.contains($0) ? $0 : nil } }
        return all.contains(nil) ? nil : all.compactMap { $0 }
    }
    /// Of eighths and shorter notes a group is a beat: five and more of them are counted in twos and threes.
    private init(grouped groups: [Int], _ unit: Int) {
        self.init(unit < 8 || groups.count == 1 ? groups : groups.flatMap { $0 > 4 ? MetronomeMetre($0, 8).groups : [$0] }, unit)
    }

    /// Its name, with the groups where the name alone is read as other ones.
    var written: String { Self.named(name) == self ? name : "\(beats)/\(unit) (\(groups.map(String.init).joined(separator: "+")))" }
}

/// When and how far a beat subdivides: one rule for the practice metronome's ticks between slow beats (`Ticks` in Ticks.swift) and the settings'
/// listen preview (`MetronomeAudition`). `below` beats a minute (default 60, about one click a second) is where subdivision begins; `least` and
/// `most` are the ticks a minute that the chosen number of parts keeps between, and a dotted beat is divided in threes rather than twos.
struct MetronomeSubdivision: Equatable, Sendable {
    var divides = true, below = 60, least = 80, most = 300
    static let first = MetronomeSubdivision()

    /// Whether ticks between slow beats are on for a beat of `seconds`.
    private func opens(_ seconds: Double) -> Bool {
        divides && seconds > 0 && 60 / seconds < Double(below) - 0.01
    }

    static func common(_ a: Int, _ b: Int) -> Int { b == 0 ? a : common(b, a % b) }

    private func speed(_ parts: Int, _ seconds: Double) -> Double { Double(parts) * 60 / seconds }

    /// Those parts that are not too fast, in their given order.
    private func fitting(_ parts: [Int], _ seconds: Double, aboveOne: Bool) -> [Int] {
        parts.filter { (!aboveOne || $0 > 1) && speed($0, seconds) < Double(most) + 0.01 }
    }

    /// The first part that is not too slow, else the fastest there is.
    private func pick(_ parts: [Int], _ seconds: Double) -> Int? {
        parts.first { speed($0, seconds) > Double(least) - 0.01 } ?? parts.max()
    }

    /// In how many parts a beat of so many seconds ticks. `hands`: in how many parts each hand divides it.
    func parts(_ seconds: Double, hands: [Int], isCompound: Bool = false) -> Int {
        guard opens(seconds) else { return 1 }
        func common(_ a: Int, _ b: Int) -> Int { Self.common(a, b) }
        func isOther(_ parts: Int) -> Bool { parts % (isCompound ? 3 : 2) != 0 }
        func best(_ hands: [Int]) -> Int? {
            let both = hands.reduce(0, common), all = hands.reduce(1) { $0 * $1 / common($0, $1) }
            let own = (1...both).filter { both % $0 == 0 }.sorted { (isCompound && isOther($0) ? 1 : 0, $0) < (isCompound && isOther($1) ? 1 : 0, $1) }
            return pick(fitting(own + [1, 2, 4, 8, 16].map { all * $0 }, seconds, aboveOne: true), seconds)
        }
        let played = hands.filter { $0 > 1 }, hands = played.isEmpty ? [isCompound ? 3 : 2] : played
        return best(hands) ?? hands.sorted { (isOther($0) ? 1 : 0, $0) < (isOther($1) ? 1 : 0, $1) }.lazy.compactMap { best([$0]) }.first
            ?? hands.map { hand in (2...hand).first { hand % $0 == 0 }! }.min()!
    }

    /// The first of these given parts that is not too slow, as `Ticks.parts(_:of:_:)` uses for swung beats.
    func parts(_ seconds: Double, of all: [Int]) -> Int {
        guard opens(seconds) else { return 1 }
        return pick(fitting(all, seconds, aboveOne: false), seconds) ?? all.filter { $0 > 1 }.min() ?? 1
    }
}

/// The listen button: any tempo from 1 to 500 quarter notes a minute and any time signature, those of `MetronomeMetre.all` and what `named` reads.
/// A bar repeats at `barSeconds` with a beat click on each beat and subdivision clicks between them, so that both sounds and
/// their two volumes are heard while one goes through the sounds, at 120 as at 40. In the trainings `Ticks` divides slow beats only.
struct MetronomeAudition: Equatable, Sendable {
    struct Click: Equatable, Sendable {
        let at: Double, strong: Bool, between: Bool
    }

    static let tempoRange = 1...500
    /// Up to so many clicks a minute it subdivides: they are 100 ms apart, as long as the longest click sounds (BeepBeat.wav; the others 6 to 45 ms).
    static let mostClicks = 600
    /// Beats are heard that lie 30 ms apart, as sixteenths at 500. Of 32nds and shorter ones that come faster only some are, and of bars that are shorter still.
    private var least: Int { (120 * tempo + Self.tempoRange.upperBound - 1) / Self.tempoRange.upperBound }
    private var beats: [Int] {
        var out: [Int] = []
        for length in metre.lengths { if let last = out.last, last < least { out[out.count - 1] += length } else { out.append(length) } }
        if out.count > 1, let last = out.last, last < least { out.removeLast(); out[out.count - 1] += last }
        return out
    }
    /// How many bars go by from one first beat that is heard to the next: one, unless they are shorter than that.
    var bars: Int { (least + metre.ticks - 1) / metre.ticks }
    static let tempoKey = "listenTempo", metreKey = "listenMetre"
    static let first = MetronomeAudition(tempo: 60, metre: .fourFour)

    let tempo: Int, metre: MetronomeMetre

    init(tempo: Int, metre: MetronomeMetre) {
        self.tempo = Self.clamp(tempo)
        self.metre = metre
    }

    static func clamp(_ tempo: Int) -> Int { min(tempoRange.upperBound, max(tempoRange.lowerBound, tempo)) }

    static func load(from defaults: UserDefaults = .standard) -> MetronomeAudition {
        // A launch argument comes as a string: `-listenTempo 120`.
        let value = defaults.object(forKey: tempoKey)
        let savedTempo = (value as? Int) ?? (value as? String).flatMap(Int.init) ?? first.tempo
        let savedMetre = defaults.string(forKey: metreKey).flatMap(MetronomeMetre.named) ?? first.metre
        return MetronomeAudition(tempo: savedTempo, metre: savedMetre)
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(tempo, forKey: Self.tempoKey)
        defaults.set(metre.written, forKey: Self.metreKey)
    }

    /// Seconds of so many ticks: ticks are 1/480 of a quarter note, and `tempo` counts quarter notes a minute.
    private func seconds(_ ticks: Int) -> Double { Double(ticks) / 480 * 60 / Double(tempo) }

    /// Seconds of one bar.
    var barSeconds: Double { seconds(metre.ticks) }

    /// The clicks of one bar: each beat, then the subdivisions that the shared rule gives it, in the metre's own parts or more the slower it is, but at
    /// every tempo up to `mostClicks`. None where the ticks between beats are off.
    func clicks(_ subdivision: MetronomeSubdivision = .first) -> [Click] {
        let lengths = beats, strong = metre.strong
        var out: [Click] = [], tick = 0, rule = subdivision
        (rule.below, rule.most) = (.max, max(rule.most, Self.mostClicks))
        for length in lengths {
            let start = seconds(tick), lengthSeconds = seconds(length)
            let divided = rule.parts(lengthSeconds, hands: [], isCompound: MetronomeMetre.isCompound(length))
            let parts = Double(divided) * 60 / lengthSeconds < Double(Self.mostClicks) + 0.01 ? divided : 1
            out.append(Click(at: start, strong: strong.contains(tick), between: false))
            for part in 1..<parts {
                out.append(Click(at: start + lengthSeconds * Double(part) / Double(parts), strong: false, between: true))
            }
            tick += length
        }
        return out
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
