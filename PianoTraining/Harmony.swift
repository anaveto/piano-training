import Foundation

/// A chord of a progression by its place in the key: "ii7", "♭VImaj7". Small letters are minor chords. Places are counted in the
/// major scale on the tonic, also in minor.
struct Numeral: Hashable {
    let text: String
    /// Letters and semitones above the tonic.
    let letter: Int, semitones: Int
    let type: ChordType
    /// Which note of the chord is the lowest one, 3 the third; nothing for the root.
    var bass: Int?
    /// Beats that it lasts.
    let beats: Int
    /// A dominant before a minor chord whose root lies a fifth below: its 9 and 13 are ♭9 and ♭13 (Mulholland and Hojnacki, Harmony 2, Berklee, "Tensions on secondary dominants").
    private(set) var goesToMinor = false

    /// The same chords, each of them knowing the one after it; after the last one the first comes again.
    static func linked(_ chords: [Numeral]) -> [Numeral] {
        chords.indices.map { index in
            var own = chords[index]
            own.goesToMinor = own.isDominant && own.falls(to: chords[(index + 1) % chords.count]) && chords[(index + 1) % chords.count].isMinor
            return own
        }
    }
    private var kinds: [Int] { type.intervals.map(\.semitones) }
    /// With a major third and a minor seventh.
    var isDominant: Bool { kinds.contains(4) && kinds.contains(10) }
    var isMinor: Bool { kinds.contains(3) && !kinds.contains(4) }
    /// The root of the next chord lies a fifth below.
    func falls(to next: Numeral) -> Bool { (next.semitones - semitones + 12) % 12 == 5 }

    private static let romans = ["i", "ii", "iii", "iv", "v", "vi", "vii"], scale = [0, 2, 4, 5, 7, 9, 11]
    private static let small = ["": "m", "7": "m7", "6": "m6", "9": "m9", "ø7": "m7♭5", "°": "dim", "°7": "dim7", "(maj7)": "m(maj7)"]

    /// "V7", "V7:½" for half a bar, "Imaj7:2" for two; "V/3" with its third as the lowest note.
    init(_ word: String) {
        let parts = word.split(separator: ":").map(String.init), sign = parts[0].first == "♭" ? -1 : parts[0].first == "♯" ? 1 : 0
        text = parts[0]
        beats = parts.count < 2 ? 4 : parts[1] == "½" ? 2 : 4 * Int(parts[1])!
        let halves = parts[0].split(separator: "/"), low = halves.count > 1 ? Int(halves[1]).flatMap { [3, 5, 7].contains($0) ? $0 : nil } : nil
        bass = low
        let name = (low == nil ? parts[0] : String(halves[0])).drop { "♭♯".contains($0) }, roman = String(name.prefix { "ivIV".contains($0) }), rest = String(name.dropFirst(roman.count))
        letter = Self.romans.firstIndex(of: roman.lowercased())!
        semitones = (Self.scale[letter] + sign + 12) % 12
        type = ChordType(rawValue: roman == roman.lowercased() ? Self.small[rest]! : rest)!
    }

    /// A note by its place in the key, as a number: that of the bass, too.
    static func place(_ letter: Int, _ semitones: Int, isMinor: Bool) -> String {
        let own = isMinor ? (letter: (letter + 5) % 7, semitones: (semitones + 9) % 12) : (letter: letter, semitones: semitones), off = (own.semitones - scale[own.letter] + 18) % 12 - 6
        return (off < 0 ? "♭" : off > 0 ? "♯" : "") + "\(own.letter + 1)"
    }

    /// "1 5⁷ 6- 4", as bands in Nashville write it: figures of the chord stand high, so that 5⁷ is no 57. In minor the home chord is 6-, so that the same chords have the same numbers in major and in minor.
    func number(isMinor: Bool) -> String {
        func place(_ letter: Int, _ semitones: Int) -> String { Self.place(letter, semitones, isMinor: isMinor) }
        let name = type.rawValue, kind = name.hasPrefix("dim") ? "°" + name.dropFirst(3) : name.hasPrefix("m") && !name.hasPrefix("maj") ? "-" + name.dropFirst() : name
        let low = bass.flatMap { bass in type.intervals.first { $0.letters + 1 == bass } ?? type.intervals.last }
        let high = String(kind.map { $0.wholeNumberValue.map { Array("⁰¹²³⁴⁵⁶⁷⁸⁹")[$0] } ?? $0 })
        return place(letter, semitones) + high + (low.map { "/" + place((letter + $0.letters) % 7, (semitones + $0.semitones) % 12) } ?? "")
    }

    init(letter: Int, semitones: Int, type: ChordType) { (text, self.letter, self.semitones, self.type, beats) = ("", letter, semitones, type, 4) }

    /// Its root in a key. In the symbols of a progression no root has two signs: it is written on the next letter, G and not F𝄪. Where the place in the key is what is asked, `most` is 2.
    func root(in key: MusicKey, most: Int = 1) -> (letter: Int, alter: Int) {
        let tonic = ((key.sharps * 4) % 7 + 7 + (key.isMinor ? 5 : 0)) % 7, home = ((key.sharps * 7) % 12 + 12 + (key.isMinor ? 9 : 0)) % 12
        return Self.spelled((tonic + letter) % 7, (home + semitones) % 12, most: most)
    }

