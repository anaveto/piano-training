import os
import SwiftUI
import Testing
@testable import PianoTraining

/// A page in a window of the app, as large as an iPad, set up with its data and drawn: nothing is tapped to reach it.
@MainActor final class Drawn {
    /// Something that can be tapped, as far as its list shows it, by its place in the tree of what the page tells.
    struct Control { let name: String, frame: CGRect, path: [Int], isInBar: Bool }

    nonisolated static let upright = CGSize(width: 820, height: 1180), across = CGSize(width: 1180, height: 820)
    let window: UIWindow, size: CGSize

    /// `kept`: it goes on with the draws of the page before; else the same ones come each time.
    init(_ page: some View, _ size: CGSize, kept: Bool = false) {
        if !kept { Chance.begin() }
        self.size = size
        // Else SwiftUI tells nothing of what is on the page. The same way as https://github.com/cashapp/AccessibilitySnapshot (ASAccessibilityEnabler.m).
        let library = (ProcessInfo.processInfo.environment["IPHONE_SIMULATOR_ROOT"] ?? "") + "/usr/lib/libAccessibility.dylib"
        if let enable = dlsym(dlopen(library, RTLD_LOCAL | RTLD_NOW), "_AXSSetAutomationEnabled") { unsafeBitCast(enable, to: (@convention(c) (Int32) -> Void).self)(1) }
        UIView.setAnimationsEnabled(false)
        window = UIWindow(windowScene: UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first!)
        // The iPad cannot be turned from here: the window lies on its side on it. What is not on the screen would tell nothing.
        let screen = window.windowScene!.coordinateSpace.bounds
        window.bounds = CGRect(origin: .zero, size: size)
        // Upright it lies in the corner: a touch goes to the same place of the screen as of the window.
        let isTurned = (size.width > size.height) != (screen.width > screen.height)
        window.center = isTurned ? CGPoint(x: screen.midX, y: screen.midY) : CGPoint(x: size.width / 2, y: size.height / 2)
        if isTurned { window.transform = CGAffineTransform(rotationAngle: .pi / 2) }
        window.rootViewController = UIHostingController(rootView: page.environment(Self.midi).environment(Self.player).environment(Self.statistics).toggleStyle(SwitchToggleStyle(tint: .on)))
        window.isHidden = false
        window.layoutIfNeeded()
    }

    /// The test piano is connected (tools/fakepiano.swift): iPadOS lets no app without music in the background be a keyboard itself.
    static let midi: Midi = {
        step("add A")
        return .shared
    }()
    /// A step of the test piano, which reads it in the app's log, so that it comes to it after what the app said before, and before what it says after; printed for whoever reads the test's.
    static func step(_ name: String) {
        if name.hasSuffix(" A") { isAway = name == "remove A" }
        steps.notice("STEP \(name, privacy: .public)")
        print("STEP \(name)"); fflush(stdout)
    }
    private static let steps = os.Logger(subsystem: "PianoTraining", category: "app")
    /// The first keyboard that is seen is paired without a tap.
    static var pairs = true
    /// The test piano was taken away: nothing waits for it.
    private static var isAway = false
    static let player = Player(midi), statistics = Statistics()

    /// The keyboard with 25 keys, from C3 to C5, is in use while something is done; then the piano again.
    static func onFewKeys(_ work: () async throws -> Void) async throws {
        func use(_ name: String) async throws {
            for _ in 0..<200 where !midi.keyboards.contains(where: { $0.name == name && $0.online }) { try await Task.sleep(for: .milliseconds(50)) }
            midi.select(try #require(midi.keyboards.first { $0.name == name && $0.online }, "no \(name)"))
            for _ in 0..<200 where midi.connected?.name != name { try await Task.sleep(for: .milliseconds(50)) }
            #expect(midi.connected?.name == name)
        }
        step("add S")
        Room.moved = 0
        let done: Result<Void, any Error>
        do {
            try await use("SMK25Mini")
            #expect(Store.shared.settings.keyCount == 25)
            done = .success(try await work())
        } catch { done = .failure(error) }
        if let own = midi.keyboards.first(where: { $0.name == "SMK25Mini" }) { midi.forget(own.id) }
        step("remove S")
        try await use("Piano-A")
        try done.get()
    }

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

    /// A page comes or goes. For a while the one that is left still stands there, with its own way back, and nothing on it seems to move.
    private var turns: Bool {
        func any(_ page: UIViewController) -> Bool { page.transitionCoordinator != nil || page.isBeingPresented || page.isBeingDismissed || page.children.contains(where: any) || page.presentedViewController.map(any) ?? false }
        return window.rootViewController.map(any) ?? false
    }

    /// Until nothing moves any more and nothing more comes. The buttons of the bar swing out for up to a second after each change of page: within half a point of where they were, they stand.
    func settle() async throws {
        for _ in 0..<200 where Self.midi.connected == nil && !Self.isAway {
            // After a fresh install it is new: how one is paired is seen in KeyboardTests.
            if Self.pairs, let own = Self.midi.new.first(where: \.online) { Self.midi.select(own) }
            try await Task.sleep(for: .milliseconds(50))
        }
        var rest: [Control] = [], same = 0
        for _ in 0..<100 {
            try await Task.sleep(for: .milliseconds(50))
            let now = controls
            let stands = !now.isEmpty && now.count == rest.count && zip(now, rest).allSatisfy { $0.name == $1.name && ($0.frame == $1.frame || $0.isInBar && $0.frame.isNear($1.frame)) }
            same = stands ? same + 1 : 0
            if same >= 4, !turns { return }
            if !stands { rest = now }
        }
    }

    /// The page from its top to its end, a screen at a time.
    func through(_ look: (Int) throws -> Void) async throws {
        try await settle()
        for screen in 1...40 {
            try look(screen)
            guard goOn() else { return }
            try await settle()
        }
    }

    /// The next screen of it; false at its end.
    func goOn(_ share: Double = 0.8) -> Bool {
        guard let list, list.contentOffset.y < Self.end(list) - 1 else { return false }
        list.setContentOffset(CGPoint(x: list.contentOffset.x, y: min(Self.end(list), list.contentOffset.y + share * list.bounds.inset(by: list.adjustedContentInset).height)), animated: false)
        return true
    }

    private static func end(_ list: UIScrollView) -> CGFloat { list.contentSize.height + list.adjustedContentInset.bottom - list.bounds.height }

    /// All views of a kind on the page on top.
    func views<Kind: UIView>(_: Kind.Type, in top: UIView? = nil) -> [Kind] {
        func all(_ view: UIView) -> [Kind] { view.isHidden ? [] : ((view as? Kind).map { [$0] } ?? []) + view.subviews.flatMap(all) }
        return all(top ?? self.top)
    }
    var bar: UINavigationBar? { views(UINavigationBar.self).last }

    /// The largest one that has more than it shows.
    private var list: UIScrollView? {
        views(UIScrollView.self).filter { Self.end($0) > 1 - $0.adjustedContentInset.top }.max { $0.bounds.width * $0.bounds.height < $1.bounds.width * $1.bounds.height }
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

private extension CGRect {
    func isNear(_ other: CGRect) -> Bool { [minX - other.minX, maxX - other.maxX, minY - other.minY, maxY - other.maxY].allSatisfy { abs($0) < 0.5 } }
}
