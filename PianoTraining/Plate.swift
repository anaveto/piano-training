import os
import SwiftUI

/// What the log said last of bars that could not be drawn.
private enum Undrawn {
    private static let last = OSAllocatedUnfairLock(initialState: "")
    static func isNew(_ bars: String) -> Bool { last.withLock { old in defer { old = bars }; return old != bars } }
}

/// An engraved sheet with its drawings, made once.
struct Plate {
    let engraving: Engraving
    /// Where each bar begins, in ticks, and the end of the last one.
    let begins: [Int]
    let drawings: [Drawing]
    /// Where the bar lines of each line stand, without the first one.
    let edges: [[Double]]
    let beats: Beats

    /// `above`: another one's part of the same bars, over these.
    init(_ sheet: Sheet, most: Int = 4, tolerant: Bool = true, empty: Bool = false, stops: Set<Int> = [], above: Sheet? = nil) throws {
        guard let engraver = Library.shared.engraver else { throw Music.Unfit("no engraver") }
        let own = try sheet.engraved(engraver, most: most, tolerant: tolerant, flows: true, empty: empty, stops: stops, above: above)
        (engraving, begins, drawings) = (own, sheet.begins, own.piece.lines.map { Drawing($0, of: own.piece) })
        (edges, beats) = (own.piece.lines.map(\.edges), Beats(own.piece))
        guard !own.reasons.isEmpty else { return }
        let bars = own.reasons.sorted { $0.key < $1.key }.map { "\(sheet.name($0.key..<$0.key + 1)): \($0.value)" }.joined(separator: "; ")
        // Once for the same bars: the page is made anew with each change.
        if Undrawn.isNew(bars) { log.error("not drawn, \(bars), \((try? JSONEncoder().encode(sheet)).map { log.keep($0, "sheet.json") } ?? "not kept")") }
    }

    /// Music that is no sheet, as an extract to read; notes that are left out, with their stems.
    init(_ piece: Piece, without hidden: Set<Int> = []) {
        let begins = piece.begins
        engraving = Engraving(piece: piece, spots: [], lines: piece.lines.map { line in (begins.lastIndex { $0 <= line.start } ?? 0)..<max(1, begins.firstIndex { $0 >= line.end } ?? begins.count - 1) })
        (self.begins, drawings, edges, beats) = (begins, piece.lines.map { Drawing($0, of: piece, secret: hidden) }, piece.lines.map(\.edges), Beats(piece))
    }

    /// A group of notes of one hand, from the tick of its first to that of its last one.
    struct Bracket: Equatable { let staff: Int, from: Int, to: Int }
    struct Arrow: Equatable { let staff: Int, tick: Int }

