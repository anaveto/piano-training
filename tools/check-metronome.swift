// The metronome's sounds, its gain curve and the saved choice, on the Mac without audio hardware.
//   swiftc -O -swift-version 5 -o check-metronome check-metronome.swift(as main.swift) ../PianoTraining/Metronome.swift ../PianoTraining/Metre.swift; check-metronome ../PianoTraining
import Foundation

var failed = 0
func expect(_ name: String, _ ok: Bool) { print(ok ? "ok  " : "BAD ", name); if !ok { failed += 1 } }
func near(_ a: Float, _ b: Float, _ tolerance: Float = 0.0005) -> Bool { abs(a - b) <= tolerance }

struct Wav {
    let rate: Int, channels: Int, bits: Int
    let samples: [Float]

    init?(_ path: String) {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)), data.count >= 44,
              String(data: data[0..<4], encoding: .ascii) == "RIFF", String(data: data[8..<12], encoding: .ascii) == "WAVE" else { return nil }
        func u16(_ at: Int) -> Int { Int(data[at]) | Int(data[at + 1]) << 8 }
        func u32(_ at: Int) -> Int { Int(data[at]) | Int(data[at + 1]) << 8 | Int(data[at + 2]) << 16 | Int(data[at + 3]) << 24 }
        var at = 12, rate = 0, channels = 0, bits = 0, format = 0
        var pcm: [UInt8]?
        while at + 8 <= data.count {
            let id = String(data: data[at..<at + 4], encoding: .ascii) ?? ""
            let size = u32(at + 4), start = at + 8
            if id == "fmt " {
                format = u16(start); channels = u16(start + 2); rate = u32(start + 4); bits = u16(start + 14)
            } else if id == "data" {
                pcm = [UInt8](data[start..<min(data.count, start + size)])
            }
            at = start + size + (size & 1)
        }
        guard format == 1, bits == 16, let pcm, channels > 0, rate > 0 else { return nil }
        let count = pcm.count / 2
        var samples = [Float](repeating: 0, count: count)
        for i in 0..<count {
            let value = Int16(bitPattern: UInt16(pcm[i * 2]) | UInt16(pcm[i * 2 + 1]) << 8)
            samples[i] = Float(value) / 32768
        }
        self.rate = rate; self.channels = channels; self.bits = bits; self.samples = samples
    }

    var frameCount: Int { samples.count / channels }
    var seconds: Double { Double(frameCount) / Double(rate) }
    var peak: Float { samples.map { abs($0) }.max() ?? 0 }
    var onset: Int { rate / 1000 }

    func rms(milliseconds: Int) -> Float {
        let n = min(rate * milliseconds / 1000, max(0, frameCount - onset))
        guard n > 0 else { return 0 }
        let sum = samples[onset..<onset + n].reduce(Float(0)) { $0 + $1 * $1 }
        return (sum / Float(n)).squareRoot()
    }

    /// Hann-windowed 2048-point FFT, magnitude centroid in Hz and strongest bin.
    var centroid: Double {
        let n = 2048
        guard onset + n <= frameCount else { return 0 }
        var re = [Double](repeating: 0, count: n), im = [Double](repeating: 0, count: n)
        for i in 0..<n {
            let window = 0.5 - 0.5 * cos(2 * .pi * Double(i) / Double(n - 1))
            re[i] = Double(samples[onset + i]) * window
        }
        var j = 0
        for i in 1..<n {
            var bit = n >> 1
            while j & bit != 0 { j ^= bit; bit >>= 1 }
            j ^= bit
            if i < j { re.swapAt(i, j); im.swapAt(i, j) }
        }
        var length = 2
        while length <= n {
            let angle = -2 * Double.pi / Double(length), wr = cos(angle), wi = sin(angle)
            for start in stride(from: 0, to: n, by: length) {
                var cr = 1.0, ci = 0.0
                for k in 0..<length / 2 {
                    let a = start + k, b = a + length / 2
                    let tr = re[b] * cr - im[b] * ci, ti = re[b] * ci + im[b] * cr
                    re[b] = re[a] - tr; im[b] = im[a] - ti
                    re[a] += tr; im[a] += ti
                    (cr, ci) = (cr * wr - ci * wi, cr * wi + ci * wr)
                }
            }
            length <<= 1
        }
        var total = 0.0, weighted = 0.0
        for k in 1..<n / 2 {
            let power = re[k] * re[k] + im[k] * im[k]
            total += power
            weighted += power * Double(k) * Double(rate) / Double(n)
        }
        return total > 0 ? weighted / total : 0
    }
}

let folder = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "../PianoTraining"

