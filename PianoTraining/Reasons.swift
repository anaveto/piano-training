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
    /// So far above and below the line of music the signs may stand: the room that each line has for itself.
    static let room = 10.0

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

extension SightReader.Row {
    /// Of a mark, in the units of the engraving from the left edge on; none where it is not in this line.
    func middle(of place: OwnVerdict.Place) -> CGPoint? {
        if let note = place.note { return drawing.heads[note].map { CGPoint(x: Drawing.margin + $0.x, y: $0.y) } }
        guard place.tick >= Int(line.start), place.tick < Int(line.end), let top = line.staves.first, let bottom = line.staves.last else { return nil }
        return CGPoint(x: Drawing.margin + line.x(Double(place.tick)) + 0.6 * Drawing.space, y: place.staff == 0 ? Double(top) - 2 * Drawing.space : Double(bottom) + 6 * Drawing.space)
    }

    /// A key too many at this place: the staff by its height, the moment by the notes around it.
    func free(_ at: CGPoint) -> OwnVerdict.Place? {
        guard let top = line.staves.first, let bottom = line.staves.last else { return nil }
        let own = Set(passage.piece.notes.map(\.staff)), middle = (Double(top) + Double(bottom) + 4 * Drawing.space) / 2
        let staff = own.count < 2 || line.staves.count < 2 ? own.first ?? 0 : at.y < middle ? 0 : 1, x = at.x - Drawing.margin - 0.6 * Drawing.space
        var low = Double(line.start), high = Double(line.end) - 1
        // The places grow with the time.
        for _ in 0..<20 { let half = (low + high) / 2; if line.x(half) < x { low = half } else { high = half } }
        return OwnVerdict.Place(note: nil, tick: Int(low.rounded()), staff: staff)
    }
}

extension Settings {
    /// Of a sign: dark enough to be read on its own colour.
    func ink(_ mark: Mark) -> Color { color(mark).mix(with: .black, by: 0.62) }
}

extension Passage.Slip {
    /// Of a sign that is 1 high.
    var width: Double {
        switch self {
        case .early, .late, .even, .short, .long: 1.2
        case .downLate, .upEarly, .upLate: 1.4
        case .key(let name, let isSign): isSign || name.count == 1 ? 1 : 1.3
        default: 1
        }
    }

    /// Two that look alike are one sign, as of two naturals in a chord.
    var look: Self { if case .key(let name, true) = self { .key(String(name.suffix(1)), isSign: true) } else { self } }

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
            let sign: Glyph = name.last == "♯" ? .sharp : name.last == "♭" ? .flat : .natural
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

extension SightReader.Row {
    /// What was wrong at one moment in one staff, from the left edge of its heads to the right one, in points.
    struct Entry {
        var slips: [Passage.Slip], info: [String]
        let mark: Mark, staff: Int, left: Double, right: Double
        /// The number of its moment among those of its staff; none for a key too many.
        let place: Int?
    }
    /// A sign on the page. `last`: its line goes on to there.
    struct Sign {
        let slips: [(slip: Passage.Slip, box: CGRect)], mark: Mark, staff: Int, last: Double?
        var info: [String]
        var box: CGRect { slips.reduce(.null) { $0.union($1.box) } }
        /// With its line.
        var whole: CGRect { last.map { box.union(CGRect(x: $0, y: box.midY, width: 0, height: 0)) } ?? box }
    }

