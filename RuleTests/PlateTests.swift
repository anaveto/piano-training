import CoreGraphics
import Foundation
import Testing

/// An engraved sheet on its page: what a finger at a place means, which bars have a number, and the handle that moves a note.
@MainActor struct PlateTests {
    /// Six bars, four on a line: quarters over a whole note; the second bar has a chord, the third one rests, the last one rests in the left hand alone.
    private let plate: Plate, top: PlateLine, below: PlateLine
    private static let space = Drawing.space
    init() throws {
        begin()
        let right = "C5:4 D5:4 E5:4 F5:4 | E4+G4+C5:2 D5:2 | | G4:4 A4:4 B4:4 C5:4 | C5:1 | C5:4 D5:4 E5:4 F5:4", left = "C3:1 | G3:1 | | C3:1 | C3:1 | "
        plate = try Plate(sheet([(0, right), (1, left)]))
        (top, below) = (PlateLine(plate: plate, number: 0), PlateLine(plate: plate, number: 1))
    }

    /// The signs of a note, or of all notes of a chord, and of the rests of a bar.
    private func signs(_ line: PlateLine, _ bar: Int, _ event: Int = 0, staff: Int = 0) -> [Piece.Glyph] {
        line.line.glyphs.filter { sign in
            guard sign.note >= 0, (0xE0A0...0xE0AF).contains(sign.code) || (0xE4E0...0xE4FF).contains(sign.code) else { return false }
            let spot = plate.engraving.spots[sign.note]
            return spot.bar == bar && spot.event == event && plate.engraving.piece.notes[sign.note].staff == staff
        }
    }
    /// The middle of a sign, so many spaces to the right and down from it.
    private func beside(_ sign: Piece.Glyph, _ right: Double = 0, _ down: Double = 0) -> CGPoint { CGPoint(x: Double(sign.x) + (0.6 + right) * Self.space, y: Double(sign.y) + down * Self.space) }
    /// The same place in a view that is so many points wide.
    private func seen(_ place: CGPoint, _ width: Double) -> CGPoint { CGPoint(x: (place.x + Drawing.margin) * width / PlateLine.width, y: place.y * width / PlateLine.width) }

    // MARK: Where the bars stand

