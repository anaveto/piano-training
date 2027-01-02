import Testing

/// Bars with more notes than a line has room for, and lines as wide as the page: how a whole piece stands on its page.
@MainActor struct FullBarTests {
    init() { begin() }

    struct Case: Sendable, CustomTestStringConvertible { let testDescription: String, right: String, left: String }
    nonisolated private static func run(_ count: Int, _ length: String, _ notes: [String] = ["C5", "D5", "E5", "G5"]) -> String { (0..<count).map { "\(notes[$0 % notes.count]):\(length)" }.joined(separator: " ") }
    nonisolated private static let plain = "C5:4 D5:4 E5:4 F5:4"
    nonisolated static let full = [
        Case(testDescription: "64 sixty-fourths in each hand", right: run(64, "64"), left: run(64, "64", ["C3", "E3", "G3"])),
        Case(testDescription: "128 notes over a held one", right: run(128, "128"), left: "C3:1"),
        Case(testDescription: "56 notes, seven in the time of four", right: run(56, "32s"), left: "C3:2 G3:2"),
        Case(testDescription: "32 chords of four notes with sharps", right: run(32, "32", ["C#5+E#5+G#5+A#5", "D#5+F#5+A#5+B5"]), left: "C3:4 D3:4 E3:4 F3:4"),
        Case(testDescription: "60 small notes before one", right: run(60, "16g") + " C5:1", left: "C3:1"),
        Case(testDescription: "40 small notes after the last one", right: "C5:2 G5:2 " + run(40, "16g"), left: "C3:2 E3:2"),
        Case(testDescription: "small notes in a bar over several lines", right: run(32, "64") + " " + run(16, "32g") + " " + run(32, "64"), left: run(64, "64", ["C3", "E3", "G3"])),
        Case(testDescription: "small notes in both hands", right: "E5:4 " + run(24, "32g") + " D5:4 C5:2", left: run(24, "32g", ["C3", "E3"]) + " C3:2 G3:2"),
    ]
    /// The keys as they are written, bar by bar, and as they stand on the page: the heads of the notes on its lines.
    private func written(_ sheet: Sheet) -> [Int] { sheet.bars.flatMap { $0.voices.flatMap { $0.events.flatMap { $0.pitches.map(\.key) } } }.sorted() }
    private func drawn(_ page: Engraving) -> [Int] { page.piece.lines.flatMap(\.heads).map { page.piece.notes[$0.note].key }.sorted() }

    /// A bar with very many notes stood empty on the page, or without its small notes. Each note of it is there, wherever the bar stands in the piece.
    @Test(arguments: full, [0, 2, 4]) func eachNoteOfAFullBarIsOnThePage(_ own: Case, _ place: Int) throws {
        func line(_ bar: String, _ other: String) -> String { (0..<5).map { $0 == place ? bar : other }.joined(separator: " | ") }
        let music = sheet([(0, line(own.right, Self.plain)), (1, line(own.left, "C3:2 G3:2"))]), page = try music.engraved(theEngraver, tolerant: true, flows: true)
        #expect(page.missing.isEmpty)
        #expect(drawn(page) == written(music))
    }

    /// The same where the full bar is the whole piece.
    @Test(arguments: full) func aFullBarAlone(_ own: Case) throws {
        let music = sheet([(0, own.right), (1, own.left)]), page = try music.engraved(theEngraver, tolerant: true, flows: true)
        #expect(page.missing.isEmpty)
        #expect(drawn(page) == written(music))
    }

    /// Over several lines the bar is played as if it stood on one: each note at its time, and a held one to its end.
    @Test func overSeveralLinesItSoundsTheSame() throws {
        let page = try sheet([(0, Self.run(128, "128")), (1, "C3:1")]).engraved(theEngraver, tolerant: true, flows: true), notes = page.piece.notes.filter { $0.end > $0.start }
        #expect(page.lines.count > 1)
        #expect(notes.filter { $0.staff == 0 }.map(\.start) == (0..<128).map { 15 * $0 })
        #expect(notes.filter { $0.staff == 1 }.map { [$0.key, $0.start, $0.end] } == [[48, 0, 1920]])
    }

