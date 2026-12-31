import SwiftUI

/// How large a page of notes stands there while it is changed. Two fingers make it larger and smaller, and what lies between them stays between them.
/// The page is laid out anew at its new width, not stretched: its lines stay sharp, and each touch on it is where the notes are.
@MainActor @Observable final class Zoom {
    nonisolated static let space = "zoom"
    /// At its largest the head of a note is as high as a button has to be for a finger; so are the notes of a chord apart from each other.
    nonisolated static let head = 44.0

    /// 1: as wide as its place on the screen.
    private(set) var scale = 1.0 { didSet { if isLarger != (scale > 1.001) { isLarger.toggle() } } }
    /// Changes only with the first step and the last one: a page that asks for it is not made anew with each.
    private(set) var isLarger = false
    /// While two fingers hold the page: what one of them began before is given back, and nothing under them is chosen.
    @ObservationIgnored private(set) var isPinched = false
    /// How often two fingers have come.
    @ObservationIgnored private var times = 0
    /// Asked when the second finger comes: gives back what the first one did.
    @ObservationIgnored var begins: (() -> Void)?

    @ObservationIgnored private var most = 1.0
    /// The place of the page on the screen: its size, and what stands above it, under which the page goes on.
    struct Room: Equatable {
        var size: CGSize, top: Double
        var middle: CGPoint { CGPoint(x: size.width / 2, y: top + size.height / 2) }
    }
    @ObservationIgnored private var room: Room?
    /// So many heads are as high as the content of the page is wide.
    @ObservationIgnored private var heads = 0.0
    @ObservationIgnored private weak var page: UIScrollView?
    @ObservationIgnored private var size: NSKeyValueObservation?
    @ObservationIgnored private lazy var pinch = Pinch(target: self, action: #selector(pinched))
    /// Where the lines and pictures stand, in the measure of the page. Each of them grows evenly.
    @ObservationIgnored private var frames: [AnyHashable: CGRect] = [:]
    /// The one between the fingers, which part of it is there, and where on the screen that has to be.
    @ObservationIgnored private var held: (id: AnyHashable, part: CGPoint, place: CGPoint)?
    @ObservationIgnored private var start = 1.0
    @ObservationIgnored private var showing: Task<Void, Never>?
    @ObservationIgnored private var resting: Task<Void, Never>?
    /// The page has another width or form, and its lines go to their places.
    @ObservationIgnored private var isTurning = false

    /// Wins over whatever one finger began, and ends it.
    private final class Pinch: UIPinchGestureRecognizer {
        override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }
        override func canPrevent(_ other: UIGestureRecognizer) -> Bool { true }
    }

    /// For a finger that comes now. A gesture of SwiftUI goes on under two fingers and after them; with this it finds out that it is over.
    func mark() -> Int { isPinched ? -1 : times }
    func isOver(_ mark: Int) -> Bool { isPinched || mark != times }

    fileprivate func join(_ new: UIScrollView?) {
        guard new !== page else { return }
        page?.removeGestureRecognizer(pinch)
        page?.panGestureRecognizer.removeTarget(self, action: nil)
        page = new
        new?.addGestureRecognizer(pinch)
        new?.panGestureRecognizer.addTarget(self, action: #selector(drawn))
        size = new?.observe(\.contentSize) { [weak self] _, _ in MainActor.assumeIsolated { self?.settle() } }
    }

    fileprivate func stands(_ id: AnyHashable, _ frame: CGRect?) {
        frames[id] = frame
        if held?.id == id { settle() }
    }

    /// The page goes with one finger: nothing holds it any more.
    @objc private func drawn(_ own: UIPanGestureRecognizer) { if own.state == .began { held = nil } }

    /// Lets go when the lines have come to their places: what changes on the page after that moves nothing.
    private func rest() {
        resting?.cancel()
        resting = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
            self?.held = nil
            self?.isTurning = false
        }
    }

