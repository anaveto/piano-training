import SwiftUI
import Testing
@testable import PianoTraining

/// Bars of a piece are chosen by a finger (BarChoice.swift): the same way in the whole app, here on the page of a piece.
@MainActor @Suite(.serialized, .shown) struct BarsTests {
    /// The page of a piece of 60 bars, open.
    @MainActor private struct Page {
        let app: Visit
        /// What scrolls, in the window.
        var frame: CGRect { list.convert(list.bounds, to: app.drawn.window) }
        var list: UIScrollView { app.drawn.views(UIScrollView.self).filter { $0.contentSize.height > $0.bounds.height + 1 }.max { $0.bounds.height < $1.bounds.height }! }
        /// Below them a line says which are chosen, and is no button.
        private var all: [(number: Int, frame: CGRect, isChosen: Bool)] { app.all.compactMap { one in one.label!.hasPrefix("Bar ") && one.traits.contains(.button) ? Int(one.label!.dropFirst(4)).map { ($0, one.frame, one.traits.contains(.selected)) } : nil }.sorted { $0.0 < $1.0 } }
        var bars: [(number: Int, frame: CGRect)] { all.map { ($0.number, $0.frame) } }
        var chosen: [Int] { all.filter(\.isChosen).map(\.number) }
        func bar(_ number: Int) throws -> CGRect { try #require(all.first { $0.number == number }?.frame, "bar \(number)") }
        func middle(_ number: Int) throws -> CGPoint { let own = try bar(number); return CGPoint(x: own.midX, y: own.midY) }
        func expect(_ what: Comment, _ range: ClosedRange<Int>?, _ place: SourceLocation = #_sourceLocation) { #expect(chosen == range.map(Array.init) ?? [], what, sourceLocation: place) }
        /// The bars of the line that lies nearest to this height.
        func line(near height: Double) throws -> [(number: Int, frame: CGRect)] {
            let own = try #require(bars.min { abs($0.frame.midY - height) < abs($1.frame.midY - height) })
            return bars.filter { abs($0.frame.midY - own.frame.midY) < 3 }
        }
    }

    private func open(isLow: Bool = false) async throws -> Page {
        Made.begin()
        Made.piece(60)
        let app = try await Visit("{}", isLow ? CGSize(width: 800, height: 820) : Drawn.upright)
        // On a low page the card lies under the lower edge.
        try await app.scroll(to: "Learn a piece")
        try await app.tap("Learn a piece")
        try await app.scroll(to: "Little tune", begins: true)
        try await app.tap("Little tune", [], begins: true)
        try await app.wait(15, "the notes") { app.one("Bar 1") != nil }
        try await app.drawn.settle()
        return Page(app: app)
    }

    /// A tap chooses a bar, on another one that one instead, on the only one none; also where a note is.
    @Test func byATap() async throws {
        let page = try await open(), app = page.app
        try await app.touch(page.middle(5)); page.expect("a tap", 5...5)
        try await app.touch(page.middle(7)); page.expect("another bar: that one instead", 7...7)
        try await app.touch(page.middle(7)); page.expect("the chosen one: none", nil)
        let own = try page.bar(6)
        try await app.touch(CGPoint(x: own.minX + 0.12 * own.width, y: own.minY + 0.2 * own.height)); page.expect("at a note", 6...6)
        try await app.close()
    }

    /// A finger that rests and is drawn chooses all from the first bar to the last one, over the lines and backwards; the handles change the ends; a finger that moves at once scrolls.
    @Test func byADrag() async throws {
        let page = try await open(), app = page.app
        try await app.draw([page.middle(6), page.middle(11)], rests: 0.6); page.expect("from bar 6 to 11", 6...11)
        #expect(app.one("Bars 6 to 11") != nil)
        try await app.touch(page.middle(3))
        try await app.draw([page.middle(3), page.middle(2)], rests: 0.6); page.expect("backwards", 2...3)
        let last = try page.bar(3), first = try page.bar(2)
        try await app.draw([CGPoint(x: last.maxX, y: last.maxY + 7), page.middle(8)]); page.expect("the handle at the end, to bar 8", 2...8)
        try await app.draw([CGPoint(x: first.minX, y: first.minY - 7), page.middle(1)]); page.expect("the handle at the beginning, to bar 1", 1...8)
        let before = page.list.contentOffset.y
        try await app.draw([page.middle(6), page.middle(1)])
        #expect(page.list.contentOffset.y > before + 60, "a plain drag scrolls")
        page.list.setContentOffset(CGPoint(x: 0, y: before), animated: false)
        try await app.drawn.settle()
        page.expect("and chooses nothing", 1...8)
        try await app.tap("All bars"); page.expect("all bars", nil)
        try await app.close()
    }

    /// At the lower edge the page goes on under the finger, and the choice with it.
    @Test func overTheEdge() async throws {
        let page = try await open(), app = page.app, seen = try #require(page.bars.last?.number)
        // The page is longer with several bars chosen than with one: its edge is taken before.
        let edge = CGPoint(x: page.frame.midX, y: page.frame.maxY - 25)
        try await app.touch(page.middle(5))
        try await app.draw([page.middle(5), edge], rests: 0.6, stays: 3)
        let state = try #require(app.one("Bars 5 to ", begins: true)?.label, "from bar 5"), last = Int(state.split(separator: " ").last!)!
        #expect(last > seen + 4, "\(state), \(seen) bars were seen before")
        try await app.close()
    }

    /// On a low page: a finger that comes down at the upper edge and goes sideways chooses in its line, and nothing scrolls; a handle goes back; the left hand of a line belongs to it; the lower edge scrolls.
    @Test func onALowPage() async throws {
        let page = try await open(isLow: true), app = page.app, line = try page.line(near: page.frame.midY), first = try #require(line.first), last = try #require(line.last)
        #expect(line.count > 1)
        try await app.draw([page.middle(first.number), page.middle(last.number)], rests: 0.6); page.expect("along a line", first.number...last.number)
        let end = try page.bar(last.number)
        try await app.draw([CGPoint(x: end.maxX, y: end.maxY + 7), page.middle(last.number - 1)]); page.expect("the handle back", first.number...last.number - 1)
        // As long as with several bars chosen.
        let edge = CGPoint(x: page.frame.midX, y: page.frame.maxY - 20)
        // The line stands with its middle within the upper edge, a tenth of the page.
        page.list.contentOffset.y += first.frame.midY - page.frame.minY - page.list.adjustedContentInset.top - 0.05 * page.frame.height
        try await app.drawn.settle()
        let before = page.list.contentOffset.y
        try await app.draw([page.middle(last.number), page.middle(first.number)], rests: 0.6, stays: 1)
        page.expect("sideways at the upper edge", first.number...last.number)
        #expect(page.list.contentOffset.y == before, "nothing scrolls")
        let lower = try #require(page.bars.last { $0.frame.maxY < page.frame.maxY - 90 }), seen = try #require(page.bars.last?.number)
        try await app.touch(CGPoint(x: lower.frame.midX, y: lower.frame.maxY - 6)); page.expect("the left hand of a line", lower.number...lower.number)
        try await app.draw([page.middle(lower.number), edge], rests: 0.6, stays: 3)
        let state = app.one("Bars \(lower.number) to ", begins: true)?.label ?? "none are chosen"
        #expect(page.list.contentOffset.y > before + 60 && Int(state.split(separator: " ").last!) ?? 0 > seen, "the lower edge: \(state), \(seen) was seen before")
        try await app.close()
    }
}