    /// What is wrong in this line as far as it is shown, from left to right.
    @MainActor func reasons(_ scale: Double) -> [Entry] {
        // By ear they would tell the answer.
        if passage.tapping?.isByEar == true { return [] }
        let notes = passage.piece.notes, head = 0.6 * Drawing.space
        let own = passage.reasons.filter { reason in
            reason.tick >= Double(line.start) && reason.tick < Double(line.end) && (reason.note.map { passage.shown($0) != nil } ?? passage.isScored(at: reason.tick))
        }
        return Set(own.map(\.staff)).sorted().flatMap { staff -> [Entry] in
            let order = Set(notes.filter { $0.staff == staff && $0.key > 0 && $0.end > $0.start && $0.touch != .grace }.map(\.start)).sorted()
            func entry(_ reasons: [Passage.Reason], _ x: Double, _ place: Int?) -> Entry {
                Entry(slips: reasons.flatMap(\.slips).map(\.look).reduce(into: []) { if !$0.contains($1) { $0.append($1) } }, info: reasons.flatMap(\.info), mark: reasons.contains { $0.mark == .wrong } ? .wrong : .off, staff: staff,
                      left: (Drawing.margin + x - head) * scale, right: (Drawing.margin + x + head) * scale, place: place)
            }
            // Of a chord each reason once; what a wrong key says stands where it was struck.
            let all = Dictionary(grouping: own.filter { $0.staff == staff && $0.note != nil }, by: \.tick).compactMap { tick, reasons -> Entry? in
                guard reasons.contains(where: { !$0.slips.isEmpty }) else { return nil }
                return entry(reasons, reasons.compactMap { drawing.heads[$0.note!]?.x }.min() ?? line.x(tick) + head, order.firstIndex(of: Int(tick)))
            }
            // Keys too many that were struck together are one mistake to the eye.
            let extras = own.filter { $0.staff == staff && $0.note == nil }.sorted { $0.tick < $1.tick }.reduce(into: [[Passage.Reason]]()) { groups, extra in
                if let last = groups.last?.last, last.slips == extra.slips, line.x(extra.tick) - line.x(last.tick) < head { groups[groups.count - 1].append(extra) } else { groups.append([extra]) }
            }
            return (all + extras.map { entry($0, line.x($0[0].tick) + head, nil) }).sorted { $0.left < $1.left }
        }
    }

    /// The signs of this line and where they stand; `scale`: points in a unit of the engraving, `width`: of the line in points.
    @MainActor func signs(_ scale: Double, _ width: Double) -> [Sign] {
        let entries = reasons(scale)
        guard !entries.isEmpty else { return [] }
        let space = Drawing.space * scale
        return Self.signs(entries, high: min(15, max(10, 1.8 * space)), among: obstacles(scale), staves: line.staves.map { Double($0) * scale }, staff: 4 * space,
                          in: CGRect(x: 0, y: 0, width: width, height: Double(line.height) * scale).insetBy(dx: 1, dy: -ReasonsView.room))
    }

