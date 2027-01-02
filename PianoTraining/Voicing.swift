import Foundation

/// Of chords that come close to one another: from this tick on the positions that one can have, each as its keys in one octave, in the hands of these staves,
/// and the key that they stay under.
struct Positions {
    let tick: Int, staves: Set<Int>, forms: [[Int]]
    var under: Int?
    /// The page names the note from which it is to begin: then no other position is right.
    var isNamed = false
    /// How it follows from the chord before.
    var way: Way?

    /// A position that is not right although its notes are.
    enum Fault { case far, along, seventh, shared, start
        /// Of a bass note: a seventh from the one before, more than an octave from it, too high for a bass, not the lowest one.
        case leap, wide, high, over
    }
    /// How the hand goes on to the next chord in close position. The nearest one is right; of two equally near ones the one that keeps a shared note where it is, then the one that goes against the bass,
    /// or where that leaps, down after a seventh (Keyboard Skills for the Practical Musician, page 21). Where no note is shared and the bass goes a step, the hand goes against it: with it the notes would run in octaves and fifths beside it (Heacox, Keyboard Training in Harmony, chapter 1, 6;
    /// Keyboard Skills for the Practical Musician, page 20).
    struct Way {
        enum Rule { case nearest, against, either }
        /// 1: the bass goes a step up, -1: down, 0: it stays or leaps, and may leap to either side. `hand`: where the hand goes then, if nothing else decides.
        let bass: Int, hand: Int, rule: Rule
    }

    nonisolated static func right(_ all: [[Int]], after before: [Int], _ way: Way?) -> [[Int]] {
        func least(_ some: [[Int]], _ cost: ([Int]) -> Int) -> [[Int]] {
            let least = some.map(cost).min()
            return some.filter { cost($0) == least }
        }
        func nearest(_ some: [[Int]]) -> [[Int]] { least(least(some) { movement(before, $0) }) { -kept(before, $0) } }
        let near = nearest(all), hand = way?.hand ?? 0, against = hand == 0 ? [] : nearest(all.filter { direction(before, $0) == hand })
        guard let way, !against.isEmpty else { return near }
        switch way.rule {
        case .against: return against
        case .either: return near + against
        case .nearest: return near.contains(against[0]) ? against : near
        }
    }
    /// How many notes stay where they are, each in its own finger; what was a hand's upper note and is its lower one then has not stayed.
    nonisolated static func kept(_ a: [Int], _ b: [Int]) -> Int { a.count == b.count ? zip(a, b).reduce(0) { $0 + ($1.0 == $1.1 ? 1 : 0) } : Set(a).intersection(b).count }
    /// 1: the hand goes up, -1: down.
    nonisolated static func direction(_ a: [Int], _ b: [Int]) -> Int { (b.reduce(0, +) * a.count - a.reduce(0, +) * b.count).signum() }

    /// Half steps that the fingers move in all.
    nonisolated static func movement(_ a: [Int], _ b: [Int]) -> Int {
        if a.count == b.count { return zip(a, b).reduce(0) { $0 + abs($1.0 - $1.1) } }
        return b.map { new in a.map { abs($0 - new) }.min() ?? 0 }.reduce(0, +)
    }
}

/// Where a bass note lies. A symbol names no octave, but the bass has its place: under all else, about from C2 to G3, and near the note before. A step is played as a step, a fourth or a fifth goes to either side, no seventh is leapt,
/// and never more than an octave (Siskind, Playing Solo Jazz Piano, B; Smith, Jazz Theory, page 40; the sources of the rule stand in `Sources`).
enum BassLine {
    /// Where the left hand has the bass notes: alone, in strokes of one key, and its others are chords over them; at the bottom of each stroke; or as the root of a whole chord, which may lie higher.
    enum Left { case alone, all, chord }

    /// G3.
    static let top = 55
    static let keys = 36...55

    static func follows(_ key: Int, _ before: Int) -> Bool { abs(key - before) <= 9 || abs(key - before) == 12 }

    /// The keys of a tone on which it is right: up to a highest one, those that follow from the key before; at the edge, where none does, the nearest.
    static func right(_ tone: Int, after before: Int?, upTo top: Int, on keys: ClosedRange<Int>) -> [Int] {
        let all = keys.filter { $0 <= top && ($0 - tone) % 12 == 0 }
        guard let before else { return all }
        let near = all.filter { follows($0, before) }, least = all.map { abs($0 - before) }.min()
        return near.isEmpty ? all.filter { abs($0 - before) == least } : near
    }

