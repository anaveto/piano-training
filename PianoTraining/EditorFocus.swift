import SwiftUI

/// The buttons that move what is chosen: each names its step, and one held down goes on. The names are never cut off: in a narrower window they stand in two rows,
/// and in one beside another app below their arrows.
struct FocusButtons: View {
    let go: (Step) -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                ForEach(Step.along, id: \.self) { pair($0, false) }
                Spacer().frame(width: 4)
                ForEach(Step.upright, id: \.self) { pair($0, true) }
            }
            rows(isBelow: false)
            rows(isBelow: true)
        }
    }

    private func rows(isBelow: Bool) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) { ForEach(Step.along, id: \.self) { pair($0, false, isBelow: isBelow) } }
            HStack(spacing: 6) { ForEach(Step.upright, id: \.self) { pair($0, true, isBelow: isBelow) } }
        }
    }

    private func pair(_ size: Step.Size, _ isUpright: Bool, isBelow: Bool = false) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                button(Step(size: size, isUpright: isUpright, isOn: false))
                if isBelow { Spacer(minLength: 0) } else { Text(size.rawValue).font(.callout).fixedSize().frame(maxWidth: .infinity).accessibilityHidden(true) }
                button(Step(size: size, isUpright: isUpright, isOn: true))
            }
            if isBelow { Text(size.rawValue).font(.caption).fixedSize().padding(.bottom, 6).accessibilityHidden(true) }
        }
        .background(Color.button.opacity(0.55), in: .rect(cornerRadius: 8))
    }

    private func button(_ step: Step) -> some View {
        Button { go(step) } label: {
            Image(systemName: step.isUpright ? step.isOn ? "arrow.down" : "arrow.up" : step.isOn ? "arrow.right" : "arrow.left").font(.body.weight(.semibold)).frame(minWidth: 44, minHeight: 44).contentShape(.rect)
        }
        .buttonStyle(.plain).buttonRepeatBehavior(.enabled).accessibilityLabel(step.name)
    }
}

/// What a finger takes hold of at the chosen note, or at the first and the last of several. How it begins decides what it is to its end: up or down moves the notes,
/// sideways chooses up to where the finger stands, over bar lines and rows. A tap goes to the note under the finger, which may be the one beside it.
struct NoteHandles: View {
    let zoom: Zoom
    /// Where the ends stand on the page, and half a space there.
    let ends: [CGPoint], step: Double
    /// Up or down by so many steps; from the first or the last one to a place; true at the end.
    let move: (Int, Bool) -> Void, draw: (Int, CGPoint, Bool) -> Void, tap: (CGPoint) -> Void
    /// The one under the finger stays where it was, whatever is chosen meanwhile.
    @State private var held: (index: Int, place: CGPoint)?
    @State private var origin = CGPoint.zero

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear.allowsHitTesting(false).onGeometryChange(for: CGPoint.self) { $0.frame(in: .global).origin } action: { origin = $0 }
            ForEach(0..<2, id: \.self) { index in
                if let place = held.map({ $0.index == index ? $0.place : nil }) ?? (ends.indices.contains(index) ? ends[index] : nil) {
                    NoteHandle(zoom: zoom, step: step, origin: origin) { move($0, $1) } draw: { draw(index, $0, $1) } tap: { tap($0) } hold: { held = $0 ? (index, place) : nil }.position(place)
                }
            }
        }
    }
}

private struct NoteHandle: View {
    private struct Finger: Equatable {
        enum Way { case pitch, notes }
        var way: Way?, place: CGPoint, steps = 0
    }
    let zoom: Zoom, step: Double, origin: CGPoint
    let move: (Int, Bool) -> Void, draw: (CGPoint, Bool) -> Void, tap: (CGPoint) -> Void, hold: (Bool) -> Void
    @State private var edge = PageEdge()
    /// Falls back to nothing also when the system ends the finger's way.
    @GestureState private var finger: Finger?
    @State private var mark = 0

