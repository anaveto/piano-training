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

    /// A clef that was read wrong moves the notes; one that was only read too late does not: whether the chosen notes stand in the picture where they stand in the
    /// reading (true), or where the new clef has their keys (false). The lines of the staff in the picture tell it; without them the other notes of the line do, as
    /// long as those were read right. Nothing where neither does.
    func keepsPlaces(_ choice: Pick, under sign: String, in size: CGSize, picture: CGImage? = nil) -> Bool? {
        let own = chosen(choice), all = Set(own.map(\.spot)), begins = begins, new = Clef(staff: 0, sign: sign, line: sign == "G" ? 2 : 4).low
        guard let first = own.first, let row = rows(in: size).first(where: { $0.bars.contains(first.spot.bar) }) else { return nil }
        /// Its place over the lowest line, its step, and where it is in the picture.
        func seen(_ note: Chosen, _ staff: Int) -> (place: Double, step: Int, spot: CGPoint)? {
            guard let event = event(note.spot), event.pitches.count == 1, let spot = event.spot, (event.pitches[0].isAcross ? 1 - bars[note.spot.bar].voices[note.spot.voice].staff : bars[note.spot.bar].voices[note.spot.voice].staff) == staff else { return nil }
            let tick = note.start - begins[note.spot.bar], clef = bars[note.spot.bar].clefs.last { $0.staff == staff && $0.tick <= tick } ?? clef(staff, at: note.spot.bar), step = event.pitches[0].step - 7 * up(note.spot.bar, staff, tick)
            return (Double(step - clef.low), step, spot)
        }
        func middle(_ all: [Double]) -> Double { all.sorted()[all.count / 2] }
        let frame = row.frame?.integral, ink = frame.flatMap { picture?.cropping(to: $0) }.flatMap(ScanInk.init)
        for staff in 0...1 {
            let mine = own.filter { row.bars.contains($0.spot.bar) }.compactMap { seen($0, staff) }
            guard !mine.isEmpty else { continue }
            if let ink, let frame, ink.staves.count == 2 {
                let line = ink.staves.sorted { $0.middle < $1.middle }[staff], places = mine.map { (line.top(at: $0.spot.x - frame.minX) + 4 * ink.space - ($0.spot.y - frame.minY)) / (ink.space / 2) }
                return middle(zip(mine, places).map { abs($0.place - $1) }) <= middle(zip(mine, places).map { abs(Double($0.step - new) - $1) })
            }
            let others = chosen(Pick(bars: row.bars)).filter { !all.contains($0.spot) }.compactMap { seen($0, staff) }
            guard others.count > 2 else { continue }
            let place = others.reduce(0) { $0 + $1.place } / Double(others.count), y = others.reduce(0) { $0 + $1.spot.y } / Double(others.count)
            let wide = others.reduce(0) { $0 + ($1.place - place) * ($1.place - place) }, slope = others.reduce(0) { $0 + ($1.place - place) * ($1.spot.y - y) } / max(wide, 0.001)
            // Higher notes stand higher.
            guard wide > 3, slope < 0 else { continue }
            func off(_ at: Double, _ height: Double) -> Double { abs(height - y - slope * (at - place)) }
            return middle(mine.map { off($0.place, $0.spot.y) }) <= middle(mine.map { off(Double($0.step - new), $0.spot.y) })
        }
        return nil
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
