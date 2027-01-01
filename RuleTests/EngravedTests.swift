import CoreGraphics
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
}
private extension EngravedInk { init(nothing: Void) {} }
