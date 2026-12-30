import Hammer
import SwiftUI
import Testing
@testable import PianoTraining

/// The app from its first page on, used with a finger in its own process: every touch is a real one that has to reach what lies there, and nothing waits longer
/// than the app does. The iPad is held upright: on a page turned across no touch arrives, `PagesTests` looks at those. The touches are those of https://github.com/lyft/Hammer.
@MainActor final class Visit {
    let drawn: Drawn, hand: EventGenerator

    /// `settings`: those that differ from the first ones. `kept`: everything is as the visit before left it. `isLow`: the page is as low as on an iPad held across.
    init(_ settings: String = "{}", kept: Bool = false, isLow: Bool = false) async throws {
        UserDefaults.standard.register(defaults: ["checkUp": false])
        if !kept { Store.shared.settings = try Settings(saved: Data(settings.utf8)) }
        drawn = Drawn(HomeView(courses: .shared).environment(\.scenePhase, .active), isLow ? CGSize(width: 800, height: 820) : Drawn.upright)
        drawn.window.makeKey()
        hand = try await EventGenerator(window: drawn.window)
        try await see("Automatic practice")
        try await wait(10, "no keyboard is connected") { Drawn.midi.connected != nil }
        try await drawn.settle()
    }

    func close() async throws {
        try await hand.finish()
        drawn.close()
    }

    // MARK: What is there

    /// What the page tells, but for what is hidden.
    var all: [ElementSnapshot] {
        func flat(_ one: ElementSnapshot) -> [ElementSnapshot] { [one] + one.children.flatMap(flat) }
        return flat(hand.elementSnapshot()).filter { $0.isVisible && $0.label?.isEmpty == false }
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

    /// Waits until it is so: at most as long as nobody would wait for the app.
    @discardableResult func wait(_ seconds: Double = 5, _ what: String, _ place: SourceLocation = #_sourceLocation, until isSo: () -> Bool) async throws -> Bool {
        let end = Date.now + seconds
        while !isSo() {
            guard Date.now < end else {
                Issue.record("not within \(seconds) s: \(what); there: \(all.compactMap(\.label).prefix(40))", sourceLocation: place)
                return false
            }
            try await Task.sleep(for: .milliseconds(20))
        }
        return true
    }

    func see(_ name: String, begins: Bool = false, within seconds: Double = 5, _ place: SourceLocation = #_sourceLocation) async throws { try await wait(seconds, name, place) { one(name, begins: begins) != nil } }
    func gone(_ name: String, _ place: SourceLocation = #_sourceLocation) async throws { try await wait(5, "\(name) is still there", place) { one(name) == nil } }

    // MARK: What the finger does

    /// `at`: where on it, from 0 to 1 across; the switch of a row and the plus of a stepper stand at its right end.
    func tap(_ name: String, _ traits: UIAccessibilityTraits = .button, at share: Double = 0.5, begins: Bool = false, _ place: SourceLocation = #_sourceLocation) async throws {
        guard try await wait(5, "\(name) cannot be tapped", place, until: { one(name, traits, begins: begins)?.isHittable == true }), let it = one(name, traits, begins: begins) else { return }
        try await hand.fingerTap(at: CGPoint(x: it.frame.minX + share * it.frame.width, y: it.frame.midY))
        try await drawn.settle()
    }

    /// Draws the page up until it is there and nothing lies on it.
    func scroll(to name: String, _ traits: UIAccessibilityTraits = [], begins: Bool = false, _ place: SourceLocation = #_sourceLocation) async throws {
        for _ in 0..<40 {
            if one(name, traits, begins: begins)?.isHittable == true { return }
            guard drawn.goOn() else { break }
            try await drawn.settle()
        }
        try #require(one(name, traits, begins: begins)?.isHittable == true, "\(name) is not reached; there: \(all.compactMap(\.label).suffix(30))", sourceLocation: place)
    }

    /// What the bar of the page on top says.
    var bar: String? { drawn.bar?.topItem?.title }

    func back(_ place: SourceLocation = #_sourceLocation) async throws {
        let button = drawn.bar.flatMap { bar in all.filter { $0.traits.contains(.button) && $0.isHittable && bar.convert(bar.bounds, to: drawn.window).contains($0.frame) }.min { $0.frame.minX < $1.frame.minX } }
        guard let button else { return _ = Issue.record("no way back", sourceLocation: place) }
        try await hand.fingerTap(at: CGPoint(x: button.frame.midX, y: button.frame.midY))
        try await drawn.settle()
    }

    /// One step of a number, with the plus or the minus of its row.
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
        let steppers = drawn.views(UIStepper.self).map { $0.convert($0.bounds, to: drawn.window) }
        guard let own = steppers.first(where: { $0.midY > it.frame.minY && $0.midY < it.frame.maxY }) else { return _ = Issue.record("\(name) has no plus and minus; \(it.frame), \(steppers)", sourceLocation: place) }
        for _ in 0..<times { try await hand.fingerTap(at: CGPoint(x: own.minX + (up ? 0.75 : 0.25) * own.width, y: own.midY)) }
        try await drawn.settle()
    }

    /// Turns the switch of a row on or off.
    func turn(_ name: String, _ place: SourceLocation = #_sourceLocation) async throws {
        try await scroll(to: name, [], begins: false, place)
        guard let it = one(name) else { return }
        let own = drawn.views(UISwitch.self).map { $0.convert($0.bounds, to: drawn.window) }.first { $0.midY > it.frame.minY && $0.midY < it.frame.maxY }
        guard let own else { return _ = Issue.record("\(name) has no switch", sourceLocation: place) }
        try await hand.fingerTap(at: CGPoint(x: own.midX, y: own.midY))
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
    func search(_ text: String, _ place: SourceLocation = #_sourceLocation) async throws {
        guard try await wait(5, "the field of the search", place, until: { drawn.views(UISearchTextField.self).last != nil }), let field = drawn.views(UISearchTextField.self).last else { return }
        let frame = field.convert(field.bounds, to: drawn.window)
        try await hand.fingerTap(at: CGPoint(x: frame.midX, y: frame.midY))
        try await wait(5, "the field of the search does not listen", place) { field.isFirstResponder }
        field.selectAll(nil)
        try await type(text)
        try await drawn.settle()
    }
    /// A tap at a point, on what tells nothing of itself.
    func touch(_ point: CGPoint) async throws {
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

    /// A finger that comes down, rests so many seconds, is drawn from point to point and stays so long at the last one.
    func draw(_ points: [CGPoint], rests: Double = 0, stays: Double = 0) async throws {
        try await hand.fingerDown(at: points[0])
        try await hand.wait(rests)
        for point in points.dropFirst() { try await hand.fingerMove(to: point, duration: 0.4) }
        // Here the app goes on by itself, which the wait of the hand does not let it.
        if stays > 0 { try await Task.sleep(for: .seconds(stays)) }
        try await hand.fingerUp()
        try await drawn.settle()
    }
}
