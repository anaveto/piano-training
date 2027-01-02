import os
import SwiftUI
import Testing
@testable import PianoTraining

/// A page in a window of the app, as large as an iPad, set up with its data and drawn: nothing is tapped to reach it.
@MainActor final class Drawn {
    /// Something that can be tapped, as far as its list shows it, by its place in the tree of what the page tells.
    struct Control { let name: String, frame: CGRect, path: [Int], isInBar: Bool }

    nonisolated static let upright = CGSize(width: 820, height: 1180), across = CGSize(width: 1180, height: 820)
    let window: UIWindow, words = Words()
    private(set) var size: CGSize

    private static let answers = Answers()

    /// `reads`: whether each word is looked at as it is drawn; how long the app takes is measured without that. `kept`: it goes on with the draws of the page before; else the same ones come each time.
    init(_ page: some View, _ size: CGSize, reads: Bool = true, kept: Bool = false) {
        if !kept { Chance.begin() }
        _ = Self.answers
        self.size = size
        // Else SwiftUI tells nothing of what is on the page. The same way as https://github.com/cashapp/AccessibilitySnapshot (ASAccessibilityEnabler.m).
        let library = (ProcessInfo.processInfo.environment["IPHONE_SIMULATOR_ROOT"] ?? "") + "/usr/lib/libAccessibility.dylib"
        if let enable = dlsym(dlopen(library, RTLD_LOCAL | RTLD_NOW), "_AXSSetAutomationEnabled") { unsafeBitCast(enable, to: (@convention(c) (Int32) -> Void).self)(1) }
        UIView.setAnimationsEnabled(false)
        window = UIWindow(windowScene: UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first!)
        lie(size)
        window.rootViewController = UIHostingController(rootView: page.modifier(Watched(words: reads ? words : nil)).environment(Self.midi).environment(Self.player).environment(Self.statistics).toggleStyle(SwitchToggleStyle(tint: .on)))
        window.isHidden = false
        window.layoutIfNeeded()
    }

    /// Gives the window its size and its place on the screen.
    private func lie(_ size: CGSize) {
        // The iPad cannot be turned from here: the window lies on its side on it. What is not on the screen would tell nothing.
        let screen = window.windowScene!.coordinateSpace.bounds
        window.transform = .identity
        window.bounds = CGRect(origin: .zero, size: size)
        // Upright it lies in the corner: a touch goes to the same place of the screen as of the window.
        let isTurned = (size.width > size.height) != (screen.width > screen.height)
        window.center = isTurned ? CGPoint(x: screen.midX, y: screen.midY) : CGPoint(x: size.width / 2, y: size.height / 2)
        if isTurned { window.transform = CGAffineTransform(rotationAngle: .pi / 2) }
    }

    /// The page as it lies there after the iPad was turned or the window was made smaller.
    func turn(to new: CGSize) {
        size = new
        lie(new)
        window.layoutIfNeeded()
    }

    /// The test piano is connected (tools/fakepiano.swift): iPadOS lets no app without music in the background be a keyboard itself.
    static let midi: Midi = {
        step("add A")
        return .shared
    }()
    /// What the test does stands among what the app tells: a touch that brought nothing can be found there.
    static func tell(_ what: String) { steps.notice("TEST \(what, privacy: .public)") }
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
            try await Patience.wait(10) { midi.keyboards.contains { $0.name == name && $0.online } }
            midi.select(try #require(midi.keyboards.first { $0.name == name && $0.online }, "no \(name)"))
            try await Patience.wait(10) { midi.connected?.name == name }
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
        for one in cut.sorted() { Issue.record("cut or broken: \(one)") }
        // The next page closes this one once more: it is told here only.
        forget()
        window.rootViewController?.dismiss(animated: false)
        window.rootViewController = nil
        window.isHidden = true
    }

