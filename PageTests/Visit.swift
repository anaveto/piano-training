import Hammer
import SwiftUI
import Testing
@testable import PianoTraining

/// The pedals and keys that are chosen, also those that are chosen while the page stands: read in a body, or a change would not be seen.
private struct Acts: ViewModifier {
    func body(content: Content) -> some View {
        content.onChange(of: Store.shared.settings.acts, initial: true) { Drawn.midi.acts = Store.shared.settings.acts }
    }
}

extension Trait where Self == IssueHandlingTrait {
    /// What stands on the page when something is not as expected: its picture and its words. `Visit.wait` tells them itself.
    static var shown: Self {
        .compactMapIssues { issue in
            guard Thread.isMainThread, !issue.comments.contains(where: { $0.rawValue.hasPrefix("not within ") }) else { return issue }
            MainActor.assumeIsolated {
                guard let page = Visit.now, !page.drawn.window.isHidden else { return }
                if let picture = page.drawn.picture.pngData() { Attachment.record([UInt8](picture), named: "not as expected.png") }
                Attachment.record(page.everything.map { "\($0.label!) | \($0.value ?? "") | \($0.frame)\($0.isVisible ? "" : " out of sight")" }.joined(separator: "\n"), named: "not as expected.txt")
            }
            return issue
        }
    }
}

/// The app from its first page on, used with a finger in its own process: every touch is a real one that has to reach what lies there, and nothing waits longer
/// than the app does. The iPad is held upright: on a page turned across no touch arrives, `PagesTests` looks at those. The touches are those of https://github.com/lyft/Hammer.
@MainActor final class Visit {
    let drawn: Drawn, hand: EventGenerator
    /// The page gives the keys back by its own buttons alone, and not when its window goes.
    var keepsKeys = false
    /// The page of a case that failed before its end would go on hearing the keys.
    private static var last: Drawn?
    /// The one whose page stands, for what a failure shows.
    fileprivate static weak var now: Visit?

    /// `settings`: those that differ from the first ones. `kept`: everything is as the visit before left it. `size`: of a window beside another app; one across can be read, not touched, an upright one may be low. `type`: how large the text is.
    init(_ settings: String = "{}", _ size: CGSize = Drawn.upright, kept: Bool = false, type: DynamicTypeSize = .large, statistics: Statistics? = nil, reads: Bool = true) async throws {
        UserDefaults.standard.register(defaults: ["checkUp": false])
        if !kept {
            Store.shared.settings = try Settings(saved: Data(settings.utf8))
            // As a start of the app or the rows of the settings do; else a training goes by what the page of the case before told it last.
            Courses.shared.adopt(Store.shared.settings)
        }
        Self.last?.close()
        Notices.shared.dismiss()
        // The messages over every page and what the pedals do, as in App.swift.
        drawn = Drawn(HomeView(courses: .shared).environment(statistics ?? Drawn.statistics).environment(\.scenePhase, .active).overlay { NoticeView() }
            .modifier(Acts()), size, reads: reads, kept: kept)
        // Of the window, so that the sheets have it, too.
        drawn.window.traitOverrides.preferredContentSizeCategory = UIContentSizeCategory(type)
        // As iPadOS does with a window beside another app.
        if size.width < 600 { drawn.window.traitOverrides.horizontalSizeClass = .compact }
        Self.last = drawn
        drawn.window.makeKey()
        hand = try await EventGenerator(window: drawn.window)
        Self.now = self
        try await see("Automatic practice")
        try await drawn.settle()
        try await wait(10, "no keyboard is connected") { Drawn.midi.connected != nil }
    }

    func close() async throws {
        try await hand.finish()
        drawn.close()
        if keepsKeys { return Drawn.midi.onKey = nil }
        // A page gives the keys back when it is gone. The next one has to take them after that, or it hears nothing.
        try await Patience.wait(2) { Drawn.midi.onKey == nil }
    }

