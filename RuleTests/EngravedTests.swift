import CoreGraphics
import Foundation
import Testing

/// The notes of a PDF that a program for notes made, read from what it drew: bars of two staves, drawn here sign by sign as MuseScore places them.
@MainActor struct EngravedTests {
    init() { begin() }

    /// Two staves with spaces of 5 points. Places count down from the top line, one for each line and each space.
    struct Drawing {
        var ink = EngravedInk(nothing: ())
        let top: Double
        init(top: Double = 100, clefs: Bool = true, time: Int? = 4) {
            self.top = top
            for staff in 0...1 {
                for line in 0..<5 { stroke(50, y(staff, 2 * line), 500, y(staff, 2 * line)) }
                if clefs { sign(.clef(staff == 0 ? "G" : "F"), 53, staff, staff == 0 ? 6 : 2) }
                if let time { sign(.digit(time), 85, staff, 2); sign(.digit(4), 85, staff, 6) }
            }
            for x in [50.0, 500] { bar(x) }
        }
        func y(_ staff: Int, _ place: Int) -> Double { top + 60 * Double(staff) + 2.5 * Double(place) }
        mutating func stroke(_ x: Double, _ y: Double, _ toX: Double, _ toY: Double) { ink.strokes.append(EngravedInk.Stroke(from: CGPoint(x: x, y: y), to: CGPoint(x: toX, y: toY), width: 0.5)) }
        mutating func bar(_ x: Double) { stroke(x, y(0, 0), x, y(1, 8)) }
        mutating func sign(_ sign: EngravedSign, _ x: Double, _ staff: Int, _ place: Int) {
            ink.glyphs.append(EngravedInk.Glyph(font: "Leland", text: "\u{E000}", name: nil, code: 0, at: CGPoint(x: x, y: y(staff, place)), size: 20, width: 6, sign: sign))
        }
        /// A note with its stem and the ledger lines that lead to it.
        mutating func note(_ x: Double, _ staff: Int, _ place: Int, _ kind: Int = 4, up: Bool? = true, dots: Int = 0) {
            sign(.head(kind), x, staff, place)
            for line in stride(from: 10, through: place, by: 2) { stroke(x - 2, y(staff, line), x + 8, y(staff, line)) }
            if let up { stroke(up ? x + 5.9 : x + 0.25, y(staff, place) + (up ? -17.5 : 0), up ? x + 5.9 : x + 0.25, y(staff, place) + (up ? 0 : 17.5)) }
            if dots > 0 { sign(.dot, x + 8.4, staff, place - 1 + place % 2) }
        }
        /// So many beams over upright stems of notes on one place.
        mutating func beam(_ x: Double, _ toX: Double, _ staff: Int, _ place: Int, _ level: Int = 0) {
            let high = y(staff, place) - 17.5 + 3.75 * Double(level)
            ink.shapes.append(EngravedInk.Shape(points: [CGPoint(x: x, y: high), CGPoint(x: toX, y: high), CGPoint(x: toX, y: high + 2.5), CGPoint(x: x, y: high + 2.5)], isCurved: false, isFilled: true))
        }
        mutating func arc(_ x: Double, _ toX: Double, _ staff: Int, _ place: Int) {
            let low = y(staff, place) + 4
            ink.shapes.append(EngravedInk.Shape(points: [CGPoint(x: x, y: low), CGPoint(x: x + 4, y: low + 3), CGPoint(x: toX - 4, y: low + 3), CGPoint(x: toX, y: low)], isCurved: true, isFilled: true))
        }
        var system: EngravedPage.System { EngravedPage(ink).systems[0] }
    }
    private func upper(_ system: EngravedPage.System, _ bar: Int = 0) -> [Sheet.Voice] { system.bars[bar].voices.filter { $0.staff == 0 } }

    /// A tie runs from the right half of one head to the left half of the next, a slur from middle to middle.
    @Test(arguments: [(4.3, -1.2, true), (3.7, 2.5, true), (3.2, 3.2, false)]) func aTieOrASlur(from: Double, to: Double, isTie: Bool) throws {
        var drawing = Drawing()
        drawing.note(120, 0, 7, 2); drawing.note(300, 0, 7, 2); drawing.note(120, 1, 4, 1, up: nil)
        drawing.arc(120 + from, 300 + to, 0, 7)
        let first = try #require(upper(drawing.system).first?.events.first)
        #expect(first.pitches.map(\.isTied) == [isTie] && (first.slurs == nil) == isTie)
    }

    /// A note far below its staff may stand nearer to the next line of music: it is that of the staff whose ledger lines lead to it.
    @Test func aLowNoteBetweenTwoLines() {
        var drawing = Drawing()
        drawing.note(120, 0, 7, 1, up: nil); drawing.note(120, 1, 23, 1, up: nil)
        var below = Drawing(top: 240, time: nil)
        below.note(120, 0, 7, 1, up: nil); below.note(120, 1, 4, 1, up: nil)
        drawing.ink.glyphs += below.ink.glyphs; drawing.ink.strokes += below.ink.strokes
        let page = EngravedPage(drawing.ink)
        #expect(page.systems.map { $0.bars[0].voices.map { $0.events.flatMap(\.pitches).count } } == [[1, 1], [1, 1]])
    }