    /// These tones as one line: the shortest way through all of them, near to a middle. `under`: each stays under this key, and goes as low for it as it has to. `round`: after so many of them it begins again.
    /// Below its keys, down to the key `least`, it goes only where it would have to leap a seventh otherwise, as a bass does that goes down step by step for a whole octave. `cost`: what else speaks against a key, by its number.
    static func line(_ tones: [Sheet.Pitch], under: [Int]? = nil, on keys: ClosedRange<Int> = keys, least: Int = 21, middle: Int = 45, round: Int? = nil, cost: (Int, Int) -> Double = { _, _ in 0 }) -> [Sheet.Pitch] {
        guard !tones.isEmpty else { return [] }
        let all = tones.indices.map { index -> [Sheet.Pitch] in
            let octaves = (0...8).map { Sheet.Pitch(step: tones[index].step % 7 + 7 * $0, alter: tones[index].alter) }.filter { $0.key >= 21 && $0.key < under?[index] ?? 128 }, own = octaves.filter { $0.key >= least && $0.key <= keys.upperBound }
            return own.isEmpty ? [octaves.last ?? tones[index]] : own
        }
        func way(_ a: Sheet.Pitch, _ b: Sheet.Pitch) -> Double { Double(abs(a.key - b.key)) + (follows(b.key, a.key) ? 0 : 1000) }
        func place(_ index: Int, _ own: Sheet.Pitch) -> Double { 0.3 * Double(max(0, abs(own.key - middle) - 4)) + 3 * Double(max(0, keys.lowerBound - own.key)) + cost(index, own.key) }
        var best: (cost: Double, line: [Sheet.Pitch])?
        for first in all[0] {
            var open = [(cost: place(0, first), line: [first])]
            for index in all.indices.dropFirst() {
                open = all[index].map { own in
                    let from = open.map { (cost: $0.cost + way($0.line.last!, own) + (index - 1 == (round ?? 0) - 1 ? way($0.line.last!, first) : 0), line: $0.line) }.min { $0.cost < $1.cost }!
                    return (from.cost + place(index, own), from.line + [own])
                }
            }
            if let own = open.min(by: { $0.cost < $1.cost }), own.cost < best?.cost ?? .infinity { best = own }
        }
        return best!.line
    }
}

/// How the notes of a chord are laid out. The forms follow the catalogue of tonal (github.com/tonaljs/tonal, MIT), which takes them
/// from books on jazz piano: degrees of the chord from the bottom, a stroke between the hands. A plain number is the chord's own degree,
/// the 7 of a sixth chord its sixth.
enum Voicing: String, Codable, CaseIterable {
    case root, position, close, left, open, shell, guide, rootless, fourths, spread, drop2, upper

    var name: String {
        ["root": "Bass note, left hand", "position": "Chord on its root, left hand", "close": "Root and close chord", "left": "Close chord, left hand", "open": "Open chord", "shell": "Shell", "guide": "Root, third and seventh", "rootless": "Rootless, left hand",
         "fourths": "Fourths, left hand", "spread": "Rootless, two hands", "drop2": "Drop 2", "upper": "Upper structures, two hands"][rawValue]!
    }
    var details: String {
        ["root": "only the note that the symbol names", "position": "each chord from its root up, 1 3 5 or 1 3 5 7", "close": "left hand the root, right hand the chord nearest by, with the symbol's 9, 11 or 13", "left": "each chord in the left hand, nearest by", "open": "left hand root and fifth, right hand third and root",
         "shell": "root and seventh, or root and third", "guide": "left hand the root, right hand third and seventh", "rootless": "3 5 7 9, or 7 9 3 5; on dominant chords 13 for 5, ♭9 and ♭13 before a minor chord; on ø and dim7 the root for 9",
         "fourths": "stacked fourths", "spread": "third and seventh in the left hand, 9 and 5 or 13 in the right hand", "drop2": "a close chord whose second note from the top goes down an octave", "upper": "third and seventh in the left hand, a triad of another root in the right, as D over C7"][rawValue]!
    }
    /// How much harder than the first one, in steps of the path, and how fast against it.
    var level: Double { [.root: -2, .position: -1, .close: 0, .left: 0.5, .open: 1, .shell: 1, .guide: 1.5, .rootless: 3, .fourths: 4, .spread: 4, .drop2: 5, .upper: 6][self]! }
    var pace: Double { [.root: 1, .position: 1, .close: 1, .left: 1, .open: 1, .shell: 1.1, .guide: 1, .rootless: 0.85, .fourths: 0.85, .spread: 0.75, .drop2: 0.7, .upper: 0.65][self]! }
    /// Where the left hand has the bass notes.
    var basses: BassLine.Left? { switch self { case .root, .close, .guide: .all; case .position: .chord; default: nil } }
    /// The app may play the root, which is not in it.
    var needsBass: Bool { [.left, .rootless, .fourths, .spread, .drop2, .upper].contains(self) }

