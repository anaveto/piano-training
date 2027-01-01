import Foundation

// What Technique plays besides scales, chords and octaves: double notes, trills, finger patterns that move through a scale, and left-hand
// patterns over chord changes.

/// A finger pattern that moves through a scale or chord step by step: the notes counted from the lowest one of its place, 1 to 9.
struct Pattern: Identifiable, Hashable {
    let id: String, name: String, up: [Int], down: [Int]
    /// The fingers as they are printed: the right and the left hand's upward, then both downward. None for other patterns than Hanon's.
    private(set) var printed: [[Int]] = []

    private static func read(_ text: String) -> [Int] { text.compactMap(\.wholeNumberValue) }

    /// On the way down it is turned over, if it is not written otherwise.
    private init(_ id: String, _ name: String, _ up: String, _ down: String? = nil) {
        (self.id, self.name, self.up) = (id, name, Self.read(up))
        self.down = down.map(Self.read) ?? Self.turned(Self.read(up))
    }

    static func turned(_ up: [Int]) -> [Int] { let top = up.max() ?? 1; return up.map { top + 1 - $0 } }

    /// "The Virtuoso Pianist" by Charles-Louis Hanon (1819 to 1900), numbers 1 to 30, read from the notes: the keys, the right hand's fingers and the left hand's, and the same for
    /// the way down where that is no mirror image, in which the hands change their fingers. Where the print leaves a finger out, the next key has the next one.
    static let hanon: [Pattern] = ["13456543 12345432 54321234", "13654543 12543432 53123234 | 63123234 52123234 13543432", "13654345 12543234 53123432 | 63123432 52123432 13543234",
                                   "12136543 12125432 54531234 | 65631234 54521234 12135432", "16564534 15453423 51213243 | 12132435 12132435 54534231", "16564636 15453525 51213141",
                                   "13243543 13243543 53423134", "13564534 12453423 54213243", "13435465 12324354 54342312", "16543434 15432323 51234343",
                                   "13656545 12545434 53121232 | 63121232 52121232 13545434", "61321231 51321231 15345435", "31425345 31425345 35241321 | 35243123 35243134 31423532",
                                   "12434354 12434354 54232313", "13243546 12132435 53423121", "13236545 13235434 53431232 | 63431232 52321232 13235434",
                                   "13657656 12435434 54231232 | 74231231 53231231 12435435", "12435423 12435423 54231243", "16456435 15345324 51321342", "13686564 12454342 54212324 | 86313231 54213231 12453435",
                                   "1232134565456543 1232123454345432 5434543212321234", "1323134564546543 1323123453435432 5343543213231234", "1232123216543454 1232123215432343 5434543451234323",
                                   "3231323132316453 3231323132315342 3435343534351324 | 4656465646561324 3545354535451324 3121312131215342",
                                   "1231234234543543 1231234234543543 5435432432123134 | 5435432432132123 5435432432132134 1231234234534543",
                                   "3453234212316565 3453234212315454 3213432454351212 | 5345423431232121 5345423431232132 1321243235434534",
                                   "3423134565656543 3423123454545432 3243543212121234 | 6564543212121234 5453543212121234 1213123454545432",
                                   "1323132316564534 1323132315453423 5343534351213243",
                                   "1213232434354545 1213232434354534 5453434232312132 | 5453434232312323 5453434232313434 1213232434354343",
                                   "1212121365656564 1212121254545453 5454545312121213"]
        .enumerated().map { number, text in
            let ways = text.components(separatedBy: " | ").map { $0.components(separatedBy: " ") }, fingers = ways.map { Array($0.dropFirst()) }
            var own = Pattern("h\(number + 1)", "Hanon \(number + 1)", ways[0][0], ways.count > 1 ? ways[1][0] : nil)
            own.printed = (fingers[0] + (fingers.count > 1 ? fingers[1] : fingers[0].reversed())).map(read)
            return own
        }
    static let short: [Pattern] = [("13", "Broken thirds"), ("14", "Broken fourths"), ("16", "Broken sixths"), ("123", "1 2 3"), ("1234", "1 2 3 4"), ("1235", "1 2 3 5"), ("1353", "1 3 5 3"), ("1324", "1 3 2 4"), ("12131415", "1 2 1 3 1 4 1 5")]
        .map { Pattern("p" + $0.0, $0.1, $0.0) }
    static let ready = short + hanon
    private static let byId = Dictionary(uniqueKeysWithValues: ready.map { ($0.id, $0) })

    /// "h1", or one of the user's own: "p13245".
    static func named(_ id: String) -> Pattern? {
        if let own = byId[id] { return own }
        let digits = id.dropFirst()
        guard id.first == "p", (2...16).contains(digits.count), digits.allSatisfy({ ("1"..."9").contains($0) }) else { return nil }
        return Pattern(id, digits.map(String.init).joined(separator: " "), String(digits))
    }

