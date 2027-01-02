import Foundation

/// The settings of Notes and chords by ear besides single notes, and of Playing by ear, where something is heard and played back, of Transposing by ear (Shift.swift), where it is played in another key, and of Theory (Theory.swift), where a written question is answered on the keys.
struct Quiz: Codable, Equatable {
    /// The training that asks, by its name in `Subject`.
    enum Place: String, Codable { case notes, byEar, shift, theory }
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case side, interval, degree, chord, mode, melody, voices, bass, progression
        // Real music, whole tunes phrase by phrase (Recall.swift).
        case whole, roots, backed, hands
        // Heard in one key, played in another (Shift.swift).
        case familiar, phrase, memory, bassed, chorded, row, both, song
        case name, staff, signature, above, place, numeral, scale, cadence, tones, figures, tune, far, clef
        // Fifths.swift.
        case circle
        // Of real pieces (Examples.swift).
        case made, leads, home, ending, foreign, moved
        // Of tunes with chord symbols (SongExamples.swift).
        case chart, aims, suits, returns, built, section
        // What the hand has to do on the page (SignExamples.swift).
        case goes, ornament, sign, word, repeats
        // Several chords in a tune (SongExamples.swift).
        case onward, between
        // Several bars, and whole pieces (PieceExamples.swift).
        case chain, carry, pattern, swap, modal, modern, subject, long
        static let theory = Array(allCases.dropFirst(21))
        static func all(in place: Place) -> [Kind] { allCases.filter { $0.place == place } }
        var id: String { rawValue }
        var isTheory: Bool { Self.theory.contains(self) }
        /// Each of its items is a tune.
        var isWhole: Bool { [.whole, .roots, .backed].contains(base) }
        var isShift: Bool { Self.bases[self] != nil }
        /// How it goes: what is played in another key goes as in its own one.
        var base: Kind { Self.bases[self] ?? self }
        private static let bases: [Kind: Kind] = [.familiar: .melody, .phrase: .melody, .memory: .whole, .bassed: .roots, .chorded: .backed, .row: .progression, .both: .hands, .song: .backed]
        var isExample: Bool { [.made, .leads, .home, .ending, .foreign, .moved, .goes, .ornament, .sign, .word, .chain, .carry, .pattern, .modal, .modern, .subject, .long].contains(self) || isSong }
        var isSong: Bool { [.chart, .aims, .suits, .returns, .built, .section, .repeats, .onward, .between, .swap].contains(self) }
        /// The answers stand there in words, to be tapped.
        var isTapped: Bool { [.made, .ending, .foreign].contains(self) }
        /// It has a tempo and lengths, and is judged as Sight reading is; what is played in one's own way, or in another key than it was heard in, is not.
        var hasBeat: Bool { [.melody, .mode, .bass, .voices, .progression].contains(self) }
        /// What is short is heard in Notes and chords by ear, a tune in Playing by ear.
        var place: Place { isTheory ? .theory : isShift ? .shift : [.melody, .whole, .roots, .backed, .hands].contains(self) ? .byEar : .notes }
        /// The three things that Theory asks, which are learned and judged apart.
        enum Part: String, CaseIterable { case play = "Play what is named", find = "Find it in real pieces", lead = "Lead it on" }
        var part: Part? { !isTheory ? nil : [.made, .home, .ending, .foreign, .moved, .chart, .returns, .built, .section, .sign, .word, .chain, .pattern, .swap, .modal, .modern, .subject, .long].contains(self) ? .find : [.leads, .tune, .aims, .goes, .repeats, .onward, .between, .carry].contains(self) ? .lead : .play }
        var title: String { ["side": "Higher or lower", "voices": "Two voices at once", "mode": "Scales and modes", "name": "Names of the keys", "staff": "Notes on the staff", "interval": "Intervals", "degree": "Scale degrees", "chord": "Chords", "melody": "Melodies", "bass": "Bass lines", "progression": "Progressions",
                                    "whole": "Whole tunes", "roots": "Whole tunes with their bass", "backed": "Whole tunes with chords", "hands": "Real pieces with both hands",
                                    "familiar": "Known tunes in another key", "phrase": "New phrases in another key", "memory": "Whole tunes in every key", "bassed": "Tunes with bass in another key", "chorded": "Tunes with chords in another key",
                                    "row": "Chords in another key", "both": "Both hands in another key", "song": "Songs higher or lower",
                                    "signature": "Key signatures", "above": "Intervals above and below a note", "place": "Scale degrees", "numeral": "Roman numerals", "scale": "Scales and modes", "cadence": "Cadences",
                                    "tones": "Guide tones, relatives, substitutes", "figures": "Figured bass", "tune": "Harmonising tunes",
                                    "far": "Notes far from the staff", "clef": "Other clefs", "circle": "Keys on the circle of fifths",
                                    "made": "Chords in real pieces", "leads": "Where chords lead", "home": "Keys of real pieces", "ending": "Phrase endings", "foreign": "Notes outside the chord", "moved": "Changes of key",
                                    "chart": "Chords in songs", "aims": "Where ii–V leads", "suits": "Scales for chords outside the key", "returns": "Where a part begins", "built": "The form of a tune", "section": "Which part it is",
                                    "goes": "Notes that want to go on", "ornament": "Ornaments", "sign": "Signs", "word": "Words on the page", "repeats": "Repeats and jumps",
                                    "onward": "Going on with several chords", "between": "A dominant in between",
                                    "chain": "Chains of chords", "carry": "Carrying a chain or a pattern on", "pattern": "Patterns higher or lower", "swap": "Chords with a task", "modal": "Scales of whole passages",
                                    "modern": "New harmony", "subject": "Fugues, inventions, canons", "long": "Long forms"][rawValue]! }
        var details: String {
            ["side": "two notes: is the second one higher, lower or the same", "voices": "two lines together, first side by side, then each its own way", "mode": "one after the other up to the octave, from major to the blues scale", "name": "as F♯ or B♭, in any octave",
             "staff": "one written note on the lines and between them, treble and bass clef", "interval": "two notes, up, down or together", "degree": "one note after a cadence that gives the key", "chord": "the kind and which note is the lowest",
             "melody": "a phrase of a tune, longer and harder step by step", "bass": "the lowest notes of a progression", "progression": "its chords, in any position",
             "whole": "phrase by phrase, then in a row, then all of it from memory", "roots": "a tune that is known, its bass notes under it", "backed": "a tune that is known, the left hand your own way", "hands": "one bar to four, both hands, in your own way",
             "familiar": "the beginning of a tune, with the same five fingers", "phrase": "up to an octave wide, longer and harder step by step", "memory": "up to an octave wide, from memory, each time in another key", "bassed": "four or eight bars, the bass note under each chord",
             "chorded": "four or eight bars, first with I and V, then with IV", "row": "from V–I to whole progressions", "both": "two bars of a real piece, then four", "song": "as a singer asks for it, as a whole step lower",
             "signature": "the tonic of a signature, and the signs of a key in their order", "above": "as a minor sixth below D♭", "place": "as ♭6 in E♭ major", "numeral": "as V7/ii in A♭ major; with figures, as V6/5, over the right lowest note",
             "scale": "from the tonic up to the octave", "cadence": "two or three chords, in any position", "tones": "third and seventh, the relative key, the tritone substitute", "figures": "the chord over a bass note", "tune": "chords that fit the notes of a tune",
             "far": "one written note on ledger lines, in the octave in which it is written", "clef": "one written note in the alto, tenor or soprano clef",
             "circle": "the major and the minor key of a place, relative and neighbouring keys, their sharps and flats",
             "made": "the chord that coloured notes make, broken or spread out", "leads": "the chord that follows a dominant", "home": "the tonic of a passage", "ending": "how a phrase comes to rest", "foreign": "what a note does that is not in its chord", "moved": "the key in which a passage ends",
             "chart": "the place of a chord symbol in the key", "aims": "the chord that both prepare", "suits": "what goes with a chord that the key does not have", "returns": "the first part again, the bridge, the chorus", "built": "as A A B A, over the whole tune",
             "section": "the bridge, or the first part again",
             "goes": "the leading note and the seventh, played on", "ornament": "trills, turns, rolled chords and small notes, played", "sign": "what a sign asks of the hand", "word": "what rit. or dolce asks for", "repeats": "the bar that comes next",
             "onward": "a tune that stops, and its next two or three chords", "between": "two chords of a tune, and the dominant that leads from one to the other",
             "chain": "roots that all move in the same way", "carry": "the next root, or the next notes", "pattern": "bars that come again on other notes", "swap": "substitutes, borrowed and passing chords", "modal": "major, minor, Dorian, Mixolydian and others",
             "modern": "fourths, clusters, whole tones", "subject": "where the second voice begins", "long": "sonatas, dances, rondos and variations"][rawValue]!
        }
    }

    var place = Place.byEar
    var kinds = Set(Kind.all(in: .byEar))
    /// The kinds that there were when this was saved.
    var met = Set(Kind.all(in: .byEar))
    /// Without the automatic mode: only these items; of a kind that none is chosen of, all.
    var chosen: Set<String> = []
    var keys = MusicKey.major.union(MusicKey.minor)
    /// When the first note stands on the staff, of a chord the lowest one, of a progression the first chord. The octave has to be right, too.
    enum First: String, CaseIterable, Codable { case start = "At the very beginning", always = "Always", never = "Never" }
    var first = First.start
    /// What has several notes in a row, a melody too, is heard and then looked for on the keys, without a count-off and a beat. Off: it is counted off and played back in the same beat.
    var isFree = true
    var exact = false
    /// How loud the bass note is that is asked for, and the chord above it (1 to 127).
    var bassLevel = 72, chordLevel = 40
    /// Quarter notes a minute.
    var tempo = 90
    /// Seconds before the question is heard again, and before the next one. After a right answer it sounds once more; after a wrong one the
    /// answer is shown, and the next question follows; else the notes come up after so many misses.
    var spacing = 0.8
    var repeats = false
    var shows = false
    var help = 2
    /// With which step a whole tune of each kind begins, without the automatic mode.
    enum Begin: String, Codable, CaseIterable {
        case left = "Where it was left", listen = "Listening", phrase = "One phrase", more = "Several phrases", all = "All of it"
        func fits(_ step: WholeTune.Step) -> Bool {
            switch self { case .left, .all: false; case .listen: step.form == .listen; case .phrase: step.form != .listen && step.phrases.count == 1; case .more: step.form == .free && step.phrases.count > 1 }
        }
    }
    var begins: [String: Begin] = [:]
    func begin(_ item: String) -> Begin { begins[String(item.prefix { $0 != ":" })] ?? .left }
    /// Transposing by ear: the keys in which it is heard, and how many half steps from there to the key in which it is played; any where none is chosen.
    var heardKeys: Set<MusicKey> = []
    var far: Set<Int> = []
    /// After a mistake it is asked where it was heard, then in the new key again.
    var goesBack = true
    /// The automatic mode: something new is named and shown the first time; only the chosen kinds and keys.
    var showNew = true
    var limited = false

    init(_ place: Place = .byEar) {
        (self.place, kinds, met) = (place, Set(Kind.all(in: place)), Set(Kind.all(in: place)))
        if place == .theory { (spacing, help, repeats, showNew) = (1.2, 1, true, false) }
        // The first mistake leads back to the key in which it was heard.
        if place == .shift { help = 3 }
    }

    var all: [String] { place == .theory ? Self.theory : place == .notes ? Self.short : place == .shift ? Shift.items : Self.tunes }

    /// What Notes and chords by ear asks besides single notes, and what Playing by ear does. Two declarations: of two closures in one the first stood for both.
    private static let short = items.filter { kind($0)?.place == .notes }
    private static let tunes = items.filter { kind($0)?.place == .byEar }

    /// All that can be asked, the easy things first.
    static let items = ranked.map(\.item)
    /// How hard each of them is.
    static let heights = Dictionary(ranked.map { ($0.item, $0.level) }) { one, _ in one }
    private static let ranked: [(level: Double, item: String)] = {
        var all: [(level: Double, item: String)] = [], met: Set<[String]> = []
        for (rank, size) in [12, 7, 4, 2, 1].enumerated() { all.append((-1 + 0.2 * Double(rank), "side:\(size)")) }
        for level in 1...Duet.levels { all.append((3.5 + 1.1 * Double(level), "voices:\(level)")) }
        for (rank, size) in [2, 1, 3, 5, 4, 7, 12, 9, 8, 6, 10, 11, 14, 16, 13, 15].enumerated() {
            for (way, more) in [("u", 0.0), ("d", 1.5)] { all.append((0.4 * Double(rank) + more, "interval:\(way)\(size)")) }
        }
        for (rank, size) in [12, 3, 4, 7, 5, 8, 9, 6, 10, 2, 11, 1, 16, 14, 15, 13].enumerated() { all.append((3 + 0.4 * Double(rank), "interval:t\(size)")) }
        for (rank, degree) in [0, 7, 4, 2, 5, 9, 11].enumerated() { all.append((1 + 0.3 * Double(rank), "degree:major\(degree)")) }
        for (rank, degree) in [0, 7, 3, 2, 5, 8, 10].enumerated() { all.append((2.5 + 0.3 * Double(rank), "degree:minor\(degree)")) }
        for (rank, degree) in [10, 3, 8, 6, 1].enumerated() { all.append((6 + 0.4 * Double(rank), "degree:major\(degree)")) }
        for (rank, degree) in [11, 9, 4, 6, 1].enumerated() { all.append((7 + 0.4 * Double(rank), "degree:minor\(degree)")) }
        for (type, level) in chords { all += turns(type).map { (level + 1.2 * Double($0), "chord:\(type):\($0)") } }
        // Upwards the jazz minor is the melodic one.
        all += Material.all.filter { [.scales, .modes, .pentatonic, .symmetric].contains($0.group) && !["chromatic", "jazz"].contains($0.id) }.map { (2.2 + 0.95 * $0.level, "mode:\($0.id)") }
        for level in 1...Phrase.levels { all.append((1.5 + 0.9 * Double(level), "melody:\(level)")) }
        for (own, _) in Progression.ladder(.both).filter({ $0.progression.group == .first && $0.progression.chords.count > 1 }) {
            all += [(2 + 0.4 * Double(own.chords[1].letter == 4 ? 0 : 1) + (own.isMinor ? 1 : 0), "bass:\(own.id)"), (3 + 0.4 * Double(own.chords[1].letter == 4 ? 0 : 1) + (own.isMinor ? 1 : 0), "progression:\(own.id)")]
        }
        for (rank, own) in Progression.order(.both).filter({ $0.group != .first }).enumerated() where own.chords.count <= 8 {
            // The same chords in another time are nothing new to the ear; and these two sound as ii7-V7-Imaj7 and vi-IV-I-V in another key.
            guard met.insert(own.chords.map(\.text)).inserted, !["iv7-♭VII7-♭IIImaj7*2", "i-♭VI-♭III-♭VII"].contains(own.id) else { continue }
            let level = 0.12 * Double(rank) + 0.4 * Double(own.chords.count)
            all.append((3.5 + level, "progression:\(own.id)"))
            // One that stands still is no line.
            if zip(own.chords, own.chords.dropFirst()).allSatisfy({ $0.semitones != $1.semitones }) { all.append((2 + level, "bass:\(own.id)")) }
        }
        for level in stride(from: 1, through: hands, by: 1) { all.append((6 + 1.1 * Double(level), "hands:\(level)")) }
        for (rank, tune) in WholeTunes.all.enumerated() {
            for (way, more) in [(Kind.whole, 0.0), (.roots, 1), (.backed, 2)] { all.append((5 + more + 0.1 * Double(rank), "\(way.rawValue):\(tune.id)")) }
        }
        return all.enumerated().sorted { ($0.element.level, $0.offset) < ($1.element.level, $1.offset) }.map(\.element)
    }()

    /// The kinds of chords that can be told apart by ear, with how hard they are.
    static let chords: [(type: String, level: Double)] = [
        ("", 1.5), ("m", 1.5), ("dim", 3.2), ("aug", 3.5), ("7", 4), ("sus4", 4.2), ("maj7", 4.3), ("m7", 4.6), ("sus2", 5), ("dim7", 5.5), ("m7♭5", 6), ("6", 6.4), ("add9", 6.6), ("m6", 6.8),
        ("7sus4", 7), ("9", 7.5), ("m(maj7)", 7.6), ("maj9", 7.8), ("m9", 8), ("7♯5", 8.2), ("7♭9", 8.5), ("7♯9", 8.8), ("6/9", 9), ("maj7♯11", 9.2), ("7♯11", 9.5), ("13", 9.7),
        ("9sus4", 9.9), ("m11", 10), ("m9♭5", 10.2), ("maj13", 10.4), ("13♭9", 10.6), ("7♭9♭13", 10.8), ("7♯9♭13", 11), ("maj9♯11", 11.2), ("13♯11", 11.4),
    ]
    /// Which notes may be the lowest. Turned round, some chords are the same as others: Am7 over C is C6, and Am7♭5 Cm6.
    static func turns(_ type: String) -> [Int] { ["", "m", "dim"].contains(type) ? [0, 1, 2] : ["7", "maj7", "m(maj7)"].contains(type) ? [0, 1, 2, 3] : ["m7", "m7♭5"].contains(type) ? [0, 2, 3] : [0] }

    /// Levels of real pieces with both hands; without the library there are none.
    static let hands = Library.isThere ? 12 : 0
    static func isWhole(_ item: String) -> Bool { kind(item)?.isWhole == true }

    /// Its answer is tapped.
    static func isTapped(_ item: String) -> Bool { kind(item)?.isTapped == true || Fifths.parts(item)?.ask.isTapped == true }
    static func kind(_ item: String) -> Kind? { Kind(rawValue: String(item.prefix { $0 != ":" })) }
    static func rest(_ item: String) -> String { String(item.drop { $0 != ":" }.dropFirst()) }
    private static func has(_ item: String, _ minor: Bool) -> Bool {
        switch kind(item) {
        case .degree: rest(item).hasPrefix("minor") == minor
        case .bass, .progression: Progression.named[rest(item)]?.isMinor == minor
        case .chord: ["m", "m7", "m6", "m9", "m(maj7)", "dim", "dim7", "m7♭5"].contains(rest(item).split(separator: ":", omittingEmptySubsequences: false)[0]) == minor
        case .melody, .voices, .hands, .phrase, .both: true
        case .whole, .roots, .backed: LeadBook.shared.named[rest(item)]?.minor == minor
        case .familiar, .memory, .bassed, .chorded, .song: Shift.tune(item)?.minor == minor
        case .row: Progression.named[rest(item)]?.isMinor == minor
        case .mode: Material.named[rest(item)]?.isMinor == minor
        default: !minor
        }
    }

    /// The items of the automatic mode.
    var path: [String] { limited && (place == .notes || !kinds.isEmpty) ? all.filter { Self.kind($0).map(kinds.contains) == true } : all }
    /// Those that are asked without it.
    var list: [String] {
        // What was chosen once and is not asked any more does not count.
        let own = Set(all.filter(chosen.contains).compactMap(Self.kind))
        return all.filter { item in Self.kind(item).map { kinds.contains($0) && (!own.contains($0) || chosen.contains(item)) } == true }
    }

    /// The keys that an item comes in: of its mode, or those with the same signature.
    func keys(for item: String, all: Bool) -> [MusicKey] {
        let open = Self.theoryKeys(item).map(Set.init) ?? MusicKey.major.union(MusicKey.minor).filter { Self.has(item, $0.isMinor) }
        guard !all, !keys.isEmpty else { return open.sorted { $0.rawValue < $1.rawValue } }
        let own = open.filter(keys.contains), near = open.filter { keys.contains($0.relative) }
        return (own.isEmpty ? near.isEmpty ? open : near : own).sorted { $0.rawValue < $1.rawValue }
    }

    static let sizes = ["unison", "half step", "whole step", "minor third", "major third", "perfect fourth", "tritone", "perfect fifth", "minor sixth", "major sixth", "minor seventh", "major seventh", "octave",
                        "minor ninth", "major ninth", "minor tenth", "major tenth"]
    /// A place of the key by its number in the major scale; in minor the raised ones say so.
    static func degree(_ number: Int, minor: Bool) -> String { minor && [4, 9, 11].contains(number) ? "♮" + degrees[number] : degrees[number] }
    static let degrees = ["1", "♭2", "2", "♭3", "3", "4", "♯4", "5", "♭6", "6", "♭7", "7"]
    static func turned(_ number: Int) -> String { ["", ", first inversion", ", second inversion", ", third inversion"][number] }

    static func name(_ item: String) -> String? {
        let rest = rest(item)
        switch kind(item) {
        case .interval:
            guard let size = Int(rest.dropFirst()), sizes.indices.contains(size) else { return nil }
            return sizes[size].prefix(1).uppercased() + sizes[size].dropFirst() + (["u": " up", "d": " down", "t": " together"][rest.prefix(1)] ?? "")
        case .degree: return Int(rest.dropFirst(5)).map { "\(degree($0, minor: rest.hasPrefix("minor"))) in \(rest.prefix(5))" }
        case .chord:
            let parts = rest.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
            guard parts.count == 2, let turn = Int(parts[1]) else { return nil }
            return (["": "Major chord", "m": "Minor chord", "dim": "Diminished chord", "aug": "Augmented chord"][parts[0]] ?? "\(parts[0]) chord") + turned(turn)
        case .mode: return Material.named[rest].map { "\($0.name) scale" }
        case .melody: return "Melodies, \(Scale.melody.words(Double(rest) ?? 1))"
        case .side: return Int(rest).flatMap { sizes.indices.contains($0) ? "Higher or lower, \(["a", "e", "i", "o"].contains(sizes[$0].prefix(1)) ? "an" : "a") \(sizes[$0]) apart" : nil }
        case .voices: return "Two voices, \(Scale.voices.words(Double(rest) ?? 1))"
        case .bass: return Progression.named[rest].map { "Bass line of \($0.name ?? $0.title)" }
        case .progression: return Progression.named[rest].map { $0.name ?? $0.title }
        case .whole: return LeadBook.shared.named[rest].map { "“\($0.title)”" }
        case .roots: return LeadBook.shared.named[rest].map { "“\($0.title)” with its bass" }
        case .backed: return LeadBook.shared.named[rest].map { "“\($0.title)” with chords" }
        case .hands, .both: return "Both hands, level \(rest)"
        case .familiar, .memory, .song: return Shift.tune(item).map { "“\($0.title)”" }
        case .bassed: return Shift.tune(item).map { "“\($0.title)” with its bass" }
        case .chorded: return Shift.tune(item).map { "“\($0.title)” with chords" }
        case .phrase: return "New phrases, \(Scale.melody.words(Double(rest) ?? 1))"
        case .row: return Progression.named[rest].map { $0.name ?? $0.title }
        default: return theoryName(item)
        }
    }
}