// MARK: Sounds and files
expect("default sound is the Korg KDM-3", MetronomeSound.default == .kdm3)
expect("five sounds", MetronomeSound.allCases.count == 5 && Set(MetronomeSound.allCases.map(\.rawValue)).count == 5)
expect("stored nil is the default", MetronomeSound.stored(nil) == .kdm3)
expect("stored unknown is the default", MetronomeSound.stored("Triangle") == .kdm3)
expect("stored names round-trip", MetronomeSound.allCases.allSatisfy { MetronomeSound.stored($0.rawValue) == $0 })
let defaults = UserDefaults(suiteName: "check-metronome-\(ProcessInfo.processInfo.processIdentifier)")!
defer { defaults.removePersistentDomain(forName: "check-metronome-\(ProcessInfo.processInfo.processIdentifier)") }
expect("nothing saved yet gives the default", MetronomeSound.load(from: defaults) == .kdm3)
for sound in MetronomeSound.allCases { sound.save(to: defaults); expect("saved \(sound.rawValue)", MetronomeSound.load(from: defaults) == sound) }
defaults.set("nonsense", forKey: MetronomeSound.defaultsKey)
expect("bad saved value gives the default", MetronomeSound.load(from: defaults) == .kdm3)
expect("piano clicks are the default when no switch was saved", MetronomeSound.pianoClicks(stored: nil))
expect("a saved switch wins over the default", MetronomeSound.pianoClicks(stored: true) && !MetronomeSound.pianoClicks(stored: false))
let pianoNotes: [MetronomeSound: (beat: UInt8, subdivision: UInt8)] = [
    .kdm3: (33, 32), .pianoMarvel: (54, 42), .mechanical: (37, 31), .woodblock: (77, 76), .beep: (68, 67),
]
for sound in MetronomeSound.allCases {
    let notes = sound.pianoNotes, expected = pianoNotes[sound]!
    expect("\(sound.rawValue): piano drum notes \(notes.beat)/\(notes.subdivision)", notes.beat == expected.beat && notes.subdivision == expected.subdivision)
}
let allPianoNotes = MetronomeSound.allCases.flatMap { [$0.pianoNotes.beat, $0.pianoNotes.subdivision] }
expect("ten distinct GM2 percussion notes in 27...87", Set(allPianoNotes).count == 10 && allPianoNotes.allSatisfy { (27...87).contains($0) })
expect("mechanical keeps the piano's original side stick and sticks", MetronomeSound.mechanical.pianoNotes.beat == 37 && MetronomeSound.mechanical.pianoNotes.subdivision == 31)
expect("all sounds have two different piano notes", MetronomeSound.allCases.allSatisfy { $0.pianoNotes.beat != $0.pianoNotes.subdivision })
expect("mechanical uses the mechanical pair", MetronomeSound.mechanical.files(privateClicks: false).beat == "Tick" && MetronomeSound.mechanical.files(privateClicks: false).subdivision == "Between")
expect("mechanical uses private clicks only where present", MetronomeSound.mechanical.files(privateClicks: true).beat == "ClickOnBeat" && MetronomeSound.mechanical.files(privateClicks: true).subdivision == "ClickBetween")
expect("other sounds ignore private clicks", MetronomeSound.kdm3.files(privateClicks: true).beat == "KDM3Beat" && MetronomeSound.beep.files(privateClicks: true).subdivision == "BeepSub")
// A folder of its own: beside this program the private clicks may lie.
let bareFolder = FileManager.default.temporaryDirectory.appendingPathComponent("check-metronome-\(UUID().uuidString)")
try! FileManager.default.createDirectory(at: bareFolder, withIntermediateDirectories: true)
let bareBundle = Bundle(url: bareFolder)!
expect("no private clicks in a bundle: every sound maps to its own files", MetronomeSound.allCases.allSatisfy { sound in
    let bundled = sound.files(in: bareBundle), plain = sound.files(privateClicks: false)
    return bundled.beat == plain.beat && bundled.subdivision == plain.subdivision
})

