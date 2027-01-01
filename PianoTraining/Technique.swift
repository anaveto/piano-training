import Foundation

/// What a technical exercise is made of: the notes of a scale or a chord by their steps from the tonic.
struct Material: Identifiable {
    enum Group: String, CaseIterable { case scales = "Scales", modes = "Modes", pentatonic = "Pentatonic, blues and bebop", symmetric = "Symmetric", triads = "Triads", sevenths = "Seventh chords", ninths = "Sixths and ninths", changes = "Left-hand patterns" }
    let id: String
    let name: String
    let group: Group
    /// Step from 0, and its sign against the major scale on the same tonic: (2, -1) is the minor third. Going down it may differ.
    let steps: [(step: Int, alter: Int)]
    var down: [(step: Int, alter: Int)]?
    /// Where the tonic lies in the key signature, in fifths from the major tonic: 0 major, 3 minor, 2 Dorian and so on.
    let fifths: Int
    /// 1 to 10, as the Royal Conservatory's lists and the books place it.
    let level: Double
    var isMinor: Bool { steps.contains { $0 == (2, -1) } }
    /// Every second note of it makes a sixth chord, the others a diminished one: a chord under each note.
    var isLocked: Bool { id == "sixthDiminished" || id == "minorSixthDiminished" }
    var isChord: Bool { group == .triads || group == .sevenths || group == .ninths }

    private init(_ id: String, _ name: String, _ group: Group, _ steps: String, down: String? = nil, fifths: Int, _ level: Double) {
        (self.id, self.name, self.group, self.steps, self.down, self.fifths, self.level) = (id, name, group, Self.steps(steps), down.map(Self.steps), fifths, level)
    }

    /// "1 2 b3 #4 bb7"
    static func steps(_ text: String) -> [(step: Int, alter: Int)] {
        text.split(separator: " ").map { part in
            (Int(part.filter(\.isNumber))! - 1, part.filter { $0 == "#" }.count - part.filter { $0 == "b" }.count)
        }
    }

    static let all: [Material] = [
        Material("major", "Major", .scales, "1 2 3 4 5 6 7", fifths: 0, 1),
        Material("minor", "Natural minor", .scales, "1 2 b3 4 5 b6 b7", fifths: 3, 1.5),
        Material("harmonic", "Harmonic minor", .scales, "1 2 b3 4 5 b6 7", fifths: 3, 1.5),
        Material("melodic", "Melodic minor", .scales, "1 2 b3 4 5 6 7", down: "1 2 b3 4 5 b6 b7", fifths: 3, 2),
        Material("chromatic", "Chromatic", .scales, "1 #1 2 #2 3 4 #4 5 #5 6 #6 7", down: "1 b2 2 b3 3 4 b5 5 b6 6 b7 7", fifths: 0, 3),
        Material("dorian", "Dorian", .modes, "1 2 b3 4 5 6 b7", fifths: 2, 4),
        Material("phrygian", "Phrygian", .modes, "1 b2 b3 4 5 b6 b7", fifths: 4, 5),
        Material("lydian", "Lydian", .modes, "1 2 3 #4 5 6 7", fifths: -1, 4.5),
        Material("mixolydian", "Mixolydian", .modes, "1 2 3 4 5 6 b7", fifths: 1, 4),
        Material("locrian", "Locrian", .modes, "1 b2 b3 4 b5 b6 b7", fifths: 5, 5.5),
        Material("jazz", "Jazz minor", .modes, "1 2 b3 4 5 6 7", fifths: 3, 5),
        Material("lydianDominant", "Lydian dominant", .modes, "1 2 3 #4 5 6 b7", fifths: 0, 6),
        Material("locrian2", "Locrian ♮2", .modes, "1 2 b3 4 b5 b6 b7", fifths: 3, 6.5),
        Material("altered", "Altered", .modes, "1 b2 b3 b4 b5 b6 b7", fifths: 5, 7),
        Material("majorPentatonic", "Major pentatonic", .pentatonic, "1 2 3 5 6", fifths: 0, 3),
        Material("minorPentatonic", "Minor pentatonic", .pentatonic, "1 b3 4 5 b7", fifths: 3, 3),
        Material("minor6Pentatonic", "Minor 6 pentatonic", .pentatonic, "1 b3 4 5 6", fifths: 3, 5),
        Material("hirajoshi", "Hirajoshi", .pentatonic, "1 2 b3 5 b6", fifths: 3, 5),
        Material("kumoi", "Kumoi", .pentatonic, "1 2 b3 5 6", fifths: 3, 5),
        Material("minorBlues", "Minor blues", .pentatonic, "1 b3 4 #4 5 b7", down: "1 b3 4 b5 5 b7", fifths: 3, 3.5),
        Material("majorBlues", "Major blues", .pentatonic, "1 2 #2 3 5 6", down: "1 2 b3 3 5 6", fifths: 0, 4),
        Material("bebop", "Bebop dominant", .pentatonic, "1 2 3 4 5 6 b7 7", fifths: 0, 6),
        Material("sixthDiminished", "Major sixth-diminished", .pentatonic, "1 2 3 4 5 b6 6 7", fifths: 0, 5),
        Material("minorSixthDiminished", "Minor sixth-diminished", .pentatonic, "1 2 b3 4 5 b6 6 7", fifths: 3, 5.5),
        Material("wholeTone", "Whole tone", .symmetric, "1 2 3 #4 #5 b7", fifths: 0, 5),
        Material("wholeHalf", "Whole-half diminished", .symmetric, "1 2 b3 4 b5 b6 6 7", fifths: 3, 7),
        Material("halfWhole", "Half-whole diminished", .symmetric, "1 b2 b3 3 #4 5 6 b7", fifths: 0, 7),
        Material("augmentedScale", "Augmented", .symmetric, "1 #2 3 5 #5 7", fifths: 0, 7),
        Material("M", "Major triad", .triads, "1 3 5", fifths: 0, 1.5),
        Material("m", "Minor triad", .triads, "1 b3 5", fifths: 3, 1.5),
        Material("dim", "Diminished triad", .triads, "1 b3 b5", fifths: 3, 3.5),
        Material("aug", "Augmented triad", .triads, "1 3 #5", fifths: 0, 4),
        Material("7", "Dominant seventh", .sevenths, "1 3 5 b7", fifths: 0, 4),
        Material("dim7", "Diminished seventh", .sevenths, "1 b3 b5 bb7", fifths: 3, 4.5),
        Material("maj7", "Major seventh", .sevenths, "1 3 5 7", fifths: 0, 5),
        Material("m7", "Minor seventh", .sevenths, "1 b3 5 b7", fifths: 3, 5),
        Material("m7b5", "Half-diminished seventh", .sevenths, "1 b3 b5 b7", fifths: 3, 5.5),
        Material("mMaj7", "Minor with major seventh", .sevenths, "1 b3 5 7", fifths: 3, 6),
        Material("6", "Major sixth", .ninths, "1 3 5 6", fifths: 0, 5),
        Material("m6", "Minor sixth", .ninths, "1 b3 5 6", fifths: 3, 5.5),
        Material("9", "Dominant ninth", .ninths, "1 2 3 5 b7", fifths: 0, 6),
        Material("maj9", "Major ninth", .ninths, "1 2 3 5 7", fifths: 0, 6),
        Material("m9", "Minor ninth", .ninths, "1 2 b3 5 b7", fifths: 3, 6),
        Material("cadence", "I–IV–V7–I", .changes, "1 2 3 4 5 6 7", fifths: 0, 1.5),
        Material("cadenceMinor", "i–iv–V7–i", .changes, "1 2 b3 4 5 b6 b7", fifths: 3, 2),
        Material("fifties", "I–vi–IV–V7", .changes, "1 2 3 4 5 6 7", fifths: 0, 2),
        Material("canon", "I–V–vi–iii–IV–I–IV–V7", .changes, "1 2 3 4 5 6 7", fifths: 0, 3),
        Material("twoFive", "ii7–V7–Imaj7", .changes, "1 2 3 4 5 6 7", fifths: 0, 4),
        Material("twoFiveMinor", "iiø7–V7–i", .changes, "1 2 b3 4 5 b6 b7", fifths: 3, 5),
        Material("blues", "12-bar blues", .changes, "1 2 3 4 5 6 7", fifths: 0, 4),
    ]
    /// Chords on another note of the key, for the technical tests of the syllabus alone: in C major that on G, in C minor that on B.
    private static let others = [Material("V7", "Dominant seventh", .sevenths, "1 3 5 b7", fifths: 1, 4), Material("vii7", "Diminished seventh", .sevenths, "1 b3 b5 bb7", fifths: 8, 4.5)]
    static let named = Dictionary(uniqueKeysWithValues: (all + others).map { ($0.id, $0) })
}

/// One technical exercise as it is set: what, how, and in what rhythm. Written for a key by `piece` (TechniqueNotation.swift).
struct Drill: Codable, Hashable {
    enum Form: String, Codable, CaseIterable {
        case run = "Scale or arpeggio", solid = "Block chords", broken = "Broken chords", octaves = "Octaves", brokenOctaves = "Broken octaves", heldOctaves = "Octaves with held notes inside"
        case full = "Chords with the octave", locked = "Locked hands", open = "Open position", tremolo = "Tremolo", leaps = "Growing leaps"
        case outer = "Without the middle note", falling = "Broken against the direction"
        case splitOuter = "Outer notes, then the middle", splitLow = "Lowest note, then the others", splitHigh = "Lower notes, then the highest"
        case thirds = "Thirds", fourths = "Fourths", sixths = "Sixths", doubleTrills = "Trills in thirds"
        case trills = "Trills", turns = "Turns", held = "One note held", pattern = "Finger patterns", orders = "Four notes in every order"
        case reach = "Leaps, without a look at the keys"
        case five = "Five fingers in one place", repeated = "One key, other fingers"
        case alberti = "Alberti bass", waltz = "Waltz", stride = "Stride", boogie = "Boogie", walking = "Walking bass", tenths = "Broken tenths"
        case joined = "Chords joined by the pedal", spread = "Broken chords in the pedal", sunk = "Bass notes held by the pedal"