    /// All that can be tapped, in window coordinates. What scrolls out of its list is cut off there. What lies inside of one is not told by itself, as for VoiceOver: the picker in a wheel tells a place beside its own.
    var controls: [Control] {
        var all: [Control] = []
        let kinds: UIAccessibilityTraits = [.button, .link, .searchField, .adjustable, .toggleButton]
        func go(_ one: NSObject, _ path: [Int], _ room: CGRect, _ isInBar: Bool) {
            var room = room
            if let view = one as? UIView {
                if view.isHidden || view.alpha < 0.01 { return }
                // What has scrolled under a bar, or under what stands fast above and below the list, is covered there.
                if let list = view as? UIScrollView { room = room.intersection(list.convert(list.bounds.inset(by: list.adjustedContentInset), to: window)) }
            }
            let isInBar = isInBar || one is UINavigationBar || one is UIToolbar
            if one.isAccessibilityElement, !one.accessibilityTraits.isDisjoint(with: kinds) || one is UITextField {
                let frame = window.convert(one.accessibilityFrame, from: nil).intersection(room)
                if !frame.isNull, frame.width > 8, frame.height > 8 { all.append(Control(name: one.accessibilityLabel ?? "", frame: frame, path: path, isInBar: isInBar)) }
                return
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
        try await Patience.wait(10) {
            if Self.midi.connected != nil || Self.isAway { return true }
            // After a fresh install it is new: how one is paired is seen in KeyboardTests.
            if Self.pairs, let own = Self.midi.new.first(where: \.online) { Self.midi.select(own) }
            return false
        }
        var rest: [Control] = [], same = 0
        for _ in 0..<100 {
            try await Patience.wait(0.05)
            let now = controls
            let stands = !now.isEmpty && !turns && now.count == rest.count && zip(now, rest).allSatisfy { $0.name == $1.name && ($0.frame == $1.frame || $0.isInBar && $0.frame.isNear($1.frame)) }
            same = stands ? same + 1 : 0
            // All words are drawn anew, so that only those count that stand there now.
            if same == 2 { words.look += 1 }
            if same == 4 { return look() }
            if !stands { rest = now }
        }
    }

    /// What was not whole on the page once it stood still, cut with "…" or broken within a word, and still not at the next look at the page.
    private(set) var cut: Set<String> = []
    /// What was so at one look, and at no later one whole. A list lays out a row below its edge before that has its height, and draws it so, once, unseen.
    private(set) var seen: Set<String> = []
    func forget() { (cut, seen, open) = ([], [], [:]) }
    private var open: [String: (picture: Data?, looks: Int)] = [:]

    private func look() {
        let whole = words.whole, now = words.found.subtracting(whole).union(labels).subtracting(Words.mayBeCut)
        seen.subtract(whole)
        seen.formUnion(now)
        open = open.filter { now.contains($0.key) }
        let new = now.subtracting(open.keys)
        if !new.isEmpty { let own = picture.pngData(); for words in new { open[words] = (own, 0) } }
        for words in now {
            open[words]!.looks += 1
            if open[words]!.looks == 2, cut.insert(words).inserted { keep(words) }
        }
    }
    /// The picture of the page on which it was seen first.
    private func keep(_ words: String) {
        if let own = open[words]?.picture, pictures.insert(own.hashValue).inserted { Attachment.record([UInt8](own), named: "cut \(Int(size.width)) \(words.prefix(40).replacing("/", with: " ")).png") }
    }
    private var pictures: Set<Int> = []

    /// The same of what UIKit writes: titles in the bar, choices beside each other.
    private var labels: Set<String> {
        Set(views(UILabel.self).filter { $0.window != nil && $0.bounds.width > 0 && $0.numberOfLines == 1 && !$0.adjustsFontSizeToFitWidth && $0.intrinsicContentSize.width > $0.bounds.width + 1 }.compactMap(\.text))
    }

    /// The page from its top to its end, a screen at a time.
    func through(by share: CGFloat = 0.8, _ look: (Int) throws -> Void = { _ in }) async throws {
        try await settle()
        for screen in 1...60 {
            try look(screen)
            guard goOn(share) else { return }
            try await stepped()
        }
    }

    /// After a step down a page that has come to rest: nothing moves there, so that only the words are waited for. To `settle` at each step looked five times at all that can be tapped,
    /// and the 90 cases of `PagesTests.wholeWords` took 26 minutes on a full Mac (1 January 2027).
    private func stepped() async throws {
        window.layoutIfNeeded()
        words.look += 1
        var before = 0, same = 0
        for _ in 0..<100 where same < 2 {
            try await Patience.wait(0.015)
            let now = words.count
            same = now > 0 && now == before ? same + 1 : 0
            before = now
        }
        look()
    }

    /// The words that stand cut or broken on the page, from its top to its end. Those that were seen so are looked at once more in other steps: then other rows lie below the edge.
    func cutWords(_ look: (Int) throws -> Void) async throws -> Set<String> {
        try await through(look)
        let first = seen
        guard !first.isEmpty else { return [] }
        forget()
        if let list { list.setContentOffset(CGPoint(x: list.contentOffset.x, y: -list.adjustedContentInset.top), animated: false) }
        try await through(by: 0.55)
        return first.intersection(seen)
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

/// The words that a page draws, as SwiftUI lays them out: each text tells whether it is whole.
@MainActor @Observable final class Words {
    var look = 0
    @ObservationIgnored private let kept = Kept()
    var found: Set<String> { kept.all(look).cut }
    /// Those that were drawn whole.
    var whole: Set<String> { kept.all(look).whole }
    /// How many were drawn since the last look.
    var count: Int { let all = kept.all(look); return all.cut.count + all.whole.count }

    /// Names that others gave, in a list whose lines are all of one height; the page behind has them whole.
    static let mayBeCut: Set<String> = []

    final class Kept: @unchecked Sendable {
        private let lock = NSLock()
        private var all: [Int: (cut: Set<String>, whole: Set<String>)] = [:]
        func add(_ words: String, _ look: Int, isWhole: Bool = false) { lock.withLock { _ = isWhole ? all[look, default: ([], [])].whole.insert(words) : all[look, default: ([], [])].cut.insert(words) } }
        func all(_ look: Int) -> (cut: Set<String>, whole: Set<String>) { lock.withLock { all[look] ?? ([], []) } }
    }

    struct Renderer: TextRenderer {
        let kept: Kept, look: Int

        func draw(layout: Text.Layout, in context: inout GraphicsContext) {
            for line in layout {
                context.draw(line)
                let part = Self.fragment(line), all = (part?.attributedString.string ?? "a text without a name") as NSString, end = part.map { NSMaxRange($0.characterRange) } ?? 0
                kept.add(all as String, look, isWhole: !layout.isTruncated)
                // A line ends between two letters or digits.
                if end > 0, end < all.length, all.substring(with: NSRange(location: end - 1, length: 2)).unicodeScalars.allSatisfy({ CharacterSet.alphanumerics.contains($0) }) {
                    kept.add("\(all.substring(to: end))|\(all.substring(from: end))", look)
                }
            }
        }

        /// The line as TextKit has it, with its text; SwiftUI itself tells only the places of the letters.
        private static func fragment(_ one: Any, _ deep: Int = 0) -> NSTextLineFragment? {
            (one as? NSTextLineFragment) ?? (deep > 4 ? nil : Mirror(reflecting: one).children.lazy.compactMap { fragment($0.value, deep + 1) }.first)
        }
    }

    var renderer: Renderer { Renderer(kept: kept, look: look) }
}

private struct Watched: ViewModifier {
    let words: Words?
    @ViewBuilder func body(content: Content) -> some View { if let words { content.textRenderer(words.renderer) } else { content } }
}

private extension CGRect {
    func isNear(_ other: CGRect) -> Bool { [minX - other.minX, maxX - other.maxX, minY - other.minY, maxY - other.maxY].allSatisfy { abs($0) < 0.5 } }
}
