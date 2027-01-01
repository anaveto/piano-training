import Foundation
import Testing

/// Leaving notes out: which keys of a page count, and what becomes of the others.
@MainActor struct SparingTests {
    init() { begin() }

    /// A page of which the lowest note on the first beat of each bar counts, in free tempo: what the right hand has, and the left.
    private func page(_ right: String, _ left: String) throws -> Passage {
        let piece = try sheet([(0, right), (1, left)]).engraved(theEngraver, tolerant: true).piece
        let own = Passage(piece, Settings(), tempo: 60, extract: ("first:x", "", 1), spare: Spare(piece, .first))
        own.free()
        return own
    }

    /// F in both hands, twice. The tune's F was taken for the next bass note, which may lie in any octave, and all that came after it for wrong keys.
    @Test(arguments: [([77, 53], [0, 1920]), ([53, 77], [1920, 1920])]) func aNoteOfTheTuneIsNotTheNextBassNote(_ keys: [Int], _ waiting: [Int]) throws {
        let own = try page("F5:1 | F5:2 E5:2 | E5:1", "F3:1 | F3:1 | C3:1")
        for (number, (key, next)) in zip(keys + [53, 77, 76], waiting + [3840, 3840, 3840]).enumerated() {
            own.follow(key, at: Double(number), velocity: 64)
            #expect(own.extras.isEmpty && own.waiting == next, "key \(number + 1)")
        }
    }

    /// The same key stands between the two as a note that may be left out: struck once more it is the one that counts.
    @Test func theNextBassNoteIsNotOneThatWasLeftOut() throws {
        let own = try page("C5:1 | C5:1 | C5:1", "F3:4 C4:4 F3:4 C4:4 | F3:1 | C3:1")
        own.follow(53, at: 0, velocity: 64)
        #expect(own.waiting == 1920)
        own.follow(53, at: 1, velocity: 64)
        #expect(own.waiting == 3840 && own.extras.isEmpty)
    }
}