    private enum Family { case major, minor, dominant, half, diminished }
    private static func family(_ type: ChordType) -> Family {
        switch type.rawValue {
        case "m", "m7", "m6", "m9", "m(maj7)": .minor
        case "m7♭5": .half
        case "dim", "dim7": .diminished
        case "7", "9", "13", "7♭9": .dominant
        default: .major
        }
    }

    /// A chord with what its symbol names above the seventh, for a hand under which the root sounds already: the 9 stands for the root, the 11 or 13 for the fifth,
    /// a plain 11 with a major third for that. Nil where the symbol names nothing above the seventh.
    private static func coloured(_ type: ChordType) -> [String]? {
        guard type.intervals.contains(where: { $0.letters == 6 }) else { return nil }
        typealias Tone = (letters: Int, semitones: Int)
        func own(_ letters: Int) -> Tone? { type.intervals.first { $0.letters == letters }.map { ($0.letters, $0.semitones) } }
        let nine = own(8), eleven = own(10), high = own(12) ?? eleven
        guard nine != nil || high != nil else { return nil }
        let isPlain = eleven?.semitones == 17 && own(2)?.semitones == 4
        let low: Tone? = nine ?? own(0), third: Tone? = isPlain ? eleven : own(2) ?? own(3) ?? own(1), fifth: Tone? = isPlain ? own(4) : high ?? own(4)
        let all: [Tone] = [low, third, fifth, own(6)].compactMap { $0 }
        let tones = all.sorted { $0.semitones % 12 < $1.semitones % 12 }.map { "\($0.letters + 1)" }
        return tones.indices.map { (tones[$0...] + tones[..<$0]).joined(separator: "-") }
    }

    /// None where it does not suit the chord; `mixed`: then the nearest thing to it, for tunes with all kinds of chords.
    func forms(_ type: ChordType, mixed: Bool = false, toMinor: Bool = false) -> [String] {
        // Without a sixth or seventh a chord has its own notes and no more: three, two as in C5, or four as in C(add9).
        let family = Self.family(type), isTriad = !type.intervals.contains { $0.letters == 5 || $0.letters == 6 }, isFlat = type.rawValue == "7♭9"
        let own = type.intervals.sorted { $0.semitones % 12 < $1.semitones % 12 }.map { "\($0.letters + 1)" }
        // In the key that a minor chord stands in the 9 and the 13 of its dominant are low ones; where the symbol names them itself they are as it says.
        let isLow = toMinor && type.rawValue == "7"
        // An 11 or 13 that the symbol names stands for the fifth, a plain 11 over a major third for that.
        let named = type.intervals.first { $0.letters == 12 } ?? type.intervals.first { $0.letters == 10 }, isPlain = named?.semitones == 17 && type.intervals.contains { $0.semitones == 4 }
        let low = isPlain ? "11" : "3", fifth = named == nil || isPlain ? "5" : "\(named!.letters + 1)"
        let chord = isTriad ? own.indices.map { (own[$0...] + own[..<$0]).joined(separator: "-") } : ["1-3-5-7", "3-5-7-1", "5-7-1-3", "7-1-3-5"]
        switch self {
        case .root: return ["1"]
        case .position: return [chord[0]]
        case .close: return (Self.coloured(type) ?? chord).map { "1 | " + $0 }
        // Under a tune the left hand has the root itself, and the plain seventh chord with it.
        case .left: return mixed ? chord : Self.coloured(type) ?? chord
        case .open: return isTriad ? ["1-5 | 3-1", "1-5 | 1-3"] : []
        case .shell: return isTriad ? mixed ? ["1-5", "1-3"] : [] : ["1-7", "1-3"]
        case .guide: return isTriad ? mixed ? ["1 | 3-5", "1 | 5-3"] : [] : ["1 | 3-7", "1 | 7-3"]
        case .rootless:
            if isTriad { return mixed ? chord : [] }
            return family == .half || family == .diminished ? ["3-5-7-1", "7-1-3-5"] : isFlat ? ["3-5-7-♭9", "7-♭9-3-5"] : isLow ? ["3-♭13-7-♭9", "7-♭9-3-♭13"] : family == .dominant ? ["3-13-7-9", "7-9-3-13"] : ["\(low)-\(fifth)-7-9", "7-9-\(low)-\(fifth)"]
        case .fourths:
            if isTriad { return [] }
            return switch family { case .major: ["3-13-9", "13-9-5"]; case .minor: ["1-11-7", "5-1-11"]; case .dominant where !isFlat: [isLow ? "7-3-♭13" : "7-3-13"]; default: [] }
        case .spread:
            if isTriad { return mixed ? ["1-5 | 3-1", "1-5 | 1-3"] : [] }
            return family == .half || family == .diminished ? ["3-7 | 1-5", "7-3 | 5-1"] : isFlat ? ["3-7 | ♭9-5", "7-3 | 5-♭9"] : isLow ? ["3-7 | ♭9-♭13", "7-3 | ♭13-♭9"] : family == .dominant ? ["3-7 | 9-13", "7-3 | 13-9"] : ["\(low)-7 | 9-\(fifth)", "7-\(low) | \(fifth)-9"]
        case .upper:
            if isTriad { return mixed ? ["1-5 | 3-1", "1-5 | 1-3"] : [] }
            // Over a dominant the triads on its second and its flat sixth step, with a flat ninth those on the sixth and the flat fifth; over the others such as lie in the key.
            return switch family {
            case .major: ["3-7 | 5-7-9", "7-3 | 9-♯11-13"]
            case .minor: ["3-7 | 5-7-9", "7-3 | 7-9-11"]
            // Before a minor chord that on the flat sixth step alone: the other one has the high 9 and 13.
            case .dominant where isLow: ["3-7 | ♭13-1-♯9", "7-3 | ♭13-1-♯9"]
            case .dominant: isFlat ? ["3-7 | 13-♭9-3", "7-3 | ♯11-7-♭9"] : ["3-7 | 9-♯11-13", "7-3 | ♭13-1-♯9"]
            case .half: ["3-7 | 11-♭13-1", "7-3 | 1-3-5"]
            case .diminished: ["3-7 | 5-7-1", "7-3 | 1-3-5"]
            }
        case .drop2: return isTriad ? [] : ["5 | 1-3-7", "7 | 3-5-1", "1 | 5-7-3", "3 | 7-1-5"]
        }
    }