/// Where the notes stand on a staff.
enum Clef: String, CaseIterable {
    case treble, bass, alto, tenor, soprano

    /// The note on the lowest line; middle C is 28.
    var bottom: Int { [.treble: 30, .bass: 18, .alto: 24, .tenor: 22, .soprano: 28][self]! }

    /// The places of the signs of a key, counted from the lowest line: F C G D A E B, and backwards.
    func signs(_ sharps: Int) -> [Int] {
        let usual = sharps > 0 ? [8, 5, 9, 6, 3, 7, 4] : [4, 7, 3, 6, 2, 5, 1]
        let own: [Int] = switch self {
        case .treble: usual
        case .bass: usual.map { $0 - 2 }
        case .alto: usual.map { $0 - 1 }
        case .tenor: sharps > 0 ? [2, 6, 3, 7, 4, 8, 5] : usual.map { $0 + 1 }
        case .soprano: sharps > 0 ? [3, 7, 4, 8, 5, 9, 6] : [6, 2, 5, 1, 4, 0, 3]
        }
        return Array(own.prefix(abs(sharps)))
    }
}

/// A question: what sounds, and what has to be played.
struct Question {
    var item: String, kind: Quiz.Kind, key: MusicKey
    /// One moment after the other: a note, or the notes of a chord.
    var answer: [[Written]] = []
    /// What stands on the staff from the beginning.
    var given: [[Written]] = []
    /// The lowest note has to be right; the notes are one line, all in the same octave as they sounded, or all in another one.
    var turned = false, isLine = false
    /// One staff with this clef, on which the notes have to be read: only the octave that is written is right.
    var clef: Clef?
    /// Only whether it lies above the first note, below it, or is the same: 1, -1, 0. Any key on that side is right.
    var side: Int?
    /// How many notes there are belongs to the answer, and is not told.
    var hidesCount = false
    /// What is asked in words, the signs of a key at the clef, and the figures under the bass; notes that may be there, too.
    var asks: String?, signature = 0, figures: String?
    var may: [Set<Int>] = []
    /// Notes, 0 to 11, that a moment may do without: the fifth of a chord with a seventh. And other chords that are right as well.
    var lacks: [Set<Int>] = [], others: [Int: [Other]] = [:]
    /// Other ways to play a line, each as right as a whole; and whether the octave has to be right.
    var ways: [[[Written]]] = [], isExact = false
    /// `name`: its numeral. `says`: what is said at the end when this one was played.
    struct Other {
        let notes: [Written], lacks: Set<Int>, name: String, says: String
        func takes(_ classes: Set<Int>) -> Bool { let all = Set(notes.map { $0.key % 12 }); return classes == all || classes == all.subtracting(lacks) }
    }
    /// The chord that was played stands there from now on, by its own name; the one that was asked first is one of the others.
    mutating func take(_ other: Other, at place: Int) {
        let own = Other(notes: answer[place], lacks: lacks.indices.contains(place) ? lacks[place] : [], name: names.indices.contains(place) ? names[place] : "", says: says), from = answer.prefix(place).map(\.count).reduce(0, +)
        if example == nil, from + own.notes.count <= sounds.count {
            let (on, off) = (sounds[from].on, sounds[from].off)
            sounds.replaceSubrange(from..<from + own.notes.count, with: other.notes.map { Sheet.Sounding(key: $0.key, on: on, off: off) })
        }
        (answer[place], says) = (other.notes, other.says.isEmpty ? says : other.says)
        if lacks.indices.contains(place) { lacks[place] = other.lacks }
        if may.indices.contains(place) { may[place] = [] }
        if names.indices.contains(place) { names[place] = other.name }
        others[place]!.append(own)
    }
    /// A tune whose chords are looked for: any that fit are right.
    var tune: Harmonising?
    /// A passage of a real piece; and answers in words, one of which is right.
    var example: Example?, choices: [String] = []
    /// A part of a whole tune; and what is asked for where it is played in one's own way.
    var part: Phrases?, want: Recall.Want?
    struct Phrases { let title: String, form: WholeTune.Form, phrases: Range<Int>, count: Int, isFromMemory: Bool }
    /// So many of the sounds, the first ones, are the tune, and the others go under it; nothing where all go together.
    var upper: Int?
    /// Transposing by ear: the key in which it is heard, what sounds there, and how far away it is played, where that is asked for in words.
    var heardIn: MusicKey?, asHeard: [Sheet.Sounding]?, way: String?
    /// In two goes, after a mistake: first the same where it was heard, then this one again.
    var back: [Question] = [], goal: [Question] = []
    var isAgain = false
    /// So many times it sounds before the answer, which need not wait for the second one.
    var hearings = 1
    /// The circle of fifths, with what is asked on it.
    var fifths: Fifths?
    var isTapped: Bool { !choices.isEmpty || fifths?.ask.isTapped == true }
    /// What stands below each moment once it is right, and what is said at the end.
    var names: [String] = [], says = ""
    /// The extract that a phrase is from.
    var source: String?
    /// The same for the record, also of bars of a real piece.
    var origin: String? { source ?? example?.id }
    /// The phrase of a tune, with its metre.
    var phrase: Phrase?
    /// What has a beat: the notes of the upper and the lower staff in ticks, the staff that is played back, if it is one, and whether it is a row of single notes.
    struct Part { let notes: [Written], start: Int, end: Int }
    var parts: [[Part]] = [], hand: Int?, isRow = false
    /// Seconds from the beginning of all, and when the last sound begins.
    var sounds: [Sheet.Sounding] = []
    var last: Double { sounds.map(\.on).max() ?? 0 }
    var end: Double { sounds.map(\.off).max() ?? 0 }
    var notes: [Int] { answer.joined().map(\.key) }
    /// The keyboard has too few keys to tell the octave, or a key is asked for and no note: any one is right, also of what has to be read.
    var isAfloat = false
    /// What has to be struck lies on the keys that there are: what was heard as a whole; of Theory all but a line, and the bass and the chords of a whole tune, each moment by itself.
    func fits(_ room: Room) -> Bool {
        if room.isWhole || tune != nil || isTapped { return true }
        // Where it was heard it is played, too, after a mistake.
        guard back.allSatisfy({ $0.fits(room) }) else { return false }
        if let want { return room.fits((want.line + want.low).map(\.key)) }
        return (kind.isTheory || part != nil) && !isLine ? answer.allSatisfy { room.fits($0.map(\.key)) } : room.fits(reach)
    }
    /// The keys that it takes. Whether a note is higher or lower than another one can be told only where there are keys on both sides of that one.
    private var reach: [Int] { side == nil ? (answer + given).joined().map(\.key) : given.joined().flatMap { [$0.key - 3, $0.key + 3] } + notes }
    /// On the keys as they are now, on the page and as it sounds: what the app plays is what has to be found. A note that is read from its clef stays on its line, and so does a passage of a real piece in Theory.
    @MainActor func lying(on room: Room) -> Question {
        if room.isWhole { return self }
        var next = tune != nil || !choices.isEmpty || example != nil && want == nil ? self : part != nil || want != nil ? tuneLying(on: room) : allLying(on: room)
        // The bass of a whole tune that goes farther than the keys changes its octave.
        if isLine, !room.fits(notes) { next.isLine = false }
        // Where the keys do not tell the octave any one is right.
        next.isAfloat = isAfloat || !room.hasOctaves(next.notes)
        // After a mistake it is played where it was heard, and then where it is asked for.
        (next.back, next.goal) = (back.map { $0.lying(on: room) }, goal.map { $0.lying(on: room) })
        if let asHeard {
            var heard = self
            heard.sounds = asHeard
            let off = sounds.isEmpty ? 0 : next.sounds[0].key - sounds[0].key
            next.asHeard = next.back.first?.sounds ?? (room.fits(asHeard.prefix(upper ?? asHeard.count).map(\.key)) ? heard.tuneLying(on: room).sounds : asHeard.map { $0.at($0.key + off) })
        }
        return next
    }
    /// A whole tune, or both hands of a piece: the tune as it is, with an octave for its bass below it where there are the keys. Its bass and each chord lie in the nearest octave that has theirs.
    @MainActor private func tuneLying(on room: Room) -> Question {
        let count = upper ?? sounds.count, line = sounds.prefix(count).map(\.key)
        guard let low = line.min(), let high = line.max() else { return self }
        let hasBass = count < sounds.count && room.fits(low - 12, high), by = room.lift(hasBass ? low - 12 : low, high)
        let place: (Int) -> Int = hasBass ? { $0 + by } : room.lying(line)
        func under(_ key: Int) -> Int { room.lying([key + by])(key + by) }
        func moved(_ note: Written, _ to: Int) -> Written { note.up((to - note.key) / 12) }
        var next = self
        next.sounds = sounds.prefix(count).map { $0.at(place($0.key)) }
        for (_, own) in Dictionary(grouping: sounds.dropFirst(count), by: \.on).sorted(by: { $0.key < $1.key }) {
            let bass = own[0].at(under(own[0].key)), chord = room.lying(own.dropFirst().map { $0.key + by })
            next.sounds += [bass] + own.dropFirst().map { $0.at(chord($0.key + by)) }.filter { $0.key != bass.key }
        }
        next.answer = answer.map { moment in
            part?.form == .chords ? room.lying(moment) : moment.map { moved($0, part?.form == .bass ? under($0.key) : place($0.key)) }
        }
        next.given = given.isEmpty ? [] : Array(next.answer.prefix(given.count))
        next.want?.line = want!.line.map { (place($0.key), $0.at) }
        next.want?.low = want!.low.map { (place($0.key), $0.at) }
        return next
    }
    /// Something short: all of it so many octaves away; where together it goes farther than the keys, each moment as it sounds.
    @MainActor private func allLying(on room: Room) -> Question {
        var next = self
        guard clef == nil, room.fits(reach) else {
            for (_, moment) in Dictionary(grouping: sounds.indices, by: { sounds[$0].on }) {
                let place = room.lying(moment.map { sounds[$0].key })
                for index in moment { next.sounds[index] = sounds[index].at(place(sounds[index].key)) }
            }
            return next
        }
        let octaves = room.lift(reach.min() ?? 0, reach.max() ?? 0) / 12
        if kind == .degree, let note = sounds.last {
            // The chords that tell the key lie there as well: a note above the highest key would be looked for in vain.
            let before = Dictionary(grouping: sounds.dropLast(), by: \.on).sorted { $0.key < $1.key }.map(\.value)
            let chords = Self.cadence(key, on: room), place = room.lying(chords.joined())
            next.sounds = zip(before, chords).flatMap { chord, keys in Set(keys.map(place)).sorted().map { Sheet.Sounding(key: $0, on: chord[0].on, off: chord[0].off, velocity: chord[0].velocity) } } + [note.at(note.key + 12 * octaves)]
        }
        if octaves == 0 {
            next.seat(on: room)
            return next
        }
        (next.answer, next.given) = (answer.map { $0.map { $0.up(octaves) } }, given.map { $0.map { $0.up(octaves) } })
        for index in sounds.indices where kind != .degree { next.sounds[index] = sounds[index].at(sounds[index].key + 12 * octaves) }
        if let side, let first = next.given.first?.first, let second = next.answer.first?.first { next.says = Self.says(side, first, second) }
        // The other hand goes along only where it would not lie below any more.
        let low = next.notes.min() ?? 0
        next.parts = parts.enumerated().map { staff, own in
            hand == nil || staff == hand || own.contains { $0.notes.contains { $0.key >= low } } ? own.map { Part(notes: $0.notes.map { $0.up(octaves) }, start: $0.start, end: $0.end) } : own
        }
        if isRow || isLine, let hand, parts.indices.contains(hand) { next.write(line: next.parts[hand]) }
        next.seat(on: room)
        return next
    }
    /// The chords over a bass that is asked for, and the bass below chords, lie on the keys as well: what sounds beyond them would be looked for in vain. The bass stays the lowest: a note that has no key above it is left out. Chords that leave no key below them have their bass on its lowest one.
    @MainActor private mutating func seat(on room: Room) {
        guard let hand, parts.count == 2, kind == .bass || kind == .progression else { return }
        let keys = room.range.lowerBound + Room.moved...room.range.upperBound + Room.moved, other = 1 - hand, starts = Set(sounds.map(\.on)).sorted()
        var all: [Sheet.Sounding] = []
        for place in parts[other].indices where starts.indices.contains(place) {
            let part = parts[other][place], low = parts[hand][place].notes.map(\.key).min() ?? 0, moment = sounds.filter { $0.on == starts[place] }
            let notes = part.notes.compactMap { note -> Written? in
                let there = keys.filter { $0 % 12 == note.key % 12 }, best = there.filter { hand == 1 ? $0 > low : $0 < low }.min { abs($0 - note.key) < abs($1 - note.key) }
                return (best ?? (hand == 1 ? nil : there.first)).map { note.up(($0 - note.key) / 12) }
            }
            parts[other][place] = Part(notes: notes, start: part.start, end: part.end)
            // The chord stands before its bass.
            let beside = notes.map { (hand == 1 ? moment[0] : moment[moment.count - 1]).at($0.key) }
            all += hand == 1 ? beside + moment.suffix(1) : moment.dropLast() + beside
        }
        sounds = all
    }
    /// A line by itself stands in the clef that it lies in.
    private mutating func write(line: [Part]) {
        let keys = line.flatMap { $0.notes.map(\.key) }, isLow = keys.reduce(0, +) < 60 * keys.count
        (parts, hand) = (isLow ? [[], line] : [line], isLow ? 1 : 0)
    }
    private static func says(_ side: Int, _ first: Written, _ second: Written) -> String {
        "\(["Lower", "The same", "Higher"][side + 1]): \(Chord.name(first))\(first.step / 7) – \(Chord.name(second))\(second.step / 7)"
    }
    /// The same at another tempo.
    mutating func slow(by share: Double) { sounds = sounds.map { Sheet.Sounding(key: $0.key, on: share * $0.on, off: share * $0.off, velocity: $0.velocity) } }
    /// The answer with what was played in its place, where something else is as right.
    func answered(_ played: [Set<Int>]) -> [[Written]] {
        let line = ([answer] + ways).first { zip($0, played).allSatisfy { own, keys in Set(own.map { $0.key % 12 }) == Set(keys.map { $0 % 12 }) } } ?? answer
        return line.enumerated().map { place, own in
            guard played.indices.contains(place), case let keys = Set(played[place].map { $0 % 12 }) else { return own }
            return others[place]?.first { Set($0.notes.map { $0.key % 12 }) == keys }?.notes ?? own
        }
    }

