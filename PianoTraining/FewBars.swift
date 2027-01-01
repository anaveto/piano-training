import SwiftUI

/// The bars of a page as they stand in its picture, found by the lines alone: they are chosen there before a note is read.
struct PictureBars: Equatable {
    /// A line of music, from the top of its upper staff to the bottom of its lower one, and its bars from left to right.
    struct Line: Equatable { var frame: CGRect, bars: [ClosedRange<CGFloat>], space: CGFloat }
    var lines: [Line] = []

    var count: Int { lines.reduce(0) { $0 + $1.bars.count } }
    private var places: [(line: Int, bar: Int)] { lines.indices.flatMap { line in lines[line].bars.indices.map { (line, $0) } } }

    /// A bar with the room above and below it that belongs to no other line: it is tapped anywhere in it, between the staves as well.
    func box(_ bar: Int) -> CGRect {
        let (line, place) = places[bar], own = lines[line], x = own.bars[place], frame = room(line)
        return CGRect(x: x.lowerBound, y: frame.minY, width: x.upperBound - x.lowerBound, height: frame.height)
    }

    /// The bar at a place. Beside a line its first or last one is meant, and above the first line that one.
    func bar(at place: CGPoint) -> Int? {
        guard let line = lines.indices.min(by: { far(lines[$0].frame, place.y) < far(lines[$1].frame, place.y) }), !lines[line].bars.isEmpty else { return nil }
        let own = lines[line].bars, at = own.lastIndex { $0.lowerBound <= place.x } ?? 0
        return lines[..<line].reduce(0) { $0 + $1.bars.count } + at
    }
    private func far(_ frame: CGRect, _ y: CGFloat) -> CGFloat { max(frame.minY - y, y - frame.maxY, 0) }

    /// Of the pages of one go, one below the other, the numbers of those on which no bars were found.
    func empty(of pages: [CGRect]) -> [Int] { pages.indices.filter { page in !lines.contains { pages[page].minY <= $0.frame.midY && $0.frame.midY < pages[page].maxY } }.map { $0 + 1 } }

    /// What belongs to a line: up to the middle between it and the next one, where slurs, fingers and words stand.
    private func room(_ line: Int) -> CGRect {
        let own = lines[line].frame, most = 7 * lines[line].space
        let above = line > 0 ? (own.minY - lines[line - 1].frame.maxY) / 2 : .infinity, below = line + 1 < lines.count ? (lines[line + 1].frame.minY - own.maxY) / 2 : .infinity
        let top = own.minY - min(most, max(0, above)), bottom = own.maxY + min(most, max(0, below))
        return CGRect(x: own.minX, y: top, width: own.width, height: bottom - top)
    }

    /// The lines on which these bars stand, whole: the reader needs their clefs and their key, and some paper around them.
    func cut(_ bars: Range<Int>, in size: CGSize) -> CGRect {
        let own = bars.map { places[$0].line }, first = own.first!, last = own.last!, margin = 3 * lines[first].space
        let box = (first...last).map(room).reduce(room(first)) { $0.union($1) }
        // The brace stands left of the staves.
        return box.insetBy(dx: -margin, dy: 0).intersection(CGRect(origin: .zero, size: size)).integral
    }

    /// The metre stands only where a piece or a movement begins, and that line is indented: its beginning goes to the reader above lines that come after it.
    func head(for bars: Range<Int>, in size: CGSize) -> CGRect? {
        let chosen = places[bars.lowerBound].line, first = (0...chosen).last { $0 + 1 < lines.count && lines[$0].frame.minX > lines[$0 + 1].frame.minX + 2.5 * lines[$0].space } ?? 0
        guard first < chosen else { return nil }
        // A bar or two: a staff that is too short, as with an upbeat, is not seen.
        let own = room(first), margin = 3 * lines[first].space, end = lines[first].bars.first { $0.upperBound > own.minX + 0.4 * own.width }?.upperBound ?? own.maxX
        return CGRect(x: own.minX - margin, y: own.minY, width: end - own.minX + 1.3 * margin, height: own.height).intersection(CGRect(origin: .zero, size: size)).integral
    }

    func scaled(by scale: CGFloat) -> PictureBars {
        PictureBars(lines: lines.map { line in
            Line(frame: CGRect(x: line.frame.minX * scale, y: line.frame.minY * scale, width: line.frame.width * scale, height: line.frame.height * scale), bars: line.bars.map { $0.lowerBound * scale...$0.upperBound * scale }, space: line.space * scale)
        })
    }

    init(lines: [Line] = []) { self.lines = lines }

    // MARK: By the drawing

    /// The bar lines of piano music go through both staves: nothing else on a page is as long and as upright, and they are there where a photo has lost the thin lines of the staves.
    init(_ picture: CGImage) {
        guard let ink = ScanInk(picture) else { return }
        lines = Self.lines(of: Self.posts(ink), ink, Self.light(picture))
    }

