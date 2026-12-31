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

/// One line of a sheet that can be touched: which bar, and which note is nearest.
struct SheetLine: View {
    static let width = Drawing.margin + Double(Engraver.width * Engraver.space)

    let plate: Plate
    let number: Int
    /// The colour behind a bar, and the notes that are chosen.
    var tint: (Int) -> Color? = { _ in nil }
    var chosen: Set<Int> = [], hidden: Set<Int> = [], colors: [Int: Color] = [:]
    /// Where the bar that moves stands, in ticks, at a time.
    var position: ((Date) -> Double?)?
    var cursor = Cursor.notes
    var tap: ((Engraving.Spot?, Int) -> Void)?
    /// Notes are written next: a tap anywhere on the staff of an empty bar means its rest, not the bar.
    var fillsRests = false
    /// The one chosen note, which a finger drags up or down by so many steps; true at the end. A finger that comes down anywhere else scrolls.
    var handle: Engraving.Spot?
    var drag: ((Engraving.Spot, Int, Bool) -> Void)?

    private var line: Piece.Line { plate.engraving.piece.lines[number] }
    fileprivate var bars: Range<Int> { plate.engraving.lines[number] }

    /// From where to where a bar goes, in the units of the drawing.
    func span(_ bar: Int) -> ClosedRange<Double> {
        let edges = plate.edges[number], place = bar - bars.lowerBound
        if edges.count == bars.count { return (place == 0 ? line.x(Double(line.start)) - 1.2 * Drawing.space : edges[place - 1])...edges[place] }
        let from = line.x(Double(plate.begins[bar])) - (bar == bars.lowerBound ? 1.2 : 0.8) * Drawing.space
        return from...max(from, line.x(Double(plate.begins[bar + 1])) - (bar + 1 == bars.upperBound ? 0 : 0.8) * Drawing.space)
    }