    /// What was played stands there, and what stood there before stays as right: the question may be asked again.
    mutating func stand(_ played: [Set<Int>]) {
        let before = answer
        answer = answered(played)
        guard answer != before else { return }
        for place in others.keys where before[place] != answer[place] { others[place]!.append(Other(notes: before[place], lacks: [], name: "", says: "")) }
        if !ways.isEmpty { ways.append(before) }
    }

    /// A note so many letters and half steps above another one, without three signs.
    static func above(_ root: Written, _ letters: Int, _ semitones: Int) -> Written {
        let key = root.key + semitones
        for off in [0, 1, -1] {
            let step = root.step + letters + off, plain = Written(step: step, alter: 0).key
            if abs(key - plain) <= 2 { return Written(step: step, alter: key - plain) }
        }
        return Written(key: key)
    }

    /// The chords that tell a key: I, IV, V, I, in a position in which they lie on these keys, or as they usually lie where there is none.
    static func cadence(_ key: MusicKey, on room: Room = .whole) -> [[Int]] {
        let chords = (key.isMinor ? ["i", "iv", "V", "i"] : ["I", "IV", "V", "I"]).map { Numeral($0) }
        return (Voicing.close.voiced(chords, in: key, on: room) ?? Voicing.close.voiced(chords, in: key) ?? []).map { $0.joined().map(\.key) }
    }

