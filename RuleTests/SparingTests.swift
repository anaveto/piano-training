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

    /// What may be left out and is played all the same is right between the last note that counted and the next one, as often as it stands there.
    @Test func whatIsPlayedAllTheSameTurnsGreen() throws {
        let own = try page("C5:1 | C5:1 | C5:1 | C5:1", "F3:4 C4:4 E4:4 C4:4 | G3:1 | F3:4 A3:4 C4:4 A3:4 | C3:1")
        func marks(_ key: Int) -> [Mark?] { own.piece.notes.indices.filter { own.piece.notes[$0].key == key }.map { own.marks[$0] } }
        own.follow(53, at: 0, velocity: 64)
        #expect((1...3).map { own.follow(60, at: Double($0), velocity: 64) } == [.right, .right, nil] && own.spared?.more == 2)
        #expect(marks(60) == [.right, .right, nil] && marks(64) == [nil])
        #expect(own.follow(57, at: 4, velocity: 64) == .wrong && own.follow(66, at: 5, velocity: 64) == .wrong && marks(57) == [nil, nil] && own.extras.map(\.key) == [57, 66])
    }

    /// The first bars are begun again, and the third one goes as the first: until it is certain where the hands are, no note turns green.
    @Test func whereThePlaceIsNotCertainNothingTurnsGreen() throws {
        let own = try page("C5:1 | C5:1 | C5:1 | C5:1 | C5:1", "F3:4 C4:4 F3:4 C4:4 | G3:4 D4:4 G3:4 D4:4 | F3:4 A3:4 C4:4 A3:4 | D3:4 C4:4 D3:4 C4:4 | C3:1")
        #expect([53, 53, 55, 53, 53, 55, 60].enumerated().map { own.follow($0.element, at: Double($0.offset), velocity: 64) } == [.right, .right, .right, .right, nil, nil, nil])
        #expect(own.piece.notes.indices.filter { own.piece.notes[$0].key == 60 }.allSatisfy { own.marks[$0] == nil })
    }
}
