import Foundation
import Testing

/// What the app teaches, held against books. Every expected value is written out from the source named beside it, never from the app's own code.
@MainActor struct TaughtTests {
    /// Open Music Theory, "Chord Symbols" and "Seventh Chords": the kinds of seventh chords on C.
    @Test(arguments: [("7", "C E G B♭"), ("maj7", "C E G B"), ("m7", "C E♭ G B♭"), ("m7♭5", "C E♭ G♭ B♭"), ("dim7", "C E♭ G♭ B♭♭"), ("m(maj7)", "C E♭ G B")])
    func seventhChordsOnC(_ kind: String, _ notes: String) throws {
        let type = try #require(ChordType(rawValue: kind)), chord = Chord(root: 0, type: type)
        let names = chord.notes.map { ["C", "D", "E", "F", "G", "A", "B"][$0.step % 7] + String(repeating: $0.alter < 0 ? "♭" : "♯", count: abs($0.alter)) }
        #expect(names.joined(separator: " ") == notes)
    }

    /// Piano With Jonny, "Rootless Voicings": minor 3 5 7 9, dominant 3 13 7 9 (Dm9 is F A C E, G13 is B E F A), half-diminished with its root in place of the ninth.
    /// The app accepts these forms, and its words say which notes they are.
    @Test(arguments: [("ii7", [5, 9, 0, 4]), ("V7", [11, 4, 5, 9]), ("viiø7", [2, 5, 9, 11])])
    func rootlessChordsInC(_ numeral: String, _ keys: [Int]) throws {
        let hands = try #require(Voicing.rootless.voiced([Numeral(numeral)], in: MusicKey(rawValue: 7)))
        #expect(hands[0][0].isEmpty && Set(hands[0][1].map { $0.key % 12 }) == Set(keys))
    }
    @Test(arguments: [Voicing.rootless.task, Voicing.spread.task, LeadWay.rootless.task, LeadWay.spread.task])
    func thirteenOnDominantsIsSaid(_ task: String) {
        #expect(task.contains("On a dominant chord") && task.contains("13 takes the place of the fifth") && task.contains("dim7 chords"))
    }