    /// The tonic at or above a key of the keyboard.
    static func tonic(_ key: MusicKey, from low: Int) -> Written {
        let root = Numeral(letter: 0, semitones: 0, type: .major).root(in: key)
        var note = Written(step: root.letter, alter: root.alter)
        while note.key < low { note.step += 7 }
        return note
    }

    /// A scale from its tonic up to the octave.
    static func scale(_ id: String, in key: MusicKey, from low: Int) -> [[Written]]? {
        guard let material = Material.named[id] else { return nil }
        let tonic = Drill.tonic(key.sharps, material), scale = [0, 2, 4, 5, 7, 9, 11]
        var root = Written(step: tonic.letter, alter: tonic.alter)
        while root.key < low { root.step += 7 }
        return (material.steps.map { ($0.step, scale[$0.step % 7] + 12 * ($0.step / 7) + $0.alter) } + [(7, 12)]).map { [above(root, $0.0, $0.1)] }
    }

    init(item: String, kind: Quiz.Kind, key: MusicKey) { (self.item, self.kind, self.key) = (item, kind, key) }

    init?(_ item: String, in key: MusicKey, tempo: Int, given isGiven: Bool, bass: Int = 72, upper: Int = 40, phrase: Int? = nil) {
        guard let kind = Quiz.kind(item) else { return nil }
        (self.item, self.kind, self.key) = (item, kind, key)
        let beat = 60 / Double(tempo), rest = Quiz.rest(item)
        func sound(_ keys: [Int], _ from: Double, _ length: Double, _ velocity: Int? = nil) { sounds += keys.map { Sheet.Sounding(key: $0, on: from, off: from + length, velocity: velocity) } }
        switch kind {
        case .side:
            guard let size = Int(rest), Quiz.sizes.indices.contains(size) else { return nil }
            let way = [1, 1, -1, -1, 0].randomElement()!, first = Self.tonic(key, from: [52, 60, 67].randomElement()!), letters = [0, 1, 1, 2, 2, 3, 3, 4, 5, 5, 6, 6, 7, 8, 8, 9, 9][size]
            let second = way == 0 ? first : Self.above(first, way * letters, way * size)
            (answer, given, side) = ([[second]], [[first]], way)
            sound([first.key], 0, beat)
            sound([second.key], 1.2 * beat, 1.5 * beat)
            says = Self.says(way, first, second)
        case .voices:
            guard let level = Int(rest), (1...Duet.levels).contains(level) else { return nil }
            let duet = Duet(level, minor: key.isMinor), root = Self.tonic(key, from: 50)
            func note(_ step: Int) -> Written {
                let place = (step % 7 + 7) % 7, octave = (step - place) / 7
                return Self.above(root, step, 12 * octave + (key.isMinor ? [0, 2, 3, 5, 7, 8, 11] : [0, 2, 4, 5, 7, 9, 11])[place])
            }
            answer = duet.moments.map { $0.compactMap { $0.map(note) } }
            (given, turned) = (isGiven ? [answer[0]] : [], true)
            for voice in 0...1 {
                for (index, moment) in duet.moments.enumerated() {
                    guard let own = moment[voice] else { continue }
                    let next = duet.moments[(index + 1)...].firstIndex { $0[voice] != nil } ?? duet.moments.count + 1
                    sound([note(own).key], Double(index) * beat, (Double(next - index) - 0.05) * beat)
                }
            }
            parts = [1, 0].map { voice in
                let own = duet.moments.indices.filter { duet.moments[$0][voice] != nil }
                return own.enumerated().map { Part(notes: [note(duet.moments[$1][voice]!)], start: 480 * $1, end: 480 * ($0 + 1 < own.count ? own[$0 + 1] : duet.moments.count + 1)) }
            }
            says = answer.map { $0.map(Chord.name).joined(separator: "+") }.joined(separator: " ")
        case .interval:
            guard let size = Int(rest.dropFirst()), Quiz.sizes.indices.contains(size) else { return nil }
            let way = rest.prefix(1), letters = [0, 1, 1, 2, 2, 3, 3, 4, 5, 5, 6, 6, 7, 8, 8, 9, 9][size]
            let first = Self.tonic(key, from: way == "d" ? 64 : 55), second = way == "d" ? Self.above(first, -letters, -size) : Self.above(first, letters, size)
            answer = way == "t" ? [[first, second]] : [[first], [second]]
            (given, turned, isLine) = (isGiven ? [[first]] : [], way == "t", way != "t")
            for (index, moment) in answer.enumerated() { sound(moment.map(\.key), Double(index) * beat, (way == "t" ? 2 : 1) * beat) }
            says = "\(Quiz.name(item)!): \(Chord.name(first)) – \(Chord.name(second))"
        case .degree:
            guard let degree = Int(rest.dropFirst(5)), Quiz.degrees.indices.contains(degree) else { return nil }
            for (index, keys) in Self.cadence(key).enumerated() { sound(keys, Double(index) * beat, 0.95 * beat) }
            let note = Self.above(Self.tonic(key, from: [55, 60, 67].randomElement()!), [0, 1, 1, 2, 2, 3, 3, 4, 5, 5, 6, 6][degree], degree)
            answer = [[note]]
            sound([note.key], 5 * beat, 2 * beat)
            names = [Quiz.degree(degree, minor: key.isMinor)]
            says = "\(names[0]) in \(key.name): \(Chord.name(note))"
        case .chord:
            let parts = rest.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
            guard parts.count == 2, let type = ChordType(rawValue: parts[0]), let turn = Int(parts[1]), turn < type.intervals.count else { return nil }
            let root = Self.tonic(key, from: 52), all = type.intervals.map { Self.above(root, $0.letters, $0.semitones) }
            var own = Array(all[turn...]) + all[..<turn].map { Written(step: $0.step + 7, alter: $0.alter) }
            if own[0].key > 62 { own = own.map { Written(step: $0.step - 7, alter: $0.alter) } }
            (answer, given, turned) = ([own], isGiven ? [[own[0]]] : [], true)
            sound(own.map(\.key), 0, 2.5 * beat)
            says = Chord.name(root) + type.rawValue + (turn > 0 ? "/" + Chord.name(own[0]) : "")
            names = [says]
        case .mode:
            guard let line = Self.scale(rest, in: key, from: 55) else { return nil }
            (answer, given, isLine) = (line, isGiven ? [line[0]] : [], true)
            for (index, note) in answer.enumerated() { sound([note[0].key], 0.5 * Double(index) * beat, (index == answer.count - 1 ? 1.5 : 0.48) * beat) }
            parts = [answer.enumerated().map { Part(notes: $1, start: 240 * $0, end: 240 * $0 + ($0 == answer.count - 1 ? 720 : 240)) }]
            hand = 0
            says = Drill("\(rest):run")!.title(in: key)
        case .bass, .progression:
            guard let progression = Progression.named[rest], let hands = Voicing.close.voiced(progression.chords, in: key) else { return nil }
            var at = 0.0, tick = 0
            parts = [[], []]
            for (chord, hands) in zip(progression.chords, hands) {
                // A bar is two beats here, and no chord longer than two bars.
                let length = Double(min(8, chord.beats)) / 2 * beat, high = hands[0].map { Written(step: $0.step, alter: $0.alter) }, low = Written(step: hands[1][0].step, alter: hands[1][0].alter)
                sound(high.map(\.key), at, 0.95 * length, kind == .bass ? upper : nil)
                sound([low.key], at, 0.95 * length, kind == .bass ? bass : nil)
                answer.append(kind == .bass ? [low] : high)
                let end = tick + 240 * min(8, chord.beats)
                parts[0].append(Part(notes: high, start: tick, end: end))
                parts[1].append(Part(notes: [low], start: tick, end: end))
                (at, tick) = (at + length, end)
            }
            (given, hand) = (isGiven ? [answer[0]] : [], kind == .bass ? 1 : 0)
            // A ninth is not among the notes that sound; who adds it is right.
            func plain(_ name: String) -> String { name.replacing("7♭9", with: "7") }
            if kind == .progression { may = progression.chords.map { Voicing.tensions($0, in: key) } }
            names = progression.chords.map { plain($0.text) }
            says = (progression.name.map { "\($0): " } ?? "") + progression.chords.map { plain($0.symbol(in: key)) }.joined(separator: " – ")
        case .melody:
            guard let level = Int(rest) else { return nil }
            let all = Phrase.all(level, minor: key.isMinor)
            guard !all.isEmpty else { return nil }
            let own = all[(phrase ?? Int.random(in: 0..<all.count)) % all.count]
            take(own, beat, given: isGiven)
            source = own.source
        default: return nil
        }
        guard answer.joined().allSatisfy({ (21...108).contains($0.key) }), sounds.allSatisfy({ (21...108).contains($0.key) }) else { return nil }
    }

