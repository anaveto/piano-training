import Foundation
import Testing

/// The pedal, as Ped. with its star and as a line: put in and taken away, in a file, on the page, in print, played and judged.
@MainActor struct PedalTests {
    typealias Spot = Engraving.Spot
    init() { begin() }

    private nonisolated static let quarters = "C5:4 D5:4 E5:4 F5:4", chords = "C3+G3:2 E3+G3:2"
    private func music(_ bars: Int, _ right: String = quarters, _ left: String = chords) -> Sheet {
        sheet([(0, Array(repeating: right, count: bars).joined(separator: " | ")), (1, Array(repeating: left, count: bars).joined(separator: " | "))])
    }
    private func notes(_ sheet: Sheet, _ bar: Int, _ number: Int, to last: Int, _ end: Int) -> Pick {
        sheet.choice(from: Spot(bar: bar - 1, voice: 0, event: number - 1, pitch: 0), to: Spot(bar: last - 1, voice: 0, event: end - 1, pitch: 0))
    }
    /// Each sign of the pedal: "2:480 start line".
    private func signs(_ sheet: Sheet) -> [String] {
        sheet.bars.enumerated().flatMap { bar, own in (own.signs ?? []).filter(\.isPedal).map { "\(bar + 1):\($0.tick) \($0.name.dropFirst(6))" + ($0.line.map { " " + $0.rawValue } ?? "") } }
    }

    /// The lines under the notes of one row, from left to right: from where to where, and whether a hook stands at each end. A notch is a slope.
    private func lines(_ row: Piece.Line) -> [(from: Int, to: Int, y: Int, begins: Bool, ends: Bool, notches: Int)] {
        let own = row.strokes.filter { $0.note == -1 && $0.width == 18 }, slopes = row.shapes.filter { $0.note == -1 && !$0.curved && $0.points.count == 4 }
        return own.filter { $0.y1 == $0.y2 && $0.x1 != $0.x2 }.sorted { $0.x1 < $1.x1 }.map { line in
            func hook(_ x: Int) -> Bool { own.contains { $0.x1 == $0.x2 && $0.x1 == x && max($0.y1, $0.y2) == line.y1 } }
            let ends = slopes.filter { slope in [line.x1, line.x2].contains { x in slope.points.contains { abs(Int($0.x) - x) < 3 && abs(Int($0.y) - line.y1) < 20 } } }
            return (line.x1, line.x2, line.y1, hook(line.x1), hook(line.x2), ends.count)
        }
    }

    // MARK: Put in and taken away

    @Test(arguments: [("pedal", ""), ("pedal-line", " line")]) func onceAndAwayAgain(_ id: String, _ form: String) throws {
        var own = music(4)
        let old = own, choice = notes(own, 1, 2, to: 3, 2)
        _ = try own.put(id, on: choice)
        #expect(signs(own) == ["1:480 start\(form)", "3:960 stop\(form)"])
        _ = try own.put(id, on: choice)
        #expect(own == old)
    }

    @Test(arguments: [("pedal-bars", ""), ("pedal-line-bars", " line")]) func newInEachBar(_ id: String, _ form: String) throws {
        var own = music(4)
        let old = own, choice = Pick(bars: 0..<3)
        _ = try own.put(id, on: choice)
        #expect(signs(own) == ["1:0 start\(form)", "2:0 change\(form)", "3:0 change\(form)", "3:1920 stop\(form)"])
        _ = try own.put(id, on: choice)
        #expect(own == old)
    }

    /// The other button makes the one of the other.
    @Test func aLineInPlaceOfPed() throws {
        var own = music(4), other = own
        let choice = Pick(bars: 0..<3)
        _ = try own.put("pedal-bars", on: choice)
        _ = try own.put("pedal-line-bars", on: choice)
        _ = try other.put("pedal-line-bars", on: choice)
        #expect(own == other)
        #expect(own.told(from: music(4)).contains("pedal start as a line"))
    }

