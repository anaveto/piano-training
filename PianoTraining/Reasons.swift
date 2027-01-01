import SwiftUI

/// Beside each yellow and red note a small sign for what was wrong with it: above the staff for the right hand, below it for the left one, and
/// clear of all that is written there. Notes one after the other with the same reason share it, with a line from the first to the last.
/// A tap near a sign says it in words (`TellsWhy`).
struct ReasonsView: View {
    let row: SightReader.Row
    /// Of the page, in the units of the engraving.
    let width: Double
    let settings: Settings
    @Environment(Told.self) private var told: Told?
    @State private var id = UUID()
    private static let room = SightReader.Row.room

    var body: some View {
        Canvas { context, size in
            context.translateBy(x: 0, y: Self.room)
            for sign in row.signs(size.width / (Drawing.margin + width), size.width) {
                let ink = settings.ink(sign.mark)
                for (slip, box) in sign.slips { slip.draw(in: context, box, ink, settings.color(sign.mark)) }
                guard let last = sign.last else { continue }
                var line = Path()
                line.move(to: CGPoint(x: sign.box.maxX + 2, y: sign.box.midY))
                line.addLine(to: CGPoint(x: last, y: sign.box.midY))
                context.stroke(line, with: .color(settings.color(sign.mark).mix(with: .black, by: 0.2)), lineWidth: 1.5)
            }
        }
        .padding(.vertical, -Self.room)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Told.page)) } action: { told?.lines[id] = (row, width, $0); told?.move(id, $0) }
        // Another exercise, or a line that goes on after all, may come to the same place.
        .onChange(of: [ObjectIdentifier(row.passage).hashValue, row.line.strokes.count]) { told?.lines[id]?.row = row }
        .onDisappear { told?.lines[id] = nil }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Where the player says that something went wrong: a ring around the note, or a ring with a cross at the edge of the staff for a key too many.
struct MarksView: View {
    let row: SightReader.Row
    let width: Double
    let marks: Set<OwnVerdict.Place>
    @Environment(Told.self) private var told: Told?
    @State private var id = UUID()
    static let color = Color(hex: 0x4E7F98)

    var body: some View {
        Canvas { context, size in
            let scale = size.width / (Drawing.margin + width), space = Drawing.space * scale
            for mark in marks {
                guard let middle = row.middle(of: mark) else { continue }
                let at = CGPoint(x: middle.x * scale, y: middle.y * scale), half = max(9, 1.25 * space)
                context.stroke(Path(ellipseIn: CGRect(x: at.x - half, y: at.y - half, width: 2 * half, height: 2 * half)), with: .color(Self.color), lineWidth: 2.5)
                guard mark.note == nil else { continue }
                var cross = Path()
                cross.addLines([CGPoint(x: at.x - half / 2, y: at.y), CGPoint(x: at.x + half / 2, y: at.y)])
                cross.addLines([CGPoint(x: at.x, y: at.y - half / 2), CGPoint(x: at.x, y: at.y + half / 2)])
                context.stroke(cross, with: .color(Self.color), lineWidth: 2)
            }
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Told.page)) } action: { told?.marked[id] = (row, width, $0) }
        .onDisappear { told?.marked[id] = nil }
        .allowsHitTesting(false)
        .accessibilityElement().accessibilityLabel("Marked").accessibilityValue("\(marks.filter { row.middle(of: $0) != nil }.count)")
    }
}

extension Settings {
    /// Of a sign: dark enough to be read on its own colour.
    func ink(_ mark: Mark) -> Color { color(mark).mix(with: .black, by: 0.62) }
}