    /// Its lowest note in a key.
    func low(in key: MusicKey, most: Int = 1) -> (letter: Int, alter: Int) {
        let own = root(in: key, most: most)
        guard let bass, let interval = type.intervals.first(where: { $0.letters + 1 == bass }) ?? type.intervals.last else { return own }
        return Self.spelled((own.letter + interval.letters) % 7, (Sheet.Pitch(step: own.letter, alter: own.alter).key + interval.semitones) % 12, most: 2)
    }

    /// A bass note by its own place in the key, its letter as far from that of the root as it is written: A/C♯, not A/D♭.
    func low(_ letter: Int, _ semitones: Int, in key: MusicKey) -> (letter: Int, alter: Int) {
        let own = root(in: key)
        return Self.spelled((own.letter + letter - self.letter + 14) % 7, (Sheet.Pitch(step: own.letter, alter: own.alter).key + semitones - self.semitones + 24) % 12, most: 2)
    }

    /// A key of the octave on this letter, or on the next one where that would take more signs than `most`.
    static func spelled(_ letter: Int, _ key: Int, most: Int) -> (letter: Int, alter: Int) {
        func alter(_ letter: Int) -> Int { (key - scale[letter] + 18) % 12 - 6 }
        let own = alter(letter)
        if abs(own) <= most { return (letter, own) }
        let next = (letter + own.signum() + 7) % 7
        return (next, alter(next))
    }

    func symbol(in key: MusicKey, most: Int = 1) -> String {
        let (letter, alter) = root(in: key, most: most)
        let name = Music.letters[letter] + ["𝄫", "♭", "", "♯", "𝄪"][alter + 2] + type.rawValue
        guard bass != nil else { return name }
        return name + "/" + Self.name(low(in: key, most: most))
    }
    static func name(_ note: (letter: Int, alter: Int)) -> String { Music.letters[note.letter] + ["♭♭", "♭", "", "♯", "♯♯"][note.alter + 2] }
}

extension Numeral {
    /// Its root and its third and fifth, as the ear takes them: "7M", "2m", "11d".
    var sound: String {
        let name = type.rawValue
        return "\(semitones)" + (name.hasPrefix("dim") || name.hasPrefix("m7♭5") || name == "m9♭5" ? "d" : name.hasPrefix("m") && !name.hasPrefix("maj") ? "m" : "M")
    }
    /// Of a thousand chords in the tunes of Lead sheets so many are these.
    static let inTunes = ["0M": 206, "7M": 177, "2m": 94, "5M": 69, "2M": 53, "9M": 51, "9m": 49, "4M": 31, "0m": 29, "4m": 28, "10M": 28, "5m": 24, "8M": 19, "11M": 18, "3M": 17, "7m": 17, "2d": 10, "1M": 10, "3d": 8, "6d": 7, "4d": 6, "6M": 5, "1d": 5]
    /// How much of those chords these progressions have.
    static func share(of progressions: [Progression]) -> Double { Set(progressions.flatMap(\.chords).map(\.sound)).reduce(0) { $0 + Double(inTunes[$1] ?? 0) } / 1000 }
}

/// A progression that is common in songs or in jazz.
struct Progression: Identifiable {
    enum Group: String, CaseIterable { case first = "First steps", major = "Songs in major", minor = "Songs in minor", blues = "Blues", jazz = "Jazz in major", jazzMinor = "Jazz in minor", bass = "With a moving bass", moving = "Into another key" }

    let id: String, name: String?, group: Group
    let chords: [Numeral]
    /// Of a thousand songs, and of a thousand jazz standards, so many have it (tools/count-progressions.py).
    let songs: Int, jazz: Int

    var isMinor: Bool { group == .minor || group == .jazzMinor || chords[0].text.hasPrefix("i") && [.blues, .first, .bass, .moving].contains(group) }
    var bars: Int { chords.map(\.beats).reduce(0, +) / 4 }
    /// Chords that share a bar are joined.
    var title: String {
        var out = "", beats = 0
        for chord in chords {
            out += (out.isEmpty ? "" : beats % 4 == 0 ? " " : "–") + chord.text
            beats += chord.beats
        }
        return out
    }
    /// Its name with its chords, once.
    var label: String { name.map { $0.hasSuffix(title) ? $0 : "\($0): \(title)" } ?? title }
    var isTriads: Bool { chords.allSatisfy { ["", "m", "dim"].contains($0.type.rawValue) } }
    var keys: [MusicKey] { (0..<15).map { MusicKey(rawValue: $0 + (isMinor ? 15 : 0)) } }

