import Foundation

/// The charts beside what is played on the page of free play: which of them are open, and the key that they are for. Each has its own button and is closed at first; what is open stays so the next time.
struct FreeCharts: Codable, Equatable {
    enum Chart: String, CaseIterable {
        case fifths = "Circle of fifths", chords = "Chords of the key", scale = "Scales", shapes = "Chord shapes", intervals = "Intervals"
    }

    private(set) var open: Set<Chart> = []
    private(set) var key = MusicKey(rawValue: 7)
    /// An entry of `Material`, on the tonic of the key.
    private(set) var scale = "major"
    /// The note from which the chord shapes go up, as half steps above C.
    private(set) var root = 0
    /// All kinds of chords among the shapes, not the usual ones alone.
    private(set) var hasAllKinds = false

    init() {}

    private enum Name: CodingKey { case open, key, scale, root, hasAllKinds }
    /// What another version wrote and this one does not know leaves the rest as it is.
    init(from decoder: Decoder) throws {
        let kept = try decoder.container(keyedBy: Name.self)
        open = Set(try kept.decodeIfPresent([String].self, forKey: .open)?.compactMap(Chart.init) ?? [])
        if let own = try kept.decodeIfPresent(Int.self, forKey: .key), 0..<30 ~= own { key = MusicKey(rawValue: own) }
        if let own = try kept.decodeIfPresent(String.self, forKey: .scale), Self.scales.contains(where: { $0.id == own }) { scale = own }
        if let own = try kept.decodeIfPresent(Int.self, forKey: .root), 0..<12 ~= own { root = own }
        hasAllKinds = try kept.decodeIfPresent(Bool.self, forKey: .hasAllKinds) ?? false
    }
    func encode(to encoder: Encoder) throws {
        var out = encoder.container(keyedBy: Name.self)
        try out.encode(Chart.allCases.filter(open.contains).map(\.rawValue), forKey: .open)
        try out.encode(key.rawValue, forKey: .key)
        try out.encode(scale, forKey: .scale)
        try out.encode(root, forKey: .root)
        try out.encode(hasAllKinds, forKey: .hasAllKinds)
    }

    private static let name = "freePlayCharts"
    static var kept: FreeCharts { Kept.defaults(FreeCharts.self, name, "the charts of Free play") ?? FreeCharts() }
    func keep() { Kept.set(self, Self.name) }

    /// In the order of their buttons.
    var shown: [Chart] { Chart.allCases.filter(open.contains) }
    mutating func turn(_ chart: Chart) { open.formSymmetricDifference([chart]) }

    /// The other charts go with the key: a major scale for a major key, a minor one for a minor key, and the chord shapes from its tonic. A scale of the other kinds stays.
    mutating func choose(_ new: MusicKey) {
        if new.isMinor != key.isMinor, ["major", "minor", "harmonic", "melodic"].contains(scale) { scale = new.isMinor ? "minor" : "major" }
        (key, root) = (new, new.tonic.key % 12)
    }
    /// A place of the circle is tapped: of its two names the one with fewer signs, and at the next tap the other one.
    mutating func tap(_ field: Fifths.Field) {
        let keys = field.keys
        choose(keys.firstIndex(of: key).map { keys[($0 + 1) % keys.count] } ?? keys[0])
    }
    mutating func choose(scale id: String) { if Self.scales.contains(where: { $0.id == id }) { scale = id } }
    mutating func turnKinds() { hasAllKinds.toggle() }
    mutating func choose(root new: Int) { root = (new % 12 + 12) % 12 }
}

extension MusicKey {
    /// Its first note, in the octave from middle C up.
    var tonic: Written {
        let place = sharps + (isMinor ? 4 : 1), letter = [3, 0, 4, 1, 5, 2, 6][(place + 7) % 7]
        return Written(step: 28 + letter, alter: place < 0 ? -1 : place > 6 ? 1 : 0)
    }
}

// MARK: The chords of the key

extension FreeCharts {
    /// A place of the key with its triad and its seventh chord.
    struct Place: Equatable {
        let triad: Numeral, seventh: Numeral
        init(_ triad: String, _ seventh: String) { (self.triad, self.seventh) = (Numeral(triad), Numeral(seventh)) }
    }
    static let major = [Place("I", "Imaj7"), Place("ii", "ii7"), Place("iii", "iii7"), Place("IV", "IVmaj7"), Place("V", "V7"), Place("vi", "vi7"), Place("vii°", "viiø7")]
    /// Natural minor, and what its raised seventh note makes of the chords on 5 and 7: V and vii° lead to i.
    static let minor = [Place("i", "i7"), Place("ii°", "iiø7"), Place("♭III", "♭IIImaj7"), Place("iv", "iv7"), Place("v", "v7"), Place("V", "V7"), Place("♭VI", "♭VImaj7"), Place("♭VII", "♭VII7"), Place("vii°", "vii°7")]

