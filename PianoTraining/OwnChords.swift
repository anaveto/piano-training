import Foundation

/// Chords that were played one after the other, as an exercise in every key: as they lay, and with the other notes of the upper hand on top.
struct OwnChords: Equatable {
    /// The keys of each, from the lowest up, and when it was struck.
    private(set) var chords: [(keys: [Int], at: Double)] = []
    /// What is held now, and whether one of its keys was let go: the next key begins another chord.
    private var down: Set<Int> = [], isLeft = true

    /// All of it: a page keeps no change that leaves it equal.
    static func == (a: OwnChords, b: OwnChords) -> Bool { a.chords.elementsEqual(b.chords, by: ==) && (a.down, a.isLeft) == (b.down, b.isLeft) }

    mutating func key(_ key: Int, _ isDown: Bool, _ time: Double) {
        guard isDown else {
            // Played legato, keys of the last chord go up while this one stands already; one of them that stays belongs to both.
            if !isLeft, chords.last?.keys.contains(key) == true {
                chords[chords.count - 1].keys = down.union(chords.last!.keys).sorted()
                isLeft = true
            }
            down.remove(key)
            // One key alone is no chord.
            if down.isEmpty, chords.last?.keys.count == 1 { chords.removeLast() }
            return
        }
        if isLeft {
            if chords.last?.keys.count == 1 { chords.removeLast() }
            chords.append(([], time))
        }
        (isLeft, chords[chords.count - 1].keys) = (false, Set(chords.last!.keys + [key]).sorted())
        down.insert(key)
    }

    var isEmpty: Bool { chords.isEmpty }
    /// One chord goes nowhere.
    var isExercise: Bool { chords.count > 1 }
    var told: String { isEmpty ? "Play two or more chords, one after the other, as fast as they should go." : names.joined(separator: "   ") }

    mutating func removeLast() { if !chords.isEmpty { chords.removeLast(); isLeft = true } }

    /// The left and the right hand: at the widest gap where one hand cannot reach all.
    static func hands(_ keys: [Int]) -> [[Int]] {
        guard let low = keys.first, let high = keys.last else { return [[], []] }
        if high - low <= 14, keys.count <= 5 { return low >= 55 || low + high >= 120 ? [keys, []] : [[], keys] }
        let gaps = zip(keys, keys.dropFirst()).map { $1 - $0 }
        // Each hand has to reach what it gets.
        let cuts = gaps.indices.filter { keys[$0] - low <= 16 && high - keys[$0 + 1] <= 16 }, cut = (cuts.isEmpty ? Array(gaps.indices) : cuts).max { (gaps[$0], -abs(keys[$0] - 59)) < (gaps[$1], -abs(keys[$1] - 59)) }!
        return [Array(keys[(cut + 1)...]), Array(keys[...cut])]
    }

    /// How many positions the upper hand has: as many as each of its chords has notes.
    var positions: Int { max(1, chords.map { chord in let own = Self.hands(chord.keys); return (own[0].isEmpty ? own[1] : own[0]).count }.min() ?? 1) }

    /// Its lowest notes, so many, an octave higher; back into the reach of the ear if that is too high.
    private static func turned(_ keys: [Int], by number: Int) -> [Int] {
        let out = keys.enumerated().map { $0.offset < number ? $0.element + 12 : $0.element }.sorted()
        return out.last ?? 0 > 88 ? out.map { $0 - 12 } : out
    }

    /// With the fewest signs before the notes, and then in the signature. In minor where the last chord is a minor one on that tonic.
    var key: MusicKey {
        let sharps = Self.sharps(chords.flatMap(\.keys))
        let last = chords.last.flatMap { Self.chord($0.keys) }, relative = ((sharps * 7 + 9) % 12 + 12) % 12
        return MusicKey(rawValue: sharps + 7 + (last?.root == relative && last?.type.intervals.contains { $0.semitones == 3 } == true ? 15 : 0))
    }

    /// The signature that leaves the fewest signs before these notes, and has the fewest itself.
    static func sharps(_ keys: [Int]) -> Int {
        (-6...6).min { a, b in
            func cost(_ sharps: Int) -> (Int, Int) { (keys.filter { Sheet.Pitch(key: $0, sharps: sharps).alter != sign(Sheet.Pitch(key: $0, sharps: sharps).step, sharps) }.count, abs(sharps)) }
            return cost(a) < cost(b)
        } ?? 0
    }

    /// The same in major and minor. The raised seventh of a minor key counts as one of its notes where its tonic and its third are there, too: F♯ G A B♭ is in G minor. A white key
    /// is not made a sharp for that: F F♯ A stays as it is.
    static func key(of keys: [Int]) -> MusicKey {
        let all = (-6...6).flatMap { [MusicKey(rawValue: $0 + 7), MusicKey(rawValue: $0 + 22)] }
        func cost(_ key: MusicKey) -> Int {
            let tonic = ((key.sharps * 7 + 9) % 12 + 12) % 12, classes = Set(keys.map { $0 % 12 }), isMinor = key.isMinor && classes.isSuperset(of: [tonic, (tonic + 3) % 12])
            return keys.filter { one in
                let (note, sign) = key.written(one)
                return sign && !(isMinor && one % 12 == (tonic + 11) % 12 && (note.alter == 0 || Written(key: one).alter != 0))
            }.count
        }
        return all.min { (cost($0), abs($0.sharps), $0.isMinor ? 1 : 0) < (cost($1), abs($1.sharps), $1.isMinor ? 1 : 0) }!
    }