    /// The place of the page. With another width, as after a turn of the iPad, or with the picture elsewhere, what was in the middle of the screen stays there.
    fileprivate func fit(_ room: Room, _ heads: Double) {
        let old = self.room ?? room, before = self.room == nil ? heads : self.heads
        (self.room, self.heads) = (room, heads)
        most = max(1, heads * Self.head / max(1, room.size.width))
        let new = min(scale, most)
        if isLarger, !isPinched, let page, old.size.width > 0, old.size.width != room.size.width || before != heads {
            // Both change one after the other, and then the height, too: what was in the middle before the first of them counts.
            if !isTurning || held == nil { hold(CGPoint(x: page.bounds.minX + old.middle.x, y: page.bounds.minY + old.middle.y)) }
            isTurning = true
            held?.place = room.middle
            reach(room.size.width * new / heads / (old.size.width * scale / before))
            rest()
        } else if isTurning {
            held?.place = room.middle
            settle()
        }
        if new != scale { scale = new }
    }

    @objc private func pinched(_ own: UIPinchGestureRecognizer) {
        guard let page else { return }
        switch own.state {
        case .began:
            (isPinched, isTurning, start, own.scale) = (true, false, scale, 1)
            times += 1
            showing?.cancel()
            resting?.cancel()
            begins?()
            hold(own.location(in: page))
        case .changed:
            // With one finger left the middle would jump to it.
            guard own.numberOfTouches > 1 else { return }
            let at = own.location(in: page)
            go(to: start * own.scale, with: CGPoint(x: at.x - page.bounds.minX, y: at.y - page.bounds.minY))
        case .ended, .cancelled, .failed:
            isPinched = false
            rest()
            log.detail("zoom: \(scale.formatted(.number.precision(.fractionLength(2)))) times")
        default: break
        }
    }

    /// Takes hold of what is at a point of the page.
    func hold(_ point: CGPoint) {
        func far(_ frame: CGRect) -> Double { hypot(max(frame.minX - point.x, point.x - frame.maxX, 0), max(frame.minY - point.y, point.y - frame.maxY, 0)) }
        guard let page, let (id, frame) = frames.min(by: { far($0.value) < far($1.value) }), frame.width > 0, frame.height > 0 else { return held = nil }
        held = (id, CGPoint(x: (point.x - frame.minX) / frame.width, y: (point.y - frame.minY) / frame.height), CGPoint(x: point.x - page.bounds.minX, y: point.y - page.bounds.minY))
    }

    /// Makes the page so large; what is held goes to a place on the screen.
    func go(to wish: Double, with place: CGPoint) {
        held?.place = place
        let new = min(max(wish, 1), most)
        guard new != scale else { return settle() }
        reach(new / scale)
        scale = new
    }

    /// Only what is near the screen is drawn: before the page grows so many times it goes to its new place at once, and exactly when the line has its own.
    private func reach(_ times: Double) {
        guard let page, let held, let old = frames[held.id] else { return }
        let grown = old.applying(CGAffineTransform(scaleX: times, y: times))
        frames[held.id] = grown
        page.contentOffset = CGPoint(x: max(0, grown.minX + held.part.x * grown.width - held.place.x), y: max(0, grown.minY + held.part.y * grown.height - held.place.y))
    }

    /// What is held stands where the fingers are, as far as the page reaches.
    private func settle() {
        guard let held, let frame = frames[held.id], let page else { return }
        move(to: CGPoint(x: frame.minX + held.part.x * frame.width - held.place.x, y: frame.minY + held.part.y * frame.height - held.place.y), of: page)
    }

    /// Brings a place of the page into sight, if it is not there: it moves only as far as that needs. `bring`: goes to its line, where that has not been made yet.
    func show(isSmooth: Bool, _ frame: @escaping () -> CGRect?, bring: () -> Void) {
        showing?.cancel()
        held = nil
        if let own = frame() { return show(own, isSmooth) }
        bring()
        showing = Task { [weak self] in
            var last: CGRect?
            for _ in 0..<60 {
                do { try await Task.sleep(for: .milliseconds(16)) } catch { return }
                let own = frame()
                if let own, own == last { self?.show(own, false); return }
                last = own
            }
        }
    }

