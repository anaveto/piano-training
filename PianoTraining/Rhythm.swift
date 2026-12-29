import Foundation

// What Rhythm's exercises are made of, and what a session goes through. How they are written: RhythmWriter.swift.

/// The tempo goes from one part of itself to another, evenly in time, as a runner slows down; after it it is the exercise's own again.
struct Bend: Codable, Hashable {
    let start: Int, end: Int, from: Double, to: Double
    private var change: Double { (to * to - from * from) / Double(end - start) }
    /// How long the ticks from its start on last, in ticks at the tempo itself, and back.
    func time(_ ticks: Double) -> Double { change == 0 ? ticks / from : 2 * ((from * from + change * ticks).squareRoot() - from) / change }
    func ticks(_ time: Double) -> Double { from * time + change * time * time / 4 }
}

/// A metre by its groups: 7/8 as 2+2+3.
struct Metre: Codable, Hashable {
    var groups: [Int], unit: Int

    var beats: Int { groups.reduce(0, +) }
    var ticks: Int { beats * 1920 / unit }
    private var isEven: Bool { Set(groups).count == 1 }
    var name: String { "\(beats)/\(unit)" + (isEven ? "" : " (\(groups.map(String.init).joined(separator: "+")))") }

    /// In sixteenths figures are those of eighths, half as long.
    var plain: Metre { unit == 16 ? Metre(groups, 8) : self }
    /// The beats that figures fill: quarters, or in eighths groups of two and of three.
    var parts: [Int] {
        guard unit >= 8 else { return Array(repeating: 480, count: ticks / 480) }
        let eighth = 1920 / unit
        return groups.flatMap { group -> [Int] in
            if group % 3 == 0 { return Array(repeating: 3 * eighth, count: group / 3) }
            return Array(repeating: 2 * eighth, count: group / 2 - group % 2) + (group % 2 == 0 ? [] : [3 * eighth])
        }
    }
    /// The beats of the metronome in a bar, by their length in ticks. Groups of one length are beats: dotted quarters in 6/8, dotted halves in 6/4, halves in
    /// 4/4 that is counted in two. Of groups that differ each is a beat, the two and the three eighths of 5/8; in 5/4 the quarters are.
    var lengths: [Int] {
        let one = 1920 / unit, groups = groups.count > 1 && unit == 8 ? groups.flatMap { $0 == 4 ? [2, 2] : [$0] } : groups
        guard Set(groups).count == 1 else { return unit < 8 ? Array(repeating: one, count: beats) : groups.map { $0 * one } }
        let own = groups[0] * one, isBeat = groups[0] == 3 ? groups.count > 1 || unit > 4 : groups.count > 1 && own <= (groups[0] == 4 ? 480 : 960)
        return isBeat ? groups.map { _ in own } : Array(repeating: one, count: beats)
    }
    /// The strong ones: the first of a bar, in 5/4 that of each group.
    var strong: Set<Int> { unit < 8 && !isEven ? Set(groups.indices.map { groups[..<$0].reduce(0, +) * 1920 / unit }) : [0] }

    /// The note that a tempo names, in quarters: the beat, or where the beats differ what the metre counts.
    var quarters: Double { Double(Set(lengths).count == 1 ? lengths[0] : 1920 / unit) / 480 }
    func count(_ tempo: Int) -> Int { Int((Double(tempo) / quarters).rounded()) }
    /// A tempo in quarter notes a minute by the beats that are heard: "40 dotted quarter notes a minute".
    func tempo(_ tempo: Int) -> String {
        let names = [4: "whole", 2: "half", 1: "quarter", 0.5: "eighth", 0.25: "sixteenth", 0.125: "thirty-second"]
        return "\(count(tempo)) \(names[quarters] ?? names[quarters / 1.5].map { "dotted " + $0 } ?? "beat") notes a minute"
    }

    static let common = [Metre([4], 4), Metre([3], 4), Metre([2], 4), Metre([2], 2), Metre([3, 2], 4), Metre([2, 3], 4),
                         Metre([3, 3], 8), Metre([3, 3, 3], 8), Metre([3, 3, 3, 3], 8), Metre([3], 8), Metre([3, 2], 8), Metre([2, 3], 8),
                         Metre([2, 2, 3], 8), Metre([2, 3, 2], 8), Metre([3, 2, 2], 8), Metre([3, 3, 2], 8), Metre([2, 2, 2, 3], 8), Metre([3, 3, 2, 2, 2], 8)]

