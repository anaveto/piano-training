import Foundation

/// Leaps between two positions of a hand, back and forth, the same for four bars: from the middle of the keyboard outwards and back, from a small
/// reach to four octaves, from one note to whole chords. The next passage begins on the next degree of the key. Both hands go in mirror image.
struct Leap: Codable, Hashable {
    /// What lies at both ends. `find`: nothing before it, the hand comes from off the keys.
    enum Kind: String, Codable, CaseIterable {
        case notes = "1-1", notePair = "1-2", pairs = "2-2", noteTriad = "1-3", triads = "3-3", noteChord = "1-4", chords = "4-4", mixed = "all"
        case findNote = "f1", findPair = "f2", findTriad = "f3", findChord = "f4"

        var name: String {
            switch self {
            case .notes: "note to note"
            case .notePair: "one note to two, and back"
            case .pairs: "two notes to two"
            case .noteTriad: "note to triad, and back"
            case .triads: "triad to triad"
            case .noteChord: "note to whole chord, and back"
            case .chords: "whole chord to whole chord"
            case .mixed: "notes and chords mixed"
            case .findNote: "find a note"
            case .findPair: "find two notes"
            case .findTriad: "find a triad"
            case .findChord: "find a whole chord"
            }
        }
        /// How many notes are struck at the two ends in turn; nothing for any number.
        var ends: [Int] {
            switch self {
            case .notes: [1, 1]
            case .notePair: [1, 2]
            case .pairs: [2, 2]
            case .noteTriad: [1, 3]
            case .triads: [3, 3]
            case .noteChord: [1, 4]
            case .chords: [4, 4]
            case .mixed: []
            case .findNote: [1]
            case .findPair: [2]
            case .findTriad: [3]
            case .findChord: [4]
            }
        }
        var isFind: Bool { ends.count == 1 }
        /// How many of its leaps are played in the time of one note of a scale.
        var pace: Double { [.notes: 0.3, .notePair: 0.27, .pairs: 0.25, .noteTriad: 0.24, .triads: 0.22, .noteChord: 0.22, .chords: 0.2, .mixed: 0.2][self] ?? 0.22 }
    }

    /// As far as the hand moves, from the inner note of one position to that of the other, in half steps.
    static let reaches = [4, 7, 12, 16, 24, 36, 48]
    static func name(_ reach: Int) -> String { [4: "a third", 7: "a fifth", 12: "an octave", 16: "a tenth", 24: "two octaves", 36: "three octaves", 48: "four octaves"][reach] ?? "\(reach) half steps" }

    var kind = Kind.notes
    var reach = 12
    /// First the right hand by itself, then the left one.
    var isApart = false

    var id: String { "leap.\(kind.rawValue).\(kind.isFind ? 0 : reach).\(isApart ? "a" : "t")" }
    var name: String { "\(kind.isFind ? "" : "leaps, ")\(kind.name)\(kind.isFind ? " from off the keys" : ", up to \(Self.name(reach))")" }

    init(_ kind: Kind = .notes, _ reach: Int = 12, isApart: Bool = false) { (self.kind, self.reach, self.isApart) = (kind, kind.isFind ? 0 : reach, isApart) }

    init?(id: String) {
        let parts = id.split(separator: ".").map(String.init)
        guard parts.count == 4, parts[0] == "leap", let kind = Kind(rawValue: parts[1]), let reach = Int(parts[2]) else { return nil }
        self.init(kind, reach, isApart: parts[3] == "a")
    }

    /// The way of the automatic mode: single notes from a small reach to a large one, then two notes, triads and whole chords. Each first with
    /// the hands one after the other.
    static let ready: [Leap] = {
        let all: [(Kind, [Int])] = [(.notes, [4, 7, 12]), (.findNote, [0]), (.notes, [16, 24]), (.notePair, [7, 12, 24]), (.findPair, [0]), (.pairs, [7, 12, 24]), (.noteTriad, [7, 12, 24]), (.findTriad, [0]), (.triads, [7, 12, 24]),
                                    (.noteChord, [7, 12, 24]), (.findChord, [0]), (.chords, [12, 24]), (.mixed, [24]),
                                    (.notes, [36]), (.notePair, [36]), (.pairs, [36]), (.noteTriad, [36]), (.triads, [36]), (.noteChord, [36]), (.chords, [36]), (.mixed, [36]), (.notes, [48])]
        return all.flatMap { kind, reaches in reaches.flatMap { [Leap(kind, $0, isApart: true), Leap(kind, $0)] } }.filter { $0.isApart || $0.fitsBoth }
    }()
    /// Of 10,000 times that a hand goes farther than a step in the music of the app, up to so far: 1,478,000 times in 78,925 extracts, each hand by itself
    /// (tools/count-leaps.py). What is found from off the keys comes after a rest; `mixed` are the ends that have no way of their own.
    private static let counts: [Kind: [Int: Double]] = [
        .notes: [4: 2262, 7: 2127, 12: 1332, 16: 132, 24: 90, 36: 12, 48: 2], .notePair: [7: 1076, 12: 411, 24: 160, 36: 9], .pairs: [7: 608, 12: 95, 24: 38, 36: 3],
        .noteTriad: [7: 285, 12: 175, 24: 107, 36: 6], .triads: [7: 125, 12: 15, 24: 4, 36: 0.1], .noteChord: [7: 41, 12: 14, 24: 16, 36: 2], .chords: [12: 25, 24: 1, 36: 0.1],
        .mixed: [24: 446, 36: 6], .findNote: [0: 186], .findPair: [0: 118], .findTriad: [0: 59], .findChord: [0: 14]]
    /// How often it comes in music: a leap that is worked twice, one hand after the other and both at once, weighs as much as one that is worked once.
    var often: Double {
        let own = Self.counts[kind]!
        return (own.filter { $0.key >= reach }.min { $0.key < $1.key }?.value ?? own.max { $0.key < $1.key }!.value) / (fitsBoth ? 2 : 1)
    }
    private static let places = Dictionary(uniqueKeysWithValues: ready.enumerated().map { ($1, $0) })
    var level: Double { 0.12 * Double(Self.places[self] ?? 0) }