    /// Several pages in one go, one below the other: each is looked at by itself, for no two are photographed from the same distance.
    init(_ picture: CGImage, pages: [CGRect]) {
        self.init()
        if pages.count < 2 { self = PictureBars(picture) }
        for page in pages where pages.count > 1 {
            guard let own = picture.cropping(to: page.integral) else { continue }
            lines += PictureBars(own).lines.map { Line(frame: $0.frame.offsetBy(dx: 0, dy: page.integral.minY), bars: $0.bars, space: $0.space) }
        }
    }

    /// An upright line: where it stands at its middle, and from where to where it goes.
    private struct Post { var x: Double, lean: Double, top: Double, bottom: Double, left: Double, right: Double; var middle: Double { (top + bottom) / 2 } }

    private static func posts(_ ink: ScanInk) -> [Post] {
        let (width, height, u) = (ink.width, ink.height, ink.space), near = max(1, Int((0.07 * u).rounded())), least = Int(11 * u), gap = max(1, Int(0.35 * u))
        // A point more or less to the side does not break a line.
        var dark = [UInt8](repeating: 0, count: width * height)
        for run in ink.runs { for x in max(0, run.from - near)..<min(width, run.to + near) { dark[run.y * width + x] = 1 } }
        var found: [Post] = []
        dark.withUnsafeBufferPointer { dark in
            // Up to four degrees out of the upright.
            for step in -7...7 {
                let lean = Double(step) / 100, shift = (0..<height).map { Int((lean * (Double($0) - Double(height) / 2)).rounded()) }
                for x in 0..<width {
                    var (from, last, y) = (-1, -1, 0)
                    func end() { if from >= 0, last - from >= least { let middle = (from + last) / 2, at = Double(x + shift[middle]); found.append(Post(x: at, lean: lean, top: Double(from), bottom: Double(last), left: at, right: at)) } }
                    while y < height {
                        let at = x + shift[y]
                        if at >= 0, at < width, dark[y * width + at] == 1 {
                            if from < 0 { from = y }
                            last = y
                        } else if from >= 0, y - last > gap {
                            end()
                            from = -1
                        }
                        y += 1
                    }
                    end()
                }
            }
        }
        // The same line was met in several columns and at several leans: the longest is the one that follows it.
        var out: [Post] = []
        for post in found.sorted(by: { $0.bottom - $0.top > $1.bottom - $1.top }) {
            if let index = out.firstIndex(where: { own in own.left - 0.35 * u <= post.x && post.x <= own.right + 0.35 * u && min(own.bottom, post.bottom) - max(own.top, post.top) > 0.6 * (post.bottom - post.top) }) {
                (out[index].left, out[index].right) = (min(out[index].left, post.x), max(out[index].right, post.x))
            } else { out.append(post) }
        }
        // The shadow of an edge is wider than any bar line.
        return out.filter { $0.right - $0.left < 2.5 * u }
    }

    /// Bar lines of one line of music begin at one height and end at one height, as far as the page is level.
    private static func lines(of posts: [Post], _ ink: ScanInk, _ light: [UInt8]) -> [Line] {
        let u = ink.space
        var left = posts.sorted { $0.x < $1.x }, groups: [[Post]] = []
        while true {
            var best: [Post] = []
            for start in left.indices {
                var own = [left[start]]
                for post in left[(start + 1)...] {
                    let last = own[own.count - 1], far = 1.2 * u + 0.04 * (post.x - last.x)
                    if abs(post.top - last.top) < far, abs(post.bottom - last.bottom) < far { own.append(post) }
                }
                if own.count > best.count { best = own }
            }
            guard best.count > 1 else { break }
            groups.append(best)
            left.removeAll { post in best.contains { $0.x == post.x && $0.top == post.top } }
        }
        // What is much lower or higher than the others is none; of two in one place the one with more bar lines is it.
        let heights = groups.flatMap { group in group.map { $0.bottom - $0.top } }, usual = ScanInk.median(heights), wide = groups.map { $0[$0.count - 1].x - $0[0].x }.max() ?? 0
        var kept: [[Post]] = []
        for group in groups.sorted(by: { $0.count > $1.count }) where (0.6...1.7).contains(ScanInk.median(group.map { $0.bottom - $0.top }) / usual) && group[group.count - 1].x - group[0].x > 0.3 * wide {
            let middle = ScanInk.median(group.map(\.middle))
            if kept.allSatisfy({ abs(ScanInk.median($0.map(\.middle)) - middle) > 0.6 * usual }) { kept.append(group) }
        }
        kept.sort { ScanInk.median($0.map(\.middle)) < ScanInk.median($1.map(\.middle)) }
        kept = kept.map { $0 + faint(beside: $0, ink, light) }.map { $0.sorted { $0.x < $1.x } }
        return kept.indices.compactMap { index in
            let group = kept[index], top = group.map(\.top).min()!, bottom = group.map(\.bottom).max()!
            // A line begins where the others do, and ends where those beside it do: at the right a page may lean, or have the holes of a binding.
            let first = kept.map { $0[0].left }.min()!, end = [index - 1, index + 1].filter(kept.indices.contains).map { kept[$0][kept[$0].count - 1].right }.max()
            /// Whether notes stand there, on the upper staff: more than the lines of the staves, the brace or a name before the first line.
            func hasNotes(_ from: Double, _ to: Double) -> Bool {
                ink.spots.filter { $0.x > from && $0.x < to && $0.y > top && $0.y < top + 5 * u && Double($0.width) < 8 * u }.reduce(0) { $0 + $1.area } > Int(1.5 * u * u)
            }
            var ends: [ClosedRange<Double>] = []
            // A double line, or one with the dots of a repeat, is one end.
            for post in group { if let last = ends.last, post.left - last.upperBound < 2 * u { ends[ends.count - 1] = last.lowerBound...max(last.upperBound, post.right) } else { ends.append(post.left...post.right) } }
            // The line that begins the staves, or a bar line, may be out of the picture or too faint.
            if first < ends[0].lowerBound - 6 * u, hasNotes(first, ends[0].lowerBound - u) { ends.insert(first...first, at: 0) }
            if let end, end > ends[ends.count - 1].upperBound + 6 * u, hasNotes(ends[ends.count - 1].upperBound + u, end) { ends.append(end...end) }
            return line(ends, top, bottom, u)
        }
    }