    /// The key stands behind the first clef, whether another one follows or not; a sharp far before its note, behind a bar line, is none.
    @Test(arguments: [false, true]) func theKeyBeforeAnotherClef(isTwice: Bool) {
        var drawing = Drawing(time: nil)
        for (number, places) in [(0, [0, 3, -1]), (1, [2, 5, 1])] {
            for (x, place) in zip([68.0, 73, 78], places) { drawing.sign(.accidental(1), x, number, place) }
            if isTwice { drawing.sign(.clef(number == 0 ? "G" : "F"), 90, number, number == 0 ? 6 : 2) }
            drawing.note(120, number, 4, 1, up: nil); drawing.note(330, number, 4, 1, up: nil)
        }
        drawing.bar(300); drawing.sign(.accidental(1), 317, 0, 4)
        let system = drawing.system
        #expect(system.sharps == 3 && system.bars.count == 2 && system.bars[1].sharps == nil)
        #expect(upper(system, 1)[0].events[0].pitches[0].alter == 1)
    }

    /// Beams of three that would make a bar too long are triplets without their number. Where no metre is written, and in an upbeat, they are what they look like.
    @Test(arguments: [(4, 4, 1920, 3), (nil, 4, 2880, 1), (4, 1, 720, 1)] as [(Int?, Int, Int, Int)]) func tripletsWithoutTheirNumber(time: Int?, beams: Int, ticks: Int, actual: Int) {
        var drawing = Drawing(time: time)
        for beam in 0..<beams {
            let x = 120 + 90 * Double(beam)
            for note in 0..<3 { drawing.note(x + 25 * Double(note), 0, 5) }
            drawing.beam(x + 5.9, x + 55.9, 0, 5)
            if time != nil { drawing.note(x, 1, 4, dots: beams > 1 ? 0 : 1) }
        }
        let system = drawing.system, events = upper(system)[0].events
        #expect(EngravedPage.ticks(system.bars[0]) == ticks && events.count == 3 * beams && events.allSatisfy { $0.length.actual == actual })
    }

    /// A rest at either end of two notes under a beam is one of the three, where the numbers are left out; between two such beams it goes with the first that has no rest yet, each time the page is read.
    @Test(arguments: ["nnn nnn rnn rnn", "nnn rnn rnn rnn", "rnn rnn rnn rnn", "nnr nnr nnr nnr", "nnr nnr nnn nnn", "rnn nnn nnr nnr"]) func aRestIsOneOfTheThree(_ line: String) {
        var drawing = Drawing(time: 4)
        for (beam, signs) in line.split(separator: " ").enumerated() {
            let x = 120 + 90 * Double(beam), notes = signs.indices.filter { signs[$0] == "n" }.map { x + 25 * Double(signs.distance(from: signs.startIndex, to: $0)) }
            for (place, sign) in signs.enumerated() { if sign == "n" { drawing.note(x + 25 * Double(place), 0, 5) } else { drawing.sign(.rest(8), x + 25 * Double(place), 0, 4) } }
            drawing.beam(notes[0] + 5.9, notes.last! + 5.9, 0, 5)
            drawing.note(x, 1, 4)
        }
        let system = drawing.system, events = upper(system)[0].events
        #expect(events.map { $0.pitches.isEmpty ? "r" : "n" }.joined() == line.replacing(" ", with: "") && events.allSatisfy { $0.length.ticks == 160 }, "\(events.map(\.length))")
        #expect(EngravedPage.ticks(system.bars[0]) == 1920 && system.doubts.isEmpty)
    }

    /// Where notes stand close, the dot behind the second one is not that of the first.
    @Test func theDotOfTheNextNote() {
        var drawing = Drawing(time: 2)
        for (x, dots) in [(120.0, 1), (160, 0), (168, 1), (210, 0)] { drawing.note(x, 0, 5, dots: dots) }
        for x in [120.0, 168] { drawing.beam(x + 5.9, x == 120 ? 165.9 : 215.9, 0, 5) }
        for x in [160.0, 210] { drawing.beam(x + 1.5, x + 5.9, 0, 5, 1) }
        drawing.note(120, 1, 4, 2)
        let system = drawing.system
        #expect(upper(system)[0].events.map(\.length.dots) == [1, 0, 1, 0] && system.doubts.isEmpty)
    }

    /// Two halves with beams between them that touch no stem sound for one half.
    @Test func aTremoloOfTwoNotes() {
        var drawing = Drawing(time: 2)
        drawing.note(120, 0, 5, 2); drawing.note(200, 0, 5, 2); drawing.note(120, 1, 4, 2)
        for level in 1...3 { drawing.beam(135, 190, 0, 5, level) }
        let system = drawing.system, events = upper(system)[0].events
        #expect(events.map(\.length.ticks) == [480, 480] && events[0].marks.contains("tremolo-to-3") && system.doubts.isEmpty)
    }

    /// A third voice on a staff is kept, not left out.
    @Test func threeVoicesOnAStaff() {
        var drawing = Drawing()
        for x in [120.0, 300] { drawing.note(x, 0, 1, 2) }
        for x in [120.0, 210, 300, 390] { drawing.note(x, 0, 9, up: false) }
        drawing.note(120, 0, 5, 1, up: nil); drawing.note(120, 1, 4, 1, up: nil)
        let system = drawing.system
        #expect(upper(system).map { $0.events.flatMap(\.pitches).count }.sorted() == [1, 2, 4] && system.doubts.isEmpty)
    }

