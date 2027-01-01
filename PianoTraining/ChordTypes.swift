import Foundation

/// Every kind of chord symbol: how it is usually written, its notes, and its other ways of writing. Notes in round
/// brackets may be left out when so set, those in square brackets may be added; of notes joined by "/" one is enough,
/// and the first one is shown. tools/count-chords.py reads this table.
private let table = """
    # Triads
            | 1 3 5              | maj M
    m       | 1 b3 5             | − min mi
    dim     | 1 b3 b5            | ° m(♭5)
    aug     | 1 3 #5             | + (♯5)
    5       | 1 5                | (no3)
    (♭5)    | 1 3 b5             | maj(♭5)
    m(♯5)   | 1 b3 #5            | −(♯5)
    # Suspended
    sus4    | 1 4 5              | sus
    sus2    | 1 2 5              |
    7sus4   | 1 4 (5) b7         | 7sus sus7
    7sus2   | 1 2 (5) b7         |
    maj7sus4 | 1 4 (5) 7         | Δsus4 M7sus4
    maj7sus2 | 1 2 (5) 7         | Δsus2 M7sus2
    9sus4   | 1 4 (5) b7 9       | 9sus
    13sus4  | 1 4 (5) b7 (9) 13  | 13sus
    7♭9sus4 | 1 4 (5) b7 b9      | 7sus♭9 7sus(♭9)
    7♭13sus4 | 1 4 (5) b7 b13 [9] | 7sus♭13
    13♭9sus4 | 1 4 (5) b7 b9 13  | 13sus♭9
    # Sixths and added notes
    6       | 1 3 (5) 6          | maj6 M6 add6
    m6      | 1 b3 (5) 6         | −6 min6
    m♭6     | 1 b3 5 b6          | m(♭6) −♭6
    6/9     | 1 3 (5) 6 9        | 69 6(9)
    m6/9    | 1 b3 (5) 6 9       | m69 −6/9
    add9    | 1 3 5 9            | (add9) add2 2
    m(add9) | 1 b3 5 9           | madd9 −(add9)
    add11   | 1 3 5 11           | add4 (add11)
    m(add11) | 1 b3 5 11         | madd11 m(add4)
    add♯11  | 1 3 5 #11          | (add♯11)
    # Sevenths
    7       | 1 3 (5) b7         | dom7
    maj7    | 1 3 (5) 7          | Δ Δ7 M7 ma7
    m7      | 1 b3 (5) b7        | −7 min7 mi7
    m(maj7) | 1 b3 (5) 7         | mM7 −Δ7 mΔ min(maj7)
    m7♭5    | 1 b3 b5 b7         | ø ø7 −7♭5 min7(♭5)
    dim7    | 1 b3 b5 bb7        | °7
    dim(maj7) | 1 b3 b5 7        | °(maj7) °M7
    7♭5     | 1 3 b5 b7          | 7(♭5) 7−5
    7♯5     | 1 3 #5 b7          | +7 aug7 7(♯5) 7+5
    maj7♭5  | 1 3 b5 7           | Δ♭5 M7(♭5)
    maj7♯5  | 1 3 #5 7           | Δ♯5 +M7 aug(maj7) M7(♯5)
    m7♯5    | 1 b3 #5 b7         | −7♯5 m7(♯5)
    # Ninths
    9       | 1 3 (5) b7 9       | 7(9)
    maj9    | 1 3 (5) 7 9        | Δ9 M9 ma9
    m9      | 1 b3 (5) b7 9      | −9 min9 mi9
    m(maj9) | 1 b3 (5) 7 9       | mM9 −Δ9
    m9♭5    | 1 b3 b5 b7 9       | ø9 −9♭5
    m7♭9    | 1 b3 (5) b7 b9     | −7♭9 m7(♭9)
    9♭5     | 1 3 b5 b7 9        | 9(♭5)
    9♯5     | 1 3 #5 b7 9        | +9 aug9 9(♯5)
    maj9♯5  | 1 3 #5 7 9         | Δ9♯5 +M9
    # Elevenths and thirteenths
    11      | 1 (3) (5) b7 9 11  | 7(11)
    m11     | 1 b3 (5) b7 (9) 11 | −11 min11 mi11
    maj11   | 1 (3) (5) 7 9 11   | Δ11 M11
    m11♭5   | 1 b3 b5 b7 (9) 11  | ø11 −11♭5
    7♯11    | 1 3 (5) b7 #11 [9] | 7(♯11) 7+11
    9♯11    | 1 3 (5) b7 9 #11 [13] | 9(♯11)
    maj7♯11 | 1 3 (5) 7 #11 [9]  | Δ♯11 M7♯11 maj7(♯11)
    maj9♯11 | 1 3 (5) 7 9 #11    | Δ9♯11 maj9(♯11)
    13      | 1 3 (5) b7 (9) 13 [11] | 7(13)
    maj13   | 1 3 (5) 7 (9) 13 [11] | Δ13 M13
    m13     | 1 b3 (5) b7 (9) 13 [11] | −13 min13
    13♯11   | 1 3 (5) b7 (9) #11 13 | 13(♯11)
    maj13♯11 | 1 3 (5) 7 (9) #11 13 | Δ13♯11 maj13(♯11)
    # Altered
    7♭9     | 1 3 (5) b7 b9      | 7(♭9) 7−9
    7♯9     | 1 3 (5) b7 #9      | 7(♯9) 7+9
    7♭13    | 1 3 (5) b7 b13 [9] | 7(♭13)
    9♭13    | 1 3 (5) b7 9 b13   | 9(♭13)
    13♭9    | 1 3 (5) b7 b9 13   | 13(♭9)
    13♯9    | 1 3 (5) b7 #9 13   | 13(♯9)
    13♭5    | 1 3 b5 b7 (9) 13   | 13(♭5)
    7♭9♭5   | 1 3 b5 b7 b9       | 7(♭9,♭5) 7♭5♭9
    7♭9♯5   | 1 3 #5 b7 b9       | 7(♭9,♯5) 7♯5♭9 +7♭9
    7♯9♭5   | 1 3 b5 b7 #9       | 7(♯9,♭5) 7♭5♯9
    7♯9♯5   | 1 3 #5 b7 #9       | 7(♯9,♯5) 7♯5♯9 +7♯9
    7♭9♯9   | 1 3 (5) b7 b9 #9   | 7(♭9,♯9)
    7♭9♯11  | 1 3 (5) b7 b9 #11  | 7(♭9,♯11)
    7♯9♯11  | 1 3 (5) b7 #9 #11  | 7(♯9,♯11)
    7♭9♭13  | 1 3 (5) b7 b9 b13  | 7(♭9,♭13)
    7♯9♭13  | 1 3 (5) b7 #9 b13  | 7(♯9,♭13)
    13♭9♯11 | 1 3 (5) b7 b9 #11 13 | 13(♭9,♯11)
    7alt    | 1 3 b7 #5/b5 #9/b9 | alt 7(alt)
    """