    var body: some View {
        let height = Double(line.height)
        GeometryReader { area in
            let scale = area.size.width / Self.width
            Canvas { context, _ in
                context.scaleBy(x: scale, y: scale)
                context.translateBy(x: Drawing.margin, y: 0)
                for bar in bars {
                    guard let color = tint(bar) else { continue }
                    let span = span(bar), top = Double(line.staves[0]) - 2 * Drawing.space, bottom = Double(line.staves.last!) + 6 * Drawing.space
                    context.fill(Path(roundedRect: CGRect(x: span.lowerBound, y: top, width: span.upperBound - span.lowerBound, height: bottom - top), cornerRadius: Drawing.space / 2), with: .color(color))
                }
                plate.drawings[number].draw(in: context) { hidden.contains($0) ? nil : chosen.contains($0) ? .color(.accentColor) : colors[$0].map { .color($0) } ?? .foreground }
            }
            .contentShape(.rect)
            .gesture(SpatialTapGesture().onEnded { value in
                let place = CGPoint(x: value.location.x / scale - Drawing.margin, y: value.location.y / scale)
                tap?(note(at: place) ?? (fillsRests ? rest(at: place) : nil), bar(at: place.x))
            }, isEnabled: tap != nil)
            .overlay {
                if let handle, let drag, let head = line.heads.first(where: { let own = plate.engraving.spots[$0.note]; return own.place == handle.place && (handle.pitch == nil || own.pitch == handle.pitch) }) {
                    let middle = CGPoint(x: (Double(head.x) + 0.6 * Drawing.space + Drawing.margin) * scale, y: Double(head.y) * scale)
                    Handle(step: scale * Drawing.space / 2) { drag(handle, $0, $1) } tap: { place in
                        let own = hit(CGPoint(x: middle.x - Handle.size.width / 2 + place.x, y: middle.y - Handle.size.height / 2 + place.y), width: area.size.width, reach: 3)
                        tap?(own.spot ?? handle, own.bar)
                    }
                    .position(middle)
                }
                if let position {
                    MovingBar(line: line, width: Self.width) { date in
                        guard let tick = position(date), tick >= Double(line.start), tick < Double(line.end) else { return nil }
                        return line.cursor(tick, cursor, beat: plate.beats[plate.beats.number(at: tick)].tick, bars: plate.begins, edges: plate.edges[number])
                    }
                }
            }
        }
        .aspectRatio(Self.width / height, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel("Line \(number + 1), bars \(bars.lowerBound + 1) to \(bars.upperBound)")
    }

    /// The note at a place of the view, or the nearest one within so many spaces, and the bar.
    func hit(_ place: CGPoint, width: Double, reach: Double) -> (spot: Engraving.Spot?, bar: Int) {
        let scale = width / Self.width, own = CGPoint(x: place.x / scale - Drawing.margin, y: place.y / scale)
        return (note(at: own, reach: reach), bar(at: own.x))
    }

    /// A line whose bars can be chosen (BarChoice.swift): each from above the upper staff to below the lower one.
    func stands(in places: BarPlaces) -> some View {
        let top = Double(line.staves[0]) - 2 * Drawing.space, bottom = Double(line.staves.last!) + 6 * Drawing.space
        return stands(in: places, Dictionary(uniqueKeysWithValues: bars.map { bar in
            let span = span(bar)
            return (bar, CGRect(x: (span.lowerBound + Drawing.margin) / Self.width, y: top / Self.width, width: (span.upperBound - span.lowerBound) / Self.width, height: (bottom - top) / Self.width))
        }))
    }

    fileprivate func bar(at x: Double) -> Int { bars.last { span($0).lowerBound <= x } ?? bars.lowerBound }

    /// The head or rest that is nearest, in so many spaces.
    private func note(at place: CGPoint, reach: Double = 2.5) -> Engraving.Spot? {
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

    /// The number of each bar above it: a tap chooses the bar. On a page to read, without a choice, they stand as in print.
    struct Numbers: View {
        let line: SheetLine
        var shown = BarNumbers.bars, chosen: Range<Int>?
        /// As printed editions number them.
        let name: (Int) -> Int
        var choose: ((Int) -> Void)?
        static let height = 28.0

        /// In print the first line needs no number, an upbeat has none, and a bar that goes over several lines has it once.
        private var printed: [Int] {
            let own = line.bars.filter { name($0) > 0 && (line.number == 0 || !line.plate.engraving.lines[line.number - 1].contains($0)) }
            return shown == .bars ? own : own.filter { shown == .lines && $0 == line.bars.lowerBound && name($0) > 1 }
        }

        var body: some View {
            if let choose { buttons(choose) } else if !printed.isEmpty {
                GeometryReader { area in
                    ForEach(printed, id: \.self) { bar in
                        Text("\(name(bar))").font(.footnote.monospacedDigit()).foregroundStyle(.secondary).lineLimit(1).fixedSize()
                            .offset(x: ((bar == line.bars.lowerBound ? 0 : line.span(bar).lowerBound) + Drawing.margin) * area.size.width / SheetLine.width)
                    }
                }
                .frame(height: 16)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("bar numbers")
            }
        }

        private func buttons(_ choose: @escaping (Int) -> Void) -> some View {
            GeometryReader { area in
                let scale = area.size.width / SheetLine.width
                ZStack(alignment: .topLeading) {
                    Color.clear
                    ForEach(line.bars, id: \.self) { bar in
                        let span = line.span(bar), isIn = chosen?.contains(bar) == true
                        Text(name(bar) == 0 ? "Upbeat" : "\(name(bar))").lineLimit(1).font(.footnote.monospacedDigit().weight(isIn ? .bold : .regular)).foregroundStyle(isIn ? Color.primary : .secondary)
                            .padding(.leading, 6).frame(width: max(24, (span.upperBound - span.lowerBound) * scale - 3), height: area.size.height, alignment: .leading)
                            .background(isIn ? Color.button : Color.track.opacity(0.35), in: .rect(cornerRadius: 5))
                            .offset(x: (span.lowerBound + Drawing.margin) * scale)
                    }
                }
                .contentShape(.rect)
                .gesture(SpatialTapGesture().onEnded { value in choose(line.bar(at: value.location.x / scale - Drawing.margin)) })
            }
            .frame(height: Self.height)
            // The bars themselves have their names (BarChoice.swift).
            .accessibilityHidden(true)
        }
    }

    /// Without what makes a sign small.
    private static func plain(_ code: Int) -> Int { code >= 0x12000 ? code - 0x4000 : code >= 0x10000 ? code - 0x2000 : code }
}

/// What a finger takes hold of at the chosen note: it goes up or down by whole steps. A tap goes to the note under the finger, which may be the one beside it.
private struct Handle: View {
    static let size = CGSize(width: 44, height: 56)
    let step: Double
    let drag: (Int, Bool) -> Void, tap: (CGPoint) -> Void
    /// Falls back to nothing also when the system ends the finger's way.
    @GestureState private var steps: Int?

    var body: some View {
        Color.clear.frame(width: Self.size.width, height: Self.size.height).contentShape(.rect)
            // The page's measure: the note itself moves under the finger.
            .highPriorityGesture(DragGesture(minimumDistance: 0, coordinateSpace: .global)
                .updating($steps) { value, steps, _ in if steps != nil || abs(value.translation.height) > 6 { steps = Int((-value.translation.height / step).rounded()) } })
            .simultaneousGesture(SpatialTapGesture().onEnded { tap($0.location) })
            .onChange(of: steps) { old, new in if let new { drag(new, false) } else if let old { drag(old, true) } }
    }
}
