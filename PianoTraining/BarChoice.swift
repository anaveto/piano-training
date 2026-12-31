import SwiftUI

/// Where the bars of a page stand, in the page's own measure. Each view that shows some says so itself (`stands`), and they are gone when it is no longer shown.
@MainActor @Observable final class BarPlaces {
    nonisolated static let space = "bars"
    private(set) var lines: [UUID: [Int: CGRect]] = [:]

    fileprivate func set(_ line: UUID, _ bars: [Int: CGRect]?) { if lines[line] != bars { lines[line] = bars } }

    var bars: [Int] { Set(lines.values.flatMap(\.keys)).sorted() }
    /// Of a bar that goes over several lines the part on the first or on the last one.
    func frame(_ bar: Int, isEnd: Bool = false) -> CGRect? { lines.values.compactMap { $0[bar] }.max { isEnd ? $0.minY < $1.minY : $0.minY > $1.minY } }

    /// The bar at a place: of the nearest line the one above, below or beside which it is. None that is further away than `reach`.
    func bar(at place: CGPoint, reach: Double = .infinity) -> Int? {
        func far(_ frame: CGRect) -> (y: Double, x: Double) { (max(frame.minY - place.y, place.y - frame.maxY, 0), max(frame.minX - place.x, place.x - frame.maxX, 0)) }
        guard let best = lines.values.joined().min(by: { far($0.value) < far($1.value) }), max(far(best.value).x, far(best.value).y) <= reach else { return nil }
        return best.key
    }
}

extension View {
    /// A line, or a picture, in which these bars stand; their frames are parts of its width. For a page with `choosesBars`.
    func stands(in places: BarPlaces, _ bars: [Int: CGRect]) -> some View { modifier(Stands(places: places, bars: bars)) }

    /// The one way in which bars are chosen, for all that stands in a page that scrolls. A tap chooses a bar, a tap on another one that one instead, and a tap on
    /// the only one, or beside the music, none. A finger that rests on a bar and is then drawn chooses all up to where it is let go; the page scrolls on at its edge.
    /// Handles at both ends change the choice. A finger that moves at once scrolls.
    /// `name`: what a bar is called. `other`: asked where a finger rests, before the bars are; it has the finger until it leaves where it says yes.
    func choosesBars(_ chosen: Binding<Range<Int>?>, _ places: BarPlaces, _ zoom: Zoom? = nil, name: @escaping (Int) -> String, other: ((CGPoint, Pull.Phase) -> Bool)? = nil) -> some View {
        modifier(ChoosesBars(chosen: chosen, places: places, zoom: zoom, name: name, other: other))
    }
}

extension Range<Int> {
    /// What a tap on a bar makes of the bars that are chosen.
    static func tapped(_ bar: Int?, _ chosen: Range<Int>?) -> Range<Int>? { bar.flatMap { chosen == $0..<$0 + 1 ? nil : $0..<$0 + 1 } }
    /// All from one bar to another, whichever comes first.
    static func bars(_ a: Int, _ b: Int) -> Range<Int> { Swift.min(a, b)..<Swift.max(a, b) + 1 }
}

private struct Stands: ViewModifier {
    let places: BarPlaces, bars: [Int: CGRect]
    @State private var id = UUID()
    @State private var frame: CGRect?

    /// Also when other bars stand in the same place.
    private var now: [Int: CGRect]? {
        frame.map { own in bars.mapValues { CGRect(x: own.minX + $0.minX * own.width, y: own.minY + $0.minY * own.width, width: $0.width * own.width, height: $0.height * own.width) } }
    }

    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGRect.self) { $0.frame(in: .named(BarPlaces.space)) } action: { frame = $0 }
            .onChange(of: now, initial: true) { places.set(id, now) }
            .onAppear { places.set(id, now) }
            .onDisappear { places.set(id, nil) }
    }
}

private struct ChoosesBars: ViewModifier {
    @Binding var chosen: Range<Int>?
    let places: BarPlaces
    let zoom: Zoom?
    let name: (Int) -> String
    let other: ((CGPoint, Pull.Phase) -> Bool)?
    /// The end that stays while a finger moves the other one.
    @State private var fixed: Int?
    /// What was chosen when the finger came.
    @State private var before: Range<Int>?
    @State private var isOther = false
    /// Where the page's own measure begins on the screen, and what scrolls it under a finger on a handle.
    @State private var origin = CGPoint.zero
    @State private var edge = PageEdge()
    @State private var mark: Int?
    /// A finger is on a handle; false again also when the system takes it away.
    @GestureState private var isPulled = false