    var body: some View {
        Color.clear.frame(width: 44, height: 56).contentShape(.rect)
            .highPriorityGesture(DragGesture(minimumDistance: 0, coordinateSpace: .named(BarPlaces.space)).updating($finger) { value, finger, _ in
                var own = finger ?? Finger(way: nil, place: value.location)
                let (x, y) = (abs(value.translation.width), abs(value.translation.height))
                if own.way == nil, max(x, y) > 8 { own.way = y > 2 * x ? .pitch : .notes }
                (own.place, own.steps) = (value.location, Int((-value.translation.height / step).rounded()))
                finger = own
            })
            .simultaneousGesture(SpatialTapGesture(coordinateSpace: .named(BarPlaces.space)).onEnded { if !zoom.isOver(mark) { tap($0.location) } })
            .onChange(of: finger) { old, new in
                if old == nil { mark = zoom.mark() }
                // Two fingers make the page larger: what this one did is given back, and it does nothing more.
                guard !zoom.isOver(mark) else { edge.end(); return hold(false) }
                guard let own = new ?? old, let way = own.way else { return }
                let isFirst = old?.way == nil, isLast = new == nil
                if isFirst { hold(true) }
                switch way {
                case .pitch: move(own.steps, isLast)
                case .notes:
                    let screen = CGPoint(x: origin.x + own.place.x, y: origin.y + own.place.y)
                    if isFirst { edge.begin(screen, at: own.place) { draw($0, false) } } else { edge.move(screen, at: own.place) }
                    if isLast { edge.end() }
                    draw(own.place, isLast)
                }
                if isLast { hold(false) }
            }
    }
}

/// Behind the chosen notes of one line: those that follow each other in one band.
struct ChosenGround: View {
    let line: Piece.Line, spots: [Engraving.Spot], chosen: Set<Int>
    /// The voice of its staff in which a note is.
    let lane: (Engraving.Spot) -> [Int]

    /// A head or a rest, also a small one.
    static func isNote(_ code: Int) -> Bool {
        let own = PlateLine.plain(code)
        return (0xE0A0...0xE0FF).contains(own) || (0xE4E0...0xE4FF).contains(own)
    }

    private var bands: [CGRect] {
        if chosen.isEmpty { return [] }
        let space = Drawing.space, notes = line.glyphs.filter { $0.note >= 0 && spots.indices.contains($0.note) }
        var lanes: [[Int]: [Sheet.Place: (frame: CGRect, isChosen: Bool)]] = [:]
        for sign in notes where Self.isNote(sign.code) {
            let spot = spots[sign.note], isChosen = chosen.contains(sign.note), frame = CGRect(x: Double(sign.x) - 0.5 * space, y: Double(sign.y) - space, width: 2.2 * space, height: 2 * space), key = lane(spot)
            let old = lanes[key]?[spot.place]
            // Of a chord only its chosen notes.
            lanes[key, default: [:]][spot.place] = old.map { isChosen ? $0.isChosen ? ($0.frame.union(frame), true) : (frame, true) : $0 } ?? (frame, isChosen)
        }
        return lanes.values.flatMap { own in
            own.sorted { ($0.key.bar, $0.key.event) < ($1.key.bar, $1.key.event) }.reduce(into: [CGRect?]()) { all, note in
                if !note.value.isChosen { all.append(nil) } else if let last = all.last, let last { all[all.count - 1] = last.union(note.value.frame) } else { all.append(note.value.frame) }
            }.compactMap { $0 }
        }
    }

    var body: some View {
        let bands = bands
        Canvas { context, size in
            context.scaleBy(x: size.width / SheetLine.width, y: size.width / SheetLine.width)
            context.translateBy(x: Drawing.margin, y: 0)
            for band in bands { context.fill(Path(roundedRect: band, cornerRadius: 0.8 * Drawing.space), with: .color(.accentColor.opacity(0.2))) }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