        enum Group: String, CaseIterable { case plain = "Scales, chords and octaves", double = "Two notes in one hand", fingers = "Fingers", leaps = "Leaps", bass = "Left hand, over chord changes", pedal = "Pedal, over chord changes" }
        var group: Group {
            switch self {
            case .run, .solid, .broken, .octaves, .brokenOctaves, .heldOctaves, .full, .locked, .open, .tremolo, .leaps, .outer, .falling, .splitOuter, .splitLow, .splitHigh: .plain
            case .thirds, .fourths, .sixths, .doubleTrills: .double
            case .reach: .leaps
            case .trills, .turns, .held, .pattern, .orders, .five, .repeated: .fingers
            case .alberti, .waltz, .stride, .boogie, .walking, .tenths: .bass
            case .joined, .spread, .sunk: .pedal
            }
        }
        /// Over chord changes instead of a scale or a chord.
        var isBass: Bool { group == .bass || isPedalled }
        var isPedalled: Bool { group == .pedal }
        /// Each chord in two parts, one after the other.
        var isSplit: Bool { [.splitOuter, .splitLow, .splitHigh].contains(self) }
        /// What it is, where its name does not say it.
        var help: String? {
            switch self {
            case .solid: "All notes of the chord together, then the same chord in its next position."
            case .broken: "The notes of the chord one after the other, then the same in its next position."
            case .falling: "Broken chords whose notes go down while the positions go up, and the other way round."
            case .outer: "Only the lowest and the highest note of each position; the hand keeps the shape of the whole chord."
            case .splitOuter, .splitLow, .splitHigh: "Each position of the chord in two parts, one after the other, evenly: the hand stays where it is."
            case .heldOctaves: "The thumb and the fifth finger play octaves, a step down and a step up, while a finger between them holds its key down for the whole bar."
            case .full: "The chord with its lowest note doubled at the octave, four notes in each hand."
            case .locked: "The right hand plays chords, the left their highest note an octave lower."
            case .open: "The notes of the chord spread over more than an octave."
            case .leaps: "From the first note to each of the others in turn, a wider leap each time."
            case .held: "The thumb holds its key down while the other fingers play."
            case .reach: "Each hand leaps from one position to another and back, again and again, always the same two. The next passage begins on the next note of the key."
            case .five: "The first five notes of the scale, a finger on each: the hand stays in place, without thumb under."
            case .repeated: "You play each key four times with the fingers 4 3 2 1, or in triplets three times with 3 2 1."
            case .joined: "The pedal joins one chord to the next: lift it as you play the new chord, not before, and press it again at once, while your fingers still hold the keys."
            case .spread: "One hand after the other. The pedal holds the whole chord and changes with the first note of the next."
            case .sunk: "The left hand moves from the bass note up to the chords: the pedal holds the bass and changes with the next one."
            case .orders: "The same four notes in one of their 24 orders; each new key has the next order."
            default: nil
            }
        }
        /// The explanation beside its switch, where every one has its own.
        var about: String {
            switch self {
            case .run: "The notes one after the other, up and down again."
            case .octaves: "Each note together with the one an octave higher, in one hand."
            case .brokenOctaves: "Each note and the one an octave higher, one after the other, in one hand."
            case .tremolo: "The lowest note of the chord and the others in quick turns."
            case .thirds: "Two notes at once in one hand, a third apart."
            case .fourths: "Two notes at once in one hand, a fourth apart."
            case .sixths: "Two notes at once in one hand, a sixth apart."
            case .doubleTrills: "Two thirds side by side in quick turns, in one hand."
            case .trills: "Two neighbouring notes of the scale in quick turns."
            case .turns: "Around each note: the one above it, itself, the one below it, itself."
            case .pattern: "A short figure for the fingers that begins again on each step of the scale."
            case .alberti: "The notes of each chord in the order lowest, highest, middle, highest."
            case .waltz: "The bass note on the first beat, the chord on the two others."
            case .stride: "A low bass note, then the chord higher up, in turns."
            case .boogie: "A repeated bass figure of eighths, as in blues."
            case .walking: "A bass line with a new note on each beat."
            case .tenths: "The root of the chord, its fifth, its third an octave higher, and back; in the second half of the bar from the root an octave higher."
            default: help!
            }
        }
    }
    enum Motion: String, Codable, CaseIterable {
        case octave = "An octave apart", third = "A tenth apart", sixth = "A sixth apart", contrary = "Contrary", crossed = "Hands crossed", behind = "Left hand one position behind", chord = "Left hand holds the chord", cadence = "Left hand plays ii–V–I"
        /// Both hands play the same.
        var isParallel: Bool { self != .chord && self != .cadence }
    }
    enum Touch: String, Codable, CaseIterable { case plain = "As written", legato = "Legato", staccato = "Staccato", pairs = "Two-note slurs", rolled = "Rolled chords" }
    enum Lengths: String, Codable, CaseIterable { case even = "Even", dotted = "Long, short", snap = "Short, long", gallop = "Two short, one long", ladder = "2, 3 and 4 to a beat in turn" }
    enum Loudness: String, Codable, CaseIterable {
        case free = "Free", level = "One level", growing = "Growing", fading = "Fading", arch = "Growing, then fading", bowl = "Fading, then growing", echo = "Loud and soft in turn"
        case right = "Right hand louder", left = "Left hand louder"
        case top = "Highest note of each chord louder", bottom = "Lowest note of each chord louder"
        /// "Level" is what the app says of difficulty alone.
        var name: String { self == .level ? "The same throughout" : rawValue }
        /// One voice against the others instead of signs on the page.
        var isVoice: Bool { self == .top || self == .bottom }
    }

    var material = "major"
    var form = Form.run
    /// 0 right, 1 left, 2 both.
    var hands = 2
    var motion = Motion.octave
    var octaves = 2
    /// The note of the scale or chord that it begins on and turns at.
    var start = 0
    /// Notes to a beat, 1 to 9.
    var figure = 2
    var lengths = Lengths.even
    /// Per cent of a beat that the first of two eighths has.
    var swing = 50
    /// Of a chord in two parts the second one comes first.
    var turned = false
    /// How often each note or chord is struck.
    var repeats = 1
    /// The finger pattern, see `Pattern`; of `orders` the place in the row of 24, and which four notes.
    var pattern = "h1"
    var order = 0
    var four = [1, 2, 3, 5]
    /// Each group of four has another order, for the trial of a wall.
    var isMixed = false
    /// Of `reach`: what lies at both ends, and how far apart; `seed`: the number of the pair of positions, of `orders` that of the order; any number is taken.
    var leap = Leap()
    var seed = 0 { didSet { count() } }
    /// The variation whose notes or touch go on with `seed`: "start", "repeats" or "touches".
    var counted: String?
    var touch = Touch.plain
    /// The left hand's own.
    var leftTouch: Touch?
    var loudness = Loudness.free
    /// From which level to which one, as in Shade, and how many quarters each change takes; 0: the whole exercise.
    var softest = 2, loudest = 5, changes = 0
    /// Only these fingers, in turn. Of `held`: the finger that holds its key down.
    var given = ""
    var holder = 1
    /// An accent on every so many notes; 0 for none.
    var accent = 0
    /// Written as a technical test of the syllabus, see SyllabusForms.swift.
    var exam: Exam?

    var source: Material { Material.named[material]! }

    /// Only these notes or chords of it, three times.
    var cut: Range<Int>?

    /// The same with other fingers, each an exercise of its own: the thumb under the 2nd to the 5th one as in Hanon 32 to 35, trills, and what
    /// is held; how much harder than the plain form.
    static let fingered: [(id: String, form: Form, given: String, holder: Int, level: Double)] = [
        ("under3", .run, "123", 1, 0.2), ("under4", .run, "1234", 1, 0.4), ("under2", .run, "12", 1, 0.8), ("under5", .run, "12345", 1, 1.5),
        ("trills13", .trills, "13", 1, 0.3), ("trills12", .trills, "12", 1, 0.5), ("trills34", .trills, "34", 1, 1), ("trills45", .trills, "45", 1, 1.8),
        ("held5", .held, "", 5, 0.4), ("held3", .held, "", 3, 0.8)]
    private var other: (id: String, form: Form, given: String, holder: Int, level: Double)? {
        Self.fingered.first { $0.form == form && $0.given == given && $0.holder == (form == .held ? holder : 1) }
    }
    /// "run", or with fingers of its own "under3".
    var short: String { other?.id ?? form.short }
    /// How much harder those fingers are.
    var more: Double { other?.level ?? 0 }
    /// What it is, where its name does not say it.
    var help: String? {
        if let exam { return help(exam) }
        if form == .pattern, pattern.hasPrefix("h") {
            return "From “The Virtuoso Pianist” by Hanon, who wrote it in C major over two octaves. Here it comes in every key" + (source.steps.count == 7 ? ", with the fingers that are printed there." : ".")
        }
        guard form == .run, let other else { return form == .held ? "The \(["", "thumb", "second finger", "third finger", "fourth finger", "fifth finger"][holder]) holds its key down while the other fingers play." : form.help }
        return "The scale with fingers \(other.given.map(String.init).joined(separator: " ")) again and again: the thumb goes under the \([2: "second", 3: "third", 4: "fourth", 5: "fifth"][other.given.count]!) one, and the hand stays quiet. It takes black keys, too."
    }

    /// What its notes do that neither its name nor the page says.
    var ways: String {
        var out: [String] = []
        if material == "melodic", Set(hands(in: keys[7]).joined().joined().map { $0.key % 12 }).count > 7 { out.append("Melodic minor has its sixth and seventh note a half step higher on the way up; on the way down it is natural minor.") }
        if let nine = ["9": "C D E G B♭", "maj9": "C D E G B", "m9": "C D E♭ G B♭"][material] { out.append("The ninth lies next to the root, so that five fingers reach the five notes: \(nine).") }
        if form.isBass { out.append("A bar with the home chord is added at the end.") }
        if form == .reach, !leap.kind.isFind {
            out.append("The distance goes from the lowest note of one position to the lowest of the other, in the left hand from the highest to the highest. It ends on the nearest note of the key, so that it may be a half step more or less.")
        }
        return out.map { " " + $0 }.joined()
    }

    /// Whether the number of a finger stands at any of its notes.
    func hasNumbers(_ show: Technique.Fingers) -> Bool { show != .none && hands(in: keys[7]).enumerated().contains { !numbers($0, $1, show).isEmpty } }

    /// The key signatures that it can have, major or minor ones; a mode has that of the scale it is a part of.
    var keys: [MusicKey] { (0..<15).map { MusicKey(rawValue: $0 + (source.isMinor ? 15 : 0)) } }

    var name: String {
        if let exam { return name(exam) }
        let own = source, chord = own.isChord
        let what = switch form {
        case .run where other != nil: own.name + " scale, thumb under the \([2: "2nd", 3: "3rd", 4: "4th", 5: "5th"][given.count]!) finger"
        case .run: chord ? own.name.replacingOccurrences(of: " triad", with: "") + " arpeggio" : own.group == .modes || own.group == .scales || own.group == .symmetric ? own.name + " scale" : own.name
        case .solid: chord ? own.name + ", block chords" : own.name + ", sevenths on every step"
        case .broken: own.name + (chord ? ", broken chords" : ", broken sevenths on every step")
        case .octaves: own.name + " in octaves"
        case .brokenOctaves: own.name + " in broken octaves"
        case .heldOctaves: own.name + " in octaves with held notes inside"
        case .full: own.name + ", four-note chords with the octave"
        case .locked: own.name + ", locked hands"
        case .open: own.name + " in open position"
        case .tremolo: own.name + ", tremolo"
        case .leaps: own.name + ", growing leaps"
        case .outer: own.name + ", without the middle note"
        case .falling: own.name + ", broken against the direction"
        case .splitOuter: own.name + (turned ? ", the middle, then the outer notes" : ", outer notes, then the middle")
        case .splitLow: own.name + (turned ? ", upper notes, then the lowest" : ", lowest note, then the others")
        case .splitHigh: own.name + (turned ? ", highest note, then the others" : ", lower notes, then the highest")
        case .thirds, .fourths, .sixths: own.name + (own.group == .modes || own.group == .scales ? " scale" : "") + " in " + form.rawValue.lowercased()
        case .doubleTrills: own.name + ", trills in thirds"
        case .trills where other != nil: own.name + ", trills with \(given.map(String.init).joined(separator: " and "))"
        case .trills, .turns: own.name + ", " + form.rawValue.lowercased()
        case .held: own.name + (holder == 1 ? ", one note held" : ", one note held by the \(holder)\(holder == 3 ? "rd" : "th") finger")
        case .pattern: own.name + ", " + (Pattern.named(pattern).map { own.steps.count == 7 || $0.id.hasPrefix("h") ? $0.name : $0.up.map(String.init).joined(separator: " ") } ?? pattern)
        case .orders: own.name + ", " + (isMixed ? "in another order each time" : ordered.map(String.init).joined(separator: " "))
        case .five: own.name + ", five fingers in one place"
        case .repeated: own.name + ", each key with changing fingers"
        case .reach: leap.name
        case .alberti, .waltz, .stride, .boogie, .walking, .tenths, .joined, .spread, .sunk: own.name + ", " + form.rawValue.lowercased()
        }
        return what
    }