    /// `obstacles`: what is drawn; `staves`: the upper line of each, `staff` high.
    static func signs(_ entries: [Entry], high: Double, among obstacles: [CGRect], staves: [Double], staff: Double, in page: CGRect) -> [Sign] {
        var out: [Sign] = [], taken: [CGRect] = []
        let lines = staves.map { CGRect(x: page.minX, y: $0, width: page.width, height: staff) }

        /// The signs of one moment side by side, one above the other, or only the first one: the words name them all.
        func ways(_ slips: [Passage.Slip], _ high: Double) -> [(size: CGSize, boxes: [CGRect], cost: Double)] {
            var x = 0.0, y = 0.0
            let row = slips.map { slip in defer { x += slip.width * high + 1 }; return CGRect(x: x, y: 0, width: slip.width * high, height: high) }
            let column = slips.map { slip in defer { y += high + 1 }; return CGRect(x: 0, y: y, width: slip.width * high, height: high) }
            return (slips.count > 1 ? [(row, 0.0), (column, 0.5), ([row[0]], 6)] : [(row, 0)]).map { boxes, cost in (boxes.reduce(CGRect.null) { $0.union($1) }.size, boxes, cost * high) }
        }

        /// The best free place for one sign or one row of them, over all that is written for its hand; else in a gap, at last on the lines of a staff.
        /// `isTight`: smaller, and farther to the side.
        func place(_ own: ArraySlice<Entry>, isTight: Bool = false) -> Sign? {
            let high = isTight ? 0.8 * high : high
            let first = own.first!, middle = (first.left + first.right) / 2, staffTop = staves[min(first.staff, staves.count - 1)], isUp = first.staff == 0
            var best: (cost: Double, at: CGPoint, boxes: [CGRect])?
            for way in ways(first.slips, high) {
                for shift in own.count > 1 ? [0] : isTight ? [0, -0.5, 0.5, -1, 1, -1.5, 1.5, -2, 2] : [0, -0.25, 0.25, -0.5, 0.5, -1, 1] {
                    let x = min(max(middle - way.size.width / 2 + shift * way.size.width, page.minX), page.maxX - way.size.width), reach = own.count > 1 ? max(x + way.size.width, own.last!.right) : x + way.size.width
                    let cost = way.cost + abs(shift) * way.size.width
                    guard cost < best?.cost ?? .infinity else { continue }
                    let near = obstacles.filter { $0.maxX > x - 1 && $0.minX < reach + 1 }, others = taken.filter { $0.maxX > x - 1.5 && $0.minX < reach + 1.5 }
                    func isFree(_ y: Double) -> Bool {
                        let box = CGRect(x: x, y: y, width: reach - x, height: way.size.height)
                        return box.minY >= page.minY && box.maxY <= page.maxY && !near.contains { $0.intersects(box.insetBy(dx: -1, dy: -1)) } && !others.contains { $0.intersects(box.insetBy(dx: -1.5, dy: -1)) }
                    }
                    func consider(_ y: Double, _ more: Double) { if cost + more < best?.cost ?? .infinity, isFree(y) { best = (cost + more, CGPoint(x: x, y: y), way.boxes) } }
                    // What belongs to the other staff begins halfway between the two.
                    let border = staves.count < 2 ? nil : (staves.min()! + staff + staves.max()!) / 2
                    let mine = near.filter { box in border.map { (box.midY < $0) == (staffTop < $0) } ?? true }
                    let top = min(staffTop, mine.map { Double($0.minY) }.min() ?? staffTop) - 2, bottom = max(staffTop + staff, mine.map { Double($0.maxY) }.max() ?? 0) + 2
                    for step in 0..<12 {
                        let far = Double(step) * high / 4
                        consider(isUp ? top - way.size.height - far : bottom + far, far)
                        consider(isUp ? bottom + far : top - way.size.height - far, far + 2 * high)
                    }
                    guard own.count == 1, best == nil || best!.cost > 5 * high else { continue }
                    for y in stride(from: page.minY, through: page.maxY - way.size.height, by: high / 4) {
                        let isOnLines = lines.contains { $0.intersects(CGRect(x: x, y: y, width: 1, height: way.size.height)) }
                        consider(y, (isOnLines ? 7 : 4) * high + 0.2 * abs(y + way.size.height / 2 - staffTop - staff / 2))
                    }
                }
            }
            guard let best else { return nil }
            let boxes = best.boxes.map { $0.offsetBy(dx: best.at.x, dy: best.at.y) }
            return Sign(slips: Array(zip(first.slips, boxes)), mark: first.mark, staff: first.staff, last: own.count > 1 ? own.last!.right : nil, info: own.flatMap(\.info))
        }

        var left = entries[...]
        while let first = left.first {
            var count = 1
            // Between two notes off the beat lies one on it.
            while let place = left[left.startIndex + count - 1].place, left.count > count, case let next = left[left.startIndex + count], let after = next.place, after == place + 1 || first.slips == [.even] && after == place + 2, next.staff == first.staff, next.slips == first.slips, next.mark == first.mark { count += 1 }
            // A row of notes that has no room for one sign with a line has it for each of them.
            var run = left.prefix(count)
            var sign = count > 1 ? place(run) : nil
            if sign == nil {
                run = left.prefix(1)
                sign = place(run) ?? place(run, isTight: true)
            }
            if let sign {
                taken += sign.last == nil ? sign.slips.map(\.box) : [CGRect(x: sign.box.minX, y: sign.box.minY, width: sign.last! - sign.box.minX, height: sign.box.height)]
                out.append(sign)
            } else if let near = out.indices.filter({ out[$0].staff == first.staff }).last ?? out.indices.last {
                // No room at all: the sign beside it says it too.
                out[near].info += first.info
            }
            left = left.dropFirst(run.count)
        }
        return out
    }

    /// What is drawn in this line, in points: the signs keep clear of it.
    @MainActor func obstacles(_ scale: Double) -> [CGRect] {
        let extras = passage.extras.filter { $0.tick >= Double(line.start) && $0.tick < Double(line.end) }.flatMap { drawing.paths(of: $0, in: self).map(\.boundingRect) }
        return (drawing.boxes + extras).filter { !$0.isNull }.map { CGRect(x: (Drawing.margin + $0.minX) * scale, y: $0.minY * scale, width: $0.width * scale, height: $0.height * scale) }
    }
}

/// What the page says about the sign that was tapped last.
@MainActor @Observable
final class Told {
    struct Open { let line: UUID, sign: SightReader.Row.Sign; var frame: CGRect }
    static let page = "page"
    /// A finger may be so far off a sign.
    static let reach = 22.0