    /// Where a chord has another note than its root at the bottom, the left hand has that note alone.
    func suits(_ progression: Progression) -> Bool { progression.chords.allSatisfy { !forms($0.type).isEmpty && ($0.bass == nil || self == .root || self == .close) } }

    /// The keys that a hand has beyond its range once it goes from chord to chord.
    private static let more = 7
    /// The keys between which each hand stays, and the one that its notes lie around.
    private var ranges: [(low: Int, high: Int, middle: Double)] {
        let bass = (36, 53, 45.0)
        switch self {
        case .close, .guide: return [(57, 81, 67), bass]
        case .open: return [(55, 84, 67), (36, 64, 50)]
        case .left, .rootless, .fourths: return [(0, 0, 0), (47, 70, 57)]
        case .root: return [(0, 0, 0), bass]
        case .position: return [(0, 0, 0), (36, 69, 53)]
        case .shell: return [(0, 0, 0), (38, 64, 50)]
        case .spread: return [(59, 84, 70), (47, 68, 56)]
        case .drop2: return [(55, 84, 68), (43, 67, 55)]
        case .upper: return [(60, 88, 72), (47, 68, 56)]
        }
    }

    /// The degrees of one hand as letters and keys above C.
    private func tones(_ hand: String, _ chord: Numeral, _ key: MusicKey) -> [(step: Int, key: Int)] {
        let (letter, alter) = chord.root(in: key), root = Sheet.Pitch(step: letter, alter: alter).key, own = chord.type.intervals
        return hand.split(separator: "-").compactMap { word -> (step: Int, key: Int)? in
            let degree = word.trimmingCharacters(in: .whitespaces), number = Int(degree.drop { "♭♯".contains($0) })!
            if number == 1 { return (letter, root) }
            // The seventh of a sixth chord is its sixth, the third of a suspended one its fourth or second.
            let sign = degree.first == "♭" ? -1 : degree.first == "♯" ? 1 : 0, found = sign != 0 ? nil : own.first { $0.letters + 1 == number } ?? (number == 7 ? own.first { $0.letters == 5 } : number == 3 ? own.first { $0.letters == 3 } ?? own.first { $0.letters == 1 } : nil)
            if let found { return (letter + found.letters, root + found.semitones) }
            // C5 has no third.
            return [2: 2, 5: 7, 6: 9, 9: 14, 11: 17, 13: 21][number].map { (letter + number - 1, root + $0 + sign) }
        }
    }

