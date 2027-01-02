import Foundation
import Testing

/// Fingers and intervals of Scales and exercises, and the first steps, held against books. Every expected value is written out from the source named beside it, never from the app's own code.
@MainActor struct TaughtTechniqueTests {
    init() { begin() }

    private static func name(_ tone: Drill.Tone) -> String { tone.letter + String(repeating: tone.alter < 0 ? "♭" : "♯", count: abs(tone.alter)) }
    /// What a hand plays one after the other, and its fingers.
    private func played(_ drill: Drill, _ key: MusicKey, _ staff: Int) -> (tones: [Drill.Tone], fingers: [Int]) {
        let line = drill.hands(in: key)[staff]
        return (line.map { $0[0] }, drill.fingers(staff, line).map { $0[0] })
    }

    // MARK: Hanon

    /// "The Virtuoso Pianist", Schirmer 1900. Each line: the keys of a group upward, counted from its lowest, the right hand's fingers and the left hand's, and the same downward. A dot stands
    /// where the print has no finger. Numbers 1 to 20 as digitalgreenhouse.com.au and mutopiaproject.org (HanonCL) engrave them, in which all digits are the same; 21 to 30 from the
    /// first of them and from a scan of the print, which are the same as well.
    nonisolated private static let hanon = [
        "13456543 12345... 54321...  64321234 54321... 12345...",
        "13654543 12543432 53123234  63123234 52123234 13543432",
        "13654345 12543234 53123432  63123432 52123432 13543234",
        "12136543 12125... 54531...  65631234 54521... 12135...",
        "16564534 15453423 51213243  12132435 12132435 54534231",
        "16564636 15453525 51213141  61213141 51213141 15453525",
        "13243543 13243543 53423134  53423123 53423134 13243543",
        "13564534 12453423 54213243  64213243 54213243 12453423",
        "13435465 12324354 54342312  64342312 54342312 12324354",
        "16543434 15432323 51234343  61234343 51...... 15......",
        "13656545 12545434 53121232  63121232 52121232 13545434",
        "61321231 51321... 15345...  16456546 15345435 51321231",
        "31425345 31425345 35241321  35243123 35243134 31423532",
        "12434354 12434354 54232313  54232312 54232313 12434354",
        "13243546 12132435 53423121  64534231 53423121 12132435",
        "13236545 13235434 53431232  63431232 52321232 13235434",
        "13657656 12435434 54231232  74231231 53231231 12435435",
        "12435423 12435423 54231243  54231243 54231243 12435423",
        "16456435 15345324 51321342  61321342 51321342 15345324",
        "13686564 12454342 54212324  86313231 54213231 12453435",
        "1232134565456543 1232123454345... 5434543212321...  6545643212321234 543454321....... 123212345.......",
        "1323134564546543 1323123453..5... 5343543213231234  6454643213231234 5343543213..1234 1323123453..5432",
        "1232123216543454 12321...15432343 54345...51234323  6545654561234323 54345...51234323 12321...15432343",
        "3231323132316453 32313...3...5342 34353...3...1324  4656465646561324 3545........1324 3121........5342",
        "1231234234543543 12312...3...3543 54354...3...3134  5435432432132123 5435...4...32134 1231...2...34543",
        "3453234212316565 3453234212315454 3213432454351212  5345423431232121 534542..31..2132 1321243235..4534",
        "3423134565656543 3423123454..5432 3243543212..1234  6564543212121234 545354321....... 121312345.......",
        "1323132316564534 13231...15453423 53435...51213243  6454645461213243 53435...51213243 13231...15453423",
        "1213232434354545 121323243.3.4534 545343423.3.2132  5453434232312323 5...4...3..134.. 1...2...3..543..",
        "1212121365656564 12....1254....53 54....5312....13  6565656412121213 54....5312....13 12....1254....53",
    ]
    /// In C major as it is printed, and in A♭ minor, whose keys are mostly black: the fingers are the exercise.
    @Test(arguments: 1...30, [("major", 7), ("harmonic", 15)]) func hanonHasItsPrintedFingers(_ number: Int, _ scale: (String, Int)) throws {
        let rows = Self.hanon[number - 1].split(separator: " ").map { $0.map { $0.wholeNumberValue ?? 0 } }, size = rows[0].count
        let drill = try #require(Drill("\(scale.0):h\(number)")), key = MusicKey(rawValue: scale.1)
        for staff in 0...1 {
            let (tones, fingers) = played(drill, key, staff), half = (tones.count - 1) / 2
            #expect(fingers.count == tones.count && fingers.allSatisfy((1...5).contains))
            for (way, first) in [(0, 0), (3, half)] {
                for group in stride(from: first, to: first + half, by: size) {
                    let own = tones[group..<group + size].map(\.step), low = try #require(own.min()), printed = rows[way + 1 + staff], given = Array(fingers[group..<group + size])
                    #expect(own.map { $0 - low + 1 } == rows[way], "the keys")
                    #expect(zip(given, printed).allSatisfy { $1 == 0 || $0 == $1 }, "\(staff == 0 ? "right" : "left") hand, \(way == 0 ? "up" : "down"): \(given), printed \(printed)")
                    // Without a number the hand stays where it is: the next key has the next finger.
                    for place in 1..<size where printed[place] == 0 { #expect(given[place] - given[place - 1] == (own[place] - own[place - 1]) * (staff == 0 ? 1 : -1), "place \(place + 1) of \(given)") }
                }
            }
        }
    }
    /// The hands are mirror images of each other: in contrary motion the left one does with each finger what the right one does.
    @Test(arguments: ["major:h1", "major:h2", "major:h15", "major:p1235", "major:orders", "M:broken"]) func contraryMotionHasTheSameFingersInBothHands(_ group: String) throws {
        var drill = try #require(Drill(group)); drill.motion = .contrary
        let key = MusicKey(rawValue: 7), right = played(drill, key, 0), left = played(drill, key, 1)
        #expect(left.tones[1].key < left.tones[0].key && right.tones[1].key > right.tones[0].key)
        #expect(left.fingers.first == 1 && left.fingers.last == 1)
        if group != "M:broken" { #expect(left.fingers == right.fingers) }
    }
    /// In the print the first finger and the fifth are a sixth apart, on the notes of a chord they would be a tenth and more.
    @Test func hanonOnAChordHasNoFingers() throws { #expect(try #require(Drill("M:h1")).hasNumbers(.all) == false && #require(Drill("major:h4")).hasNumbers(.turns)) }

    // MARK: Arpeggios

    /// vitapiano.com, "Piano Arpeggios", the page of each key: the notes that lie under the right hand and those under the left one with their fingers, in the first inversion and in the second.
    nonisolated private static let inversions = [
        ("A♭ major", "C E♭ A♭ 124, E♭ A♭ C 421", "C E♭ A♭ 124, E♭ A♭ C 421"), ("A major", "E A C♯ 124, C♯ E A 321", "E A C♯ 124, A C♯ E 321"), ("A minor", "C E A 124, E A C 421", "E A C 124, A C E 321"),
        ("B♭ major", "D F B♭ 124, F B♭ D 421", "F B♭ D 124, B♭ D F 321"), ("B♭ minor", "F B♭ D♭ 123, B♭ D♭ F 321", "F B♭ D♭ 123, B♭ D♭ F 321"), ("B major", "B D♯ F♯ 123, D♯ F♯ B 321", "B D♯ F♯ 123, D♯ F♯ B 321"),
        ("B minor", "D F♯ B 124, F♯ B D 421", "B D F♯ 123, F♯ B D 421"), ("C major", "E G C 124, G C E 421", "G C E 124, C E G 321"), ("C minor", "G C E♭ 123, E♭ G C 421", "G C E♭ 123, C E♭ G 321"),
        ("C♯ minor", "E G♯ C♯ 124, G♯ C♯ E 421", "E G♯ C♯ 124, G♯ C♯ E 421"), ("D♭ major", "F A♭ D♭ 124, A♭ D♭ F 421", "F A♭ D♭ 124, A♭ D♭ F 421"), ("D major", "A D F♯ 124, F♯ A D 321", "A D F♯ 124, D F♯ A 321"),
        ("D minor", "F A D 124, A D F 421", "A D F 124, D F A 321"), ("E♭ major", "G B♭ E♭ 124, B♭ E♭ G 421", "G B♭ E♭ 124, B♭ E♭ G 421"), ("E♭ minor", "G♭ B♭ E♭ 124, B♭ E♭ G♭ 421", "B♭ E♭ G♭ 123, E♭ G♭ B♭ 321"),
        ("E major", "B E G♯ 124, G♯ B E 321", "B E G♯ 124, E G♯ B 321"), ("E minor", "G B E 124, B E G 421", "B E G 124, E G B 321"), ("F major", "A C F 124, C F A 421", "C F A 124, F A C 321"),
        ("F minor", "C F A♭ 123, A♭ C F 421", "C F A♭ 123, F A♭ C 321"), ("F♯ minor", "A C♯ F♯ 124, C♯ F♯ A 421", "A C♯ F♯ 124, C♯ F♯ A 421"), ("G♭ major", "B♭ D♭ G♭ 124, D♭ G♭ B♭ 421", "D♭ G♭ B♭ 124, G♭ B♭ D♭ 321"),
        ("G major", "B D G 124, D G B 421", "D G B 124, G B D 321"), ("G minor", "D G B♭ 123, B♭ D G 421", "D G B♭ 123, G B♭ D 321"), ("G♯ minor", "B D♯ G♯ 124, D♯ G♯ B 421", "B D♯ G♯ 124, D♯ G♯ B 421"),
    ]
    /// "The 5th fingers are the bookends, at the bottom for the left hand and at the top for the right", where the thumb would be; else the hand turns on the finger that the note has anyway.
    @Test(arguments: inversions, 1...4) func arpeggioFromTheThirdAndTheFifth(_ chord: (key: String, first: String, second: String), _ octaves: Int) throws {
        var drill = try #require(Drill(chord.key.hasSuffix("minor") ? "m:run" : "M:run"))
        drill.octaves = octaves
        let key = try #require(drill.keys.first { Drill.name(of: Drill.tonic($0.sharps, drill.source)) == chord.key.split(separator: " ")[0] })
        for (start, row) in [(1, chord.first), (2, chord.second)] { for (staff, text) in row.components(separatedBy: ", ").enumerated() {
            drill.start = start
            let words = text.components(separatedBy: " "), under = Dictionary(uniqueKeysWithValues: zip(words, words[3].compactMap(\.wholeNumberValue)))
            let (tones, fingers) = played(drill, key, staff), edge = try #require(staff == 0 ? tones.map(\.key).max() : tones.map(\.key).min())
            let asked = try tones.map { tone in let finger = try #require(under[Self.name(tone)]); return finger == 1 && tone.key == edge ? 5 : finger }
            #expect(fingers == asked, "from note \(start + 1), \(staff == 0 ? "right" : "left") hand: \(tones.map(Self.name)) \(fingers), in the book \(asked)")
        } }
    }
    /// No book was found that has fingers for these: then the page has none, and does not speak of any.
    @Test(arguments: ["7", "maj7", "dim7", "6", "dim", "aug", "9"]) func otherArpeggiosHaveNumbersFromTheRootAlone(_ chord: String) throws {
        var drill = try #require(Drill("\(chord):run"))
        #expect(drill.hasNumbers(.all))
        drill.start = 1
        #expect(!drill.hasNumbers(.all))
    }

    // MARK: Octaves

    /// Hanon, number 53: "In all scales in Octaves, the black keys are to be taken with the 4th finger of either hand"; number 56: the "little finger on the white ones".
    @Test(arguments: [("harmonic", "F♯", "F♯4 G♯4 A5 B5 C♯4 D5 E♯5 F♯4"), ("major", "C♭", "C♭5 D♭4 E♭4 F♭5 G♭4 A♭4 B♭4 C♭5"), ("major", "C♯", "C♯4 D♯4 E♯5 F♯4 G♯4 A♯4 B♯5 C♯4"), ("major", "D", "D5 E5 F♯4 G5 A5 B5 C♯4 D5"),
                      ("harmonic", "G♯", "G♯4 A♯4 B5 C♯4 D♯4 E5 F𝄪5 G♯4")])
    func fourthFingerOnBlackKeysInOctaves(_ scale: String, _ tonic: String, _ asked: String) throws {
        for form in ["octaves", "brokenOctaves"] {
            var drill = try #require(Drill("\(scale):\(form)")); drill.octaves = 1
            let key = try #require(drill.keys.first { Drill.name(of: Drill.tonic($0.sharps, drill.source)) == tonic })
            for staff in 0...1 {
                let line = drill.hands(in: key)[staff], outer = drill.fingers(staff, line).flatMap { $0 }.filter { $0 != 1 }, tones = form == "octaves" ? line.map { $0[0] } : stride(from: 0, to: line.count, by: 2).map { line[$0][0] }
                #expect(zip(tones, outer).prefix(8).map { Self.name($0).replacingOccurrences(of: "♯♯", with: "𝄪") + "\($1)" }.joined(separator: " ") == asked, "\(form), \(staff == 0 ? "right" : "left") hand")
            }
        }
    }

    // MARK: Fingers that the app looks for itself

    /// For notes that come one moment after the other, each `length` ticks long, 480 of them in two thirds of a second. `size`: of the hand. `isPlain`: by its rules alone, without the network.
    private func found(_ moments: [[Int]], _ isLeft: Bool, _ length: Int = 480, size: Double = 1, isPlain: Bool = false) -> [[Int]] {
        var notes: [(id: Int, key: Int, start: Int, end: Int, isLeft: Bool, voice: Int)] = []
        let all = moments.enumerated().map { place, keys in keys.map { key in notes.append((notes.count, key, length * place, length * (place + 1), isLeft, 1)); return notes.count - 1 } }
        let strikes = Fingers.strikes(notes, seconds: 1 / 720, bar: 4 * Piece.quarter), own = isPlain ? Fingers.solve(strikes, .init(size: size), nil) : Fingers.solve(strikes, .init(size: size))
        return all.map { $0.map { own[$0] ?? 0 } }
    }

    /// C major up and down again, as Hanon's number 39 has it: the thumb goes under the third finger and the fourth in turns.
    @Test(arguments: [(2, false, "12312341231234543213214321321"), (2, true, "54321321432132123123412312345"), (3, false, "1231234123123412312345432132143213214321321"), (3, true, "5432132143213214321321231234123123412312345")])
    func aScaleOverOctaves(_ octaves: Int, _ isLeft: Bool, _ fingers: String) {
        let up = (0...7 * octaves).map { [0, 2, 4, 5, 7, 9, 11][$0 % 7] + 12 * ($0 / 7) + (isLeft ? 36 : 60) }, all = up + up.reversed().dropFirst()
        #expect(found(all.map { [$0] }, isLeft, 240).map { "\($0[0])" }.joined() == fingers)
    }

    /// A major chord with its octave, lowest note first: 1 2 3 5 in the right hand on every root, and 5 3 2 1 in the left where the third is a black key (vitapiano.com, the same pages), for small hands and large ones.
    @Test(arguments: 0..<12, [0.85, 1, 1.2]) func aChordWithItsOctave(_ root: Int, _ size: Double) {
        let chord = [0, 4, 7, 12].map { $0 + root }
        #expect(found([chord.map { $0 + 60 }], false, size: size) == [[1, 2, 3, 5]])
        if [2, 4, 6, 9, 11].contains(root) { #expect(found([chord.map { $0 + 48 }], true, size: size) == [[5, 3, 2, 1]]) }
    }

    /// Octaves one after the other, quickly and by half steps: the fourth finger on the black keys and the fifth on the white ones in either hand, as Hanon has it.
    @Test(arguments: [false, true]) func octavesByHalfSteps(_ isLeft: Bool) {
        // Up from C in the right hand, and as in a mirror down from E in the left.
        let keys = (0...12).map { isLeft ? 40 - $0 : 72 + $0 }, outer = found(keys.map { isLeft ? [$0, $0 + 12] : [$0 - 12, $0] }, isLeft, 240, isPlain: true).map { isLeft ? $0[0] : $0[1] }
        #expect(outer == keys.map { [1, 3, 6, 8, 10].contains($0 % 12) ? 4 : 5 })
    }

    // MARK: Hands apart

    /// Open Music Theory, "Intervals": a third goes over three letters and has 3 or 4 half steps; a tenth is a third and an octave, and turned round it is a sixth.
    @Test(arguments: Material.all.filter { !$0.isChord && $0.group != .changes }.map(\.id), [Drill.Motion.third, .sixth]) func handsGoATenthOrASixthApartWhereThereIsOne(_ material: String, _ motion: Drill.Motion) throws {
        var drill = try #require(Drill("\(material):run"))
        // Their neighbours but one are now a third, now a fourth apart, or a whole step.
        let without: Set = ["majorPentatonic", "minorPentatonic", "minor6Pentatonic", "hirajoshi", "kumoi", "minorBlues", "majorBlues", "bebop", "sixthDiminished", "minorSixthDiminished"]
        #expect(drill.goes(motion) == !without.contains(material))
        #expect(Drill.variations(drill.group).contains(motion == .third ? "tenths" : "sixths") == !without.contains(material))
        // Chosen by hand, such a scale goes an octave apart.
        var own = Technique(); own.materials = [material]; own.drill.motion = motion
        #expect(own.list.allSatisfy { $0.drill.motion == (without.contains(material) ? .octave : motion) } && !own.list.isEmpty)
        guard drill.goes(motion) else { return }
        drill.motion = motion
        for key in drill.keys {
            let hands = drill.hands(in: key).map { $0.map { $0[0] } }
            for (right, left) in zip(hands[0], hands[1]) {
                let (low, high) = motion == .third ? (left, right) : (right, left), half = ((high.key - low.key) % 12 + 12) % 12
                #expect(half == 3 || half == 4, "\(key.name): \(Self.name(left)) and \(Self.name(right))")
                if drill.source.steps.count == 7 { #expect(((high.step - low.step) % 7 + 7) % 7 == 2, "\(key.name): \(Self.name(left)) and \(Self.name(right))") }
            }
        }
    }
    /// Hanon, number 40, chromatic scales "At a minor third": E♭ over C; "At a major sixth": C over E♭. Written as those intervals, each note of the other hand follows by half steps.
    @Test(arguments: [(Drill.Motion.third, "E♭ E F F♯ G A♭ A B♭ B C C♯ D E♭", "C C♯ D D♯ E F F♯ G G♯ A A♯ B C"), (.sixth, "C C♯ D D♯ E F F♯ G G♯ A A♯ B C", "E♭ E F F♯ G A♭ A B♭ B C C♯ D E♭")])
    func chromaticScalesInTenthsAndSixths(_ motion: Drill.Motion, _ right: String, _ left: String) throws {
        var drill = try #require(Drill("chromatic:run")); (drill.motion, drill.octaves) = (motion, 1)
        #expect(drill.hands(in: MusicKey(rawValue: 7)).map { $0.prefix(13).map { Self.name($0[0]) }.joined(separator: " ") } == [right, left])
    }
    /// C E, then E G, G C: an arpeggio begins with a tenth, and its page says no more. The neighbours C D of a ninth chord are none.
    @Test func arpeggiosBeginATenthApart() throws {
        var drill = try #require(Drill("M:run")); drill.motion = .third
        let first = drill.hands(in: MusicKey(rawValue: 7)).map { Self.name($0[0][0]) }
        #expect(first == ["E", "C"] && drill.details.contains("beginning a tenth apart"))
        #expect(try #require(Drill("7:run")).goes(.sixth) && !#require(Drill("9:run")).goes(.third))
    }
    /// "Broken thirds" on five notes, C E, D G, E A, are a third and two fourths.
    @Test(arguments: [("major:p13", "Major, Broken thirds"), ("dorian:p14", "Dorian, Broken fourths"), ("majorPentatonic:p13", "Major pentatonic, 1 3"), ("M:p16", "Major triad, 1 6"), ("M:h7", "Major triad, Hanon 7")])
    func brokenThirdsAreNamedWhereTheyAreThirds(_ group: String, _ name: String) throws { #expect(try #require(Drill(group)).name == name) }
    /// Open Music Theory, "Seventh Chords": C E G B is the seventh chord on C, C E G the triad.
    @Test(arguments: [("major", "left hand holds the seventh chord on the first note", "C E G B"), ("majorPentatonic", "left hand holds the chord on the first note", "C E G"), ("M", "left hand holds the chord", "C E G")])
    func theChordThatIsHeldIsNamed(_ material: String, _ said: String, _ notes: String) throws {
        var drill = try #require(Drill("\(material):run")); drill.motion = .chord
        #expect(drill.details.contains(said) && drill.hands(in: MusicKey(rawValue: 7))[1][0].map(Self.name).joined(separator: " ") == notes)
    }

    // MARK: What the page says

    /// The app hears keys, not fingers: where numbers stand, the page calls them an offer; where none stands, it speaks of none.
    @Test(arguments: [(#""materials":["major"]"#, true), (#""materials":["major"],"fingers":"None""#, false), (#""materials":["major"],"forms":["Thirds"]"#, false), (#""materials":["major"],"forms":["Finger patterns"],"patterns":["h4"]"#, true),
                      (#""materials":["M"],"drill":{"start":1}"#, true), (#""materials":["7"],"drill":{"start":1}"#, false), (#""materials":["major"],"page":"The chord symbol or name""#, false)])
    func thePageSpeaksOfFingersWhereTheyStand(_ technique: String, _ isThere: Bool) throws {
        let own = try Sitting(.technique, by: technique), guide = try #require(own.reader.guide), text = try #require(guide.rows.first { $0.head == "What to play" }?.text)
        #expect(text.contains("not with which finger or hand") == isThere, "\(text)")
        #expect(own.reader.passages[0].piece.lines.contains { $0.glyphs.contains { (0xED10...0xED15).contains($0.code) } } == isThere)
    }

    /// Open Music Theory, "Minor Scales": A B C D E F♯ G♯ A up, A G F E D C B A down. "Chords in ninth position": the ninth of C9 is D, next to C. The rest as the app's own rules are.
    @Test(arguments: [("melodic:run", "on the way down it is natural minor"), ("9:run", "C D E G B♭."), ("maj9:broken", "C D E G B."), ("m9:run", "C D E♭ G B♭."), ("major:leap.1-1.12.t", "from the lowest note of one position"),
                      ("major:leap.all.12.t", "from the lowest note of one position"), ("major:leap.f1.0.t", nil), ("twoFive:walking", "A bar with the home chord is added at the end."), ("harmonic:run", nil), ("7:run", nil), ("major:h1", nil)] as [(String, String?)])
    func whatTheNameDoesNotSayIsTold(_ group: String, _ told: String?) throws {
        let ways = try #require(Drill(group)).ways
        #expect(told.map(ways.contains) ?? ways.isEmpty, "\(ways)")
    }

    // MARK: First steps

    /// Piano Basics (Baylor), "Fundamentals of Piano Technique": thumbs are 1, little fingers 5, in both hands. Five fingers lie on the first five notes of the key, so the first note of each hand says where.
    @Test(arguments: FirstSteps.Stage.allCases, 0..<30) func firstNoteOfEachHandHasItsFinger(_ stage: FirstSteps.Stage, _ key: Int) throws {
        let key = MusicKey(rawValue: key), tonic = key.sharps * 7 + (key.isMinor ? 9 : 0), places = key.isMinor ? [0: 1, 2: 2, 3: 3, 5: 4, 7: 5] : [0: 1, 2: 2, 4: 3, 5: 4, 7: 5]
        for seed in 0..<6 {
            let sheet = FirstSteps(level: (Double(stage.rawValue) + 0.5) / 5, key: key, seed: seed).sheet
            for hand in 0...1 {
                let notes = sheet.bars.flatMap { $0.voices[hand].events.flatMap(\.pitches) }
                guard let first = notes.first else { continue }
                let place = try #require(places[((first.key - tonic) % 12 + 12) % 12])
                #expect(first.finger == "\(hand == 0 ? place : 6 - place)" && notes.dropFirst().allSatisfy { $0.finger == nil })
            }
        }
    }
    /// Who begins has the check-up first: there the page says how to sit, which finger is which, and where the keys are.
    @Test func whoBeginsIsToldHow() throws {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        let own = try Sitting(.keys, #"{"gap":1,"gapSame":1}"#), guide = try #require(own.reader.guide), passage = own.reader.passages[0]
        #expect(passage.caption?.hasPrefix("First steps: one hand, three notes") == true)
        let text = try #require(guide.rows.first { $0.head == "Before the first note" }?.text)
        #expect(["Sit tall", "1 the thumb", "5 the little finger", "C lies just left of two black keys, F just left of three"].allSatisfy(text.contains))
        // The finger stands on the page.
        let drawn = passage.piece.lines.flatMap { $0.glyphs.map { "\($0.code)" } + $0.words.flatMap { $0.parts.map(\.text) } }
        #expect(drawn.contains { ["1", "2", "3", "4", "5"].contains($0) || (0xED11...0xED15).map(String.init).contains($0) }, "\(Set(drawn))")
        own.reader.stop()
    }
}