    init(_ groups: [Int], _ unit: Int) { (self.groups, self.unit) = (groups, unit) }

    /// As musicians count so many notes to a bar: by threes where three divides them, but for 3/4 and 3/2; else each note by itself, five and seven of them in
    /// groups, sixteenths by fours or twos. `notes`: from where to where in its bar each note, rest and beam goes. Where they lie much better in
    /// other groups these hold: 6/4 as three halves, 9/8 as 2+2+2+3. 6/8 says itself what it is.
    init(_ beats: Int, _ unit: Int, notes: [Range<Int>] = []) {
        self.init(Self.usual(beats, unit), unit)
        guard unit >= 4, (5...16).contains(beats), !(beats == 6 && unit > 4), beats % 3 == 0 || (unit == 4 ? beats < 8 : unit == 8 || beats % 4 != 0) else { return }
        let all = [groups] + Self.parts(beats).filter { $0 != groups }
        /// Those that lie across a border without filling whole groups.
        let crossed = all.map { groups in
            let edges = groups.reduce(into: [0]) { $0.append($0.last! + $1 * 1920 / unit) }
            return notes.filter { note in edges.contains { note.lowerBound < $0 && $0 < note.upperBound } && !(edges.contains(note.lowerBound) && edges.contains(note.upperBound)) }.count
        }
        let best = crossed.indices.min { crossed[$0] < crossed[$1] }!
        if crossed[best] <= crossed[0] - 2, 2 * crossed[best] <= crossed[0] { groups = all[best] } else if unit < 8, !isEven, crossed.dropFirst().contains(where: { $0 <= crossed[0] }) { groups = [beats] }
    }
    /// Counted in halves, as the sign for it says.
    var halved: Metre { (beats, unit) == (4, 4) ? Metre([2, 2], 4) : self }
    private static func usual(_ beats: Int, _ unit: Int) -> [Int] {
        if beats % 3 == 0, unit >= 8 || unit == 4 && beats > 3 { return Array(repeating: 3, count: beats / 3) }
        if unit < 4 || beats < 5 && unit <= 8 || unit == 4 && beats > 7 { return [beats] }
        if let own = [5: [3, 2], 7: [2, 2, 3], 10: [3, 2, 3, 2], 11: [3, 3, 3, 2], 13: [3, 3, 3, 2, 2]][beats] ?? (unit == 8 && beats == 8 ? [3, 3, 2] : nil) { return own }
        if beats % 4 == 0, beats > 4 { return Array(repeating: 4, count: beats / 4) }
        return beats < 4 ? [beats] : Array(repeating: 2, count: beats / 2 - beats % 2) + (beats % 2 == 0 ? [] : [3])
    }
    /// All ways to make a number of twos and threes.
    private static func parts(_ number: Int) -> [[Int]] { number == 0 ? [[]] : [2, 3].filter { $0 <= number }.flatMap { first in parts(number - first).map { [first] + $0 } } }
}

/// A figure as it is written: "8. 16", "4r 8t 8t 8t~". r a rest, ~ tied to the next note; t a triplet's note, q of five in the time of four, x of six, s of
/// seven, d of two in the time of three, u of four in the time of three.
struct Figure: Hashable {
    struct Sign: Hashable { var length: Sheet.Length, isRest = false, isTied = false }
    let signs: [Sign], ticks: Int

    init(_ text: String) {
        signs = text.split(separator: " ").map { word in
            let kinds: [Character: (Int, Int)] = ["t": (3, 2), "q": (5, 4), "x": (6, 4), "s": (7, 4), "d": (2, 3), "u": (4, 3)]
            let (actual, normal) = word.compactMap { kinds[$0] }.first ?? (1, 1)
            return Sign(length: Sheet.Length(type: Int(word.prefix { $0.isNumber })!, dots: word.contains(".") ? 1 : 0, actual: actual, normal: normal), isRest: word.contains("r"), isTied: word.contains("~"))
        }
        ticks = Int(signs.reduce(0) { $0 + $1.length.ticks }.rounded())
    }
}