    /// How often it comes, against the most frequent one; half for one with two chords in a bar.
    func share(_ source: ChordSource) -> Double {
        let most = Self.most, own = (Double(songs) / Double(most.songs), Double(jazz) / Double(most.jazz))
        return (source == .songs ? own.0 : source == .jazz ? own.1 : own.0 + own.1) * (chords.contains { $0.beats < 4 } ? 0.5 : 1)
    }
    private static let most = (songs: all.map(\.songs).max()!, jazz: all.map(\.jazz).max()!)

    /// Name, if it has one, and chords; in songs of a thousand, in jazz standards of a thousand.
    private static let table = """
        # first
        One chord | I:2 | 0 0
        Two chords: I V | I:2 V:2 | 0 0
        Two chords: I IV | I:2 IV:2 | 0 0
        One minor chord | i:2 | 0 0
        Two minor chords: i iv | i:2 iv:2 | 0 0
        # major
        | I IV V I | 134 0
        | I V IV I | 110 0
        | I IV I V | 131 0
        Four chords | I V vi IV | 78 0
        | vi IV I V | 74 0
        | IV I V vi | 77 0
        | vi IV V I | 80 0
        Fifties | I vi IV V | 55 0
        | I IV vi V | 33 0
        | I iii IV V | 15 0
        | I vi ii V | 25 0
        | IV V iii vi | 11 0
        | I ♭VII IV I | 26 0
        | I V ii IV | 18 0
        Pachelbel's canon | I V vi iii IV I IV V | 1 0
        | IV iv I:2 | 26 0
        # minor
        | i ♭VI ♭VII i | 35 0
        | i ♭VI ♭III ♭VII | 34 0
        | i ♭VII ♭VI ♭VII | 22 0
        | i ♭III ♭VII ♭VI | 12 0
        Andalusian cadence | i ♭VII ♭VI V | 10 0
        | i iv V i | 14 0
        | i iv ♭VII ♭III | 14 0
        | i ♭VI iv V | 5 0
        Circle of fifths | i iv ♭VII ♭III ♭VI ii° V i | 0 0
        # blues
        Twelve bars | I7:4 IV7:2 I7:2 V7 IV7 I7 V7 | 4 3
        Quick change | I7 IV7 I7:2 IV7:2 I7:2 V7 IV7 I7 V7 | 1 3
        Jazz blues | I7 IV7 I7:2 IV7:2 I7 VI7 ii7 V7 I7:½ VI7:½ ii7:½ V7:½ | 0 1
        Minor blues | i7:4 iv7:2 i7:2 ♭VI7 V7 i7 V7 | 0 2
        # jazz
        | ii7 V7 Imaj7:2 | 41 743
        | ii7:½ V7:½ Imaj7 | 41 743
        | iii7 VI7 ii7 V7 | 2 234
        Turnaround | Imaj7 vi7 ii7 V7 | 6 132
        | Imaj7 VI7 ii7 V7 | 3 115
        | v7 I7 IVmaj7:2 | 4 249
        | II7:2 ii7 V7 Imaj7:2 | 1 213
        | vi7 II7 ii7 V7 | 1 142
        Rhythm changes, middle | III7:2 VI7:2 II7:2 V7:2 | 0 53
        Rhythm changes, beginning | I6:½ VI7:½ ii7:½ V7:½ iii7:½ VI7:½ ii7:½ V7:½ | 0 13
        Backdoor | iv7 ♭VII7 Imaj7:2 | 1 57
        | viiø7 III7 vi7:2 | 0 137
        | ♯ivø7 VII7 iii7 VI7 ii7 V7 Imaj7:2 | 0 26
        | Imaj7 ♭iii°7 ii7 V7 | 0 49
        | Imaj7 ♯i°7 ii7 V7 | 0 45
        Tritone substitution | ii7 ♭II7 Imaj7:2 | 0 33
        Coltrane changes | Imaj7:½ ♭III7:½ ♭VImaj7:½ VII7:½ IIImaj7:½ V7:½ Imaj7 | 0 1
        # jazzMinor
        | iiø7 V7♭9 i7:2 | 0 376
        | iiø7:½ V7♭9:½ i7 | 0 376
        | iv7 ♭VII7 ♭IIImaj7:2 | 5 42
        | iv7 ♭VII7 ♭IIImaj7 ♭VImaj7 iiø7 V7♭9 i7:2 | 0 10
        | ♭VI7 V7♭9 i7:2 | 2 105
        | i7 viø7 iiø7 V7♭9 | 0 5
        Falling inner line | i i(maj7) i7 i6 | 1 36
        Dorian | i7 IV7 | 6 41
        # bass
        | I V/3 vi IV | 7 0
        | I V/3 vi V | 5 0
        | I Imaj7/7 vi:2 | 10 0
        | IV I/3 ii V | 4 0
        | I I/3 IV V | 3 0
        | IV I/5 V I | 1 0
        | I IV V7/7 I/3 | 0 0
        Falling bass | I V/3 vi I/5 IV I/3 ii V | 0 0
        Rising bass | I I7/3 IV ♯iv°7 I/5 VI7 ii7 V7 | 0 0
        | i ♭VII/3 ♭III:2 | 3 0
        Falling bass in minor | i i7/7 ♭VI V | 0 0
        | i v/3 iv/3 V | 0 0
        | iv i/5 V i | 0 0
        # moving
        To the fifth | I IV V I vi II7 V:2 | 0 0
        To the fourth | I V I I7 IV:2 | 0 0
        To the relative minor | I IV I III7 vi:2 | 0 0
        To the relative major | i iv i ♭VII7 ♭III:2 | 0 0
        A half step up | I IV V ♭VI7 ♭II:2 | 0 0
        A whole step up | I IV V VI7 II:2 | 0 0
        A whole step down | Imaj7:2 i7 IV7 ♭VIImaj7:2 | 0 0
        A minor third up | ii7 V7 Imaj7 iv7 ♭VII7 ♭IIImaj7:2 | 0 0
        A major third up | Imaj7:2 ♯ivø7 VII7 IIImaj7:2 | 0 0
        """

