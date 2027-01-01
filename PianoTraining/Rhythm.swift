import Foundation

// What Rhythm's exercises are made of, and what a session goes through. How they are written: RhythmWriter.swift.

/// The tempo goes from one part of itself to another, evenly in time, as a runner slows down; after it it is the exercise's own again.
struct Bend: Codable, Hashable {
    let start: Int, end: Int, from: Double, to: Double
    private var change: Double { (to * to - from * from) / Double(end - start) }
    /// What is left of it in a part of the music, counted from where that begins.
    func part(_ ticks: Range<Int>) -> Bend? {
        let first = max(start, ticks.lowerBound), last = min(end, ticks.upperBound)
        func tempo(_ tick: Int) -> Double { (from * from + change * Double(tick - start)).squareRoot() }
        return first < last ? Bend(start: first - ticks.lowerBound, end: last - ticks.lowerBound, from: tempo(first), to: tempo(last)) : nil
    }
    /// How long the ticks from its start on last, in ticks at the tempo itself, and back.
    func time(_ ticks: Double) -> Double { change == 0 ? ticks / from : 2 * ((from * from + change * ticks).squareRoot() - from) / change }
    func ticks(_ time: Double) -> Double { from * time + change * time * time / 4 }
}

// A metre is in Metre.swift, shared by Rhythm and the metronome.

/// A figure as it is written: "8. 16", "4r 8t 8t 8t~". r a rest, ~ tied to the next note; t a triplet's note, q of five in the time of four, x of six, s of
/// seven, d of two in the time of three, u of four in the time of three; > with an accent.
struct Figure: Hashable {
    struct Sign: Hashable { var length: Sheet.Length, isRest = false, isTied = false, isAccented = false }
    let signs: [Sign], ticks: Int

    init(_ text: String) {
        signs = text.split(separator: " ").map { word in
            let kinds: [Character: (Int, Int)] = ["t": (3, 2), "q": (5, 4), "x": (6, 4), "s": (7, 4), "d": (2, 3), "u": (4, 3)]
            let (actual, normal) = word.compactMap { kinds[$0] }.first ?? (1, 1)
            return Sign(length: Sheet.Length(type: Int(word.prefix { $0.isNumber })!, dots: word.contains(".") ? 1 : 0, actual: actual, normal: normal), isRest: word.contains("r"), isTied: word.contains("~"), isAccented: word.contains(">"))
        }
        ticks = Int(signs.reduce(0) { $0 + $1.length.ticks }.rounded())
    }

    /// Whether it can begin at a beat of a bar: it fills beats of its kind, up to the end of the bar at most. What lasts two beats and hides the second one begins on the first or third one, and lies in one group of 5/4.
    func fits(at beat: Int, in metre: Metre) -> Bool {
        let metre = metre.plain, parts = metre.parts, part = parts[beat], count = ticks / part
        guard Skill.isThree(self) == (part == 720), ticks % part == 0, beat + count <= parts.count, parts[beat..<beat + count].allSatisfy({ $0 == part }) else { return false }
        let starts = signs.indices.map { index in Int(signs[..<index].reduce(0) { $0 + $1.length.ticks }.rounded()) }
        func isOpen(_ beat: Int) -> Bool { starts.contains(beat * part) }
        if metre.unit == 4, metre.groups.count > 1 { return metre.groups.indices.map { metre.groups[...$0].reduce(0, +) }.filter { beat < $0 && $0 < beat + count }.allSatisfy { isOpen($0 - beat) } }
        return beat % count == 0 || parts.count % 2 != 0 || (1..<count).allSatisfy(isOpen)
    }
}

extension Rhythm {
    /// How a figure goes through its bars while it is learned, one after the other.
    enum Step: Hashable {
        /// On one beat of each bar, by its number from 0; on two of them; wherever it fits, from the first beat on.
        case beat(Int), two, all
        /// Among other figures; the same bars once more, swung.
        case mixed, swung

