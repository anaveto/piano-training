import CoreGraphics
import Foundation
import Observation

/// Where the bars of a page stand, in the page's own measure. Each view that shows some says so itself (`stands`), and they are gone when it is no longer shown.
@MainActor @Observable final class BarPlaces {
    nonisolated static let space = "bars"
    private(set) var lines: [UUID: [Int: CGRect]] = [:]

    func set(_ line: UUID, _ bars: [Int: CGRect]?) { if lines[line] != bars { lines[line] = bars } }

    var bars: [Int] { Set(lines.values.flatMap(\.keys)).sorted() }
    /// Of a bar that goes over several lines the part on the first or on the last one.
    func frame(_ bar: Int, isEnd: Bool = false) -> CGRect? { lines.values.compactMap { $0[bar] }.max { isEnd ? $0.minY < $1.minY : $0.minY > $1.minY } }

    /// The bar at a place: of the nearest line the one above, below or beside which it is. None that is further away than `reach`.
    func bar(at place: CGPoint, reach: Double = .infinity) -> Int? {
        func far(_ frame: CGRect) -> (y: Double, x: Double) { (max(frame.minY - place.y, place.y - frame.maxY, 0), max(frame.minX - place.x, place.x - frame.maxX, 0)) }
        guard let best = lines.values.joined().min(by: { far($0.value) < far($1.value) }), max(far(best.value).x, far(best.value).y) <= reach else { return nil }
        return best.key
    }

    /// Parts of the width of a view that stands there, in the page's own measure.
    nonisolated static func placed(_ bars: [Int: CGRect], in own: CGRect) -> [Int: CGRect] { bars.mapValues { CGRect(x: own.minX + $0.minX * own.width, y: own.minY + $0.minY * own.width, width: $0.width * own.width, height: $0.height * own.width) } }
}

extension Range<Int> {
    /// What a tap on a bar makes of the bars that are chosen.
    static func tapped(_ bar: Int?, _ chosen: Range<Int>?) -> Range<Int>? { bar.flatMap { chosen == $0..<$0 + 1 ? nil : $0..<$0 + 1 } }
    /// All from one bar to another, whichever comes first.
    static func bars(_ a: Int, _ b: Int) -> Range<Int> { Swift.min(a, b)..<Swift.max(a, b) + 1 }
    /// The bar at one of the two ends, where a handle stands, and the one that stays while it is drawn.
    func bar(atEnd isEnd: Bool) -> Int { isEnd ? upperBound - 1 : lowerBound }
    /// "Choose up to here": from the far end to this bar.
    func upTo(_ bar: Int) -> Range<Int> { .bars(self.bar(atEnd: bar < lowerBound), bar) }
}

/// A finger on the bars, as it rests, is drawn and lets go. `broken`: it had not finished when something else took it, such as a second one that makes the page larger.
enum PullPhase { case began, moved, ended, broken }

/// What a finger makes of the bars that are chosen (BarChoice.swift): one that rested anywhere in the music, or one on a handle.
@MainActor struct BarPull {
    /// The end that stays while a finger moves the other one.
    private(set) var fixed: Int?
    /// What was chosen when the finger came.
    private var before: Range<Int>?
    /// It rests on something else of the page, which has it until it leaves.
    private var isOther = false
    /// What the finger feels: a bar was taken, or other ones are chosen now.
    enum Felt { case taken, changed }

    /// So far beside the music a finger still means a bar when it comes down; on its way it means the nearest one, however far.
    static let reach = 60.0

    nonisolated init() {}

    /// `other`: asked where a finger comes down, before the bars are.
    mutating func rest(_ place: CGPoint, _ phase: PullPhase, _ places: BarPlaces, _ chosen: inout Range<Int>?, other: ((CGPoint, PullPhase) -> Bool)?) -> Felt? {
        if phase == .began { isOther = other?(place, .began) == true }
        if phase == .broken {
            // Whoever shows the page may give back more than the bars: what else was chosen when the finger came.
            if other?(place, .broken) == true || isOther { (fixed, isOther) = (nil, false) }
            return pull(place, .broken, places, &chosen) { nil }
        }
        if isOther {
            if phase != .began { _ = other?(place, phase) }
            return nil
        }
        return pull(place, phase, places, &chosen) { places.bar(at: place, reach: Self.reach) }
    }

    /// `from`: the end that stays, looked up when the finger comes down.
    mutating func pull(_ place: CGPoint, _ phase: PullPhase, _ places: BarPlaces, _ chosen: inout Range<Int>?, from: () -> Int?) -> Felt? {
        switch phase {
        case .began:
            (fixed, before) = (from(), chosen)
            guard let fixed else { return nil }
            if chosen?.contains(fixed) != true { chosen = fixed..<fixed + 1 }
            return .taken
        case .moved:
            guard let fixed, let bar = places.bar(at: place) else { return nil }
            let new = Range.bars(fixed, bar)
            guard new != chosen else { return nil }
            chosen = new
            return .changed
        case .ended:
            end()
            return nil
        case .broken:
            if fixed != nil { chosen = before }
            end()
            return nil
        }
    }

    /// What a finger does goes to whoever shows the bars, who may do something at each change: only where it changed them. A page that was asked and chose a note in their place keeps that.
    static func hand(_ chosen: () -> Range<Int>?, to take: (Range<Int>?) -> Void, _ act: (inout Range<Int>?) -> Felt?) -> Felt? {
        let old = chosen()
        var new = old
        let felt = act(&new)
        if new != old { take(new) }
        return felt
    }

    /// Also where the system took the finger from a handle. One that rests on something else meanwhile keeps that.
    mutating func end() { fixed = nil }
}

/// How a page goes on while a finger is near one of its edges: one for up and down, one for the sides of a page that is larger than its place on the screen.
struct EdgeScroll {
    /// When the finger came to the edge.
    private var arrived: Double?

    /// Where the page stands next, or nothing where it stays. `finger` and `start`: how far down, or to the right, the finger is, and where it came down; `area`: what is seen of the page; `offset`: where the page stands, `most`: how far it goes.
    mutating func step(_ finger: Double, from start: Double, in area: ClosedRange<Double>, _ offset: Double, most: ClosedRange<Double>, at now: Double) -> Double? {
        // A low page has a narrow edge: on the side 70 points are half a line.
        let edge = min(70, (area.upperBound - area.lowerBound) / 10)
        let speed = finger < area.lowerBound + edge ? (finger - area.lowerBound - edge) / edge : finger > area.upperBound - edge ? (finger - area.upperBound + edge) / edge : 0
        // One that came down there and goes along the edge chooses in its line: only on its way to the edge the page moves.
        guard speed != 0, (finger - start) * speed > 0, abs(finger - start) > 12 else {
            arrived = nil
            return nil
        }
        // Nor for a drag that only ends there.
        let since = arrived ?? now
        arrived = since
        guard now - since >= 0.3 else { return nil }
        let new = min(max(offset + 14 * max(-1, min(1, speed)), most.lowerBound), most.upperBound)
        return new == offset ? nil : new
    }
}