/// Letters and semitones above the root.
typealias Interval = (letters: Int, semitones: Int)
private let degrees: [String: Interval] = [
    "1": (0, 0), "2": (1, 2), "b3": (2, 3), "3": (2, 4), "4": (3, 5), "b5": (4, 6), "5": (4, 7), "#5": (4, 8), "b6": (5, 8), "6": (5, 9),
    "bb7": (6, 9), "b7": (6, 10), "7": (6, 11), "b9": (8, 13), "9": (8, 14), "#9": (8, 15), "11": (10, 17), "#11": (10, 18),
    "b13": (12, 20), "13": (12, 21),
]

/// A kind of chord; the raw value is what stands after the root in the usual way of writing, and in the saved files.
struct ChordType: RawRepresentable, Hashable, Codable, CaseIterable {
    fileprivate struct Entry {
        let group: Int
        /// What is shown.
        let intervals: [Interval]
        /// Semitones, 0 to 11: what has to sound, of which notes one is enough, what may be left out, what may be added.
        var needed: Set<Int> = [], oneOf: [Set<Int>] = [], optional: Set<Int> = [], added: [Interval] = []
        let writings: [String]
    }

    let rawValue: String
    fileprivate let entry: Entry

    init?(rawValue: String) {
        guard let entry = Self.entries[rawValue] else { return nil }
        (self.rawValue, self.entry) = (rawValue, entry)
    }