    /// The sign that a note on this step has by the signature.
    static func sign(_ step: Int, _ sharps: Int) -> Int {
        // F C G D A E B, and backwards for the flats.
        let place = [3, 0, 4, 1, 5, 2, 6].firstIndex(of: Written(step: step, alter: 0).letter)!
        return sharps > place ? 1 : -sharps > 6 - place ? -1 : 0
    }

    /// What it is called: as Free play calls it, else the simplest chord whose notes these are, over its lowest note if it can be.
    static func chord(_ keys: [Int]) -> (root: Int, type: ChordType)? {
        if let own = Chord.named(keys), simple.contains(own.type), keys.contains(where: { $0 % 12 == own.root }), own.bass == nil || own.type.intervals.contains(where: { $0.semitones % 12 == own.bass }) { return (own.root, own.type) }
        let notes = Set(keys.map { $0 % 12 }), low = (keys.min() ?? 0) % 12
        for root in [low] + notes.subtracting([low]).sorted() {
            if let type = simple.first(where: { type in Set(type.intervals.map { ($0.semitones + root) % 12 }) == notes }) { return (root, type) }
        }
        // Without the fifth; of a thirteenth chord also without the ninth, or both.
        for left in [[7], [14], [7, 14]] {
            for root in [low] + notes.subtracting([low]).sorted() {
                if let type = simple.first(where: { type in type.intervals.count > (left.contains(14) ? 5 : 3) && Set(type.intervals.filter { !left.contains($0.semitones) }.map { ($0.semitones + root) % 12 }) == notes }) { return (root, type) }
            }
        }
        return nil
    }
    private static let simple: [ChordType] = ["", "m", "7", "m7", "maj7", "6", "m6", "dim", "aug", "sus4", "sus2", "m7♭5", "dim7", "m(maj7)", "9", "m9", "maj9", "7sus4", "7♭9", "7♯9", "6/9", "7♯11", "7♭13", "maj7♯11", "m11", "13"].compactMap { ChordType(rawValue: $0) }

    /// Keys as notes of their chord: each on the letter that it has above the root, A C♯ E G in D minor. The root as the key has it, else with the fewest signs in its chord.
    private func written(_ keys: [Int], in chord: [Int]) -> [Written] {
        let key = key, own = Self.chord(chord).map { own in
            let (note, isSigned) = key.written(60 + own.root)
            return (root: isSigned ? Chord(root: own.root, type: own.type).notes[0] : note, type: own.type)
        }
        return keys.map { one in
            own.flatMap { own in
                own.type.intervals.first { ($0.semitones + own.root.key - one) % 12 == 0 }.flatMap { Written(key: one, letter: (own.root.letter + $0.letters) % 7) }
            } ?? key.written(one).note
        }
    }

    /// Their names in the key, as far as they have some.
    var names: [String] {
        chords.map { chord in
            guard let (root, type) = Self.chord(chord.keys) else { return "?" }
            let names = written([60 + root, chord.keys[0]], in: chord.keys).map(Chord.name)
            return names[0] + type.rawValue + (chord.keys[0] % 12 == root ? "" : "/" + names[1])
        }
    }

    /// Two chords to a bar, as fast as they were played.
    var tempo: Int {
        let steps = zip(chords, chords.dropFirst()).map { $1.at - $0.at }.sorted()
        return steps.isEmpty ? 60 : min(120, max(40, Int((24 / max(0.1, steps[steps.count / 2])).rounded()) * 5))
    }

    /// `every`: the other positions of the upper hand after them.
    func sheet(every: Bool) -> Sheet {
        var sheet = Sheet()
        let key = key, bars = (chords.count + 1) / 2
        (sheet.title, sheet.isMinor, sheet.tempo) = (names.contains("?") ? "Own chords" : names.joined(separator: " "), key.isMinor, tempo)
        for turn in 0..<(every ? positions : 1) {
            for bar in 0..<bars {
                var own = Sheet.Bar(voices: [Sheet.Voice(staff: 0), Sheet.Voice(staff: 1)])
                if sheet.bars.isEmpty { (own.sharps, own.time) = (key.sharps, Sheet.Time()) }
                let here = chords[2 * bar..<min(chords.count, 2 * bar + 2)]
                for chord in here {
                    var hands = Self.hands(chord.keys)
                    let upper = hands[0].isEmpty ? 1 : 0
                    hands[upper] = Self.turned(hands[upper], by: turn)
                    for staff in 0...1 {
                        own.voices[staff].events.append(Sheet.Event(pitches: written(hands[staff], in: chord.keys).map { Sheet.Pitch(step: $0.step, alter: $0.alter) }, length: Sheet.Length(type: here.count == 1 ? hands[staff].isEmpty ? 0 : 1 : 2)))
                    }
                }
                sheet.bars.append(own)
            }
        }
        return sheet
    }
}