    /// The edge of a beam that lies on a line of the staff cuts nothing off it.
    @Test func aStrokeOnALineOfTheStaff() {
        var drawing = Drawing()
        drawing.stroke(240, drawing.y(1, 4) - 0.04, 275, drawing.y(1, 4) - 0.04)
        for staff in 0...1 { drawing.note(120, staff, 4, 1, up: nil) }
        let page = EngravedPage(drawing.ink)
        #expect(page.systems.map(\.staves.count) == [2] && page.systems.first?.staves.map(\.left) == [50, 50])
    }

    /// Dots in the same two spaces of both staves are those of a repeat only beside its thick line, which LilyPond draws as an area.
    @Test(arguments: [false, true]) func dotsOfChordsAndOfARepeat(isRepeat: Bool) {
        var drawing = Drawing(time: 3)
        for staff in 0...1 {
            for place in [3, 5] { drawing.note(120, staff, place, 2, up: place == 5 ? nil : true, dots: isRepeat ? 0 : 1) }
            if isRepeat { for place in [3, 5] { drawing.sign(.dot, 128.4, staff, place) } }
        }
        if isRepeat {
            drawing.bar(132)
            let (high, low) = (drawing.y(0, 0), drawing.y(1, 8))
            drawing.ink.shapes.append(EngravedInk.Shape(points: [CGPoint(x: 134, y: high), CGPoint(x: 137, y: high), CGPoint(x: 137, y: low), CGPoint(x: 134, y: low)], isCurved: false, isFilled: true))
            for staff in 0...1 { drawing.note(180, staff, 4, 2, dots: 1) }
        }
        let system = drawing.system
        #expect(upper(system)[0].events.map(\.length.dots) == [isRepeat ? 0 : 1] && (system.bars[0].closes != nil) == isRepeat)
    }

    /// LilyPond says what a sign is; up to version 2.12 it counts sharps and flats in quarters of a tone. One that is not known makes its bar doubtful.
    @Test func signsOfLilyPond() {
        let names = ["accidentals.sharp", "accidentals.flat", "accidentals.natural", "accidentals.2", "accidentals.M2", "accidentals.0", "accidentals.4", "accidentals.M4"]
        #expect(names.map { EngravedSign(font: "Emmentaler-20", text: "x", name: $0) } == [1, -1, 0, 1, -1, 0, 2, -2].map { .accidental($0) })
        var drawing = Drawing()
        for staff in 0...1 { drawing.note(120, staff, 4, 1, up: nil) }
        drawing.ink.glyphs.append(EngravedInk.Glyph(font: "Emmentaler-20", text: "x", name: "accidentals.M1", code: 0, at: CGPoint(x: 112, y: drawing.y(0, 4)), size: 20, width: 4, sign: .other))
        #expect(drawing.system.doubts.map(\.bar) == [0])
    }

    /// A flat may reach back over the bar line before its note; one that stands whole before the line is not that note's.
    @Test(arguments: [(298.0, -1), (290, 0)]) func aFlatOnTheBarLine(x: Double, alter: Int) {
        var drawing = Drawing()
        for staff in 0...1 { for x in [120.0, 306] { drawing.note(x, staff, 4, 1, up: nil) } }
        drawing.bar(300); drawing.sign(.accidental(-1), x, 0, 4)
        #expect(upper(drawing.system, 1)[0].events[0].pitches[0].alter == alter)
        #expect(drawing.system.doubts.map(\.bar) == (alter == 0 ? [0] : []))
    }

    /// The flat of a line's first note may stand far to its left, beside that of a higher note; a flat that no note has makes its bar doubtful, one at a turn does not.
    @Test(arguments: [(107.5, 5, -1, false), (107.5, 1, 0, true), (120, -3, 0, false)]) func aFlatWithItsNoteOrWithout(x: Double, place: Int, alter: Int, isDoubtful: Bool) {
        var drawing = Drawing()
        for staff in 0...1 { drawing.note(120, staff, 5, 1, up: nil) }
        drawing.sign(.accidental(-1), x, 0, place)
        if place < 0 { drawing.sign(.mark("turn"), 119, 0, -6) }
        #expect(upper(drawing.system)[0].events[0].pitches.map(\.alter) == [alter] && drawing.system.doubts.map(\.bar) == (isDoubtful ? [0] : []))
    }

    /// A rest is one of three, too.
    @Test func aTripletThatBeginsWithARest() {
        var drawing = Drawing(time: 2)
        drawing.sign(.rest(8), 120, 0, 4)
        for x in [145.0, 170, 210, 235, 260] { drawing.note(x, 0, 5) }
        drawing.beam(150.9, 175.9, 0, 5); drawing.beam(215.9, 265.9, 0, 5)
        for x in [120.0, 210] { drawing.note(x, 1, 4) }
        let system = drawing.system
        #expect(EngravedPage.ticks(system.bars[0]) == 960 && upper(system)[0].events.count == 6 && upper(system)[0].events.allSatisfy { $0.length.actual == 3 })
    }

    /// Where a clef at the end of a line leaves no room for the first half of a tie, the second half tells of it.
    @Test func aTieWithoutItsFirstHalf() {
        var drawing = Drawing()
        for staff in 0...1 { drawing.note(120, staff, 4, 1, up: nil) }
        var below = Drawing(top: 260, time: nil)
        for staff in 0...1 { below.note(120, staff, 4, 1, up: nil) }
        below.arc(108, 121, 0, 4)
        drawing.ink.glyphs += below.ink.glyphs; drawing.ink.strokes += below.ink.strokes; drawing.ink.shapes += below.ink.shapes
        let sheet = EngravedPage.sheet(EngravedPage(drawing.ink).systems)
        #expect(sheet.bars.map { $0.voices.map { $0.events.flatMap(\.pitches).map(\.isTied) } } == [[[true], [false]], [[false], [false]]])
    }