    /// A tie over the end of a line within the bar: one key is struck and held to the end of the last of its notes, and a curve stands on both sides of the break. So it is in another one's part above.
    @Test(arguments: ["C3:16", "C3:8", "C3:4", "C3:2"], [false, true]) func aTieOverTheEndOfALineWithinTheBar(_ note: String, _ isAbove: Bool) throws {
        let count = Int(note.dropFirst(3))!
        func page(_ tie: String) throws -> Engraving {
            let held = Array(repeating: note, count: count).joined(separator: "\(tie) ")
            return try sheet([(0, Self.run(128, "128")), (1, isAbove ? "G2:1" : held)]).engraved(theEngraver, tolerant: true, flows: true, above: isAbove ? sheet([(0, held)]) : nil)
        }
        func curves(_ page: Engraving) -> [Int] { page.piece.lines.map { $0.shapes.count(where: \.curved) } }
        let own = try page("/~"), held = own.piece.notes.filter { $0.key == 48 }
        #expect(own.missing.isEmpty && held.count == count && held.filter { $0.end > $0.start }.map { [$0.start, $0.end] } == [[0, 1920]], "\(held.map { [$0.start, $0.end] })")
        // Half of the notes stand on each line: as many curves as notes, the last of the first line and the first of the second at the break.
        #expect(try zip(curves(own), curves(page(""))).map { $0 - $1 } == [count / 2, count / 2])
    }

    /// A bar over several lines, and one after it, with these signs over the first.
    private func signed(_ signs: [Sheet.Sign], isLast: Bool = false) throws -> Engraving {
        var music = sheet([(0, Self.run(128, "128") + (isLast ? "" : " | C5:1")), (1, isLast ? "C3:1" : "C3:1 | C3:1")])
        music.bars[0].signs = signs
        return try music.engraved(theEngraver, tolerant: true, flows: true)
    }

    /// Words stand once, on the line with the notes that they are over.
    @Test(arguments: [("dolce", 240), ("calando", 1200)]) func wordsStandOnTheirLineOnly(_ word: String, _ tick: Int) throws {
        let page = try signed([.init(name: "words", staff: 0, tick: 240, text: "dolce"), .init(name: "words", staff: 0, tick: 1200, text: "calando")])
        #expect(page.lines.count > 2)
        let found = page.piece.lines.filter { line in line.words.contains { $0.parts.map(\.text).joined().trimmingCharacters(in: .whitespaces) == word } }
        #expect(found.map { $0.start <= tick && tick < $0.end } == [true])
    }

    /// Loudness and the pedal are asked for once, at their time, and a hairpin over the end of a line goes on in the next one up to where it ends.
    @Test func signsAreAskedForOnce() throws {
        let page = try signed([.init(name: "p", staff: 0, tick: 240), .init(name: "crescendo", staff: 0, tick: 240), .init(name: "pedal start", staff: 1, tick: 240),
                               .init(name: "stop", staff: 0, tick: 1200), .init(name: "f", staff: 0, tick: 1200), .init(name: "pedal stop", staff: 1, tick: 1200)])
        func places(_ kind: Piece.Sign.Kind) -> [Int] { page.piece.signs.filter { $0.kind == kind }.map(\.start) }
        #expect(page.lines.count > 2)
        #expect(places(.level(2)) == [240] && places(.level(5)) == [1200])
        #expect(places(.down) == [240] && places(.up) == [1200])
        let louder = page.piece.signs.filter { $0.kind == .louder }.sorted { $0.start < $1.start }
        #expect(louder.first?.start == 240 && louder.last?.end == 1200)
        #expect(zip(louder, louder.dropFirst()).allSatisfy { $0.end == $1.start })
    }

