import Foundation
import Testing

/// Rhythm by itself and by hand: which kind comes, what the app plays before it, and what is said of it.
@MainActor struct RhythmTests {
    init() { begin() }

    @Test func quartersFirst() throws {
        let own = try Sitting(.rhythm, "{}")
        #expect(own.names == ["Quarters and halves"])
        #expect(try own.report("% right").hasPrefix("Quarters and halves: 100% right"))
    }

    /// Two rhythms against each other: four notes of the right hand in the time of three of the left.
    @Test func fourAgainstThree() throws {
        let own = try Sitting(.rhythm, #"{"autoRhythm":false,"rhythm":{"kind":"Polyrhythm","ratio":{"right":4,"left":3,"beats":1}}}"#)
        #expect(own.names == ["4 against 3"])
        let beat = own.reader.passages[0].piece.notes.filter { $0.key > 0 && $0.start < 480 }
        #expect([0, 1].map { staff in beat.filter { $0.staff == staff }.count } == [4, 3])
        #expect(try own.report("% right").hasPrefix("4 against 3: 100% right"))
    }

    /// On any key a rhythm has no key signature: whatever keys are chosen for the scales, it is one exercise. On notes it is one for each key.
    @Test(arguments: [("Any key", [7]), ("One note", [3, 9]), ("Scales", [3, 9])]) func tappedItIsOneExercise(_ on: String, _ keys: [Int]) throws {
        let settings = try Settings(saved: Data(#"{"rhythm":{"kind":"Polyrhythm","on":"\#(on)","keys":[9,3]}}"#.utf8))
        #expect(settings.rhythm.works.map(\.keys) == [keys])
    }

    /// Two polyrhythms in turns are an exercise of their own, with a speed of its own, for each second one; without the turns the second one changes nothing.
    @Test(arguments: [(true, 3), (false, 1)]) func inTurnsWithAnotherOne(_ switches: Bool, _ count: Int) {
        var own = Settings().rhythm
        (own.kind, own.switches) = (.against, switches)
        let names = [Ratio(right: 4, left: 3), Ratio(right: 2, left: 3), Ratio(right: 5, left: 4)].map { other in own.other = other; return own.works.map(\.id) }
        #expect(Set(names).count == count, "\(names)")
    }
    @Test func twoRhythmsOnScalesAreInTheKeyThatIsChosen() throws {
        let own = try Sitting(.rhythm, #"{"autoRhythm":false,"rhythm":{"kind":"Polyrhythm","on":"Scales","keys":[9]}}"#)
        #expect(own.reader.passages[0].piece.key.name == "D")
    }

    /// An echo: the app plays the rhythm, then it is the user's turn, with nothing of it on the page.
    @Test func echo() throws {
        let own = try Sitting(.rhythm, #"{"autoRhythm":false,"rhythm":{"kind":"Echo"}}"#), first = own.reader.passages[0], second = own.reader.passages[1]
        #expect(own.names == ["Echo"])
        #expect(own.reader.takesTurns)
        #expect(first.tapping?.isHeard == true && second.tapping?.isHeard == false)
        #expect(first.piece.notes.map(\.start) == second.piece.notes.map(\.start))
        #expect(second.secret == Set(second.piece.notes.indices))
        own.hand.go(Clock.now + 60) { own.reader.turn == .listen }
        #expect(own.reader.turn == .listen)
        own.hand.go(Clock.now + 60) { own.reader.turn == .play }
        #expect(own.player.performed.count == 1)
        #expect(own.reader.turn == .play && own.reader.playing == 1)
        #expect(try own.report("% right").contains(": 100% right"))
        #expect(own.reader.accuracy == 1)
    }

    /// A metre of one's own, on notes, with both hands.
    @Test func ownMetreOnNotes() throws {
        let own = try Sitting(.rhythm, #"{"autoRhythm":false,"rhythm":{"skills":["uneven"],"own":[{"groups":[3,2,3],"unit":8}],"metres":[{"groups":[3,2,3],"unit":8}],"on":"Five fingers","hands":"Both"}}"#), first = own.reader.passages[0]
        #expect(own.names == ["Eighths in twos and threes, both hands"])
        #expect(first.caption?.contains("8/8 (3+2+3)") == true)
        #expect(first.piece.bar == 1920 && first.tapping?.split == nil)
        #expect(first.beats.span(3) == 1920)
        let report = try own.report("% right")
        #expect(report.hasPrefix("Eighths in twos and threes, both hands: 100% right"))
    }

    /// A change in the middle of an exercise: one of the colours leaves it, another count-off lets it begin again whole, and by hand in place of the automatic mode another one comes, which is said.
    @Test func changedInTheMiddle() throws {
        let own = try Sitting(.rhythm, "{}"), reader = own.reader
        var settings = own.settings
        // The first round is one in free tempo; the one after it has the beat.
        try own.until { !$0.reader.passages[$0.reader.playing].isFree && $0.reader.count == nil }
        own.hand.go(Clock.now + 1)
        let number = reader.playing, exercise = reader.passages[number].piece.notes
        func plays() -> Bool { reader.phase == .playing && reader.playing == number && reader.passages[number].piece.notes.map(\.start) == exercise.map(\.start) }
        #expect(plays() && reader.report?.contains("the new settings") != true)
        settings.noteColors.toggle()
        reader.adopt(settings)
        #expect(plays() && reader.count == nil)
        // Six beats before it, and from its beginning.
        settings.countdown = 6
        reader.adopt(settings); own.hand.again()
        own.hand.go(Clock.now + 20) { reader.count == 1 }
        #expect(plays() && reader.count == 1 && reader.counted == 6 && reader.from == 0)
        #expect(reader.report?.contains("the new settings") != true)
        settings.autoRhythm = false
        reader.adopt(settings); own.hand.again()
        #expect(try #require(reader.report).contains("the new settings"))
        #expect(reader.passages[reader.playing].caption?.contains("Free tempo, round 1") == true)
        reader.stop()
    }
}