    /// A tone as it is written: letters counted from C0, and the sign.
    struct Tone: Hashable {
        let step: Int, alter: Int
        // Also below the keyboard, where an exercise is tried that does not fit.
        var key: Int { 12 * ((step + 70) / 7 - 9) + [0, 2, 4, 5, 7, 9, 11][(step + 70) % 7] + alter }
        var letter: String { ["C", "D", "E", "F", "G", "A", "B"][step % 7] }
    }

    /// The tonic for a signature: its letter 0 to 6 and its sign.
    static func tonic(_ sharps: Int, _ material: Material) -> (letter: Int, alter: Int) {
        let place = sharps + 1 + material.fifths       // F is 0
        let letter = [3, 0, 4, 1, 5, 2, 6][((place % 7) + 7) % 7]
        return (letter, Int((Double(place) / 7).rounded(.down)))
    }

    /// "F♯ Dorian scale": by the note that it is built on.
    func title(in key: MusicKey) -> String {
        if let exam { return title(exam, in: key) }
        if form.isBass || form == .reach { return "\(Self.name(of: Self.tonic(key.sharps, source))) \(source.isMinor ? "minor" : "major"): \(name)" }
        let proper = ["Dorian", "Phrygian", "Lydian", "Mixolydian", "Locrian", "Hirajoshi", "Kumoi"].contains { name.hasPrefix($0) }
        return Self.name(of: Self.tonic(key.sharps, source)) + " " + (proper ? name : name.prefix(1).lowercased() + name.dropFirst())
    }

    /// "Cm7, broken chords": the chord by its symbol, a scale by its name.
    func symbol(in key: MusicKey) -> String {
        guard source.isChord, form != .run else { return title(in: key) }
        let sign = ["M": "", "7": "7", "m7b5": "m7♭5", "mMaj7": "m(maj7)"][source.id] ?? source.id
        return Self.name(of: Self.tonic(key.sharps, source)) + sign + name.dropFirst(source.name.count)
    }

    static func name(of tonic: (letter: Int, alter: Int)) -> String {
        ["C", "D", "E", "F", "G", "A", "B"][tonic.letter] + String(repeating: tonic.alter < 0 ? "♭" : "♯", count: abs(tonic.alter))
    }

    static func pitch(of tonic: (letter: Int, alter: Int)) -> Int { (([0, 2, 4, 5, 7, 9, 11][tonic.letter] + tonic.alter) % 12 + 12) % 12 }

    /// Its signatures for the chosen keys, each of which stands for its first note: F♯m for F♯ Dorian.
    func keys(for chosen: Set<MusicKey>) -> [MusicKey] {
        let plain = Material.named[source.isMinor ? "minor" : "major"]!, tonics = (0..<15).map { Self.tonic($0 - 7, plain) }
        let open = tonics.enumerated().filter { chosen.contains(MusicKey(rawValue: $0.offset + (source.isMinor ? 15 : 0))) }.map(\.element)
        return keys.filter { key in
            let own = Self.tonic(key.sharps, source)
            // One that no key is written as, such as G♯ Phrygian's in flats, goes with the one that sounds the same.
            return tonics.contains { $0 == own } ? open.contains { $0 == own } : open.contains { Self.pitch(of: $0) == Self.pitch(of: own) }
        }
    }

    /// The four notes in the order that is meant.
    var ordered: [Int] { row(0, of: 2) }
    /// The same of one group among all of them: turned over in the second half, on the way down.
    func row(_ group: Int, of count: Int) -> [Int] {
        let own = Pattern.orders[((order + seed + (isMixed ? 5 * group : 0)) % 24 + 24) % 24].map { four[$0 % four.count] }, back = Pattern.turned(own)
        return 2 * group < count ? own : back.map { $0 - back.min()! + 1 }
    }

    /// The notes of the material upward from the tonic in this octave, `number` counting through the octaves.
    func tone(_ number: Int, _ sharps: Int, base: Int, down: Bool = false) -> Tone {
        let own = source, steps = down ? own.down ?? own.steps : own.steps, count = steps.count
        let octave = Int((Double(number) / Double(count)).rounded(.down)), (step, alter) = steps[number - octave * count]
        let (letter, sign) = Self.tonic(sharps, own), written = base * 7 + letter + step + 7 * octave
        // The sign that the major scale on this tonic has on that letter.
        let place = [3, 0, 4, 1, 5, 2, 6].firstIndex(of: letter)! + 7 * sign, major = place - 1
        let order = [3, 0, 4, 1, 5, 2, 6].firstIndex(of: (written % 7 + 7) % 7)!
        let usual = Int((Double(major - order + 6) / 7).rounded(.down))
        return Tone(step: written, alter: usual + alter)
    }

    /// The tones of a chord from any of them on: its inversions; in a scale of seven notes the seventh chord on every step.
    private var chord: [Int] { exam?.shape.isFull == true ? [0, 1, 2, 3] : source.isChord ? Array(source.steps.indices) : exam == nil ? [0, 2, 4, 6] : [0, 2, 4] }

    /// The two parts of a chord that come one after the other.
    private var parts: [[Int]] {
        let last = chord.count - 1, own = form == .splitOuter ? [[0, last], Array(1..<last)] : form == .splitLow ? [[0], Array(1...last)] : [Array(0..<last), [last]]
        return turned ? own.reversed() : own
    }

    /// The forms that make sense for this material.
    static func forms(_ material: Material) -> [Form] {
        if material.group == .changes {
            // The boogie's flat seventh goes against a major seventh.
            return Form.allCases.filter { $0.isBass && !($0 == .boogie && material.id == "twoFive") }
        }
        let seven = material.steps.count == 7, plain: [Form] = [.run, .solid, .broken, .octaves, .brokenOctaves]
        if material.isChord { return plain + (material.steps.count == 3 ? [.full, .outer] : []) + (material.steps.count < 5 ? [.falling, .splitOuter, .splitLow, .splitHigh] : []) + (material.steps.count < 5 ? [.open] : []) + [.tremolo, .leaps, .pattern, .orders] }
        return (seven ? plain + [.heldOctaves] : [.run, .octaves, .brokenOctaves]) + (material.isLocked ? [.locked] : []) + (seven || material.id == "chromatic" ? [.thirds, .fourths, .sixths] : []) + (seven ? [.doubleTrills] : [])
            + [.trills, .turns, .leaps] + (seven ? [.held, .reach, .five, .repeated] : []) + (material.id == "chromatic" ? [] : [.pattern, .orders])
    }

    /// Those that the automatic mode takes: the finger exercises and double notes in the plain scales.
    static func usual(_ material: Material) -> [Form] {
        forms(material).filter { form in
            switch form {
            case .run, .solid, .broken, .octaves, .brokenOctaves, .full, .locked, .open, .alberti, .waltz, .stride, .boogie, .walking, .tenths, .joined, .spread, .sunk: true
            case .tremolo: ["M", "m", "7", "dim7"].contains(material.id)
            case .outer, .falling, .splitOuter, .splitLow, .splitHigh: ["M", "m", "dim", "aug", "7"].contains(material.id)
            case .thirds, .sixths: ["major", "harmonic", "chromatic"].contains(material.id)
            case .heldOctaves, .fourths, .doubleTrills, .turns, .held, .pattern, .five, .repeated: ["major", "harmonic"].contains(material.id)
            case .trills, .leaps, .reach: ["major", "harmonic"].contains(material.id)
            case .orders: ["major", "minor", "M", "m", "7"].contains(material.id)
            }
        }
    }

    /// With it those that have fingers of their own, in the plain scales.
    static func versions(_ group: String) -> [String] {
        guard let own = Drill(group), ["major", "harmonic"].contains(own.material), own.form.short == group.split(separator: ":").last.map(String.init) else { return [group] }
        return [group] + fingered.filter { $0.form == own.form }.map { "\(own.material):\($0.id)" }
    }

    /// Of `repeated`: how often each key.
    private var again: Int { figure % 3 == 0 ? 3 : 4 }

