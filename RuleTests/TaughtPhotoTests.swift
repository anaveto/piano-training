import CoreGraphics
import Foundation
import Testing

/// What is read from photos and PDFs of music, held against books. Every expected value is written out from the source named beside it, never from the app's own code.
/// Wikipedia: en.wikipedia.org, by the name of the page. SMuFL: https://w3c-cg.github.io/smufl/latest/tables. MusicXML: https://www.w3.org/2021/06/musicxml40.
@MainActor struct TaughtPhotoTests {
    init() { begin() }

    // MARK: Signs in a PDF

    /// SMuFL, Articulation and Common ornaments: the code of each sign and its name. Their names in MusicXML: "strong-accent" for marcato, "detached-legato" for a line with a dot, "spiccato" for "a stroke articulation, as opposed to a dot or a wedge".
    /// Signs that are two in one are both. The sign of a tie into nothing, E4BA, is none of them.
    @Test(arguments: [(0xE4A0, "accent"), (0xE4A3, "staccato"), (0xE4A4, "tenuto"), (0xE4A7, "staccatissimo"), (0xE4A8, "staccatissimo"), (0xE4A9, "staccatissimo"), (0xE4AA, "spiccato"), (0xE4AB, "spiccato"), (0xE4AC, "strong-accent"), (0xE4AD, "strong-accent"),
                      (0xE4AE, "strong-accent staccato"), (0xE4B0, "accent staccato"), (0xE4B3, "detached-legato"), (0xE4B4, "accent tenuto"), (0xE4B6, "stress"), (0xE4B8, "unstress"), (0xE4BA, nil), (0xE4BD, "strong-accent tenuto"),
                      (0xE566, "trill-mark"), (0xE567, "turn"), (0xE568, "inverted-turn"), (0xE569, "inverted-turn"), (0xE56C, "inverted-mordent"), (0xE56D, "mordent")] as [(UInt32, String?)])
    func aSignOfTheCommonTable(_ code: UInt32, _ name: String?) throws {
        #expect(EngravedSign(font: "Leland", text: String(try #require(Unicode.Scalar(code))), name: nil) == name.map { .mark($0) } ?? .other)
    }

    /// Finale's manual, Maestro: "ALT+0217 Trill", code D9; the codes of Maestro, Petrucci and Opus in https://github.com/openmusx/smufl-mapping: 76 marcato below, 27 and AE staccatissimo; in the first two F8 and 3C a line with a dot, F9 an accent with one, AC a marcato with one.
    /// A program on a Mac writes the letter that this code has there: Ÿ for D9.
    @Test(arguments: [("\u{F0D9}", "trill-mark"), ("Ÿ", "trill-mark"), ("v", "strong-accent"), ("'", "staccatissimo"), ("\u{F0AE}", "staccatissimo"), ("\u{F0F8}", "detached-legato"), ("<", "detached-legato"), ("\u{F0F9}", "accent staccato"), ("\u{F0AC}", "strong-accent staccato"),
                      ("T", "turn"), ("m", "inverted-mordent"), ("M", "mordent")])
    func aSignOfAnOlderFont(_ text: String, _ name: String) { #expect(EngravedSign(font: "Maestro", text: text, name: nil) == .mark(name)) }

    /// LilyPond names its signs itself (mf/feta-scripts.mf): "reverse turn", "slashed turn", "marcato up", "staccatissimo/martellato down", "portato/tenuto with staccato".
    @Test(arguments: [("reverseturn", "inverted-turn"), ("slashturn", "inverted-turn"), ("turn", "turn"), ("umarcato", "strong-accent"), ("dmarcato", "strong-accent"), ("ustaccatissimo", "staccatissimo"), ("dstaccatissimo", "staccatissimo"),
                      ("uportato", "detached-legato"), ("dportato", "detached-legato")])
    func aSignOfLilyPond(_ sign: String, _ name: String) { #expect(EngravedSign(font: "Emmentaler-20", text: "x", name: "scripts.\(sign)") == .mark(name)) }

    /// SMuFL, Articulation: E4B0 is "Accent-staccato above". The note under it has both.
    @Test func oneSignForTwo() throws {
        var drawing = EngravedTests.Drawing(time: 1)
        drawing.note(120, 0, 5); drawing.note(120, 1, 4)
        drawing.sign(try #require(EngravedSign(font: "Leland", text: "\u{E4B0}", name: nil)), 120, 0, -3)
        #expect(drawing.system.bars[0].voices.first { $0.staff == 0 }?.events.first?.marks == ["accent", "staccato"])
    }

    // MARK: Five and seven in the time of a dotted beat

    /// Wikipedia, Tuplet: a quintuplet is five in the time of four "or, as a division of a dotted note in compound time, three"; five eighths last "a half note (or, in 3/8 or compound meters such as 6/8, 9/8, etc. time, a dotted quarter note)"; seven are 7 for 4, "or in compound meter 7 for 6".
    /// Five sixteenths that fill a dotted quarter, which holds six, are 5 for 6. With the number over the beam and without it; a dotted quarter stands after them, and under them one for each half of the bar.
    @Test(arguments: [(5, 1, true, 3), (5, 2, true, 6), (7, 2, true, 6), (5, 1, false, 3), (5, 2, false, 6), (7, 2, false, 6)]) func aGroupInSixEight(_ count: Int, _ beams: Int, _ isNumbered: Bool, _ normal: Int) {
        let system = group(count, beams, isNumbered, [6, 8]), events = system.bars[0].voices.first { $0.staff == 0 }?.events ?? []
        #expect(events.prefix(count).map { [$0.length.actual, $0.length.normal] } == Array(repeating: [count, normal], count: count) && events.count == count + 1)
        #expect(EngravedPage.ticks(system.bars[0]) == 1440 && system.doubts.isEmpty)
    }
    /// The same source: in 2/4 they last a half note, five in the time of four.
    @Test func aGroupInTwoFour() {
        let system = group(5, 1, true, [2, 4]), events = system.bars[0].voices.first { $0.staff == 0 }?.events ?? []
        #expect(events.map { [$0.length.actual, $0.length.normal] } == Array(repeating: [5, 4], count: 5) && EngravedPage.ticks(system.bars[0]) == 960 && system.doubts.isEmpty)
    }
    private func group(_ count: Int, _ beams: Int, _ isNumbered: Bool, _ time: [Int]) -> EngravedPage.System {
        var drawing = EngravedTests.Drawing(time: nil)
        for staff in 0...1 { for (digit, place) in zip(time, [2, 6]) { drawing.sign(.digit(digit), 85, staff, place) } }
        let last = 120 + 24 * Double(count - 1)
        for note in 0..<count { drawing.note(120 + 24 * Double(note), 0, 5) }
        for level in 0..<beams { drawing.beam(125.9, last + 5.9, 0, 5, level) }
        if isNumbered { drawing.ink.glyphs.append(EngravedInk.Glyph(font: "Leland", text: String(Unicode.Scalar(0xE880 + UInt32(count))!), name: nil, code: 0, at: CGPoint(x: (120 + last) / 2, y: drawing.y(0, 5) - 21.5), size: 20, width: 6, sign: .other)) }
        if time[1] == 8 { for (x, staff) in [(last + 80, 0), (120, 1), (last + 80, 1)] { drawing.note(x, staff, staff == 0 ? 5 : 4, dots: 1) } } else { drawing.note(120, 1, 4, 2) }
        return drawing.system
    }
}