// MARK: The piano's Standard Set (channel 10) and the four choices
let drumNotes = PianoDrumSound.all.map { Int($0.note) }, drumNames = PianoDrumSound.all.map(\.name)
expect("61 piano drum sounds from 27 to 87", PianoDrumSound.all.count == 61 && drumNotes == Array(27...87) && Set(drumNotes).count == 61)
expect("every drum sound has a unique, non-empty name", Set(drumNames).count == drumNames.count && drumNames.allSatisfy { !$0.isEmpty })
let expectedDrums: [(Int, String)] = [
    (27, "High Q"), (28, "Slap"), (29, "Scratch Push"), (30, "Scratch Pull"), (31, "Sticks"), (32, "Square Click"),
    (33, "Metronome Click"), (34, "Metronome Bell"), (35, "Acoustic Bass Drum"), (36, "Bass Drum 1"), (37, "Side Stick"),
    (38, "Acoustic Snare"), (39, "Hand Clap"), (40, "Electric Snare"), (41, "Low Floor Tom"), (42, "Closed Hi-hat"),
    (43, "High Floor Tom"), (44, "Pedal Hi-hat"), (45, "Low Tom"), (46, "Open Hi-hat"), (47, "Low-Mid Tom"),
    (48, "High-Mid Tom"), (49, "Crash Cymbal 1"), (50, "Hi Tom"), (51, "Ride Cymbal 1"), (52, "Chinese Cymbal"),
    (53, "Ride Bell"), (54, "Tambourine"), (55, "Splash Cymbal"), (56, "Cowbell"), (57, "Crash Cymbal 2"),
    (58, "Vibra-slap"), (59, "Ride Cymbal 2"), (60, "High Bongo"), (61, "Low Bongo"), (62, "Mute Hi Conga"),
    (63, "Open Hi Conga"), (64, "Low Conga"), (65, "High Timbale"), (66, "Low Timbale"), (67, "High Agogo"),
    (68, "Low Agogo"), (69, "Cabasa"), (70, "Maracas"), (71, "Short Whistle"), (72, "Long Whistle"),
    (73, "Short Guiro"), (74, "Long Guiro"), (75, "Claves"), (76, "Hi Wood Block"), (77, "Low Wood Block"),
    (78, "Mute Cuica"), (79, "Open Cuica"), (80, "Mute Triangle"), (81, "Open Triangle"), (82, "Shaker"),
    (83, "Jingle Bell"), (84, "Bell Tree"), (85, "Castanets"), (86, "Mute Surdo"), (87, "Open Surdo"),
]
expect("drum names and notes follow the CA-series Standard Set map", zip(PianoDrumSound.all, expectedDrums).allSatisfy { pair in Int(pair.0.note) == pair.1.0 && pair.0.name == pair.1.1 })
expect("no piano key sound is in the drum list", !PianoDrumSound.all.contains { $0.name.localizedCaseInsensitiveContains("piano") })
expect("lookup finds a drum note and rejects notes outside 27...87", PianoDrumSound(note: 77)?.name == "Low Wood Block" && PianoDrumSound(note: 33)?.name == "Metronome Click" && PianoDrumSound(note: 26) == nil && PianoDrumSound(note: 88) == nil)
expect("keyboard defaults are the Woodblock mapping 77/76", PianoDrumSound.defaultBeat.note == 77 && PianoDrumSound.defaultBeat.name == "Low Wood Block" && PianoDrumSound.defaultSubdivision.note == 76 && PianoDrumSound.defaultSubdivision.name == "Hi Wood Block")
expect("stepping goes round the list at both ends", PianoDrumSound.all.last!.next == PianoDrumSound.all.first! && PianoDrumSound.all.first!.previous == PianoDrumSound.all.last! && PianoDrumSound(note: 77)!.next.note == 78 && PianoDrumSound(note: 77)!.previous.note == 76)
expect("fresh choices: Woodblock on the piano, Korg KDM-3 on the iPad", MetronomeSounds.first == MetronomeSounds(keyboardBeat: .defaultBeat, keyboardSubdivision: .defaultSubdivision, ipadBeat: .kdm3, ipadSubdivision: .kdm3))
let freshDefaults = UserDefaults(suiteName: "check-metronome-fresh-\(ProcessInfo.processInfo.processIdentifier)")!
defer { freshDefaults.removePersistentDomain(forName: "check-metronome-fresh-\(ProcessInfo.processInfo.processIdentifier)") }
expect("no saved keys gives the fresh choices", MetronomeSounds.load(from: freshDefaults) == .first)
freshDefaults.set("nonsense", forKey: MetronomeSound.defaultsKey)
expect("an unknown old clickSound gives the fresh choices", MetronomeSounds.load(from: freshDefaults) == .first)
freshDefaults.set("Beep", forKey: MetronomeSound.defaultsKey)
let beepLegacy = MetronomeSounds(keyboardBeat: PianoDrumSound(note: 68)!, keyboardSubdivision: PianoDrumSound(note: 67)!, ipadBeat: .beep, ipadSubdivision: .beep)
expect("a saved old Beep choice keeps its piano pair and its iPad sound", MetronomeSounds.load(from: freshDefaults) == beepLegacy)
expect("every old sound migrates to its piano pair and its iPad pair", MetronomeSound.allCases.allSatisfy { sound in
    let migrated = MetronomeSounds.legacy(sound)
    return migrated.ipadBeat == sound && migrated.ipadSubdivision == sound && migrated.keyboardBeat.note == sound.pianoNotes.beat && migrated.keyboardSubdivision.note == sound.pianoNotes.subdivision
})
let chosenSounds = MetronomeSounds(keyboardBeat: PianoDrumSound(note: 56)!, keyboardSubdivision: PianoDrumSound(note: 54)!, ipadBeat: .pianoMarvel, ipadSubdivision: .woodblock)
chosenSounds.save(to: freshDefaults)
expect("saved choices win over the old clickSound", MetronomeSounds.load(from: freshDefaults) == chosenSounds)
freshDefaults.set(999, forKey: MetronomeSounds.keyboardBeatKey)
freshDefaults.set("nonsense", forKey: MetronomeSounds.ipadBeatKey)
expect("bad new keys fall back to the legacy choice", MetronomeSounds.load(from: freshDefaults).keyboardBeat.note == 68 && MetronomeSounds.load(from: freshDefaults).ipadBeat == .beep)
freshDefaults.removeObject(forKey: MetronomeSounds.keyboardBeatKey)
freshDefaults.removeObject(forKey: MetronomeSounds.keyboardSubdivisionKey)
freshDefaults.removeObject(forKey: MetronomeSounds.ipadBeatKey)
freshDefaults.removeObject(forKey: MetronomeSounds.ipadSubdivisionKey)
freshDefaults.removeObject(forKey: MetronomeSound.defaultsKey)
chosenSounds.save(to: freshDefaults)
expect("saving and loading round-trips all four", MetronomeSounds.load(from: freshDefaults) == chosenSounds)
// MARK: Separate beat/subdivision levels, listen tempo and time signature
expect("levels default to 100/100", MetronomeLevels.first == MetronomeLevels(beat: 100, subdivision: 100) && MetronomeLevels.load(from: freshDefaults) == .first)
freshDefaults.set(20, forKey: MetronomeLevels.legacyKey)
expect("old clickLevel seeds both beat and subdivision volumes", MetronomeLevels.load(from: freshDefaults) == MetronomeLevels(beat: 20, subdivision: 20))
let levels = MetronomeLevels(beat: 60, subdivision: 35)
levels.save(to: freshDefaults)
expect("separate beat and subdivision volumes save and override the old clickLevel", MetronomeLevels.load(from: freshDefaults) == levels)
freshDefaults.set(999, forKey: MetronomeLevels.beatKey)
freshDefaults.set(1, forKey: MetronomeLevels.subdivisionKey)
expect("saved levels clamp into 5...100", MetronomeLevels.load(from: freshDefaults) == MetronomeLevels(beat: 100, subdivision: 5))
freshDefaults.removeObject(forKey: MetronomeLevels.legacyKey)
freshDefaults.removeObject(forKey: MetronomeLevels.beatKey)
freshDefaults.removeObject(forKey: MetronomeLevels.subdivisionKey)
expect("time signature names are unique and include 4/4, 3/4, 6/8, 5/4 and 7/8", Set(MetronomeMetre.all.map(\.name)).count == MetronomeMetre.all.count && MetronomeMetre.all.first == MetronomeMetre.fourFour && ["4/4", "3/4", "6/8", "5/4 (3+2)", "7/8 (2+2+3)"].allSatisfy { MetronomeMetre.named($0) != nil })
let fourFourMetre = MetronomeMetre.fourFour, sixEightMetre = MetronomeMetre.named("6/8")!, sevenEightMetre = MetronomeMetre.named("7/8 (2+2+3)")!
expect("4/4 beats are four quarters with the first strong", fourFourMetre.lengths == [480, 480, 480, 480] && fourFourMetre.strong == [0])
expect("dotted beats are those in three parts, not two", [180, 360, 720, 1440, 2880].allSatisfy { MetronomeMetre.isCompound($0) } && ![0, 120, 240, 480, 600, 960, 1920, 3840].contains { MetronomeMetre.isCompound($0) })
expect("6/8 beats are two dotted quarters and 7/8 (2+2+3) beats are 2+2+3 eighths", sixEightMetre.lengths == [720, 720] && sevenEightMetre.lengths == [480, 480, 720])
expect("5/4 (3+2) has strong beats at 0 and 1440, 5/8 (3+2) beats are dotted quarter plus quarter", MetronomeMetre.named("5/4 (3+2)")!.strong == [0, 1440] && MetronomeMetre.named("5/8 (3+2)")!.lengths == [720, 480])
expect("audition defaults to 60 quarter notes a minute in 4/4", MetronomeAudition.first == MetronomeAudition(tempo: 60, metre: MetronomeMetre.fourFour) && MetronomeAudition.load(from: freshDefaults) == MetronomeAudition.first)
let audition = MetronomeAudition(tempo: 120, metre: MetronomeMetre.named("3/4")!)
audition.save(to: freshDefaults)
expect("listen tempo and time signature save and round-trip", MetronomeAudition.load(from: freshDefaults) == audition)
freshDefaults.set("9/99", forKey: MetronomeAudition.metreKey)
freshDefaults.set(9999, forKey: MetronomeAudition.tempoKey)
expect("bad listen values clamp and fall back", MetronomeAudition.load(from: freshDefaults) == MetronomeAudition(tempo: 500, metre: .fourFour))
freshDefaults.set("120", forKey: MetronomeAudition.tempoKey)
freshDefaults.set("6/8", forKey: MetronomeAudition.metreKey)
expect("a launch argument's string tempo and time signature load", MetronomeAudition.load(from: freshDefaults) == MetronomeAudition(tempo: 120, metre: sixEightMetre))
freshDefaults.set("nonsense", forKey: MetronomeAudition.tempoKey)
expect("a bad tempo string falls back to 60", MetronomeAudition.load(from: freshDefaults) == MetronomeAudition(tempo: 60, metre: sixEightMetre))
freshDefaults.removeObject(forKey: MetronomeAudition.tempoKey)
freshDefaults.removeObject(forKey: MetronomeAudition.metreKey)
expect("tempo range is 1...500 and clamps", MetronomeAudition.tempoRange == 1...500 && MetronomeAudition.clamp(-5) == 1 && MetronomeAudition.clamp(0) == 1 && MetronomeAudition.clamp(1000) == 500)
// Every metre at the ends of the range and around the presets: beats and what is between them rise, stay in the bar and are 100 ms apart or more where it subdivides.
for tempo in [1, 9, 30, 59, 60, 90, 120, 160, 200, 300, 301, 499, 500] {
    expect("every metre at \(tempo)", MetronomeMetre.all.allSatisfy { metre in
        let own = MetronomeAudition(tempo: tempo, metre: metre), clicks = own.clicks(), at = clicks.map(\.at) + [own.barSeconds]
        let gaps = zip(at.dropFirst(), at).map { $0 - $1 }
        // A click between beats has its gap before and after it.
        return own.tempo == tempo && at[0] == 0 && gaps.allSatisfy { $0 > 0 } && clicks.indices.allSatisfy { !clicks[$0].between || gaps[$0] > 0.0999 && gaps[$0 - 1] > 0.0999 }
    })
}
expect("every metre has its subdivision at 120 where its beat is a quarter note or longer", MetronomeMetre.all.filter { $0.lengths.allSatisfy { $0 >= 480 } }.allSatisfy { betweens(120, $0) > 0 })