    @Test func fourBarsOnALine() { #expect(top.bars == 0..<4 && below.bars == 4..<6) }

    /// From bar line to bar line; the last one ends where the line does.
    @Test func aBarEndsWhereTheNextOneBegins() {
        for line in [top, below] {
            let spans = line.bars.map(line.span)
            #expect(zip(spans, spans.dropFirst()).allSatisfy { $0.upperBound == $1.lowerBound && $0.lowerBound < $0.upperBound })
            #expect(spans.last?.upperBound == line.line.edges.last)
        }
    }

    /// The signs of a bar stand in it, those of its neighbours do not.
    @Test(arguments: 0..<6) func eachNoteStandsInItsBar(_ bar: Int) {
        let line = bar < 4 ? top : below, inside = line.line.glyphs.filter { $0.note >= 0 && line.span(bar).contains(Double($0.x)) }
        #expect(!inside.isEmpty)
        #expect(Set(inside.map { plate.engraving.spots[$0.note].bar }) == [bar])
    }

    /// A line whose bar lines are not one for each bar, none of them or one more within a bar: its bars go by the times at which they begin.
    @Test(arguments: [false, true]) func whereBarLinesAreNotThoseOfTheBarsABarGoesByItsNotes(_ isMore: Bool) throws {
        let music = try sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:4 F4:4 E4:4 D4:4 | C4:1")]).engraved(theEngraver, tolerant: true, flows: true).piece, own = music.lines[0]
        let bars = own.strokes.filter { $0.note < 0 && $0.x1 == $0.x2 }, within = Int(own.x(480)) + 300
        let strokes = isMore ? own.strokes + bars.filter { Double($0.x1) == own.edges[0] }.map { .init(note: -1, x1: within, y1: $0.y1, x2: within, y2: $0.y2, width: $0.width) } : own.strokes.filter { $0.note >= 0 || $0.x1 != $0.x2 }
        let bare = Piece.Line(start: own.start, end: own.end, height: own.height, staves: own.staves, columns: own.columns, glyphs: own.glyphs, strokes: strokes, shapes: own.shapes)
        try #require(bare.edges.count == (isMore ? 4 : 0))
        let plain = PlateLine(plate: Plate(Self.piece(music, [bare])), number: 0)
        #expect(plain.bars == 0..<3)
        for bar in 0..<3 {
            let first = own.x(Double(bar * music.bar)), span = plain.span(bar)
            #expect(span.lowerBound == first - (bar == 0 ? 1.2 : 0.8) * Self.space)
            #expect(span.upperBound == own.x(Double((bar + 1) * music.bar)) - (bar == 2 ? 0 : 0.8) * Self.space)
        }
    }
    /// The same piece with other lines.
    private static func piece(_ piece: Piece, _ lines: [Piece.Line]) -> Piece {
        Piece(exercise: piece.exercise, key: piece.key, beats: piece.beats, unit: piece.unit, upbeat: piece.upbeat, ticks: piece.ticks, notes: piece.notes, lines: lines)
    }

    /// From two spaces above the upper staff to two below the lower one.
    @Test func theColourBehindABarCoversBothStaves() {
        let box = top.box(1), span = top.span(1)
        #expect(box.minX == span.lowerBound && abs(box.maxX - span.upperBound) < 0.001)
        #expect(Double(box.minY) == Double(top.line.staves[0]) - 2 * Self.space)
        #expect(Double(box.maxY) == Double(top.line.staves[1]) + (4 + 2) * Self.space)
    }

    /// For the choice of bars: where they stand as parts of the width, whatever that is.
    @Test func thePlacesOfTheBarsAsPartsOfTheWidth() throws {
        let boxes = below.boxes, own = below.box(5), part = try #require(boxes[5])
        #expect(Set(boxes.keys) == [4, 5])
        #expect(abs(part.minX * PlateLine.width - Drawing.margin - own.minX) < 0.001 && abs(part.width * PlateLine.width - own.width) < 0.001)
        #expect(abs(part.minY * PlateLine.width - own.minY) < 0.001 && abs(part.height * PlateLine.width - own.height) < 0.001)
    }

    // MARK: What a finger means

    /// On a small page and on a large one.
    @Test(arguments: [300.0, 1200]) func aTapOnANoteMeansIt(_ width: Double) throws {
        let head = try #require(signs(top, 0, 2).first), hit = top.tapped(seen(beside(head), width), width: width, fillsRests: false)
        #expect(hit.spot == .init(bar: 0, voice: 0, event: 2, pitch: 0))
        #expect(hit.bar == 0)
    }

    /// The one whose head is nearest, of a chord too.
    @Test(arguments: 0..<3) func ofAChordTheNoteUnderTheFinger(_ pitch: Int) throws {
        let heads = signs(top, 1).sorted { $0.y > $1.y }
        try #require(heads.count == 3)
        #expect(top.note(at: beside(heads[pitch]))?.pitch == pitch)
        #expect(top.note(at: beside(heads[pitch]))?.place == Sheet.Place(bar: 1, voice: 0, event: 0))
    }

    /// Two and a half spaces beside a head it still means the note, further away the bar; above the line, where nothing else is near.
    @Test(arguments: [(-2.4, true), (-2.6, false)]) func howNearAFingerMustBe(_ down: Double, _ isNote: Bool) throws {
        let head = try #require(signs(top, 0, 3).first), hit = top.tapped(seen(beside(head, 0, down), 1000), width: 1000, fillsRests: false)
        #expect((hit.spot == .init(bar: 0, voice: 0, event: 3, pitch: 0)) == isNote)
        #expect((hit.spot == nil) != isNote)
        #expect(hit.bar == 0)
    }

    /// What is drawn to a note may be three spaces away from it.
    @Test(arguments: [(2.0, nil), (3, 3)] as [(Double, Int?)]) func howFarAHitReachesIsSaidByTheCaller(_ reach: Double, _ event: Int?) throws {
        let head = try #require(signs(top, 0, 3).first), hit = top.hit(seen(beside(head, 0, -2.8), 1000), width: 1000, reach: reach)
        #expect(hit.spot?.event == event)
        #expect(hit.bar == 0)
    }

    @Test func aRestIsHitLikeANote() throws {
        let rest = try #require(signs(top, 2).first)
        #expect(top.note(at: beside(rest)) == .init(bar: 2, voice: 0, event: 0, pitch: nil))
    }

    /// Where a bar is empty a tap anywhere on a staff means its rest, where notes are written; elsewhere it means the bar.
    @Test(arguments: [(2, 0, true, true), (2, 1, true, true), (2, 0, false, false), (0, 0, true, false)]) func aTapInAnEmptyBarMeansItsRest(_ bar: Int, _ staff: Int, _ fillsRests: Bool, _ isRest: Bool) throws {
        // Beside the bar line, below the staff: no sign is near.
        let place = CGPoint(x: top.span(bar).lowerBound + 0.3 * Self.space, y: Double(top.line.staves[staff]) + 5.5 * Self.space)
        try #require(top.note(at: place) == nil)
        let hit = top.tapped(seen(place, 1000), width: 1000, fillsRests: fillsRests)
        #expect(hit.bar == bar)
        #expect(hit.spot.map { [$0.bar, $0.event] } == (isRest ? [2, 0] : nil))
        #expect(hit.spot.map { plate.engraving.piece.notes[plate.engraving.spots.firstIndex(of: $0)!].staff } == (isRest ? staff : nil))
    }

    /// In the last bar the left hand rests alone: a tap between the staves near the right hand means the bar.
    @Test func farFromTheStaffOfARestTheBarIsMeant() {
        let x = below.span(5).lowerBound + 0.3 * Self.space, upper = Double(below.line.staves[0])
        #expect(below.tapped(seen(CGPoint(x: x, y: upper - 2 * Self.space), 1000), width: 1000, fillsRests: true).spot == nil)
    }

    /// Before the first bar, in the clefs, it means the first one, and behind the end the last one.
    @Test func besideTheLineTheNearestBar() {
        #expect(top.bar(at: -300) == 0 && below.bar(at: -300) == 4)
        #expect(top.bar(at: 1_000_000) == 3 && below.bar(at: 1_000_000) == 5)
        #expect(top.bar(at: top.span(2).lowerBound) == 2 && top.bar(at: top.span(2).lowerBound - 1) == 1)
    }

    // MARK: The chosen note

    /// The handle stands at the head of the chosen note, or at one of a chord that is chosen as a whole.
    @Test func whereTheHandleStands() throws {
        let heads = signs(top, 1).sorted { $0.y > $1.y }, chord = Engraving.Spot(bar: 1, voice: 0, event: 0, pitch: nil)
        #expect(top.head(.init(bar: 1, voice: 0, event: 0, pitch: 2))?.y == heads.last?.y)
        #expect(heads.map(\.note).contains(try #require(top.head(chord)).note))
        #expect(below.head(chord) == nil, "it stands on the other line")
        #expect(top.head(.init(bar: 2, voice: 0, event: 0, pitch: nil)) == nil, "a rest has none")
    }

    /// For the colour: all of a chord, or the one note of it.
    @Test func whichNotesOfTheDrawingAreMeant() {
        func keys(_ pitch: Int?, event: Int = 0) -> [Int] { plate.notes(.init(bar: 1, voice: 0, event: event, pitch: pitch)).map { plate.engraving.piece.notes[$0].key }.sorted() }
        #expect(keys(nil) == [64, 67, 72])
        #expect(keys(1) == [67])
        #expect(keys(nil, event: 1) == [74])
        #expect(keys(nil, event: 7) == [])
    }

    /// It stands still for a finger that trembles, goes by whole steps, up for up, and comes back below 6 points once it moved.
    @Test(arguments: [(nil, 6, nil), (nil, -6, nil), (nil, 7, -1), (nil, -7, 1), (nil, -24, 2), (nil, -26, 3), (nil, 10_000, -1000), (2, -3, 0), (0, 2, 0), (1, -10, 1)] as [(Int?, Double, Int?)])
    func aFingerMovesANoteByWholeSteps(_ old: Int?, _ height: Double, _ steps: Int?) { #expect(HandleSteps.steps(old, height, 10) == steps) }

    /// Each number while it is held; when it lets go the last one, as the end.
    @Test func whatTheHandleTells() throws {
        let moved = try #require(HandleSteps.told(1, 2)), begun = try #require(HandleSteps.told(nil, 1)), over = try #require(HandleSteps.told(2, nil))
        #expect(moved == (2, false) && begun == (1, false) && over == (2, true))
        #expect(HandleSteps.told(nil, nil) == nil)
    }

    // MARK: The numbers of the bars

    /// As printed editions: the first line has none, each other one that of its first bar; or each bar its own.
    @Test(arguments: [(BarNumbers.lines, [], [4]), (.bars, [0, 1, 2, 3], [4, 5]), (.none, [], [])] as [(BarNumbers, [Int], [Int])]) func whichBarsHaveANumber(_ shown: BarNumbers, _ first: [Int], _ second: [Int]) {
        #expect(top.printed(shown) { $0 + 1 } == first)
        #expect(below.printed(shown) { $0 + 1 } == second)
    }

    /// An upbeat is no bar of its own, nor is the first bar after it told by number at the start of a line.
    @Test(arguments: [(BarNumbers.bars, [1, 2, 3]), (.lines, [])]) func anUpbeatHasNone(_ shown: BarNumbers, _ bars: [Int]) { #expect(top.printed(shown) { $0 } == bars) }

    /// Music that is a part of a piece begins with the number that it has there.
    @Test func aPartOfAPieceBeginsWithItsNumber() { #expect(top.printed(.lines) { $0 + 17 } == [0]) }

    @Test(arguments: [(0, "Upbeat"), (1, "1"), (128, "128")]) func whatStandsAboveABar(_ name: Int, _ label: String) { #expect(PlateLine.label(name) == label) }

    /// A bar with very many notes goes over several lines: its number stands on the first of them.
    @Test func aBarOverSeveralLinesHasItsNumberOnce() throws {
        let run = (0..<128).map { "\(["C5", "D5", "E5", "G5"][$0 % 4]):128" }.joined(separator: " ")
        let plate = try Plate(sheet([(0, "C5:1 | C5:1 | " + run + " | C5:1"), (1, "C3:1 | C3:1 | C3:1 | C3:1")])), lines = plate.engraving.lines.indices.map { PlateLine(plate: plate, number: $0) }
        #expect(lines.count { $0.bars.contains(2) } > 1)
        #expect(lines.flatMap { $0.printed(.bars) { $0 + 1 } } == [0, 1, 2, 3])
    }

    // MARK: The bar that moves

    /// It stands in the line that sounds, on the beat.
    @Test func theBarThatMovesStandsInTheLineThatSounds() {
        let bar = 1920.0
        #expect(top.cursor(nil, .beats) == nil)
        #expect(top.cursor(0, .beats) == top.line.x(0))
        #expect(top.cursor(480 + 100, .beats) == top.line.x(480))
        #expect(top.cursor(4 * bar - 1, .beats) != nil && below.cursor(4 * bar - 1, .beats) == nil)
        #expect(top.cursor(4 * bar, .beats) == nil && below.cursor(4 * bar, .beats) == below.line.x(4 * bar))
        #expect(below.cursor(6 * bar, .beats) == nil)
    }

    // MARK: Fingers, and another one's part

    private func numbers(_ line: Piece.Line) -> [Piece.Glyph] { line.glyphs.filter { (0xED11...0xED15).contains($0.code) } }
    /// What is drawn in a line beside what stood there without it.
    private func more(_ own: Plate, than plain: Plate, _ line: Int) -> [Piece.Stroke] { Array(own.engraving.piece.lines[line].strokes.dropFirst(plain.engraving.piece.lines[line].strokes.count)) }
    private static let bar = 1920

    /// Above the right hand's notes and below the left hand's, each over its note; the sheet itself stays as it is.
    @Test func fingersStandOutsideTheStaves() throws {
        let own = plate.numbered([(0, 480, [2]), (0, Self.bar, [1, 3, 5]), (1, 0, [4])]), line = own.engraving.piece.lines[0], signs = numbers(line)
        func at(_ tick: Int) -> [Int] { signs.filter { $0.y < line.staves[0] && abs(Double($0.x) - line.x(Double(tick))) < Self.space }.sorted { $0.y > $1.y }.map(\.code) }
        #expect(at(480) == [0xED12] && at(Self.bar) == [0xED11, 0xED13, 0xED15] && signs.count == 5, "the lowest finger is the nearest to the staff")
        #expect(signs.filter { $0.y > line.staves[1] + 4 * Int(Self.space) }.map(\.code) == [0xED14])
        #expect(own.begins == plate.begins && own.engraving.lines == plate.engraving.lines && own.engraving.spots.count == plate.engraving.spots.count)
        #expect(PlateLine(plate: own, number: 0).span(1) == top.span(1))
    }

    /// Over the notes of a group lies a bracket, outside their fingers: above for the right hand, below for the left one.
    @Test(arguments: [0, 1]) func aGroupHasABracketOutsideItsFingers(_ hand: Int) throws {
        let fingers = [(staff: hand, tick: 0, fingers: [1]), (staff: hand, tick: 480, fingers: [2])], own = plate.numbered(fingers, groups: [.init(staff: hand, from: 0, to: 480)])
        let line = own.engraving.piece.lines[0], bracket = more(own, than: plate.numbered(fingers), 0), flat = try #require(bracket.first { $0.y1 == $0.y2 })
        #expect(bracket.count == 3 && more(own, than: plate.numbered(fingers), 1).isEmpty)
        #expect(Double(flat.x1) == line.x(0).rounded(.down) && Double(flat.x2) > line.x(480) && Double(flat.x2) < line.x(960))
        for sign in numbers(line) { #expect(hand == 0 ? flat.y1 < sign.y - Int(Self.space) : flat.y1 > sign.y) }
        #expect((0...line.height).contains(flat.y1))
        #expect(bracket.filter { $0.x1 == $0.x2 }.allSatisfy { hand == 0 ? $0.y2 > $0.y1 : $0.y2 < $0.y1 }, "its ends point to the notes")
    }

    /// A group that goes over the end of a line has its part of the bracket on each.
    @Test func aGroupOverTwoLinesGoesOnBelow() throws {
        let own = plate.numbered([], groups: [.init(staff: 0, from: 3 * Self.bar + 960, to: 4 * Self.bar)]), lines = own.engraving.piece.lines
        let flat = try (0...1).map { line in try #require(more(own, than: plate, line).first { $0.y1 == $0.y2 }) }
        #expect(Double(flat[0].x1) == lines[0].x(Double(3 * Self.bar + 960)).rounded(.down) && Double(flat[1].x1) == lines[1].x(Double(4 * Self.bar)).rounded(.down))
    }

    /// An arrow points to one note, from above in the right hand and from below in the left, on its line alone.
    @Test(arguments: [0, 1]) func anArrowPointsToItsNote(_ hand: Int) throws {
        let own = plate.numbered([], arrows: [.init(staff: hand, tick: 4 * Self.bar)]), line = own.engraving.piece.lines[1], arrow = more(own, than: plate, 1), shaft = try #require(arrow.first { $0.x1 == $0.x2 })
        #expect(arrow.count == 3 && more(own, than: plate, 0).isEmpty)
        #expect(hand == 0 ? shaft.y1 < shaft.y2 && shaft.y2 < line.staves[0] : shaft.y1 > shaft.y2 && shaft.y2 > line.staves[1] + 4 * Int(Self.space))
        #expect(abs(Double(shaft.x1) - line.x(Double(4 * Self.bar))) < Self.space)
        #expect(arrow.allSatisfy { $0.x2 == shaft.x2 && $0.y2 == shaft.y2 }, "its strokes meet at the tip")
    }

    /// The singer's staff stands over the two of the piano.
    @Test func anotherOnesPartStandsAbove() throws {
        let piano = sheet([(0, "C4:4 D4:4 E4:4 F4:4"), (1, "C3:1")]), own = try Plate(piano, above: sheet([(0, "G5:1")]))
        let staves = own.engraving.piece.lines[0].staves
        #expect(staves.count == 3 && staves == staves.sorted() && own.begins == [0, Self.bar])
    }

    // MARK: Bars that cannot be drawn

    /// The page is made anew with each change: the log tells it once, with the sheet, until other bars are broken.
    @Test func whatIsNotDrawnIsToldOnce() throws {
        func broken(_ place: Int) -> Sheet { sheet([(0, (0..<3).map { $0 == place ? "C5:4 D5:4 E5:4 F5:4 G5:4" : "C5:1" }.joined(separator: " | "))]) }
        (Log.on, Log.lines, Log.kept) = (true, [], [])
        defer { Log.on = false }
        func told() -> Int { Log.lines.count { $0.contains(" not drawn, ") } }
        try #require(Plate(broken(1)).engraving.missing == [1])
        #expect(told() == 1 && Log.kept.map(\.name) == ["sheet.json"])
        #expect(try JSONDecoder().decode(Sheet.self, from: #require(Log.kept.first).data).bars.count == 3)
        _ = try Plate(broken(1))
        #expect(told() == 1)
        _ = try Plate(broken(2))
        #expect(told() == 2)
        _ = try Plate(sheet([(0, "C5:1")]))
        #expect(told() == 2)
    }

    @Test func musicThatCannotBeDrawnIsNoPlateWhereThatIsAsked() {
        #expect(throws: (any Error).self) { try Plate(sheet([(0, "C5:4 D5:4 E5:4 F5:4 G5:4")]), tolerant: false) }
    }
}