    /// Open Music Theory, "Figured Bass and Roman Numerals with Figures": 6 the third in the bass, 6/4 the fifth, 6/5, 4/3 and 4/2 third, fifth and seventh of a seventh chord.
    @Test(arguments: [("V6", 3), ("V6/4", 5), ("V6/5", 3), ("V4/3", 5), ("V4/2", 7)])
    func figuresNameTheLowestNote(_ numeral: String, _ lowest: Int) { #expect(Quiz.chord(numeral).bass == lowest) }
    /// Who plays V6 with its root at the bottom is told that the lowest note is wrong: then the page may not say that any position is right.
    @Test func theLowestNoteOfANumeralWithFigures() throws {
        let key = MusicKey(rawValue: 7), turned = try #require(Question.theory("numeral:major:V6", in: key, tempo: 90)), plain = try #require(Question.theory("numeral:major:V", in: key, tempo: 90))
        #expect(turned.turned && !plain.turned)
        #expect(Quiz.Kind.numeral.task.contains("its lowest note counts"))
    }

    /// Wikipedia, "Cadence": an authentic cadence goes from V to I, the perfect one with both on their roots and the tonic on top; a half cadence ends on V, whatever
    /// comes before; a plagal one goes from IV to I; a deceptive one from V to another chord than I.
    @Test(arguments: [("perfect", "V7", "I", true), ("perfect", "V", "i", true), ("perfect", "I", "I", false), ("perfect", "V7/IV", "I/IV", false), ("imperfect", "V", "I", true), ("imperfect", "vii°", "I", false),
                      ("imperfect", "V4/2", "I6", false), ("imperfect", "VI", "i", false), ("plagal", "iv", "i", true), ("plagal", "ii7", "I", false), ("deceptive", "V7", "vi", true), ("deceptive", "V", "♭VI", true),
                      ("deceptive", "V7", "I", false), ("half", "vii°7/V", "V", true), ("half", "ii6", "V", true), ("half", "V6/5", "I", false), ("half", "V7/V", "I/V", false)])
    func chordsOfAnEnding(_ ending: String, _ before: String, _ last: String, _ isRight: Bool) { #expect(ExampleBook.bearsOut(ending, before, last) == isRight) }

    /// G B D under G, then C in the bass with C or E on top, in C major; the tune may go on over the last chord.
    private static let five = [(key: 43, start: 0, end: 480), (key: 71, start: 0, end: 480)]
    private static func home(_ top: Int, then next: Int) -> [(key: Int, start: Int, end: Int)] { five + [(48, 480, 1440), (64, 480, 1440), (top, 480, 960), (next, 960, 1440)] }
    @Test(arguments: [(72, 76, "perfect", true), (72, 76, "imperfect", false), (76, 72, "perfect", false), (76, 72, "imperfect", true)])
    func theNoteOnTopWhenTheTonicComes(_ top: Int, _ next: Int, _ ending: String, _ isRight: Bool) {
        #expect(ExampleBook.shows(ending, tonic: 0, from: 0, Self.home(top, then: next)) == isRight)
    }
    /// A C held over from the bar before, under the V, is not yet the tonic of the ending.
    @Test func aNoteHeldFromBeforeIsNotTheEnd() {
        let held = [(key: 48, start: -480, end: 240), (key: 76, start: -240, end: 120)]
        #expect(ExampleBook.shows("perfect", tonic: 0, from: 0, held + Self.home(72, then: 76)))
        #expect(!ExampleBook.shows("imperfect", tonic: 0, from: 0, held + Self.home(72, then: 76)))
    }
    @Test func anEndingWithoutItsTonicInTheBassIsNotAsked() {
        #expect(!ExampleBook.shows("imperfect", tonic: 0, from: 0, Self.five + [(52, 480, 960), (79, 480, 960)]))
        #expect(ExampleBook.shows("half", tonic: 0, from: 0, Self.five))
    }

    /// Open Music Theory, "Compound Meter": 6/8 has two beats of three eighths, 3/4 three beats of a quarter.
    @Test func beatsOfABar() {
        #expect(Metre([3, 3], 8).lengths == [720, 720] && Metre([3], 4).lengths == [480, 480, 480])
    }
}

/// Rhythm, as books on notation and metre have it.
@MainActor struct TaughtRhythmTests {
    init() { begin() }

    private func exercise(_ skill: String, _ metre: Metre, _ hands: Rhythm.Hands = .right, seed: Int) -> RhythmExercise {
        Rhythm.exercise(Skill.named[skill]!, with: [], in: [metre], bars: 4, hands, on: .tap, key: MusicKey(rawValue: 7), tempo: 60, seed: seed)
    }

    /// Open Music Theory, "Notating Rhythm": .75 of a beat and two thirds of it are two rhythms. In a real piece at 120, where a beat lasts half a second, a sixteenth that is due 375 ms after
    /// the beat is played at 333 ms, as the last note of a triplet: that is not green. 10 ms early, as good pianists vary too (PLOS ONE 0161324), it is.
    @Test(arguments: [(333, false), (365, true), (375, true), (385, true)])
    func aDottedEighthIsNoTriplet(_ at: Int, _ isGreen: Bool) throws {
        let line = sheet([(0, "C4:8. C4:16 C4:8. C4:16 C4:8. C4:16 C4:8. C4:16 | C4:1")])
        let own = Passage(try line.engraved(theEngraver, tolerant: true).piece, Settings(), tempo: 120, extract: ("dotted8", "", 1), tapping: Passage.Tapping(split: 60, share: 35))
        own.bars = line.begins; own.schedule(start: 100, tick: own.pace)
        let beat = 0.5
        play(own, exact(own).map { hit in
            let place = ((hit.on - 100) / beat).truncatingRemainder(dividingBy: 1), isShort = abs(place - 0.75) < 0.01
            return isShort ? Hit(key: hit.key, on: hit.on - 0.375 + Double(at) / 1000, off: hit.off) : hit
        })
        #expect((own.score.points == Double(own.score.count)) == isGreen)
    }

    /// Open Music Theory, "Simple Meter": in 2/2 the half note is the beat; "Compound Meter": in 6/8 the dotted quarter is.
    @Test(arguments: [(Metre([2], 2), 960.0), (Metre([4], 4), 480), (Metre([3, 3], 8), 720)])
    func theHandThatHasTheBeat(_ metre: Metre, _ beat: Double) {
        let skill = metre.unit == 8 ? "compound" : "quarters"
        for seed in 1...20 { #expect(Set(exercise(skill, metre, .beatLeft, seed: seed).sheet.bars.flatMap { $0.voices[1].events.map(\.length.ticks) }) == [beat]) }
    }

    /// Gerou and Lusk, "Essential Dictionary of Music Notation", Rests: a half rest in place of two quarter rests in the first or the second half of 4/4, never over its middle.
    @Test func halfRests() {
        var isSeen = false
        for seed in 1...60 {
            for bar in exercise("rests", Metre([4], 4), seed: seed).sheet.bars {
                var at = 0.0, before: Double?
                for event in bar.voices[0].events {
                    if event.pitches.isEmpty {
                        #expect(!(event.length.ticks == 480 && before == 480 && at.truncatingRemainder(dividingBy: 960) == 480), "two quarter rests at \(at)")
                        if event.length.ticks == 960 { isSeen = true; #expect(at == 0 || at == 960) }
                    }
                    before = event.pitches.isEmpty ? event.length.ticks : nil
                    at += event.length.ticks
                }
            }
        }
        #expect(isSeen)
    }

    /// In 5/4 as 3+2 no note begins within one group and ends in the other, as it is written: each group is seen.
    @Test(arguments: [[3, 2], [2, 3]]) func groupsOfFiveQuarters(_ groups: [Int]) {
        for seed in 1...60 {
            for bar in exercise("five4", Metre(groups, 4), seed: seed).sheet.bars {
                var at = 0.0
                for event in bar.voices[0].events { let end = at + event.length.ticks, border = Double(groups[0] * 480); #expect(!(at < border && border < end), "\(at) to \(end)"); at = end }
            }
        }
    }

    /// Open Music Theory, "A Note on Ties": a note that sounds over the next beat of sixteenths is two tied ones, so that the beat is seen.
    @Test func sixteenthsShowTheBeat() {
        for figure in Skill.named["syncopes16"]!.figures where figure.ticks > 480 {
            var at = 0.0
            for sign in figure.signs { let end = at + sign.length.ticks; #expect(!(at < 480 && end > 480)); at = end }
        }
    }

    /// "32nd = 240" are 240 eighths of a quarter a minute: 30 quarters.
    @Test(arguments: [("32nd", 240, 30.0), ("16th", 240, 60), ("eighth.", 40, 30), ("half", 60, 120)])
    func metronomeMarks(_ unit: String, _ number: Int, _ quarters: Double) { #expect(Sheet.Sign(name: "metronome", number: number, staff: 0, tick: 0, text: unit).speed == quarters) }

    /// What the page says of a rhythm: what it is, and how swing differs from what is written.
    @Test func theRhythmIsExplained() throws {
        let swing = try #require(Guide.of(.rhythm, "swing:1", Settings())), against = try #require(Guide.of(.rhythm, "3v2:0", Settings())), real = try #require(Guide.of(.rhythm, "dotted8:4", Settings()))
        #expect(swing.rows.contains { $0.head == "What it is" } && swing.rows.contains { $0.head == "Swing" && $0.text.contains("67% of the beat and the second 33%") })
        #expect(against.rows.contains { $0.head == "The letters under the title" && $0.text.hasPrefix("B both hands, R right, L left") })
        #expect(!real.rows.contains { $0.text.contains("compared with those around it") })
    }
}

/// Improvisation and the chords of jazz. Notes by name, in C major or C minor, written out from the sources named.
@MainActor struct TaughtJazzTests {
    private static let names = ["C", "D♭", "D", "E♭", "E", "F", "G♭", "G", "A♭", "A", "B♭", "B"]
    private func classes(_ notes: String) -> Set<Int> { Set(notes.split(separator: " ").map { Self.names.firstIndex(of: String($0))! }) }
    private func moment(_ progression: String, _ number: Int, _ way: SoloWay = .scale) throws -> SoloExercise.Moment {
        let own = try #require(Progression.named[progression])
        return SoloExercise(own, way, in: MusicKey(rawValue: own.isMinor ? 19 : 7)).moments[number]
    }

    /// Mulholland and Hojnacki, "Harmony 2" (Berklee), on tensions: 9 and 13 before a major chord and in a row of dominants, ♭9, ♯9 and ♭13 before a minor one. Open Music Theory, "Chord-Scale Theory": Mixolydian on dominants,
    /// Ionian on major chords, as in Coltrane's changes; "Modal Schemas": Dorian where i and a major IV take turns; "ii–V–I": each in its own key. Wikipedia, "Tritone substitution": the Lydian dominant scale.
    @Test(arguments: [("I-V-IV-I", 0, "C D E F G A B", ""), ("III7*2-VI7*2-II7*2-V7*2", 0, "E G♭ A♭ A B D♭ D", ""), ("III7*2-VI7*2-II7*2-V7*2", 1, "A B D♭ D E G♭ G", ""), ("iii7-VI7-ii7-V7", 1, "A D♭ E G", "B♭ C F"),
                      ("viiø7-III7-vi7*2", 1, "E A♭ A B D", "F G C"), ("i7-IV7", 0, "C D E♭ F G A B♭", ""), ("ii7-♭II7-Imaj7*2", 1, "D♭ E♭ F G A♭ B♭ B", ""), ("I-IV-V-VI7-II*2", 4, "D E G♭ G A B D♭", ""),
                      ("I-V-I-I7-IV*2", 4, "F G A B♭ C D E", ""), ("I-IV-V-♭VI7-♭II*2", 4, "D♭ E♭ F G♭ A♭ B♭ C", ""), ("Imaj7*½-♭III7*½-♭VImaj7*½-VII7*½-IIImaj7*½-V7*½-Imaj7", 3, "B D♭ E♭ E G♭ A♭ A", ""),
                      ("Imaj7*½-♭III7*½-♭VImaj7*½-VII7*½-IIImaj7*½-V7*½-Imaj7", 2, "A♭ B♭ C D♭ E♭ F G", "")])
    func scaleOfAChord(_ progression: String, _ number: Int, _ scale: String, _ more: String) throws {
        let own = try moment(progression, number)
        if more.isEmpty { #expect(own.scale == classes(scale) && own.more.isEmpty) } else { #expect(own.scale.union(own.more).isSuperset(of: classes(scale + " " + more))) }
    }

    /// Wikipedia, "Blues scale": "It can be played for the entire duration of a twelve bar blues progression."
    @Test func theBluesScaleFitsOverEachChordOfABlues() throws {
        let own = try #require(Progression.named["I7*4-IV7*2-I7*2-V7-IV7-I7-V7"]), exercise = SoloExercise(own, .scale, in: MusicKey(rawValue: 7))
        for moment in exercise.moments { for note in classes("C E♭ F G♭ G B♭") { #expect(exercise.fits(60 + note, at: moment.from + 1), "\(Self.names[note]) over \(moment.symbol)") } }
    }

    /// Harmony 2: the I7 of a blues is home and no V7 of IV. Wikipedia, "Tritone substitution": ♭II7 has the Lydian dominant scale and no altered one.
    @Test(arguments: [("I7*4-IV7*2-I7*2-V7-IV7-I7-V7", [6]), ("ii7-♭II7-Imaj7*2", []), ("ii7-V7-Imaj7*2", [1])]) func whereTheAlteredScaleBelongs(_ progression: String, _ places: [Int]) throws {
        let own = try #require(Progression.named[progression])
        #expect(own.chords.indices.filter { SoloExercise.leadsHome(own, $0) } == places)
    }

    /// What the app plays under the line fits by its own rule: nothing sounds that the page calls wrong.
    @Test(arguments: [SoloWay.scale, .altered]) func theChordsUnderTheLineFit(_ way: SoloWay) {
        for own in Progression.all where way.suits(own) {
            for key in own.keys {
                let exercise = SoloExercise(own, way, in: key, bass: false)
                for note in exercise.backing { #expect(exercise.fits(note.key, at: note.on), "\(own.id) in \(key.name): \(Self.names[note.key % 12]) over \(exercise.moments[exercise.moment(at: note.on)].symbol)") }
            }
        }
    }

    /// Piano With Jonny, "Rootless Voicings": 3 13 7 9 on a dominant, 3 ♭13 7 ♭9 where a minor chord follows, 3 5 7 ♭9 where the symbol says so.
    @Test(arguments: [("ii7-V7-Imaj7*2", 1, "B E F A"), ("I7*4-IV7*2-I7*2-V7-IV7-I7-V7", 3, "B E F A"), ("i7*4-iv7*2-i7*2-♭VI7-V7-i7-V7", 4, "B E♭ F A♭"), ("viiø7-III7-vi7*2", 1, "A♭ C D F"), ("iiø7-V7♭9-i7*2", 1, "B D F A♭")])
    func rootlessBeforeMinor(_ progression: String, _ number: Int, _ notes: String) throws {
        let own = try #require(Progression.named[progression]), hands = try #require(Voicing.rootless.voiced(own.chords, in: MusicKey(rawValue: own.isMinor ? 19 : 7)))
        #expect(Set(hands[number][1].map { $0.key % 12 }) == classes(notes))
    }
    /// Open Music Theory, "Chord Symbols": C7(♯11) has an F♯. Piano With Jonny: 13(♭9) is 3 13 7 ♭9.
    @Test(arguments: [("7♯11", "E G♭ B♭ D"), ("13♭9", "E A B♭ D♭"), ("7♭13", "E A♭ B♭ D"), ("9", "E A B♭ D"), ("m7", "E♭ G B♭ D"), ("maj7", "E G B D")]) func rootlessHasTheNoteThatTheSymbolNames(_ kind: String, _ notes: String) throws {
        let chord = Numeral(letter: 0, semitones: 0, type: try #require(ChordType(rawValue: kind)))
        for voicing in [Voicing.rootless, .spread] { #expect(Set(try #require(voicing.voiced([chord], in: MusicKey(rawValue: 7)))[0].joined().map { $0.key % 12 }) == classes(notes), "\(voicing)") }
    }
}