// Hidden sounds: none, one, all but one, for both lists.
let hideName = "check-metronome-hide-\(UUID().uuidString)", hideDefaults = UserDefaults(suiteName: hideName)!
func hiding<Sound: ListedSound>(_ type: Sound.Type) {
    let list = Sound.list, count = list.count
    var none = HiddenSounds<Sound>()
    expect("\(count) sounds, none hidden: the arrows go through all and round, both ways", list.indices.allSatisfy { none.next(after: list[$0], by: 1) == list[($0 + 1) % count] && none.next(after: list[$0], by: -1) == list[($0 + count - 1) % count] })
    expect("\(count) sounds, none hidden: nothing to go through among the hidden", none.next(after: list[0], by: 1, among: true) == list[0] && none.away.isEmpty && none.shown == list)
    none.show(list[0]); expect("to bring back what is not hidden changes nothing", none == HiddenSounds())
    var one = HiddenSounds<Sound>(); one.hide(list[1])
    expect("\(count) sounds, one hidden: the arrows step over it, both ways", one.next(after: list[0], by: 1) == list[2] && one.next(after: list[2], by: -1) == list[0] && one.shown.count == count - 1)
    expect("\(count) sounds, one hidden: from it on to the next one, and from everywhere to it among the hidden", one.next(after: list[1]) == list[2] && list.allSatisfy { one.next(after: $0, by: 1, among: true) == list[1] })
    one.save(to: hideDefaults); expect("\(count) sounds, one hidden: kept", HiddenSounds<Sound>.load(from: hideDefaults) == one)
    var last = HiddenSounds<Sound>(); list.forEach { last.hide($0) }
    expect("\(count) sounds, all hidden one by one: the last one stays", last.shown == [list[count - 1]] && !last.canHide(list[count - 1]) && last.away.count == count - 1)
    expect("\(count) sounds, all but one hidden: every arrow leads to it", list.allSatisfy { last.next(after: $0, by: 1) == list[count - 1] && last.next(after: $0, by: -1) == list[count - 1] })
    var walk: [Sound] = [], at = list[0]; for _ in 0..<count - 1 { walk.append(at); at = last.next(after: at, by: 1, among: true) }
    expect("\(count) sounds: the arrows go through all hidden ones, each once", walk == last.away && at == list[0])
    last.show(list[0]); expect("a sound that is brought back is in its old place, and the arrow still goes on among the hidden", last.shown == [list[0], list[count - 1]] && last.next(after: list[0], by: 1, among: true) == list[1])
    hideDefaults.set(list.map(\.code) + ["no sound"], forKey: Sound.hiddenKey)
    expect("a saved list that hides everything hides nothing", HiddenSounds<Sound>.load(from: hideDefaults) == HiddenSounds())
}
hiding(PianoDrumSound.self)
hiding(MetronomeSound.self)
// One sound for both stands beside the pair.
hideDefaults.set(68, forKey: MetronomeSounds.keyboardBeatKey); hideDefaults.set("Beep", forKey: MetronomeSounds.ipadBeatKey)
var same = SameSound.load(from: hideDefaults)
expect("same sound: off at first, and begins with the sounds of the beat", same == SameSound(isOn: false, keyboard: PianoDrumSound(note: 68)!, ipad: .beep))
let pairBefore = MetronomeSounds.load(from: hideDefaults)
(same.isOn, same.keyboard, same.ipad) = (true, PianoDrumSound(note: 75)!, .woodblock); same.save(to: hideDefaults)
expect("same sound: kept, and the pair stays as it was", SameSound.load(from: hideDefaults) == same && MetronomeSounds.load(from: hideDefaults) == pairBefore)
hideDefaults.removePersistentDomain(forName: hideName)