        /// The figure has its place in each bar, and the plain beat stands around it.
        var isPlaced: Bool { self != .mixed && self != .swung }
        var name: String {
            switch self { case .beat(let beat): "on beat \(beat + 1)"; case .two: "on two beats"; case .all: "all through the bar"; case .mixed: "mixed with others"; case .swung: "the same bars with swing" }
        }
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
    /// What goes through the bar step by step: its figures without the single note of a beat, each once.
    private(set) var moving: [Figure] = []
    /// The even notes that stand around it there; nothing for one note to a beat.
    private var even: Figure?

    private init(_ id: String, _ name: String, _ group: Group, _ level: Double, _ figures: [String], _ metres: [Metre] = [Metre([4], 4), Metre([3], 4), Metre([2], 4)], bars: [String] = [], moving: [String]? = nil, even: String? = nil) {
        (self.id, self.name, self.group, self.level, self.figures, self.metres, self.bars) = (id, name, group, level, figures.map(Figure.init), metres, bars.map(Figure.init))
        var met: Set = ["4", "4."]
        (self.moving, self.even) = ((moving ?? figures.filter { met.insert($0).inserted }).map(Figure.init), even.map(Figure.init))
    }

    static let twos = [Metre([4], 4), Metre([2], 4)], threes = [Metre([3, 3], 8), Metre([3, 3, 3], 8), Metre([3, 3, 3, 3], 8)]
    static let all: [Skill] = [
        Skill("quarters", "Quarters and halves", .plain, 1, ["4", "4", "2"]),
        Skill("eighths", "Eighths", .plain, 1.5, ["8 8"]),
        Skill("rests", "Rests on the beat", .plain, 2, ["4r", "4r", "4"]),
        Skill("sixteenths", "Sixteenths", .plain, 4, ["16 16 16 16"]),
        Skill("mixed", "Eighths and sixteenths", .plain, 4.5, ["8 16 16", "16 16 8"]),
        Skill("thirtyseconds", "Thirty-seconds", .plain, 7, ["32 32 32 32 32 32 32 32", "16 16 32 32 32 32", "32 32 32 32 16 16", "8 32 32 32 32"]),
        Skill("accents", "Accents in eighths", .plain, 3, ["8> 8", "8 8>"], even: "8 8"),
        Skill("accents16", "Accents in sixteenths", .plain, 5.5, ["16> 16 16 16", "16 16 16> 16", "16 16> 16 16", "16 16 16 16>"], even: "16 16 16 16"),
        Skill("accents32", "Accents in thirty-seconds", .plain, 8, ["32> 32 32 32 32> 32 32 32", "32> 32 32 32> 32 32 32> 32"], even: "32 32 32 32 32 32 32 32"),
        Skill("dotted", "Dotted quarters", .dotted, 3, ["4. 8"], twos + [Metre([3], 4)]),
        Skill("offbeats", "Eighths off the beat", .dotted, 3.5, ["8r 8", "8r 8", "8 8r"]),
        Skill("ties", "Ties over the beat", .dotted, 3.5, ["8 8", "8 8", "4"], moving: ["8 8~ 8 8", "8 8~ 4"]),
        Skill("syncopes", "Syncopated eighths", .dotted, 4, ["8 4 8", "8 4 4 8", "8 4."], twos + [Metre([3], 4)]),
        Skill("swing", "Swing eighths", .dotted, 4.2, ["8 8", "8 8", "4"], twos + [Metre([3], 4)]),
        Skill("swingoff", "Swing eighths off the beat", .dotted, 5.5, ["8r 8", "8 4 8", "8 8", "8 8r", "4. 8"], twos, moving: ["8r 8", "8 4 8", "8 8r", "4. 8"]),
        Skill("dotted8", "Dotted eighths", .dotted, 5, ["8. 16", "8. 16", "16 8."]),
        Skill("syncopes16", "Syncopated sixteenths", .dotted, 6, ["16 8 16", "16 8 16~ 16 8 16", "16 8."], twos),
        Skill("rests16", "Sixteenth rests", .dotted, 6, ["16r 16 16 16", "16 16r 16 16", "16 16 16r 16", "8r 16 16", "16r 16 8", "8r 16r 16"]),
        Skill("compound", "Three to a beat", .threes, 3, ["8 8 8", "4 8", "4."], threes),
        Skill("compoundrests", "Three to a beat, with rests", .threes, 4.5, ["8 8r 8", "8r 8 8", "8 4", "4r 8", "8 8 8r"], threes),
        Skill("siciliano", "Three to a beat, dotted", .threes, 5, ["8. 16 8", "8. 16 8", "4 16 16"], threes),
        Skill("compound16", "Three to a beat, sixteenths", .threes, 5.5, ["16 16 16 16 16 16", "8 16 16 8", "16 16 8 8", "8 8 16 16", "4 16 16"], threes),
        Skill("compoundaccents", "Three to a beat, with accents", .threes, 4.5, ["8> 8 8", "8 8 8>", "8 8> 8"], threes, even: "8 8 8"),
        Skill("duplets", "Two and four against three eighths", .threes, 7, ["8d 8d", "8d 8d", "8u 8u 8u 8u"], threes),
        Skill("triplets", "Triplets", .groups, 4, ["8t 8t 8t"]),
        Skill("tripletmixed", "Triplets with long notes and rests", .groups, 5.5, ["4t 8t", "8t 4t", "8rt 8t 8t", "8t 8rt 8t", "8t 8t 8rt"]),
        Skill("bigtriplets", "Quarter triplets", .groups, 6.5, ["4t 4t 4t"], twos),
        Skill("sixes", "Six to a beat", .groups, 6, ["16x 16x 16x 16x 16x 16x"]),
        Skill("fives", "Five to a beat", .groups, 7.5, ["16q 16q 16q 16q 16q"]),
        Skill("sevens", "Seven to a beat", .groups, 8.5, ["16s 16s 16s 16s 16s 16s 16s"]),
        Skill("accents3", "Accents in triplets", .groups, 5.5, ["8t> 8t 8t", "8t 8t 8t>", "8t 8t> 8t"], even: "8t 8t 8t"),
        Skill("accents6", "Accents in sixes", .groups, 7, ["16x> 16x 16x 16x> 16x 16x", "16x> 16x 16x> 16x 16x> 16x"], even: "16x 16x 16x 16x 16x 16x"),
        Skill("accents5", "Accents in fives", .groups, 8.5, ["16q> 16q 16q 16q> 16q", "16q> 16q 16q> 16q 16q"], even: "16q 16q 16q 16q 16q"),
        Skill("accents7", "Accents in sevens", .groups, 9.5, ["16s> 16s 16s 16s> 16s 16s> 16s", "16s> 16s 16s> 16s 16s> 16s 16s"], even: "16s 16s 16s 16s 16s 16s 16s"),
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

    private init(_ other: Skill, metres: [Metre]) { (id, name, group, level, figures, bars, moving, even, self.metres) = (other.id, other.name, other.group, other.level, other.figures, other.bars, other.moving, other.even, metres) }

    private static func common(_ unit: Int) -> [Metre] { Metre.common.filter { $0.unit == unit && $0.beats < 10 && Set($0.groups).count > 1 } }

    /// Whether something of it fits into the metre.
    func fits(_ metre: Metre) -> Bool { bars.isEmpty ? figures.contains { figure in metre.plain.parts.contains { $0 <= figure.ticks && (figure.ticks % $0 == 0) && ($0 == 720) == Self.isThree(figure) } } : metres.contains(metre) }

    /// The metre in which it goes from beat to beat: each way of playing it has another one, so that the three together meet them.
    func metre(_ way: Int) -> Metre { metres[max(0, way - 1) % metres.count] }
    /// What stands around it on a beat: even notes where they fill beats of this length, else one note. Two eighths do not fill the long beat of 5/8; with them the bar had no end.
    func plain(_ part: Int) -> Figure { even.flatMap { $0.ticks % part == 0 ? $0 : nil } ?? Figure(part == 720 ? "4." : "4") }

    /// The steps in which it is learned: on each beat where it can begin, on two, wherever it fits, then mixed. Where only two fit into the bar these are all of them, and rests alone make no bar.
    /// None for a pattern of whole bars, a change of the tempo or of the metre: they come as they are from the beginning.
    func steps(in metre: Metre) -> [Rhythm.Step] {
        guard bars.isEmpty, group != .tempo, id != "changing" else { return [] }
        let parts = metre.plain.parts, places = parts.indices.filter { beat in moving.contains { $0.fits(at: beat, in: metre) } }, most = bar(.all, 0, in: metre).filter(\.isOwn).count
        return places.map(Rhythm.Step.beat) + (most > 2 ? [.two] : []) + (most > 1 && moving.contains { $0.signs.contains { !$0.isRest } } ? [.all] : []) + [.mixed] + (isAlsoSwung ? [.swung] : [])
    }
    /// Eighths off the beat, which jazz has straight and swung. Swing eighths themselves have the bars of the plain ones.
    private var isAlsoSwung: Bool { ["accents", "dotted", "offbeats", "ties", "syncopes"].contains(id) }

    /// A bar of a step: its own figures in their places, the plain beat elsewhere. Several of them take turns by the `number` of the bar, and so do two places.
    func bar(_ step: Rhythm.Step, _ number: Int, in metre: Metre) -> [(figure: Figure, isOwn: Bool)] {
        let parts = metre.plain.parts
        func own(_ beat: Int, to end: Int) -> [Figure] { moving.filter { $0.fits(at: beat, in: metre) && beat + $0.ticks / parts[beat] <= end } }
        /// The shortest ones, so that there is room for more.
        func short(_ beat: Int, to end: Int) -> [Figure] { let all = own(beat, to: end), least = all.map(\.ticks).min(); return all.filter { $0.ticks == least } }
        var bar: [(figure: Figure, isOwn: Bool)] = [], places: [Int: [Figure]] = [:]
        switch step {
        case .beat(let beat): places[beat] = own(beat, to: parts.count)
        case .two:
            let pairs = parts.indices.flatMap { first in parts.indices.filter { $0 > first && !short(first, to: $0).isEmpty && !short($0, to: parts.count).isEmpty }.map { (first, $0) } }
            // Those with a beat between them first.
            let sorted = pairs.filter { $0.1 - $0.0 > 1 } + pairs.filter { $0.1 - $0.0 == 1 }
            if let (first, second) = sorted.isEmpty ? nil : sorted[number % sorted.count] { (places[first], places[second]) = (short(first, to: second), short(second, to: parts.count)) }
        default: for beat in parts.indices { places[beat] = short(beat, to: parts.count) }
        }
        var at = 0
        while at < parts.count {
            let all = places[at] ?? [], next = all.isEmpty ? plain(parts[at]) : all[number % all.count]
            bar.append((next, !all.isEmpty))
            at += next.ticks / parts[at]
        }
        return bar
    }

    /// It gets faster by itself, sometimes or always.
    var getsFaster: Bool { ["faster", "waves", "alone"].contains(id) }

    /// How the tempo changes over so many bars of so many ticks, and the words for it; nothing where it stays.
    func bends(_ bars: Int, of bar: Int, _ bending: Bending = Bending(), by dice: inout Leap.Dice) -> (bends: [Bend], words: [(tick: Int, name: String, part: Double?)]) {
        guard group == .tempo else { return ([], []) }
        let kind = id == "alone" ? ["slower", "faster", "atempo", "waves"].randomElement(using: &dice)! : id, half = bars / 2
        // Shorter than four beats, or a small change within a bar or two, is not heard.
        let short = max(1, half / 2), long = kind == "waves" || short * bar < 1920 ? half : kind == "atempo" ? short : [half, short].randomElement(using: &dice)!, isLong = long * bar >= 3840
        let slow = bending.near(isFaster: false, isLong: isLong).randomElement(using: &dice)!, fast = bending.near(isFaster: true, isLong: isLong).randomElement(using: &dice)!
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
        ["quarters": "a quarter note lasts one beat, a half note two; in 2/2 half a beat and one", "eighths": "two equal notes in the time of a quarter", "rests": "silences as long as a quarter note or a half note", "accents": "even eighths, some of them louder", "accents16": "four even notes in the time of a quarter, some of them louder", "accents32": "eight even notes in the time of a quarter, some of them louder", "sixteenths": "four equal notes in the time of a quarter", "mixed": "one longer and two short notes in the time of a quarter", "thirtyseconds": "up to eight notes in the time of a quarter",
         "dotted": "a note as long as three eighths, then one eighth", "offbeats": "a rest on the beat, or a note on it and a rest after it", "ties": "a note held into the next beat, which is not struck again", "syncopes": "longer notes that begin between the beats",
         "swing": "long and short in turn instead of two equal notes, as in jazz", "swingoff": "long and short in turn, with notes that begin between the beats", "dotted8": "a long and a very short note in one beat, or the other way round",
         "syncopes16": "longer notes that begin a quarter of a beat after the beat", "rests16": "silences of a quarter, a half or three quarters of a beat",
         "compound": "as in 6/8: beats of three eighths", "compoundrests": "as in 6/8, with silences in the beat", "compoundaccents": "as in 6/8: three even notes to a beat, some of them louder", "siciliano": "as in 6/8: long, short, middle, the rhythm of a siciliano", "compound16": "as in 6/8, with up to six notes to a beat",
         "duplets": "as in 6/8, with two or four equal notes in the time of three", "triplets": "three equal notes to a beat", "accents3": "three equal notes to a beat, some of them louder", "accents6": "six equal notes to a beat, with accents in twos or threes", "accents5": "five equal notes to a beat, some of them louder", "accents7": "seven equal notes to a beat, some of them louder", "tripletmixed": "a beat in three parts, with a note of two parts or a silence", "bigtriplets": "three equal notes over two beats",
         "sixes": "sextuplets: six equal notes in one beat", "fives": "quintuplets: five equal notes in one beat", "sevens": "septuplets: seven equal notes in one beat",
         "five4": "bars of five beats: three and two, or two and three", "uneven": "as in 5/8 or 7/8: short and long beats in one bar", "changing": "each bar can have another metre; an eighth lasts as long in all of them",
         "slower": "the beat gets slower towards the end", "faster": "the beat gets faster towards the end", "atempo": "the beat gets slower, then goes on as at the beginning", "waves": "the beat gets faster, then slower again",
         "alone": "while the tempo changes, the metronome ticks only on the first beat of each bar",
         "tresillo": "long, long, short: three notes over four beats", "charleston": "a note on the first beat, and one half a beat before the third", "habanera": "long, short and two equal notes: the bass of a tango", "cinquillo": "long, short, long, short, long, in two beats",
         "hemiola": "two bars of three beats played as three times two", "hemiola8": "six eighths, first as two times three, then as three times two",
         "son32": "a rhythm of Cuban music over two bars: three notes, then two", "son23": "a rhythm of Cuban music over two bars: two notes, then three", "rumba32": "as the son clave 3-2, with the third note half a beat later", "bossa": "as the son clave, 3-2 or 2-3, with the last note of the bar of two half a beat later"][id]!
    }

    /// The second eighth of each beat comes late.
    var swings: Bool { id.hasPrefix("swing") }

    /// Fills a beat of three eighths.
    static func isThree(_ figure: Figure) -> Bool { figure.ticks % 720 == 0 && figure.ticks % 480 != 0 }
}

/// How far a ritardando and an accelerando go, per cent of the tempo: within a bar, and over two bars or more.
struct Bending: Codable, Equatable {
    var slowShort = 70, slowLong = 60, fastShort = 140, fastLong = 160