/// Something to learn about rhythm.
struct Skill: Identifiable, Hashable {
    enum Group: String, CaseIterable { case plain = "In twos", dotted = "Dotted and off the beat", threes = "In threes", groups = "Threes, fives and sevens in a beat", metres = "Metres", patterns = "Patterns", tempo = "Slower and faster" }

    let id: String, name: String, group: Group, level: Double, figures: [Figure]
    /// Where it comes in the automatic mode.
    let metres: [Metre]
    /// A pattern of whole bars.
    var bars: [Figure] = []

    private init(_ id: String, _ name: String, _ group: Group, _ level: Double, _ figures: [String], _ metres: [Metre] = [Metre([4], 4), Metre([3], 4), Metre([2], 4)], bars: [String] = []) {
        (self.id, self.name, self.group, self.level, self.figures, self.metres, self.bars) = (id, name, group, level, figures.map(Figure.init), metres, bars.map(Figure.init))
    }

    static let twos = [Metre([4], 4), Metre([2], 4)], threes = [Metre([3, 3], 8), Metre([3, 3, 3], 8), Metre([3, 3, 3, 3], 8)]
    static let all: [Skill] = [
        Skill("quarters", "Quarters and halves", .plain, 1, ["4", "4", "2"]),
        Skill("eighths", "Eighths", .plain, 1.5, ["8 8"]),
        Skill("rests", "Rests on the beat", .plain, 2, ["4r", "4r", "4"]),
        Skill("sixteenths", "Sixteenths", .plain, 4, ["16 16 16 16"]),
        Skill("mixed", "Eighths and sixteenths", .plain, 4.5, ["8 16 16", "16 16 8"]),
        Skill("thirtyseconds", "Thirty-seconds", .plain, 7, ["32 32 32 32 32 32 32 32", "16 16 32 32 32 32", "32 32 32 32 16 16", "8 32 32 32 32"]),
        Skill("dotted", "Dotted quarters", .dotted, 3, ["4. 8"], twos + [Metre([3], 4)]),
        Skill("offbeats", "Eighths off the beat", .dotted, 3.5, ["8r 8", "8r 8", "8 8r"]),
        Skill("ties", "Ties over the beat", .dotted, 3.5, ["8 8", "8 8", "4"]),
        Skill("syncopes", "Syncopated eighths", .dotted, 4, ["8 4 8", "8 4 4 8", "8 4."], twos + [Metre([3], 4)]),
        Skill("swing", "Swing eighths", .dotted, 4.2, ["8 8", "8 8", "4"], twos + [Metre([3], 4)]),
        Skill("swingoff", "Swing eighths off the beat", .dotted, 5.5, ["8r 8", "8 4 8", "8 8", "8 8r", "4. 8"], twos),
        Skill("dotted8", "Dotted eighths", .dotted, 5, ["8. 16", "8. 16", "16 8."]),
        Skill("syncopes16", "Syncopated sixteenths", .dotted, 6, ["16 8 16", "16 8 8 8 16", "16 8."], twos),
        Skill("rests16", "Sixteenth rests", .dotted, 6, ["16r 16 16 16", "16 16r 16 16", "16 16 16r 16", "8r 16 16", "16r 16 8", "8r 16r 16"]),
        Skill("compound", "Three to a beat", .threes, 3, ["8 8 8", "4 8", "4."], threes),
        Skill("compoundrests", "Three to a beat, with rests", .threes, 4.5, ["8 8r 8", "8r 8 8", "8 4", "4r 8", "8 8 8r"], threes),
        Skill("siciliano", "Three to a beat, dotted", .threes, 5, ["8. 16 8", "8. 16 8", "4 16 16"], threes),
        Skill("compound16", "Three to a beat, sixteenths", .threes, 5.5, ["16 16 16 16 16 16", "8 16 16 8", "16 16 8 8", "8 8 16 16", "4 16 16"], threes),
        Skill("duplets", "Two and four against three eighths", .threes, 7, ["8d 8d", "8d 8d", "8u 8u 8u 8u"], threes),
        Skill("triplets", "Triplets", .groups, 4, ["8t 8t 8t"]),
        Skill("tripletmixed", "Triplets with long notes and rests", .groups, 5.5, ["4t 8t", "8t 4t", "8rt 8t 8t", "8t 8rt 8t", "8t 8t 8rt"]),
        Skill("bigtriplets", "Quarter triplets", .groups, 6.5, ["4t 4t 4t"], twos),
        Skill("sixes", "Six to a beat", .groups, 6, ["16x 16x 16x 16x 16x 16x"]),
        Skill("fives", "Five to a beat", .groups, 7.5, ["16q 16q 16q 16q 16q"]),
        Skill("sevens", "Seven to a beat", .groups, 8.5, ["16s 16s 16s 16s 16s 16s 16s"]),
        Skill("five4", "Five quarters", .metres, 4, ["4", "8 8", "2"], [Metre([3, 2], 4), Metre([2, 3], 4)]),
        Skill("uneven", "Eighths in twos and threes", .metres, 6, ["8 8", "4", "8 8 8", "4 8", "4."], Array(common(8))),
        Skill("changing", "Changing metres", .metres, 7, ["8 8", "4", "8 8 8", "4 8", "4."], [Metre([2], 4), Metre([3], 4), Metre([4], 4), Metre([3], 8), Metre([3, 3], 8), Metre([2, 3], 8), Metre([2, 2, 3], 8)]),
        Skill("slower", "Ritardando", .tempo, 4, ["8 8", "8 8", "4"]),
        Skill("faster", "Accelerando", .tempo, 4.5, ["8 8", "8 8", "4"]),
        Skill("atempo", "Ritardando, then in tempo", .tempo, 5, ["8 8", "8 8", "4"]),
        Skill("waves", "Accelerando, then ritardando", .tempo, 6, ["8 8", "8 8", "4"]),
        Skill("alone", "Slower and faster on your own", .tempo, 7, ["8 8", "8 8", "4"]),
        Skill("tresillo", "Tresillo, 3+3+2", .patterns, 4.5, [], bars: ["4. 4. 4"]),
        Skill("charleston", "Charleston", .patterns, 4.5, [], bars: ["4. 8 2r"]),
        Skill("habanera", "Habanera", .patterns, 5, [], [Metre([2], 4)], bars: ["8. 16 8 8"]),
        Skill("cinquillo", "Cinquillo", .patterns, 6, [], [Metre([2], 4)], bars: ["8 16 8 16 8"]),
        Skill("hemiola", "Hemiola in 3/4", .patterns, 5, [], [Metre([3], 4)], bars: ["2 4~", "4 2"]),
        Skill("hemiola8", "Hemiola in 6/8", .patterns, 5.5, [], [Metre([3, 3], 8)], bars: ["8 8 8 8 8 8", "4 8~ 8 4"]),
        Skill("son32", "Son clave 3-2", .patterns, 5.5, [], bars: ["4. 4. 4", "4r 4 4 4r"]),
        Skill("son23", "Son clave 2-3", .patterns, 5.5, [], bars: ["4r 4 4 4r", "4. 4. 4"]),
        Skill("rumba32", "Rumba clave 3-2", .patterns, 6.5, [], bars: ["4. 8~ 4. 8", "4r 4 4 4r"]),
        Skill("bossa", "Bossa nova clave", .patterns, 6, [], bars: ["4. 4. 4", "4r 4. 4."])
    ].map { skill in
        // Patterns of a bar of four quarters.
        skill.bars.first?.ticks == 1920 ? Skill(skill, metres: [Metre([4], 4)]) : skill
    }
    static let named = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    private init(_ other: Skill, metres: [Metre]) { (id, name, group, level, figures, bars, self.metres) = (other.id, other.name, other.group, other.level, other.figures, other.bars, metres) }

