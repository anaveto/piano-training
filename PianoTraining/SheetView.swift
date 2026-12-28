import SwiftUI

/// An engraved sheet with its drawings, made once.
struct Plate {
    let engraving: Engraving
    /// Where each bar begins, in ticks, and the end of the last one.
    let begins: [Int]
    let drawings: [Drawing]
    /// Where the bar lines of each line stand, without the first one.
    let edges: [[Double]]

    init(_ sheet: Sheet, most: Int = 4, tolerant: Bool = true, empty: Bool = false, stops: Set<Int> = []) throws {
        guard let engraver = Library.shared.engraver else { throw Music.Unfit("no engraver") }
        let own = try sheet.engraved(engraver, most: most, tolerant: tolerant, empty: empty, stops: stops)
        (engraving, begins, drawings) = (own, sheet.begins, own.piece.lines.map { Drawing($0, of: own.piece) })
        edges = own.piece.lines.map(\.edges)
    }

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
    var chosen: Set<Int> = []
    /// Where the bar that moves stands, in ticks, at a time.
    var position: ((Date) -> Double?)?
    var cursor = Cursor.notes
    var tap: ((Engraving.Spot?, Int) -> Void)?
    /// A note dragged up or down, by so many steps; true at the end.
    var drag: ((Engraving.Spot, Int, Bool) -> Void)?
    /// A finger that goes sideways over notes, or draws a frame around them: those in it; true at the end.
    var frame: ((Set<Engraving.Spot>, Bool) -> Void)?
    @State private var dragged: Engraving.Spot?
    @State private var framed: CGRect?

    private var line: Piece.Line { plate.engraving.piece.lines[number] }
    fileprivate var bars: Range<Int> { plate.engraving.lines[number] }

    /// From where to where a bar goes, in the units of the drawing.
    fileprivate func span(_ bar: Int) -> ClosedRange<Double> {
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
                for (note, paths) in plate.drawings[number].notes {
                    let color: GraphicsContext.Shading = chosen.contains(note) ? .color(.accentColor) : .foreground
                    paths.forEach { context.fill($0, with: color) }
                }
            }
            .contentShape(.rect)
            .gesture(SpatialTapGesture().onEnded { value in
                let place = CGPoint(x: value.location.x / scale - Drawing.margin, y: value.location.y / scale)
                tap?(note(at: place) ?? rest(at: place), bar(at: place.x))
            }, isEnabled: tap != nil)
            .simultaneousGesture(DragGesture(minimumDistance: 12).onChanged { value in
                let from = CGPoint(x: value.startLocation.x / scale - Drawing.margin, y: value.startLocation.y / scale), to = CGPoint(x: value.location.x / scale - Drawing.margin, y: value.location.y / scale)
                if frame != nil, framed != nil || dragged == nil && abs(value.translation.width) > abs(value.translation.height) {
                    framed = around(from, to)
                    frame?(inside(framed!), false)
                    return
                }
                if dragged == nil { dragged = note(at: from, reach: 1.5) }
                if let dragged { drag?(dragged, Int((-value.translation.height / scale / Drawing.space * 2).rounded()), false) }
            }.onEnded { value in
                if let framed { frame?(inside(framed), true) }
                framed = nil
                if let dragged { drag?(dragged, Int((-value.translation.height / scale / Drawing.space * 2).rounded()), true) }
                dragged = nil
            }, isEnabled: drag != nil)
            .overlay {
                if let framed {
                    RoundedRectangle(cornerRadius: 6).fill(Color.accentColor.opacity(0.1)).stroke(Color.accentColor, lineWidth: 1.5)
                        .frame(width: framed.width * scale, height: framed.height * scale).position(x: (framed.midX + Drawing.margin) * scale, y: framed.midY * scale).allowsHitTesting(false)
                }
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

    /// A flat frame takes the whole staff that it lies on.
    private func around(_ a: CGPoint, _ b: CGPoint) -> CGRect {
        let box = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y)), space = Drawing.space
        guard box.height < 4 * space else { return box }
        let middle = (Double(line.staves[0]) + 4 * space + Double(line.staves[1])) / 2
        return box.midY < middle ? CGRect(x: box.minX, y: 0, width: box.width, height: middle) : CGRect(x: box.minX, y: middle, width: box.width, height: Double(line.height) - middle)
    }

    private func inside(_ frame: CGRect) -> Set<Engraving.Spot> {
        // Of a flat frame a note counts by its staff, however far above or below it stands.
        let middle = (Double(line.staves[0]) + 4 * Drawing.space + Double(line.staves[1])) / 2, half = frame.minY == 0 && abs(frame.maxY - middle) < 1 ? 0 : abs(frame.minY - middle) < 1 && abs(frame.maxY - Double(line.height)) < 1 ? 1 : nil
        return Set(line.heads.filter { head in
            let x = Double(head.x) + 0.6 * Drawing.space, y = Double(head.y)
            return x >= frame.minX && x <= frame.maxX && (half.map { plate.engraving.piece.notes[head.note].staff == $0 } ?? (y >= frame.minY && y <= frame.maxY))
        }.map { plate.engraving.spots[$0.note] })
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

    /// The number of each bar above it: a tap or a finger that goes along them chooses whole bars.
    struct Numbers: View {
        let line: SheetLine
        var chosen: Range<Int>?
        /// As printed editions number them.
        let name: (Int) -> Int
        /// From the bar where the finger came down to the one where it is; true at the end.
        let choose: (Int, Int, Bool) -> Void

        var body: some View {
            GeometryReader { area in
                let scale = area.size.width / SheetLine.width
                ZStack(alignment: .topLeading) {
                    Color.clear
                    ForEach(line.bars, id: \.self) { bar in
                        let span = line.span(bar), isIn = chosen?.contains(bar) == true
                        Text(name(bar) == 0 ? "Upbeat" : "\(name(bar))").lineLimit(1).font(.footnote.monospacedDigit().weight(isIn ? .bold : .regular)).foregroundStyle(isIn ? Color.primary : .secondary)
                            .padding(.leading, 6).frame(width: max(24, (span.upperBound - span.lowerBound) * scale - 3), height: area.size.height, alignment: .leading)
                            .background(isIn ? Color.button : Color.track.opacity(0.35), in: .rect(cornerRadius: 5))
                            .accessibilityElement().accessibilityLabel(name(bar) == 0 ? "Upbeat" : "Bar number \(name(bar))").accessibilityAddTraits(isIn ? [.isButton, .isSelected] : .isButton)
                            .offset(x: (span.lowerBound + Drawing.margin) * scale)
                    }
                }
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0).onChanged { value in choose(place(value.startLocation.x, scale), place(value.location.x, scale), false) }
                    .onEnded { value in choose(place(value.startLocation.x, scale), place(value.location.x, scale), true) })
            }
            .frame(height: 28)
        }
        private func place(_ x: Double, _ scale: Double) -> Int { line.bar(at: x / scale - Drawing.margin) }
    }

    /// Without what makes a sign small.
    private static func plain(_ code: Int) -> Int { code >= 0x12000 ? code - 0x4000 : code >= 0x10000 ? code - 0x2000 : code }
}