    /// The same with fingers above the upper staff and below the lower one, from the lowest note up, brackets over groups of a hand, and arrows to single notes.
    func numbered(_ numbers: [(staff: Int, tick: Int, fingers: [Int])], groups: [Bracket] = [], arrows: [Arrow] = []) -> Plate {
        // A row of its own for the brackets, outside the numbers.
        let rows = numbers.map { row -> (staff: Int, tick: Int, fingers: [Int]) in
            guard groups.contains(where: { $0.staff == row.staff }) || arrows.contains(where: { $0.staff == row.staff }) else { return row }
            return (row.staff, row.tick, row.staff == 0 ? row.fingers + [0] : [0] + row.fingers)
        }
        let own = Piece(lines: [engraving.piece], numbers: rows), lines = own.lines.map { line -> Piece.Line in
            let space = Engraver.space, strokes = groups.filter { $0.from < line.end && $0.to >= line.start }.flatMap { group -> [Piece.Stroke] in
                let left = Int(line.x(Double(max(line.start, group.from)))), right = Int(line.x(Double(group.to))) + space * 5 / 4, y = group.staff == 0 ? space : line.height - space, end = group.staff == 0 ? y + space * 2 / 3 : y - space * 2 / 3
                return [.init(note: -1, x1: left, y1: y, x2: right, y2: y, width: 24), .init(note: -1, x1: left, y1: y, x2: left, y2: end, width: 24), .init(note: -1, x1: right, y1: y, x2: right, y2: end, width: 24)]
            }
            let heads = arrows.filter { $0.tick >= line.start && $0.tick < line.end }.flatMap { arrow -> [Piece.Stroke] in
                let x = Int(line.x(Double(arrow.tick))) + space * 5 / 8, side = arrow.staff == 0 ? 1 : -1, begin = arrow.staff == 0 ? space : line.height - space, tip = begin + side * space * 3 / 2, back = tip - side * space * 2 / 3
                return [.init(note: -1, x1: x, y1: begin, x2: x, y2: tip, width: 30), .init(note: -1, x1: x - space / 2, y1: back, x2: x, y2: tip, width: 30), .init(note: -1, x1: x + space / 2, y1: back, x2: x, y2: tip, width: 30)]
            }
            return .init(start: line.start, end: line.end, height: line.height, staves: line.staves, columns: line.columns, glyphs: line.glyphs, strokes: line.strokes + strokes + heads, shapes: line.shapes, words: line.words)
        }
        let plain = engraving.piece, piece = Piece(exercise: own.exercise, key: own.key, beats: own.beats, unit: own.unit, upbeat: plain.upbeat, ticks: own.ticks, notes: own.notes, lines: lines, signs: own.signs, sung: plain.sung, swings: plain.swings, extras: plain.extras, counted: plain.counted)
        return Plate(Engraving(piece: piece, spots: engraving.spots, lines: engraving.lines, missing: engraving.missing), begins, piece.lines.map { Drawing($0, of: piece) }, edges, beats)
    }
    private init(_ engraving: Engraving, _ begins: [Int], _ drawings: [Drawing], _ edges: [[Double]], _ beats: Beats) { (self.engraving, self.begins, self.drawings, self.edges, self.beats) = (engraving, begins, drawings, edges, beats) }

    /// The notes of the drawing that stand for a note, or a chord, of the sheet.
    func notes(_ spot: Engraving.Spot) -> Set<Int> {
        Set(engraving.spots.indices.filter { let own = engraving.spots[$0]; return own.bar == spot.bar && own.voice == spot.voice && own.event == spot.event && (spot.pitch == nil || own.pitch == spot.pitch) })
    }
}

/// One line of an engraved sheet (SheetView.swift): where its bars and signs stand, what a finger at a place means, and which bars have a number.
struct PlateLine {
    static let width = Drawing.margin + Double(Engraver.width * Engraver.space)

    let plate: Plate
    let number: Int

    var line: Piece.Line { plate.engraving.piece.lines[number] }
    var bars: Range<Int> { plate.engraving.lines[number] }

    /// From where to where a bar goes, in the units of the drawing.
    func span(_ bar: Int) -> ClosedRange<Double> {
        let edges = plate.edges[number], place = bar - bars.lowerBound
        if edges.count == bars.count { return (place == 0 ? line.x(Double(line.start)) - 1.2 * Drawing.space : edges[place - 1])...edges[place] }
        let from = line.x(Double(plate.begins[bar])) - (bar == bars.lowerBound ? 1.2 : 0.8) * Drawing.space
        return from...max(from, line.x(Double(plate.begins[bar + 1])) - (bar + 1 == bars.upperBound ? 0 : 0.8) * Drawing.space)
    }

    /// The colour behind a bar, and where it can be chosen: from above the upper staff to below the lower one.
    func box(_ bar: Int) -> CGRect {
        let span = span(bar), top = Double(line.staves[0]) - 2 * Drawing.space, bottom = Double(line.staves.last!) + 6 * Drawing.space
        return CGRect(x: span.lowerBound, y: top, width: span.upperBound - span.lowerBound, height: bottom - top)
    }
    /// All of them, as parts of the width of the line.
    var boxes: [Int: CGRect] {
        Dictionary(uniqueKeysWithValues: bars.map { bar in
            let box = box(bar)
            return (bar, CGRect(x: (box.minX + Drawing.margin) / Self.width, y: box.minY / Self.width, width: box.width / Self.width, height: box.height / Self.width))
        })
    }

    // MARK: What a finger means