    /// The keys of one hand on each octave that it may have, from the bottom, with their letters.
    /// `follows`: another one went before, and where that was near the edge, the nearest position lies beyond it.
    /// `beyond`: how many keys more there are at both ends, to see whether the nearest one lies there. `keys`: all that there are, where these are few.
    private func places(_ hand: String, _ chord: Numeral, _ key: MusicKey, staff: Int, under: Int? = nil, follows: Bool, beyond: Int = 0, on keys: ClosedRange<Int>?) -> [[Sheet.Pitch]] {
        let tones = tones(hand, chord, key)
        var range = ranges[staff]
        if follows, near.contains(staff) { (range.low, range.high) = (range.low - Self.more, range.high + Self.more) }
        if let keys { (range.low, range.high) = (keys.lowerBound, keys.upperBound) }
        if follows, near.contains(staff) { (range.low, range.high) = (range.low - beyond, range.high + beyond) }
        // Under a low tune the hand goes down.
        if let under { (range.low, range.high) = (min(range.low, 38), min(range.high, under - 1)) }
        return (0...8).compactMap { octave in
            var out: [Sheet.Pitch] = []
            for tone in tones {
                let (name, sign) = Numeral.spelled(tone.step % 7, tone.key % 12, most: 2)
                var pitch = Sheet.Pitch(step: name, alter: sign)
                while pitch.key < out.last.map({ $0.key + 1 }) ?? 12 * octave { pitch.step += 7 }
                out.append(pitch)
            }
            guard let first = out.first, let last = out.last else { return nil }
            return first.key >= range.low && last.key <= range.high ? out : nil
        }
    }

    /// The tones of a chord, 0 to 11.
    static func keys(_ chord: Numeral, in key: MusicKey) -> Set<Int> { Set(tones(chord, in: key).map { (Sheet.Pitch(step: $0.letter, alter: $0.alter).key % 12 + 12) % 12 }) }

    /// Each chord's notes, right hand and left hand, each as near to those before as can be. `start`: which form the first chord takes.
    /// `under`: for a tune, the keys that the left hand stays under. `bars`: the bars in which each chord stands; within one, neither hand goes where the other one has been.
    /// On a keyboard with fewer keys the hands come as near to each other as they have to.
    /// `bass`: the lowest notes, where the chords do not say so themselves. `round`: after so many chords they begin again.
    func voiced(_ chords: [Numeral], in key: MusicKey, start: Int = 0, under: [Int]? = nil, bars: [ClosedRange<Int>]? = nil, mixed: Bool = false, bass: [Int]? = nil, round: Int? = nil, on room: Room = .whole) -> [[[Sheet.Pitch]]]? {
        func voiced(on keys: ClosedRange<Int>?) -> [[[Sheet.Pitch]]]? { self == .position ? onRoots(chords, in: key, under: under, mixed: mixed, round: round, keys: keys) : self.voiced(chords, in: key, start: start, under: under, bars: bars, mixed: mixed, ways: ways, keys: keys) }
        let ways = ways(chords, in: key, bass: bass), usual = voiced(on: nil)
        if room.isWhole || usual.map({ room.fits($0.joined().joined().map(\.key)) }) == true { return usual }
        return room.places.lazy.compactMap { voiced(on: $0) }.first
    }

    /// Chords on their root: the roots are one line, as those of a bass are, about between G2 and D4.
    private func onRoots(_ chords: [Numeral], in key: MusicKey, under: [Int]?, mixed: Bool, round: Int?, keys: ClosedRange<Int>?) -> [[[Sheet.Pitch]]]? {
        let all = chords.indices.map { index -> [[Sheet.Pitch]] in
            guard let form = forms(chords[index].type, mixed: mixed, toMinor: chords[index].goesToMinor).first else { return [] }
            return places(chords[index].bass.map { "\($0)" + form.dropFirst() } ?? form, chords[index], key, staff: 1, under: under?[index], follows: false, on: keys)
        }
        guard all.allSatisfy({ !$0.isEmpty }) else { return nil }
        let line = BassLine.line(all.map { $0[0][0] }, on: 43...62, middle: 49, round: round) { index, root in all[index].contains { $0[0].key == root } ? 0 : 100000 }
        let hands = zip(all, line).compactMap { own, root in own.first { $0[0].key == root.key } }
        return hands.count == chords.count ? hands.map { [[], $0] } : nil
    }