func times(_ clicks: [MetronomeAudition.Click]) -> [Double] { clicks.map(\.at) }
func sameTimes(_ got: [Double], _ want: [Double]) -> Bool { got.count == want.count && zip(got, want).allSatisfy { abs($0 - $1) < 0.0001 } }
// The preview subdivides at every tempo where the clicks are 100 ms apart or more, so that both sounds are heard; the trainings (Ticks.parts) only slow beats.
func betweens(_ tempo: Int, _ metre: MetronomeMetre = .fourFour) -> Int { MetronomeAudition(tempo: tempo, metre: metre).clicks().filter(\.between).count }
expect("subdivision rule defaults match the metronome settings", MetronomeSubdivision.first == MetronomeSubdivision(divides: true, below: 60, least: 80, most: 300))
let fixedRule = MetronomeSubdivision.first
var offFixed = fixedRule; offFixed.divides = false
let tightFixed = MetronomeSubdivision(divides: true, below: 60, least: 100, most: 150)
expect("given parts use the same slow-beat below/least/most rule", fixedRule.parts(2, of: [2, 4, 8]) == 4 && fixedRule.parts(2, of: [8, 4]) == 8 && fixedRule.parts(2, of: [2]) == 2 && fixedRule.parts(1, of: [2, 4]) == 1 && fixedRule.parts(2, of: [1, 2]) == 2 && offFixed.parts(2, of: [2, 4, 8]) == 1 && tightFixed.parts(2, of: [2, 4, 8]) == 4 && tightFixed.parts(2, of: [8]) == 8 && tightFixed.parts(2, of: [10]) == 10)
let fourFour120 = MetronomeAudition(tempo: 120, metre: MetronomeMetre.fourFour), clicks120 = fourFour120.clicks()
expect("4/4 at 120 plays four beats a bar, each in two", sameTimes(times(clicks120), [0, 0.25, 0.5, 0.75, 1, 1.25, 1.5, 1.75]) && clicks120.map(\.between) == [false, true, false, true, false, true, false, true] && clicks120.map(\.strong) == [true] + [Bool](repeating: false, count: 7) && abs(fourFour120.barSeconds - 2) < 0.0001)
let fourFour60 = MetronomeAudition(tempo: 60, metre: MetronomeMetre.fourFour), clicks60 = fourFour60.clicks()
expect("4/4 at 60 plays each beat in two", sameTimes(times(clicks60.filter { !$0.between }), [0, 1, 2, 3]) && sameTimes(times(clicks60.filter(\.between)), [0.5, 1.5, 2.5, 3.5]) && abs(fourFour60.barSeconds - 4) < 0.0001)
let fourFourBelow = MetronomeAudition(tempo: 59, metre: MetronomeMetre.fourFour), clicks59 = fourFourBelow.clicks()
expect("4/4 at 59 subdivides each beat in two", sameTimes(times(clicks59.filter { !$0.between }), [0, 60.0 / 59, 120.0 / 59, 180.0 / 59]) && sameTimes(times(clicks59.filter { $0.between }), [30.0 / 59, 90.0 / 59, 150.0 / 59, 210.0 / 59]) && clicks59.filter { !$0.between }.map(\.strong) == [true, false, false, false] && abs(fourFourBelow.barSeconds - 240.0 / 59) < 0.0001)
let fourFour45 = MetronomeAudition(tempo: 45, metre: MetronomeMetre.fourFour)
expect("4/4 at 45 subdivides in two, and in four when at least 100 ticks a minute are asked", fourFour45.clicks().filter { $0.between }.count == 4 && fourFour45.clicks(MetronomeSubdivision(divides: true, below: 60, least: 100, most: 300)).filter { $0.between }.count == 12)
let fourFour30 = MetronomeAudition(tempo: 30, metre: MetronomeMetre.fourFour), clicks30 = fourFour30.clicks()
expect("4/4 at 30 subdivides each beat in four, as the practice metronome does", sameTimes(times(clicks30.filter { !$0.between }), [0, 2, 4, 6]) && clicks30.filter { $0.between }.count == 12 && sameTimes(times(Array(clicks30.prefix(4))), [0, 0.5, 1, 1.5]) && abs(fourFour30.barSeconds - 8) < 0.0001)
var offRule = MetronomeSubdivision.first; offRule.divides = false
expect("with ticks between slow beats off, 4/4 at 30 plays beats only", fourFour30.clicks(offRule).count == 4 && fourFour30.clicks(offRule).allSatisfy { !$0.between })
let highRule = MetronomeSubdivision(divides: true, below: 120, least: 80, most: 300)
expect("where the trainings begin to divide does not change the preview", MetronomeAudition(tempo: 120, metre: .fourFour).clicks(highRule) == clicks120)
expect("up to 300 in 4/4 it subdivides, from 301 on it plays beats only", betweens(300) == 4 && betweens(301) == 0 && betweens(500) == 0)
let threeFour = MetronomeAudition(tempo: 120, metre: MetronomeMetre.named("3/4")!), clicks3 = threeFour.clicks()
expect("3/4 at 120 plays three beats a bar, each in two", sameTimes(times(clicks3), [0, 0.25, 0.5, 0.75, 1, 1.25]) && abs(threeFour.barSeconds - 1.5) < 0.0001)
let sixEight = MetronomeAudition(tempo: 60, metre: sixEightMetre), clicks6 = sixEight.clicks()
expect("6/8 at 60 subdivides its two dotted-quarter beats in three: six clicks a bar at 0.5 s", clicks6.count == 6 && sameTimes(times(clicks6), [0, 0.5, 1, 1.5, 2, 2.5]) && sameTimes(times(clicks6.filter { !$0.between }), [0, 1.5]) && clicks6.filter { $0.between }.count == 4 && clicks6.map(\.strong) == [true, false, false, false, false, false] && abs(sixEight.barSeconds - 3) < 0.0001)
let sixEightFast = MetronomeAudition(tempo: 120, metre: sixEightMetre), clicks6fast = sixEightFast.clicks()
expect("6/8 at 120 has 80 dotted-quarter beats a minute, each in three", sameTimes(times(clicks6fast), [0, 0.25, 0.5, 0.75, 1, 1.25]) && clicks6fast.filter(\.between).count == 4 && abs(sixEightFast.barSeconds - 1.5) < 0.0001)
let sevenEight = MetronomeAudition(tempo: 60, metre: sevenEightMetre), clicks7 = sevenEight.clicks()
expect("7/8 (2+2+3) at 60 plays three beats at 0, 1 and 2 s, the first two in two and the dotted one in three", sameTimes(times(clicks7.filter { !$0.between }), [0, 1, 2]) && sameTimes(times(clicks7.filter { $0.between }), [0.5, 1.5, 2.5, 3]) && abs(sevenEight.barSeconds - 3.5) < 0.0001)
let sevenEightSlow = MetronomeAudition(tempo: 40, metre: sevenEightMetre), clicks7slow = sevenEightSlow.clicks()
expect("7/8 (2+2+3) at 40 subdivides each 2-group beat in two and its dotted beat in three", sameTimes(times(clicks7slow.filter { !$0.between }), [0, 1.5, 3]) && sameTimes(times(clicks7slow.filter { $0.between }), [0.75, 2.25, 3.75, 4.5]) && abs(sevenEightSlow.barSeconds - 5.25) < 0.0001)
// Every metre and tempo with the default rule and two other settings sets: the preview's beats and between clicks follow the shared rule, for beats of every tempo up to 600 clicks a minute.
let rules = [MetronomeSubdivision.first, MetronomeSubdivision(divides: true, below: 120, least: 100, most: 300), MetronomeSubdivision(divides: false, below: 60, least: 80, most: 300)]
var diverged: [String] = []
for metre in MetronomeMetre.all {
    for tempo in [1, 10, 20, 30, 45, 59, 60, 61, 87, 90, 119, 120, 200, 399, 400, 499, 500] {
        for (index, rule) in rules.enumerated() {
            let everywhere = MetronomeSubdivision(divides: rule.divides, below: .max, least: rule.least, most: 600)
            let audition = MetronomeAudition(tempo: tempo, metre: metre), clicks = audition.clicks(rule)
            var start = 0.0
            for length in metre.lengths {
                let seconds = Double(length) / 480 * 60 / Double(tempo), divided = everywhere.parts(seconds, hands: [], isCompound: MetronomeMetre.isCompound(length)), parts = Double(divided) * 60 / seconds > 600.01 ? 1 : divided
                let own = clicks.filter { $0.at >= start - 0.00001 && $0.at < start + seconds - 0.00001 }
                let beats = own.filter { !$0.between }, between = own.filter { $0.between }
                if beats.count != 1 || abs(beats[0].at - start) > 0.0001 || between.count != parts - 1 { diverged.append("\(metre.name) at \(tempo), rule \(index): \(between.count) between, not \(parts - 1)") }
                else if zip(between, 1..<parts).contains(where: { abs($0.at - (start + seconds * Double($1) / Double(parts))) > 0.0001 }) { diverged.append("\(metre.name) at \(tempo), rule \(index): between not at the beat's parts") }
                start += seconds
            }
            if abs(audition.barSeconds - start) > 0.0001 { diverged.append("\(metre.name) at \(tempo): bar \(audition.barSeconds) s, not \(start)") }
        }
    }
}
expect("every metre and tempo: preview follows the shared subdivision rule\(diverged.isEmpty ? "" : ", but \(diverged.count) differ: \(diverged.prefix(2))")", diverged.isEmpty)