    /// In real pieces, whose words give only the direction.
    func end(isFaster: Bool, isLong: Bool) -> Double { Double(isFaster ? isLong ? fastLong : fastShort : isLong ? slowLong : slowShort) / 100 }

    /// On notes that the app makes it is another number each time: that one, and some beside it; within a bar only further ones, as less is hardly heard there.
    func near(isFaster: Bool, isLong: Bool) -> [Double] {
        let most = end(isFaster: isFaster, isLong: isLong) - 1, shares: [Double]
        switch (isLong, isFaster) {
        case (true, true): shares = [5.0 / 12, 2.0 / 3, 1, 4.0 / 3]
        case (true, false): shares = [1.25, 1, 0.75, 0.5]
        case (false, true): shares = [1, 1.5, 2]
        case (false, false): shares = [5.0 / 3, 4.0 / 3, 1]
        }
        return shares.map { max(0.3, min(2, (100 * (1 + most * $0)).rounded() / 100)) }
    }
    /// So many times as fast as at its beginning the beat can get on such notes.
    var fastest: Double { [true, false].flatMap { near(isFaster: true, isLong: $0) }.max()! }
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
    enum On: String, Codable, CaseIterable { case tap = "Any key", one = "One note", five = "Five fingers", broken = "Broken chords", scale = "Scales", pieces = "In real pieces" }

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
    /// How hard the real pieces are, 1 to 10; 0: as hard as the automatic mode has come.
    var level = 0
    var bars = 4
    var ratio = Ratio()
    /// Another ratio that takes turns with it.
    var switches = false
    var other = Ratio(right: 4, left: 3)
    /// One hand alone: the app plays the other one.
    var accompanied = false
    var keys = MusicKey.major.union(MusicKey.minor)
    /// Quarter notes a minute; dotted quarters in 6/8 and the like.
    var tempo = 60