    /// What one hand plays: groups of tones struck together, one after the other.
    private func line(_ sharps: Int, base: Int, upward: Bool, shift: Int = 0, left: Bool = false) -> [[Tone]] {
        let count = source.steps.count, top = count * range
        func at(_ number: Int, _ down: Bool) -> Tone { tone(number + start + shift, sharps, base: base, down: down) }
        let sign = upward ? 1 : -1, there = (0...top).map { (sign * $0, !upward) }, back = (0..<top).reversed().map { (sign * $0, upward) }, all = there + back
        // How far apart two notes in one hand are.
        let apart = source.id == "chromatic" ? [Form.thirds: 3, .fourths: 5, .sixths: 9] : [.thirds: 2, .fourths: 3, .sixths: 5]
        if let own = testLine(chord, left: left, { at($0, false) }) { return own }
        /// A pattern on each step up, and back.
        func moved(_ up: [Int], _ down: [Int]) -> [[Tone]] {
            (0..<top).flatMap { place in up.map { [at(sign * (place + $0 - 1), !upward)] } } + (0..<top).reversed().flatMap { place in down.map { [at(sign * (place + $0 - 1), upward)] } } + [[at(0, upward)]]
        }
        switch form {
        case .full: return all.map { place in chord.map { at(place.0 + $0, place.1) } + [at(place.0 + count, place.1)] }
        // On the first, the fourth and the fifth note of the scale: the octave, a step to one side, back, a step to the other. The fifth inside is struck with the first one.
        case .heldOctaves: return [0, 3, 4].enumerated().flatMap { bar, place in
            (0..<strikes(bar)).map { strike in
                let low = place - sign * [0, 1, 0, -1][strike % 4]
                return (strike == 0 ? [low, low + 4, low + count] : [low, low + count]).map { at($0, false) }
            }
        } + [[count, count + 4, 2 * count].map { at($0, false) }]
        // The right hand has the chord under each note, the left hand the note itself an octave lower.
        case .locked: return all.map { place in left ? [at(place.0, place.1)] : [-6, -4, -2, 0].map { at(place.0 + $0, place.1) } }
        case .open:
            let wide = count == 3 ? [0, 2, 4] : [0, 2, 3, 5]
            return there.dropLast().flatMap { place in wide.map { [at(place.0 + $0, false)] } } + there.reversed().flatMap { place in wide.reversed().map { [at(place.0 + $0, true)] } } + [[at(0, false)]]
        case .tremolo: return all.flatMap { place in (0..<8).map { beat in beat % 2 == 0 ? [at(place.0, place.1)] : chord.dropFirst().map { at(place.0 + $0, place.1) } } } + [chord.map { at($0, upward) }]
        case .outer: return all.map { [at($0.0, $0.1), at($0.0 + count - 1, $0.1)] }
        case .splitOuter, .splitLow, .splitHigh:
            let parts = parts
            return all.flatMap { place in parts.map { $0.map { at(place.0 + $0, place.1) } } } + [chord.map { at($0, upward) }]
        case .leaps: return all.dropFirst().dropLast().flatMap { [[at(0, $0.1)], [at($0.0, $0.1)]] } + [[at(0, upward)]]
        case .thirds, .fourths, .sixths:
            return all.map { place in
                let low = at(place.0, place.1), high = at(place.0 + apart[form]!, place.1)
                guard source.id == "chromatic" else { return [low, high] }
                return [low, Self.interval(above: low, form == .thirds ? 2 : form == .fourths ? 3 : 5, form == .thirds ? -1 : 0) ?? high]
            }
        case .trills: return all.flatMap { place in (0..<8).map { [at(place.0 + $0 % 2, false)] } } + [[at(0, upward)]]
        case .doubleTrills: return all.flatMap { place in (0..<8).map { beat in [0, 2].map { at(place.0 + beat % 2 + $0, false) } } } + [[at(0, upward), at(2, upward)]]
        case .turns: return all.flatMap { place in [1, 0, -1, 0].map { [at(place.0 + $0, place.1)] } } + [[at(0, upward)]]
        case .five: return [0, 1, 2, 3, 4, 3, 2, 1, 0, 2, 1, 3, 2, 4, 3, 1, 0].map { [at(sign * $0, !upward)] }
        case .repeated: return all.flatMap { place in (0..<again).map { _ in [at(place.0, place.1)] } } + [[at(0, upward)]]
        case .held: return all.dropLast().flatMap { place in movers(left).map { [at(place.0 + $0, false)] } } + [[at(0, false)]]
        case .pattern:
            let own = Pattern.named(pattern) ?? Pattern.ready[0]
            return moved(own.up, own.down)
        case .orders:
            return (0..<2 * top).flatMap { group in row(group, of: 2 * top).map { [at(sign * (min(group, 2 * top - 1 - group) + $0 - 1), (group < top) != upward)] } } + [[at(0, upward)]]
        case .alberti, .waltz, .stride, .boogie, .walking, .tenths, .joined, .spread, .sunk, .reach: return []
        case .run: return (there + back).map { [at($0.0, $0.1)] }
        case .octaves: return (there + back).map { [at($0.0, $0.1), at($0.0 + count, $0.1)] }
        case .brokenOctaves:
            let all = (there + back).flatMap { [[at($0.0, $0.1)], [at($0.0 + count, $0.1)]] }
            // A test ends on the lower note alone.
            return exam == nil ? all : all.dropLast()
        case .solid: return (there + back).map { place in chord.map { at(place.0 + $0, place.1) } }
        case .falling:
            return there.dropLast().flatMap { place in chord.reversed().map { [at(place.0 + sign * $0, false)] } } + there.dropFirst().reversed().flatMap { place in chord.map { [at(place.0 + sign * $0, true)] } } + [[at(0, false)]]
        case .broken:
            // In contrary motion each chord is mirrored as well.
            return there.dropLast().flatMap { place in chord.map { [at(place.0 + sign * $0, false)] } } + there.dropFirst().reversed().flatMap { place in chord.reversed().map { [at(place.0 + sign * $0, true)] } } + [[at(0, false)]]
        }
    }
}

extension Drill {
    /// How many tones of the scale or chord make a third, with which the other hand begins in tenths and sixths apart; nothing where they do not stand in thirds.
    private var third: Int? {
        let count = source.steps.count
        return source.isChord ? count < 5 ? 1 : nil : count == 12 ? 3 : count == 7 || source.group == .symmetric ? 2 : nil
    }
    /// Whether the hands can go side by side in this way.
    func goes(_ motion: Motion) -> Bool { ![.third, .sixth].contains(motion) || third != nil }
    /// Both hands play, the left one the mirror image of the right one.
    private var isMirrored: Bool { hands == 2 && motion == .contrary }

    /// Octaves, as many as the keyboard has for both hands.
    var range: Int {
        let most = switch form {
        case .run: 4
        case .tremolo, .trills, .doubleTrills, .turns, .held, .five, .heldOctaves: 1
        case .leaps, .pattern, .orders, .repeated: 2
        case .open: 3
        case .solid, .broken, .octaves, .brokenOctaves, .full, .thirds, .fourths, .sixths, .outer, .falling, .splitOuter, .splitLow, .splitHigh: 4
        case .locked: 2
        case .alberti, .waltz, .stride, .boogie, .walking, .tenths, .joined, .spread, .sunk, .reach: 1
        }
        // A pattern over the notes of a chord reaches far beyond the octave.
        let apart = motion != .contrary || hands < 2 ? 4 : form == .run ? 3 : source.isChord && (form == .pattern || form == .orders) ? 1 : 2
        return min(octaves, most, apart)
    }

    /// The tones of the right and the left hand; nothing for a hand that rests.
    func hands(in key: MusicKey) -> [[[Tone]]] {
        if exam != nil { return (0...1).map { staff in stretches(in: key).flatMap { $0.hands[staff].tones } } }
        if form.isBass { return bass(in: key).enumerated().map { staff, line in hands == 1 - staff ? [] : line.map(\.tones) } }
        // All notes of the key, from below the keyboard up.
        if form == .reach { return leap.lines((0..<70).map { tone($0, key.sharps, base: 0) }, hands: hands, figure: figure, number: seed) }
        return placed(in: key).hands
    }

    /// The same over as many octaves as the keyboard has for it.
    func fitted(in key: MusicKey, _ room: Room = .whole) -> Drill {
        var own = self
        own.octaves = own.range
        func fits() -> Bool {
            let keys = own.hands(in: key).joined().joined().map(\.key)
            return keys.allSatisfy((21...108).contains) && room.fits(keys)
        }
        while !fits(), own.octaves > 1 { own.octaves -= 1 }
        if !fits(), own.motion == .contrary { own.motion = .octave }
        return own
    }

    /// Whether a pattern lies on the keys that there are, with both hands, if need be over fewer octaves.
    @MainActor static func lies(_ group: String, in key: MusicKey, on room: Room) -> Bool {
        guard !room.isWhole, let drill = Drill(group) else { return true }
        // A test is played over all of its octaves, and where its hands lie is not the same in every key.
        if drill.exam != nil {
            let item = "\(group):\(key.rawValue)", own = ends[item] ?? {
                let keys = drill.hands(in: key).joined().joined().map(\.key)
                return [keys.min().map { ($0, keys.max()!) }]
            }()
            ends[item] = own
            return own[0].map { room.fits($0.low, $0.high) } ?? true
        }
        // It has the same distances in every key: from its tonic to its lowest and to its highest key. They are found one way after the other, until one lies there: one octave does for most, and all ways
        // of all exercises kept the page for half a second when a small keyboard was chosen.
        let root = tonic(key.sharps, drill.source), base = Tone(step: root.letter, alter: root.alter).key, ways = (1...max(1, drill.range)).map { (drill.motion, $0) } + (drill.motion == .contrary ? [(.octave, 1)] : [])
        func lies(_ end: (low: Int, high: Int)?) -> Bool { end.map { room.fits(base + $0.low, base + $0.high) } ?? false }
        if ends[group, default: []].contains(where: lies) { return true }
        for (motion, octaves) in ways.dropFirst(ends[group, default: []].count) {
            var own = drill
            (own.motion, own.octaves) = (motion, octaves)
            let home = MusicKey(rawValue: 7), root = tonic(home.sharps, drill.source), base = Tone(step: root.letter, alter: root.alter).key, keys = own.hands(in: home).joined().joined().map { $0.key - base }
            let end = keys.min().map { (low: $0, high: keys.max()!) }
            ends[group, default: []].append(end)
            if lies(end) { return true }
        }
        return ends[group, default: []].allSatisfy { $0 == nil }
    }
    /// Nothing for a way without notes.
    @MainActor private static var ends: [String: [(low: Int, high: Int)?]] = [:]

    /// Of the five places under a hand the one that is held.
    private func place(ofHolder left: Bool) -> Int { left ? 5 - holder : holder - 1 }
    /// The other four in the order in which they are struck, from the thumb's side on, or from the fifth finger's when that one holds.
    private func movers(_ left: Bool) -> [Int] {
        let own = (0...4).filter { $0 != place(ofHolder: left) }
        return (left == (holder < 5) ? [3, 2, 1, 0, 1, 2, 1, 2] : [0, 1, 2, 3, 2, 1, 2, 1]).map { own[$0] }
    }

    /// The note that one finger of each hand holds in each bar while the others move.
    func thumbs(in key: MusicKey) -> [[Tone]] {
        if form == .heldOctaves { return hands(in: key).enumerated().map { staff, line in staff == 1 && hands == 2 && !motion.isParallel ? [] : line.dropLast().filter { $0.count > 2 }.map { $0[1] } } }
        guard form == .held else { return [[], []] }
        let motion = hands == 2 ? motion : .octave
        let (_, base, low) = placed(in: key), count = source.steps.count, places = Array(0...count * range) + (1..<count * range).reversed()
        return (0...1).map { staff in
            guard hands != 1 - staff, staff == 0 || motion.isParallel else { return [] }
            let shift = place(ofHolder: staff == 1) + start + (motion == [.third, .sixth][staff] ? third ?? 0 : staff == 1 && motion == .behind ? -1 : 0)
            let own = staff == 0 ? base : low
            return places.map { place in tone((staff == 1 && motion == .contrary ? -place : place) + shift, key.sharps, base: own) }
        }
    }

    /// Whether a hand has to go to a key that the other one holds, strikes as well or has just left.
    static func meet(_ hands: [[Strike]]) -> Bool {
        let all = hands.map { line in zip(line, starts(line.map(\.length))).map { (keys: Set($0.tones.map(\.key)), start: $1, end: $1 + Int($0.length.ticks.rounded())) } }
        var first = 0
        for own in all[0] {
            while first < all[1].count, all[1][first].end < own.start - 2 { first += 1 }
            var next = first
            while next < all[1].count, all[1][next].start <= own.end + 2 {
                if !own.keys.isDisjoint(with: all[1][next].keys) { return true }
                next += 1
            }
        }
        return false
    }