    static let all: [Progression] = {
        var group = Group.major, out: [Progression] = []
        let groups: [String: Group] = ["first": .first, "major": .major, "minor": .minor, "blues": .blues, "jazz": .jazz, "jazzMinor": .jazzMinor, "bass": .bass, "moving": .moving]
        for line in table.split(separator: "\n") {
            let parts = line.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count > 1 else { group = groups[String(parts[0].dropFirst(2))]!; continue }
            let numbers = parts.count > 2 ? parts[2].split(separator: " ").compactMap { Int($0) } : []
            out.append(Progression(id: parts[1].replacingOccurrences(of: " ", with: "-").replacingOccurrences(of: ":", with: "*"), name: parts[0].isEmpty ? nil : parts[0], group: group,
                                   chords: Numeral.linked(parts[1].split(separator: " ").map { Numeral(String($0)) }), songs: numbers.first ?? 0, jazz: numbers.last ?? 0))
        }
        return out
    }()
    static let named = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
    /// How hard each is to keep in mind: so many different chords, and two more for chords of four notes.
    static let sizes = Dictionary(uniqueKeysWithValues: all.map { ($0.id, Set($0.chords.map(\.text)).count + ($0.isTriads ? 0 : 2)) })
    /// The most frequent ones first; those of one group that nothing counted as they are listed.
    static func order(_ source: ChordSource) -> [Progression] {
        all.enumerated().sorted { ($1.element.share(source), $0.offset) < ($0.element.share(source), $1.offset) }.map(\.element)
    }
    /// How hard each is in the automatic mode: one chord and two, then the frequent ones; chords of three notes before those of four.
    static func ladder(_ source: ChordSource) -> [(progression: Progression, level: Double)] {
        let first = all.filter { $0.group == .first }, others = order(source).filter { $0.group != .first }
        return first.enumerated().map { ($0.element, 0.4 * Double($0.offset) - 2.5) }
            + others.enumerated().map { ($0.element, 0.3 * Double($0.offset) + 0.1 * Double($0.element.chords.count) + ($0.element.isTriads ? 0 : $0.element.isMinor ? 2.5 : 2)) }
    }
}

/// The settings of Progressions.
struct Harmony: Codable, Equatable {
    /// What is seen while it is played. The notes come up after each chord.
    enum Shown: String, Codable, CaseIterable { case notes = "Notes", symbols = "Chord symbols", numerals = "Numerals" }
    enum Pattern: String, Codable, CaseIterable { case held = "Held", quarters = "Quarter notes", charleston = "Charleston", broken = "Broken" }

    var progressions: Set = ["I-V-vi-IV"]
    var voicings: Set = [Voicing.close]
    var keys = MusicKey.major.union(MusicKey.minor)
    var order = Technique.Order.fourths
    var shown = Shown.symbols
    var pattern = Pattern.held
    /// Accompaniments that were taken from pieces, and which of them the left hand plays instead of the bass note.
    var own: [Accompaniment] = []
    var chosenOwn: String?
    /// No beat: each chord waits for its keys, and the last one found, the next exercise comes. Only what has the left hand of a piece is played with the metronome all the same.
    var isFree = true
    /// Quarter notes a minute; how often a short progression comes in each exercise.
    var tempo = 80
    var rounds = 2
    /// Milliseconds off the beat that are still green.
    var timing = 120
    /// The automatic mode: only what is chosen; before a new one; quarter notes a minute at the most;
    /// per cent by which that changes, and of the firm exercises that come with only the numerals or in another pattern.
    var chosen = false
    var oneKey = true
    var practice = PracticeRound.free
    var most = 120
    /// The app goes no slower by itself, in beats a minute; 0: no limit of its own.
    var slowest = 0
    var step = 5
    var varied = 50
    /// 1 5 6- 4 in place of I V vi IV.
    var numbers = false
    /// The styles that were chosen (Styles.swift). The app plays drums in them, and in those of Lead sheets, so loud, in per cent.
    var rhythms: Set<String> = []
    var drums = true
    var drumming = 60