    func body(content: Content) -> some View {
        content
            .contentShape(.rect)
            .gesture(SpatialTapGesture(coordinateSpace: .named(BarPlaces.space)).onEnded { chosen = .tapped(places.bar(at: $0.location, reach: 60), chosen) })
            .gesture(Pull { place, phase in
                // With a second finger it is another gesture: what the first one chose is given back.
                let phase = zoom?.isPinched == true && phase != .began ? .broken : phase
                if phase == .began { isOther = other?(place, .began) == true }
                if phase == .broken, other?(place, .broken) == true { return fixed = nil }
                if isOther { if phase != .began { _ = other?(place, phase) } } else { pull(place, phase) { places.bar(at: place, reach: 60) } }
            })
            .overlay(alignment: .topLeading) { ends }
            .onChange(of: isPulled) {
                guard !isPulled else { return }
                edge.end()
                (fixed, mark) = (nil, nil)
            }
            .coordinateSpace(.named(BarPlaces.space))
    }

    /// `from`: the end that stays, looked up when the finger comes down.
    private func pull(_ place: CGPoint, _ phase: Pull.Phase, from: () -> Int?) {
        switch phase {
        case .began:
            fixed = from()
            before = chosen
            guard let fixed else { return }
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            if chosen?.contains(fixed) != true { chosen = fixed..<fixed + 1 }
        case .moved:
            guard let fixed, let bar = places.bar(at: place) else { return }
            let new = Range.bars(fixed, bar)
            if new != chosen { (chosen = new, UISelectionFeedbackGenerator().selectionChanged()) }
        case .ended: fixed = nil
        case .broken:
            if fixed != nil { chosen = before }
            fixed = nil
        }
    }

    private var ends: some View {
        ZStack(alignment: .topLeading) {
            Color.clear.onGeometryChange(for: CGPoint.self) { $0.frame(in: .global).origin } action: { origin = $0 }
            // Each bar by its name, for those who do not see the page.
            ForEach(places.bars, id: \.self) { bar in
                if let frame = places.frame(bar) {
                    Color.clear.frame(width: frame.width, height: frame.height).accessibilityElement()
                        .accessibilityLabel(name(bar)).accessibilityAddTraits(chosen?.contains(bar) == true ? [.isButton, .isSelected] : .isButton)
                        .accessibilityAction { chosen = .tapped(bar, chosen) }
                        .accessibilityActions { if let chosen { Button("Choose up to here") { self.chosen = .bars(bar < chosen.lowerBound ? chosen.upperBound - 1 : chosen.lowerBound, bar) } } }
                        .offset(x: frame.minX, y: frame.minY)
                        .allowsHitTesting(false)
                }
            }
            if let chosen, !chosen.isEmpty {
                ForEach([false, true], id: \.self) { isEnd in
                    if let frame = places.frame(isEnd ? chosen.upperBound - 1 : chosen.lowerBound, isEnd: isEnd) {
                        BarHandle(isEnd: isEnd, height: frame.height)
                            .highPriorityGesture(DragGesture(minimumDistance: 0, coordinateSpace: .named(BarPlaces.space)).onChanged { value in
                                let own = mark ?? zoom?.mark() ?? 0
                                mark = own
                                // Two fingers make the page larger: what this one chose is given back, and it does nothing more.
                                guard zoom?.isOver(own) != true else {
                                    edge.end()
                                    if fixed != nil { (chosen, fixed) = (before, nil) }
                                    return
                                }
                                let finger = CGPoint(x: origin.x + value.location.x, y: origin.y + value.location.y)
                                if fixed == nil {
                                    pull(value.location, .began) { isEnd ? chosen.lowerBound : chosen.upperBound - 1 }
                                    edge.begin(finger, at: value.location) { place in pull(place, .moved) { nil } }
                                } else {
                                    edge.move(finger, at: value.location)
                                    pull(value.location, .moved) { nil }
                                }
                            }.updating($isPulled) { _, isPulled, _ in isPulled = true })
                            .position(x: isEnd ? frame.maxX : frame.minX, y: frame.midY)
                    }
                }
            }
        }
    }
}

/// As at chosen text: a line at the edge, with a knob above the first bar and below the last one. Only the knob takes a finger, so that the notes beside the line can be tapped.
private struct BarHandle: View {
    let isEnd: Bool, height: Double
    private static let knob = 14.0, touch = 44.0

    var body: some View {
        VStack(spacing: 0) {
            if !isEnd { knob }
            Color.accentColor.frame(width: 2.5, height: height)
            if isEnd { knob }
        }
        // The line stands at the bar, the knob beyond it.
        .offset(y: isEnd ? Self.knob / 2 : -Self.knob / 2)
        .frame(width: Self.touch, height: height + 2 * Self.touch)
        .contentShape(Knob(isEnd: isEnd, size: Self.touch))
        .accessibilityHidden(true)
    }
    private var knob: some View { Circle().fill(Color.accentColor).frame(width: Self.knob, height: Self.knob) }

    private struct Knob: Shape {
        let isEnd: Bool, size: Double
        func path(in rect: CGRect) -> Path { Path(ellipseIn: CGRect(x: rect.midX - size / 2, y: isEnd ? rect.maxY - size - 14 : rect.minY + 14, width: size, height: size)) }
    }
}