    /// `base`, `low`: the octaves in which the right and the left hand begin, where they are an octave apart.
    func placed(in key: MusicKey) -> (hands: [[[Tone]]], base: Int, low: Int) {
        // A hand that spans an octave is two octaves from the other one: the thumbs would share a key.
        let letter = Self.tonic(key.sharps, source).letter, apart = [.octaves, .brokenOctaves, .heldOctaves, .full].contains(form) || exam?.shape.isFull == true ? 2 : 1
        // The right hand goes higher, or the left one where they are crossed, until no hand has to go to a key that the other one holds or has just left.
        var lift = 0, base = range > 2 || hands == 2 && motion == .crossed ? 3 : letter > 3 ? 3 : 4
        /// Of the chromatic scale a third is written as one, C and E♭, not C and D♯.
        func aThirdUp(_ base: Int, left: Bool = false) -> [[Tone]] {
            let own = line(key.sharps, base: base, upward: true, shift: third ?? 0, left: left)
            guard source.id == "chromatic" else { return own }
            return zip(own, line(key.sharps, base: base, upward: true, left: left)).map { high, low in zip(high, low).map { Self.interval(above: $1, 2, -1) ?? $0 } }
        }
        func both(_ base: Int) -> [[[Tone]]] {
            let right = motion == .third && hands == 2 ? aThirdUp(base + lift) : line(key.sharps, base: base + (motion == .crossed ? 0 : lift), upward: true)
            let left = motion == .contrary && hands == 2 ? line(key.sharps, base: base - apart, upward: false, left: true)
                : hands == 2 && !motion.isParallel ? held(in: key, base: base - 1, bars: bars(of: right.count))
                : motion == .sixth && hands == 2 ? aThirdUp(base - apart, left: true)
                : line(key.sharps, base: hands < 2 ? base - 1 : motion == .crossed ? base + apart + lift : base - apart, upward: true, shift: hands == 2 && motion == .behind ? -1 : 0, left: true)
            return [hands == 1 ? [] : right.flatMap { Array(repeating: $0, count: struck) }, hands == 0 ? [] : motion.isParallel || hands == 1 ? left.flatMap { Array(repeating: $0, count: struck) } : left]
        }
        /// The lowest and the highest key where both hands play, an octave or two apart; one alone lies where it lies then.
        func ends(_ base: Int) -> (low: Int, high: Int) {
            let keys = both(base).joined().joined().map(\.key), low = keys.min() ?? 60, high = keys.max() ?? 60
            return (hands == 0 ? low - 12 * apart : low, hands == 1 ? high + 12 * apart : high)
        }
        func fit() {
            // An octave lower where the whole then lies nearer to the middle of the keyboard, between E4 and F4.
            while ends(base).low + ends(base).high > 141 { base -= 1 }
            while both(base).joined().joined().contains(where: { $0.key > 108 }) { base -= 1 }
            while both(base).joined().joined().contains(where: { $0.key < 21 }) { base += 1 }
        }
        fit()
        func meets() -> Bool {
            // With a rest after each chord the other hand has left the key a beat before.
            if exam?.rests == true { return false }
            let own = both(base), lengths = timed(own[0].count)
            return Self.meet([zip(own[0], lengths).map { ($0, $1) }, own[1].enumerated().map { ($1, motion.isParallel ? lengths[$0] : Sheet.Length(type: 1)) }])
        }
        if hands == 2 {
            // What is held stands in `thumbs` and not in these lines: a sixth apart the left hand would go to the key that the right thumb has only just left.
            if form == .held, !motion.isParallel || motion == .sixth { lift = 1; fit() }
            while lift < 3, meets() { lift += 1; fit() }
        }
        return motion == .crossed ? (both(base), base, base + 1 + lift) : (both(base), base + lift, base - 1)
    }
}

extension Drill {
    /// How often each note is struck: what alternates by itself is not repeated.
    var struck: Int { [.run, .solid, .octaves, .full, .locked, .thirds, .fourths, .sixths, .outer].contains(form) ? repeats : 1 }

    /// The metre: 3/4 for a waltz.
    var time: Sheet.Time { Sheet.Time(beats: form == .waltz ? 3 : 4) }

    /// So many equal notes in a beat.
    static func even(_ figure: Int) -> [Sheet.Length] {
        let written = [1: (4, 1), 2: (8, 1), 3: (8, 2), 4: (16, 1), 5: (16, 4), 6: (16, 4), 7: (16, 4), 8: (32, 1), 9: (32, 8)][figure] ?? (8, 1)
        return Array(repeating: Sheet.Length(type: written.0, actual: written.1 == 1 ? 1 : figure, normal: written.1), count: figure)
    }

    /// The lengths of the notes of one beat, in this bar.
    private func beat(_ bar: Int) -> [Sheet.Length] {
        if form == .held { return Array(repeating: Sheet.Length(type: 8), count: 2) }
        let long: [Sheet.Length] = switch figure {
        case 1, 2: [Sheet.Length(type: 8, dots: 1), Sheet.Length(type: 16)]
        case 3: [Sheet.Length(type: 4, actual: 3, normal: 2), Sheet.Length(type: 8, actual: 3, normal: 2)]
        case 4: [Sheet.Length(type: 16, dots: 1), Sheet.Length(type: 32), Sheet.Length(type: 16, dots: 1), Sheet.Length(type: 32)]
        default: Self.even(figure)
        }
        return switch lengths {
        case .even: Self.even(figure)
        case .dotted: long
        case .snap: Array(long.reversed())
        case .ladder: Self.even([2, 3, 4][bar % 3])
        // Within a beat where there are four notes to one; else over two beats, see `timed`.
        case .gallop: [Sheet.Length(type: 16), Sheet.Length(type: 16), Sheet.Length(type: 8)]
        }
    }

    /// How many notes fill this bar.
    private func strikes(_ bar: Int) -> Int { lengths == .gallop && figure < 4 ? 6 : 4 * beat(bar).count }

    /// The length of each of so many notes; the last one lasts to the end of its bar, unless it is off the beat.
    func timed(_ count: Int) -> [Sheet.Length] {
        var out: [Sheet.Length] = [], beats = 0
        while out.count < count { out += lengths == .gallop && figure < 4 && form != .held ? Self.even(2 - beats % 2) : beat(beats / 4); beats += 1 }
        out.removeLast(out.count - count)
        let begun = out.dropLast().reduce(0) { $0 + $1.ticks }.rounded(), off = Int(begun) % 480
        if off == 0 {
            let left = 4 - Int(begun) / 480 % 4
            out[count - 1] = [1: Sheet.Length(type: 4), 2: Sheet.Length(type: 2), 3: Sheet.Length(type: 2, dots: 1), 4: Sheet.Length(type: 1)][left]!
        }
        return out
    }

    func bars(of count: Int) -> Int { Int((timed(count * struck).reduce(0) { $0 + $1.ticks } / 1920).rounded(.up)) }

    /// The lengths of what each hand plays.
    func lengths(in key: MusicKey) -> [[Sheet.Length]] {
        if exam != nil { return (0...1).map { staff in stretches(in: key).flatMap { $0.hands[staff].lengths } } }
        if form.isBass { return bass(in: key).enumerated().map { staff, line in hands == 1 - staff ? [] : line.map(\.length) } }
        return hands(in: key).enumerated().map { staff, line in
            line.isEmpty ? [] : staff == 1 && hands == 2 && !motion.isParallel ? line.map { _ in Sheet.Length(type: 1) } : timed(line.count)
        }
    }

    /// When each of them begins, in ticks.
    static func starts(_ lengths: [Sheet.Length]) -> [Int] {
        var now = 0.0
        return lengths.map { length in defer { now += length.ticks }; return Int(now.rounded()) }
    }
}

// MARK: A smaller part

extension Drill {
    /// Its notes stand one by one in time, so that some of them can be played by themselves.
    var canBeCut: Bool { exam == nil && !form.isBass && ![.held, .heldOctaves, .reach].contains(form) && (motion.isParallel || hands < 2) }

    /// The notes around one of them: two before and after it, of a scale or broken chords four, as many as lie under the hand and a turn
    /// of it. Nothing where that is nearly all of it.
    func around(_ place: Int, in key: MusicKey) -> Range<Int>? {
        let count = hands(in: key).map(\.count).max() ?? 0, side = [.run, .broken, .falling, .open, .pattern, .orders, .turns].contains(form) ? 4 : 2
        guard canBeCut, count > 3 * side else { return nil }
        let low = max(0, min(place - side, count - 2 * side - 1))
        return low..<low + 2 * side + 1
    }

    /// Which of its notes or chords begins at this tick or lasts there.
    func place(at tick: Int, _ staff: Int, in key: MusicKey) -> Int? {
        let lengths = lengths(in: key)
        return Self.starts(lengths[staff].isEmpty ? lengths[1 - staff] : lengths[staff]).lastIndex { $0 <= tick }
    }

    /// Some of it: its notes, their lengths to the end of a bar, and how many bars that is.
    func part(_ line: [[Tone]]) -> [[Tone]] { cut.map { Array(line[$0.clamped(to: line.indices)]) } ?? line }
}

// MARK: Fingers

extension Drill {
    /// The finger, 1 for the thumb, of each note of a scale or an arpeggio that goes on over the octaves. The thumb takes white
    /// keys, the tonic first; the fourth finger takes a black one if it can. That gives the usual fingering of all major and
    /// minor scales and of all arpeggios.
    static func cycle(_ keys: [Int], left: Bool) -> [Int] {
        let count = keys.count
        let black = isBlack
        if count == 12 {
            return keys.map { black($0) ? 3 : [left ? 4 : 5, left ? 11 : 0].contains($0 % 12) ? 2 : 1 }
        }
        func key(_ number: Int) -> Int { keys[number % count] + 12 * (number / count) }
        var best = (cost: Double.infinity, fingers: [Int]())
        for set in 1..<(1 << count) {
            let thumbs = (0..<count).filter { set >> $0 & 1 == 1 }
            var cost = black(keys[0]) && !keys.allSatisfy(black) || thumbs.contains(0) ? 0.0 : 10, fingers = Array(repeating: 0, count: count)
            for (index, thumb) in thumbs.enumerated() {
                // The right hand's group goes from its thumb up to the next one, the left hand's from the one before up to it.
                let next = index + 1 < thumbs.count ? thumbs[index + 1] : thumbs[0] + count
                let group = left ? (thumb + 1...next).reversed().map { $0 } : Array(thumb..<next)
                guard group.count <= 4 else { cost = .infinity; break }
                cost += (black(key(group[0])) ? 100 : 0) + 12 + (count > 4 ? group.count < 2 ? 120 : group.count < 3 ? 8 : 0 : 0) + (group.count == 2 && group[0] % count == 0 ? 0.5 : 0)
                if group.count == 4, count > 4 { cost += (black(key(group[3])) ? 0 : 3) + (group[0] % count == 0 ? 0.5 : 0) }
                if count <= 4 { cost += 0.3 * Double(abs(key(group.last!) - key(group[0]))) }
                for (finger, number) in group.enumerated() { fingers[number % count] = finger + 1 }
                if count == 3, group.count == 3 {
                    // Over a fourth it is the fourth finger; the left hand's third one takes a black key a major third up.
                    let last = group[2], before = key(last + count) - key(last + count - 1), wide = abs(key(last) - key(group[1])) >= 5
                    fingers[last % count] = wide || left && !(before >= 4 && black(key(last))) ? 4 : 3
                }
            }
            if cost < best.cost { best = (cost, fingers) }
        }
        return best.fingers
    }