extension Passage.Slip {
    func draw(in context: GraphicsContext, _ box: CGRect, _ ink: Color, _ ground: Color) {
        context.fill(Path(roundedRect: box, cornerRadius: 0.24 * box.height), with: .color(ground.opacity(0.42)))
        let to = CGAffineTransform(translationX: box.minX, y: box.minY).scaledBy(x: box.height, y: box.height)
        for path in paths { context.fill(path.applying(to), with: .color(ink)) }
        guard case .key(let name, false) = self else { return }
        let letter = context.resolve(Text(name.prefix(1)).font(.system(size: 0.92 * box.height, weight: .bold)).foregroundStyle(ink))
        context.draw(letter, at: CGPoint(x: name.count == 1 ? box.midX : box.minX + 0.44 * box.height, y: box.midY))
    }

    /// Lines, bars and arrows, and the signs of the font, in a square of 1 (or as wide as `width`).
    private var paths: [Path] {
        func bar(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> Path { Path(CGRect(x: x, y: y, width: width, height: height)) }
        func shape(_ points: (Double, Double)...) -> Path { Path { $0.addLines(points.map { CGPoint(x: $0.0, y: $0.1) }); $0.closeSubpath() } }
        func glyph(_ code: UInt16, _ height: Double, _ x: Double, _ y: Double = 0.5) -> Path {
            let path = Glyph.path(code), own = path.boundingRect, scale = height / own.height
            return path.applying(CGAffineTransform(translationX: x, y: y).scaledBy(x: scale, y: scale).translatedBy(x: -own.midX, y: -own.midY))
        }
        /// An arrow from one place to another, at one height.
        func arrow(_ from: Double, _ to: Double, _ y: Double, _ size: Double = 0.24) -> Path {
            let way = to < from ? -1.0 : 1, neck = to - way * 1.3 * size
            return shape((from, y - 0.06), (neck, y - 0.06), (neck, y - size), (to, y), (neck, y + size), (neck, y + 0.06), (from, y + 0.06))
        }
        func turned(_ path: Path, _ angle: Double) -> Path { path.applying(CGAffineTransform(translationX: 0.5, y: 0.5).rotated(by: angle).translatedBy(x: -0.5, y: -0.5)) }
        let cross = [bar(0.18, 0.43, 0.64, 0.14), bar(0.43, 0.18, 0.14, 0.64)]
        switch self {
        // The line is the note's time, the arrow goes to where the key came.
        case .early: return [bar(0.96, 0.18, 0.11, 0.64), arrow(0.98, 0.12, 0.5)]
        case .late: return [bar(0.13, 0.18, 0.11, 0.64), arrow(0.22, 1.08, 0.5)]
        // Two notes of one length.
        case .even: return [bar(0.12, 0.3, 0.42, 0.4), bar(0.66, 0.3, 0.42, 0.4)]
        // The frame is the note as it is written, what is filled how long it was held.
        case .short: return [Path(CGRect(x: 0.15, y: 0.27, width: 0.9, height: 0.46)).strokedPath(.init(lineWidth: 0.09)), bar(0.15, 0.27, 0.38, 0.46)]
        case .long: return [bar(0.12, 0.2, 0.42, 0.6), bar(0.54, 0.38, 0.55, 0.24)]
        // The pedal's line under the staves goes down at its left end and up at its right one.
        case .downLate: return [bar(0.14, 0.24, 0.1, 0.56), bar(0.14, 0.7, 0.34, 0.1), arrow(0.42, 1.26, 0.42)]
        case .upEarly: return [bar(1.16, 0.24, 0.1, 0.56), bar(0.92, 0.7, 0.34, 0.1), arrow(0.98, 0.14, 0.42)]
        case .upLate: return [bar(0.38, 0.24, 0.1, 0.56), bar(0.14, 0.7, 0.34, 0.1), arrow(0.42, 1.26, 0.42)]
        case .key(let name, let isSign):
            guard isSign || name.count > 1 else { return [] }
            let sign: Glyph = ["♯": .sharp, "♭": .flat, "𝄪": .doubleSharp, "𝄫": .doubleFlat][name.last!] ?? .natural
            let path = glyph(sign.rawValue, isSign ? 0.82 : 0.64, isSign ? 0.5 : 0.95)
            return [path, path.strokedPath(.init(lineWidth: 0.05))]
        case .missed: return [Path(ellipseIn: CGRect(x: 0.23, y: 0.23, width: 0.54, height: 0.54)).strokedPath(.init(lineWidth: 0.12)), turned(bar(0.45, 0.08, 0.1, 0.84), .pi / 4)]
        // The sign of a trill, or a small note, struck through.
        case .bare(let name): return [glyph(name == "grace note" ? 0xE560 : 0xE566, name == "grace note" ? 0.8 : 0.42, 0.5), turned(bar(0.45, 0.04, 0.09, 0.92), .pi / 4)]
        // Up and down: the same notes, elsewhere.
        case .far: return [turned(arrow(0.5, 1.02, 0.5), .pi / 2), turned(arrow(0.5, -0.02, 0.5), .pi / 2)]
        case .rest: return [glyph(0xE4E5, 0.78, 0.5), turned(bar(0.45, 0.06, 0.1, 0.88), .pi / 3)]
        case .apart: return [Path(ellipseIn: CGRect(x: 0.14, y: 0.54, width: 0.38, height: 0.3)), Path(ellipseIn: CGRect(x: 0.48, y: 0.16, width: 0.38, height: 0.3))]
        case .loud: return [glyph(0xE522, 0.8, 0.5)]
        case .soft: return [glyph(0xE520, 0.62, 0.5, 0.52)]
        case .extra: return cross
        case .wrong: return cross.map { turned($0, .pi / 4) }
        }
    }
}

/// Of the page with the music: a tap near a sign says in words what it means. It neither stops the music nor is it in the way of scrolling and of buttons;
/// the words go with the next tap, or when the music goes on.
struct TellsWhy: ViewModifier {
    let reader: SightReader
    let settings: Settings
    @State private var told = Told()