    /// A slur over the end of a line is one slur where both of its halves are on the page. A half without the other one is left out: no slur begins without an end. `out`, `comes`: the halves at the end of the first line and at the beginning of the second, true for one over the notes.
    @Test(arguments: [([false], [false], 1), ([true], [true], 1), ([false], [], 0), ([], [false], 0), ([true], [false], 0), ([true, false], [false], 1), ([true, false], [true, false], 2)] as [([Bool], [Bool], Int)])
    func aSlurOverTheEndOfALine(_ out: [Bool], _ comes: [Bool], _ whole: Int) {
        func line(_ top: Double, _ time: Int?, _ halves: [Bool], _ from: Double, _ to: Double) -> Drawing {
            var drawing = Drawing(top: top, time: time)
            for x in [120.0, 300] { drawing.note(x, 0, 4, 2) }
            drawing.note(120, 1, 4, 1, up: nil)
            for isOver in halves {
                let way = isOver ? -1.0 : 1, end = drawing.y(0, 4) + 4 * way
                drawing.ink.shapes.append(EngravedInk.Shape(points: [CGPoint(x: from, y: end), CGPoint(x: from + 4, y: end + 3 * way), CGPoint(x: to - 4, y: end + 3 * way), CGPoint(x: to, y: end)], isCurved: true, isFilled: true))
            }
            return drawing
        }
        var page = line(100, 4, out, 123.5, 500).ink
        let below = line(260, nil, comes, 108, 303.5).ink
        page.glyphs += below.glyphs; page.strokes += below.strokes; page.shapes += below.shapes
        let ends = EngravedPage.sheet(EngravedPage(page).systems).bars.flatMap(\.voices).flatMap(\.events).flatMap { $0.slurs ?? [] }
        #expect(ends.filter(\.begins).count == whole)
        #expect(Set(ends.filter(\.begins).map(\.id)) == Set(ends.filter { !$0.begins }.map(\.id)))
    }

    /// One head with a stem up and a stem down is a note of both voices, however short the stems are.
    @Test(arguments: [7, 17.5]) func aHeadWithTwoStems(_ length: Double) {
        var drawing = Drawing(time: 1)
        drawing.note(120, 0, 4, up: nil); drawing.note(120, 1, 4)
        let y = drawing.y(0, 4)
        drawing.stroke(125.9, y - length, 125.9, y); drawing.stroke(120.25, y, 120.25, y + length)
        let system = drawing.system
        #expect(upper(system).map { $0.events.map { $0.pitches.map(\.key) } } == [[[71]], [[71]]])
        #expect(system.doubts.isEmpty)
    }

    /// Two voices that cross, an octave apart: each stem ends at the head of the other voice, and that one is none of its notes.
    @Test func stemsThatEndAtTheNotesOfTheOtherVoice() {
        var drawing = Drawing(time: 1)
        drawing.note(120, 0, 2, up: false); drawing.note(120, 0, 9); drawing.note(120, 1, 4)
        #expect(Set(upper(drawing.system).map { $0.events.map { $0.pitches.map(\.key) } }) == [[[62]], [[74]]])
    }

    /// An eighth and a sixteenth under one beam, twice in the time of a quarter note: triplets without their number, a longer note and a shorter one in each.
    @Test func tripletsOfALongAndAShortNote() {
        var drawing = Drawing(time: 1)
        for x in [120.0, 145, 210, 235] { drawing.note(x, 0, 5) }
        for x in [125.9, 215.9] { drawing.beam(x, x + 25, 0, 5); drawing.beam(x + 20.6, x + 25, 0, 5, 1) }
        drawing.note(120, 1, 4)
        let system = drawing.system, events = upper(system).flatMap(\.events)
        #expect(events.map(\.length.type) == [8, 16, 8, 16])
        #expect(events.allSatisfy { $0.length.actual == 3 && $0.length.normal == 2 })
        #expect(EngravedPage.ticks(system.bars[0]) == 480 && system.doubts.isEmpty)
    }

    /// Some printers' programs draw each letter twice, its area and its edge: the word is read once. `again`: how and where it is written a second time; 1 is the edge, 3 is not seen.
    @Test(arguments: [("1 Tr 100 700", ["Menuet"]), ("0 Tr 100 670", ["Menuet", "Menuet"]), ("3 Tr 100 670", ["Menuet"])]) func wordsThatAreDrawnTwice(_ again: String, _ words: [String]) throws {
        let commands = "BT /F1 20 Tf 0 Tr 100 700 Td (Menuet) Tj ET BT /F1 20 Tf \(again) Td (Menuet) Tj ET"
        let file = """
        %PDF-1.4
        1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj
        2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj
        3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 600 800]/Contents 4 0 R/Resources<</Font<</F1 5 0 R>>>>>>endobj
        4 0 obj<</Length \(commands.utf8.count)>>stream
        \(commands)
        endstream endobj
        5 0 obj<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>endobj
        trailer<</Root 1 0 R>>
        """
        let document = try #require(CGDataProvider(data: Data(file.utf8) as CFData).flatMap(CGPDFDocument.init))
        #expect(EngravedPage(EngravedInk(try #require(document.page(at: 1)))).lines.map(\.text) == words)
    }