    /// A pedal goes up at its time also where a line of the bar ends just there, in the middle of a piece and in its last bar.
    @Test(arguments: [false, true]) func thePedalGoesUpWhereALineEnds(_ isLast: Bool) throws {
        let edge = try #require(try signed([], isLast: isLast).piece.lines.first?.end)
        #expect(edge > 0 && edge < 1920)
        let page = try signed([.init(name: "pedal start", staff: 1, tick: 0), .init(name: "pedal stop", staff: 1, tick: edge)], isLast: isLast)
        #expect(page.piece.lines.first?.end == edge)
        #expect(page.piece.signs.filter { $0.kind == .up }.map(\.start) == [edge])
        #expect(page.piece.signs.filter { $0.kind == .down }.map(\.start) == [0])
    }

    // MARK: The width of the lines

    /// How far each line of the staff goes, as a part of the page's width.
    private func widths(_ page: Engraving) -> [Double] {
        page.piece.lines.map { line in Double(line.strokes.filter { $0.y1 == $0.y2 && $0.y1 == line.staves[0] }.map { max($0.x1, $0.x2) }.max() ?? 0) / Double(Engraver.width * Engraver.space) }
    }
    /// Movements of so many bars full of eighths, each in its metre.
    private func movements(_ all: [(bars: Int, time: [Int])]) -> Sheet {
        var out = Sheet(); out.title = "t"
        for (bars, time) in all {
            let eighths = 8 * time[0] / time[1], bar = Self.run(eighths, "8"), own = sheet([(0, Array(repeating: bar, count: bars).joined(separator: " | "))], time: (time[0], time[1]))
            out.bars += own.bars
            out.bars[out.bars.count - bars].isFirst = true
        }
        return out
    }
    nonisolated static let metres = [[4, 4], [3, 4], [2, 4], [2, 2], [3, 8], [6, 8], [9, 8], [12, 8]]

    /// The lines of a movement in 6/8 took three quarters of the page beside one in 4/4. Each line but the last of its movement goes to the edge of the page, whatever the metres of the others.
    @Test(arguments: metres, metres) func linesAreAsWideAsThePageInEachMetre(_ one: [Int], _ other: [Int]) throws {
        let page = try movements([(10, one), (10, other)]).engraved(theEngraver, tolerant: true, flows: true), lasts = page.lines.indices.filter { [10, 20].contains(page.lines[$0].upperBound) }
        #expect(lasts.count == 2)
        #expect(zip(page.lines, widths(page)).enumerated().filter { !lasts.contains($0.offset) && $0.element.1 < 0.97 }.map { "bars \($0.element.0): \($0.element.1)" } == [])
    }

    /// The same where the metre changes within one movement.
    @Test(arguments: [([4, 4], [6, 8]), ([6, 8], [4, 4]), ([2, 2], [3, 8]), ([12, 8], [2, 4])]) func linesAreAsWideAsThePageWhereTheMetreChanges(_ one: [Int], _ other: [Int]) throws {
        var music = movements([(10, one), (10, other)]); music.bars[10].isFirst = nil
        let page = try music.engraved(theEngraver, tolerant: true, flows: true)
        #expect(zip(page.lines, widths(page)).dropLast().filter { $0.1 < 0.97 }.map { "bars \($0.0): \($0.1)" } == [])
    }

    /// The one bar that is left at the end of a movement is not pulled over the whole line, in the first movement and in the last one.
    @Test(arguments: metres.map { ($0, $0 == [12, 8] ? 8 : 9) }) func oneBarAtTheEndIsNotPulledWide(_ time: [Int], _ bars: Int) throws {
        let page = try movements([(9, [4, 4]), (bars, time)]).engraved(theEngraver, tolerant: true, flows: true), widths = widths(page)
        for bar in [8, 8 + bars] {
            let line = try #require(page.lines.firstIndex(of: bar..<bar + 1))
            #expect(widths[line] < 0.8, "bar \(bar + 1)")
        }
    }
}