let ranges: [MetronomeSound: (beat: ClosedRange<Double>, sub: ClosedRange<Double>, beatLength: ClosedRange<Double>, subLength: ClosedRange<Double>)] = [
    .kdm3: (1800...3300, 2300...4300, 0.19...0.22, 0.08...0.10),
    .pianoMarvel: (4200...7500, 4800...8800, 0.14...0.17, 0.075...0.095),
    .woodblock: (700...1600, 800...1900, 0.10...0.13, 0.06...0.09),
    .beep: (700...1400, 800...1600, 0.10...0.13, 0.06...0.09),
]
for sound in [MetronomeSound.kdm3, .pianoMarvel, .woodblock, .beep] {
    let names = sound.files(privateClicks: false), range = ranges[sound]!
    guard let beat = Wav("\(folder)/\(names.beat).wav"), let sub = Wav("\(folder)/\(names.subdivision).wav") else { expect("\(sound.rawValue) files are readable", false); continue }
    expect("\(sound.rawValue): 44.1 kHz mono 16-bit", beat.rate == 44100 && beat.channels == 1 && beat.bits == 16 && sub.rate == 44100 && sub.channels == 1 && sub.bits == 16)
    expect("\(sound.rawValue): both peak at 0.9", near(beat.peak, 0.9, 0.001) && near(sub.peak, 0.9, 0.001))
    expect("\(sound.rawValue): beat lasts \(beat.seconds)s and subdivision \(sub.seconds)s, shorter", range.beatLength.contains(beat.seconds) && range.subLength.contains(sub.seconds) && sub.seconds < beat.seconds * 0.85)
    expect("\(sound.rawValue): silent 1 ms pre-roll", beat.samples.prefix(40).allSatisfy { abs($0) < 0.001 } && sub.samples.prefix(40).allSatisfy { abs($0) < 0.001 })
    expect("\(sound.rawValue): ends near silence", abs(beat.samples.last ?? 1) < 0.01 && abs(sub.samples.last ?? 1) < 0.01)
    expect("\(sound.rawValue): beat centroid \(Int(beat.centroid)) Hz in range", range.beat.contains(beat.centroid))
    expect("\(sound.rawValue): subdivision centroid \(Int(sub.centroid)) Hz, higher than beat \(Int(beat.centroid)) Hz", range.sub.contains(sub.centroid) && sub.centroid > beat.centroid + 50)
    print(String(format: "     %-13s beat %.3fs %.0f Hz, sub %.3fs %.0f Hz, rms20 %.1f%%", (sound.rawValue as NSString).utf8String!, beat.seconds, beat.centroid, sub.seconds, sub.centroid, 100 * beat.rms(milliseconds: 20)))
}