    /// Its notes are equally far apart.
    private static let even = ChordType(rawValue: "dim7")!

    static let minorWords = "V and vii° have the raised seventh note of the key, v and ♭VII the natural one."

    var places: [Place] { key.isMinor ? Self.minor : Self.major }

    /// Major, minor or diminished, by the third and the fifth; nothing for a chord that has neither in the usual way.
    static func sound(_ type: ChordType) -> String? {
        let own = Set(type.intervals.map(\.semitones))
        return own.isSuperset(of: [4, 7]) ? "M" : own.isSuperset(of: [3, 7]) ? "m" : own.isSuperset(of: [3, 6]) ? "d" : nil
    }

    /// Whether this chord is the one on that place: on its root, with its third and fifth, and with no note from outside of the key. D7 is no ii of C major.
    func isPlayed(_ place: Place, _ chord: Chord?) -> Bool {
        guard let chord, chord.type.intervals.count > 2 else { return false }
        let tonic = key.tonic.key, own = key.isMinor ? [0, 2, 3, 5, 7, 8, 10, 11] : [0, 2, 4, 5, 7, 9, 11]
        // A diminished seventh chord has its name from its lowest note: Bdim7 in A minor is vii°7, G♯dim7, over its third.
        if chord.type == Self.even { return place.seventh.type == Self.even && (chord.root - tonic - place.seventh.semitones + 120) % 3 == 0 }
        return (chord.root - tonic - place.triad.semitones + 120) % 12 == 0 && Self.sound(chord.type) == Self.sound(place.triad.type)
            && chord.pitchClasses.allSatisfy { own.contains(($0 - tonic + 120) % 12) }
    }

    static let circleWords = "Tap a key: the other charts go with it. Yellow: the major and minor chords with the notes of its signature. Green: the chord you play."

    /// The fields of the circle on which the major and minor chords of the key stand: its own and those beside it.
    static func near(_ key: MusicKey) -> Set<Fifths.Field> {
        let place = Fifths.Field(key).place
        return Set([-1, 0, 1].flatMap { step in [false, true].map { Fifths.Field(place: place + step, isMinor: $0) } })
    }
    /// The field of a chord: on the circle a key and its home chord have one name.
    static func field(_ chord: Chord?) -> Fifths.Field? {
        guard let chord, let sound = sound(chord.type), sound != "d" else { return nil }
        // So many fifths from C, or from A for a minor chord.
        return Fifths.Field(place: 7 * (chord.root + (sound == "m" ? 3 : 0)), isMinor: sound == "m")
    }
}

// MARK: The scales

extension FreeCharts {
    static let scales = Material.all.filter { [.scales, .modes, .pentatonic, .symmetric].contains($0.group) && $0.id != "chromatic" }
    var material: Material { Material.named[scale]! }

    struct Degree: Equatable { let note: Written, number: String }

    /// The notes of a scale from a tonic up, each with its number: 1 ♭3 for the first and the lowered third.
    static func degrees(_ steps: [(step: Int, alter: Int)], from tonic: Written) -> [Degree] {
        steps.map { step, alter in
            let plain = Written(step: tonic.step + step, alter: 0), key = tonic.key + Written.naturals[step] + alter
            return Degree(note: Written(step: plain.step, alter: key - plain.key), number: (alter == 0 ? "" : alter < 0 ? "♭" : "♯") + "\(step + 1)")
        }
    }
    var degrees: [Degree] { Self.degrees(material.steps, from: key.tonic) }
    /// From the top down, where the scale has other keys on that way.
    var down: [Degree]? {
        guard let way = material.down.map({ Self.degrees($0, from: key.tonic) }), Set(way.map { $0.note.key % 12 }) != Set(degrees.map { $0.note.key % 12 }) else { return nil }
        return way.reversed()
    }
    /// "E♭ harmonic minor".
    var title: String { key.tonic.name + " " + material.name.prefix(1).lowercased() + material.name.dropFirst() }
}

/// Some keys of a keyboard as they are drawn, from a white one to a white one.
struct DrawnKeys {
    let keys: ClosedRange<Int>
    init(_ low: Int, _ high: Int) { keys = (Fingers.isBlack(low) ? low - 1 : low)...(Fingers.isBlack(high) ? high + 1 : high) }

    var whites: [Int] { keys.filter { !Fingers.isBlack($0) } }
    /// Shares of the width and the height; a black key lies over the edge between two white ones.
    func box(_ key: Int) -> (x: Double, y: Double, width: Double, height: Double) {
        let wide = 1 / Double(whites.count), before = Double(whites.filter { $0 < key }.count)
        return Fingers.isBlack(key) ? (before * wide - 0.31 * wide, 0, 0.62 * wide, 0.62) : (before * wide, 0, wide, 1)
    }
}

// MARK: The chord shapes

