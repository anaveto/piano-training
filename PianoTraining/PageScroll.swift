import Observation

// Scrolling through the music while it goes on (Lines in SightReadingView.swift).

/// All lines of a page under each other, with the height of each. A place among them is the number of a line, and its part that has gone over the upper edge.
struct LineStack {
    let count: Int
    let high: (Int) -> Double

    /// So many points from one place down to another; less than nothing upwards.
    func way(from: Double, to: Double) -> Double {
        if to < from { return -way(from: to, to: from) }
        return (Int(from)..<max(Int(from), min(count, Int(to.rounded(.up))))).reduce(0) { $0 + high($1) * (min(to, Double($1 + 1)) - max(from, Double($1))) }
    }

    /// The place so many points below another one, or above it, no further than the lines reach.
    func place(_ points: Double, from: Double) -> Double {
        var place = min(max(0, from), Double(count)), left = points
        while left > 0, place < Double(count) {
            let line = Int(place), high = max(1, high(line)), rest = (Double(line + 1) - place) * high
            if left < rest { return place + left / high }
            (place, left) = (Double(line + 1), left - rest)
        }
        while left < 0, place > 0 {
            let line = Int(place.rounded(.up)) - 1, high = max(1, high(line)), rest = (place - Double(line)) * high
            if -left < rest { return place + left / high }
            (place, left) = (Double(line), left + rest)
        }
        return place
    }

    /// The lines of which something is seen on a page of this height.
    func seen(at place: Double, _ height: Double) -> Range<Int> {
        let first = min(Int(place), max(0, count - 1))
        var last = first, room = height + (place - Double(first)) * (count > 0 ? high(first) : 0)
        while last < count, room > 0 { (room, last) = (room - high(last), last + 1) }
        return first..<last
    }
}

/// Where a finger has drawn the page to while the music goes on. It stays there until the music comes to its next line, which then stands at the top as ever; while the finger is down or the page
/// still glides, nothing else moves it.
@MainActor @Observable final class PageScroll {
    /// The place at the top of the page; nothing while it goes with the music.
    private(set) var at: Double?
    /// The lines that are seen there.
    private(set) var seen: Range<Int>?
    /// The heights of the lines as they were drawn; before that they are reckoned.
    private(set) var heights: [Int: Double] = [:]
    @ObservationIgnored private(set) var isHeld = false
    /// What stood at the top when the finger came, and how far the scroll view was scrolled then.
    @ObservationIgnored private var start = (place: 0.0, offset: 0.0)
    /// How far the scroll view was scrolled to before any finger came.
    @ObservationIgnored private var stand: Double?

    func lines(_ count: Int, _ high: @escaping (Int) -> Double) -> LineStack { LineStack(count: count) { self.heights[$0] ?? high($0) } }

    /// So high a line was drawn.
    func measures(_ line: Int, _ height: Double) { if heights[line].map({ abs($0 - height) > 0.1 }) ?? true { heights[line] = height } }
    /// Another width, or other music under the same numbers.
    func forgets() { if !heights.isEmpty { heights = [:] } }

    /// Without a finger the scroll view is scrolled to here.
    func stands(at offset: Double) { stand = offset }
    /// A finger begins to draw the page on which the line `top` stands at the top. The page has gone a few points with it by the time that this is told: it counts from where it stood, unless that is too far
    /// away for a first move.
    func begins(top: Int, offset: Double) {
        guard !isHeld else { return }
        (isHeld, start) = (true, (at ?? Double(top), stand.flatMap { abs($0 - offset) < 60 ? $0 : nil } ?? offset))
    }
    func moves(to offset: Double, _ lines: LineStack, height: Double) {
        guard isHeld else { return }
        let new = lines.place(offset - start.offset, from: start.place), own = lines.seen(at: new, height)
        if at != new { at = new }
        if seen != own { seen = own }
    }
    /// The finger is gone and the page stands.
    func rests() { isHeld = false }

    /// The music has come to another line. Whether the page goes back to it now.
    func follows() -> Bool {
        guard at != nil, !isHeld else { return false }
        (at, seen) = (nil, nil)
        return true
    }
}