// MARK: Level and keyboard force
expect("range is 5...100", MetronomeGain.levels == 5...100)
expect("levels clamp at both ends", MetronomeGain.clamp(-1) == 5 && MetronomeGain.clamp(0) == 5 && MetronomeGain.clamp(5) == 5 && MetronomeGain.clamp(100) == 100 && MetronomeGain.clamp(120) == 100 && MetronomeGain.clamp(160) == 100)
expect("square curve is 0.0025 at 5 %, 0.25 at 50 %, 1 at 100 %", near(MetronomeGain.amount(5), 0.0025, 0.00001) && near(MetronomeGain.amount(50), 0.25) && MetronomeGain.amount(100) == 1)
expect("level is monotonic", zip(MetronomeGain.levels, MetronomeGain.levels.dropFirst()).allSatisfy { MetronomeGain.amount($0) < MetronomeGain.amount($1) })
expect("100 % clicker gain is 0.35", near(MetronomeGain.playerVolume(100), 0.35) && near(MetronomeGain.playerVolume(5), 0.000875, 0.00001))
let kdmBeat = Wav("\(folder)/KDM3Beat.wav")!
let oldPeak5: Float = 0.9 * 0.62 * 5 / 100, newPeak5 = kdmBeat.peak * MetronomeGain.playerVolume(5)
let oldPeak100: Float = 0.9 * 0.62, newPeak100 = kdmBeat.peak * MetronomeGain.playerVolume(100)
expect("5 % click peak is below 0.002: \(newPeak5)", newPeak5 < 0.002)
expect("100 % click peak is 0.315, under half scale: \(newPeak100)", near(newPeak100, 0.315, 0.001) && newPeak100 < 0.5)
print(String(format: "     5 %%: old linear peak %.5f (%.1f dBFS) rms %.5f (%.1f dBFS); new square peak %.5f (%.1f dBFS) rms %.5f (%.1f dBFS)", oldPeak5, 20 * log10(oldPeak5), 0.9 * 0.62 * 5 / 100 * kdmBeat.rms(milliseconds: 20) / kdmBeat.peak, 20 * log10(0.9 * 0.62 * 5 / 100 * kdmBeat.rms(milliseconds: 20) / kdmBeat.peak), newPeak5, 20 * log10(newPeak5), newPeak5 * kdmBeat.rms(milliseconds: 20) / kdmBeat.peak, 20 * log10(newPeak5 * kdmBeat.rms(milliseconds: 20) / kdmBeat.peak)))
print(String(format: "     100 %%: old linear peak %.5f (%.1f dBFS) rms %.5f (%.1f dBFS); new square peak %.5f (%.1f dBFS) rms %.5f (%.1f dBFS)", oldPeak100, 20 * log10(oldPeak100), 0.9 * 0.62 * kdmBeat.rms(milliseconds: 20) / kdmBeat.peak, 20 * log10(0.9 * 0.62 * kdmBeat.rms(milliseconds: 20) / kdmBeat.peak), newPeak100, 20 * log10(newPeak100), newPeak100 * kdmBeat.rms(milliseconds: 20) / kdmBeat.peak, 20 * log10(newPeak100 * kdmBeat.rms(milliseconds: 20) / kdmBeat.peak)))

