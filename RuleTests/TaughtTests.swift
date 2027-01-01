import AVFoundation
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
                      ("perfect", "V6/5", "I", false), ("perfect", "V4/3", "i", false), ("imperfect", "V6/5", "I", true), ("deceptive", "V7", "I", false), ("half", "vii°7/V", "V", true), ("half", "ii6", "V", true), ("half", "V6/5", "I", false), ("half", "V7/V", "I/V", false)])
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
    @Test(arguments: [("I-V-IV-I", 0, "C D E F G A B", ""), ("i-i(maj7)-i7-i6", 3, "C D E♭ F G A", "B B♭"), ("III7*2-VI7*2-II7*2-V7*2", 0, "E G♭ A♭ A B D♭ D", ""), ("III7*2-VI7*2-II7*2-V7*2", 1, "A B D♭ D E G♭ G", ""), ("iii7-VI7-ii7-V7", 1, "A D♭ E G", "B♭ C F"),
                      ("viiø7-III7-vi7*2", 1, "E A♭ A B D", "F G C"), ("i7-IV7", 0, "C D E♭ F G A B♭", ""), ("ii7-♭II7-Imaj7*2", 1, "D♭ E♭ F G A♭ B♭ B", ""), ("I-IV-V-VI7-II*2", 4, "D E G♭ G A B D♭", ""),
                      ("I-V-I-I7-IV*2", 4, "F G A B♭ C D E", ""), ("I-IV-V-♭VI7-♭II*2", 4, "D♭ E♭ F G♭ A♭ B♭ C", ""), ("Imaj7*½-♭III7*½-♭VImaj7*½-VII7*½-IIImaj7*½-V7*½-Imaj7", 3, "B D♭ E♭ E G♭ A♭ A", ""),
                      ("Imaj7*½-♭III7*½-♭VImaj7*½-VII7*½-IIImaj7*½-V7*½-Imaj7", 2, "A♭ B♭ C D♭ E♭ F G", "")])
    func scaleOfAChord(_ progression: String, _ number: Int, _ scale: String, _ more: String) throws {
        let own = try moment(progression, number)
        if more.isEmpty { #expect(own.scale == classes(scale) && own.more.isEmpty) } else { #expect(own.scale.union(own.more).isSuperset(of: classes(scale + " " + more))) }
    }

    /// Wikipedia, "Blues scale": "It can be played for the entire duration of a twelve bar blues progression."
    @Test(arguments: Progression.all.filter { $0.group == .blues }.map(\.id)) func theBluesScaleFitsOverEachChordOfABlues(_ id: String) throws {
        let own = try #require(Progression.named[id]), exercise = SoloExercise(own, .scale, in: MusicKey(rawValue: own.isMinor ? 19 : 7))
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

/// Theory, intervals by ear and the names of chords.
@MainActor struct TaughtTheoryTests {
    nonisolated private static let cMajor = MusicKey(rawValue: 7), cMinor = MusicKey(rawValue: 19)
    private func question(_ item: String, _ key: MusicKey) throws -> Question { try #require(Question.theory(item, in: key, tempo: 90)) }

    /// Strikes chord after chord and lets each go, up to the first wrong key: what the last chord was, and the question as it stands then.
    private func play(_ question: Question, _ chords: [[Int]]) -> (verdict: Attempt.Verdict, question: Question) {
        var attempt = Attempt(question, exact: false), last = Attempt.Verdict.open
        for chord in chords {
            for key in chord {
                last = attempt.key(key, true)
                if last == .wrong { return (last, attempt.question) }
            }
            if last == .complete { last = attempt.advance() }
            for key in chord { _ = attempt.key(key, false) }
        }
        return (last, attempt.question)
    }

    /// Open Music Theory, "Roman Numerals": capitals are major triads, small ones minor; "ii–V–I": in minor iiø7–V7–i7. In C minor F A♭ C comes first, and F A C is another chord.
    @Test func cadencesInMinorHaveSmallNumerals() throws {
        let full = try question("cadence:minor:full", Self.cMinor)
        #expect(full.asks == "Play the cadence iv–V–i in C minor" && play(full, [[53, 56, 60], [55, 59, 62], [60, 63, 67]]).verdict == .right)
        #expect(Quiz.name("cadence:minor:full") == "Cadence iv–V–i in minor" && Quiz.name("cadence:minor:two") == "iiø7–V7–i7 in minor" && Quiz.name("cadence:major:two") == "ii–V–I in major")
    }
    /// Open Music Theory, "The ♭II6 chord": named after Naples.
    @Test func neapolitanHasACapital() throws { #expect(try question("cadence:major:neapolitan", Self.cMajor).asks == "Play a Neapolitan cadence in C major") }

    /// Open Music Theory, "Introduction to Harmony": a half cadence is x–V, "where x is any of a variety of harmonies"; Wikipedia, "Cadence": V of V, ii, vi, IV, I "or any other chord".
    nonisolated private static let halves: [(MusicKey, [Int], String, String)] = [
        (cMajor, [60, 64, 67], "I", "C – G"), (cMajor, [53, 57, 60], "IV", "F – G"), (cMajor, [50, 54, 57], "V/V", "D – G"), (cMajor, [50, 53, 57, 60], "ii7", "Dm7 – G"), (cMajor, [50, 53, 60], "ii7", "Dm7 – G"), (cMajor, [53, 57, 60, 64], "IVmaj7", "Fmaj7 – G"),
        (cMajor, [50, 54, 57, 60], "V7/V", "D7 – G"), (cMajor, [57, 60, 64, 67], "vi7", "Am7 – G"), (cMinor, [50, 53, 56, 60], "iiø7", "Dm7♭5 – G"), (cMinor, [56, 60, 66], "It+6", "It+6 – G"), (cMinor, [56, 60, 63, 66], "Ger+6", "Ger+6 – G"),
    ]
    @Test(arguments: halves) func whatLeadsToAHalfCadence(_ key: MusicKey, _ first: [Int], _ numeral: String, _ says: String) throws {
        let own = play(try question("cadence:\(key.isMinor ? "minor" : "major"):half", key), [first, [55, 59, 62]])
        #expect(own.verdict == .right && own.question.names == [numeral, "V"] && own.question.says == says)
        // The page shows the chord that was played, and it sounds so.
        #expect(Set(first).isSubset(of: Set(own.question.answer[0].map { $0.key })) || Set(first.map { $0 % 12 }).isSubset(of: Set(own.question.answer[0].map { $0.key % 12 })))
        #expect(Set(own.question.sounds.filter { $0.on == 0 }.map(\.key)) == Set(own.question.answer[0].map(\.key)))
    }
    @Test func noOtherKeyOpensAHalfCadence() throws { #expect(play(try question("cadence:major:half", Self.cMajor), [[61, 64, 68]]).verdict == .wrong) }

    /// Open Music Theory, "La in the Bass": V may go to vi. Who played it reads its own name, and what the piece has.
    private func afterSeventh() -> Question {
        var own = Question(item: "leads:major:V7", kind: .leads, key: Self.cMajor)
        (own.answer, own.may, own.says) = ([[Written(key: 60), Written(key: 64), Written(key: 67)]], [[10, 11]], "V7 leads to I in C major: C")
        own.others = [0: [.init(notes: [Written(key: 57), Written(key: 60), Written(key: 64)], lacks: [], name: "vi", says: "After V7 vi is right, too: Am. Here V7 leads to I in C major: C")]]
        return own
    }
    /// "Chord Symbols": a chord has one seventh.
    @Test(arguments: [([60, 64, 67], true), ([60, 64, 67, 71], true), ([60, 64, 67, 70], true), ([57, 60, 64], true), ([60, 64, 67, 70, 71], false), ([62, 65, 69], false)])
    func whatFollowsASeventh(_ keys: [Int], _ isRight: Bool) { #expect((play(afterSeventh(), [keys]).verdict == .right) == isRight) }
    @Test func theChordThatWasPlayedStandsThere() {
        let own = play(afterSeventh(), [[57, 60, 64]]).question
        #expect(own.answer[0].map(\.key) == [57, 60, 64] && own.says.hasPrefix("After V7 vi is right, too"))
    }
    /// "Roman Numerals": I is a major chord and i a minor one. V7 in A♭ major before an A♭m does not lead to I.
    @Test(arguments: [("major:V7", "", true), ("major:V7", "m", false), ("major:V7/ii", "m", true), ("major:V7/ii", "", false), ("minor:V7", "m", true), ("minor:V7", "", false), ("minor:V7/♭VI", "", true), ("major:V7/V", "maj7", true)])
    func theGoalHasItsMode(_ item: String, _ next: String, _ isRight: Bool) throws { #expect(ExampleBook.isGoal(try #require(ChordType(rawValue: next)), of: item) == isRight) }

    /// Open Music Theory, "Augmented Sixth Chords": "le" is in the bass, A♭ in C minor, and F♯ above it; the other way round it is a third.
    @Test(arguments: [("It+6", [56, 60, 66]), ("Fr+6", [56, 60, 62, 66]), ("Ger+6", [56, 60, 63, 66])])
    func anAugmentedSixthStandsOnItsFlatSixth(_ name: String, _ keys: [Int]) throws {
        let own = try question("numeral:minor:\(name)", Self.cMinor)
        #expect(play(own, [keys]).verdict == .right && play(own, [[54] + keys.dropLast()]).verdict == .turned)
    }

    /// Open Music Theory, "Roman Numerals": the numeral is the degree of the root. vii° in G♯ minor stands on F𝄪, ♭II in A♭ major on B𝄫.
    @Test(arguments: [("numeral:minor:vii°7", 27, ["F𝄪", "A♯", "C♯", "E"]), ("numeral:major:♭II", 3, ["B𝄫", "D♭", "F♭"]), ("numeral:major:♭VI", 2, ["B𝄫", "D♭", "F♭"])])
    func rootsStandOnTheirDegree(_ item: String, _ key: Int, _ notes: [String]) throws { #expect(try question(item, MusicKey(rawValue: key)).answer[0].map(Chord.name) == notes) }
    /// Every chord by its numeral comes in every key.
    @Test func noNumeralLacksAKey() {
        let none = Quiz.theory.filter { Quiz.kind($0) == .numeral || Quiz.kind($0) == .cadence }.flatMap { item in (Quiz.theoryKeys(item) ?? []).filter { Question.theory(item, in: $0, tempo: 90) == nil }.map { "\(item) in \($0.full)" } }
        #expect(none.isEmpty, "\(none.count): \(none.prefix(12))")
    }

    /// "Chord Symbols": Cm7 and Cm7♭5 have the same third and seventh.
    @Test func theLowFifthTellsTheKind() throws {
        #expect(try #require(Quiz.explained("tones:m7♭5")).contains("low fifth belongs to the kind") && #require(Quiz.explained("tones:m7")).contains("root and fifth do not"))
    }

    /// "Intervals": an octave has two notes, and a ninth is wider than it.
    @Test(arguments: [(12, [60], Attempt.Verdict.open), (12, [60, 72], .right), (14, [60, 62], .wrong), (14, [60, 74], .right), (2, [60, 62], .right)])
    func wideIntervalsByEar(_ size: Int, _ keys: [Int], _ verdict: Attempt.Verdict) {
        var own = Question(item: "interval:t\(size)", kind: .interval, key: Self.cMajor)
        own.answer = [[Written(key: 48), Written(key: 48 + size)]]
        #expect(play(own, [keys]).verdict == verdict)
    }
    /// The same key is a unison and no octave.
    @Test func anOctaveAboveIsAnotherKey() throws {
        let own = try question("above:u12", Self.cMajor), low = own.given[0][0].key
        #expect(play(own, [[low]]).verdict == .wrong && play(own, [[low + 12]]).verdict == .right)
    }
    /// "Intervals": seconds are minor or major, fourths and fifths perfect.
    @Test func intervalsHaveTheirNames() throws {
        #expect(Quiz.name("interval:u5") == "Perfect fourth up" && Quiz.name("interval:d7") == "Perfect fifth down")
        #expect(try #require(Quiz.explained("interval:u1")).contains("minor second") && #require(Quiz.explained("interval:u2")).contains("major second"))
    }
    /// MuseScore, Verovio and LilyPond: in the soprano clef B♭ stands in the third space, E♭ on the second line, and so on, none above the staff.
    @Test func flatsInTheSopranoClef() { #expect(Clef.soprano.signs(-7) == [6, 2, 5, 1, 4, 0, 3]) }
    /// Open Music Theory writes III, VI and VII in minor; here they have a flat, and it is said why.
    @Test func theFlatOfANumeralIsExplained() throws { #expect(try #require(Quiz.explained("numeral:minor:♭VI")).contains("♭ because it is a half step lower than in major")) }

    /// Wikipedia, "Thirteenth": C13 has C E G B♭ A, and its symbol does not say which ninth; "Eleventh chord"; Open Music Theory, "Chord Symbols".
    @Test(arguments: [([48, 52, 55, 58, 69], "C13"), ([48, 52, 55, 59, 69], "Cmaj13"), ([48, 51, 55, 58, 65], "Cm11"), ([48, 53, 55, 58, 62], "C9sus4"), ([48, 57, 64, 67, 71], "Cmaj13"), ([57, 60, 64, 67, 71], "Am9")])
    func largeChordsKeepTheirRoot(_ keys: [Int], _ name: String) { #expect(Chord.named(keys)?.symbol == name) }
    /// Wikipedia, "Sixth chord": C6 is an Am7 over its third, "tonally ambiguous"; "Diminished seventh chord": each of its notes can be the root. C E G and C E G B have one name in every book.
    @Test(arguments: [([60, 64, 67, 69], "also Am7/C"), ([64, 67, 69, 72], "also C6/E"), ([60, 64, 67], ""), ([55, 60, 64], ""), ([60, 64, 67, 71], ""), ([60, 62, 64, 67], ""),
                      ([60, 63, 66, 69], "also D♯dim7/C, F♯dim7/C, Adim7/C")])
    func otherNamesAreTold(_ keys: [Int], _ text: String) {
        var play = FreePlay()
        for key in keys { play.key(key, true, at: 1) }
        #expect(play.also == text)
    }
    @Test func ownChordsHaveTheSameNames() { #expect(OwnChords.chord([64, 67, 69, 72])?.root == 9 && OwnChords.chord([64, 67, 69, 72])?.type.rawValue == "m7") }

    /// Wikipedia, "Piano key frequencies" and "Stretched tuning": the highest keys of a piano are tuned up to about 35 cents sharp; B7 and C8 were nearly a half step.
    @Test(arguments: [(105, 3520.0), (107, 3951.07), (108, 4186.01)])
    func theHighestKeysAreInTune(_ key: UInt8, _ pitch: Double) throws {
        let engine = AVAudioEngine(), piano = AVAudioUnitSampler(), format = try #require(AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1))
        engine.attach(piano)
        engine.connect(piano, to: engine.mainMixerNode, format: nil)
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4096)
        try engine.start()
        try piano.loadSoundBankInstrument(at: try #require(Bundle.main.url(forResource: "Piano", withExtension: "sf2")), program: 0, bankMSB: UInt8(kAUSampler_DefaultMelodicBankMSB), bankLSB: 0)
        piano.startNote(key, withVelocity: 100, onChannel: 0)
        var sound: [Float] = []
        while sound.count < 16384 {
            let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096))
            _ = try engine.renderOffline(4096, to: buffer)
            sound += UnsafeBufferPointer(start: try #require(buffer.floatChannelData)[0], count: Int(buffer.frameLength))
        }
        // The strength of each pitch around the one that the key has, in steps of five cents.
        let part = sound.suffix(11025).map(Double.init), strongest = stride(from: -120.0, through: 120, by: 5).max { a, b in strength(a) < strength(b) }!
        func strength(_ cents: Double) -> Double {
            let turn = 2 * Double.pi * pitch * pow(2, cents / 1200) / 44100
            let (x, y) = part.enumerated().reduce((0.0, 0.0)) { ($0.0 + $1.element * cos(turn * Double($1.offset)), $0.1 + $1.element * sin(turn * Double($1.offset))) }
            return x * x + y * y
        }
        #expect(abs(strongest) <= 45, "\(strongest) cents")
    }
}

/// What the app says of the player's own playing: skills, check-ups, the count before the music.
@MainActor struct TaughtSkillTests {
    init() { begin() }

    private func marks(_ ticks: [Int], _ beats: [[Int]]?) -> [Set<String>] {
        Ability.reading(ticks.map { ($0, 60, 0) }, in: MusicKey(rawValue: 7), beats: beats).map { $0.intersection(["r.offbeat", "r.syncopes"]) }
    }
    /// Open Music Theory, "Compound Meter": in 6/8 the beat is a dotted quarter, 720 ticks. Two of them in each bar stand on the beat; in 3/4 the second one does not.
    @Test func dottedQuartersInCompoundMetre() {
        #expect(marks([0, 720, 1440, 2160], [[0, 720]]) == [[], [], [], []])
        #expect(marks([0, 720, 1440, 2160], [[0, 480]])[1] == ["r.offbeat", "r.syncopes"])
        // An eighth before the second beat that is held over it.
        #expect(marks([0, 480, 1200], [[0, 720]])[1] == ["r.syncopes"])
    }
    /// A record from before the beats stood in it says nothing of them.
    @Test func withoutBeatsNothingIsOffTheBeat() { #expect(marks([0, 720, 1440], nil) == [[], [], []]) }
    /// "Simple Meter" and "Compound Meter": quarters in 3/4, dotted quarters in 6/8 and 9/8, halves in 2/2; 3/8 has three eighths.
    @Test(arguments: [(Metre([3], 4), 480), (Metre([3, 3], 8), 720), (Metre([3, 3, 3], 8), 720), (Metre([2], 2), 960), (Metre([3], 8), 240)])
    func beatsInTheRecord(_ metre: Metre, _ length: Int) {
        var piece = Piece(exercise: 0, key: MusicKey(rawValue: 7), beats: metre.beats, unit: metre.unit, upbeat: 0, ticks: 4 * metre.ticks, notes: [], lines: [])
        piece.counted = (0..<4).map { ($0 * metre.ticks, metre) }
        #expect(Beats(piece).runs == [[0, length]])
    }

    /// Four beats before a piece in 3/4 are 3, 1, 2, 3: the second one begins a bar.
    @Test func theCountShowsWhereABarBegins() {
        #expect(Beats(Metre([3], 4)).strong(4) == [false, true, false, false])
        #expect(Beats(Metre([4], 4)).strong(4) == [true, false, false, false] && Beats(Metre([3, 3], 8)).strong(2) == [true, false])
    }

    /// Three answers stand open in "Higher or lower" and two keys in "Keys of real pieces": one right answer in three or in two is luck. Two right ones say nothing yet, three do.
    @Test(arguments: [(Subject.notes, "side"), (.theory, "home")]) func twoLuckyAnswersAreNotKnowing(_ subject: Subject, _ kind: String) throws {
        let course = Course(subject, Settings(), scratch.appending(path: UUID().uuidString)), item = try #require(course.path.first { course.kind(of: $0) == kind })
        course.waiting = [.init(item: "")]
        course.startCheckUp()
        for right in 1...3 {
            course.placed(item, 1)
            #expect(course.placement?.kinds?[kind]?.verdict == (right < 3 ? nil : 2), "after \(right)")
        }
    }

    /// A small note with a stroke is short, one without it is long (dolmetsch.com, "Music theory online" 23). Where the picture does not show it and nothing else tells, the app says that it guessed, and the other way is one tap away.
    @Test func aGuessedStrokeIsTold() throws {
        var small = Sheet.Event(pitches: [Sheet.Pitch(key: 76, sharps: 0)], length: Sheet.Length(type: 8))
        small.isGrace = true
        var sheet = Sheet()
        sheet.bars = [Sheet.Bar()]
        sheet.bars[0].voices[0].events.insert(small, at: 0)
        let place = Sheet.Place(bar: 0, voice: 0, event: 0)
        let read = KnownPiece.strokes(sheet, [place], known: Sheet(), tops: [0], isBaroque: false)
        #expect(read.guessed == [place])
        let told = KnownPiece.otherwise(read.sheet, place, id: 1)
        #expect(told.text.contains("bar 1 was not clear") && told.text.contains("with a stroke, short"))
        var other = read.sheet
        other = told.made(in: other)
        #expect(!other.bars[0].voices[0].events[0].marks.contains("slash") && read.sheet.bars[0].voices[0].events[0].marks.contains("slash"))
    }
}