    /// One after another, a line after Ped., and a line put into the middle of a Ped. that goes on after it. Each goes alone, and what stood beside it stays.
    @Test func besideAnother() throws {
        var own = music(6)
        _ = try own.put("pedal-line", on: Pick(bars: 0..<1))
        _ = try own.put("pedal", on: Pick(bars: 1..<2))
        let two = ["1:0 start line", "1:1920 stop line", "2:0 start", "2:1920 stop"]
        #expect(signs(own) == two)
        _ = try own.put("pedal-line", on: Pick(bars: 2..<3))
        #expect(signs(own) == two + ["3:0 start line", "3:1920 stop line"])
        _ = try own.put("pedal-line", on: Pick(bars: 2..<3))
        #expect(signs(own) == two)
        _ = try own.put("pedal", on: Pick(bars: 1..<2))
        #expect(signs(own) == Array(two[..<2]))

        own = music(6)
        _ = try own.put("pedal", on: Pick(bars: 0..<5))
        _ = try own.put("pedal-line", on: Pick(bars: 1..<3))
        #expect(signs(own) == ["1:0 start", "1:1920 stop", "2:0 start line", "3:1920 stop line", "4:0 start", "5:1920 stop"])
        _ = try own.put("pedal-line", on: Pick(bars: 1..<3))
        #expect(signs(own) == ["1:0 start", "1:1920 stop", "4:0 start", "5:1920 stop"])
        // Of the same kind it is a change.
        own = music(6)
        _ = try own.put("pedal-line", on: Pick(bars: 0..<5))
        _ = try own.put("pedal-line", on: notes(own, 2, 1, to: 3, 2))
        #expect(signs(own) == ["1:0 start line", "2:0 change line", "3:960 change line", "5:1920 stop line"])
    }