    /// A phrase, in the octave in which it lies around the middle of the right hand.
    mutating func take(_ own: Phrase, _ beat: Double, given isGiven: Bool) {
        let tonic = Self.tonic(key, from: 48), middle = own.notes.map(\.semitones).reduce(0, +) / own.notes.count
        let octave = Int((Double(67 - tonic.key - middle) / 12).rounded()), root = Written(step: tonic.step + 7 * octave, alter: tonic.alter)
        answer = own.notes.map { [Self.above(root, $0.letters, $0.semitones)] }
        (given, isLine) = (isGiven ? [answer[0]] : [], true)
        let swung = Swung(own.swing.map { [Piece.Swing(tick: 0, unit: $0.unit)] } ?? [], upbeat: own.swing?.from ?? 0, pace: beat / 480, times: own.notes.flatMap { [$0.start, $0.start + $0.length] })
        func second(_ tick: Int) -> Double { (swung.sounds(Double(tick)) - swung.sounds(Double(own.notes[0].start))) / 480 * beat }
        sounds = zip(own.notes, answer).map { note, moment in
            let at = second(note.start)
            return Sheet.Sounding(key: moment[0].key, on: at, off: at + 0.95 * (second(note.start + note.length) - at))
        }
        (says, phrase, hand) = (own.title, own, 0)
        parts = [zip(own.notes, answer).map { Part(notes: $1, start: $0.start, end: $0.start + $0.length) }]
    }
}