    /// Some programs give a form no fonts and forms of its own: then it uses those of what it stands in, the page or another form. Its own go before them.
    @Test(arguments: [("/Out Do", ["Helvetica"]), ("/Own Do", ["Courier"]), ("/Both Do", ["Helvetica"]), ("/Deep Do", ["Times-Roman", "Times-Roman"])]) func aFormWithoutItsFonts(_ page: String, _ fonts: [String]) throws {
        let about = "/Type/XObject/Subtype/Form/BBox[0 0 600 800]", word = "BT /F1 20 Tf 100 700 Td (Menuet) Tj ET"
        func font(_ name: String) -> String { "<</Type/Font/Subtype/Type1/BaseFont/\(name)>>" }
        let data = PdfFile.data([page], fonts: ["F1": font("Helvetica")], more: [
            20: PdfFile.stream(word, about), 21: PdfFile.stream(word, about + "/Resources<</Font<</F1 \(font("Courier"))>>>>"), 22: PdfFile.stream("/Out Do", about),
            23: PdfFile.stream(word + " 1 0 0 1 0 -50 cm /Out Do", about + "/Resources<</Font<</F1 \(font("Times-Roman"))>>/XObject<</Out 20 0 R>>>>")
        ], resources: "/XObject<</Out 20 0 R/Own 21 0 R/Both 22 0 R/Deep 23 0 R>>")
        let lines = EngravedPage(EngravedInk(try #require(PdfFile.document(data)?.page(at: 1)))).lines
        #expect(lines.map(\.text) == fonts.map { _ in "Menuet" } && lines.map(\.font) == fonts)
    }

    // MARK: Pages as a printer sets them

    private func sheet(_ leaf: PrintedLines) -> Sheet { EngravedPage.sheet(EngravedPage(leaf.ink).systems) }
    private func events(_ leaf: PrintedLines, _ staff: Int = 0, bar: Int = 0) -> [Sheet.Event] { sheet(leaf).bars[bar].voices.filter { $0.staff == staff }.flatMap(\.events) }
    private func keys(_ events: [Sheet.Event]) -> [[Int]] { events.map { $0.pitches.map(\.key) } }
    private func doubts(_ leaf: PrintedLines) -> [String] { EngravedPage(leaf.ink).systems.flatMap(\.doubts).map(\.text) }

    /// A bar in which both hands rest is as long as its metre, and nothing about it is doubtful.
    @Test(arguments: [("2/4", "2", "D5"), ("3/4", "2.", "D5"), ("4/4", "1", "D5"), ("6/4", "1.", "D5"), ("3/1", "1", "D5:1 D5:1 D5")]) func aBarOfRestsIsAsLongAsItsMetre(_ time: String, _ length: String, _ notes: String) throws {
        let leaf = PrintedLines.made(time: time, [(0, nil, "\(notes):\(length)||\(notes):\(length)"), (1, nil, "\(notes.replacing("5", with: "3")):\(length)||\(notes.replacing("5", with: "3")):\(length)")])
        let pieces = EngravedPiece.all(try #require(PdfFile.document(PdfFile.data([leaf.ink]))), [0]), piece = try #require(pieces.first)
        #expect(piece.sheet.bars.map(\.ticks) == [nil, nil, nil] && piece.sheet.excess(1) == 0)
        #expect(piece.sheet.bars[1].voices.map { $0.events.map(\.length.type) } == [[0], [0]] && piece.doubts.isEmpty)
    }

    /// Where one hand rests in an upbeat, its rest is as long as the note of the other.
    @Test func aRestOfTheBarInAnUpbeat() {
        #expect(sheet(PrintedLines.made([(0, nil, "G4:4 | C5:1"), (1, nil, " | C3:1")])).bars.map(\.ticks) == [480, nil])
    }

    /// Whole rests one after the other in a long bar are what they look like.
    @Test func wholeRestsInALongBar() {
        var leaf = PrintedLines(time: "4/2")
        for staff in 0...1 { for x in [120.0, 300] { leaf.sign(.rest(1), x, staff, 2) } }
        #expect(sheet(leaf).bars[0].voices.map { $0.events.map(\.length.type) } == [[1, 1], [1, 1]])
    }

    /// The highest notes of a piano stand up to nine ledger lines over the staff: each is read.
    @Test(arguments: [(-15, 103), (-16, 105), (-17, 107), (-18, 108)]) func aNoteFarAboveItsStaff(_ place: Int, _ key: Int) {
        var leaf = PrintedLines()
        leaf.note(120, 0, place, kind: 1, up: nil); leaf.note(120, 1, 4, kind: 1, up: nil)
        #expect(keys(events(leaf)) == [[key]] && doubts(leaf).isEmpty)
    }

    /// The note of a tempo mark high over the staff has no ledger lines: it is none of the music.
    @Test func theNoteOfATempoFarAbove() {
        var leaf = PrintedLines()
        for staff in 0...1 { leaf.note(120, staff, 4, kind: 1, up: nil) }
        leaf.sign(.head(4), 120, 0, -18, size: 0.7); leaf.stroke(124, leaf.y(0, -18), 124, leaf.y(0, -18) - 12)
        #expect(keys(events(leaf)) == [[71]] && doubts(leaf).isEmpty)
    }

    /// Small notes are small beside the others, however many they are; `em`: in some files the signs of the font are not as large as the staff is high.
    @Test(arguments: [(1, 1), (3, 1), (9, 1), (1, 0.6)]) func moreSmallNotesThanOthers(_ count: Int, em: Double) {
        var leaf = PrintedLines()
        for number in 0..<count { leaf.note(110 + 11 * Double(number), 0, 5, size: 0.6, flags: 1) }
        leaf.note(220, 0, 4, kind: 1, up: nil); leaf.note(220, 1, 4, kind: 1, up: nil)
        for index in leaf.ink.glyphs.indices { leaf.ink.glyphs[index].size *= em }
        #expect(events(leaf).map(\.isGrace) == Array(repeating: true, count: count) + [false])
        #expect(events(leaf).last?.length.type == 1 && sheet(leaf).bars[0].ticks == nil && doubts(leaf).isEmpty)
    }

    /// Small notes come one after the other as they are printed, not from the highest to the lowest.
    @Test(arguments: [([6, 3], [67, 72]), ([3, 6], [72, 67]), ([5, 2, 7], [69, 74, 65])]) func smallNotesInTheirOrder(_ places: [Int], _ expected: [Int]) {
        var leaf = PrintedLines()
        for (number, place) in places.enumerated() { leaf.note(110 + 11 * Double(number), 0, place, size: 0.6, flags: 1) }
        leaf.note(220, 0, 4, kind: 1, up: nil); leaf.note(220, 1, 4, kind: 1, up: nil)
        #expect(keys(events(leaf)) == (expected + [71]).map { [$0] })
    }

    /// Two voices that cross, an octave apart, each with its own stem: the one ends at the head of the other. `by`: so far the head of the lower voice stands to the right of the other one.
    @Test(arguments: [-6.5, 0, 3.9, 5.2, 6.5, 7.8]) func voicesThatCrossByAnOctave(by: Double) {
        var leaf = PrintedLines(time: "2/4")
        leaf.note(140, 1, 4, kind: 2); leaf.note(140, 0, 9, kind: 2); leaf.note(140 + by, 0, 2, kind: 2, up: false)
        let own = sheet(leaf).bars[0]
        #expect(Set(own.voices.filter { $0.staff == 0 }.map { keys($0.events) }) == [[[62]], [[74]]] && own.ticks == nil && doubts(leaf).isEmpty)
    }

    /// One stroke from the right of a head up to the left of another is the stem of both.
    @Test func oneStemOfTwoVoices() {
        var leaf = PrintedLines(time: "2/4")
        leaf.note(140, 1, 4, kind: 2); leaf.note(140, 0, 9, kind: 2); leaf.note(145.65, 0, 2, kind: 2, up: nil)
        #expect(Set(sheet(leaf).bars[0].voices.filter { $0.staff == 0 }.map { keys($0.events) }) == [[[62]], [[74]]])
    }

    /// An octave line ends with its last dash, also where it stands so close that a line of the staff or a ledger line behind it is as near: the note behind it sounds as written.
    /// `foot`: of the letters, `dash`: the height of the dashes.
    @Test(arguments: [("8va", 78.0, 76.0, 0, [69, 83, 84, 74]), ("8va", 98, 96, 0, [69, 83, 84, 74]), ("8vb", 131, 129, 0, [69, 59, 60, 74]), ("8vb", 201, 199, 1, [36, 24, 24, 36]), ("8vb", 202, 200, 1, [36, 24, 24, 36])])
    func anOctaveLineEndsWithItsDashes(_ text: String, _ foot: Double, _ dash: Double, _ staff: Int, _ expected: [Int]) {
        var leaf = PrintedLines()
        for (number, x) in [120.0, 210, 300, 330].enumerated() { leaf.note(x, 0, [5, 4, 3, 2][number]); leaf.note(x, 1, 12) }
        leaf.word(text, 190, foot, size: 8)
        for x in stride(from: 207.0, to: 315, by: 8) { leaf.stroke(x, dash, min(315, x + 4), dash) }
        #expect(keys(events(leaf, staff)) == expected.map { [$0] } && doubts(leaf).isEmpty)
    }

    /// An octave line ends at its hook: the note before is under it, the one behind is not, however close it stands.
    @Test(arguments: [(315, 314), (315, 317), (315, 330), (306.5, 330)]) func anOctaveLineEndsAtItsHook(_ hook: Double, _ next: Double) {
        var leaf = PrintedLines()
        for (number, x) in [120, 210, 300, next].enumerated() { leaf.note(x, 0, [5, 4, 3, 2][number]) }
        leaf.note(120, 1, 4, kind: 1, up: nil); leaf.word("8va", 190, 80, size: 8)
        for x in stride(from: 207.0, to: hook, by: 8) { leaf.stroke(x, 77, min(hook, x + 4), 77) }
        leaf.stroke(hook - 2, 77, hook, 77); leaf.stroke(hook, 77, hook, 83)
        #expect(keys(events(leaf)) == [[69], [83], [84], [74]] && doubts(leaf).isEmpty)
    }

    /// A slur between two notes far apart in height and close beside each other is steeper than it is wide. Its curve stands at a right angle to the line from end to end, `high` above it or below.
    @Test(arguments: [(9, -3, 20.0, 4.0), (-3, 9, 20, 4), (9, -3, 12, 10), (-3, 9, 12, -10), (12, -5, 9, -4), (5, 4, 60, 4)]) func aSteepSlur(_ from: Int, _ to: Int, _ wide: Double, _ high: Double) {
        var leaf = PrintedLines(time: "2/4")
        leaf.note(120, 1, 4, kind: 2); leaf.note(120, 0, from); leaf.note(120 + wide, 0, to)
        let side = high > 0 ? -5.0 : 5, start = CGPoint(x: 123.5, y: leaf.y(0, Double(from)) + side), end = CGPoint(x: 123.5 + wide, y: leaf.y(0, Double(to)) + side), long = hypot(end.x - start.x, end.y - start.y)
        func point(_ share: Double, _ up: Double) -> CGPoint { CGPoint(x: start.x + share * (end.x - start.x) + up * (end.y - start.y) / long, y: start.y + share * (end.y - start.y) - up * (end.x - start.x) / long) }
        for isFilled in [true, false] { leaf.ink.shapes.append(.init(points: [start, point(0.25, high + 1), point(0.75, high + 1), end, point(0.75, high - 1), point(0.25, high - 1), start], isCurved: true, isFilled: isFilled)) }
        #expect(events(leaf).map { ($0.slurs ?? []).map(\.begins) } == [[true], [false]] && doubts(leaf).isEmpty)
    }

    /// The brace before two staves and the brackets around a note are no slurs.
    @Test func aBraceAndBrackets() {
        var leaf = PrintedLines(time: "2/4")
        leaf.note(120, 1, 4, kind: 2); leaf.note(120, 0, 5); leaf.note(132, 0, 3)
        func curve(_ points: [(Double, Double)]) { leaf.ink.shapes.append(.init(points: points.map { CGPoint(x: $0.0, y: $0.1) }, isCurved: true, isFilled: true)) }
        curve([(48, 100), (41, 110), (48, 130), (41, 140), (48, 150), (41, 170), (48, 180), (44, 170), (50, 150), (43, 140), (50, 130), (44, 110), (48, 100)])
        for (x, way) in [(118.0, -1.0), (128, 1)] { let y = leaf.y(0, 5); curve([(x, y - 6), (x + 3 * way, y - 2), (x + 3 * way, y + 2), (x, y + 6), (x + 2 * way, y + 2), (x + 2 * way, y - 2), (x, y - 6)]) }
        #expect(events(leaf).allSatisfy { $0.slurs == nil } && doubts(leaf).isEmpty)
    }

    /// The number of a triplet is no finger, whatever its size; the finger over its first note stays.
    @Test(arguments: [8.0, 10, 12, 14, 16]) func theNumberOfATriplet(size: Double) {
        var leaf = PrintedLines(time: "2/4")
        leaf.note(120, 1, 4, kind: 2); leaf.note(300, 0, 5)
        for x in [120.0, 150, 180] { leaf.note(x, 0, 5) }
        leaf.beam(125.9, 185.9, leaf.y(0, 5) - 17.5)
        leaf.word("3", 154, leaf.y(0, 5) - 21, size: size, font: "Edwin-Italic"); leaf.word("2", 121, 76, size: 8)
        #expect(events(leaf).map(\.length.actual) == [3, 3, 3, 1] && events(leaf).map { $0.pitches[0].finger } == ["2", nil, nil, nil])
    }

    /// Notes close beside each other have each the number over it, wherever on the page they stand.
    @Test(arguments: [7.5, 8.5, 9.5], [120.0, 122, 124, 126, 128]) func theFingersOfNeighbours(apart: Double, from: Double) {
        var leaf = PrintedLines(time: "3/4")
        leaf.note(from, 1, 4, kind: 2, dots: 1)
        for (number, place) in [8, 4, 1].enumerated() { leaf.note(from + apart * Double(number), 0, place, up: false); leaf.word(["1", "2", "4"][number], from + apart * Double(number) + 1, 90, size: 8) }
        #expect(events(leaf).map { $0.pitches[0].finger } == ["1", "2", "4"])
    }

    /// The numbers over a second stand one above the other, and the upper one is that of the higher note.
    @Test(arguments: [120.0, 122, 124, 126, 128]) func theFingersOfASecond(from: Double) {
        var leaf = PrintedLines(time: "2/4")
        leaf.note(from, 1, 4, kind: 2); leaf.note(from, 0, [5, 4], kind: 2)
        leaf.word("2", from + 1, 82, size: 8); leaf.word("1", from + 1, 91, size: 8)
        #expect(events(leaf).map { $0.pitches.sorted { $0.key < $1.key }.map(\.finger) } == [["1", "2"]])
    }

    /// A page of a damaged file that has no commands, or whose fonts are not found, holds no music, and the app goes on.
    @Test(arguments: [("/Contents", "/Contents", 1), ("/Contents", "/Cantents", 0), ("/Font<<", "/Fant<<", 0)]) func aDamagedFile(_ old: String, _ new: String, _ expected: Int) throws {
        var leaf = PrintedLines()
        for x in [120.0, 210, 300, 390] { leaf.note(x, 0, 4) }
        leaf.note(120, 1, 4, kind: 1, up: nil); leaf.bar(480)
        let data = Data(String(decoding: PdfFile.data([leaf.ink]), as: UTF8.self).replacingOccurrences(of: old, with: new).utf8)
        let file = try #require(CGDataProvider(data: data as CFData).flatMap { CGPDFDocument($0) })
        #expect(EngravedPiece.all(file, [0]).count == expected)
    }

    /// A pedal sign that stands on a bar line, or between two strokes of one, is that of the next note; one before the line is that of the bar which ends there.
    @Test(arguments: [(296.0, [[1920], []]), (300, [[], [0]]), (301.5, [[], [0]]), (303, [[], [0]]), (310, [[], [0]])] as [(x: Double, ticks: [[Int]])], [true, false]) func aPedalAtTheBarLine(_ place: (x: Double, ticks: [[Int]]), isDown: Bool) {
        var leaf = PrintedLines()
        for staff in 0...1 { for x in [120.0, 320] { leaf.note(x, staff, 4, kind: 1, up: nil) } }
        leaf.bar(300); leaf.bar(303); leaf.sign(.pedal(isDown: isDown), place.x, 1, 16)
        let signs = sheet(leaf).bars.map { $0.signs ?? [] }
        #expect(signs.map { $0.map(\.tick) } == place.ticks && signs.joined().map(\.name) == [isDown ? "pedal start" : "pedal stop"])
    }

    /// A dot over a rest is that of the note in its place in the other voice, or none of this staff: the lower hand's notes have theirs between the staves.
    @Test func aDotIsNoRests() {
        var leaf = PrintedLines(time: "2/4")
        leaf.sign(.rest(1), 120, 0, 2); leaf.note(120, 1, 4, kind: 2); leaf.sign(.mark("staccato"), 121, 0, 13)
        #expect(events(leaf).map(\.marks) == [[]])
        var two = PrintedLines(time: "2/4")
        two.sign(.rest(4), 120, 0, -1); two.note(220, 0, 1); two.note(120, 0, 7, kind: 2, up: false); two.note(120, 1, 4, kind: 2); two.sign(.mark("staccato"), 121, 0, -5)
        let marked = sheet(two).bars[0].voices.flatMap(\.events).filter { !$0.marks.isEmpty }
        #expect(keys(marked) == [[65]] && marked.map(\.marks) == [["staccato"]])
    }

    /// A fermata over the rest of a whole bar is kept, and it is that of its own staff.
    @Test(arguments: [0, 1]) func aFermataOverARestOfTheBar(staff: Int) {
        var leaf = PrintedLines()
        for staff in 0...1 { leaf.sign(.rest(1), 260, staff, 2) }
        leaf.sign(.fermata(isAbove: true), 260, staff, -3)
        #expect(events(leaf, staff).map(\.marks) == [["fermata"]] && events(leaf, 1 - staff).map(\.marks) == [[]])
    }

    /// Two notes in each of two lines, and a curve over the end of the line. `from`, `to`: at which notes its halves begin and end, and how far to the right on them; `places`: of the last note of the first line and the first one of the second.
    @Test(arguments: [
        ((1, 3.5), (0, 2.5), (5, 3), [[], [true]], [[false], []], false), ((1, 3.5), (1, 2.5), (5, 3), [[], [true]], [[], [false]], false), ((0, 3.5), (0, 2.5), (5, 3), [[true], []], [[false], []], false),
        ((1, 3), (0, 3), (5, 5), [[], [true]], [[false], []], false), ((1, 6.5), (0, -1), (5, 5), [[], []], [[], []], true), ((1, 6.5), nil, (5, 5), [[], []], [[], []], false)
    ] as [((note: Int, off: Double), (note: Int, off: Double)?, (Int, Int), [[Bool]], [[Bool]], Bool)])
    func aCurveAtTheLastOrTheFirstNote(from: (note: Int, off: Double), to: (note: Int, off: Double)?, places: (Int, Int), begins: [[Bool]], ends: [[Bool]], isTied: Bool) {
        var leaf = PrintedLines(), below = PrintedLines([300, 360], time: nil)
        let xs = [120.0, 300], (first, second) = ([4, places.0], [places.1, 6])
        for number in 0...1 { leaf.note(xs[number], 0, first[number], kind: 2); below.note(xs[number], 0, second[number], kind: 2) }
        leaf.note(120, 1, 4, kind: 1, up: nil); below.note(120, 1, 4, kind: 1, up: nil)
        let high = leaf.y(0, Double(first[from.note])) + 4
        leaf.curve(xs[from.note] + from.off, high, 499, high, high: -3)
        if let to { let high = below.y(0, Double(second[to.note])) + 4; below.curve(106, high, xs[to.note] + to.off, high, high: -3) }
        leaf.add(below)
        let own = [events(leaf), events(leaf, bar: 1)]
        #expect(own.map { $0.map { ($0.slurs ?? []).map(\.begins) } } == [begins, ends] && Set(own.joined().flatMap { $0.slurs ?? [] }.map(\.id)).count <= 1)
        #expect(own[0].map { $0.pitches.map(\.isTied) } == [[false], [isTied]])
    }

    /// A tie whose second half is not on the page takes nothing from a slur that goes over the same end of the line.
    @Test func halfATieBesideASlur() {
        var leaf = PrintedLines(), below = PrintedLines([300, 360], time: nil)
        for x in [120.0, 300] { leaf.note(x, 0, 4, kind: 2); below.note(x, 0, 6, kind: 2) }
        leaf.note(120, 1, 4, kind: 1, up: nil); below.note(120, 1, 4, kind: 1, up: nil)
        leaf.curve(123.5, 121, 499, 121, high: -5); leaf.curve(306.5, 114, 499, 114, high: -2)
        below.curve(106, 321, 303.5, 321, high: -5)
        leaf.add(below)
        #expect([events(leaf), events(leaf, bar: 1)].map { $0.map { ($0.slurs ?? []).map(\.begins) } } == [[[true], []], [[], [false]]])
    }
}
private extension EngravedInk { init(nothing: Void) {} }