    static func == (a: ChordType, b: ChordType) -> Bool { a.rawValue == b.rawValue }
    func hash(into hasher: inout Hasher) { hasher.combine(rawValue) }

    private static let read: (groups: [String], order: [String], entries: [String: Entry]) = {
        var groups: [String] = [], order: [String] = [], entries: [String: Entry] = [:]
        for line in table.split(separator: "\n") {
            if line.contains("# ") , !line.contains("|") { groups.append(line.trimmingCharacters(in: ["#", " "])); continue }
            let parts = line.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            let words = parts[1].split(separator: " ").map(String.init)
            func interval(_ word: Substring) -> Interval { degrees[String(word)]! }
            var shown: [Interval] = [], needed: Set<Int> = [], oneOf: [Set<Int>] = [], optional: Set<Int> = [], added: [Interval] = []
            for word in words {
                let names = word.trimmingCharacters(in: ["(", ")", "[", "]"]).split(separator: "/"), first = interval(names[0])
                if word.hasPrefix("[") { added.append(first); continue }
                shown.append(first)
                if word.hasPrefix("(") { optional.insert(first.semitones % 12) } else if names.count > 1 {
                    oneOf.append(Set(names.map { interval($0).semitones % 12 }))
                    added += names.dropFirst().map(interval)
                } else { needed.insert(first.semitones % 12) }
            }
            order.append(parts[0])
            entries[parts[0]] = Entry(group: groups.count - 1, intervals: shown.sorted { $0.semitones < $1.semitones }, needed: needed, oneOf: oneOf,
                                      optional: optional, added: added, writings: parts[2].split(separator: " ").map(String.init))
        }
        return (groups, order, entries)
    }()
    fileprivate static let entries = read.entries

    static let allCases: [ChordType] = read.order.map { ChordType(rawValue: $0)! }
    static let groups: [(name: String, types: [ChordType])] = read.groups.enumerated().map { index, name in
        (name, allCases.filter { $0.entry.group == index })
    }
    static let major = ChordType(rawValue: "")!, minor = ChordType(rawValue: "m")!

    /// Distance from the root of each chord note: letters, semitones.
    var intervals: [Interval] { entry.intervals }
    /// The usual way of writing is not among them.
    var writings: [String] { entry.writings }
}

/// What the held keys are for a chord. `open`: right so far. `bass`: all right but for the lowest note.
enum Judgement { case right, open, bass, wrong }

struct Chord: Equatable {
    let root: Int
    let type: ChordType
    /// The lowest note, as semitones above the root; nothing where the symbol names none.
    let bass: Int?
    /// The chord notes: in root position, or with the named bass note as the lowest. A black root is a sharp or a flat,
    /// whichever writes the chord with fewer accidentals; the flat when both are equal.
    let notes: [Written]
    /// The root and the bass note as they are written, and all notes that may sound.
    private let rootNote: Written
    private let bassNote: Written?
    private let all: [Written]

    /// Notes that are no chord note, as a bass note: letters above the root.
    private static let letters = [0, 1, 1, 2, 2, 3, 4, 4, 5, 5, 6, 6]