    /// The 24 orders of four notes.
    static let orders: [[Int]] = {
        func all(_ left: [Int]) -> [[Int]] { left.isEmpty ? [[]] : left.flatMap { first in all(left.filter { $0 != first }).map { [first] + $0 } } }
        return all([0, 1, 2, 3])
    }()
}

/// Chord changes for the left hand's patterns, a bar each.
struct Changes {
    /// Steps from the tonic and signs against its major scale, and the chord's own against the major scale on its root.
    let chords: [(root: (step: Int, alter: Int), tones: [(step: Int, alter: Int)])]

    private static let kinds = ["M": "1 3 5", "m": "1 b3 5", "7": "1 3 5 b7", "m7": "1 b3 5 b7", "maj7": "1 3 5 7", "m7b5": "1 b3 b5 b7"]
    /// "1 M, 4 M, 5 7, 1 M"
    private init(_ text: String) {
        chords = text.components(separatedBy: ", ").map { part in
            let words = part.split(separator: " ").map(String.init)
            return (Material.steps(words[0])[0], Material.steps(Self.kinds[words[1]]!))
        }
    }

    static let named = ["cadence": Changes("1 M, 4 M, 5 7, 1 M"), "cadenceMinor": Changes("1 m, 4 m, 5 7, 1 m"), "fifties": Changes("1 M, 6 m, 4 M, 5 7"), "canon": Changes("1 M, 5 M, 6 m, 3 m, 4 M, 1 M, 4 M, 5 7"),
                        "twoFive": Changes("2 m7, 5 7, 1 maj7, 1 maj7"), "twoFiveMinor": Changes("2 m7b5, 5 7, 1 m, 1 m"),
                        "blues": Changes("1 7, 4 7, 1 7, 1 7, 4 7, 4 7, 1 7, 1 7, 5 7, 4 7, 1 7, 5 7")]
}

extension Drill {
    /// Notes or chords struck together, with their length as it is written.
    typealias Strike = (tones: [Tone], length: Sheet.Length)

    /// The tone so many letters above another one, its sign against the major scale there.
    static func above(_ root: Tone, _ step: Int, _ alter: Int) -> Tone {
        let octave = Int((Double(step) / 7).rounded(.down)), key = root.key + [0, 2, 4, 5, 7, 9, 11][step - 7 * octave] + 12 * octave + alter
        return Tone(step: root.step + step, alter: key - Tone(step: root.step + step, alter: 0).key)
    }

    /// The same, unless it would need a double sign that the lower one has not.
    static func interval(above low: Tone, _ step: Int, _ alter: Int) -> Tone? {
        let own = above(low, step, alter)
        return abs(own.alter) > max(1, abs(low.alter)) ? nil : own
    }