    private static func common(_ unit: Int) -> [Metre] { Metre.common.filter { $0.unit == unit && $0.beats < 10 && Set($0.groups).count > 1 } }

    /// Whether something of it fits into the metre.
    func fits(_ metre: Metre) -> Bool { bars.isEmpty ? figures.contains { figure in metre.plain.parts.contains { $0 <= figure.ticks && (figure.ticks % $0 == 0) && ($0 == 720) == Self.isThree(figure) } } : metres.contains(metre) }

    /// How the tempo changes over so many bars of so many ticks, and the words for it; nothing where it stays.
    func bends(_ bars: Int, of bar: Int, by dice: inout Leap.Dice) -> (bends: [Bend], words: [(tick: Int, name: String, part: Double?)]) {
        guard group == .tempo else { return ([], []) }
        let kind = id == "alone" ? ["slower", "faster", "atempo", "waves"].randomElement(using: &dice)! : id, half = bars / 2
        // Shorter than four beats, or a small change within a bar or two, is not heard.
        let short = max(1, half / 2), long = kind == "waves" || short * bar < 1920 ? half : kind == "atempo" ? short : [half, short].randomElement(using: &dice)!, isLong = long * bar >= 3840
        let slow = (isLong ? [0.5, 0.6, 0.7, 0.8] : [0.5, 0.6, 0.7]).randomElement(using: &dice)!, fast = (isLong ? [1.25, 1.4, 1.6, 1.8] : [1.4, 1.6, 1.8]).randomElement(using: &dice)!
        switch kind {
        case "slower", "faster":
            let first = bar * (bars - long), to = kind == "slower" ? slow : fast
            return ([.init(start: first, end: bars * bar, from: 1, to: to)], [(first, kind == "slower" ? "rit." : "accel.", to)])
        case "atempo":
            let last = bar * half, first = bar * (half - long)
            return ([.init(start: first, end: last, from: 1, to: slow)], [(first, "rit.", slow), (last, "a tempo", nil)])
        default:
            let turn = bar * half
            return ([.init(start: 0, end: turn, from: 1, to: fast), .init(start: turn, end: bars * bar, from: fast, to: 1)], [(0, "accel.", fast), (turn, "rit.", 1)])
        }
    }

