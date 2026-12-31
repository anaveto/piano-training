import Foundation
import Testing

/// "the a in the left hand must be played staccato because the right hand has the same note in the second half of the beat": a note whose key is struck again before its end is never too short. One whose key nobody needs is.
@MainActor struct LengthTests {
    init() { begin() }

    /// The left hand's A on the third beat, let go after so many seconds; everything else as written.
    private func color(_ line: Sheet, tempo: Int = 40, held: Double, at beat: Double = 2, hand: Int? = nil) throws -> Mark? {
        let piece = try line.engraved(theEngraver, tolerant: true).piece, own = Passage(piece, Settings(), tempo: tempo, hand: hand, extract: ("x", "", 1))
        own.schedule(start: 100, tick: own.pace)
        let on = Int(beat * Double(Piece.quarter)), note = try #require(piece.notes.indices.filter { piece.notes[$0].key == 69 && piece.notes[$0].start == on && piece.notes[$0].end > on && piece.notes[$0].touch != .ornament }.max { piece.notes[$0].staff < piece.notes[$1].staff })
        play(own, exact(own).map { abs($0.on - own.start - own.sounds(on) * own.tick) < 0.001 && $0.key == 69 ? Hit(key: 69, on: $0.on, off: $0.on + held) : $0 })
        return own.marks[note]
    }

    /// As in the Lullaby of Rachael Perkins: a quarter in the left hand, the same key as an eighth in the right one.
    private func lullaby(_ right: String = "A4") -> Sheet { sheet([(0, "E4:8 A4:8 C4:8 B4:8 B4:8 \(right):8 G4:4"), (1, "B3:4 E4:4 A4:4 B3:4")]) }

    /// Held for 155 of 1500 ms at 40, as on 31 December; at each tempo as short as a dot asks for, and as long as there is time.
    @Test(arguments: [10, 20, 40, 60, 80, 120, 208, 300], [0.05, 0.1, 0.25, 0.45]) func theOtherHandNeedsTheKey(_ tempo: Int, _ share: Double) throws {
        #expect(try color(lullaby(), tempo: tempo, held: share * 60 / Double(tempo)) == .right)
    }

    /// The left hand alone practises what both hands need.
    @Test(arguments: [0.155, 0.7, 1.45]) func oneHandAlone(_ held: Double) throws { #expect(try color(lullaby(), held: held, hand: 1) == .right) }

    /// Wherever else the key is struck before the end of the note: long and tied ones, another voice of the same hand, a small note, an ornament, a tremolo.
    @Test(arguments: ["half", "tied", "voice", "slur", "tenuto", "grace", "grace at its end", "trill", "tremolo"]) func whateverNeedsTheKey(_ what: String) throws {
        var line = switch what {
        case "half": sheet([(0, "C5:4 B4:4 C5:4 A4:4"), (1, "D3:4 F3:4 A4:2")])
        case "tied": sheet([(0, "C5:4 B4:4 C5:4 B4:4 | C5:4 A4:4 B4:2"), (1, "D3:4 F3:4 A4:2~ | A4:2 D3:2")])
        case "voice": sheet([(0, "C5:4 B4:4 C5:4 A4:4"), (0, "r:2 A4:2"), (1, "D3:1")])
        case "slur": sheet([(0, "C5:4 B4:4 C5:8 A4:8 B4:4"), (1, "D3:4( F3:4 A4:4 D3:4)")])
        case "tenuto": sheet([(0, "C5:4 B4:4 C5:8 A4:8 B4:4"), (1, "D3:4 F3:4 A4:4- D3:4")])
        case "grace": sheet([(0, "C5:4 B4:4 C5:4 A4:8g B4:4"), (1, "D3:4 F3:4 A4:2")])
        case "grace at its end": sheet([(0, "C5:4 B4:4 C5:4 A4:8g B4:4"), (1, "D3:4 F3:4 A4:4 D3:4")])
        default: sheet([(0, "C5:4 B4:4 C5:4 G4:4"), (1, "D3:4 F3:4 A4:2")])
        }
        if what == "trill" { line.bars[0].voices[0].events[3].marks.insert("trill-mark") }
        if what == "tremolo" {
            line = sheet([(0, "C5:2 F4:4 A4:4"), (1, "D3:4 F3:4 A4:2")])
            line.bars[0].voices[0].events[1].marks.insert("tremolo-to-3")
        }
        for held in [0.1, 0.3] { #expect(try color(line, held: held) == .right, "held for \(held) s") }
    }

    /// No key needs it, or only one at its end, for which the finger has 0.4 s: as strict as before.
    @Test(arguments: [("C5", 0.155, false), ("C5", 0.8, false), ("C5", 1.0, true), ("at its end", 0.155, false), ("at its end", 0.8, false), ("at its end", 1.15, true)]) func nobodyNeedsTheKey(_ right: String, _ held: Double, _ isGreen: Bool) throws {
        let line = right == "at its end" ? sheet([(0, "E4:8 A4:8 C4:8 B4:8 B4:8 C5:8 A4:4"), (1, "B3:4 E4:4 A4:4 B3:4")]) : lullaby(right)
        #expect(try color(line, held: held) == (isGreen ? .right : .off))
    }
}
