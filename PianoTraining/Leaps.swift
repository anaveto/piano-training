import Foundation

/// Leaps that are drawn anew each time, so that they have to be read and the hands find their places by themselves: from a small reach to
/// four octaves, from one note to whole chords, up and down, from every step of every key, each hand by itself and both together, there
/// each with leaps of its own.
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
        fileprivate var ends: [Int] {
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

    /// As far as the hand moves, from its middle to its middle, in half steps.
    static let reaches = [4, 7, 12, 16, 24, 36, 48]
    static func name(_ reach: Int) -> String { [4: "a third", 7: "a fifth", 12: "an octave", 16: "a tenth", 24: "two octaves", 36: "three octaves", 48: "four octaves"][reach] ?? "\(reach) half steps" }

    var kind = Kind.notes
    var reach = 12
    /// First the right hand by itself, then the left one.
    var isApart = false

    var id: String { "leap.\(kind.rawValue).\(kind.isFind ? 0 : reach).\(isApart ? "a" : "t")" }
    var name: String { "\(kind.isFind ? "" : "leaps, ")\(kind.name)\(kind.isFind ? " anywhere" : ", up to \(Self.name(reach))")" }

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
        return all.flatMap { kind, reaches in reaches.flatMap { [Leap(kind, $0, isApart: true), Leap(kind, $0)] } }
    }()
    /// Of 10,000 times that a hand goes farther than a step in the music of the app, up to so far: 1,478,000 times in 78,925 extracts, each hand by itself
    /// (tools/count-leaps.py). What is found from off the keys comes after a rest; `mixed` are the ends that have no way of their own.
    private static let counts: [Kind: [Int: Double]] = [
        .notes: [4: 2262, 7: 2127, 12: 1332, 16: 132, 24: 90, 36: 12, 48: 2], .notePair: [7: 1076, 12: 411, 24: 160, 36: 9], .pairs: [7: 608, 12: 95, 24: 38, 36: 3],
        .noteTriad: [7: 285, 12: 175, 24: 107, 36: 6], .triads: [7: 125, 12: 15, 24: 4, 36: 0.1], .noteChord: [7: 41, 12: 14, 24: 16, 36: 2], .chords: [12: 25, 24: 1, 36: 0.1],
        .mixed: [24: 446, 36: 6], .findNote: [0: 186], .findPair: [0: 118], .findTriad: [0: 59], .findChord: [0: 14]]
    /// How often it comes in music.
    var often: Double {
        let own = Self.counts[kind]!
        return own.filter { $0.key >= reach }.min { $0.key < $1.key }?.value ?? own.max { $0.key < $1.key }!.value
    }
    private static let places = Dictionary(uniqueKeysWithValues: ready.enumerated().map { ($1, $0) })
    var level: Double { 0.12 * Double(Self.places[self] ?? 0) }

    // MARK: What is played

    /// The same number gives the same leaps.
    struct Dice: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    /// Where the right and the left hand go: as far as the arm reaches without a turn of the body, and beyond two octaves the body goes along.
    var fields: [ClosedRange<Int>] { reach > 24 ? [48...100, 24...76] : [55...93, 29...67] }

    /// What the hand can take, in steps of the scale from its lowest note: thirds to octaves, triads in each position, chords of four notes.
    private static let shapes: [Int: [[Int]]] = [1: [[0]], 2: (2...7).map { [0, $0] }, 3: [[0, 2, 4], [0, 2, 5], [0, 3, 5]], 4: [[0, 2, 4, 7], [0, 2, 5, 7], [0, 3, 5, 7], [0, 2, 4, 6]]]

    /// What the right and the left hand strike at each beat or part of it; nothing where they rest. `scale`: the notes of the key from the lowest up.
    /// `hands`: 0 right, 1 left, 2 both.
    func lines(_ scale: [Drill.Tone], hands: Int, figure: Int, seed: Int) -> [[[Drill.Tone]]] {
        var dice = Dice(state: UInt64(bitPattern: Int64(seed)))
        // Two bars; one after the other each hand has one of them.
        let count = kind.isFind ? 4 : isApart && hands == 2 ? 4 * figure : 8 * figure
        func all(_ shapes: [[Int]], in field: ClosedRange<Int>) -> [[Drill.Tone]] {
            let lows = scale.indices.filter { field.contains(scale[$0].key) }
            return lows.flatMap { low -> [[Drill.Tone]] in
                shapes.filter { low + $0.last! < scale.count }.map { shape in shape.map { scale[low + $0] } }.filter { field.contains($0.last!.key) }
            }
        }
        let places = fields.map { field in Self.shapes.mapValues { all($0, in: field) } }
        func middle(_ tones: [Drill.Tone]) -> Double { Double(tones[0].key + tones.last!.key) / 2 }
        /// Beyond the smaller reach before it; of the smallest one a third, not a step.
        let before = Double(Self.reaches.last { $0 < reach } ?? 2)

        func size(_ staff: Int, _ index: Int) -> Int {
            let ends = kind.ends
            // One hand goes from one note to two while the other one goes from two to one.
            return ends.isEmpty ? Int.random(in: 1...4, using: &dice) : ends[(index + staff) % ends.count]
        }
        func next(_ staff: Int, _ index: Int, from last: [Drill.Tone]?, up: Bool?, beside other: [Drill.Tone]?) -> [Drill.Tone]? {
            let all = places[staff][size(staff, index)]!.filter { tones in
                // The hands do not cross.
                other.map { staff == 0 ? tones[0].key > $0.last!.key : tones.last!.key < $0[0].key } ?? true
            }
            guard let last else { return all.randomElement(using: &dice) }
            func fits(_ tones: [Drill.Tone], _ low: Double) -> Bool {
                let way = middle(tones) - middle(last)
                return abs(way) >= max(1, low) && (kind.isFind || abs(way) <= Double(reach)) && tones != last && up.map { $0 == (way > 0) } != false
            }
            // Mostly as far as it goes, some smaller ones among them.
            let far = all.filter { fits($0, kind.isFind ? 5 : before + 0.5) }, any = all.filter { fits($0, 1) }
            return (Int.random(in: 0..<4, using: &dice) > 0 && !far.isEmpty ? far : any).randomElement(using: &dice)
        }
        /// The way: a hand does not go more than twice in one direction.
        func turned(_ ways: [Bool]) -> Bool { ways.count > 1 && ways.suffix(2).allSatisfy { $0 == ways.last } ? !ways.last! : Bool.random(using: &dice) }

        func alone(_ staff: Int) -> [[Drill.Tone]] {
            var out: [[Drill.Tone]] = [], ways: [Bool] = []
            for index in 0..<count {
                let way = turned(ways), own = next(staff, index, from: out.last, up: way, beside: nil) ?? next(staff, index, from: out.last, up: !way, beside: nil) ?? out.last ?? []
                if let last = out.last { ways.append(middle(own) > middle(last)) }
                out.append(own)
            }
            return out
        }
        func both() -> [[[Drill.Tone]]] {
            var out: [[[Drill.Tone]]] = [[], []], ways: [[Bool]] = [[], []]
            for index in 0..<count {
                // Both the same way, against each other, or each as it comes.
                let relation = Int.random(in: 0..<3, using: &dice), right = turned(ways[0]), left = relation == 0 ? right : relation == 1 ? !right : turned(ways[1])
                var found: [[Drill.Tone]]?
                for (up, down) in [(right, left), (!right, !left), (right, !left), (!right, left)] where found == nil {
                    for _ in 0..<6 where found == nil {
                        guard let low = next(1, index, from: out[1].last, up: down, beside: nil), let high = next(0, index, from: out[0].last, up: up, beside: low) else { continue }
                        found = [high, low]
                    }
                }
                guard let found else { return out }
                for staff in 0...1 {
                    if let last = out[staff].last { ways[staff].append(middle(found[staff]) > middle(last)) }
                    out[staff].append(found[staff])
                }
            }
            return out
        }

        /// The hand goes off the keys after each place.
        func spread(_ line: [[Drill.Tone]]) -> [[Drill.Tone]] { kind.isFind ? line.flatMap { [$0, []] } : line }
        if hands < 2 { return hands == 0 ? [spread(alone(0)), []] : [[], spread(alone(1))] }
        guard isApart else {
            for _ in 0..<50 { let own = both(); if own[0].count == count { return own.map(spread) } }
            return [spread(alone(0)), []]
        }
        let right = alone(0), left = alone(1)
        if kind.isFind { return [right.prefix(2).flatMap { [$0, [], [], []] }, left.prefix(2).flatMap { [[], [], $0, []] }] }
        let rest = Array(repeating: [Drill.Tone](), count: count)
        return [right + rest, rest + left]
    }
}
