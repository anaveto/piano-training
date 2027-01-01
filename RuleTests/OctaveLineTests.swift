import Foundation
import Testing

/// Music far above or below its staff has an octave line on the page, and only there.
@MainActor struct OctaveLineTests {
    init() { begin() }

    struct Bar: Sendable, CustomTestStringConvertible {
        let testDescription: String, staff: Int, notes: String, signs: [Int], places: [Int]
    }
    /// The signs 8 and 15, as they stand before the line.
    nonisolated private static let one = 0xE510, two = 0xE514
    nonisolated static let bars = [
        Bar(testDescription: "six ledger lines above", staff: 0, notes: "C7:4 D7:4 E7:4 F7:4", signs: [one], places: [12, 13, 14, 15]),
        Bar(testDescription: "the highest keys", staff: 0, notes: "C8:4 B7:4 A7:4 G7:4", signs: [two], places: [12, 11, 10, 9]),
        Bar(testDescription: "the lowest keys", staff: 1, notes: "C1:4 D1:4 E1:4 F1:4", signs: [one], places: [-4, -3, -2, -1]),
        Bar(testDescription: "four ledger lines above", staff: 0, notes: "G6:4 A6:4 G6:4 A6:4", signs: [one], places: [9, 10, 9, 10]),
        Bar(testDescription: "three ledger lines above", staff: 0, notes: "D6:4 E6:4 D6:4 E6:4", signs: [], places: [13, 14, 13, 14]),
        Bar(testDescription: "on the staff", staff: 0, notes: "E4:4 B4:4 F5:4 B4:4", signs: [], places: [0, 4, 8, 4]),
        Bar(testDescription: "one of two notes far above", staff: 0, notes: "C4+C7:1", signs: [], places: [-2, 19]),
    ]
    /// The signs of octave lines on the page, and where the notes of a staff stand: 0 is its lowest line, 1 the place above it.
    private func drawn(_ staff: Int, _ notes: String) throws -> (signs: [Int], places: [Int], keys: [Int]) {
        let piece = try sheet([(0, staff == 0 ? notes : "C5:1"), (1, staff == 0 ? "C3:1" : notes)]).engraved(theEngraver).piece, line = try #require(piece.lines.first)
        let heads = line.heads.filter { piece.notes[$0.note].staff == staff }.sorted { ($0.x, -$0.y) < ($1.x, -$1.y) }
        return (line.glyphs.map(\.code).filter { (0xE510...0xE51F).contains($0) }, heads.map { (line.staves[staff] + 4 * Engraver.space - $0.y) / (Engraver.space / 2) }, heads.map { piece.notes[$0.note].key })
    }

    /// Beyond the third ledger line the notes stand an octave nearer under a line, at the ends of the keyboard two; they are still the same keys. A note that would leave the staff on the other side keeps the whole chord where it is.
    @Test(arguments: bars) func notesFarFromTheStaffHaveALine(_ own: Bar) throws {
        let drawn = try drawn(own.staff, own.notes)
        #expect(drawn.signs == own.signs)
        #expect(drawn.places == own.places)
        #expect(drawn.keys == events(own.notes).flatMap { $0.pitches.map(\.key) })
    }

    /// For one note alone a line comes from the fifth ledger line on. `place`: of the second note.
    @Test(arguments: [("G6", [], 16), ("B6", [0xE510], 11)] as [(String, [Int], Int)]) func oneHighNoteAmongLowOnes(_ note: String, _ signs: [Int], _ place: Int) throws {
        let drawn = try drawn(0, "C5:4 \(note):4 C5:4 C5:4")
        #expect(drawn.signs == signs)
        #expect(drawn.places[1] == place)
    }
}