    /// How each chord follows from the one before.
    func ways(_ chords: [Numeral], in key: MusicKey, bass: [Int]? = nil) -> [Positions.Way?] {
        let low = bass ?? chords.map { let own = $0.low(in: key); return Sheet.Pitch(step: own.letter, alter: own.alter).key }
        return chords.indices.map { index in
            guard index > 0 else { return nil }
            let from = chords[index - 1], to = chords[index], by = ((low[index] - low[index - 1]) % 12 + 12) % 12, root = (to.semitones - from.semitones + 12) % 12, step = by == 1 || by == 2 ? 1 : by == 10 || by == 11 ? -1 : 0
            func has(_ chord: Numeral, _ notes: Set<Int>) -> Bool { notes.isSubset(of: chord.type.intervals.map(\.semitones)) }
            let hand = step != 0 ? -step : from.type.intervals.contains { $0.letters == 6 } ? -1 : 0
            let isApart = Set(from.type.intervals.map { $0.semitones % 12 }).isDisjoint(with: to.type.intervals.map { ($0.semitones + root) % 12 })
            // In the other ways of playing, those of jazz, chords a second apart often go side by side (Smith, Jazz Theory, page 43).
            guard step != 0, isApart, [.close, .left].contains(self) else { return .init(bass: step, hand: hand, rule: .nearest) }
            let isMajor = has(from, [0, 4, 7])
            // A leading note goes up to its goal, and not down by an augmented second: V and VI in minor, back as well (Heacox, 20), and the root of a diminished chord.
            if isMajor && has(to, [0, 4, 7]) && (root == 1 || root == 11) || has(from, [0, 3, 6]) && root == 1 { return .init(bass: step, hand: hand, rule: .nearest) }
            // V vi, and the same two chords as ♭VII i: books let the leading note go up with the bass where it is on top, and songs always (Hutchinson, 26.7.4; Keyboard Skills, page 20, on I V vi IV).
            if isMajor, has(to, [0, 3, 7]), root == 2, from.semitones == 7 || from.semitones == 10 { return .init(bass: step, hand: hand, rule: .either) }
            return .init(bass: step, hand: hand, rule: .against)
        }
    }

    private func voiced(_ chords: [Numeral], in key: MusicKey, start: Int, under: [Int]?, bars: [ClosedRange<Int>]?, mixed: Bool, ways: [Positions.Way?], keys: ClosedRange<Int>?) -> [[[Sheet.Pitch]]]? {
        let near = near, ranges = ranges
        /// A hand on one of its places.
        struct Lying { let pitches: [Sheet.Pitch], keys: [Int] }
        struct Place: Hashable { let number: Int, form: Int, staff: Int, follows: Bool, beyond: Int }
        // Each chord is tried after every one that may come before it, and lies on the same places each time.
        var known: [Place: [Lying]] = [:], parted: [Int: [[String]]] = [:]
        /// The forms of a chord, each as its hands, the left one first.
        func parts(_ number: Int) -> [[String]] {
            if let own = parted[number] { return own }
            let chord = chords[number], own = forms(chord.type, mixed: mixed, toMinor: chord.goesToMinor).map { form in (chord.bass.map { "\($0)" + form.dropFirst() } ?? form).split(separator: "|").map(String.init) }
            parted[number] = own
            return own
        }
        func lying(_ hand: String, _ place: Place) -> [Lying] {
            if let own = known[place] { return own }
            let own = places(hand, chords[place.number], key, staff: place.staff, under: place.staff == 1 ? under?[place.number] : nil, follows: place.follows, beyond: place.beyond, on: keys).map { Lying(pitches: $0, keys: $0.map(\.key)) }
            known[place] = own
            return own
        }
        /// The places that a chord can take after those before it, the best one first. `meets`: a hand goes where the other one has been in the same bar.
        func options(_ number: Int, after out: [[[Sheet.Pitch]]], free: Bool = false, reach: Int = 0, beyond: Int = 0) -> [(cost: Double, hands: [[Sheet.Pitch]], meets: Bool)] {
            let forms = parts(number), last = out.last?.map { $0.map(\.key) }, from = last.map { last in near.flatMap { last[$0] }.sorted() }
            let same = bars.map { bars in out.indices.filter { bars[$0].overlaps(bars[number]) }.map { out[$0] } } ?? []
            let floor = same.compactMap { $0[1].last?.key }.max() ?? 0, ceiling = same.compactMap { $0[0].first?.key }.min() ?? 127
            var all: [(cost: Double, hands: [[Sheet.Pitch]], meets: Bool)] = []
            for (index, form) in forms.enumerated() where free || !out.isEmpty || index == start % forms.count {
                func places(_ staff: Int) -> [Lying] { lying(form[1 - staff], Place(number: number, form: index, staff: staff, follows: !out.isEmpty, beyond: beyond)) }
                let left = places(1), right = form.count > 1 ? places(0) : [Lying(pitches: [], keys: [])]
                for low in left {
                    for high in right where high.keys.isEmpty || low.keys.last! < high.keys[0] && isTogether(low.keys, high.keys, reach) {
                        let hands = [high.keys, low.keys]
                        var cost = (0...1).reduce(0.0) { sum, staff in
                            let own = hands[staff]
                            guard !own.isEmpty else { return sum }
                            let off = abs(Double(own.reduce(0, +)) / Double(own.count) - ranges[staff].middle)
                            guard let before = last?[staff], !before.isEmpty else { return sum + off }
                            // The bass goes where it has to.
                            let isBass = staff == 1 && own.count == 1 && self != .drop2
                            return sum + Double(Positions.movement(before, own)) * (isBass ? 0.2 : 1) + (near.contains(staff) ? 0.002 * off : 0.25 * max(0, off - 3))
                        }
                        // As `Positions.right` has it: what decides between equally near ones is less than a half step in all, and the middle of the keys only between those that are both right.
                        if let from, let way = ways[number], !near.isEmpty {
                            let to = near.flatMap { hands[$0] }.sorted(), isAlong = way.hand != 0 && Positions.direction(from, to) != way.hand
                            cost -= 0.2 * Double(Positions.kept(from, to))
                            if isAlong { cost += way.rule == .against ? 1000 : 0.15 }
                        }
                        all.append((cost, [high.pitches, low.pitches], low.keys.last! >= ceiling || high.keys.first.map { $0 <= floor } == true))
                    }
                }
            }
            return all.enumerated().sorted { ($0.element.meets ? 1 : 0, $0.element.cost, $0.offset) < ($1.element.meets ? 1 : 0, $1.element.cost, $1.offset) }.map(\.element)
        }
        // At the end of the keys a chord would have to go back, farther than to the nearest place: then the first one stands an octave higher or lower, so that each of the others has it.
        if under == nil, !near.isEmpty, !chords.isEmpty {
            // In its own form if that can be, else in another one.
            for first in options(0, after: []) + options(0, after: [], free: true) {
                var out = [first.hands]
                for number in chords.indices.dropFirst() {
                    guard let best = options(number, after: out, beyond: 12).first, !best.meets, near.allSatisfy({ staff in
                        best.hands[staff].first!.key >= keys?.lowerBound ?? ranges[staff].low - Self.more && best.hands[staff].last!.key <= keys?.upperBound ?? ranges[staff].high + Self.more }) else { break }
                    out.append(best.hands)
                }
                if out.count == chords.count { return out }
            }
        }
        var out: [[[Sheet.Pitch]]] = []
        for number in chords.indices {
            // Under a low tune the first chord may have no room in its own form: then it lies as it can.
            guard let best = options(number, after: out).first ?? (out.isEmpty && under != nil ? options(number, after: out, free: true).first : nil) else { return nil }
            guard best.meets, let bars, var first = out.indices.first(where: { bars[$0].overlaps(bars[number]) }) else { out.append(best.hands); continue }
            // No place is left beside the chords before it in the bar: they go elsewhere, all of them together as near as can be.
            while first > 0, bars[first - 1].overlaps(bars[first]) { first -= 1 }
            first = max(first, number - 5)
            var found: (cost: Double, hands: [[[Sheet.Pitch]]])?
            func go(_ next: Int, _ before: [[[Sheet.Pitch]]], _ cost: Double, _ free: Bool, _ reach: Int) {
                guard next <= number else { found = (cost, before); return }
                for one in options(next, after: before, free: free, reach: reach) where !one.meets && cost + one.cost < found?.cost ?? .infinity { go(next + 1, before + [one.hands], cost + one.cost, free, reach) }
            }
            // The first chord keeps its form if it can; at last the hands lie further apart. Without a way they are not asked at all: a hand never goes where the other one has been.
            for (free, reach) in [(false, 0), (true, 0), (true, 12)] where found == nil { go(first, Array(out[..<first]), 0, free, reach) }
            guard let found else { return nil }
            out = found.hands
        }
        return out
    }