    /// Milliseconds off the beat that are green, and at most so many per cent of the time to the hand's next note.
    var timing = 70
    var share = 35
    /// Each stroke is compared with those around it, by the limits of Technique.
    var judgesEvenness = true
    /// From this key on it is the right hand.
    var split = 60
    /// Per cent of a beat that the first of two swing eighths has.
    var swing = 67

    var bending = Bending()

    /// The automatic mode: only what is chosen; before a new one; the tempo at the most; per cent by which it changes, and of the firm ones that come on notes
    /// or with another ratio.
    var chosen = false
    var against: Set<String> = []
    var practice = PracticeRound.free
    var most = 120
    var step = 6
    var varied = 50
    /// The app goes no slower by itself, in beats a minute; 0: no limit of its own.
    var slowest = 60

    /// The hands of the kind that is chosen.
    var chosenHands: Hands { kind == .against ? pair : hands }

    /// One of those that are chosen by hand, in the record of the speeds by all that its bars depend on. Real pieces are none: another one comes each time.
    struct Work {
        let id: String, skill: Skill?, keys: [Int]
        /// Where it stands on the way to the tempo that is set; nothing when it is put away. `anyway`: it comes all the same, without those that were played so already.
        @MainActor func climb(_ tempo: Int, least: Int = 0, anyway: Set<String>? = nil, reads: Bool = true, _ push: Push) -> Climb? {
            let start = min(push.firstTempo, tempo)
            return Speeds.shared.climb(id, keys, start: start, upTo: tempo, least: least, reads: reads, push) ?? anyway.flatMap { Speeds.shared.climb(anyway: id, keys, start: start, most: tempo, limit: tempo, least: least, had: $0, push) }
        }
    }
    var works: [Work] {
        guard on != .pieces else { return [] }
        let own = keys.map(\.rawValue).sorted(), way = "\(on)/\(bars)\(accompanied ? "/with" : "")" + (on == .tap ? "" : "/" + own.map(String.init).joined(separator: "."))
        guard kind != .against else { return [Work(id: "set/\(ratio.id)/\(switches ? other.id : "")/\(pair)/\(way)", skill: nil, keys: on == .tap ? [7] : own)] }
        let metres = metres.map(\.name).sorted().joined(separator: ".")
        return Skill.all.filter { skills.contains($0.id) }.map { Work(id: "set/\($0.id)/\(hands)/\(metres)/\(way)", skill: $0, keys: [0]) }
    }