    /// Those chosen by hand come in free tempo, but for the styles among them.
    var waits: Bool { isFree && !fitting.contains { $0.id == chosenOwn } && (rhythms.isEmpty || groups.contains(where: isFree)) }
    /// Of an item, or of the name of what is pushed: a style and the left hand of a piece are rhythms, and keep their beat.
    func isFree(_ name: String) -> Bool { isFree && !name.contains("~own.") && Self.style(String(name.prefix { $0 != "~" })) == nil }
    /// Something of it has a beat.
    func hasBeat(_ isAutomatic: Bool) -> Bool { !isFree || !rhythms.isEmpty || (isAutomatic ? !chosen || !fitting.isEmpty : !waits) }
    /// Those of a bar in 4/4.
    var fitting: [Accompaniment] { own.filter { $0.ticks == 1920 } }

    /// "I-V-vi-IV:close", as they are listed.
    var groups: [String] {
        var met: Set<String> = []
        return Progression.all.filter { progressions.contains($0.id) }.flatMap { own in
            Voicing.allCases.filter { voicings.contains($0) && $0.suits(own) }.map { "\(own.id):\($0.rawValue)" } + Style.all.filter { rhythms.contains($0.id) && $0.suits(own) }.map { "\(own.id):\($0.id)" }
        }.filter { met.insert(Self.same[$0] ?? $0).inserted }
    }

    /// Those that are played with the same keys as another one, which comes instead (tools/check-same.swift finds them).
    static let same = [
        "I*2:left": "I*2:position", "i*2:left": "i*2:position", "i*2:root": "I*2:root", "I-I/3-IV-V:root": "I-iii-IV-V:root",
        "Imaj7-vi7-ii7-V7:root": "I-vi-ii-V:root", "Imaj7-VI7-ii7-V7:root": "I-vi-ii-V:root", "i7-viø7-iiø7-V7♭9:root": "I-vi-ii-V:root",
        "Imaj7*2-i7-IV7-♭VIImaj7*2:root": "II7*2-ii7-V7-Imaj7*2:root", "i-v/3-iv/3-V:root": "i-♭VII-♭VI-V:root", "i-i7/7-♭VI-V:root": "i-♭VII-♭VI-V:root",
        "iiø7*½-V7♭9*½-i7:root": "ii7*½-V7*½-Imaj7:root", "iiø7-V7♭9-i7*2:root": "ii7-V7-Imaj7*2:root", "Imaj7-VI7-ii7-V7:shell": "Imaj7-vi7-ii7-V7:shell",
        "Imaj7-VI7-ii7-V7:fourths": "iii7-VI7-ii7-V7:fourths", "ii7-♭II7-Imaj7*2:upper": "ii7-V7-Imaj7*2:upper", "ii7-♭II7-Imaj7*2:left": "ii7-♭II7-Imaj7*2:position",
    ]

    /// Everything once.
    var list: [(progression: Progression, voicing: Voicing, style: Style?, key: MusicKey)] {
        groups.flatMap { group in
            let (progression, voicing) = Self.split(group)!, open = Set(progression.keys), style = Self.style(group)
            // The keys of a progression in minor are those in minor, if there are any among the chosen ones, else those with the same signature.
            let own = keys.intersection(open), all = own.isEmpty ? Set(keys.map(\.relative)) : own
            return order.sorted(Array(all), minor: progression.isMinor).map { (progression, voicing, style, $0) }
        }
    }

    /// One of those that are chosen by hand, with all its keys, in the record of the speeds by all that its notes depend on.
    struct Work {
        let id: String, progression: Progression, voicing: Voicing, style: Style?
        var keys: [Int]
        /// Where it stands on the way to the tempo that is set; nothing when it is put away. `anyway`: it comes all the same, without those that were played so already.
        @MainActor func climb(_ tempo: Int, least: Int = 0, anyway: Set<String>? = nil, reads: Bool = true, _ push: Push) -> Climb? {
            let start = min(push.firstTempo, tempo)
            return Speeds.shared.climb(id, keys, start: start, upTo: tempo, least: least, reads: reads, push) ?? anyway.flatMap { Speeds.shared.climb(anyway: id, keys, start: start, most: tempo, limit: tempo, least: least, had: $0, push) }
        }
    }
    var works: [Work] {
        let left = fitting.first { $0.id == chosenOwn }
        var out: [Work] = []
        for (progression, voicing, style, key) in list {
            // A style has its own way for both hands.
            let way = style != nil ? "\(Pattern.held)" : voicing == .close ? left.map { "own.\($0.id)" } ?? "\(pattern)" : "\(pattern)"
            let id = "set/\(progression.id):\(style?.id ?? voicing.rawValue)/\(way)/\(rounds)"
            if out.last?.id == id { out[out.count - 1].keys.append(key.rawValue) } else { out.append(Work(id: id, progression: progression, voicing: voicing, style: style, keys: [key.rawValue])) }
        }
        return out
    }