    /// What is played, in plain words.
    var about: String {
        ["quarters": "notes of one beat and of two", "eighths": "two notes to a beat", "rests": "silences of a whole beat", "sixteenths": "four notes to a beat", "mixed": "one longer and two short notes in a beat", "thirtyseconds": "up to eight notes to a beat",
         "dotted": "a note of a beat and a half, then a short one", "offbeats": "a rest on the beat, or a note on it and a rest after it", "ties": "a note held into the next beat, which is not struck again", "syncopes": "longer notes that begin between the beats",
         "swing": "long and short in turn instead of two equal notes, as in jazz", "swingoff": "long and short in turn, with notes that begin between the beats", "dotted8": "a long and a very short note in one beat, or the other way round",
         "syncopes16": "longer notes that begin a quarter of a beat after the beat", "rests16": "silences of a quarter of a beat",
         "compound": "as in 6/8: beats of three eighths", "compoundrests": "as in 6/8, with silences in the beat", "siciliano": "as in 6/8: long, short, middle, the rhythm of a siciliano", "compound16": "as in 6/8, with up to six notes to a beat",
         "duplets": "as in 6/8, with two or four equal notes in the time of three", "triplets": "three equal notes to a beat", "tripletmixed": "a beat in three parts, with a note of two parts or a silence", "bigtriplets": "three equal notes over two beats",
         "sixes": "sextuplets: six equal notes in one beat", "fives": "quintuplets: five equal notes in one beat", "sevens": "septuplets: seven equal notes in one beat",
         "five4": "bars of five beats: three and two, or two and three", "uneven": "as in 5/8 or 7/8: short and long beats in one bar", "changing": "each bar can have another metre",
         "slower": "the beat gets slower towards the end", "faster": "the beat gets faster towards the end", "atempo": "the beat gets slower, then goes on as at the beginning", "waves": "the beat gets faster, then slower again",
         "alone": "while the tempo changes, the metronome ticks only on the first beat of each bar",
         "tresillo": "long, long, short: three notes over four beats", "charleston": "a note on the first beat, and one half a beat before the third", "habanera": "long, short and two equal notes: the bass of a tango", "cinquillo": "long, short, long, short, long, in two beats",
         "hemiola": "two bars of three beats played as three times two", "hemiola8": "six eighths, first as two times three, then as three times two",
         "son32": "a rhythm of Cuban music over two bars: three notes, then two", "son23": "a rhythm of Cuban music over two bars: two notes, then three", "rumba32": "as the son clave 3-2, with the third note half a beat later", "bossa": "as the son clave 3-2, with the last note half a beat later"][id]!
    }