extension FreeCharts {
    /// Every kind of chord over its own root: first those of three notes and more that songs and jazz charts have, the most frequent one before the others, then the rest.
    static let kinds: [ChordType] = {
        let shares = FrequentChord.all.reduce(into: [ChordType: Double]()) { if $1.bass == nil, $1.type.intervals.count > 2 { $0[$1.type, default: 0] += $1.share(.both) } }
        // Of equal ones the order of the table stays.
        return ChordType.allCases.enumerated().sorted { a, b in
            let (one, other) = (shares[a.element] ?? 0, shares[b.element] ?? 0)
            return one == other ? a.offset < b.offset : one > other
        }.map(\.element)
    }()
    /// So many of them stand there at first.
    static let usual = 12
    var shapes: [Chord] { Self.kinds.prefix(hasAllKinds ? Self.kinds.count : Self.usual).map { Chord(root: root, type: $0) } }
    var kindsWords: String { hasAllKinds ? "Only the \(Self.usual) usual ones" : "All \(Self.kinds.count) kinds" }
    /// By its name, and by its keys: those of C6 can be named Am7 over C.
    func isPlayed(_ shape: Chord, _ chord: Chord?, _ shown: [Int]) -> Bool {
        chord.map { $0.root == shape.root && $0.type == shape.type } ?? false || Set(shown.map { $0 % 12 }) == Set(shape.pitchClasses)
    }
}

// MARK: The intervals

extension FreeCharts {
    struct Distance: Equatable { let keys: Int, name: String, other: String?, letters: [Int] }
    /// From one key to the next, up to the octave. Six half steps have two names, by how they are written.
    static let distances = [
        Distance(keys: 1, name: "Minor second", other: "half step", letters: [1]), Distance(keys: 2, name: "Major second", other: "whole step", letters: [1]),
        Distance(keys: 3, name: "Minor third", other: nil, letters: [2]), Distance(keys: 4, name: "Major third", other: nil, letters: [2]),
        Distance(keys: 5, name: "Perfect fourth", other: nil, letters: [3]), Distance(keys: 6, name: "Tritone", other: "augmented fourth, diminished fifth", letters: [3, 4]),
        Distance(keys: 7, name: "Perfect fifth", other: nil, letters: [4]), Distance(keys: 8, name: "Minor sixth", other: nil, letters: [5]), Distance(keys: 9, name: "Major sixth", other: nil, letters: [5]),
        Distance(keys: 10, name: "Minor seventh", other: nil, letters: [6]), Distance(keys: 11, name: "Major seventh", other: nil, letters: [6]), Distance(keys: 12, name: "Octave", other: nil, letters: [7]),
    ]
    static let distanceWords = "These are the usual names. By its letters an interval can have another one: C–E♭ is a minor third, C–D♯ an augmented second."

    /// "C–E♭", from the tonic of the key; "C–F♯, C–G♭".
    func example(_ distance: Distance) -> String {
        let tonic = key.tonic
        return distance.letters.map { letters in
            let plain = Written(step: tonic.step + letters, alter: 0)
            return tonic.name + "–" + Written(step: plain.step, alter: tonic.key + distance.keys - plain.key).name
        }.joined(separator: ", ")
    }

    /// Two keys: the distance within the octave, and how many octaves are added to it. Nothing for one key, or for more.
    static func distance(_ keys: [Int]) -> (own: Distance, octaves: Int)? {
        guard keys.count == 2, let low = keys.min(), let high = keys.max(), high > low else { return nil }
        let octaves = (high - low - 1) / 12
        return (distances[high - low - 1 - 12 * octaves], octaves)
    }
    /// "Major third", "Major third and an octave", "3 octaves".
    static func words(_ keys: [Int]) -> String? {
        distance(keys).map { own, octaves in
            octaves == 0 ? own.name : own.keys == 12 ? "\(octaves + 1) octaves" : own.name + " and " + (octaves == 1 ? "an octave" : "\(octaves) octaves")
        }
    }
}

// MARK: Where the signatures stand around the circle

extension FreeCharts {
    /// Shares of the side of the chart, from its middle: the circle's radius, and a signature's width and height.
    static let radius = 0.31, sign = (width: 0.17, height: 0.09)
    /// A key signature by its place. Where a place has two names, both signatures stand there.
    static func signatures(_ place: Int) -> [(sharps: Int, x: Double, y: Double)] {
        let keys = Fifths.Field(place: place, isMinor: false).keys, angle = Double(place) * .pi / 6, points: [(Double, Double)] = switch place {
        case 5: [(0.205, 0.385), (0.385, 0.345)]
        case 6: [(0, 0.365), (0, 0.455)]
        case 7: [(-0.205, 0.385), (-0.385, 0.345)]
        default: [(0.41 * sin(angle), -0.42 * cos(angle))]
        }
        return zip(keys, points).map { ($0.sharps, $1.0, $1.1) }
    }
}