expect("100 % keyboard forces accent 75, beat 58, subdivision 45", MetronomeGain.keyboardForce(share: 1, level: 100) == 75 && MetronomeGain.keyboardForce(share: 0.6, level: 100) == 58 && MetronomeGain.keyboardForce(share: 0.36, level: 100) == 45)
expect("5 % keyboard forces accent 4, beat 3, subdivision 2", MetronomeGain.keyboardForce(share: 1, level: 5) == 4 && MetronomeGain.keyboardForce(share: 0.6, level: 5) == 3 && MetronomeGain.keyboardForce(share: 0.36, level: 5) == 2)
expect("keyboard force never exceeds 75 or drops under 1", MetronomeGain.levels.allSatisfy { level in [Float(1), 0.6, 0.36, 0.0001].allSatisfy { MetronomeGain.keyboardForce(share: $0, level: level) <= 75 && MetronomeGain.keyboardForce(share: $0, level: level) >= 1 } })
expect("keyboard force rises with level and share", MetronomeGain.keyboardForce(share: 1, level: 50) > MetronomeGain.keyboardForce(share: 1, level: 5) && MetronomeGain.keyboardForce(share: 1, level: 100) > MetronomeGain.keyboardForce(share: 0.6, level: 100) && MetronomeGain.keyboardForce(share: 0.6, level: 100) > MetronomeGain.keyboardForce(share: 0.36, level: 100))

// MARK: Click kinds and shares
expect("click kinds: accent 0, beat 1, subdivision 2", MetronomeClick.accent.rawValue == 0 && MetronomeClick.beat.rawValue == 1 && MetronomeClick.subdivision.rawValue == 2 && MetronomeClick.allCases.map(\.rawValue) == [0, 1, 2])
expect("strong beat is accent, weak beat is beat, between is subdivision", MetronomeClick(strong: true, between: false) == .accent && MetronomeClick(strong: false, between: false) == .beat && MetronomeClick(strong: false, between: true) == .subdivision && MetronomeClick(strong: true, between: true) == .subdivision)
expect("shares: accent 1, beat weak, subdivision weak * between", MetronomeClick.accent.share(weak: 0.6, between: 0.4) == 1 && abs(MetronomeClick.beat.share(weak: 0.6, between: 0.4) - 0.6) < 0.0001 && abs(MetronomeClick.subdivision.share(weak: 0.6, between: 0.4) - 0.24) < 0.0001)

print(failed == 0 ? "ok   metronome checks passed" : "BAD  \(failed) metronome check(s) failed")
exit(failed == 0 ? 0 : 1)