    /// Its chords come close to one another: of the hands that move so, by staff. A bass note goes where it has to, and a chord on its root has one position.
    var near: Set<Int> { switch self { case .root, .position: []; case .close, .guide: [0]; case .left, .shell, .rootless, .fourths: [1]; case .open, .spread, .drop2, .upper: [0, 1] } }

    /// The positions in which these hands can have the same notes, each as its keys in one octave. Only the hands that move close.
    func positions(_ hands: [[Sheet.Pitch]], _ chord: Numeral, in key: MusicKey, mixed: Bool = false) -> [[Int]] {
        func names(_ keys: [Int]) -> [Int] { keys.map { ($0 % 12 + 12) % 12 }.sorted() }
        /// From the bottom, beginning in this octave.
        func keys(_ hand: String, _ octave: Int) -> [Int] {
            tones(hand, chord, key).reduce(into: []) { out, tone in
                var next = tone.key % 12 + 12 * octave
                while next <= out.last ?? -1 { next += 12 }
                out.append(next)
            }
        }
        var out: [[Int]] = []
        for form in forms(chord.type, mixed: mixed, toMinor: chord.goesToMinor) {
            let parts = form.split(separator: "|").map(String.init), low = keys(parts[0], 4)
            guard near != [1] else { if names(low) == names(hands[1].map(\.key)) { out.append(low) }; continue }
            guard names(keys(parts[1], 4)) == names(hands[0].map(\.key)) else { continue }
            guard near != [0] else { out.append(keys(parts[1], 4)); continue }
            guard names(low) == names(hands[1].map(\.key)) else { continue }
            out += (3...7).map { keys(parts[1], $0) }.filter { low.last! < $0[0] && (isTogether(low, $0) || $0[0] - low.last! == hands[0][0].key - hands[1].last!.key) }.map { low + $0 }
        }
        return out
    }