    /// `otherRoot`: the root by its other name, C♯ for D♭; the same chord if that has no name without more double signs.
    init(root: Int, type: ChordType, bass: Int? = nil, otherRoot: Bool = false) {
        (self.root, self.type, self.bass) = (root, type, bass)
        let key = 60 + root, natural = Written(key: key)
        var names = [natural]
        if natural.alter == 1 { names.insert(Written(step: natural.step + 1, alter: -1), at: 0) }
        func write(_ first: Written, _ interval: Interval) -> Written {
            let plain = Written(step: first.step + interval.letters, alter: 0)
            return Written(step: plain.step, alter: first.key + interval.semitones - plain.key)
        }
        func spell(_ first: Written) -> [Written] { type.intervals.map { write(first, $0) } }
        func signs(_ first: Written) -> Int { spell(first).reduce(0) { $0 + abs($1.alter) } }
        func doubles(_ first: Written) -> Int { spell(first).map { max(0, abs($0.alter) - 1) }.reduce(0, +) }
        var first = names.min { signs($0) < signs($1) }!
        if otherRoot {
            // C is B♯, E is F♭, F is E♯, B is C♭.
            let others = names.count > 1 ? names : [Written(step: natural.step + 1, alter: key - Written(step: natural.step + 1, alter: 0).key),
                                                    Written(step: natural.step - 1, alter: key - Written(step: natural.step - 1, alter: 0).key)]
            if let other = others.first(where: { $0 != first && abs($0.alter) == 1 && doubles($0) <= doubles(first) }) { first = other }
        }
        rootNote = first
        let plain = spell(first)
        var low: Written?
        if let bass { low = plain.first { ($0.key - first.key) % 12 == bass } ?? write(first, (Self.letters[bass], bass)) }
        // E♭/A, not E♭/B𝄫.
        if let own = low, abs(own.alter) > 1, !plain.contains(own) { low = Written(step: own.step + own.alter.signum(), alter: own.key - Written(step: own.step + own.alter.signum(), alter: 0).key) }
        bassNote = low
        all = plain + type.entry.added.map { write(first, $0) } + (low.map { [$0] } ?? [])
        guard let low, bass != 0 else { notes = plain; return }
        let others = plain.filter { ($0.key - low.key) % 12 != 0 }
        // A chord within the octave is turned round; under a wider one, or with a strange bass, the bass note goes below.
        if others.count < plain.count, plain.last!.key - first.key < 12 {
            notes = ([low] + others.map { $0.key > low.key ? $0 : Written(step: $0.step + 7, alter: $0.alter) }).sorted { $0.key < $1.key }
        } else {
            var under = low
            while under.key >= first.key { under = Written(step: under.step - 7, alter: under.alter) }
            notes = [under] + others
        }
    }

    /// Root, kind and bass note as in the saved files: "0:m7", "0:m7|10".
    init?(id: String) {
        let parts = id.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, let root = Int(parts[0]), (0..<12).contains(root) else { return nil }
        let rest = parts[1].split(separator: "|", omittingEmptySubsequences: false), bass = rest.count > 1 ? Int(rest[1]) : nil
        guard let type = ChordType(rawValue: String(rest[0])), rest.count == 1 || bass.map({ (0..<12).contains($0) }) == true else { return nil }
        self.init(root: root, type: type, bass: bass)
    }

    var id: String { "\(root):\(type.rawValue)" + (bass.map { "|\($0)" } ?? "") }

    static func name(_ note: Written) -> String { "CDEFGAB".map(String.init)[note.letter] + ["𝄫", "♭", "", "♯", "𝄪"][note.alter + 2] }

    var symbol: String { written(as: type.rawValue) }

    /// The symbol with another way of writing the kind of chord.
    func written(as kind: String) -> String { Self.name(rootNote) + kind + (bassNote.map { "/" + Self.name($0) } ?? "") }

    /// All ways of writing it that differ from the usual one, with either name of the root.
    var otherWritings: [String] { type.writings.map(written(as:)) }

    var pitchClasses: Set<Int> { Set(notes.map { $0.key % 12 }) }

    /// What the held keys are. `omissions`: the usual notes may be missing, the fifth and in larger chords the ninth.
    /// `rootless`: the root, too. `rootLowest`: the root has to be the lowest note where the symbol names no other.
    func judge(_ keys: Set<Int>, omissions: Bool = true, rootless: Bool = false, rootLowest: Bool = false) -> Judgement {
        let sounding = Set(keys.map { ($0 - root + 120) % 12 }), entry = type.entry
        let allowed = Set(all.map { ($0.key - root + 120) % 12 })
        var needed = omissions ? entry.needed : entry.needed.union(entry.optional)
        if rootless, bass == nil, !rootLowest, entry.needed.count + entry.oneOf.count > 2 { needed.remove(0) }
        // Over a bass note that is none of its own a chord with a seventh is played without its root: Dm7/G as F A C.
        if omissions, let bass, type.intervals.count > 3, !type.intervals.contains(where: { $0.semitones % 12 == bass }) { needed.remove(0) }
        if let bass { needed.insert(bass) }
        let size = needed.count + entry.oneOf.count
        guard sounding.isSubset(of: allowed) else { return sounding.count >= size ? .wrong : .open }
        guard needed.isSubset(of: sounding), entry.oneOf.allSatisfy({ !$0.isDisjoint(with: sounding) }) else { return .open }
        guard let low = bass ?? (rootLowest ? 0 : nil) else { return .right }
        return (keys.min()! - root + 120) % 12 == low ? .right : .bass
    }