    // MARK: What is played

    /// Whether the keyboard has room for both hands at the same time, each going outwards.
    var fitsBoth: Bool { reach < 24 || reach == 24 && (kind.ends.max() ?? 3) < 3 }
    /// How many passages there are in a key: a start on each degree, and of what is found with three reaches.
    var passages: Int { kind.isFind ? 7 * Self.found.count : 7 }
    private static let found = [12, 7, 16]

    /// The same number gives the same chances.
    struct Dice: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB  // no fault: without this step the draws are others and as even
            return z ^ (z >> 31)
        }
    }

    /// Position A begins here where the keyboard has room for B: the right hand's lowest key, the left hand's highest one.
    private static let middles = [60...71, 49...60]
    /// What the hand takes, in steps of the scale from its inner note outwards: a third, a triad, a triad with the octave. The left hand has the same chord under its root.
    private static let shapes: [[Int: [Int]]] = [[1: [0], 2: [0, 2], 3: [0, 2, 4], 4: [0, 2, 4, 7]], [1: [0], 2: [0, -2], 3: [0, -3, -5], 4: [0, -3, -5, -7]]]

    /// The positions of a hand in the order in which they come again and again, for a hand that begins at this note of the scale.
    private func positions(_ staff: Int, from index: Int, _ scale: [Drill.Tone], reach: Int) -> [[Drill.Tone]]? {
        let way = staff == 0 ? 1 : -1, shapes = Self.shapes[staff]
        func take(_ index: Int, _ size: Int) -> [Drill.Tone]? {
            let all = shapes[size]!.map { index + $0 }.sorted()
            guard all.allSatisfy(scale.indices.contains) else { return nil }
            let tones = all.map { scale[$0] }
            return tones.allSatisfy { (21...108).contains($0.key) } ? tones : nil
        }
        if kind == .mixed {
            // Bass note, chord, the fifth of the chord above that bass note, chord; the right hand the same upwards, with the fifth below. Within less than an octave two notes of the scale.
            let near = (1...7).last { scale.indices.contains(index + way * $0) && abs(scale[index + way * $0].key - scale[index].key) <= reach } ?? 1
            let far = reach < 12 ? near : 7 * (reach / 12), back = reach < 12 ? min(2, near - 1) : staff == 0 ? 3 : 4
            guard back > 0, let chord = take(index, 3), let first = take(index + way * far, 1), let second = take(index + way * (far - back), 1) else { return nil }
            return [first, chord, second, chord]
        }
        let goal = scale[index].key + way * reach
        guard let there = scale.indices.filter({ $0 != index }).min(by: { (abs(scale[$0].key - goal), abs($0 - index)) < (abs(scale[$1].key - goal), abs($1 - index)) }), abs(scale[there].key - goal) < 2,
              let first = take(index, kind.ends[0]), let second = take(there, kind.ends.last!) else { return nil }
        return [first, second]
    }

    /// What the right and the left hand strike at each beat or part of it; nothing where they rest. `scale`: the notes of the key from the lowest up, the first one
    /// the tonic. `hands`: 0 right, 1 left, 2 both. `number`: the passage, 0 from the tonic, 1 from the degree above it and so on.
    func lines(_ scale: [Drill.Tone], hands: Int, figure: Int, number: Int) -> [[[Drill.Tone]]] {
        let place = (number % passages + passages) % passages, reach = kind.isFind ? Self.found[place / 7] : reach
        let inTurn = hands == 2 && (isApart || !fitsBoth)
        func far(_ index: Int, _ middle: ClosedRange<Int>) -> Int { max(0, middle.lowerBound - scale[index].key, scale[index].key - middle.upperBound) }
        func nearest(_ staff: Int, _ middle: ClosedRange<Int>) -> (index: Int, positions: [[Drill.Tone]])? {
            stride(from: place % 7, to: scale.count, by: 7).compactMap { index in positions(staff, from: index, scale, reach: reach).map { (index, $0) } }.min { far($0.0, middle) < far($1.0, middle) }
        }
        /// Both at the same time: the left hand an octave under the right one.
        func both() -> [[[Drill.Tone]]]? {
            stride(from: place % 7 + 7, to: scale.count, by: 7).compactMap { index -> (Int, [[[Drill.Tone]]])? in
                guard let right = positions(0, from: index, scale, reach: reach), let left = positions(1, from: index - 7, scale, reach: reach) else { return nil }
                return (far(index, Self.middles[0]), [right, left])
            }.min { $0.0 < $1.0 }?.1
        }
        let own = hands == 2 && !inTurn ? both() ?? [[], []] : (0...1).map { hands == 1 - $0 ? [] : nearest($0, Self.middles[$0])?.positions ?? [] }
        // Four bars; in turn each hand has two of them.
        let count = (kind.isFind ? 8 : 16 * figure) / (inTurn ? 2 : 1), lines = own.map { positions -> [[Drill.Tone]] in
            guard !positions.isEmpty else { return [] }
            // The hand goes off the keys after each place.
            return (0..<count).flatMap { index in [positions[index % positions.count]] + (kind.isFind ? [[]] : []) }
        }
        guard inTurn else { return lines }
        let rest = Array(repeating: [Drill.Tone](), count: lines[0].count)
        return [lines[0] + rest, rest + lines[1]]
    }
}