    /// A page alone, with its data given. Across it hears a keyboard, but feels no touch. `kept`: as for `Drawn`.
    init(on page: some View, _ size: CGSize = Drawn.upright, _ settings: Settings = Settings(), kept: Bool = false) async throws {
        Store.shared.settings = settings
        drawn = Drawn(page.environment(\.scenePhase, .active), size, kept: kept)
        drawn.window.makeKey()
        hand = try await EventGenerator(window: drawn.window)
        Self.now = self
        try await drawn.settle()
    }

    // MARK: What is there

    /// What the page tells, but for what is hidden.
    var all: [ElementSnapshot] { everything.filter(\.isVisible) }

    /// Also what stands above and below the screen.
    var everything: [ElementSnapshot] {
        func flat(_ one: ElementSnapshot) -> [ElementSnapshot] { [one] + one.children.flatMap(flat) }
        return flat(hand.elementSnapshot()).filter { $0.label?.isEmpty == false }
    }

    /// Those with this identifier, whether they tell a name or not.
    func all(identifier: String) -> [ElementSnapshot] {
        func flat(_ one: ElementSnapshot) -> [ElementSnapshot] { [one] + one.children.flatMap(flat) }
        return flat(hand.elementSnapshot()).filter { $0.isVisible && $0.identifier == identifier }
    }

    /// The first with this name, or whose name begins so.
    func one(_ name: String, _ traits: UIAccessibilityTraits = [], begins: Bool = false) -> ElementSnapshot? {
        let all = all.filter { (begins ? $0.label!.hasPrefix(name) : $0.label == name) && $0.traits.contains(traits) }
        return all.first(where: \.isHittable) ?? all.first
    }