    /// All items of the automatic mode, "I-V-vi-IV:close:7", the last number the key: the frequent ones and the easy voicings first, each in the keys in which
    /// most songs have it. A voicing that is one step harder comes where one that half as many songs have would; one chord and two before all others.
    func items(_ source: ChordSource = .both) -> [String] {
        let every = chosen && !groups.isEmpty ? Set(groups) : nil
        var all: [(level: Double, item: String)] = []
        for own in Progression.all {
            // The styles after the ways to lay out a chord, each with the progressions of its songs.
            let ways = Voicing.allCases.filter { $0.suits(own) }.map { (id: $0.rawValue, level: $0.level) } + Style.all.filter { every != nil || $0.progressions.contains(own.id) }.map { (id: $0.id, level: $0.level) }
            for way in ways {
                let group = "\(own.id):\(way.id)"
                guard every?.contains(group) ?? (Self.same[group] == nil) else { continue }
                let open = own.keys.filter { !chosen || keys.contains($0) || keys.contains($0.relative) && keys.isDisjoint(with: own.keys) }
                for key in open.isEmpty ? own.keys : open { all.append((way.level - log2(Together.share(own, in: key, source) * Together.spelled(key)) - (own.group == .first ? 1 : 0), "\(group):\(key.rawValue)")) }
            }
        }
        return all.enumerated().sorted { ($0.element.level, $0.offset) < ($1.element.level, $1.offset) }.map(\.element.item)
    }

    /// Of "I-V-vi-IV:close", also with a key behind it; of "I-V-vi-IV:country" how the chords of the style lie.
    static func split(_ item: String) -> (progression: Progression, voicing: Voicing)? {
        let parts = item.split(separator: ":").map(String.init)
        guard parts.count > 1, let progression = Progression.named[parts[0]], let voicing = Voicing(rawValue: parts[1]) ?? Style.named[parts[1]]?.voicing else { return nil }
        return (progression, voicing)
    }
    /// The style in the place of the voicing.
    static func style(_ item: String) -> Style? { item.split(separator: ":").dropFirst().first.flatMap { Style.named[String($0)] } }
    static func key(_ item: String) -> MusicKey? { item.split(separator: ":").dropFirst(2).first.flatMap { Int($0) }.map(MusicKey.init) }
    /// Asked for every progression in every key at each step: so without taking the words apart.
    static func group(_ item: String) -> String {
        guard let first = item.utf8.firstIndex(of: 58), let second = item.utf8[item.utf8.index(after: first)...].firstIndex(of: 58) else { return item }
        return String(item[..<second])
    }
    /// Which chord of its round a progression has at a tick, twice its number, so that two of them are never neighbours. The way home at the end is one more.
    static func place(_ item: String, _ tick: Int, rounds: Int) -> Int? {
        guard let (progression, _) = split(item) else { return nil }
        let whole = style(item)?.ticks ?? 1920, lengths = progression.chords.map { whole * $0.beats / 4 }, round = lengths.reduce(0, +)
        guard round > 0, tick < round * (progression.bars <= 4 ? max(1, rounds) : 1) else { return 2 * lengths.count }
        return 2 * (lengths.indices.last { lengths[..<$0].reduce(0, +) <= max(0, tick) % round } ?? 0)
    }

    static func name(_ item: String) -> String? {
        guard let (progression, voicing) = split(item) else { return nil }
        let way = style(item)?.name ?? voicing.name
        return "\(progression.name ?? progression.title)\(key(item).map { " in \($0.name)" } ?? ""), \(way.prefix(1).lowercased())\(way.dropFirst())"
    }

    /// How fast it is against the first ones.
    static func pace(_ group: String) -> Double {
        guard let (progression, voicing) = split(group) else { return 1 }
        return (style(group)?.pace ?? voicing.pace) * (progression.chords.contains { $0.beats < 4 } ? 0.7 : 1)
    }
}

extension Technique.Order {
    /// By the tonics, from C on.
    func sorted(_ keys: [MusicKey], minor: Bool) -> [MusicKey] { sorted(keys, Material.named[minor ? "minor" : "major"]!) }
}

/// A progression as an exercise: the notes, and what is written above them.
struct HarmonyExercise {
    let progression: Progression, voicing: Voicing, key: MusicKey
    let sheet: Sheet
    /// Where each chord begins, in ticks, its symbol, its numeral, and which form it has if there are several.
    let symbols: [(tick: Int, name: String, numeral: String, form: String)]
    /// What may be added to each.
    let tensions: [(tick: Int, keys: Set<Int>)]
    /// Where the left hand has the bass notes, which have their place (`BassLine`).
    let basses: BassLine.Left?
    /// Where only the bass note of each chord is played: its symbol and its tones.
    let chordal: [(tick: Int, name: String, keys: Set<Int>)]
    /// The roots, for the app to play: key, beginning and end.
    let bass: [(key: Int, start: Int, end: Int)]
    /// In a style: what the hands do, and the drums.
    let style: Style?, drums: [Style.Beat]
    /// In which positions each chord can lie, where they come close to one another; none in a style, which has places of its own for the hands.
    let positions: [Positions]
    /// Where the first chord does not begin on its root: "right hand from B up". It stands under its symbol, and that position is judged.
    let begins: String?