    /// The names at its beginning and at a notch; the line goes with all that belongs to it, a notch alone.
    @Test func namesOfALine() throws {
        var own = music(5)
        _ = try own.put("pedal-line-bars", on: Pick(bars: 0..<3))
        _ = try own.put("pedal", on: Pick(bars: 3..<4))
        func names(_ bar: Int) -> [String] { own.standing(Pick(bars: bar - 1..<bar)).map(\.name) }
        #expect([1, 2, 3, 4, 5].map(names) == [["Pedal line"], ["Notch in the pedal line"], ["Notch in the pedal line"], ["Ped.", "Star of the pedal"], []])
        let notch = Pick(bars: 1..<2), all = Pick(bars: 0..<1)
        own.take(away: try #require(own.standing(notch).first), of: notch)
        #expect(signs(own) == ["1:0 start line", "3:0 change line", "3:1920 stop line", "4:0 start", "4:1920 stop"])
        own.take(away: try #require(own.standing(all).first), of: all)
        #expect(signs(own) == ["4:0 start", "4:1920 stop"])
    }

    // MARK: Files

    @Test(arguments: [("pedal-bars", "no", "yes"), ("pedal-line-bars", "yes", "no")]) func writtenAndReadAgain(_ id: String, _ line: String, _ sign: String) throws {
        var own = music(4)
        _ = try own.put(id, on: Pick(bars: 0..<3))
        let file = try own.file(), pedals = try #require(Node.read(file)).every("pedal")
        #expect(pedals.map { $0.attributes["type"] } == ["start", "change", "change", "stop"] && pedals.allSatisfy { $0.attributes["line"] == line && $0.attributes["sign"] == sign })
        #expect(try signs(Sheet(file: file)) == signs(own))
        #expect(try JSONDecoder().decode(Sheet.self, from: JSONEncoder().encode(own)) == own)
    }

    /// As MuseScore writes its "Pedal (with ped and line)", and a piece that was saved before there were lines.
    @Test func pedWithALine() throws {
        var own = music(3)
        _ = try own.put("pedal-line", on: Pick(bars: 0..<2))
        try #require(own.bars[0].signs?.isEmpty == false, "no pedal in the first bar")
        own.bars[0].signs?[0].line = .signed
        let file = try own.file(), pedals = try #require(Node.read(file)).every("pedal")
        #expect(pedals.map { pedal in ["type", "line", "sign"].map { pedal.attributes[$0] ?? "none" }.joined(separator: " ") } == ["start yes yes", "stop yes no"])
        #expect(try signs(Sheet(file: file)) == ["1:0 start line after Ped.", "2:1920 stop line"])
        let row = try own.engraved(theEngraver).piece.lines[0], line = try #require(lines(row).first), ped = try #require(row.glyphs.first { $0.code == 0xE650 })
        #expect(lines(row).count == 1 && !line.begins && line.ends && line.from > ped.x + 4 * Engraver.space && line.from < ped.x + 6 * Engraver.space)

        var old = own
        for bar in old.bars.indices { for sign in (old.bars[bar].signs ?? []).indices { old.bars[bar].signs![sign].line = nil } }
        let text = String(decoding: try JSONEncoder().encode(old), as: UTF8.self)
        #expect(!text.contains("\"line\":\""))
        #expect(try JSONDecoder().decode(Sheet.self, from: Data(text.utf8)) == old)
        // Its file still says so: opened, it has its lines, also where a note was changed.
        old.bars[2].voices[0].events[0].pitches[0].step += 1
        var piece = Work(id: "old", sheet: old, source: .file)
        piece.hasPedalLines = nil
        Pieces.shared.save(piece)
        Pieces.shared.keep(file, "musicxml", of: "old")
        Pieces.shared.complete("old")
        let now = try #require(Pieces.shared["old"])
        #expect(signs(now.sheet) == signs(own) && now.hasPedalLines == true && now.sheet.bars[2].voices == old.bars[2].voices)
        // What is made of it by hand afterwards stays.
        piece = now
        _ = try piece.sheet.put("pedal", on: Pick(bars: 0..<2))
        Pieces.shared.save(piece)
        Pieces.shared.complete("old")
        #expect(try signs(#require(Pieces.shared["old"]).sheet) == ["1:0 start", "2:1920 stop"])
    }

    // MARK: On the page

    /// From a line over one note to one over all three rows; at the end of a row, and where the next one begins, it is open.
    @Test func overRows() throws {
        var own = music(12)
        _ = try own.put("pedal-line", on: notes(own, 1, 2, to: 1, 2))
        _ = try own.put("pedal-line", on: notes(own, 1, 4, to: 12, 3))
        let page = try own.engraved(theEngraver).piece, rows = page.lines.map(lines)
        #expect(rows.map { $0.map { [$0.begins, $0.ends] } } == [[[true, true], [true, false]], [[false, false]], [[false, true]]])
        for (row, own) in zip(page.lines, rows) {
            let right = try #require(row.columns.last).x
            for line in own { #expect(line.from < line.to && line.y > row.staves[1] + 4 * Engraver.space && line.y < row.height) }
            let last = try #require(own.last, "no line on this row")
            if !last.ends { #expect(abs(last.to - right) < Engraver.space / 2, "up to the end of the row") }
        }
        // Between its rows nothing goes up or down.
        #expect(page.signs.map { "\($0.kind)" } == ["down", "up", "down", "up"])
        // Without an end it goes on to the last bar line.
        own.bars[11].signs = nil
        #expect(try own.engraved(theEngraver).piece.lines.map(lines).map { $0.map { [$0.begins, $0.ends] } } == [[[true, true], [true, false]], [[false, false]], [[false, false]]])
    }

    /// New where a row begins: up at the end of the row before, down again with the first note.
    @Test func newWithEachRow() throws {
        var own = music(12)
        _ = try own.put("pedal-line-bars", on: Pick(bars: 0..<12))
        let rows = try own.engraved(theEngraver).piece.lines.map(lines)
        #expect(rows.map(\.count) == [4, 4, 4])
        for row in rows {
            #expect(row.map { [$0.begins, $0.ends] } == [[true, false], [false, false], [false, false], [false, true]] && row.map(\.notches) == [1, 2, 2, 1])
            #expect(Set(row.map(\.y)).count == 1, "one line")
        }
    }

    /// A quaver apart, over a bar line, under each staff, and beside Ped. signs.
    @Test func closeAndBesidePed() throws {
        var own = music(3, "C5:8 D5:8 E5:8 F5:8 G5:8 F5:8 E5:8 D5:8")
        for (bar, tick, name) in [(0, 960, "start"), (0, 1200, "change"), (0, 1440, "change"), (0, 1680, "change"), (1, 0, "change"), (1, 240, "change"), (1, 480, "stop")] {
            own.bars[bar].signs = (own.bars[bar].signs ?? []) + [Sheet.Sign(name: "pedal " + name, staff: 1, tick: tick, line: .whole)]
        }
        for (tick, name) in [(960, "start"), (1440, "stop")] { own.bars[1].signs = (own.bars[1].signs ?? []) + [Sheet.Sign(name: "pedal " + name, staff: 1, tick: tick)] }
        for (tick, name) in [(0, "start"), (960, "stop")] { own.bars[2].signs = (own.bars[2].signs ?? []) + [Sheet.Sign(name: "pedal " + name, staff: 0, tick: tick, line: .whole)] }
        let row = try own.engraved(theEngraver).piece.lines[0], all = lines(row), low = all.filter { $0.y > row.staves[1] }, high = all.filter { $0.y < row.staves[1] }
        #expect(low.count == 6 && Set(low.map(\.y)).count == 1 && low.allSatisfy { $0.from < $0.to } && low.map(\.notches) == [1, 2, 2, 2, 2, 1])
        #expect(low.first?.begins == true && low.last?.ends == true)
        #expect(high.count == 1 && high[0].y > row.staves[0] + 4 * Engraver.space && high[0].begins && high[0].ends)
        #expect(row.glyphs.count { $0.code == 0xE650 } == 1 && row.glyphs.count { $0.code == 0xE655 } == 1)
        let sign = try #require(row.glyphs.first { $0.code == 0xE650 }), before = try #require(low.last)
        #expect(sign.x > before.to)
    }

    /// Files begin a pedal as a line and end it with a star, or the other way round: it ends as it began. The next one may begin before the last one has an end.
    @Test(arguments: [("a line, a star", [(0, "start", .whole), (960, "stop", nil)], 1, 0, 0), ("Ped., the end of a line", [(0, "start", nil), (960, "stop", .whole)], 0, 1, 1),
                      ("Ped. with a line, a star", [(0, "start", .signed), (960, "stop", nil)], 1, 1, 0),
                      ("a line without an end, Ped.", [(0, "start", .whole), (960, "start", nil), (1440, "stop", nil)], 1, 1, 1),
                      ("Ped. without an end, a line", [(0, "start", nil), (960, "start", .whole), (1440, "stop", .whole)], 1, 1, 0)] as [(String, [(Int, String, Sheet.Sign.Line?)], Int, Int, Int)])
    func endsAsItBegan(_ name: String, _ marks: [(Int, String, Sheet.Sign.Line?)], _ drawn: Int, _ peds: Int, _ stars: Int) throws {
        var own = music(2)
        own.bars[0].signs = marks.map { Sheet.Sign(name: "pedal " + $0.1, staff: 1, tick: $0.0, line: $0.2) }
        let row = try own.engraved(theEngraver).piece.lines[0], all = lines(row), signs = [0xE650, 0xE655].map { code in row.glyphs.count { $0.code == code } }
        #expect(all.count == drawn && signs == [peds, stars])
        #expect(all.allSatisfy { $0.ends && $0.from < $0.to })
        let print = try PrintedScore(own.written(over: nil), title: "t", composer: "")
        #expect(print.lines.flatMap { line in line.marks.filter { line.groups[$0.group].kind == "pedal" } }.count == drawn + peds + stars)
    }

    /// However short a pedal is, its line is there: one note of a run, also where a beat is a half note.
    @Test(arguments: [((4, 4), 128), ((2, 2), 32), ((2, 2), 128), ((6, 8), 64)]) func aLineUnderOneNote(_ metre: (Int, Int), _ note: Int) throws {
        let ticks = 1920 / note, run = Array(repeating: "C5:\(note)", count: metre.0 * note / metre.1).joined(separator: " ")
        var own = sheet([(0, run), (1, run.replacingOccurrences(of: "C5", with: "C3"))], time: metre)
        for (tick, name) in [(8 * ticks, "start"), (9 * ticks, "stop")] { own.bars[0].signs = (own.bars[0].signs ?? []) + [Sheet.Sign(name: "pedal " + name, staff: 1, tick: tick, line: .whole)] }
        let all = try own.engraved(theEngraver).piece.lines.flatMap(lines)
        #expect(all.count == 1 && all[0].begins && all[0].ends && all[0].from < all[0].to)
    }

    /// "Ped." takes more room than an eighth: each has the end of its line after it, before the next one and within the row.
    @Test func pedWithALineUnderEachNote() throws {
        var own = music(1, "C5:8 D5:8 E5:8 F5:8 G5:8 F5:8 E5:8 D5:8")
        own.bars[0].signs = (0..<8).flatMap { [Sheet.Sign(name: "pedal start", staff: 1, tick: 240 * $0, line: .signed), Sheet.Sign(name: "pedal stop", staff: 1, tick: 240 * $0 + 240, line: .whole)] }
        let row = try own.engraved(theEngraver).piece.lines[0], all = lines(row), peds = row.glyphs.filter { $0.code == 0xE650 }.map { Int($0.x) }.sorted()
        try #require(peds.count == 8 && all.count == 8)
        #expect(all.allSatisfy { !$0.begins && $0.ends && $0.from < $0.to })
        #expect(zip(peds, all).allSatisfy { $0 + 4 * Engraver.space < $1.from })
        #expect(zip(all, peds.dropFirst()).allSatisfy { $0.to < $1 })
        let right = try #require(row.columns.last).x
        #expect(all[7].to <= Int(right))
    }

    /// A bar that is parted over two rows: a line that is down goes on in the second one, one that has ended does not.
    @Test(arguments: [(1920, [[true, false], [false, true]]), (480, [[true, true]])]) func inABarOverTwoRows(_ end: Int, _ hooks: [[Bool]]) throws {
        // More than 64 places have no room on one row.
        var own = music(3, Array(repeating: "C5:128 D5:128 E5:128 F5:128 G5:128 F5:128 E5:128 D5:128", count: 16).joined(separator: " "), Array(repeating: "C#3+D#3:16 C#4+D#4:16", count: 8).joined(separator: " "))
        for (tick, name) in [(0, "start"), (end, "stop")] { own.bars[1].signs = (own.bars[1].signs ?? []) + [Sheet.Sign(name: "pedal " + name, staff: 1, tick: tick, line: .whole)] }
        let page = try own.engraved(theEngraver, tolerant: true), rows = page.lines.indices.filter { page.lines[$0] == 1..<2 }
        #expect(rows.count == 2)
        #expect(rows.flatMap { lines(page.piece.lines[$0]).map { [$0.begins, $0.ends] } } == hooks)
    }

    /// Bars from the middle of a line have it open where they begin; after a bar with its beginning is gone, no end is left that nobody sees.
    @Test func barsCutOut() throws {
        var own = music(8)
        _ = try own.put("pedal-line", on: notes(own, 1, 1, to: 6, 2))
        _ = try own.put("pedal-line-bars", on: Pick(bars: 6..<8))
        #expect(signs(own.excerpt(2..<4)) == ["1:0 resume line"] && signs(own.excerpt(4..<7)) == ["1:0 resume line", "2:960 stop line", "3:0 start line"])
        #expect(signs(own.excerpt(7..<8)) == ["1:0 start line", "1:1920 stop line"])
        #expect(try own.excerpt(2..<4).engraved(theEngraver).piece.lines.map(lines).map { $0.map { [$0.begins, $0.ends] } } == [[[false, false]]])
        #expect(try signs(Sheet(file: own.excerpt(4..<7).file())) == signs(own.excerpt(4..<7)))
        func pedalled(_ sheet: Sheet) -> Bool { sheet.sounding(tempo: 60).contains { $0.off - $0.on > 2.01 } }
        #expect(pedalled(own.excerpt(2..<4)) && !pedalled(music(2)))
        try own.deleteBars(0..<1)
        #expect(signs(own) == ["6:0 start line", "7:0 change line", "7:1920 stop line"])
        try own.deleteBars(5..<6)
        #expect(signs(own) == ["6:0 start line", "6:1920 stop line"])
    }

    // MARK: Played and judged

    @Test func soundsAndCountsAsPedDoes() throws {
        var line = music(6), ped = line
        for (id, bars) in [("", 0..<2), ("-bars", 2..<6)] { _ = try line.put("pedal-line" + id, on: Pick(bars: bars)); _ = try ped.put("pedal" + id, on: Pick(bars: bars)) }
        func heard(_ sheet: Sheet) -> [[Double]] { sheet.sounding(tempo: 90).map { [Double($0.key), $0.on, $0.off] }.sorted { $0.lexicographicallyPrecedes($1) } }
        #expect(heard(line) == heard(ped) && heard(line) != heard(music(6)))
        func judged(_ sheet: Sheet) throws -> [String] { try sheet.engraved(theEngraver).piece.signs.map { "\($0.kind) \($0.start)" } }
        #expect(try judged(line) == judged(ped))
    }

    // MARK: Print

    /// A star at the end of a row, and the last end of a line, stay within the row, however long the last notes are.
    @Test(arguments: ["C5:1", "C5:2 E5:2", "C5:4 D5:4 E5:4 F5:4", "C5:8 D5:8 E5:8 F5:8 G5:8 F5:8 E5:8 D5:8"], ["pedal", "pedal-line"]) func endsWithTheRow(_ right: String, _ id: String) throws {
        var own = music(30, right)
        for bar in 0..<30 { _ = try own.put(id, on: Pick(bars: bar..<bar + 1)) }
        let print = try PrintedScore(own.written(over: nil), title: "t", composer: "")
        #expect(print.lines.count > 3)
        for line in print.lines {
            let pedals = line.marks.filter { line.groups[$0.group].kind == "pedal" }
            #expect(pedals.count == line.bars.count * (id == "pedal" ? 2 : 1))
            let end = try #require(pedals.map(\.box.maxX).max(), "no pedal on this row"), right = try #require(line.bars.last).upperBound
            #expect(end <= right + 1 && end > right - 400, "\(end) of \(right)")
        }
        for row in try own.engraved(theEngraver).piece.lines {
            let right = try #require(row.columns.last).x, star = row.glyphs.filter { $0.code == 0xE655 }.map { $0.x + 9 * Engraver.space / 5 }.max()
            let end = lines(row).last.map { $0.to < right }
            #expect(star.map { $0 <= right && $0 > right - Engraver.space } ?? end ?? false, "neither a star nor a line, or after the end of the row")
        }
    }

    /// In print a line goes on over the rows as one.
    @Test func aLineOverRowsInPrint() throws {
        var own = music(40)
        _ = try own.put("pedal-line", on: Pick(bars: 0..<40))
        let print = try PrintedScore(own.written(over: nil), title: "t", composer: "")
        #expect(print.lines.count > 3 && print.lines.allSatisfy { line in line.marks.count { line.groups[$0.group].kind == "pedal" } == 1 })
    }
}