    /// "eighths:1": 1 one hand, 2 with the beat in the other one, 5 the same on simple notes, 4 in real pieces, or 3 both hands where there are no pieces for it; "3v2:0" on any key, 1 on
    /// simple notes, 4 in real pieces. What music has most often comes first; what is not counted, the easy ones first, at last.
    var items: [String] {
        let skills = chosen ? Skill.all.filter { self.skills.contains($0.id) } : Skill.all, ratios = chosen ? Ratio.ready.filter { against.contains($0.id) } : Ratio.ready
        func isReal(_ id: String) -> Bool { RhythmBook.things.contains(id) }
        var all = skills.map { skill in (id: skill.id, level: skill.level, ways: [1, 2, Self.notes] + (isReal(skill.id) ? [Self.piece] : skill.bars.isEmpty ? [3] : [])) }
        all += ratios.map { ($0.id, $0.level, [0, 1] + (isReal($0.id) ? [Self.piece] : [])) }
        if all.isEmpty { all = [("quarters", 1, [1])] }
        return all.enumerated().sorted { (-(Self.uses[$0.element.id] ?? 0), $0.element.level, $0.offset) < (-(Self.uses[$1.element.id] ?? 0), $1.element.level, $1.offset) }
            .flatMap { own in own.element.ways.map { "\(own.element.id):\($0)" } }
    }

