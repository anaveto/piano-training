import CoreGraphics
import Foundation

/// The lines of a picture that was read, each with its bars.
struct ScanRow: Equatable {
    var bars: Range<Int>
    /// Where the line is in the picture; nothing for bars that no picture shows.
    var frame: CGRect?
}

extension Sheet {
    /// A line of the picture ends where the next bar stands farther left. What lies between two lines is shared by them.
    func rows(in size: CGSize) -> [ScanRow] {
        guard !bars.isEmpty else { return [] }
        let boxes: [CGRect?] = bars.map { bar in
            let spots = bar.voices.flatMap { $0.events.compactMap(\.spot) }.filter { $0.y > 0 }
            guard let first = spots.first else { return nil }
            return spots.reduce(CGRect(origin: first, size: .zero)) { $0.union(CGRect(origin: $1, size: .zero)) }
        }
        var out: [(first: Int, box: CGRect)] = []
        for (bar, box) in boxes.enumerated() {
            guard let box else { continue }
            // Two bars side by side are at the same height, those of two lines are not.
            if let last = out.last, let before = boxes[last.first..<bar].compactMap({ $0 }).last, box.minX > before.midX, box.minY < last.box.maxY + max(last.box.height, 0.03 * size.height) { out[out.count - 1].box = last.box.union(box) } else { out.append((bar, box)) }
        }
        guard !out.isEmpty else { return [ScanRow(bars: 0..<bars.count)] }
        let heights = out.map(\.box.height).sorted(), usual = heights[heights.count / 2]
        // From the brace of the longest line to the last bar line, without the margin of the page.
        let left = max(0, out.map(\.box.minX).min()! - 0.11 * size.width), right = min(size.width, out.map(\.box.maxX).max()! + 0.05 * size.width)
        return out.indices.map { index in
            let box = out[index].box, first = index == 0 ? 0 : out[index].first, end = index + 1 < out.count ? out[index + 1].first : bars.count
            // A line with the notes of one hand alone has the other one's staff, too.
            let most = 0.5 * usual + max(0, usual - box.height) + 0.01 * size.height
            let above = index > 0 ? max(0, (box.minY - out[index - 1].box.maxY) / 2) : .infinity, below = index + 1 < out.count ? max(0, (out[index + 1].box.minY - box.maxY) / 2) : .infinity
            let top = max(0, box.minY - min(most, max(above, 0.15 * usual))), bottom = min(size.height, box.maxY + min(most, max(below, 0.15 * usual)))
            return ScanRow(bars: first..<end, frame: CGRect(x: left, y: top, width: right - left, height: max(1, bottom - top)))
        }
    }

    /// What was seen nearest to a place in the picture, no farther than that.
    func spot(near place: CGPoint, within far: CGFloat, in range: Range<Int>) -> Spot? {
        var best: (spot: Spot, far: CGFloat)?
        for bar in range.clamped(to: 0..<bars.count) {
            for (v, voice) in bars[bar].voices.enumerated() {
                for (e, event) in voice.events.enumerated() {
                    guard let own = event.spot else { continue }
                    // Of a chord the lowest note was seen, or any other one.
                    let away = hypot(own.x - place.x, (own.y - place.y) * 0.6)
                    if away < best?.far ?? far { best = (Spot(bar: bar, voice: v, event: e, pitch: nil), away) }
                }
            }
        }
        return best?.spot
    }
}
