import Foundation
import Testing

/// An exercise of Technique by its name: which scales have chords under each note, which of its notes are played by themselves when it goes wrong, and in which other ways it comes.
@MainActor struct DrillTests {
    init() { begin() }

    private let c = MusicKey(rawValue: 7)

    /// As the automatic mode has it. At 50 notes a minute a scale goes up and down one octave: 15 notes, and a triad has 7 positions.
    private func drill(_ group: String, variation: String? = nil) -> Drill { Drill(group, speed: 50, hand: nil, variation: variation) }

    // MARK: Locked hands

    /// Every second note makes a sixth chord and the others a diminished one: that is so in two scales alone.
    @Test func lockedHandsBelongToTheSixthDiminishedScales() {
        #expect(Material.all.filter { Drill.forms($0).contains(.locked) }.map(\.id) == ["sixthDiminished", "minorSixthDiminished"])
    }

    // MARK: A smaller part

    /// Of a scale four notes before and after the one that went wrong, of chords two; at both ends as many, all on one side.
    @Test(arguments: [("major:run", 0, 0..<9), ("major:run", 4, 0..<9), ("major:run", 7, 3..<12), ("major:run", 14, 6..<15), ("M:solid", 0, 0..<5), ("M:solid", 3, 1..<6), ("M:solid", 6, 2..<7)] as [(String, Int, Range<Int>)])
    func theNotesAroundTheOneThatWentWrong(_ group: String, _ place: Int, _ notes: Range<Int>) {
        #expect(drill(group).around(place, in: c) == notes)
    }

    /// What is held through a bar, leaps between two places and a bass over chord changes make sense only as a whole.
    @Test(arguments: ["major:held", "major:held5", "major:heldOctaves", "major:leap.1-1.12.t", "cadence:alberti"]) func whatHangsTogetherIsNotCut(_ group: String) {
        #expect(!drill(group).canBeCut && drill(group).around(4, in: c) == nil)
    }
    /// The left hand goes along: with chords of its own under the scale that is no part, with one hand alone it is.
    @Test(arguments: [(2, false), (1, true), (0, true)]) func oneHandAloneCanBeCut(_ hands: Int, _ isSo: Bool) {
        var own = drill("major:run", variation: "chord")
        own.hands = hands
        #expect(own.canBeCut == isSo)
    }
    /// The left hand holds whole notes under it.
    @Test(arguments: ["chord", "cadence"]) func aScaleOverHeldChordsIsNotCut(_ variation: String) { #expect(drill("major:run", variation: variation).around(7, in: c) == nil) }
    /// Nine notes of seven or of eleven would be nearly all of it.
    @Test(arguments: ["M:run", "majorPentatonic:run"]) func aShortOneIsNotCut(_ group: String) { #expect(drill(group).around(3, in: c) == nil) }

    // MARK: In another way

    /// Only what is a chord has a symbol by which it can be played, and a position behind which the other hand can stay: the sevenths on every step of a scale have neither.
    @Test(arguments: [("M:solid", true), ("M:broken", true), ("7:falling", true), ("m:outer", true), ("M:splitOuter", true), ("major:solid", false), ("major:broken", false), ("harmonic:solid", false), ("M:run", false), ("M:octaves", false)])
    func aChordComesByItsSymbol(_ group: String, _ isSo: Bool) {
        let all = Drill.variations(group)
        #expect(all.contains("symbol") == isSo && all.contains("behind") == isSo)
    }
}
