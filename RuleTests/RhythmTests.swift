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
}