    private func show(_ frame: CGRect, _ isSmooth: Bool) {
        guard let page else { return }
        let seen = page.bounds.inset(by: page.adjustedContentInset)
        guard !seen.contains(frame) else { return }
        /// Of what is longer than the screen its beginning.
        func along(_ from: CGFloat, _ to: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
            let room = min(Self.head, max(0, (high - low - to + from) / 2))
            return from < low || to - from > high - low ? from - room : to > high ? to + room - (high - low) : low
        }
        let inset = page.adjustedContentInset
        move(to: CGPoint(x: along(frame.minX, frame.maxX, seen.minX, seen.maxX) - inset.left, y: along(frame.minY, frame.maxY, seen.minY, seen.maxY) - inset.top), of: page, animated: isSmooth)
    }

    private func move(to wish: CGPoint, of page: UIScrollView, animated: Bool = false) {
        let inset = page.adjustedContentInset, room = page.bounds.size, size = page.contentSize
        let new = CGPoint(x: max(-inset.left, min(wish.x, size.width + inset.right - room.width)), y: max(-inset.top, min(wish.y, size.height + inset.bottom - room.height)))
        if hypot(new.x - page.contentOffset.x, new.y - page.contentOffset.y) > 0.2 { page.setContentOffset(new, animated: animated) }
    }
}

/// A page that scrolls and that two fingers make larger. `heads`: so many heads of notes, one above the other, are as high as its content is wide.
struct ZoomPage<Content: View>: View {
    let zoom: Zoom, heads: Double
    @ViewBuilder let content: Content

    var body: some View {
        GeometryReader { area in
            ScrollView([.horizontal, .vertical]) {
                content
                    .frame(width: area.size.width * zoom.scale)
                    .frame(minHeight: area.size.height, alignment: .top)
                    .coordinateSpace(.named(Zoom.space))
                    .background { Reach(zoom: zoom) }
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .onChange(of: Zoom.Room(size: area.size, top: area.safeAreaInsets.top), initial: true) { zoom.fit($1, heads) }
            .onChange(of: heads) { zoom.fit(Zoom.Room(size: area.size, top: area.safeAreaInsets.top), $1) }
        }
    }

    /// Finds the view that scrolls.
    private struct Reach: UIViewRepresentable {
        let zoom: Zoom
        func makeUIView(context: Context) -> Finder { Finder(zoom) }
        func updateUIView(_ view: Finder, context: Context) {}

        final class Finder: UIView {
            private let zoom: Zoom
            init(_ zoom: Zoom) { self.zoom = zoom; super.init(frame: .zero); isUserInteractionEnabled = false }
            required init?(coder: NSCoder) { nil }
            override func didMoveToWindow() {
                super.didMoveToWindow()
                var own = superview
                while let next = own, !(next is UIScrollView) { own = next.superview }
                zoom.join(own as? UIScrollView)
            }
        }
    }
}

/// A part of a page that is drawn only near the screen. Its room is there from the beginning: so high, or as high as its width says, and each place below it is known at every size.
/// A `LazyVStack` guesses the heights of all lines above anew at each size, and in a long score what is between the fingers is lost.
struct Near<Content: View>: View {
    var height: Double?
    /// Its width by its height.
    var ratio = 1.0
    @ViewBuilder let content: () -> Content
    @State private var isNear = false

    var body: some View {
        Group { if let height { Color.clear.frame(height: height) } else { Color.clear.aspectRatio(ratio, contentMode: .fit) } }
            .overlay(alignment: .top) { if isNear { content() } }
            .onGeometryChange(for: Bool.self) { area in
                guard let screen = area.bounds(of: .scrollView) else { return true }
                return screen.maxY > -0.5 * screen.height && screen.minY < area.size.height + 0.5 * screen.height
            } action: { isNear = $0 }
    }
}

/// A part of a page that is made anew by itself when what it reads changes, without the page around it.
struct Apart<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View { content() }
}

extension View {
    /// A line of notes or a picture on a page that two fingers make larger.
    func held(by zoom: Zoom, _ id: AnyHashable) -> some View {
        onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Zoom.space)) } action: { zoom.stands(id, $0) }
            .onDisappear { zoom.stands(id, nil) }
    }
}
