import Foundation
import Testing

/// What a line of music is worth, engraved as in the app and played on a clock that the test moves.
@MainActor struct JudgingTests {
    init() { begin() }

    /// C D E F G F E D C, a quarter each; `change` is done to the E.
    private func percent(_ change: (Hit) -> [Hit]) throws -> Int {
        let line = sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:4 F4:4 E4:4 D4:4 | C4:1")])
        let own = Passage(try line.engraved(theEngraver, tolerant: true).piece, Settings(), tempo: 60, extract: ("x", "", 1))
        own.bars = line.begins; own.schedule(start: 100, tick: own.pace)
        play(own, exact(own).flatMap { $0.key == 64 && $0.on < 103 ? change($0) : [$0] })
        return Int((100 * own.score.points / Double(own.score.count)).rounded())
    }

    @Test func playedAsWritten() throws { #expect(try percent { [$0] } == 100) }

    /// Someone who leaves off before the end may have been called away. One chord that is missing is a mistake, also where there are only two.
    @Test(arguments: [(2, 1, false), (4, 1, false), (4, 2, true), (8, 1, false), (8, 2, true), (16, 3, false), (16, 4, true)]) func calledAway(_ chords: Int, _ missing: Int, _ isBrokenOff: Bool) throws {
        func line(_ bar: String) -> String { Array(repeating: bar, count: chords / 2).joined(separator: " | ") }
        let own = Passage(try sheet([(0, line("C5+E5:2 D5+F5:2")), (1, line("C3:2 G3:2"))]).engraved(theEngraver, tolerant: true).piece, Settings(), tempo: 60, extract: ("x", "", 1))
        own.schedule(start: 100, tick: own.pace)
        play(own, exact(own).filter { $0.on < 99 + 2 * Double(chords - missing) })
        #expect(own.isBrokenOff == isBrokenOff && !own.isClean)
    }

    /// A wrong key costs no more than the note left out, whenever the right one follows.
    @Test(arguments: [0.08, 0.12, 0.15, 0.2, 0.28, 0.35, 0.5]) func wrongKeyThenTheRightOne(after: Double) throws {
        let without = try percent { _ in [] }
        let corrected = try percent { [Hit(key: 63, on: $0.on, off: $0.on + after - 0.01), Hit(key: 64, on: $0.on + after, off: $0.off)] }
        #expect(without < 100)
        #expect((without..<100).contains(corrected))
    }

    /// A long note held on a little is right, and the rest after it too as long as half of it is heard: a dotted half of 1.5 s, a rest of half a second.
    @Test(arguments: [(0.0, Mark.right), (0.2, .right), (0.3, .wrong)]) func heldIntoAShortRest(_ over: Double, _ judged: Mark) throws {
        let line = sheet([(0, "C5:2. r:4 | D5:1")])
        let own = Passage(try line.engraved(theEngraver, tolerant: true).piece, Settings(), tempo: 120, extract: ("x", "", 1))
        own.bars = line.begins; own.schedule(start: 100, tick: own.pace)
        play(own, exact(own).map { $0.key == 72 ? Hit(key: 72, on: $0.on, off: 101.5 + over) : $0 })
        let note = try #require(own.piece.notes.firstIndex { $0.key == 72 }), rest = try #require(own.piece.notes.firstIndex { $0.key == 0 && $0.start == 3 * Piece.quarter })
        #expect(own.marks[note] == .right && own.marks[rest] == judged, "note \(own.marks[note].map { "\($0)" } ?? "none"), rest \(own.marks[rest].map { "\($0)" } ?? "none")")
    }

    /// What the app plays from the page is right when it is played so: every ornament that a score can name, and a sign above that names none.
    @Test(arguments: Sheet.ornaments + ["wavy-line", "wavy-line-end", "tremolo-1", "tremolo-2", "tremolo-3", "above sharp"]) func playedAsTheAppPlaysIt(_ sign: String) throws {
        var line = sheet([(0, "C5:2 D5:2 | E5:1")]); line.bars[0].voices[0].events[1].marks.insert(sign)
        let own = Passage(try line.engraved(theEngraver, tolerant: true).piece, Settings(), tempo: 60, extract: ("x", "", 1))
        own.bars = line.begins; own.schedule(start: 100, tick: own.pace)
        play(own, line.sounding(tempo: 60).map { Hit(key: $0.key, on: own.start + $0.on, off: own.start + $0.off - 0.01) })
        let note = try #require(own.piece.notes.indices.first { own.piece.notes[$0].key == 74 && own.piece.notes[$0].end > own.piece.notes[$0].start })
        #expect(own.marks[note] == .right && own.extras.isEmpty, "\(sign): \(own.marks[note].map { "\($0)" } ?? "none"), wrong keys \(own.extras.map(\.key))")
    }

    /// A grace note before the first beat is struck before the exercise begins: it is heard there.
    @Test func graceNoteBeforeTheFirstBeat() throws {
        let work = Work(id: Pieces.newID(), sheet: sheet([(0, "A4:8g G4:4 F4:4 E4:4 D4:4 | C4:1")]), source: .hand)
        Pieces.shared.save(work)
        let own = Sitting(.passages, with: Settings(), .init(id: work.id, bars: 0..<2, tempo: 60)), reader = own.reader
        own.hand.go(Clock.now + 60) { reader.phase == .stopped }
        let round = reader.passages[0]
        #expect(reader.phase == .stopped && own.hand.struck == [60, 62, 64, 65, 67, 69])
        #expect(round.extras.isEmpty && !round.marks.contains { $0 == .wrong || $0 == .off }, "\(round.reasons.map(\.info))")
    }

    /// An ornament that is left out and a wrong key after it are two mistakes; a wrong key in place of a grace note is one.
    @Test(arguments: [("trill-mark", 0.4, 2), ("mordent", 0.7, 2), ("grace", 0.4, 2), ("grace", -0.06, 1)]) func leftOutAndAWrongKey(_ sign: String, _ after: Double, _ mistakes: Int) throws {
        var line = sheet([(0, sign == "grace" ? "C5:4 E5:8g D5:4 E5:4 F5:4 | G5:1" : "C5:4 D5:4 E5:4 F5:4 | G5:1")])
        if sign != "grace" { line.bars[0].voices[0].events[1].marks.insert(sign) }
        func share(_ wrong: [Hit]) throws -> Double {
            let own = Passage(try line.engraved(theEngraver, tolerant: true).piece, Settings(), tempo: 60, extract: ("x", "", 1))
            own.bars = line.begins; own.schedule(start: 100, tick: own.pace)
            play(own, (exact(own, adorns: false) + wrong).sorted { $0.on < $1.on })
            return own.score.points / Double(own.score.count)
        }
        let one = try share([]), both = try share([Hit(key: 90, on: 101 + after, off: 101 + after + 0.05)])
        #expect(one < 1 && (mistakes == 1 ? abs(both - one) < 0.0001 : both < one - 0.0001), "\(one), \(both)")
    }
}