    /// `start`: which form the first chord takes. A short one comes several times, and all ends on the tonic, or in the key it goes to. `isFree`: without a beat a chord is struck once,
    /// however many bars it has, and one chord alone does not come again.
    init?(_ progression: Progression, _ voicing: Voicing, in key: MusicKey, tempo: Int, rounds: Int = 2, pattern: Harmony.Pattern = .held, own accompaniment: Accompaniment? = nil, start: Int = 0, isFree: Bool = false, on room: Room = .whole) {
        let chords = Self.chords(progression, rounds, endsHome: false, isFree: isFree), bars = Self.bars(chords)
        guard var first = voicing.voiced(progression.chords + [chords.last!], in: key, start: start, bars: Self.bars(progression.chords + [chords.last!]), round: progression.chords.count, on: room) else { return nil }
        begins = voicing.begins(first[0], progression.chords[0], in: key)
        // The bass as one line, the same in each round.
        let once = progression.chords + [chords.last!], inBars = Self.bars(once), isLone = [.root, .close, .guide].contains(voicing)
        func line(_ chords: [Numeral], under staves: ClosedRange<Int>, on keys: ClosedRange<Int>, middle: Int) -> [Sheet.Pitch] {
            BassLine.line(chords.map { let own = $0.low(in: key); return Sheet.Pitch(step: own.letter, alter: own.alter) },
                          under: once.indices.map { index in once.indices.filter { inBars[$0].overlaps(inBars[index]) }.flatMap { first[$0][staves].joined().map(\.key) }.min() ?? 128 }, on: keys, middle: middle, round: progression.chords.count)
        }
        if isLone, room.isWhole { for (index, own) in line(once, under: 0...0, on: BassLine.keys, middle: 45).enumerated() { first[index][1] = [own] } }
        let played = line(once, under: 0...1, on: 28...50, middle: 39)
        basses = accompaniment == nil ? voicing.basses : nil
        // Each round has the same notes.
        let voiced = chords.indices.map { index in index == chords.count - 1 && chords.last!.text != progression.chords.last!.text ? first.last! : first[index % progression.chords.count] }
        (self.progression, self.voicing, self.key, style, drums) = (progression, voicing, key, nil, [])
        var sheet = Sheet(), symbols: [(Int, String, String, String)] = [], tensions: [(Int, Set<Int>)] = [], bass: [(Int, Int, Int)] = [], positions: [Positions] = [], tick = 0
        (sheet.tempo, sheet.isMinor) = (tempo, key.isMinor)
        let ways = voicing.ways(chords, in: key)
        for (index, (chord, hands)) in zip(chords, voiced).enumerated() {
            symbols.append((tick, chord.symbol(in: key), chord.text, voicing.shown(hands, chord, in: key)))
            tensions.append((tick, Voicing.tensions(chord, in: key)))
            if !voicing.near.isEmpty { positions.append(.init(tick: tick, staves: voicing.near, forms: voicing.positions(hands, chord, in: key), isNamed: index == 0 && begins != nil, way: ways[index])) }
            bass.append(((index == chords.count - 1 && chord.text != progression.chords.last!.text ? played.last! : played[index % progression.chords.count]).key, tick, tick + 480 * chord.beats))
            // The hand that has the chord; roots are held.
            let own = hands[0].isEmpty ? 1 : 0
            for part in 0..<max(1, chord.beats / 4) {
                let ticks = min(1920, 480 * chord.beats)
                if tick % 1920 == 0 {
                    var bar = Sheet.Bar(voices: [Sheet.Voice(staff: 0), Sheet.Voice(staff: 1)])
                    if sheet.bars.isEmpty { (bar.sharps, bar.time) = (key.sharps, Sheet.Time()) }
                    sheet.bars.append(bar)
                }
                for staff in 0...1 {
                    let events = staff == 1 && accompaniment != nil ? accompaniment!.events(chord, in: key, ticks: ticks, under: chords.indices.filter { bars[$0].overlaps(bars[index]) }.flatMap { voiced[$0][0].map(\.key) }.min() ?? 127) : hands[staff].isEmpty ? [Sheet.Event(length: Sheet.Length(type: ticks == 1920 ? 0 : 2))] : staff == own || voicing == .spread || voicing == .drop2
                        ? Self.events(hands[staff], ticks, pattern, isTied: isFree && part + 1 < chord.beats / 4) : Self.events(hands[staff], ticks, .held, isTied: part + 1 < chord.beats / 4)
                    sheet.bars[sheet.bars.count - 1].voices[staff].events += events
                }
                tick += ticks
            }
        }
        (self.sheet, self.symbols, self.tensions, self.bass, self.positions) = (sheet, symbols, tensions, bass, positions)
        chordal = voicing == .root ? zip(symbols, chords).map { ($0.0, $0.1, Voicing.keys($1, in: key)) } : []
    }