    func body(content: Content) -> some View {
        content.tellsWhy(told, settings) { told.marks($0, for: reader.verdict) }
            .onChange(of: reader.current) { told.close() }
            .onChange(of: reader.phase) { told.close() }
    }
}

extension View {
    /// `takes`: the tap means something else now.
    func tellsWhy(_ told: Told, _ settings: Settings, takes: @escaping (CGPoint) -> Bool = { _ in false }) -> some View {
        contentShape(Rectangle())
            .onTapGesture(coordinateSpace: .named(Told.page)) { if !takes($0) { told.tap($0) } }
            .overlay { GeometryReader { page in if let open = told.open { WhyView(open: open, settings: settings, page: page.size) } }.allowsHitTesting(false).accessibilityHidden(true) }
            .coordinateSpace(.named(Told.page))
            .environment(told)
    }
}

/// The words of a sign, above it where there is room, and a frame around the sign.
struct WhyView: View {
    let open: Told.Open
    let settings: Settings
    let page: CGSize

    var body: some View {
        let box = open.sign.box.offsetBy(dx: open.frame.minX, dy: open.frame.minY).insetBy(dx: -2, dy: -2)
        ZStack(alignment: .topLeading) {
            Color.clear
            RoundedRectangle(cornerRadius: 4).strokeBorder(settings.ink(open.sign.mark), lineWidth: 1.5).frame(width: box.width, height: box.height).offset(x: box.minX, y: box.minY)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(open.sign.lines.enumerated()), id: \.offset) { Text($0.element) }
                if let more = open.sign.more { Text(more).foregroundStyle(.secondary) }
            }
            .font(.title3).monospacedDigit().fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: min(460, page.width - 48), alignment: .leading).fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(Color.card, in: .rect(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(settings.color(open.sign.mark), lineWidth: 2) }
            .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
            .alignmentGuide(.leading) { -min(max(box.midX - $0.width / 2, 8), page.width - $0.width - 8) }
            .alignmentGuide(.top) { box.minY - $0.height - 6 >= 4 ? $0.height + 6 - box.minY : -box.maxY - 6 }
        }
    }
}