    /// The left hand's pattern over the changes with the chords in the right one, and the root at the end.
    func bass(in key: MusicKey) -> [[Strike]] {
        let own = Changes.named[material]!, all = form == .joined ? own.chords + own.chords : own.chords, (letter, alter) = Self.tonic(key.sharps, source), whole = Sheet.Length(type: form == .waltz ? 2 : 1, dots: form == .waltz ? 1 : 0)
        let tonic = Tone(step: 2 * 7 + letter, alter: alter)
        /// The octave in which a tone lies closest above this key.
        func from(_ low: Int, _ tone: Tone) -> Tone {
            var tone = tone
            while tone.key < low { tone = Tone(step: tone.step + 7, alter: tone.alter) }
            while tone.key >= low + 12 { tone = Tone(step: tone.step - 7, alter: tone.alter) }
            return tone
        }
        let quarter = Sheet.Length(type: 4), eighth = Sheet.Length(type: 8), half = Sheet.Length(type: 2)
        var left: [Strike] = [], right: [Strike] = [], last: [Int] = []
        /// The chord in the position that is closest to the one before, for a hand that begins at this key.
        func close(_ tones: [Tone], _ low: Int, _ last: [Int]) -> [Tone] {
            let all = tones.indices.map { first -> [Tone] in
                var out = [from(low, tones[first])]
                for next in 1..<tones.count { out.append(from(out.last!.key + 1, tones[(first + next) % tones.count])) }
                return out
            }
            let home = last.isEmpty ? [low + 3, low + 7, low + 10] : last
            func way(_ chord: [Tone]) -> Int { zip(chord.map(\.key), home).map { abs($0 - $1) }.reduce(0, +) }
            return all.min { way($0) < way($1) }!
        }
        let count = all.count
        var inner: [Int] = [], turn = 0, walked: Tone?
        for (index, chord) in all.enumerated() {
            // A walking bass goes on where it has led to.
            let root = walked ?? from(form == .tenths ? 36 : 40, Self.above(tonic, chord.root.step, chord.root.alter)), tones = chord.tones.map { Self.above(root, $0.step, $0.alter) }
            // Three notes: a seventh chord without its fifth.
            let three = tones.count > 3 ? [tones[0], tones[1], tones[3]] : tones, high = close(three, 60, last)
            last = high.map(\.key)
            if form == .joined { right.append((high, half)) } else if form != .spread { right.append((high, whole)) }
            let octave = Tone(step: root.step + 7, alter: root.alter), low = Tone(step: root.step - 7, alter: root.alter), base = low.key >= 28 ? low : root, fifth = Self.above(base, 4, chord.tones[2].alter)
            switch form {
            case .alberti:
                // The first chord has its root at the bottom.
                let first = from(41, three[0]), own = inner.isEmpty ? [first, from(first.key, three[1]), from(first.key, three[2])] : close(three, 45, inner)
                inner = own.map(\.key)
                left += (0..<4 * figure).map { ([own[[0, 2, 1, 2][$0 % 4]]], Self.even(figure)[0]) }
            case .waltz, .stride:
                let own = close(three, 48, inner)
                inner = own.map(\.key)
                // The fifth where the chord stays.
                turn = index > 0 && all[index - 1].root == chord.root ? turn + 1 : 0
                left += form == .waltz ? [([turn % 2 == 0 ? base : fifth], quarter), (own, quarter), (own, quarter)] : [([base], quarter), (own, quarter), ([fifth], quarter), (own, quarter)]
            case .joined: left.append(([root], half))
            case .spread:
                // Up from the bass, then on in the right hand.
                left += [base, fifth, Tone(step: base.step + 7, alter: base.alter), Self.above(base, 9, chord.tones[1].alter)].map { ([$0], eighth) } + [([], half)]
                right += [([], half)] + (high + [Tone(step: high[0].step + 7, alter: high[0].alter)]).map { ([$0], eighth) }
            case .sunk:
                let own = close(three, 48, inner)
                inner = own.map(\.key)
                left += [([base], quarter)] + Array(repeating: (own, quarter), count: 3)
            case .boogie:
                let sixth = Self.above(root, 5, 0), seventh = Self.above(root, 6, -1)
                left += [root, tones[1], tones[2], sixth, seventh, sixth, tones[2], tones[1]].map { ([$0], eighth) }
            case .walking:
                // A half step below the next root leads there.
                let to = from(40, index == count - 1 ? tonic : Self.above(tonic, all[index + 1].root.step, all[index + 1].root.alter))
                func leads(_ goal: Tone) -> Tone { Tone(step: goal.step - 1, alter: goal.key - 1 - Tone(step: goal.step - 1, alter: 0).key) }
                let goal = [-7, 0, 7].map { Tone(step: to.step + $0, alter: to.alter) }.filter { (33...52).contains($0.key) }.min { abs(leads($0).key - tones[2].key) < abs(leads($1).key - tones[2].key) }!, lead = leads(goal)
                walked = goal
                left += [root, tones[1], tones[2], lead].map { ([$0], quarter) }
            default:
                // Root, fifth, tenth, fifth.
                let tenth = Self.above(root, 9, chord.tones[1].alter)
                left += [root, tones[2], tenth, tones[2], octave, tones[2], tenth, tones[2]].map { ([$0], eighth) }
            }
        }
        let home = from(form == .tenths ? 36 : 40, tonic), end = source.isMinor ? -1 : 0
        left.append(([walked ?? home], form.isPedalled ? half : whole))
        right.append((close([home, Self.above(home, 2, end), Self.above(home, 4, 0)], 60, last), form.isPedalled ? half : whole))
        // The hands and the pedal come up together.
        if form.isPedalled { left.append(([], half)); right.append(([], half)) }
        // The right hand is an octave higher where the left one comes up to its keys.
        if hands == 2, Self.meet([right, left]) { right = right.map { ($0.tones.map { Tone(step: $0.step + 7, alter: $0.alter) }, $0.length) } }
        return [right, left]
    }

    /// Chords for the left hand under what the right one plays, a bar each: the one of the scale, or ii, V and I.
    func held(in key: MusicKey, base: Int, bars: Int) -> [[Tone]] {
        let own = source
        // Root, third, fifth and seventh, as far as the scale has them.
        let tones = [0, 2, 4, 6].compactMap { step in own.steps.firstIndex { $0.step == step } }
        guard motion == .cadence, hasCadence else { return Array(repeating: tones.map { tone($0, key.sharps, base: base) }, count: bars) }
        // Each voice goes to the next note.
        let chords = [[1, 3, 5, 7], [-1, 1, 3, 4], own.isMinor ? [0, 2, 4] : [-1, 0, 2, 4]]
        return (0..<bars).map { bar in chords[bar == bars - 1 ? 2 : [0, 1, 2, 2][bar % 4]].map { tone($0, key.sharps, base: base) } }
    }

    /// "major:run", of a finger pattern "major:h5".
    var group: String { "\(material):\(testName ?? (form == .pattern ? pattern : form == .reach ? leap.id : short))" }

    var hasCadence: Bool { ["major", "harmonic"].contains(material) && !form.isBass }
}