    /// The second eighth of each beat comes late.
    var swings: Bool { id.hasPrefix("swing") }

    /// Fills a beat of three eighths.
    static func isThree(_ figure: Figure) -> Bool { figure.ticks % 720 == 0 && figure.ticks % 480 != 0 }
}

/// So many notes of the right hand against so many of the left, over some beats.
struct Ratio: Codable, Hashable {
    var right = 3, left = 2, beats = 1

    var name: String { "\(right) against \(left)" + (beats == 1 ? "" : " over \(beats) beats") }
    var about: String { "\(right) equal notes of the right hand in the time of \(left) of the left" }
    var common: Int { right * left / Self.divisor(right, left) }
    /// How many different moments there are to strike.
    var moments: Int { right + left - Self.divisor(right, left) }
    var level: Double { 2.2 + 0.55 * Double(moments - 1) }
    /// Where the notes fall in equal parts of the time: 3 against 2 is "B·RLR·"; B both, R right, L left.
    var grid: String? {
        guard common <= 24 else { return nil }
        return (0..<common).map { part in
            switch (part % (common / right) == 0, part % (common / left) == 0) { case (true, true): "B"; case (true, false): "R"; case (false, true): "L"; default: "·" }
        }.joined()
    }

    static func divisor(_ a: Int, _ b: Int) -> Int { b == 0 ? a : divisor(b, a % b) }

    /// Ready-made ones; each comes with either hand on top.
    static let ready = [(3, 2), (4, 3), (5, 2), (5, 3), (5, 4), (6, 5), (7, 2), (7, 3), (7, 4), (8, 3), (8, 5), (7, 5), (7, 6), (8, 7), (9, 2), (9, 4), (9, 5), (9, 8)].flatMap { [Ratio(right: $0, left: $1), Ratio(right: $1, left: $0)] }

    var id: String { "\(right)v\(left)" }
    init(right: Int = 3, left: Int = 2, beats: Int = 1) { (self.right, self.left, self.beats) = (right, left, beats) }
    init?(_ id: String) {
        let parts = id.split(separator: "v").compactMap { Int($0) }
        guard parts.count == 2, parts.allSatisfy({ (1...24).contains($0) }) else { return nil }
        self.init(right: parts[0], left: parts[1])
    }
}

/// Rhythm by hand, and what the automatic mode takes.
struct Rhythm: Codable, Equatable {
    enum Kind: String, Codable, CaseIterable { case read = "Read", echo = "Echo", against = "Polyrhythm" }
    enum Hands: String, Codable, CaseIterable {
        case right = "Right", left = "Left", beatLeft = "Right, beat in the left", beatRight = "Left, beat in the right", both = "Both"
        /// The one that plays alone.
        var alone: Int? { self == .right ? 0 : self == .left ? 1 : nil }
    }
    enum On: String, Codable, CaseIterable { case tap = "Any key", one = "One note", five = "Five fingers", scale = "Scales" }

    var kind = Kind.read
    var skills: Set = ["quarters", "eighths"]
    /// None: those that go with the chosen rhythms.
    var metres: Set<Metre> = []
    /// Put together by the user.
    var own: [Metre] = []
    var hands = Hands.right
    /// Of two rhythms against each other: both, or each alone at first.
    var pair = Hands.both
    var on = On.tap
    var bars = 4
    var ratio = Ratio()
    /// Another ratio that takes turns with it.
    var switches = false
    var other = Ratio(right: 4, left: 3)
    var listens = false
    /// One hand alone: the app plays the other one.
    var accompanied = false
    var keys = MusicKey.major.union(MusicKey.minor)
    /// Quarter notes a minute; dotted quarters in 6/8 and the like.
    var tempo = 60