extension Question {
    /// A row of single notes, in quarters, each in its own octave.
    init(row notes: [Int]) {
        self.init(item: "x\(notes.count)", kind: .melody, key: MusicKey(rawValue: 7))
        answer = notes.map { [Written(key: $0)] }
        isRow = true
        write(line: answer.enumerated().map { Part(notes: $1, start: 480 * $0, end: 480 * $0 + 480) })
        says = answer.map { Chord.name($0[0]) }.joined(separator: " ")
    }

    /// What has a beat, as sheet music.
    func sheet(tempo: Int) -> Sheet? {
        guard !parts.isEmpty else { return nil }
        let staves = parts.map { $0.map { part in (pitches: part.notes.sorted { $0.key < $1.key }.map { Sheet.Pitch(step: $0.step, alter: $0.alter) }, start: part.start, end: part.end) } }
        var sheet = Sheet(staves, time: phrase?.time ?? .init(), upbeat: phrase?.upbeat ?? 0, key: key, tempo: tempo)
        if let swing = phrase?.swing, swing.from <= 0 { sheet.bars[0].swing = swing.unit }
        return sheet.bars.indices.allSatisfy { sheet.excess($0) == 0 } ? sheet : nil
    }
}

/// A phrase of a tune, by its distances from the tonic.
struct Phrase {
    struct Note: Hashable {
        let letters: Int, semitones: Int, start: Int, length: Int
        /// It begins and ends on a 64th note, or on a triplet of 32nds.
        var isWritten: Bool { length > 0 && [30, 40].contains { start % $0 == 0 && length % $0 == 0 } }
    }
    let title: String, isMinor: Bool, notes: [Note]
    /// The notes that are swung, 8 or 16, and where a pair of them begins.
    var swing: (unit: Int, from: Int)?
    /// Its metre, and the ticks of the bar that it begins in where that is an upbeat. The notes are counted from the beginning of this bar.
    var time = Sheet.Time(), upbeat = 0
    /// The extract of the tune.
    var source: String?

    static let levels = 12

    /// The levels of Rhythm by what is struck in a beat.
    private static let figures: [String: Double] = {
        var all: [String: Double] = [:]
        for skill in Skill.all where skill.bars.isEmpty {
            for figure in skill.figures {
                let beat = Skill.isThree(figure) ? 720 : 480
                var at = 0.0, struck: [Int] = []
                for sign in figure.signs {
                    if !sign.isRest { struck.append(Int(at.rounded())) }
                    at += sign.length.ticks
                }
                for from in stride(from: 0, to: figure.ticks, by: beat) {
                    let id = "\(beat) \(struck.filter { $0 >= from && $0 < from + beat }.map { $0 - from })"
                    all[id] = min(all[id] ?? .infinity, skill.level)
                }
            }
        }
        return all
    }()

    /// How hard its rhythm is: its hardest beat.
    var rhythm: Double {
        let beat = time.beat == 720 ? 720 : 480, end = notes.map { $0.start + $0.length }.max()!
        return stride(from: 0, to: end, by: beat).map { at in
            let struck = notes.filter { $0.start >= at && $0.start < at + beat }.map { $0.start - at }
            if struck.isEmpty { return at > notes[0].start && !notes.contains { $0.start <= at && $0.start + $0.length > at } ? 2 : 1 }
            // A single note shorter than its beat is no quarter.
            if struck == [0] { return notes.contains { $0.start == at && $0.length < beat } ? 1.5 : 1 }
            return Self.figures["\(beat) \(struck)"] ?? 7
        }.max()!
    }