    /// The chords as they are played: a short progression several times, and the way home where it does not end there; `endsHome`: the home chord once more in any case.
    private static func chords(_ progression: Progression, _ rounds: Int, endsHome: Bool, isFree: Bool = false) -> [Numeral] {
        var chords = Array(repeating: progression.chords, count: progression.bars > 4 || isFree && Set(progression.chords.map(\.text)).count == 1 ? 1 : max(1, rounds)).flatMap { $0 }
        if endsHome || progression.group != .moving, endsHome || chords.last!.semitones != 0 || chords.last!.bass != nil {
            let home = progression.group == .moving ? progression.chords.last!.text : progression.chords.first { $0.semitones == 0 && $0.beats % 4 == 0 && $0.bass == nil }?.text ?? progression.chords.first { $0.semitones == 0 && $0.bass == nil }?.text
                ?? (progression.isTriads ? progression.isMinor ? "i" : "I" : progression.isMinor ? "i7" : "Imaj7")
            chords.append(Numeral(home))
        }
        return chords
    }

    /// The same chords in a style, whose rhythm goes through all bars; the last one has the home chord, held.
    init?(_ progression: Progression, _ style: Style, in key: MusicKey, tempo: Int, rounds: Int = 2, start: Int = 0) {
        guard style.suits(progression) else { return nil }
        let chords = Self.chords(progression, rounds, endsHome: true), whole = style.ticks
        var changes: [Style.Change] = [], symbols: [(Int, String, String, String)] = [], tick = 0
        for chord in chords {
            symbols.append((tick, chord.symbol(in: key), chord.text, ""))
            // In each metre four beats of the table are a bar.
            for part in 0..<max(1, chord.beats / 4) {
                let ticks = chord.beats < 4 ? whole * chord.beats / 4 : whole
                changes.append((tick + part * whole, tick + part * whole + ticks, chord, chord.low(in: key)))
            }
            tick += whole * chord.beats / 4
        }
        let count = tick / whole
        guard let own = style.bars(changes, count: count, in: key, start: start, endsHeld: true) else { return nil }
        var sheet = Sheet()
        (sheet.tempo, sheet.isMinor) = (tempo, key.isMinor)
        sheet.bars = (0..<count).map { Sheet.Bar(voices: [Sheet.Voice(staff: 0, events: own.hands[0][$0]), Sheet.Voice(staff: 1, events: own.hands[1][$0])]) }
        (sheet.bars[0].sharps, sheet.bars[0].time) = (key.sharps, style.metre.time)
        if style.isSwung { sheet.bars[0].swing = 8 }
        (self.progression, voicing, self.key, self.style, begins) = (progression, style.voicing, key, style, nil)
        // On the held chord at the end there is one stroke of the drums.
        (self.sheet, self.symbols, bass, positions) = (sheet, symbols, own.bass, [])
        (drums, chordal, basses) = (own.drums.filter { $0.tick <= tick - whole }, [], style.basses)
        tensions = symbols.indices.map { (symbols[$0].0, Voicing.tensions(chords[$0], in: key)) }
    }

    /// One or the other, where it lies on these keys.
    static func lying(_ progression: Progression, _ voicing: Voicing, _ style: Style?, in key: MusicKey, tempo: Int, rounds: Int, pattern: Harmony.Pattern = .held, own: Accompaniment? = nil, start: Int, isFree: Bool = false, on room: Room) -> HarmonyExercise? {
        guard let style else { return HarmonyExercise(progression, voicing, in: key, tempo: tempo, rounds: rounds, pattern: pattern, own: own, start: start, isFree: isFree, on: room) }
        return HarmonyExercise(progression, style, in: key, tempo: tempo, rounds: rounds, start: start).flatMap { room.fits($0.sheet.ends($0.sheet.bars.indices)) ? $0 : nil }
    }

    /// The bars in which each chord stands.
    static func bars(_ chords: [Numeral]) -> [ClosedRange<Int>] {
        var beat = 0
        return chords.map { chord in defer { beat += chord.beats }; return beat / 4...(beat + max(1, chord.beats) - 1) / 4 }
    }

    private static func events(_ pitches: [Sheet.Pitch], _ ticks: Int, _ pattern: Harmony.Pattern, isTied: Bool = false) -> [Sheet.Event] {
        func event(_ own: [Sheet.Pitch], _ type: Int, _ dots: Int = 0) -> Sheet.Event { Sheet.Event(pitches: own, length: Sheet.Length(type: type, dots: dots)) }
        let whole = ticks == 1920
        switch pattern {
        case .held: return [event(isTied ? pitches.map { var own = $0; own.isTied = true; return own } : pitches, whole ? 1 : 2)]
        case .quarters: return (0..<ticks / 480).map { _ in event(pitches, 4) }
        case .charleston: return [event(pitches, 4, 1), event(pitches, 8)] + (whole ? [event([], 2)] : [])
        case .broken:
            guard pitches.count > 1 else { return [event(pitches, whole ? 1 : 2)] }
            let way = pitches.count == 2 ? [0, 1] : pitches.count == 3 ? [0, 2, 1, 2] : [0, 1, 2, 3, 2, 1, 2, 3]
            return (0..<ticks / 240).map { event([pitches[way[$0 % way.count]]], 8) }
        }
    }
}