    /// How light each point of the picture is.
    private static func light(_ picture: CGImage) -> [UInt8] {
        var out = [UInt8](repeating: 255, count: picture.width * picture.height)
        CGContext(data: &out, width: picture.width, height: picture.height, bitsPerComponent: 8, bytesPerRow: picture.width, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)?.draw(picture, in: CGRect(x: 0, y: 0, width: picture.width, height: picture.height))
        return out
    }

    /// Bar lines that are no more than a shadow, where the photo is out of focus: darker than the paper on both sides all the way down, and as long as the others of their line.
    private static func faint(beside group: [Post], _ ink: ScanInk, _ light: [UInt8]) -> [Post] {
        let u = ink.space, side = max(2, Int((0.8 * u).rounded())), near = max(1, Int((0.12 * u).rounded())), last = group[group.count - 1]
        let lean = ScanInk.median(group.map(\.lean)), slope = (last.top - group[0].top) / max(1, last.x - group[0].x)
        guard abs(slope) < 0.1 else { return [] }
        var out: [(x: Int, share: Double)] = []
        for x in max(side + near, Int(group[0].x - 60 * u))..<min(ink.width - side - near, Int(last.x + 60 * u)) {
            // The height of the line there: by the bar line next to it, along the slope of the page.
            let beside = group.min { abs($0.x - Double(x)) < abs($1.x - Double(x)) }!, down = slope * (Double(x) - beside.x)
            let from = Int(beside.top + down + 0.2 * u), to = Int(beside.bottom + down - 0.2 * u), middle = Double(from + to) / 2
            guard from >= 0, to < ink.height, from < to, !group.contains(where: { abs($0.x - Double(x)) < 1.5 * u }) else { continue }
            var (dark, all) = (0, 0)
            for y in stride(from: from, through: to, by: 2) {
                let at = x + Int((lean * (Double(y) - middle)).rounded()), row = y * ink.width
                guard at >= side + near, at < ink.width - side - near else { continue }
                all += 1
                let own = (-near...near).reduce(UInt8.max) { min($0, light[row + at + $1]) }, paper = min(light[row + at - side], light[row + at + side])
                if Double(own) < 0.95 * Double(paper) { dark += 1 }
            }
            if all > 0, Double(dark) > 0.8 * Double(all) { out.append((x, Double(dark) / Double(all))) }
        }
        var found: [Post] = []
        for own in out.sorted(by: { $0.share > $1.share }) where found.allSatisfy({ abs($0.x - Double(own.x)) > 1.5 * u }) {
            let x = Double(own.x), beside = group.min { abs($0.x - x) < abs($1.x - x) }!, down = slope * (x - beside.x)
            found.append(Post(x: x, lean: lean, top: beside.top + down, bottom: beside.bottom + down, left: x, right: x))
        }
        return found
    }

    private static func line(_ ends: [ClosedRange<Double>], _ top: Double, _ bottom: Double, _ u: Double) -> Line? {
        let bars = zip(ends, ends.dropFirst()).filter { $1.lowerBound - $0.upperBound > 2 * u }.map { CGFloat($0.upperBound)...CGFloat($1.lowerBound) }
        guard let first = bars.first, let last = bars.last else { return nil }
        return Line(frame: CGRect(x: first.lowerBound, y: top, width: last.upperBound - first.lowerBound, height: bottom - top), bars: bars, space: u)
    }