    static func split(_ item: String) -> (skill: Skill?, ratio: Ratio?, way: Int)? {
        let parts = item.split(separator: ":").map(String.init)
        guard parts.count == 2, let way = Int(parts[1]) else { return nil }
        let skill = Skill.named[parts[0]], ratio = Ratio(parts[0])
        return skill == nil && ratio == nil ? nil : (skill, ratio, way)
    }

    /// The steps in which an item is learned: a rhythm on any key. None of two rhythms against each other, on simple notes and in real pieces.
    static func steps(_ item: String) -> [Rhythm.Step] { split(item).flatMap { own in (1...3).contains(own.way) ? own.skill.map { $0.steps(in: $0.metre(own.way)) } : nil } ?? [] }
    /// How far its way to play is on the way from the written rhythm alone to real pieces.
    static func step(_ item: String) -> Int {
        guard let (_, ratio, way) = split(item) else { return 0 }
        return way == piece ? 9 : ratio == nil ? way : way == 0 ? 1 : notes
    }

    static func name(_ item: String) -> String? {
        guard let (skill, ratio, way) = split(item) else { return nil }
        return (skill?.name ?? ratio!.name) + (way == piece ? ", in real pieces" : ratio != nil ? ["", ", on simple notes"][min(1, way)] : ["", "", ", beat in the other hand", ", both hands", "", ", on simple notes"][min(5, way)])
    }

    /// The share of the tempo at which it begins: what has more notes comes slower.
    /// The tempo at which a rhythm is done, against that of plain ones: sixteenths as fast as quarters, more notes in a beat slower.
    static func ease(_ item: String) -> Double { min(1, 1.25 * pace(item)) }
    static func pace(_ item: String) -> Double {
        guard let (skill, ratio, way) = split(item) else { return 1 }
        // An extract with many notes in a beat comes slower by itself.
        if way == piece { return 0.7 }
        if let ratio { return min(1, 160 / Double(ratio.moments) / 60) }
        let most = (skill!.figures + skill!.bars).map { Double($0.signs.count) / (Double($0.ticks) / (Skill.isThree($0) ? 720 : 480)) }.max() ?? 1
        return min(1, 3.2 / max(3.2, most)) * (way == 3 || way == notes ? 0.85 : 1)
    }
}