    /// The keys as notes of this chord, at the octave where they are.
    func written(_ keys: Set<Int>) -> [Written] {
        keys.sorted().compactMap { key in
            guard let note = all.first(where: { ($0.key - key) % 12 == 0 }) else { return nil }
            return Written(step: note.step + (key - note.key) / 12 * 7, alter: note.alter)
        }
    }
}

extension Chord {
    /// What these keys are called, over the lowest one; nothing where no chord has just these notes. Of several names that fit, as C6 and Am7/C, it is the one that is written
    /// most often, in all keys together. One that lacks its fifth, or a ninth, is named where no chord has all of its notes there, and last of all a chord over a bass that nobody writes.
    static func named(_ keys: some Collection<Int>) -> Chord? {
        guard let low = keys.min(), let (type, bass) = names[Set(keys.map { ($0 - low) % 12 })] else { return nil }
        return Chord(root: (low - bass + 12) % 12, type: type, bass: bass == 0 ? nil : bass)
    }

    /// By the notes, as half steps above the lowest one: the kind of chord, and how far that one lies above the root.
    private static let names: [Set<Int>: (type: ChordType, bass: Int)] = {
        struct Kind: Hashable { let type: ChordType, bass: Int }
        let shares = FrequentChord.all.reduce(into: [Kind: Double]()) { $0[Kind(type: $1.type, bass: $1.bass ?? 0), default: 0] += $1.share(.both) }
        var names: [Set<Int>: (type: ChordType, bass: Int)] = [:], ranks: [Set<Int>: (Int, Double, Double, Int)] = [:]
        for type in ChordType.allCases {
            let all = Set(type.intervals.map { $0.semitones % 12 })
            for left in type.entry.optional.reduce([Set<Int>()], { some, note in some + some.map { $0.union([note]) } }) where left.isEmpty || all.count - left.count > 2 {
                for bass in 0..<12 {
                    // With a note missing, and a bare fifth over a strange bass, only what is written somewhere: else C D E were an incomplete D7sus2/C. The fifth comes last: C E B is Cmaj7 and not E5/C.
                    let share = shares[Kind(type: type, bass: bass)], isOwn = all.contains(bass)
                    guard !left.contains(bass), share != nil || left.isEmpty && (isOwn || all.count > 2) else { continue }
                    let notes = Set(all.subtracting(left).union([bass]).map { ($0 - bass + 12) % 12 })
                    let rank = (isOwn || share != nil && all.count > 2 ? -left.count : -9, share ?? 0, isOwn ? 1 : shares[Kind(type: type, bass: 0)] ?? 0, bass == 0 ? 1 : 0)
                    if ranks[notes].map({ $0 < rank }) ?? true { (names[notes], ranks[notes]) = ((type, bass), rank) }
                }
            }
        }
        // Over its own root a chord of five notes and more keeps its name though the fifth or the ninth is missing: C E G A B♭ is C13, and not Am7♭9/C.
        var ranked: [Set<Int>: Double] = [:]
        for type in ChordType.allCases {
            let all = Set(type.intervals.map { $0.semitones % 12 }), share = shares[Kind(type: type, bass: 0)]
            for left in [2, 7] where all.count > 5 && type.entry.optional.contains(left) {
                let notes = all.subtracting([left])
                guard let share, names[notes]?.bass != 0 || ranked[notes] != nil, ranked[notes] ?? -1 < share else { continue }
                (names[notes], ranked[notes]) = ((type, 0), share)
            }
        }
        return names
    }()

    /// The bass notes that each kind of chord is written over somewhere, as half steps above its root.
    private static let writtenOver: [ChordType: Set<Int>] = FrequentChord.all.reduce(into: [:]) { $0[$1.type, default: []].insert($1.bass ?? 0) }

