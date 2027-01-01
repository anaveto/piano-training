import Foundation
import Testing

/// Playing with others and the reasons for a finger, held against books. Every expected value is written out from the source named beside it, never from the app's own code.
@MainActor struct TaughtPlayTests {
    init() { begin() }

    // MARK: The band's bass

    /// "Two of the notes which form each chord are called a root and a fifth": studybass.com, Roots and Fifths. So the second note of the bar is the fifth that the chord has: F in B D F A, a diminished
    /// one, G♯ in C E G♯ (viva.pressbooks.pub/openmusictheory, Seventh Chords and Triads). Over E the chord C E G has no B, over A the chord C E G A has its E.
    /// Half steps above the lowest note. Each chord: tick, letters and half steps above the tonic, kind, and the bass note in letters and half steps.
    @Test(arguments: [
        (#"[0, 0, 0, ""]"#, 7), (#"[0, 5, 9, "m7"]"#, 7), (#"[0, 6, 11, "m7♭5"]"#, 6), (#"[0, 6, 11, "dim"]"#, 6), (#"[0, 6, 11, "dim7"]"#, 6), (#"[0, 0, 0, "aug"]"#, 8),
        (#"[0, 0, 0, "", 2, 4]"#, 0), (#"[0, 0, 0, "", 4, 7]"#, 0), (#"[0, 0, 0, "6", 5, 9]"#, 7), (#"[0, 5, 9, "m7", 0, 0]"#, 7)
    ]) func theBassPlaysANoteOfTheChord(_ chord: String, _ above: Int) throws {
        #expect(OthersExercise.second(try JSONDecoder().decode(Tune.Change.self, from: Data(chord.utf8))) == above)
    }

    // MARK: As loud as the singer

    /// Four bars with a singer who in the last stage is loudest at the first beat and softest two bars later, as a wave.
    private func together() throws -> OthersExercise {
        let text = #"{"id": "x", "title": "Together", "composer": "", "kind": "song", "tempo": 90, "bars": 4, "changes": [], "cuts": [["balance", 0, 4, 20, 1]], "own": [0], "other": [1], "at": 0, "size": 0}"#
        let piece = try JSONDecoder().decode(DuetPiece.self, from: Data(text.utf8))
        let own = sheet([(0, "C5:4 D5:4 E5:4 G5:4 | C5:4 B4:4 G4:4 F4:4 | E4:4 F4:4 G4:4 A4:4 | G4:2 C5:2"), (1, "C3:2 E3:2 | G3:2 F3:2 | E3:2 C3:2 | D3:2 C3:2")])
        let other = sheet([(0, "G5:2 E5:2 | C5:2 D5:2 | E5:2 F5:2 | D5:2 C5:2")])
        return try #require(OthersExercise(.balance, 3, piece, piece.cuts[0], (own, other, []), curves: [], turn: 0, tempo: 1))
    }
    /// Each note in time. `loud`: how hard the key goes down at a bar, from 0; nothing for a bar in which nothing is played.
    private func played(_ loud: (Double) -> Int?) throws -> OthersRun.Result {
        let own = try together()
        var run = OthersRun(own)
        run.begin(at: 100)
        for moment in own.moments { if let loud = loud(moment.tick / 1920) { for key in moment.keys.sorted() { run.press(key, loud, at: run.time(moment.tick)) } } }
        return run.result(volume: 60, latest: 1000)
    }
    /// "Get softer and louder together" is what the page asks. The singer is loud in the bars 1 and 4 and soft between them: who does the same under it has done it.
    @Test func whoGoesAlongWithTheSingerIsToldSo() throws {
        let result = try played { bar in Int(33 + 10 * cos(2 * .pi * bar / 4)) }
        #expect(result.more.map(\.isGood) == [true, true] && result.isGood, "\(result.more)")
    }
    @Test func oneLoudnessThroughoutDoesNotGoAlong() throws {
        let result = try played { _ in 33 }
        #expect(result.more.map(\.isGood) == [true, false] && !result.isGood, "\(result.more)")
    }
    /// Played only where the singer is loud, nothing can be said about going softer.
    @Test func withoutASoftPlaceNothingIsSaidOfIt() throws {
        let result = try played { [0, 3].contains(Int($0)) ? 40 : nil }
        #expect(result.more.count == 1, "\(result.more)")
    }

    // MARK: The syllabus

    /// Royal Conservatory, Piano Syllabus, 2015 Edition, pages 19 and 24: contrary motion in C major alone. In G major, where the app has it too, the page says so; of the plain scale there is nothing to say.
    @Test func contraryMotionInOtherKeysIsSaidToBeAdded() throws {
        for key in [7, 8] {
            let drill = try #require(Syllabus.Line.contrary.targets(in: MusicKey(rawValue: key)).first).drill
            #expect(drill.help(try #require(drill.exam)).contains("C major alone"))
        }
        let scale = try #require(Syllabus.Line.legato.targets(in: MusicKey(rawValue: 7)).first { $0.drill.exam?.shape == .scale }).drill
        #expect(!scale.help(try #require(scale.exam)).contains("alone"))
    }

    // MARK: The name of a note

    /// In D minor the seventh step is raised: D E F G A B♭ C♯ (viva.pressbooks.pub/openmusictheory, Minor Scales). It is printed C♯, and a D♭ stands nowhere in the key.
    private static let line = "F4:4 G4:4 A4:4 C#5:4 | D5:4 E5:4 D5:4 C#5:4"
    @Test func aReasonNamesTheNoteAsItIsPrinted() {
        let moments = sheet([(0, Self.line)], sharps: -1).moments(staff: 0)
        #expect(Fingering.reason(moments, [[1], [2], [3], [1], [2], [3], [2], [1]], at: 3, 0, -1).hasPrefix("The thumb goes under to C♯, after the third finger"))
        #expect(moments[7].name(73, -1) == "C♯" && moments[6].name(74, -1) == "D")
    }
    /// Without the signature giving it: a B♭ in C major is no A♯, and an A♯ on the way to B is no B♭.
    @Test func oneKeyHasTheNameOfItsPlace() {
        let moments = sheet([(0, "C5:4 Bb4:4 A4:4 A#4:4 | B4:1")]).moments(staff: 0)
        #expect(moments.map { $0.name($0.keys[0], 0) } == ["C", "B♭", "A", "A♯", "B"])
    }
    @Test func aNoteForTheOtherHandKeepsItsName() throws {
        let line = Fingering.Line(sheet([(0, Self.line), (1, "D3:1 | A3:1")], sharps: -1), .page, source: "x", title: "x", level: 1, hand: nil, moved: [.init(staff: 0, key: 73, tick: 1440, end: 1920)])
        let moment = try #require(line.moments[1].first { $0.tick == 1440 })
        #expect(moment.keys == [73] && moment.name(73, -1) == "C♯")
    }
}