    /// How hard it is to keep in mind and to find: the number of notes, the leaps, the notes outside the scale, the way it covers, and its rhythm.
    var level: Double {
        let keys = notes.map(\.semitones), scale: Set = isMinor ? [0, 2, 3, 5, 7, 8, 10, 11] : [0, 2, 4, 5, 7, 9, 11]
        let leaps = zip(keys, keys.dropFirst()).map { Double(max(0, abs($1 - $0) - 2)) }.reduce(0, +)
        // A note that stays, or a turn that comes again, is no new one.
        let new = zip(keys, keys.dropFirst()).filter { $0 != $1 }.count + 1
        return Double(new) + 0.3 * Double(keys.count - new) + 0.5 * leaps + 1.5 * Double(keys.filter { !scale.contains(($0 % 12 + 12) % 12) }.count) + 0.1 * Double(keys.max()! - keys.min()!) + 3 * (rhythm - 1)
    }

    /// The phrases of the tunes in the app, one and two bars long, by their level.
    private static let read: [[Phrase]] = {
        let tunes = LeadBook.shared.tunes, began = ProcessInfo.processInfo.systemUptime
        defer { log.notice("phrases of \(tunes.count) tunes ready in \(Int((ProcessInfo.processInfo.systemUptime - began) * 1000)) ms\(Thread.isMainThread ? ", and a page waited" : "", privacy: .public)") }
        var all: [Phrase] = [], met: Set<[Note]> = []
        for tune in tunes {
            for (place, extract) in tune.extracts.enumerated() {
                let own = MusicKey(rawValue: extract.sharps + (tune.minor ? 22 : 7)), tonic = Question.tonic(own, from: 60), time = Sheet.Time(beats: extract.time[0], unit: extract.time[1]), whole = time.ticks
                var notes: [(note: Written, start: Int, end: Int)] = [], isHeld = false
                for (index, bar) in extract.bars.enumerated() {
                    var at = Double(index * whole)
                    for n in bar.n {
                        let length = Sheet.Length(type: n[2], dots: n[3], actual: n[4], normal: n[5]), ticks = n[2] == 0 ? Double(whole) : length.ticks, from = Int(at.rounded()), to = Int((at + ticks).rounded())
                        if n[0] >= 0 {
                            let note = Written(step: n[0], alter: n[1])
                            if isHeld, notes.last?.note.key == note.key { notes[notes.count - 1].end = to } else { notes.append((note, from, to)) }
                        }
                        (isHeld, at) = (n[0] >= 0 && n[6] == 1, at + ticks)
                    }
                }
                for bars in 1...2 {
                    for bar in stride(from: 0, through: extract.bars.count - bars, by: bars) {
                        // It goes on to the first beat of the next bar.
                        let part = notes.filter { (bar * whole...(bar + bars) * whole).contains($0.start) }
                        guard (3...18).contains(part.count), let first = part.first else { continue }
                        // In the last half of a bar it is an upbeat; else the rests before it are written.
                        let into = first.start % whole, cut = 2 * into >= whole ? into / time.beat * time.beat : 0, begin = first.start - into + cut
                        let notes = part.map { Note(letters: $0.note.step - tonic.step, semitones: $0.note.key - tonic.key, start: $0.start - begin, length: $0.end - $0.start) }
                        let last = part.last!, rest = whole - last.start % whole
                        guard notes.allSatisfy(\.isWritten) else { continue }
                        let phrase = Phrase(title: "“\(tune.title)”", isMinor: tune.minor, notes: notes.dropLast() + [Note(letters: notes.last!.letters, semitones: notes.last!.semitones, start: notes.last!.start, length: min(rest, notes.last!.length))],
                                            swing: Self.swing(extract.swing, at: begin), time: time, upbeat: cut > 0 ? whole - cut : 0, source: "\(tune.id)/\(extract.number ?? place + 1)")
                        let keys = phrase.notes.map(\.semitones)
                        if Set(keys).count > 1, keys.max()! - keys.min()! <= 19, met.insert(phrase.notes).inserted { all.append(phrase) }
                    }
                }
            }
        }
        guard all.count >= 50 * levels else { return [] }
        let sorted = all.map { ($0.level, $0) }.sorted { $0.0 < $1.0 }.map(\.1)
        return (0..<levels).map { Array(sorted[sorted.count * $0 / levels..<sorted.count * ($0 + 1) / levels]) }
    }()

    /// What holds at a tick, with the beginning of a pair from there.
    static func swing(_ marks: [[Int]]?, at tick: Int) -> (unit: Int, from: Int)? {
        guard let mark = marks?.last(where: { $0[0] <= tick }), mark[1] > 0 else { return nil }
        return (mark[1], mark[0] - tick)
    }

    /// The first level whose phrases are as hard as this one.
    static func step(_ level: Double) -> Int { (read.firstIndex { ($0.last?.level ?? 0) >= level } ?? levels - 1) + 1 }

    static func all(_ level: Int, minor: Bool) -> [Phrase] {
        guard (1...levels).contains(level) else { return [] }
        if !read.isEmpty {
            let own = read[level - 1].filter { $0.isMinor == minor }
            return own.isEmpty ? read[level - 1] : own
        }
        return made(level, minor: minor)
    }

    /// Without tunes in the app they are made up: steps along the scale, with more notes and more leaps from level to level.
    static func made(_ level: Int, minor: Bool) -> [Phrase] {
        let scale = minor ? [0, 2, 3, 5, 7, 8, 10] : [0, 2, 4, 5, 7, 9, 11]
        return (0..<40).map { _ in
            var place = [0, 2, 4, 7].randomElement()!, start = 0, notes: [Note] = []
            let figures = [[480], [960]] + (level > 2 ? [[240, 240], [720, 240]] : []) + (level > 7 ? [[120, 120, 120, 120], [240, 120, 120], [160, 160, 160]] : [])
            var lengths: [Int] = []
            // None over a bar line.
            while lengths.count < 1 + level { lengths += figures.filter { lengths.reduce(0, +) % 1920 + $0.reduce(0, +) <= 1920 }.randomElement()! }
            lengths.append(min(960, 1920 - lengths.reduce(0, +) % 1920))
            for length in lengths {
                notes.append(Note(letters: place, semitones: 12 * (place / 7) + scale[place % 7], start: start, length: length))
                start += length
                let step = Int.random(in: 0..<12) < level ? Int.random(in: 2...4) : 1
                place = place - step < 0 ? place + step : place + step > 9 || Bool.random() ? place - step : place + step
            }
            return Phrase(title: "", isMinor: minor, notes: notes)
        }
    }
}

/// Two voices, made by the rules of counterpoint from thirds, sixths, tenths and here and there a fifth: first side by side, then against each other, at last one that
/// moves while the other one stays.
struct Duet {
    static let levels = 6
    /// The lower and the upper note at each moment, in steps of the scale from the tonic; nothing for a voice that stays.
    private(set) var moments: [[Int?]] = []

    init(_ level: Int, minor: Bool) {
        let count = [3, 5, 5, 6, 4, 6][level - 1], open = level == 1 ? [2, 5] : level == 2 ? [2, 5, 9] : [2, 5, 9, 4]
        // B and F, and in minor E♭ and B, are no perfect fifth: "the intervals between the two voices are all consonances" (Open Music Theory, "First-Species Counterpoint").
        let perfect: Set = minor ? [0, 3, 4, 5] : [0, 1, 2, 3, 4, 5]
        func isLeap(_ a: Int, _ b: Int) -> Bool { minor && Set([(a % 7 + 7) % 7, (b % 7 + 7) % 7]) == [5, 6] }
        for _ in 0..<4000 {
            let low = [0, 2, 4].randomElement()!
            var line = [(low, low + open.dropLast(level > 2 ? 1 : 0).randomElement()!)]
            while line.count < count {
                let (a, b) = line.last!, left = count - line.count - 1
                var all: [(Int, Int)] = []
                for step in -3...3 {
                    for size in level == 1 ? [b - a] : open {
                        let up = a + step + size, own = abs(step), other = abs(up - b)
                        // Steps, later a leap in one of them; no fifth after a fifth, and not both the same again.
                        let fits = level <= 2 ? own == 1 && other <= 2 : level == 3 ? own <= 1 && other <= 2 && step * (up - b) <= 0 : min(own, other) <= 1 && max(own, other) <= 3
                        guard fits, own + other > 0, !(size == 4 && (b - a == 4 || !perfect.contains((a + step + 7) % 7))), !isLeap(a, a + step), !isLeap(b, up), (-3...6).contains(a + step), up <= 13 else { continue }
                        if left > 0 || (a + step) % 7 == 0 && size % 7 == 2 { all.append((a + step, up)) }
                    }
                }
                guard let next = all.randomElement() else { break }
                line.append(next)
            }
            // It comes to rest on the tonic with its third.
            guard line.count == count, let end = line.last, (end.0 + 7) % 7 == 0, (end.1 - end.0) % 7 == 2 else { continue }
            moments = line.map { [$0.0, $0.1] }
            guard level > 4 else { return }
            // Between two moments one voice goes on by itself.
            var out: [[Int?]] = [], turn = Int.random(in: 0...1), moving = 0
            for (now, next) in zip(line, line.dropFirst()) {
                out.append([now.0, now.1])
                for voice in [turn, 1 - turn] {
                    let (from, to) = voice == 0 ? (now.0, next.0) : (now.1, next.1), between = abs(to - from) == 2 ? (from + to) / 2 : to == from ? from + (voice == 0 ? -1 : 1) : nil
                    guard let between, !isLeap(from, between), !isLeap(between, to), voice == 0 ? between < now.1 : between > now.0 else { continue }
                    out.append(voice == 0 ? [between, nil] : [nil, between])
                    (turn, moving) = (1 - voice, moving + 1)
                    break
                }
            }
            guard moving >= count / 2 else { continue }
            moments = out + [[end.0, end.1]]
            return
        }
    }
}