    private(set) var open: Open?
    /// The lines that are on the page, and where; and those whose mistakes the player points out.
    @ObservationIgnored var lines: [UUID: (row: SightReader.Row, width: Double, frame: CGRect)] = [:]
    @ObservationIgnored var marked: [UUID: (row: SightReader.Row, width: Double, frame: CGRect)] = [:]

    /// Where a tap means a mistake: a mark that stands there, else the nearest note, else a key too many in the staff that is nearest.
    func place(_ point: CGPoint, among marks: Set<OwnVerdict.Place>) -> OwnVerdict.Place? {
        guard let own = marked.values.first(where: { $0.frame.insetBy(dx: 0, dy: -Self.reach / 2).contains(point) }) else { return nil }
        let row = own.row, scale = own.frame.width / (Drawing.margin + own.width), at = CGPoint(x: (point.x - own.frame.minX) / scale, y: (point.y - own.frame.minY) / scale)
        func far(_ place: OwnVerdict.Place) -> Double { row.middle(of: place).map { hypot($0.x - at.x, $0.y - at.y) * scale } ?? .infinity }
        func nearest(_ all: [OwnVerdict.Place]) -> OwnVerdict.Place? { all.map { ($0, far($0)) }.filter { $0.1 < Self.reach }.min { $0.1 < $1.1 }?.0 }
        let notes = row.passage.piece.notes
        return nearest(Array(marks)) ?? nearest(row.drawing.heads.keys.filter { row.passage.isPlayed($0) && notes[$0].key > 0 }.map { OwnVerdict.Place(note: $0, tick: notes[$0].start, staff: notes[$0].staff) }) ?? row.free(at)
    }

    /// The sign nearest to a tap opens; the next tap closes it, or opens another one.
    func tap(_ point: CGPoint) {
        var near: Open?, least = (Self.reach, Double.infinity)
        for (id, own) in lines {
            for sign in own.row.signs(own.frame.width / (Drawing.margin + own.width), own.frame.width) {
                let box = sign.whole.offsetBy(dx: own.frame.minX, dy: own.frame.minY)
                let far: (Double, Double) = (hypot(max(box.minX - point.x, 0, point.x - box.maxX), max(box.minY - point.y, 0, point.y - box.maxY)), hypot(box.midX - point.x, box.midY - point.y))
                if far <= least { (near, least) = (Open(line: id, sign: sign, frame: own.frame), far) }
            }
        }
        if let near, let open, near.line == open.line, near.sign.box == open.sign.box { return self.open = nil }
        open = near
    }
    func close() { if open != nil { open = nil } }
    /// The music is scrolled.
    func move(_ line: UUID, _ frame: CGRect) { if open?.line == line, open?.frame != frame { open?.frame = frame } }
}

/// Of the page with the music: a tap near a sign says in words what it means. It neither stops the music nor is it in the way of scrolling and of buttons;
/// the words go with the next tap, or when the music goes on.
struct TellsWhy: ViewModifier {
    let reader: SightReader
    let settings: Settings
    @State private var told = Told()

    func body(content: Content) -> some View {
        content.tellsWhy(told, settings) { point in
            guard reader.verdict.stage == .marking else { return false }
            if let place = told.place(point, among: reader.verdict.marks) { reader.verdict.mark(place) }
            return true
        }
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
    private static let most = 7

    var body: some View {
        let box = open.sign.box.offsetBy(dx: open.frame.minX, dy: open.frame.minY).insetBy(dx: -2, dy: -2), info = open.sign.info
        ZStack(alignment: .topLeading) {
            Color.clear
            RoundedRectangle(cornerRadius: 4).strokeBorder(settings.ink(open.sign.mark), lineWidth: 1.5).frame(width: box.width, height: box.height).offset(x: box.minX, y: box.minY)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(info.prefix(info.count > Self.most ? Self.most - 1 : Self.most).enumerated()), id: \.offset) { Text($0.element) }
                if info.count > Self.most { Text("and \(info.count - Self.most + 1) more").foregroundStyle(.secondary) }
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
