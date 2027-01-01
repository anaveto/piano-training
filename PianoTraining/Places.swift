import SwiftUI

/// Where views that come and go stand, by name. When a page is arranged in another way, as with the picture beside the notes, the new view of a name comes before the
/// old one goes: the old one takes only its own place with it.
struct Places<ID: Hashable> {
    private(set) var frames: [ID: CGRect] = [:]
    private var owners: [ID: UUID] = [:]

    mutating func stands(_ id: ID, _ frame: CGRect?, _ owner: UUID) {
        guard frame != nil || owners[id] == owner else { return }
        frames[id] = frame
        owners[id] = frame == nil ? nil : owner
    }
    /// Where it will be, until it tells that itself.
    mutating func expect(_ id: ID, _ frame: CGRect) { frames[id] = frame }

    /// The view at a point of the page, else the nearest one, taken hold of there: that part of it is to be at this place on the screen.
    func hold(_ point: CGPoint, at place: CGPoint) -> HeldPart<ID>? {
        func far(_ frame: CGRect) -> Double { hypot(max(frame.minX - point.x, point.x - frame.maxX, 0), max(frame.minY - point.y, point.y - frame.maxY, 0)) }
        guard let (id, frame) = frames.filter({ $0.value.width > 0 && $0.value.height > 0 }).min(by: { far($0.value) < far($1.value) }) else { return nil }
        return HeldPart(id: id, part: CGPoint(x: (point.x - frame.minX) / frame.width, y: (point.y - frame.minY) / frame.height), place: place)
    }
}

/// A part of a line or picture that stays at one place on the screen while the page gets larger or is turned.
struct HeldPart<ID: Hashable> {
    let id: ID
    /// Of the width and the height, from the upper left corner.
    let part: CGPoint
    var place: CGPoint

    /// So far the page is scrolled for that, when the line stands there.
    func offset(_ frame: CGRect) -> CGPoint { CGPoint(x: frame.minX + part.x * frame.width - place.x, y: frame.minY + part.y * frame.height - place.y) }
}

/// A page behind its place on the screen: what of it is there, how large it is, and what lies over its edges, as the bar at the top.
struct ScrolledPage {
    let bounds: CGRect, content: CGSize, over: EdgeInsets

    private var free: CGRect {
        CGRect(x: bounds.minX + over.leading, y: bounds.minY + over.top, width: bounds.width - over.leading - over.trailing, height: bounds.height - over.top - over.bottom)
    }
    /// The middle of what is seen, from the corner of the page's place on the screen.
    var middle: CGPoint { CGPoint(x: free.midX - bounds.minX, y: free.midY - bounds.minY) }

    /// The nearest offset that the page reaches: it does not go past its beginning and its end.
    func reached(_ wish: CGPoint) -> CGPoint {
        CGPoint(x: max(-over.leading, min(wish.x, content.width + over.trailing - bounds.width)), y: max(-over.top, min(wish.y, content.height + over.bottom - bounds.height)))
    }

    /// The offset at which a place of the page is seen, with room around it where there is some: only as far away as that needs, and none when it is seen already.
    /// Of what is longer than the screen its beginning.
    func showing(_ frame: CGRect, room: Double) -> CGPoint? {
        guard !free.contains(frame) else { return nil }
        func along(_ from: CGFloat, _ to: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
            let room = min(room, max(0, (high - low - to + from) / 2))
            return from < low || to - from > high - low ? from - room : to > high ? to + room - (high - low) : low
        }
        return reached(CGPoint(x: along(frame.minX, frame.maxX, free.minX, free.maxX) - over.leading, y: along(frame.minY, frame.maxY, free.minY, free.maxY) - over.top))
    }

    /// How many times larger than its place on the screen a page gets at most: the head of a note is then as high as a button has to be for a finger.
    /// `heads`: so many of them, one above the other, are as high as the page is wide.
    static func most(_ width: Double, _ heads: Double) -> Double { max(1, heads * head / max(1, width)) }
    static let head = 44.0
}