/// An answer as it comes, key by key.
struct Attempt {
    /// `moment`: this one is right, the next one follows. `complete`: a chord is there; a further key may still come down with it. `turned`:
    /// it is there, but another note is the lowest.
    enum Verdict { case open, moment, complete, right, turned, wrong }

    private(set) var question: Question
    let exact: Bool
    private(set) var done = 0
    private(set) var played: [Int] = []
    private var held: Set<Int> = []
    /// Keys still down from the chord before that the next one does not have.
    private var left: Set<Int> = []
    /// How far the line is from where it sounded.
    private var shift: Int?
    /// The most notes of the chord that sounded together.
    private var fullest = 0
    /// The chords that were found for a tune, and the one that stands there now.
    private(set) var found: [Harmonising.Found] = []
    private var match: Harmonising.Found?
    /// Another chord than the one that was asked, which is right as well and stands there now.
    private var other: Question.Other?

    /// Once more after a wrong answer: keys that are down already belong to it, and what is left when one goes up can be right.
    private var isAgain = false

    /// The answer and the other ways to play it, as far as they fit what was played.
    private var lines: [[[Written]]]

    init(_ question: Question, exact: Bool) { (self.question, self.exact, lines) = (question, !question.isAfloat && (exact || question.clef != nil || question.isExact), [question.answer] + question.ways) }

    private var want: [Written] { lines[0][done] }
    private var may: Set<Int> { question.may.isEmpty ? [] : question.may[done] }
    private var lacks: Set<Int> { question.lacks.isEmpty || done >= question.lacks.count ? [] : question.lacks[done] }

    /// Two notes an octave or more apart are not one key, and not two that lie closer: a ninth is no second.
    private func isWide(_ keys: Set<Int>) -> Bool {
        guard question.kind == .interval, want.count == 2, abs(want[0].key - want[1].key) >= 12 else { return true }
        return keys.max()! - keys.min()! >= 12
    }

    /// The key belongs to the chord that is judged, and is not left over from the one before.
    func isNew(_ note: Int) -> Bool { !left.contains(note) }

    /// The same once more, with the keys that are down. After a wrong chord for a tune the ones before it stay. Of notes one after the other the last
    /// ones played may be its beginning already.
    func again(_ down: Set<Int>) -> Attempt {
        if question.tune != nil {
            var next = self
            (next.held, next.left, next.fullest, next.match, next.isAgain) = (down, [], 0, nil, true)
            return next
        }
        for first in played.indices.dropFirst() where question.answer.allSatisfy({ $0.count == 1 }) && question.side == nil {
            var next = Attempt(question, exact: exact)
            next.isAgain = true
            if !played[first...].contains(where: { next.key($0, true) == .wrong }) { return next }
        }
        var next = Attempt(question, exact: exact)
        (next.held, next.isAgain) = (down, true)
        return next
    }

    /// What is still down is right, without a new key.
    private mutating func stands() -> Verdict {
        let own = held.subtracting(left), classes = Set(own.map { $0 % 12 })
        guard isAgain, !own.isEmpty, done < question.answer.count else { return .open }
        if let tune = question.tune {
            guard let fit = tune.fits[done].first(where: { classes == $0.classes }) else { return .open }
            match = tune.found(fit, held)
            return .complete
        }
        let keys = Set(want.map(\.key))
        guard done == 0, keys.count > 1, exact && may.isEmpty ? own == keys : classes == Set(keys.map { $0 % 12 }), isWide(own) else { return .open }
        return question.turned && own.min()! % 12 != keys.min()! % 12 ? .turned : .complete
    }

    mutating func key(_ note: Int, _ down: Bool) -> Verdict {
        guard down else {
            // Without its fifth a chord is there once a key goes up again.
            let own = held.subtracting(left)
            if done < question.answer.count, own.contains(note), !lacks.isEmpty, !question.answer[done].isEmpty {
                let classes = Set(own.map { $0 % 12 }), full = Set(want.map { $0.key % 12 })
                if full.subtracting(lacks).isSubset(of: classes), classes.isSubset(of: full.union(may)) {
                    held.remove(note)
                    fullest = 0
                    return question.turned && own.min()! % 12 != want.map(\.key).min()! % 12 ? .turned : .complete
                }
            }
            held.remove(note)
            left.remove(note)
            let stands = stands()
            guard stands == .open else { return stands }
            guard held.isEmpty else { return .open }
            // Let go before it was complete; one or two notes may be a search.
            defer { fullest = 0 }
            return fullest > 2 ? .wrong : .open
        }
        guard done < question.answer.count else { return .open }
        played.append(note)
        held.insert(note)
        if let side = question.side, let first = question.given.first?.first?.key { return (note - first).signum() == side ? advance() : .wrong }
        if let tune = question.tune {
            // Keys of the chord before may stay down as notes of this one.
            let new = Set(held.subtracting(left).map { $0 % 12 }), all = Set(held.map { $0 % 12 }), fits = tune.fits[done]
            if let fit = fits.first(where: { new.isSubset(of: $0.classes) && $0.classes.isSubset(of: all) }) {
                match = tune.found(fit, held)
                return .complete
            }
            fullest = max(fullest, held.count)
            return fits.contains { new.isSubset(of: $0.classes) } ? .open : .wrong
        }
        if want.count == 1 {
            func off(_ line: [[Written]]) -> Int? { ([line[done]] + (question.others[done] ?? []).map(\.notes)).map { note - $0[0].key }.first { exact ? $0 == 0 : question.isLine && shift != nil ? $0 == shift : $0 % 12 == 0 } }
            let fitting = lines.filter { off($0) != nil }
            guard let own = fitting.first.flatMap(off) else { return .wrong }
            // The written note is not its own octave.
            if question.kind == .above, note == question.given.first?.first?.key { return .wrong }
            (lines, shift) = (fitting, own)
            return advance()
        }
        let own = held.subtracting(left), sounding = Set(own.map { $0 % 12 }), others = question.others[done] ?? []
        other = others.first { $0.takes(sounding) }
        if other != nil { return .complete }
        let keys = Set(want.map(\.key)), classes = Set(keys.map { $0 % 12 })
        guard own.allSatisfy({ exact && may.isEmpty ? keys.contains($0) : classes.contains($0 % 12) || may.contains($0 % 12) }),
              // A chord has one seventh, not both.
              ![.leads, .aims].contains(question.kind) || sounding.intersection(may).subtracting(classes).count < 2 else {
            guard others.contains(where: { sounding.isSubset(of: Set($0.notes.map { $0.key % 12 })) }) else { return .wrong }
            fullest = max(fullest, own.count)
            return .open
        }
        guard exact && may.isEmpty ? own == keys : classes.isSubset(of: sounding) else {
            fullest = max(fullest, own.count)
            return .open
        }
        guard isWide(own) else { return own.count < want.count ? .open : .wrong }
        return question.turned && own.min()! % 12 != keys.min()! % 12 ? .turned : .complete
    }

    /// The moment is right: on to the next one.
    mutating func advance() -> Verdict {
        if let other { question.take(other, at: done) }
        (done, fullest, other) = (done + 1, 0, nil)
        if let match { found.append(match) }
        match = nil
        guard done < question.answer.count else { return .right }
        if question.tune != nil {
            left = held
            return .moment
        }
        let next = Set(want.map { $0.key % 12 })
        left = held.filter { !next.contains($0 % 12) }
        return .moment
    }
}

/// Every key once before one comes again.
struct KeyDeck {
    private var left: [String: [MusicKey]] = [:]
    private var last: [String: MusicKey] = [:]

    mutating func next(_ name: String, from keys: [MusicKey]) -> MusicKey {
        var own = left[name] ?? []
        // What is left for others stays: major and minor scales take turns.
        if !own.contains(where: keys.contains) { own += keys.shuffled() }
        let place = own.firstIndex { keys.contains($0) && $0 != last[name] } ?? own.firstIndex(where: keys.contains) ?? 0, key = own.remove(at: place)
        (left[name], last[name]) = (own, key)
        return key
    }
}
