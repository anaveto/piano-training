import SwiftUI

/// An engraved sheet with its drawings, made once.
struct Plate {
    let engraving: Engraving
    /// Where each bar begins, in ticks, and the end of the last one.
    let begins: [Int]
    let drawings: [Drawing]
    /// Where the bar lines of each line stand, without the first one.
    let edges: [[Double]]

    init(_ sheet: Sheet, tolerant: Bool = true, empty: Bool = false) throws {
        guard let engraver = Library.shared.engraver else { throw Music.Unfit("no engraver") }
        let own = try sheet.engraved(engraver, tolerant: tolerant, empty: empty)
        (engraving, begins, drawings) = (own, sheet.begins, own.piece.lines.map { Drawing($0, of: own.piece) })
        edges = own.piece.lines.map(\.edges)
    }

    /// Music that is no sheet, as an extract to read; notes that are left out, with their stems.
    init(_ piece: Piece, without hidden: Set<Int> = []) {
        let begins = Array(stride(from: 0, to: piece.ticks, by: piece.bar)) + [piece.ticks]
        engraving = Engraving(piece: piece, spots: [], lines: piece.lines.map { line in (begins.lastIndex { $0 <= line.start } ?? 0)..<max(1, begins.firstIndex { $0 >= line.end } ?? begins.count - 1) })
        (self.begins, drawings, edges) = (begins, piece.lines.map { Drawing($0, of: piece, secret: hidden) }, piece.lines.map(\.edges))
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
            return .init(start: line.start, end: line.end, height: line.height, staves: line.staves, columns: line.columns, glyphs: line.glyphs, strokes: line.strokes + strokes + heads, shapes: line.shapes)
        }
        let piece = Piece(exercise: own.exercise, key: own.key, beats: own.beats, unit: own.unit, upbeat: engraving.piece.upbeat, ticks: own.ticks, notes: own.notes, lines: lines, signs: own.signs)
        return Plate(Engraving(piece: piece, spots: engraving.spots, lines: engraving.lines, missing: engraving.missing), begins, piece.lines.map { Drawing($0, of: piece) }, edges)
    }
    private init(_ engraving: Engraving, _ begins: [Int], _ drawings: [Drawing], _ edges: [[Double]]) { (self.engraving, self.begins, self.drawings, self.edges) = (engraving, begins, drawings, edges) }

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
    /// A note dragged up or down, by so many steps; true at the end.
    var drag: ((Engraving.Spot, Int, Bool) -> Void)?
    @State private var dragged: Engraving.Spot?

    private var line: Piece.Line { plate.engraving.piece.lines[number] }
    private var bars: Range<Int> { plate.engraving.lines[number] }

    /// From where to where a bar goes, in the units of the drawing.
    private func span(_ bar: Int) -> ClosedRange<Double> {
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
                    let span = span(bar), top = Double(line.staves[0]) - 2 * Drawing.space, bottom = Double(line.staves[1]) + 6 * Drawing.space
                    context.fill(Path(roundedRect: CGRect(x: span.lowerBound, y: top, width: span.upperBound - span.lowerBound, height: bottom - top), cornerRadius: Drawing.space / 2), with: .color(color))
                }
                plate.drawings[number].ground.forEach { context.fill($0, with: .foreground) }
                for (note, paths) in plate.drawings[number].notes where !hidden.contains(note) {
                    let color: GraphicsContext.Shading = chosen.contains(note) ? .color(.accentColor) : colors[note].map { .color($0) } ?? .foreground
                    paths.forEach { context.fill($0, with: color) }
                }
            }
            .contentShape(.rect)
            .gesture(SpatialTapGesture().onEnded { value in
                let place = CGPoint(x: value.location.x / scale - Drawing.margin, y: value.location.y / scale)
                tap?(note(at: place) ?? rest(at: place), bar(at: place.x))
            }, isEnabled: tap != nil)
            .simultaneousGesture(DragGesture(minimumDistance: 12).onChanged { value in
                let from = CGPoint(x: value.startLocation.x / scale - Drawing.margin, y: value.startLocation.y / scale)
                if dragged == nil { dragged = note(at: from, reach: 1.5) }
                if let dragged { drag?(dragged, Int((-value.translation.height / scale / Drawing.space * 2).rounded()), false) }
            }.onEnded { value in
                if let dragged { drag?(dragged, Int((-value.translation.height / scale / Drawing.space * 2).rounded()), true) }
                dragged = nil
            }, isEnabled: drag != nil)
            .overlay {
                if let position {
                    TimelineView(.animation) { timeline in
                        Canvas { context, _ in
                            guard let tick = position(timeline.date), tick >= Double(line.start), tick < Double(line.end) else { return }
                            let space = Drawing.space * scale, top = Double(line.staves[0]) * scale - 3 * space
                            let x = line.cursor(tick, cursor, beat: plate.engraving.piece.isCompound ? 3 * plate.engraving.piece.beat : plate.engraving.piece.beat, bars: plate.begins, edges: plate.edges[number])
                            context.fill(Path(roundedRect: CGRect(x: (Drawing.margin + x) * scale - 0.4 * space, y: top, width: 2 * space, height: Double(line.staves[1]) * scale + 7 * space - top),
                                              cornerRadius: space / 2), with: .color(.accentColor.opacity(0.22)))
                        }
                    }
                    .allowsHitTesting(false)
                }
            }
        }
        .aspectRatio(Self.width / height, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel("Line \(number + 1), bars \(bars.lowerBound + 1) to \(bars.upperBound)")
    }

    private func bar(at x: Double) -> Int { bars.last { span($0).lowerBound <= x } ?? bars.lowerBound }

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

    /// Without what makes a sign small.
    private static func plain(_ code: Int) -> Int { code >= 0x12000 ? code - 0x4000 : code >= 0x10000 ? code - 0x2000 : code }
}