    /// The other chords that have just these notes, over the same lowest one: Am7/C beside C6. Only what is written somewhere over that bass: C E G is no Em(♯5)/B♯, and Cmaj7 no Em♭6/C.
    /// A chord of equal steps, dim7 or aug, has each of its notes as a root.
    static func alsoNamed(_ keys: some Collection<Int>) -> [Chord] {
        guard let low = keys.min(), let own = named(keys) else { return [] }
        let notes = Set(keys.map { ($0 - low) % 12 })
        return notes.sorted().flatMap { root in
            let bass = (12 - root) % 12
            return ChordType.allCases.filter { type in (type == own.type || writtenOver[type]?.contains(bass) == true) && Set(type.intervals.map { ($0.semitones + root) % 12 }) == notes }
                .map { Chord(root: (low + root) % 12, type: $0, bass: root == 0 ? nil : bass) }
        }.filter { $0 != own }
    }
}

/// Where the frequencies come from (ChordOrder.swift).
enum ChordSource: String, Codable, CaseIterable {
    case both, songs, jazz
    var title: String { switch self { case .both: "Songs and jazz"; case .songs: "Songs"; case .jazz: "Jazz" } }
}

/// A chord with its share of all chords that are written, in songs and in jazz charts.
struct FrequentChord {
    let id: String
    let root: Int
    let type: ChordType
    let bass: Int?
    let songs: Double
    let jazz: Double
    /// The bass note is one of the chord's own.
    var isInversion: Bool { bass.map { low in type.intervals.contains { $0.semitones % 12 == low } } ?? false }

    func share(_ source: ChordSource) -> Double {
        switch source { case .both: (songs + jazz) / 2; case .songs: songs; case .jazz: jazz }
    }

    static let all: [FrequentChord] = chordShares.split { $0 == ";" || $0 == "\n" }.compactMap { entry in
        let parts = entry.split(separator: " ")
        guard parts.count == 3 else { return nil }
        let id = String(parts[0]), chord = id.split(separator: ":", omittingEmptySubsequences: false)
        let rest = chord[1].split(separator: "|", omittingEmptySubsequences: false)
        return FrequentChord(id: id, root: Int(chord[0])!, type: ChordType(rawValue: String(rest[0]))!, bass: rest.count > 1 ? Int(rest[1])! : nil,
                             songs: Double(parts[1])! / 1e9, jazz: Double(parts[2])! / 1e9)
    }

    private struct Kind: Hashable { let source: ChordSource, inversions: Bool, otherBass: Bool }
    @MainActor private static var orders: [Kind: [FrequentChord]] = [:]

    /// The most frequent first.
    @MainActor static func order(_ source: ChordSource, inversions: Bool, otherBass: Bool) -> [FrequentChord] {
        let kind = Kind(source: source, inversions: inversions, otherBass: otherBass)
        if let order = orders[kind] { return order }
        let fitting = all.filter { $0.bass == nil || ($0.isInversion ? inversions : otherBass) }.map { (chord: $0, share: $0.share(source)) }
        let order = fitting.enumerated().sorted { ($1.element.share, $0.offset) < ($0.element.share, $1.offset) }.map(\.element.chord)
        orders[kind] = order
        return order
    }
}

extension Settings {
    /// All chords that these settings allow, the most frequent first.
    @MainActor var frequent: [FrequentChord] { FrequentChord.order(chordSource, inversions: inversions, otherBass: otherBass) }

    /// How much of all that is written these chords are, and the most frequent ones.
    @MainActor func coverage(of items: [String]) -> Double {
        let items = Set(items), all = frequent
        return all.reduce(0) { $0 + (items.contains($1.id) ? $1.share(chordSource) : 0) } / all.reduce(0) { $0 + $1.share(chordSource) }
    }

    /// The level of the tunes whose symbols can be read with these chords, whatever the settings leave out.
    @MainActor func symbolLevel(of items: [String]) -> String {
        let items = Set(items), known = FrequentChord.all.reduce(0) { $0 + (items.contains($1.id) ? $1.share(.both) : 0) }
        return Scale.symbols.number(100 * known / FrequentChord.all.reduce(0) { $0 + $1.share(.both) })
    }

    @MainActor func coverage(_ count: Int) -> Double {
        let all = frequent
        return all.prefix(count).reduce(0) { $0 + $1.share(chordSource) } / all.reduce(0) { $0 + $1.share(chordSource) }
    }
}