    /// Milliseconds off the beat that are green, and at most so many per cent of the time to the hand's next note.
    var timing = 70
    var share = 35
    /// How long the keys are held counts too; and each stroke is compared with those around it, by the limits of Technique.
    var judgeLength = true
    var judgesEvenness = true
    /// From this key on it is the right hand.
    var split = 60
    /// Per cent of a beat that the first of two swing eighths has.
    var swing = 67

    /// The automatic mode: only what is chosen; before a new one; the tempo at the most; per cent by which it changes, and of the firm ones that come on notes
    /// or with another ratio.
    var chosen = false
    var against: Set<String> = []
    var practice = PracticeRound.free
    var most = 120
    var step = 6
    var varied = 50

    /// The hands of the kind that is chosen.
    var chosenHands: Hands { kind == .against ? pair : hands }

    /// One of those that are chosen by hand, in the record of the speeds by all that its bars depend on.
    struct Work {
        let id: String, skill: Skill?, keys: [Int]
        /// Where it stands on the way to the tempo that is set; nothing when it is put away.
        @MainActor func climb(_ tempo: Int, _ push: Push) -> Climb? { Speeds.shared.climb(id, keys, start: min(push.firstTempo, tempo), upTo: tempo, push) }
    }
    var works: [Work] {
        let own = keys.map(\.rawValue).sorted(), way = "\(on)/\(bars)\(accompanied ? "/with" : "")" + (on == .tap ? "" : "/" + own.map(String.init).joined(separator: "."))
        guard kind != .against else { return [Work(id: "set/\(ratio.id)/\(switches ? other.id : "")/\(pair)/\(way)", skill: nil, keys: on == .tap ? [7] : own)] }
        let metres = metres.map(\.name).sorted().joined(separator: ".")
        return Skill.all.filter { skills.contains($0.id) }.map { Work(id: "set/\($0.id)/\(hands)/\(metres)/\(way)", skill: $0, keys: [0]) }
    }

    /// "eighths:1": 1 one hand, 2 with the beat in the other one, 3 both hands; "3v2:0". The easy ones first.
    var items: [String] {
        let skills = chosen ? Skill.all.filter { self.skills.contains($0.id) } : Skill.all, ratios = chosen ? Ratio.ready.filter { against.contains($0.id) } : Ratio.ready
        var all = skills.flatMap { skill in (skill.bars.isEmpty ? [1, 2, 3] : [1, 2]).map { (skill.level + [0, 0, 0.7, 2.5][$0], "\(skill.id):\($0)") } }
        all += ratios.map { ($0.level, "\($0.id):0") }
        if all.isEmpty { all = [(1, "quarters:1")] }
        return all.enumerated().sorted { ($0.element.0, $0.offset) < ($1.element.0, $1.offset) }.map(\.element.1)
    }

    static func split(_ item: String) -> (skill: Skill?, ratio: Ratio?, way: Int)? {
        let parts = item.split(separator: ":").map(String.init)
        guard parts.count == 2, let way = Int(parts[1]) else { return nil }
        let skill = Skill.named[parts[0]], ratio = Ratio(parts[0])
        return skill == nil && ratio == nil ? nil : (skill, ratio, way)
    }

    static func name(_ item: String) -> String? {
        guard let (skill, ratio, way) = split(item) else { return nil }
        return skill.map { $0.name + ["", "", ", beat in the other hand", ", both hands"][min(3, way)] } ?? ratio?.name
    }

    /// The share of the tempo at which it begins: what has more notes comes slower.
    /// The tempo at which a rhythm is done, against that of plain ones: sixteenths as fast as quarters, more notes in a beat slower.
    static func ease(_ item: String) -> Double { min(1, 1.25 * pace(item)) }
    static func pace(_ item: String) -> Double {
        guard let (skill, ratio, way) = split(item) else { return 1 }
        if let ratio { return min(1, 160 / Double(ratio.moments) / 60) }
        let most = (skill!.figures + skill!.bars).map { Double($0.signs.count) / (Double($0.ticks) / (Skill.isThree($0) ? 720 : 480)) }.max() ?? 1
        return min(1, 3.2 / max(3.2, most)) * (way == 3 ? 0.85 : 1)
    }
}