    private static func isBlack(_ key: Int) -> Bool { [1, 3, 6, 8, 10].contains((key % 12 + 12) % 12) }

    /// Of a major or minor arpeggio that begins on its third or fifth: the thumb takes the first note, or where that is black the next white one, upward in the right hand and
    /// downward in the left one; the others follow as the hand lies over them. So it stands in the tables of vitapiano.com for all keys.
    static func inversion(_ keys: [Int], left: Bool) -> [Int] {
        let white = keys.indices.filter { !isBlack(keys[$0]) }, thumb = left ? white.contains(0) ? 0 : white.last ?? 0 : white.first ?? 0
        let group = (0..<3).map { left ? thumb - $0 : thumb + $0 }, own = group.map { keys[($0 + 3) % 3] + ($0 < 0 ? -12 : $0 > 2 ? 12 : 0) }
        // The third finger where no fourth lies under the hand, or on a black key next to a minor third; else the fourth one.
        let near = abs(own[1] - own[0]), far = abs(own[2] - own[1]), isThird = far < 5 && (near < 5 || far == 3 && isBlack(own[2]))
        var fingers = [0, 0, 0]
        for (place, finger) in zip(group, [1, 2, isThird ? 3 : 4]) { fingers[(place + 3) % 3] = finger }
        return fingers
    }

    /// For the tones of a chord, from the lowest up.
    static func shape(_ keys: [Int], left: Bool) -> [Int] {
        if keys.count == 5 { return left ? [5, 4, 3, 2, 1] : [1, 2, 3, 4, 5] }
        if keys.count == 4 { return left ? [5, 3, 2, 1] : [1, 2, 3, 5] }
        let wide = left ? keys[1] - keys[0] : keys[2] - keys[1]
        return left ? [5, wide >= 5 ? 2 : 3, 1] : [1, wide >= 5 ? 2 : 3, 5]
    }

    /// The fingers of a hand for all that it plays.
    func fingers(_ staff: Int, _ line: [[Tone]]) -> [[Int]] {
        let left = staff == 1, count = source.steps.count
        // In contrary motion the left hand's first note is its highest one.
        let isLow = left && !isMirrored
        if form == .reach { return [] }
        if let own = testFingers(staff, line, chord.count) { return own }
        if !given.isEmpty, form != .held {
            // The left hand's as in a mirror; a scale has them the other way round on its way back.
            let own = given.compactMap(\.wholeNumberValue), row = isLow && form != .repeated ? own.reversed() : own
            return line.indices.map { index in
                guard line[index].count == 1 else { return [] }
                return [row[(form == .run ? min(index, line.count - 1 - index) : index) % row.count]]
            }
        }
        // The same key again with the next finger.
        if struck > 1 { return form == .run ? line.indices.map { [max(1, min(4, struck) - $0 % struck)] } : [] }
        func outer(_ tone: Tone) -> Int { Self.isBlack(tone.key) ? 4 : 5 }
        switch form {
        case .octaves: return line.map { left ? [outer($0[0]), 1] : [1, outer($0[1])] }
        case .brokenOctaves: return line.enumerated().map { [($0 % 2 == 0) == left ? outer($1[0]) : 1] }
        case .heldOctaves: return line.map { $0.count > 2 ? Self.shape($0.map(\.key), left: left) : left ? [5, 1] : [1, 5] }
        case .full: return line.map { chord in
            // Over a fourth it is the third finger, over a third the fourth one.
            let wide = left ? chord[1].key - chord[0].key : chord[3].key - chord[2].key
            return left ? [5, wide >= 5 ? 3 : 4, 2, 1] : [1, 2, wide >= 5 ? 3 : 4, 5]
        }
        case .locked:
            guard left else { return line.map { Self.shape($0.map(\.key), left: false) } }
            var run = self
            run.form = .run
            return run.fingers(staff, line)
        case .open:
            let size = count == 3 ? 3 : 4, own = size == 3 ? left ? [5, 2, 1] : [1, 2, 5] : left ? [5, 3, 2, 1] : [1, 2, 3, 5], half = (line.count - 1 - size) / 2
            return line.indices.map { $0 == line.count - 1 ? [left ? 5 : 1] : [$0 < half ? own[$0 % size] : own.reversed()[($0 - half) % size]] }
        case .outer: return line.map { _ in left ? [5, 1] : [1, 5] }
        case .splitOuter, .splitLow, .splitHigh:
            return line.indices.map { index in
                let all = (index == line.count - 1 ? line[index] : line[index - index % 2] + line[index - index % 2 + 1]).map(\.key).sorted(), own = Self.shape(all, left: left)
                return line[index].map { own[all.firstIndex(of: $0.key)!] }
            }
        case .doubleTrills: return line.indices.map { ($0 % 2 == 0) ? left ? [5, 3] : [1, 3] : left ? [4, 2] : [2, 4] }
        case .trills: return line.indices.map { [($0 % 2 == 0) == left ? 3 : 2] }
        case .turns: return line.indices.map { [(left ? [2, 3, 4, 3] : [4, 3, 2, 3])[$0 % 4]] }
        case .five:
            let places = Set(line.map { $0[0].key }).sorted()
            return line.map { [left ? 5 - places.firstIndex(of: $0[0].key)! : 1 + places.firstIndex(of: $0[0].key)!] }
        case .repeated: return line.indices.map { [$0 == line.count - 1 ? 1 : again - $0 % again] }
        case .held: return line.indices.map { [$0 == line.count - 1 ? left ? 5 : 1 : left ? 5 - movers(true)[$0 % 8] : movers(false)[$0 % 8] + 1] }
        case .pattern, .orders:
            if form == .pattern, let printed = Pattern.named(pattern)?.printed, !printed.isEmpty {
                // They are those of a scale with a note on every letter: where the notes lie farther apart, no hand reaches them so.
                guard count == 7 else { return [] }
                let rows = isLow ? [printed[1], printed[3]] : [printed[0], printed[2]], half = (line.count - 1) / 2
                return line.indices.map { [$0 == line.count - 1 ? isLow ? 5 : 1 : rows[$0 / half][$0 % half % rows[0].count]] }
            }
            let own = form == .orders ? ordered : Pattern.named(pattern)?.up ?? [], places = Set(own).sorted()
            guard places.count < 6 else { return [] }
            // From the outer hand's end on, a finger for each note, with one left out where a note is; the left hand's as in a mirror.
            var hand = [1]
            for index in places.indices.dropFirst() { hand.append(min(hand[index - 1] + places[index] - places[index - 1], 6 - places.count + index)) }
            let down = Pattern.named(pattern)?.down ?? [], half = (line.count - 1) / 2
            func finger(_ note: Int, _ row: [Int]) -> Int {
                let rank = Set(row).sorted().firstIndex(of: note)!
                return isLow ? 6 - hand[rank] : hand[rank]
            }
            return line.indices.map { index in
                if index == line.count - 1 { return [isLow ? 5 : 1] }
                if form == .orders { let row = row(index / 4, of: line.count / 4); return [finger(row[index % 4], row)] }
                return index < half ? [finger(own[index % own.count], own)] : [finger(down[(index - half) % down.count], down)]
            }
        case .tremolo, .leaps, .reach, .thirds, .fourths, .sixths, .alberti, .waltz, .stride, .boogie, .walking, .tenths, .joined, .spread, .sunk: return []
        case .solid: return line.map { Self.shape($0.map(\.key), left: left) }
        case .broken, .falling:
            let size = chord.count
            return stride(from: 0, to: line.count, by: size).flatMap { first -> [[Int]] in
                guard first + size <= line.count else { return [[isLow ? 5 : 1]] }
                let keys = line[first..<first + size].map { $0[0].key }, falls = keys[1] < keys[0], fingers = Self.shape(keys.sorted(), left: left)
                return (falls ? fingers.reversed() : fingers).map { [$0] }
            }
        case .run:
            let keys = line.map { $0[0].key }, turn = keys.count / 2, rises = keys[1] > keys[0], isInverted = source.isChord && start % count != 0
            // Books have fingers for the inversions of major and minor chords alone.
            if isInverted, !["M", "m"].contains(material) { return [] }
            // By the degree that the first note is, up and down on their own: melodic minor differs.
            func degrees(_ part: ArraySlice<Int>, rises: Bool) -> [Int] {
                let up = rises ? Array(part) : part.reversed(), tonic = (count - start % count) % count
                let shift = up.count > count && !isInverted ? tonic : 0, tones = (0..<count).map { up[(shift + $0) % count] + (shift + $0) / count * 12 }
                let own = isInverted ? Self.inversion(tones, left: left) : Self.cycle(tones, left: left)
                let all = up.indices.map { own[(($0 - shift) % count + count) % count] }
                return rises ? all : all.reversed()
            }
            var fingers = degrees(keys[...turn], rises: rises).dropLast() + degrees(keys[turn...], rises: !rises)
            // The outermost note has no thumb after it.
            let outermost = left ? keys.min()! : keys.max()!
            for index in keys.indices where keys[index] == outermost && fingers[index] == 1 {
                fingers[index] = source.isChord ? 5 : min(5, fingers[index > 0 ? index - 1 : 1] + 1)
            }
            // The usual fingering begins with the second finger where the fourth one would have a thumb after it.
            if !left, !isInverted, fingers[0] == 4, fingers[1] == 1 { (fingers[0], fingers[fingers.count - 1]) = (2, 2) }
            return fingers.map { [$0] }
        }
    }

    /// Where numbers stand: at each note, or only where the hand turns or takes another shape.
    func numbers(_ staff: Int, _ line: [[Tone]], _ show: Technique.Fingers) -> [(Int, [Int])] {
        guard !line.isEmpty, form != .reach, !form.isPedalled else { return [] }
        // What the left hand holds under the right one has none.
        if staff == 1, hands == 2, !motion.isParallel || form.isBass { return [] }
        let all = fingers(staff, line), keys = line.map { $0[0].key }
        return all.indices.filter { index in
            guard !all[index].isEmpty else { return false }
            guard show == .turns, index > 0, form == .run || given.isEmpty else { return true }
            // Once upward, and once downward from the top.
            if !given.isEmpty { return index < given.count || index >= line.count / 2 && index < line.count / 2 + given.count }
            if struck > 1 { return index < struck }
            // A pattern where it comes for the first time, upward and downward.
            let size = [.trills: 8, .doubleTrills: 8, .turns: 4, .held: 8, .five: 5, .repeated: again, .orders: 4, .open: source.steps.count == 3 ? 3 : 4, .pattern: Pattern.named(pattern)?.up.count ?? 8][form], half = (line.count - 1) / 2
            switch form {
            case .full: return all[index] != all[index - 1]
            case .heldOctaves: return line[index].count > 2 && all[index] != all[..<index].last { $0.count > 2 }
            case .trills, .doubleTrills, .turns, .held, .five, .repeated, .orders, .open, .pattern: return index < size! || (form == .orders || form == .pattern) && index >= half && index < half + size!
            case .tremolo, .leaps, .reach, .thirds, .fourths, .sixths, .alberti, .waltz, .stride, .boogie, .walking, .tenths, .joined, .spread, .sunk: return false
            case .octaves, .solid, .outer: return all[index] != all[index - 1]
            case .splitOuter, .splitLow, .splitHigh: return index < 2 || all[index] != all[index - 2]
            case .locked: return staff == 0 && all[index] != all[index - 1]
            case .brokenOctaves: return index == 1 || all[index] != all[index - 2]
            case .broken, .falling:
                let size = chord.count, group = index / size
                return group == 0 || (group + 1) * size > all.count || all[(group - 1) * size..<group * size] != all[group * size..<(group + 1) * size]
            case .run: return keys[index] == keys.max()! || keys[index] == keys.min()! || ((keys[index] > keys[index - 1]) == (staff == 0)) != (all[index][0] > all[index - 1][0])
            }
        }.map { ($0, all[$0]) }
    }
}

