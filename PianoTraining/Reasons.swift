import SwiftUI

/// Beside each yellow and red note, in a word or two, what was wrong with it: above the staff for the right hand, below it for the left one, and
/// clear of all that is written there. Notes one after the other with the same reason share it, with a line from the first to the last.
struct ReasonsView: View {
    let row: SightReader.Row
    /// Of the page, in the units of the engraving.
    let width: Double
    let settings: Settings
    /// So far above and below the line of music the words may stand.
    private static let room = 26.0

    var body: some View {
        Canvas { context, size in
            context.translateBy(x: 0, y: Self.room)
            let scale = size.width / (Drawing.margin + width), size = CGSize(width: size.width, height: size.height - 2 * Self.room)
            let font = Font.system(size: max(11, 1.4 * Drawing.space * scale), weight: .semibold).width(.condensed)
            func text(_ words: String, _ mark: Mark) -> GraphicsContext.ResolvedText { context.resolve(Text(words).font(font).foregroundStyle(settings.color(mark).mix(with: .black, by: 0.45))) }
            let entries = row.reasons(scale)
            let places = Self.places(entries, sizes: entries.map { text($0.words, $0.mark).measure(in: size) }, among: row.obstacles(scale), staves: row.line.staves.map { Double($0) * scale },
                                     staff: 4 * Drawing.space * scale, in: CGRect(origin: .zero, size: size).insetBy(dx: 0, dy: -Self.room))
            for (entry, place) in zip(entries, places) {
                context.draw(text(entry.words, entry.mark), in: place)
                guard entry.last > place.maxX + 4 else { continue }
                var line = Path()
                line.move(to: CGPoint(x: place.maxX + 3, y: place.midY))
                line.addLine(to: CGPoint(x: entry.last, y: place.midY))
                context.stroke(line, with: .color(settings.color(entry.mark).mix(with: .black, by: 0.2)), lineWidth: 1.5)
            }
        }
        .padding(.vertical, -Self.room)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Where each stands. `obstacles`: what is drawn; `staves`: the upper line of each, `staff` high.
    static func places(_ entries: [SightReader.Row.Entry], sizes: [CGSize], among obstacles: [CGRect], staves: [Double], staff: Double, in page: CGRect) -> [CGRect] {
        var taken: [CGRect] = []
        for (entry, size) in zip(entries, sizes) {
            let isRun = entry.last > entry.first, left = isRun ? entry.first : entry.first - size.width / 2
            let x = Double(min(max(left, page.minX + 1), page.maxX - size.width - 1)), reach = max(x + Double(size.width), entry.last)
            let own = min(entry.staff, staves.count - 1), top = staves[own], other = staves.count > 1 ? staves[1 - own] : nil
            // What belongs to the other staff begins halfway between the two.
            let border: Double? = other.map { ($0 + top + staff) / 2 }
            func isNear(_ box: CGRect) -> Bool {
                guard box.maxX > x - 2, box.minX < reach + 2 else { return false }
                guard let border else { return true }
                return (box.midY < border) == (top < border)
            }
            let near = obstacles.filter(isNear), highest = near.map { Double($0.minY) }.min() ?? top, lowest = near.map { Double($0.maxY) }.max() ?? 0
            func place(_ isUp: Bool) -> CGRect? {
                var y: Double = isUp ? min(top, highest) - size.height - 1 : max(top + staff, lowest) + 1
                for _ in 0..<5 {
                    let place = CGRect(x: x, y: y, width: size.width, height: size.height), whole = CGRect(x: x - 2, y: y, width: reach - x + 4, height: Double(size.height))
                    guard let hit = taken.first(where: { $0.intersects(whole) }) else {
                        var isFree = true
                        // Between the staves it touches nothing of the other one.
                        if let other, isUp != (own == 0) { isFree = !obstacles.contains { $0.intersects(whole) } && (whole.maxY < other - 1 || whole.minY > other + staff) }
                        return isFree && place.minY >= page.minY && place.maxY <= page.maxY ? place : nil
                    }
                    y = isUp ? hit.minY - size.height - 1 : hit.maxY + 1
                }
                return nil
            }
            let isUp = own == 0
            let place = place(isUp) ?? place(!isUp) ?? CGRect(x: x, y: isUp ? page.minY : page.maxY - size.height, width: size.width, height: size.height)
            taken.append(place)
            // The line of a run is thin, but no word crosses it.
            if entry.last > place.maxX { taken[taken.count - 1].size.width = entry.last - place.minX }
        }
        return zip(taken, sizes).map { CGRect(origin: $0.origin, size: $1) }
    }
}

extension SightReader.Row {
    /// Words from the middle of the first head to the last one that they are for, in points.
    struct Entry { var words: String, mark: Mark, staff: Int, first: Double, last: Double }

    /// What is wrong in this line as far as it is shown, from left to right.
    @MainActor func reasons(_ scale: Double) -> [Entry] {
        let notes = passage.piece.notes, head = 0.6 * Drawing.space
        let own = passage.reasons.filter { reason in
            reason.tick >= Double(line.start) && reason.tick < Double(line.end) && (reason.note.map { passage.shown($0) != nil } ?? passage.isScored(at: reason.tick))
        }
        return Set(own.map(\.staff)).sorted().flatMap { staff -> [Entry] in
            let order = Set(notes.filter { $0.staff == staff && $0.key > 0 && $0.end > $0.start && $0.touch != .grace }.map(\.start)).sorted()
            var all: [(entry: Entry, place: Int?)] = []
            // Of a chord each reason once; what a wrong key says stands where it was struck.
            for (tick, reasons) in Dictionary(grouping: own.filter { $0.staff == staff && $0.note != nil }, by: \.tick) {
                let words = reasons.flatMap(\.words).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
                guard !words.isEmpty, let x = reasons.compactMap({ drawing.heads[$0.note!]?.x }).min() ?? Optional(line.x(tick) + head) else { continue }
                all.append((Entry(words: words.joined(separator: ", "), mark: reasons.contains { $0.mark == .wrong } ? .wrong : .off, staff: staff, first: (Drawing.margin + x) * scale, last: 0), order.firstIndex(of: Int(tick))))
            }
            for extra in own where extra.staff == staff && extra.note == nil {
                all.append((Entry(words: extra.words[0], mark: .wrong, staff: staff, first: (Drawing.margin + line.x(extra.tick) + head) * scale, last: 0), nil))
            }
            var out: [Entry] = [], last: Int?
            for (entry, place) in all.sorted(by: { $0.entry.first < $1.entry.first }) {
                // Between two notes off the beat lies one on it.
                if let place, let last, place > last, place <= last + (entry.words == Passage.notSwung ? 2 : 1), out.last!.words == entry.words, out.last!.mark == entry.mark {
                    if out.last!.last == 0 { out[out.count - 1].first -= head * scale }
                    out[out.count - 1].last = entry.first + head * scale
                } else { out.append(entry) }
                last = place
            }
            return out
        }
    }

    /// What is drawn in this line, in points: the words keep clear of it.
    @MainActor func obstacles(_ scale: Double) -> [CGRect] {
        let extras = passage.extras.filter { $0.tick >= Double(line.start) && $0.tick < Double(line.end) }.flatMap { drawing.paths(of: $0, in: self).map(\.boundingRect) }
        return (drawing.boxes + extras).filter { !$0.isNull }.map { CGRect(x: (Drawing.margin + $0.minX) * scale, y: $0.minY * scale, width: $0.width * scale, height: $0.height * scale) }
    }
}