    /// Whether a finger reaches the middle of it: of a row that is cut off, only what is on the page counts as hittable.
    func isReached(_ it: ElementSnapshot?, edge: CGFloat = 4) -> Bool { it.map { $0.isHittable && drawn.window.bounds.insetBy(dx: 0, dy: edge).contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) } == true }

    /// Waits until it is so: at most as long as nobody would wait for the app.
    @discardableResult func wait(_ seconds: Double = 5, _ what: String, _ place: SourceLocation = #_sourceLocation, until isSo: () -> Bool) async throws -> Bool {
        if try await Patience.wait(seconds, until: isSo) { return true }
        Issue.record("not within \(seconds) s: \(what); there: \(all.filter(\.isHittable).compactMap(\.label).prefix(60))", sourceLocation: place)
        if let picture = drawn.picture.pngData() { Attachment.record([UInt8](picture), named: "not there.png") }
        return false
    }

    func see(_ name: String, begins: Bool = false, within seconds: Double = 5, _ place: SourceLocation = #_sourceLocation) async throws { try await wait(seconds, name, place) { one(name, begins: begins) != nil } }
    /// Whether something on the page has these words in it.
    func says(_ words: String) -> Bool { all.contains { $0.label!.contains(words) } }
    func gone(_ name: String, _ place: SourceLocation = #_sourceLocation) async throws { try await wait(5, "\(name) is still there", place) { one(name) == nil } }

    // MARK: What the finger does

    /// `at`: where on it, from 0 to 1 across; the switch of a row and the plus of a stepper stand at its right end.
    func tap(_ name: String, _ traits: UIAccessibilityTraits = .button, at share: Double = 0.5, begins: Bool = false, _ place: SourceLocation = #_sourceLocation) async throws {
        guard try await wait(5, "\(name) cannot be tapped", place, until: { isReached(one(name, traits, begins: begins)) }), let it = one(name, traits, begins: begins) else { return }
        Drawn.tell("a tap on \(name)")
        try await hand.fingerTap(at: CGPoint(x: it.frame.minX + share * it.frame.width, y: it.frame.midY))
        try await drawn.settle()
    }

    /// Draws the page up until it is there and nothing lies on it; what is not below is looked for from the top on. Where the words of a row and its button have the same name, the button is meant: the words can be on the page while it is still below.
    func scroll(to name: String, _ traits: UIAccessibilityTraits = [], begins: Bool = false, _ place: SourceLocation = #_sourceLocation) async throws {
        func isThere(edge: CGFloat = 4) -> Bool {
            let isButton = everything.contains { (begins ? $0.label!.hasPrefix(name) : $0.label == name) && $0.traits.contains(.button) }
            return isReached(one(name, isButton ? traits.union(.button) : traits, begins: begins), edge: edge)
        }
        for _ in 0..<2 {
            for _ in 0..<40 {
                // At the very edge the next change of the page would take it away.
                if isThere(edge: 40) { return }
                guard drawn.goOn() else { break }
                try await drawn.settle()
            }
            if isThere() { return }
            for list in drawn.views(UIScrollView.self) where list.isScrollEnabled { list.setContentOffset(CGPoint(x: list.contentOffset.x, y: -list.adjustedContentInset.top), animated: false) }
            try await drawn.settle()
        }
        try #require(isThere(), "\(name) is not reached; there: \(all.compactMap(\.label).suffix(30))", sourceLocation: place)
    }

    /// What the bar of the page on top says.
    var bar: String? { drawn.bar?.topItem?.title }

    /// The button at the left end of the bar.
    var wayBack: ElementSnapshot? { drawn.bar.flatMap { bar in all.filter { $0.traits.contains(.button) && $0.isHittable && bar.convert(bar.bounds, to: drawn.window).contains($0.frame) }.min { $0.frame.minX < $1.frame.minX } } }
    func back(_ place: SourceLocation = #_sourceLocation) async throws {
        guard let button = wayBack else { return _ = Issue.record("no way back", sourceLocation: place) }
        // Twice the page that was to be left still stood there (36.5, 1 January 2027), and nothing told what had been touched.
        print("back from \(bar ?? "the first page") by \(button.label ?? "-") at \(Int(button.frame.midX)), \(Int(button.frame.midY))")
        try await hand.fingerTap(at: CGPoint(x: button.frame.midX, y: button.frame.midY))
        try await drawn.settle()
    }

    /// The nearest button beside a spinner, as -10 or +10.
    func jump(_ name: String, up: Bool, _ times: Int = 1, _ place: SourceLocation = #_sourceLocation) async throws {
        try await scroll(to: name, [], begins: false, place)
        let end = up ? " more" : " less"
        func own() -> ElementSnapshot? {
            all.filter { one in one.traits.contains(.button) && one.label!.hasSuffix(end) && one.label!.range(of: ", ", options: .backwards).map { row in one.label![..<row.lowerBound] }.map { name == $0 || name.hasSuffix(", " + $0) } == true }
                .filter { isReached($0) }.min { by($0) < by($1) }
        }
        func by(_ one: ElementSnapshot) -> Double { one.label!.dropLast(end.count).split(separator: " ").last.flatMap { Double($0) } ?? 0 }
        for _ in 0..<times {
            guard let it = own() else { return _ = Issue.record("\(name) has no button for ten\(end); there: \(all.compactMap(\.label).prefix(60))", sourceLocation: place) }
            try await hand.fingerTap(at: CGPoint(x: it.frame.midX, y: it.frame.midY))
            try await drawn.settle()
        }
    }

    /// What stands in the middle of a wheel at this moment, also while it turns.
    func middle(_ wheel: UIView) -> String? {
        func labels(_ view: UIView) -> [UILabel] { view.subviews.flatMap { one in (one as? UILabel).map { [$0] } ?? labels(one) } }
        func off(_ label: UILabel) -> CGFloat { abs(label.convert(CGPoint(x: label.bounds.midX, y: label.bounds.midY), to: wheel).x - wheel.bounds.midX) }
        return labels(wheel).filter { $0.text?.isEmpty == false }.min { off($0) < off($1) }?.text
    }

    /// The wheel of a row with a spinner.
    func wheel(_ name: String) -> UIView? { drawn.views(UIPickerView.self).compactMap(\.superview).first { wheel in wheel.accessibilityLabel.map { name == $0 || name.hasSuffix(", " + $0) } == true } }

    /// One step of a number, with the plus or the minus of its row; on a spinner one stop, as VoiceOver turns it. What a finger does there stands in SoundTests and with `jump`.
    func step(_ name: String, up: Bool, _ times: Int = 1, _ place: SourceLocation = #_sourceLocation) async throws {
        // A number in a row of its own tells its plus and minus itself.
        func own() -> CGRect? { all.first { $0.label!.hasSuffix(", \(name), \(up ? "Increment" : "Decrement")") }?.frame }
        for _ in 0..<40 { if own() != nil || one(name)?.isHittable == true { break }; guard drawn.goOn() else { break }; try await drawn.settle() }
        if own() != nil {
            for _ in 0..<times { if let there = own() { try await hand.fingerTap(at: CGPoint(x: there.midX, y: there.midY)) } }
            return try await drawn.settle()
        }
        try await scroll(to: name, [], begins: false, place)
        guard let it = one(name) else { return }
        if let wheel = wheel(name) {
            for _ in 0..<times { if up { wheel.accessibilityIncrement() } else { wheel.accessibilityDecrement() } }
            return try await drawn.settle()
        }
        let steppers = drawn.views(UIStepper.self).map { $0.convert($0.bounds, to: drawn.window) }
        guard let own = steppers.first(where: { $0.midY > it.frame.minY && $0.midY < it.frame.maxY }) else { return _ = Issue.record("\(name) has no plus and minus; \(it.frame), \(steppers)", sourceLocation: place) }
        for _ in 0..<times { try await hand.fingerTap(at: CGPoint(x: own.minX + (up ? 0.75 : 0.25) * own.width, y: own.midY)) }
        try await drawn.settle()
    }

    /// Turns the switch of a row on or off.
    func turn(_ name: String, _ place: SourceLocation = #_sourceLocation) async throws {
        try await scroll(to: name, [], begins: false, place)
        guard let it = one(name) else { return }
        // Where two rows stand side by side, the one that follows the name.
        let own = drawn.views(UISwitch.self).map { $0.convert($0.bounds, to: drawn.window) }.filter { $0.midY > it.frame.minY && $0.midY < it.frame.maxY && $0.minX > it.frame.midX }.min { $0.minX < $1.minX }
        guard let own else { return _ = Issue.record("\(name) has no switch", sourceLocation: place) }
        try await hand.fingerTap(at: CGPoint(x: own.midX, y: own.midY))
        try await drawn.settle()
    }

    /// Takes something out of the menu of a row; its button is only a part of the row, or stands beside the name as one of its own.
    func choose(_ name: String, from row: String, _ place: SourceLocation = #_sourceLocation) async throws {
        try await scroll(to: row, begins: true, place)
        func button() -> CGRect? {
            guard let it = one(row, .button, begins: true) ?? one(row, begins: true) else { return nil }
            return it.traits.contains(.button) ? drawn.views(UIButton.self).map { $0.convert($0.bounds, to: drawn.window) }.first { it.frame.contains(CGPoint(x: $0.midX, y: $0.midY)) }
                // At the end of the row, or under a long explanation. What lies behind the settings is there, too, and a finger does not reach it.
                : all.filter { $0.traits.contains(.button) && $0.isHittable && $0.frame.midY > it.frame.minY }.map(\.frame).min { $0.minY < $1.minY }
        }
        // The menu of a row that is a button itself comes after its name, on a full Mac a second and more.
        if one(row, .button, begins: true) != nil { guard try await wait(5, "\(row) has no menu", place, until: { button() != nil }) else { return } }
        // Under a long explanation it can still lie below the screen when the name of the row is there.
        for _ in 0..<5 { if let own = button(), own.midY < drawn.window.bounds.maxY - 40 { break }; guard drawn.goOn(0.2) else { break }; try await drawn.settle() }
        guard let own = button() else { return _ = Issue.record("\(row) has no menu; \(one(row, begins: true)?.frame ?? .null)", sourceLocation: place) }
        // The same name may stand in other rows, too: the one in a view that came with the menu, once it has come to rest.
        let behind = Set(drawn.views(UIView.self, in: drawn.window).map(ObjectIdentifier.init))
        func entry() -> CGRect? { all.first { $0.label == name && !behind.contains(ObjectIdentifier($0.element.containerView)) }?.frame }
        try await hand.fingerTap(at: CGPoint(x: own.midX, y: own.midY))
        guard try await wait(5, "\(name) is not in the menu", place, until: { entry() != nil }) else { return }
        try await drawn.settle()
        if let picture = drawn.picture.pngData() { Attachment.record([UInt8](picture), named: "the menu of \(row).png") }
        guard let entry = entry() else { return _ = Issue.record("\(name) has left the menu", sourceLocation: place) }
        try await touch(CGPoint(x: entry.midX, y: entry.midY))
    }

    /// Draws the finger from one point of the page to another in so many seconds; before that it rests, as on a handle.
    func drag(_ from: CGPoint, _ to: CGPoint, _ seconds: Double, after rest: Double = 0) async throws {
        try await hand.fingerDown(at: from)
        try await self.rest(rest, at: from)
        try await hand.fingerMove(to: to, duration: seconds)
        try await hand.fingerUp()
        try await drawn.settle()
    }

    func type(_ text: String) async throws { try await hand.keyType(text) }

    /// Writes this into the field with this name, behind what stands there.
    func write(_ text: String, in name: String, _ place: SourceLocation = #_sourceLocation) async throws {
        func field() -> UIView? {
            (drawn.views(UITextField.self) as [UIView] + drawn.views(UITextView.self) as [UIView]).first { ($0 as? UITextField)?.placeholder == name || $0.accessibilityLabel == name || $0.accessibilityIdentifier == name }
        }
        func isInSight(_ view: UIView) -> Bool { let frame = view.convert(view.bounds, to: drawn.window); return frame.minY > 130 && frame.maxY < drawn.size.height - 60 }
        for _ in 0..<40 { if field().map(isInSight) ?? (one(name).map { $0.frame.maxY < drawn.size.height - 60 } ?? false) { break }; guard drawn.goOn() else { break }; try await drawn.settle() }
        // One of several lines tells its name only to the page.
        guard let frame = field().map({ $0.convert($0.bounds, to: drawn.window) }) ?? one(name)?.frame else { return _ = Issue.record("no field \(name)", sourceLocation: place) }
        try await hand.fingerTap(at: CGPoint(x: frame.midX, y: frame.midY))
        guard try await wait(5, "the field \(name) does not listen", place, until: { field()?.isFirstResponder ?? drawn.views(UITextView.self).contains(where: \.isFirstResponder) }) else { return }
        try await type(text)
        try await drawn.settle()
    }

    /// Writes this into the field of the search, in place of what stood there.
    func search(_ text: String, isPasted: Bool = false, _ place: SourceLocation = #_sourceLocation) async throws {
        guard try await wait(5, "the field of the search", place, until: { drawn.views(UISearchTextField.self).last != nil }), let field = drawn.views(UISearchTextField.self).last else { return }
        let frame = field.convert(field.bounds, to: drawn.window)
        try await hand.fingerTap(at: CGPoint(x: frame.midX, y: frame.midY))
        try await wait(5, "the field of the search does not listen", place) { field.isFirstResponder }
        field.selectAll(nil)
        // The keyboard has no key for a flat sign: it comes as from the clipboard.
        if !isPasted, text.allSatisfy(\.isASCII) { try await type(text) } else { field.insertText(text) }
        try await drawn.settle()
    }
    /// A tap at a point, on what tells nothing of itself.
    func touch(_ point: CGPoint) async throws {
        Drawn.tell("a touch at \(Int(point.x)) \(Int(point.y))")
        try await hand.fingerTap(at: point)
        try await drawn.settle()
    }

    /// How low the list became while something was done: a row that it takes away by itself and brings back makes it lower for a moment.
    func lowest(_ work: () async throws -> Void) async throws -> CGFloat {
        let list = try #require(drawn.views(UICollectionView.self).first), least = Least(list.contentSize.height)
        let watch = list.observe(\.contentSize) { list, _ in MainActor.assumeIsolated { least.height = min(least.height, list.contentSize.height) } }
        defer { watch.invalidate() }
        try await work()
        return least.height
    }
    private final class Least { var height: CGFloat; init(_ height: CGFloat) { self.height = height } }

    /// The finger that is down rests so long, and until the page has taken it for one that rests: by the clock alone the next move reached a busy app before its own time was over, and the page scrolled in place of it.
    func rest(_ seconds: Double, at point: CGPoint) async throws {
        guard seconds > 0 else { return }
        try await Patience.wait(seconds)   // fixed wait: the finger rests
        var views = drawn.window.hitTest(point, with: nil).map { [$0] } ?? []
        while let next = views.last?.superview { views.append(next) }
        let all = views.flatMap { $0.gestureRecognizers ?? [] }.compactMap { $0 as? UILongPressGestureRecognizer }
        try await Patience.wait(5) { !all.contains { $0.state == .possible && $0.numberOfTouches > 0 && $0.minimumPressDuration <= seconds } }
    }

    /// A finger that comes down, rests so many seconds, is drawn from point to point and stays so long at the last one.
    func draw(_ points: [CGPoint], rests: Double = 0, stays: Double = 0) async throws {
        try await hand.fingerDown(at: points[0])
        try await rest(rests, at: points[0])
        for point in points.dropFirst() { try await hand.fingerMove(to: point, duration: 0.4) }
        // Here the app goes on by itself, which the wait of the hand does not let it.
        if stays > 0 { try await Task.sleep(for: .seconds(stays)) }   // fixed wait: the finger stays
        try await hand.fingerUp()
        try await drawn.settle()
    }

    /// The finger stays on a button until it is so.
    func hold(_ name: String, _ seconds: Double, _ what: String, _ place: SourceLocation = #_sourceLocation, until isSo: () -> Bool) async throws {
        let own = try #require(one(name), "\(name) is not there", sourceLocation: place).frame
        try await hand.fingerDown(at: CGPoint(x: own.midX, y: own.midY))
        try await wait(seconds, what, place, until: isSo)
        try await hand.fingerUp()
        try await drawn.settle()
    }

    /// From one place to another. `rests`: the finger stays before it moves, as it does to choose; else it moves at once.
    func draw(_ from: CGPoint, _ to: CGPoint, rests: Bool = false) async throws {
        try await hand.fingerDown(at: from)
        if rests { try await rest(0.45, at: from) }
        try await hand.fingerMove(to: to, duration: 0.25)
        try await hand.fingerUp()
        try await drawn.settle()
    }

    // MARK: What the piano gets

    /// What the test piano wrote down until now, with what the app tells. Its log lies beside the steps (tools/test.sh).
    private static var log: String { ProcessInfo.processInfo.environment["STEPS"].flatMap { try? String(contentsOfFile: $0.replacing(".steps", with: ".piano.log"), encoding: .utf8) } ?? "" }
    /// The clicks that it got: the drum and how hard.
    static var clicks: [(drum: Int, force: Int)] { log.matches(of: #/"99([0-9A-F]{2})([0-9A-F]{2})"/#).map { (Int($0.1, radix: 16)!, Int($0.2, radix: 16)!) } }
    /// How often the app told this.
    static func told(_ words: String) -> Int { log.ranges(of: words).count }
}