/// Scrolls the page on while a finger is near its edge: above and below, and at the sides of a page that is wider than the screen.
@MainActor final class PageEdge: NSObject {
    private var link: CADisplayLink?, finger = CGPoint.zero, place = CGPoint.zero, start = CGPoint.zero
    private var moved: ((CGPoint) -> Void)?
    private weak var page: UIScrollView?
    /// When the finger came to the edge.
    private var arrived: CFTimeInterval?

    /// `finger`: on the screen; `place`: in the page's own measure, which is what `moved` gets as the page goes on.
    func begin(_ finger: CGPoint, at place: CGPoint, in view: UIView? = nil, moved: @escaping (CGPoint) -> Void) {
        end()
        (start, self.finger, self.place, self.moved, page) = (finger, finger, place, moved, Self.page(around: view) ?? Self.page(under: finger))
        log.detail("bars: a finger at \(Int(finger.y)) on the screen, \(page.map { "the page there goes from \(Int($0.convert($0.bounds, to: $0.window).minY)) to \(Int($0.convert($0.bounds, to: $0.window).maxY)), \(Int($0.contentSize.height)) high" } ?? "no page there that scrolls")")
        link = CADisplayLink(target: self, selector: #selector(step))
        link?.add(to: .main, forMode: .common)
    }
    func move(_ finger: CGPoint, at place: CGPoint) { (self.finger, self.place) = (finger, place) }
    func end() {
        link?.invalidate()
        (link, moved, arrived) = (nil, nil, nil)
    }

    private static func hasMore(_ page: UIScrollView) -> Bool { page.contentSize.height > page.bounds.height + 1 || page.contentSize.width > page.bounds.width + 1 }
    private static func page(around view: UIView?) -> UIScrollView? {
        var own = view
        while let next = own {
            if let page = next as? UIScrollView, hasMore(page) { return page }
            own = next.superview
        }
        return nil
    }

    /// The page that scrolls there.
    private static func page(under finger: CGPoint) -> UIScrollView? {
        let windows = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }
        func find(_ view: UIView) -> UIScrollView? {
            for own in view.subviews.reversed() where !own.isHidden { if let page = find(own) { return page } }
            guard let page = view as? UIScrollView, hasMore(page), page.convert(page.bounds, to: page.window).contains(finger) else { return nil }
            return page
        }
        return windows.lazy.compactMap(find).first
    }

    @objc private func step() {
        guard let page else { return }
        // A low page has a narrow edge: on the side 70 points are half a line.
        let area = page.convert(page.bounds, to: page.window).inset(by: page.adjustedContentInset), size = page.contentSize, inset = page.adjustedContentInset
        func speed(_ finger: CGFloat, _ start: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
            let edge = min(70, (high - low) / 10), own = finger < low + edge ? (finger - low - edge) / edge : finger > high - edge ? (finger - high + edge) / edge : 0
            // One that came down there and goes along the edge chooses in its line: only on its way to the edge the page moves.
            return (finger - start) * own > 0 && abs(finger - start) > 12 ? max(-1, min(1, own)) : 0
        }
        let aside = size.width > page.bounds.width + 1 ? speed(finger.x, start.x, area.minX, area.maxX) : 0, down = speed(finger.y, start.y, area.minY, area.maxY)
        guard aside != 0 || down != 0 else { return arrived = nil }
        // Nor for a drag that only ends there.
        let now = CACurrentMediaTime(), since = arrived ?? now
        arrived = since
        guard now - since >= 0.3 else { return }
        let old = page.contentOffset
        let new = CGPoint(x: min(max(old.x + 14 * aside, -inset.left), max(-inset.left, size.width + inset.right - page.bounds.width)), y: min(max(old.y + 14 * down, -inset.top), max(-inset.top, size.height + inset.bottom - page.bounds.height)))
        guard new != old else { return }
        page.setContentOffset(new, animated: false)
        (place.x, place.y) = (place.x + new.x - old.x, place.y + new.y - old.y)
        moved?(place)
    }
}

/// A finger that rests for a moment and is then drawn. One that moves at once goes to the page, which scrolls.
struct Pull: UIGestureRecognizerRepresentable {
    /// `broken`: the finger had not finished when something else took it, such as a second one that makes the page larger.
    enum Phase { case began, moved, ended, broken }
    /// The place is one in `BarPlaces.space`.
    let pulled: (CGPoint, Phase) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> PageEdge { PageEdge() }
    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let own = UILongPressGestureRecognizer()
        own.minimumPressDuration = 0.35
        return own
    }
    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        // Not `in: nil`: with the iPad on its side that gives across for down, and a finger that goes sideways scrolls the page.
        let place = context.converter.location(in: .named(BarPlaces.space)), finger = recognizer.location(in: recognizer.view?.window)
        switch recognizer.state {
        case .began:
            context.coordinator.begin(finger, at: place, in: recognizer.view) { pulled($0, .moved) }
            pulled(place, .began)
        case .changed:
            context.coordinator.move(finger, at: place)
            pulled(place, .moved)
        case .ended, .cancelled, .failed:
            context.coordinator.end()
            pulled(place, recognizer.state == .ended ? .ended : .broken)
        default: break
        }
    }
}