// MARK: What a session goes through

/// Technique by hand: every chosen material in every chosen form, each in all chosen keys, one after the other.
struct Technique: Codable, Equatable {
    enum Fingers: String, Codable, CaseIterable { case none = "None", turns = "Where the hand turns", all = "Every note" }
    /// The way from key to key.
    enum Order: String, Codable, CaseIterable {
        case fourths = "Fourths", fifths = "Fifths", half = "Half steps", whole = "Whole steps", thirds = "Minor thirds", majorThirds = "Major thirds", tritones = "Tritones", random = "Random"

        /// By the first notes of the material, from C on.
        func sorted(_ keys: [MusicKey], _ material: Material) -> [MusicKey] {
            guard self != .random else { return keys.shuffled() }
            let step = [Order.fourths: 5, .fifths: 7, .half: 1, .whole: 2, .thirds: 3, .majorThirds: 4, .tritones: 6][self]!, circles = 12 % step == 0 ? step : 1
            let places = (0..<circles).flatMap { first in (0..<12 / circles).map { (first + $0 * step) % 12 } }
            func place(_ key: MusicKey) -> Int { places.firstIndex(of: Drill.pitch(of: Drill.tonic(key.sharps, material)))! }
            return keys.sorted { (place($0), abs($0.sharps), $0.sharps) < (place($1), abs($1.sharps), $1.sharps) }
        }
    }

    var materials: Set = ["major", "harmonic"]
    var forms: Set = [Drill.Form.run]
    /// Of the finger patterns.
    var patterns: Set = ["h1"]
    /// Of the leaps: from what to what, and how far.
    var leaps: Set = [Leap.Kind.notes]
    var reaches: Set = [12]
    /// The next note of a leap shows when the one before it was struck, also in the automatic mode.
    var oneByOne = false
    /// Hands, octaves, rhythm and the rest, the same for all of them.
    var drill = Drill()
    var keys = MusicKey.major.union(MusicKey.minor)
    var order = Order.fourths
    /// Quarter notes a minute, and how often an exercise comes in each key.
    var tempo = 60
    var times = 1
    /// Faster when it is clean.
    var pushes = false
    /// What stands on the page; what is hidden comes up bar by bar, once it was played.
    enum Page: String, Codable, CaseIterable { case notes = "The notes", symbol = "The chord symbol or name", nothing = "Only what comes next" }
    var page = Page.notes
    /// Without a beat: the player says when it is over.
    var isFree = false
    /// Another loudness each time: those that went worst.
    var changes = false
    /// Whether another loudness than the signs ask for is a mistake, or only told.
    var dynamics = Options.Judged.shown
    var fingers = Fingers.turns
    /// The automatic mode: only the chosen materials, forms and keys; before a new one; notes a minute at the start of the check-up and at the most; per cent by
    /// which that changes, and of the exercises that come with something else about them once they are firm.
    var chosen = false
    var practice = PracticeRound.free
    var first = 120
    var most = 480
    var varied = 50
    /// The app goes no slower by itself, in beats a minute; 0: no limit of its own.
    var slowest = 0
    /// Per cent of its last tempo at which leaps have to be clean in every key before wider ones, or those of more notes, come in.
    var opens = 60
    /// Real pieces that have the pattern of an exercise: by hand in its place; in the automatic mode after it, once its slowest key is clean at so many per cent of its goal.
    var inPieces = false
    var pieces = true
    var piecesFrom = 40

    /// The hands one after the other or together is chosen with the hands.
    private var chosenLeaps: [Leap] {
        Leap.Kind.allCases.filter(leaps.contains).flatMap { kind in kind.isFind ? [Leap(kind, isApart: drill.leap.isApart)] : Leap.reaches.filter(reaches.contains).map { Leap(kind, $0, isApart: drill.leap.isApart) } }
    }

    /// "major:run", in the order in which they are listed.
    var groups: [String] {
        Material.all.filter { materials.contains($0.id) }.flatMap { own in
            Drill.forms(own).filter(forms.contains).flatMap { form -> [String] in
                switch form {
                case .pattern:
                    let named = Pattern.ready.map(\.id).filter(patterns.contains), typed = patterns.filter { id in !Pattern.ready.contains { $0.id == id } }.sorted()
                    return (named + typed).map { "\(own.id):\($0)" }
                case .reach: return chosenLeaps.map { "\(own.id):\($0.id)" }
                default: return ["\(own.id):\(form.short)"]
                }
            }
        }
    }

    /// Everything once.
    var list: [(drill: Drill, key: MusicKey)] {
        var orders = 0
        return groups.flatMap { group in
            var next = drill, own = Drill(group)!
            (next.material, next.form, next.pattern, next.leap) = (own.material, own.form, own.pattern, own.leap)
            next.start = next.form.isBass ? 0 : drill.start % next.source.steps.count
            own = next
            return order.sorted(own.keys(for: keys), own.source).flatMap { key in
                (0..<times).map { _ in
                    // Every key has the next order of the four notes.
                    if own.form == .orders { (own.order, orders) = (orders % 24, orders + 1) }
                    if own.form == .locked || own.form == .reach || !own.goes(own.motion) { own.motion = .octave }
                    if own.form == .reach { (own.octaves, own.start, own.seed) = (1, 0, 0) }
                    if own.form == .reach, own.leap.kind.isFind { (own.figure, own.lengths) = (1, .even) }
                    return (own, key)
                }
            }
        }
    }

    /// The same exercise in every key is one, whose speed is pushed through all of them.
    struct Exercise {
        var drill: Drill
        let keys: [MusicKey]
        /// In the record of the speeds; with another loudness it is the same one.
        var id: String {
            var own = drill
            own.shade = nil
            return own.id
        }
        func name(_ key: Int) -> String { String(drill.title(in: MusicKey(rawValue: key)).prefix { $0 != " " }) }
        /// Where it stands: from the tempo that is set up to the first mistake, or up to that tempo. Nothing when it is put away. `anyway`: it comes all the same, without
        /// those that were played so already.
        @MainActor func climb(_ own: Technique, anyway: Set<String>? = nil, reads: Bool = true, _ push: Push) -> Climb? {
            let keys = keys.map(\.rawValue), start = own.pushes ? own.tempo : min(push.firstTempo, own.tempo), most = own.pushes ? max(Climb.fastest, own.tempo) : own.tempo
            // Where the user has it begin slower, it may be as slow as that.
            let least = own.pushes ? min(own.slowest, own.tempo) : own.slowest
            return Speeds.shared.climb(id, keys, start: start, upTo: most, least: least, reads: reads, push) ?? anyway.flatMap { Speeds.shared.climb(anyway: id, keys, start: start, most: most, limit: most, least: least, had: $0, push) }
        }
    }

    var exercises: [Exercise] {
        var out: [Exercise] = []
        for (drill, key) in list {
            if let last = out.last, last.drill.group == drill.group {
                if !last.keys.contains(key) { out[out.count - 1] = Exercise(drill: last.drill, keys: last.keys + [key]) }
            } else { out.append(Exercise(drill: drill, keys: [key])) }
        }
        return out
    }

    /// All items of the automatic mode, the easy ones first: "major:run:7", the last number the key.
    var items: [String] {
        let plain = chosen && !groups.isEmpty ? groups : Material.all.flatMap { own in Drill.usual(own).flatMap { form in form == .pattern ? Pattern.ready.map { "\(own.id):\($0.id)" } : form == .reach ? Leap.ready.map { "\(own.id):\($0.id)" } : ["\(own.id):\(form.short)"] } }
        let every = plain.flatMap(Drill.versions)
        var all: [(level: Double, item: String)] = []
        for group in every {
            let drill = Drill(group)!, open = !chosen || keys.isEmpty ? drill.keys : drill.keys(for: keys)
            for key in open.sorted(by: { $0.place < $1.place }) {
                all.append((drill.source.level + drill.level + 0.35 * key.place, "\(group):\(key.rawValue)"))
            }
        }
        return all.enumerated().sorted { ($0.element.level, $0.offset) < ($1.element.level, $1.offset) }.map(\.element.item)
    }
}

extension Drill.Form {
    var short: String { "\(self)" }
    /// By that name; to look through all of them for each exercise took most of the time in which the weakest area is found.
    fileprivate static let named = Dictionary(uniqueKeysWithValues: allCases.map { ($0.short, $0) })
    /// How much harder than the scale it is, and how many notes or chords of it are played in the time of one note of that.
    private var measure: (level: Double, pace: Double) {
        switch self {
        case .run: (0, 1)
        case .solid: (1, 0.35)
        case .broken: (1, 0.9)
        case .octaves: (3, 0.5)
        case .brokenOctaves: (3, 0.7)
        // After all other octaves: it is rare, and a strain for the hand.
        case .heldOctaves: (9.5, 0.3)
        case .full: (2.5, 0.3)
        case .locked: (2.5, 0.35)
        case .open: (2, 0.8)
        case .tremolo: (2.5, 0.9)
        case .leaps: (2, 0.6)
        case .reach: (0, 0.3)
        case .outer: (0.8, 0.4)
        case .falling: (1.3, 0.85)
        case .splitOuter, .splitLow, .splitHigh: (1.4, 0.6)
        case .thirds: (4.5, 0.4)
        case .fourths, .sixths: (5, 0.35)
        case .doubleTrills: (5, 0.6)
        case .trills: (2, 1.1)
        case .turns: (1.5, 1)
        case .held: (2.5, 0.6)
        case .five: (-1.5, 1)
        case .repeated: (4, 0.9)
        case .pattern: (1, 1)
        case .orders: (1.5, 0.9)
        case .alberti: (0.5, 0.9)
        case .waltz: (1, 0.45)
        case .stride: (3, 0.45)
        case .boogie: (2, 0.8)
        case .walking: (1.5, 0.45)
        case .tenths: (3, 0.7)
        case .joined: (0.5, 0.25)
        case .spread: (1.5, 0.5)
        case .sunk: (2, 0.3)
        }
    }
    var level: Double { measure.level }
    var pace: Double { measure.pace }
}

