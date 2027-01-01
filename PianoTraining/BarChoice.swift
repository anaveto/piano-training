import SwiftUI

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

private struct Stands: ViewModifier {
    let places: BarPlaces, bars: [Int: CGRect]
    @State private var id = UUID()
    @State private var frame: CGRect?

    /// Also when other bars stand in the same place.
    private var now: [Int: CGRect]? {
        frame.map { BarPlaces.placed(bars, in: $0) }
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
    @State private var finger = BarPull()
    /// Where the page's own measure begins on the screen, and what scrolls it under a finger on a handle.
    @State private var origin = CGPoint.zero
    @State private var edge = PageEdge()
    @State private var mark: Int?
    /// A finger is on a handle; false again also when the system takes it away.
    @GestureState private var isPulled = false

    func body(content: Content) -> some View {
        content
            .contentShape(.rect)
            .gesture(SpatialTapGesture(coordinateSpace: .named(BarPlaces.space)).onEnded { chosen = .tapped(places.bar(at: $0.location, reach: BarPull.reach), chosen) })
            .gesture(Pull { place, phase in
                // With a second finger it is another gesture: what the first one chose is given back.
                feel { finger.rest(place, zoom?.isPinched == true && phase != .began ? .broken : phase, places, &$0, other: other) }
            })
            .overlay(alignment: .topLeading) { ends }
            .onChange(of: isPulled) {
                guard !isPulled else { return }
                edge.end()
                finger.end()
                mark = nil
            }
            .coordinateSpace(.named(BarPlaces.space))
    }

    private func feel(_ act: (inout Range<Int>?) -> BarPull.Felt?) {
        switch BarPull.hand({ chosen }, to: { chosen = $0 }, act) {
        case .taken: UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .changed: UISelectionFeedbackGenerator().selectionChanged()
        case nil: break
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
                        .accessibilityActions { if let chosen { Button("Choose up to here") { self.chosen = chosen.upTo(bar) } } }
                        .offset(x: frame.minX, y: frame.minY)
                        .allowsHitTesting(false)
                }
            }
            if let chosen, !chosen.isEmpty {
                ForEach([false, true], id: \.self) { isEnd in
                    if let frame = places.frame(chosen.bar(atEnd: isEnd), isEnd: isEnd) {
                        BarHandle(isEnd: isEnd, height: frame.height)
                            .highPriorityGesture(DragGesture(minimumDistance: 0, coordinateSpace: .named(BarPlaces.space)).onChanged { value in
                                let held = mark ?? zoom?.mark() ?? 0
                                mark = held
                                // Two fingers make the page larger: what this one chose is given back, and it does nothing more.
                                guard zoom?.isOver(held) != true else {
                                    edge.end()
                                    return feel { finger.pull(value.location, .broken, places, &$0) { nil } }
                                }
                                let own = CGPoint(x: origin.x + value.location.x, y: origin.y + value.location.y)
                                if finger.fixed == nil {
                                    feel { finger.pull(value.location, .began, places, &$0) { chosen.bar(atEnd: !isEnd) } }
                                    edge.begin(own, at: value.location) { place in feel { finger.pull(place, .moved, places, &$0) { nil } } }
                                } else {
                                    edge.move(own, at: value.location)
                                    feel { finger.pull(value.location, .moved, places, &$0) { nil } }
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

    private struct Knob: SwiftUI.Shape {
        let isEnd: Bool, size: Double
        func path(in rect: CGRect) -> Path { Path(ellipseIn: CGRect(x: rect.midX - size / 2, y: isEnd ? rect.maxY - size - 14 : rect.minY + 14, width: size, height: size)) }
    }
}

/// Scrolls the page on while a finger is near its edge: above and below, and at the sides of a page that is wider than the screen.
@MainActor final class PageEdge: NSObject {
    private var link: CADisplayLink?, finger = CGPoint.zero, place = CGPoint.zero, start = CGPoint.zero
    private var moved: ((CGPoint) -> Void)?
    private weak var page: UIScrollView?
    private var (down, aside) = (EdgeScroll(), EdgeScroll())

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
        (link, moved, down, aside) = (nil, nil, EdgeScroll(), EdgeScroll())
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
        let area = page.convert(page.bounds, to: page.window).inset(by: page.adjustedContentInset), size = page.contentSize, inset = page.adjustedContentInset
        let old = page.contentOffset, now = CACurrentMediaTime(), isWider = size.width > page.bounds.width + 1
        let x = isWider ? aside.step(finger.x, from: start.x, in: area.minX...area.maxX, old.x, most: -inset.left...max(-inset.left, size.width + inset.right - page.bounds.width), at: now) : nil
        let y = down.step(finger.y, from: start.y, in: area.minY...area.maxY, old.y, most: -inset.top...max(-inset.top, size.height + inset.bottom - page.bounds.height), at: now)
        guard x != nil || y != nil else { return }
        let new = CGPoint(x: x ?? old.x, y: y ?? old.y)
        page.setContentOffset(new, animated: false)
        (place.x, place.y) = (place.x + new.x - old.x, place.y + new.y - old.y)
        moved?(place)
    }
}

/// A finger that rests for a moment and is then drawn. One that moves at once goes to the page, which scrolls.
struct Pull: UIGestureRecognizerRepresentable {
    typealias Phase = PullPhase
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