    // MARK: By what was read

    /// Where the drawing does not tell the bars, the notes do: a bar goes to the middle between its last note and the first one of the next.
    init(_ sheet: Sheet, in size: CGSize) {
        for row in sheet.rows(in: size) {
            guard let frame = row.frame else { continue }
            let boxes: [CGRect] = row.bars.compactMap { bar in
                let spots = sheet.bars[bar].spots
                return spots.isEmpty ? nil : spots.reduce(CGRect(origin: spots[0], size: .zero)) { $0.union(CGRect(origin: $1, size: .zero)) }
            }
            guard !boxes.isEmpty else { continue }
            let ends = zip(boxes, boxes.dropFirst()).map { ($0.maxX + $1.minX) / 2 }
            let bars = boxes.indices.map { place in (place == 0 ? frame.minX : ends[place - 1])...max(place == 0 ? frame.minX : ends[place - 1], place < ends.count ? ends[place] : frame.maxX) }
            lines.append(Line(frame: frame, bars: bars, space: frame.height / 16))
        }
    }

    // MARK: What was chosen

    /// Of a reading of the lines on which they stand: the bars most of whose notes are in the chosen ones. `corner`: where the reading's picture begins in this one;
    /// `head`: so much of its top is the first bar of the page.
    func read(_ chosen: Range<Int>, of sheet: Sheet, from corner: CGPoint, scale: CGFloat, below head: CGFloat = 0) -> Range<Int>? {
        var last = 0, own: [Int] = []
        for bar in sheet.bars.indices {
            let places = Dictionary(grouping: sheet.bars[bar].spots.filter { $0.y >= head }.compactMap { self.bar(at: CGPoint(x: corner.x + $0.x / scale, y: corner.y + ($0.y - head) / scale)) }) { $0 }
            // One that goes back in the picture was read twice.
            guard let place = places.max(by: { ($0.value.count, $1.key) < ($1.value.count, $0.key) })?.key, place >= last else { continue }
            last = place
            if chosen.contains(place) { own.append(bar) }
        }
        return own.first.map { $0..<own.last! + 1 }
    }
}

extension Sheet.Bar {
    /// Where its notes and rests are in the picture.
    fileprivate var spots: [CGPoint] { voices.flatMap { $0.events.compactMap(\.spot) }.filter { $0.y > 0 } }
}

extension Sheet {
    /// These bars alone, with what the app corrected in them.
    func few(_ range: Range<Int>, _ fixes: ScanFixes) -> (sheet: Sheet, fixes: ScanFixes) {
        var fixes = fixes
        // First what comes after them: so each bar that stays finds its place.
        var begun = self
        begun.bars.removeSubrange(range.upperBound...)
        let own = begun.excerpt(range)
        fixes.follow(from: self, to: begun)
        fixes.follow(from: begun, to: own)
        return (own, fixes)
    }
}

extension Work {
    /// Some bars of a piece as an exercise of their own: what happens to the piece changes nothing in it.
    @MainActor func exercise(_ range: Range<Int>) -> Work {
        let id = Pieces.newID()
        var own = sheet.excerpt(range)
        own.title = "\(sheet.name(range).prefix(1).uppercased() + sheet.name(range).dropFirst()) of \(title)"
        return Work(id: id, sheet: own, source: source, excerpts: [Excerpt(id: "\(id)/1", bars: 0..<own.bars.count)], isExercise: true)
    }
}

/// Where the bars of an exercise come from.
enum BarSource: Identifiable {
    case picture(UIImage), pieces, draft(Draft)
    var id: String { switch self { case .picture(let picture): "picture \(ObjectIdentifier(picture).hashValue)"; case .pieces: "pieces"; case .draft(let draft): draft.id } }
    /// "Photo of 28 December", and the next one of that day "Photo of 28 December, 2".
    @MainActor static func name(_ kind: String) -> String {
        alone("\(kind) \(Date.now.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "en_GB"))))")
    }
    /// Two exercises from one page have two names.
    @MainActor static func alone(_ name: String) -> String {
        let names = Set(Pieces.shared.exercises.map(\.title))
        return names.contains(name) ? (2...).lazy.map { "\(name), \($0)" }.first { !names.contains($0) }! : name
    }
    /// Notes that are written by hand, or played.
    @MainActor static var hand: BarSource {
        var sheet = Sheet()
        sheet.title = name("Written on")
        sheet.bars = [Sheet.Bar(clefs: [.treble, .bass], time: Sheet.Time(), sharps: 0)]
        return .draft(Draft(Work(id: Pieces.newID(), sheet: sheet, source: .hand, isExercise: true), isNew: true))
    }
}
