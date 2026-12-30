import CoreMIDI
import SwiftUI
import Testing
@testable import PianoTraining

/// A page in a window of the app, as large as an iPad, set up with its data and drawn: nothing is tapped to reach it.
@MainActor final class Drawn {
    /// Something that can be tapped, as far as its list shows it, by its place in the tree of what the page tells.
    struct Control { let name: String, frame: CGRect, path: [Int], isInBar: Bool }

    static let upright = CGSize(width: 820, height: 1180), across = CGSize(width: 1180, height: 820)
    let window: UIWindow, size: CGSize

    /// Turns the iPad until the app is as large as this.
    static func turn(to size: CGSize) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        guard scene.coordinateSpace.bounds.size != size else { return }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: size.width > size.height ? .landscapeRight : .portrait))
        for _ in 0..<100 where scene.coordinateSpace.bounds.size != size { try await Task.sleep(for: .milliseconds(50)) }
        try #require(scene.coordinateSpace.bounds.size == size)
    }

    init(_ page: some View, _ size: CGSize) async throws {
        self.size = size
        try await Self.turn(to: size)
        // Else SwiftUI tells nothing of what is on the page. The same way as https://github.com/cashapp/AccessibilitySnapshot (ASAccessibilityEnabler.m).
        let library = (ProcessInfo.processInfo.environment["IPHONE_SIMULATOR_ROOT"] ?? "") + "/usr/lib/libAccessibility.dylib"
        if let enable = dlsym(dlopen(library, RTLD_LOCAL | RTLD_NOW), "_AXSSetAutomationEnabled") { unsafeBitCast(enable, to: (@convention(c) (Int32) -> Void).self)(1) }
        UIView.setAnimationsEnabled(false)
        window = UIWindow(windowScene: UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first!)
        window.frame = CGRect(origin: .zero, size: size)
        window.rootViewController = UIHostingController(rootView: page.environment(Self.midi).environment(Self.player).environment(Self.statistics).toggleStyle(SwitchToggleStyle(tint: .on)))
        window.isHidden = false
        window.layoutIfNeeded()
    }

    /// One keyboard is there and connected.
    static let midi: Midi = {
        var client = MIDIClientRef(), piano = MIDIEndpointRef()
        MIDIClientCreateWithBlock("Page tests" as CFString, &client, nil)
        MIDISourceCreateWithProtocol(client, "Piano-A" as CFString, ._1_0, &piano)
        return Midi()
    }()
    static let player = Player(midi), statistics = Statistics()

    var picture: UIImage { UIGraphicsImageRenderer(size: size).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) } }

    /// What lies on top: a sheet, else the page.
    private var top: UIView {
        var one = window.rootViewController
        while let next = one?.presentedViewController { one = next }
        return one?.view ?? window
    }

    func close() {
        window.rootViewController?.dismiss(animated: false)
        window.rootViewController = nil
        window.isHidden = true
    }

    /// All that can be tapped, in window coordinates. What scrolls out of its list is cut off there.
    var controls: [Control] {
        var all: [Control] = []
        let kinds: UIAccessibilityTraits = [.button, .link, .searchField, .adjustable, .toggleButton]
        func go(_ one: NSObject, _ path: [Int], _ room: CGRect, _ isInBar: Bool) {
            var room = room
            if let view = one as? UIView {
                if view.isHidden || view.alpha < 0.01 { return }
                if view is UIScrollView { room = room.intersection(view.convert(view.bounds, to: window)) }
            }
            let isInBar = isInBar || one is UINavigationBar || one is UIToolbar
            if one.isAccessibilityElement, !one.accessibilityTraits.isDisjoint(with: kinds) || one is UITextField {
                let frame = window.convert(one.accessibilityFrame, from: nil).intersection(room)
                if !frame.isNull, frame.width > 8, frame.height > 8 { all.append(Control(name: one.accessibilityLabel ?? "", frame: frame, path: path, isInBar: isInBar)) }
            }
            for (number, child) in Self.children(one).enumerated() { go(child, path + [number], room, isInBar) }
        }
        go(top, [], window.bounds, false)
        return all
    }

    static func children(_ one: NSObject) -> [NSObject] {
        let own = (one.accessibilityElements ?? []).compactMap { $0 as? NSObject }
        if !own.isEmpty { return own }
        let count = one.accessibilityElementCount()
        if count != NSNotFound, count > 0 { return (0..<count).compactMap { one.accessibilityElement(at: $0) as? NSObject } }
        return (one as? UIView)?.subviews ?? []
    }

    /// Until nothing moves any more and nothing more comes.
    func settle() async throws {
        var last: [String] = [], same = 0
        for _ in 0..<100 {
            try await Task.sleep(for: .milliseconds(50))
            let now = controls.map { "\($0.name) \($0.frame)" }
            same = now == last && !now.isEmpty ? same + 1 : 0
            if same == 4 { return }
            last = now
        }
    }

    /// The page from its top to its end, a screen at a time.
    func through(_ look: (Int) throws -> Void) async throws {
        try await settle()
        for screen in 1...40 {
            try look(screen)
            guard let list, list.contentOffset.y < Self.end(list) - 1 else { return }
            list.setContentOffset(CGPoint(x: list.contentOffset.x, y: min(Self.end(list), list.contentOffset.y + 0.8 * list.bounds.inset(by: list.adjustedContentInset).height)), animated: false)
            try await settle()
        }
    }

    private static func end(_ list: UIScrollView) -> CGFloat { list.contentSize.height + list.adjustedContentInset.bottom - list.bounds.height }

    /// The largest one that has more than it shows.
    private var list: UIScrollView? {
        func all(_ view: UIView) -> [UIScrollView] { view.isHidden ? [] : ((view as? UIScrollView).map { [$0] } ?? []) + view.subviews.flatMap(all) }
        return all(top).filter { Self.end($0) > 1 - $0.adjustedContentInset.top }.max { $0.bounds.width * $0.bounds.height < $1.bounds.width * $1.bounds.height }
    }

    /// Which of them hang over the edge or cover another one. What scrolls under a bar is no fault.
    var faults: [String] {
        let all = controls, edge = window.bounds
        return all.enumerated().flatMap { number, one in
            (one.frame.minX < edge.minX - 1 || one.frame.maxX > edge.maxX + 1 ? ["\(one.name) hangs over the edge"] : []) +
                all[(number + 1)...].filter { $0.isInBar == one.isInBar && !$0.path.starts(with: one.path) && !one.path.starts(with: $0.path) }.compactMap { other in
                    let both = one.frame.intersection(other.frame)
                    return both.isNull || both.width <= 3 || both.height <= 3 ? nil : "\"\(one.name.prefix(50))\" and \"\(other.name.prefix(50))\" cover each other by \(Int(both.width)) x \(Int(both.height))"
                }
        }
    }
}
