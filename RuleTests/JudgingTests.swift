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

    /// A wrong key costs no more than the note left out, whenever the right one follows.
    @Test(arguments: [0.08, 0.12, 0.15, 0.2, 0.28, 0.35, 0.5]) func wrongKeyThenTheRightOne(after: Double) throws {
        let without = try percent { _ in [] }
        let corrected = try percent { [Hit(key: 63, on: $0.on, off: $0.on + after - 0.01), Hit(key: 64, on: $0.on + after, off: $0.off)] }
        #expect(without < 100)
        #expect((without..<100).contains(corrected))
    }
}