    /// `fillsRests`: a tap anywhere on the staff of an empty bar means its rest, not the bar.
    func tapped(_ place: CGPoint, width: Double, fillsRests: Bool) -> (spot: Engraving.Spot?, bar: Int) {
        let scale = width / Self.width, own = CGPoint(x: place.x / scale - Drawing.margin, y: place.y / scale)
        return (note(at: own) ?? (fillsRests ? rest(at: own) : nil), bar(at: own.x))
    }

    /// The note at a place of the view, or the nearest one within so many spaces, and the bar.
    func hit(_ place: CGPoint, width: Double, reach: Double) -> (spot: Engraving.Spot?, bar: Int) {
        let scale = width / Self.width, own = CGPoint(x: place.x / scale - Drawing.margin, y: place.y / scale)
        return (note(at: own, reach: reach), bar(at: own.x))
    }

    func bar(at x: Double) -> Int { bars.last { span($0).lowerBound <= x } ?? bars.lowerBound }

    /// The head or rest that is nearest, in so many spaces.
    func note(at place: CGPoint, reach: Double = 2.5) -> Engraving.Spot? {
        let signs = line.glyphs.filter { $0.note >= 0 && ((0xE0A0...0xE0FF).contains(Self.plain($0.code)) || (0xE4E0...0xE4FF).contains(Self.plain($0.code))) }
        func far(_ sign: Piece.Glyph) -> Double { hypot(Double(sign.x) + 0.6 * Drawing.space - place.x, Double(sign.y) - place.y) }
        guard let best = signs.min(by: { far($0) < far($1) }), far(best) < reach * Drawing.space else { return nil }
        return plate.engraving.spots[best.note]
    }

    /// The rest that fills the bar on the staff that was touched.
    private func rest(at place: CGPoint) -> Engraving.Spot? {
        let span = span(bar(at: place.x))
        return line.glyphs.first { $0.note >= 0 && Self.plain($0.code) == 0xE4E3 && span.contains(Double($0.x)) && abs(Double($0.y) - place.y) < 5 * Drawing.space }.map { plate.engraving.spots[$0.note] }
    }

    /// The head of a note, or of any note of a chord.
    func head(_ handle: Engraving.Spot) -> Piece.Glyph? {
        line.heads.first { let own = plate.engraving.spots[$0.note]; return own.place == handle.place && (handle.pitch == nil || own.pitch == handle.pitch) }
    }

    /// Without what makes a sign small.
    private static func plain(_ code: Int) -> Int { code >= 0x12000 ? code - 0x4000 : code >= 0x10000 ? code - 0x2000 : code }

    // MARK: What stands there

    /// Where the bar that moves stands at a time of the music, while that is in this line.
    func cursor(_ tick: Double?, _ cursor: Cursor) -> Double? {
        guard let tick, tick >= Double(line.start), tick < Double(line.end) else { return nil }
        return line.cursor(tick, cursor, beat: plate.beats[plate.beats.number(at: tick)].tick, bars: plate.begins, edges: plate.edges[number])
    }

    /// In print the first line needs no number, an upbeat has none, and a bar that goes over several lines has it once. `name`: as printed editions number them.
    func printed(_ shown: BarNumbers, _ name: (Int) -> Int) -> [Int] {
        let own = bars.filter { name($0) > 0 && (number == 0 || !plate.engraving.lines[number - 1].contains($0)) }
        return shown == .bars ? own : own.filter { shown == .lines && $0 == bars.lowerBound && name($0) > 1 }
    }
    /// Above a bar that can be chosen.
    static func label(_ name: Int) -> String { name == 0 ? "Upbeat" : "\(name)" }
}

/// A finger that holds the chosen note: it goes up or down by whole steps.
enum HandleSteps {
    /// A finger that only trembles holds still. `height`: how far it went down; `step`: the height of one step.
    static func steps(_ old: Int?, _ height: Double, _ step: Double) -> Int? { old != nil || abs(height) > 6 ? Int((-height / step).rounded()) : nil }
    /// What is told of it: each new number of steps, and the last one once more when the finger is gone.
    static func told(_ old: Int?, _ new: Int?) -> (steps: Int, isOver: Bool)? { new.map { ($0, false) } ?? old.map { ($0, true) } }
}