    /// Where the first chord does not lie in the first of its forms, for triads on its root, the note from which it does: "right hand from B up" for Em as B E G. Of two hands that of the right one.
    /// No figure and no slash: these name the lowest note of all, and that is the root in the other hand, or left to the bass.
    func begins(_ hands: [[Sheet.Pitch]], _ chord: Numeral, in key: MusicKey, mixed: Bool = false) -> String? {
        guard let hand = near.min(), let low = hands[hand].first, let form = forms(chord.type, mixed: mixed).first else { return nil }
        let parts = form.split(separator: "|").map(String.init), usual = tones(parts[hand == 0 ? 1 : 0], chord, key)[0].key
        guard (low.key - usual) % 12 != 0 else { return nil }
        return "\(hand == 0 ? "right" : "left") hand from \(Music.letters[low.step % 7] + String(repeating: low.alter < 0 ? "♭" : "♯", count: abs(low.alter))) up"
    }

    /// Which of its forms was taken, where another one has other notes: "1–7" or "1–3" of a shell, of an upper structure the triad, "A♭ over 3–7".
    func shown(_ hands: [[Sheet.Pitch]], _ chord: Numeral, in key: MusicKey) -> String {
        guard [.shell, .fourths, .upper].contains(self) else { return "" }
        func notes(_ keys: [Int]) -> Set<Int> { Set(keys.map { ($0 % 12 + 12) % 12 }) }
        let own = forms(chord.type, mixed: true, toMinor: chord.goesToMinor).map { $0.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) } }.first { parts in
            notes(tones(parts[0], chord, key).map(\.key)) == notes(hands[1].map(\.key)) && notes(parts.count < 2 ? [] : tones(parts[1], chord, key).map(\.key)) == notes(hands[0].map(\.key))
        }
        guard let own else { return "" }
        // As the chord has them: the sixth of C6 stands for a seventh, the fourth of Csus4 for a third.
        func named(_ hand: String) -> String {
            hand.split(separator: "-").map { degree in
                let own = chord.type.intervals.map { $0.letters + 1 }
                return degree == "7" && !own.contains(7) && own.contains(6) ? "6" : degree == "3" && !own.contains(3) ? own.contains(4) ? "4" : own.contains(2) ? "2" : "3" : String(degree)
            }.joined(separator: "–")
        }
        let left = named(own[0])
        for root in hands[0] {
            guard let sign = [[0, 4, 7]: "", [0, 3, 7]: "m", [0, 3, 6]: "dim", [0, 4, 8]: "aug"][notes(hands[0].map { $0.key - root.key }).sorted()] else { continue }
            return Music.letters[root.step % 7] + String(repeating: root.alter < 0 ? "♭" : "♯", count: abs(root.alter)) + sign + " over " + left
        }
        return own.count < 2 ? left : named(own[1]) + " over " + left
    }

    /// The notes of a chord whose symbol names one above the seventh, 0 to 11: who adds one that the form leaves out plays the chord all the same.
    static func tensions(_ chord: Numeral, in key: MusicKey) -> Set<Int> {
        let (letter, alter) = chord.root(in: key), root = Sheet.Pitch(step: letter, alter: alter).key
        return chord.type.intervals.contains { $0.letters > 7 } ? Set(chord.type.intervals.map { (root + $0.semitones) % 12 }) : []
    }

    /// The notes of a chord, each with its letter, its sign and its number in the chord, 1 for the third.
    static func tones(_ chord: Numeral, in key: MusicKey) -> [(degree: Int, letter: Int, alter: Int)] {
        let (letter, alter) = chord.root(in: key), root = Sheet.Pitch(step: letter, alter: alter).key
        return chord.type.intervals.map { interval in
            let (name, sign) = Numeral.spelled((letter + interval.letters) % 7, (root + interval.semitones) % 12, most: 2)
            return (interval.letters, name, sign)
        }
    }

    /// The hands belong to one chord: no wider gap than an octave between them, and in Drop 2 the low note is the one that was taken out.
    /// `reach`: how many keys more they may lie apart.
    private func isTogether(_ low: [Int], _ high: [Int], _ reach: Int = 0) -> Bool {
        switch self {
        case .drop2: low[0] + 12 > high[1] && low[0] + 12 < high[2]
        case .spread: high[0] - low.last! <= 12 + reach
        case .open, .upper: high[0] - low.last! <= 14 + reach
        default: true
        }
    }

}