extension Drill {
    /// Hanon's numbers come in their order.
    /// How many of its notes or chords are played in the time of one note of a scale.
    var pace: Double { form == .reach ? leap.kind.pace : form.pace }
    var level: Double { form == .reach ? leap.level : form.level + more + (form == .pattern && pattern.hasPrefix("h") ? 0.08 * Double(Int(pattern.dropFirst()) ?? 0) : 0) }
}

extension Drill {
    /// The groups that take turns from day to day.
    enum Family: String, CaseIterable { case scales = "Scales", arpeggios = "Arpeggios", chords = "Chords", octaves = "Octaves", double = "Double notes", fingers = "Fingers", leaps = "Leaps", left = "Left hand", pedal = "Pedal"
        var about: String {
            switch self {
            case .scales: "the notes of a key up and down, and five fingers in one place"
            case .arpeggios: "the notes of a chord one after the other"
            case .chords: "chords struck together, or split between the fingers"
            case .octaves: "octaves in one hand, together or broken, and growing leaps"
            case .double: "thirds, fourths and sixths in one hand"
            case .fingers: "trills, turns, patterns, and one key with changing fingers"
            case .leaps: "far keys, without a look at the hands"
            case .left: "Alberti bass, waltz, stride, boogie, walking bass and broken tenths"
            case .pedal: "chords and bass notes joined or held by the right pedal"
            }
        }
    }
    var family: Family {
        switch form {
        case .run: source.isChord ? .arpeggios : .scales
        case .five: .scales
        case .broken, .open, .falling: .arpeggios
        case .solid, .full, .locked, .tremolo, .outer, .splitOuter, .splitLow, .splitHigh: .chords
        case .octaves, .brokenOctaves, .heldOctaves, .leaps: .octaves
        case .reach: .leaps
        case .thirds, .fourths, .sixths, .doubleTrills: .double
        case .trills, .turns, .held, .pattern, .orders, .repeated: .fingers
        case .alberti, .waltz, .stride, .boogie, .walking, .tenths: .left
        case .joined, .spread, .sunk: .pedal
        }
    }

    /// Of "major:run", also with a key behind it.
    init?(_ group: String) {
        let parts = group.split(separator: ":").map(String.init)
        guard parts.count > 1, Material.named[parts[0]] != nil else { return nil }
        // The tests have a "-" in their names, all others have none.
        if parts[1].contains("-"), let own = Syllabus.drills["\(parts[0]):\(parts[1])"] {
            self = own
            return
        }
        material = parts[0]
        if let form = Form.named[parts[1]] { self.form = form } else if let own = Self.fingered.first(where: { $0.id == parts[1] }) { (form, given, holder) = (own.form, own.given, own.holder) } else if Pattern.named(parts[1]) != nil { (form, pattern) = (.pattern, parts[1]) } else if let own = Leap(id: parts[1]) { (form, leap) = (.reach, own) } else { return nil }
    }

    static func split(_ item: String) -> (group: String, key: MusicKey)? {
        let parts = item.split(separator: ":")
        guard parts.count == 3, let key = Int(parts[2]) else { return nil }
        return ("\(parts[0]):\(parts[1])", MusicKey(rawValue: key))
    }

    /// What can be different about an exercise of the automatic mode once it is firm; what comes more often stands there twice. The hands never cross: that comes only where it is chosen.
    static func variations(_ group: String) -> [String] {
        let own = Drill(group)!
        // Short notes show whether the pedal joins them.
        if own.form.isPedalled { return ["staccato"] }
        if own.form.isBass { return ["swing", "legato"] }
        if own.form == .reach { return ["next", "next", "staccato"] }
        if own.more > 0, own.form == .run { return ["staccato", "legato", "accents", "dotted", "snap"] }
        var all = ["staccato", "legato", "pairs", "accents"]
        if own.form != .held { all += ["dotted", "snap", "swing"] }
        if own.form == .locked { all += ["start", "touches"] } else if ![.held, .trills, .doubleTrills, .five, .repeated].contains(own.form) { all += ["start", "contrary", "touches"] }
        if own.form == .run { all += ["triplets", "fives", "sevens", "ladder"] + (own.goes(.third) ? ["tenths", "sixths"] : []) + ["repeats", "chord"] + (own.hasCadence ? ["cadence"] : []) }
        if [.solid, .full].contains(own.form) { all += ["rolled", "repeats"] }
        if own.form == .octaves { all.append("repeats") }
        if own.source.isChord, [.solid, .broken, .falling, .outer].contains(own.form) || own.form.isSplit { all += ["behind", "symbol", "symbol"] }
        if own.source.steps.count == 3, [.broken, .falling].contains(own.form) { all.append("gallop") }
        if own.form.isSplit { all += ["turned", "turned"] }
        return all
    }

    /// The exercise of the automatic mode: rhythm and octaves by the notes a minute. No beat is faster than `Climb.fastest`: from there on there are more notes to it.
    /// `value`: in these note values, whatever the speed.
    init(_ group: String, speed: Double, value: Int? = nil, hand: Int?, variation: String?) {
        self.init(group)!
        // A test is written in one way.
        if exam != nil { return }
        hands = hand ?? 2
        figure = value ?? (speed < 110 ? 1 : speed < 240 ? 2 : 4)
        if form == .held { figure = 2 }
        // The hand travels, the fingers do not run: no shorter than eighth notes. Of what is to be found each second beat is a rest.
        if form == .reach { figure = leap.kind.isFind ? 1 : min(2, value ?? 1) }
        if form.isBass { figure = [.alberti: value.map { $0 < 4 } ?? (speed < 200) ? 2 : 4, .boogie: 2, .tenths: 2, .spread: 2][form] ?? 1 }
        if form == .orders { four = source.isChord ? [1, 2, 3, 4] : [1, 2, 3, 5] }
        octaves = switch form {
        case .full, .heldOctaves, .open, .thirds, .fourths, .sixths, .leaps, .reach, .pattern, .orders, .tremolo, .trills, .doubleTrills, .turns, .held, .five, .repeated, .alberti, .waltz, .stride, .boogie, .walking, .tenths, .joined, .spread, .sunk: 1
        case .run: speed < 90 ? 1 : speed < 320 ? 2 : 4
        case .solid, .locked, .outer: speed < 60 ? 1 : 2
        case .broken, .falling: speed < 150 ? 1 : 2
        case .splitOuter, .splitLow, .splitHigh: speed < 100 ? 1 : 2
        case .octaves, .brokenOctaves: speed < 100 ? 1 : 2
        }
        switch variation {
        case "staccato": touch = .staccato
        case "legato": touch = .legato
        case "pairs": touch = .pairs
        case "accents": accent = figure > 1 ? 3 : 2
        case "triplets": figure = speed < 360 ? 3 : 6
        case "contrary": motion = .contrary
        case "tenths": motion = .third
        case "sixths": motion = .sixth
        case "behind": motion = .behind
        case "turned": turned = true
        case "gallop": (figure, lengths) = (figure == 4 ? 4 : 2, .gallop)
        case "chord": motion = .chord
        case "cadence": motion = .cadence
        case "fives": figure = 5
        case "sevens": figure = 7
        case "ladder": (figure, lengths) = (2, .ladder)
        case "dotted": (figure, lengths) = (figure == 4 ? 4 : 2, .dotted)
        case "snap": (figure, lengths) = (figure == 4 ? 4 : 2, .snap)
        case "swing": (figure, swing) = (form.isBass ? figure : 2, 67)
        case "rolled": touch = .rolled
        case "start", "repeats", "touches":
            counted = variation
            count()
        case "arch": loudness = .arch
        case "bowl": loudness = .bowl
        case "right": loudness = .right
        case "left": loudness = .left
        default: break
        }
    }

    /// One after the other: the notes to begin on, two to four times, and which hand is legato.
    private mutating func count() {
        func place(of count: Int) -> Int { (seed % count + count) % count }
        switch counted {
        case "start": start = 1 + place(of: source.steps.count - 1)
        case "repeats": repeats = 2 + place(of: 3)
        case "touches": (touch, leftTouch) = place(of: 2) == 0 ? (.legato, .staccato) : (.staccato, .legato)
        default: break
        }
    }

    /// The same in every version of the app, for the record.
    var id: String {
        var extra = [hands < 2 ? "h\(hands)" : "", motion == .octave ? "" : "\(motion)", start > 0 ? "s\(start)" : "", touch == .plain ? "" : "\(touch)", accent > 0 ? "a\(accent)" : ""]
        extra += [leftTouch.map { "l\($0)" } ?? "", lengths == .even ? "" : "\(lengths)", swing == 50 ? "" : "w\(swing)", struck == 1 ? "" : "x\(repeats)"]
        extra += [loudness == .free ? "" : "\(loudness)Louder" + (loudness != .level && (softest, loudest, changes) == (2, 5, 0) ? "" : "\(softest)\(loudest)b\(changes)"), cut.map { "c\($0.lowerBound)-\($0.upperBound)" } ?? "", form == .orders ? "n" + ordered.map(String.init).joined() : "", given.isEmpty || more > 0 ? "" : "g\(given)", form.isSplit && turned ? "turned" : ""]
        return "\(group):\(octaves)o\(figure)" + extra.filter { !$0.isEmpty }.map { ":" + $0 }.joined()
    }

    /// What is asked for beside its name.
    var details: [String] {
        if let exam { return details(exam) }
        var out = [hands == 0 ? "right hand" : hands == 1 ? "left hand" : motion == .octave || form.isBass ? "" : motion == .contrary ? "contrary motion"
            : motion == .chord && !source.isChord ? "left hand holds the \(source.steps.contains { $0.step == 6 } ? "seventh " : "")chord on the first note"
            : (motion == .third || motion == .sixth) && source.isChord ? "beginning a \(motion == .third ? "tenth" : "sixth") apart" : motion.rawValue.prefix(1).lowercased() + motion.rawValue.dropFirst()]
        if form == .reach, hands == 2 { out = [leap.isApart || !leap.fitsBoth ? "one hand after the other" : "both hands, in mirror image"] }
        out += [form.isBass || form == .reach || form == .five ? "" : range == 1 ? "1 octave" : "\(range) octaves", start > 0 ? "from note \(start + 1)" : ""]
        out.append(leftTouch.map { "right \(touch.rawValue.lowercased()), left \($0.rawValue.lowercased())" } ?? (touch == .plain ? "" : touch.rawValue.lowercased()))
        out += [accent > 0 ? "accent on every \(accent == 2 ? "2nd" : accent == 3 ? "3rd" : "\(accent)th") note" : "", lengths == .even || form == .held ? "" : lengths.rawValue.lowercased(), swing == 50 ? "" : "swing \(swing) : \(100 - swing)"]
        out += [cut == nil ? "" : "only the notes where it goes wrong, three times", struck == 1 ? "" : "each \(struck) times", shade?.name ?? "", given.isEmpty || form == .held || form == .trills && more > 0 ? "" : "fingers " + given.map(String.init).joined(separator: " ")]
        return out.filter { !$0.isEmpty }
    }
}
