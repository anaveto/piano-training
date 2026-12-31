import CoreText
import Foundation
import Vision

/// What the reader of pictures leaves out stands in the ink all the same: slurs, hairpins, fingers, words and the stroke of a grace note.
struct ScanSigns {
    private let ink: ScanInk, picture: CGImage
    /// The page without its staff lines, at most this many points for a space, and how much smaller it is.
    private let page: ScanInk.Shape, soft: ScanInk.Shape, scale: Double
    /// The same with the lines.
    private let black: ScanInk.Shape
    /// How dark it is.
    private let shade: ScanInk.Shape
    /// The distance of the staff lines there.
    private let u: Double
    private let staves: [ScanInk.Staff]
    private(set) var sheet: Sheet
    /// The notes of one staff that begin together, from left to right on the page.
    private var columns: [Column] = []
    /// The fingers and hairpins that were found, as slurs go round them.
    private var figures: [(x: Double, y: Double, column: Int)] = [], pins: [Pin] = []
    /// Where words were read.
    private var boxes: [CGRect] = []
    private var said: [String] = []
    /// Small notes at which the picture does not show whether they have the stroke.
    private var unclear: [Sheet.Place] = []
    /// Where something stands that may be a finger: it is not written, only shown.
    private var doubts: [ScanRepair.Change] = []

    struct Column {
        let bar: Int, staff: Int, tick: Int, isGrace: Bool, line: Int
        var x: Double
        /// The heights of its highest and lowest head.
        let top: Double, bottom: Double
        let events: [(voice: Int, event: Int)], heads: [Double]
        var isSure = false
        /// How much lower than expected its head stands.
        var down = 0.0
    }

    /// `said`: what was found, for the log.
    static func added(to sheet: Sheet, ink: ScanInk, picture: CGImage, numbers: [CGRect] = []) -> (sheet: Sheet, said: [String], unclear: [Sheet.Place], doubts: [ScanRepair.Change]) {
        let staves = "\(ink.staves.count) staves, \(ink.staves.count { !$0.clefs.isEmpty }) with a clef, lines \(String(format: "%.1f", ink.space)) points apart\(ink.isPale ? ", pale" : "")"
        let start = clock()
        defer { trace("cpu signs \(String(format: "%.2f", Double(clock() - start) / Double(CLOCKS_PER_SEC)))") }
        guard var own = ScanSigns(sheet, ink, picture) else { return (sheet, [staves + ": no signs looked for"], [], []) }
        trace("cpu columns \(String(format: "%.2f", Double(clock() - start) / Double(CLOCKS_PER_SEC)))")
        // The number of a group is no finger.
        own.boxes = numbers.map { CGRect(x: $0.minX / own.scale, y: $0.minY / own.scale, width: $0.width / own.scale, height: $0.height / own.scale) }
        own.said.insert(staves + ", \(own.columns.count { $0.isSure }) of \(own.columns.count) heads found again", at: 0)
        var last = clock()
        func took(_ part: String) { let now = clock(); trace("cpu \(part) \(String(format: "%.2f", Double(now - last) / Double(CLOCKS_PER_SEC)))"); last = now }
        own.words()
        took("words")
        own.fingers()
        took("fingers")
        own.hairpins()
        took("hairpins")
        own.slurs()
        took("slurs")
        own.strokes()
        took("strokes")
        own.ornaments()
        took("ornaments")
        return (own.sheet, own.said, own.unclear, own.doubts)
    }

    private init?(_ sheet: Sheet, _ ink: ScanInk, _ picture: CGImage, isFirst: Bool = false) {
        var page = ink.signs, black = ScanInk.Shape(ink.width, ink.height), shade = ink.shade, scale = 1.0
        black.values = ink.fine.map(Float.init)
        while ink.space / scale > 14 { (page, black, shade, scale) = (page.halved, black.halved, shade.halved, scale * 2) }
        (self.sheet, self.ink, self.picture, self.page, self.black, self.shade, self.scale, u, staves) = (sheet, ink, picture, page, black, shade, scale, ink.space / scale, ink.staves)
        soft = page.soft(max(0.6, 0.06 * u))
        guard staves.count > 1 else { return nil }
        findColumns()
        if !isFirst, addMissing() {
            columns = []
            findColumns()
        }
        guard !columns.isEmpty else { return nil }
    }

    private func top(_ staff: Int, _ x: Double) -> Double { staves[staff].top(at: x * scale) / scale }
    private func gap(_ staff: Int) -> Double { staves[staff].gap / scale }
    private func index(_ column: Column) -> Int { column.line + column.staff }
    private func left(_ line: Int) -> Double { staves[line].left / scale }
    private func right(_ line: Int) -> Double { max(staves[line].right, staves[line + 1].right) / scale + 2 * u }

    // MARK: Where the notes stand

    private mutating func findColumns() {
        struct Note { let staff: Int, tick: Int, isGrace: Bool, order: Int, place: (voice: Int, event: Int), spot: CGPoint, heights: [Double] }
        var low = [Sheet.Clef.treble.low, Sheet.Clef.bass.low], last = 0
        for (number, bar) in sheet.bars.enumerated() {
            let whole = sheet.ticks(of: number), changes = bar.clefs.sorted { $0.tick < $1.tick }
            func lowest(_ staff: Int, _ tick: Int) -> Int { changes.last { $0.staff == staff && $0.tick <= tick }?.low ?? low[staff] }
            var notes: [Note] = []
            for (v, voice) in bar.voices.enumerated() {
                let starts = Sheet.starts(voice.events, bar: whole)
                var order = 0
                for (e, event) in voice.events.enumerated() {
                    order = event.isGrace ? order + 1 : 0
                    guard !event.pitches.isEmpty, let spot = event.spot else { continue }
                    let up = bar.octaves?.first { $0.staff == voice.staff && $0.from <= starts[e] && starts[e] < $0.to ?? whole }?.up ?? 0
                    // In half spaces above the lowest line of its own staff.
                    notes.append(Note(staff: voice.staff, tick: starts[e], isGrace: event.isGrace, order: order, place: (v, e), spot: CGPoint(x: spot.x / scale, y: spot.y / scale),
                                      heights: event.pitches.map { Double($0.step - 7 * up - lowest($0.isAcross ? 1 - voice.staff : voice.staff, starts[e])) }))
                }
            }
            for clef in changes { low[clef.staff] = clef.low }
            guard !notes.isEmpty else { continue }
            func y(_ note: Note, _ height: Double, _ line: Int) -> Double { top(line + note.staff, note.spot.x) + (4 - height / 2) * staves[line + note.staff].gap / scale }
            let lines = 0..<staves.count - 1
            func off(_ line: Int) -> Double { ScanInk.median(notes.map { note in note.heights.map { abs(y(note, $0, line) - note.spot.y) }.min()! }) }
            guard let line = lines.filter({ $0 >= last }).min(by: { off($0) < off($1) }), off(line) < 5 * u else {
                Self.trace("bar \(number + 1) stands at no staff that was seen")
                continue
            }
            last = line
            var groups: [[Note]] = []
            for note in notes { if let i = groups.firstIndex(where: { $0[0].staff == note.staff && $0[0].tick == note.tick && $0[0].isGrace == note.isGrace && $0[0].order == note.order }) { groups[i].append(note) } else { groups.append([note]) } }
            for group in groups {
                let heads = group.flatMap { note in note.heights.map { y(note, $0, line) } }, isFar = heads.map { abs($0 - group[0].spot.y) }.min()! > 7 * u
                let ys = isFar ? group.map(\.spot.y).map(Double.init) : heads
                columns.append(Column(bar: number, staff: group[0].staff, tick: group[0].tick, isGrace: group[0].isGrace, line: line, x: ScanInk.median(group.map { Double($0.spot.x) }), top: ys.min()!, bottom: ys.max()!, events: group.map(\.place), heads: ys))
            }
        }
        for line in Set(columns.map(\.line)) { for staff in 0...1 { settle(columns.indices.filter { columns[$0].line == line && columns[$0].staff == staff }) } }
        columns.sort { ($0.line, $0.x) < ($1.line, $1.x) }
        columns.forEach { Self.trace("column \($0.bar + 1) staff \($0.staff) tick \($0.tick) \($0.isGrace ? "small " : "")x \($0.x) y \($0.top) \($0.bottom) line \($0.line) sure \($0.isSure)") }
    }

    /// In a bar that did not add up a note may have been left out, and the one before it was made longer: it goes in where its head stands, halfway to the next one.
    private mutating func addMissing() -> Bool {
        var isNew = false
        for bar in sheet.bars.indices where sheet.bars[bar].isRepaired {
            for staff in 0...1 {
                let own = columns.filter { $0.bar == bar && $0.staff == staff && !$0.isGrace }.sorted { $0.tick < $1.tick }
                let steps = zip(own, own.dropFirst()).map { ($1.x - $0.x) / Double(max(1, $1.tick - $0.tick)) }
                for (a, b) in zip(own, own.dropFirst()).reversed() where a.isSure && b.isSure && a.events.count == 1 {
                    let first = a.events[0], old = sheet.bars[bar].voices[first.voice].events[first.event], half = Sheet.Length(type: old.length.type * 2), ticks = b.tick - a.tick
                    // Its time is long for the room that it has: the others of the bar stand as close as this one and the note between.
                    guard old.length.type > 0, old.length.dots == 0, !old.length.isTuplet, Int(old.length.ticks) == ticks, ticks >= 240, b.x - a.x > 1.5 * ScanInk.median(steps) * Double(ticks) / 2, b.x - a.x > 3.2 * u,
                          own.contains(where: { $0.tick != a.tick && sheet.bars[bar].voices[$0.events[0].voice].events[$0.events[0].event].length.ticks <= Double(ticks / 2) }) else { continue }
                    let line = a.line + staff, middle = (a.x + b.x) / 2, clef = sheet.bars[...bar].flatMap(\.clefs).last { $0.staff == staff } ?? (staff == 0 ? .treble : .bass)
                    var best = (like: 0.0, x: 0.0, height: 0)
                    for height in -4...12 {
                        let y = top(line, middle) + (4 - Double(height) / 2) * gap(line) + (a.down + b.down) / 2
                        if let found = places(middle, [y], isGrace: false, reach: 0.9, isBlack: true).max(by: { $0.like < $1.like }), found.like > best.like { best = (found.like, found.x, height) }
                    }
                    Self.trace("missing? bar \(bar + 1) staff \(staff) after \(a.tick): \(best)")
                    guard best.like > 0.7, let spot = old.spot else { continue }
                    let step = clef.low + best.height, before = sheet.bars[bar].voices[first.voice].events[...first.event].flatMap(\.pitches).last { $0.step == step }
                    var note = Sheet.Event(pitches: [Sheet.Pitch(step: step, alter: before?.alter ?? Self.sign(of: step, sheet.sharps(at: bar)))], length: half)
                    note.spot = CGPoint(x: best.x * scale, y: Double(spot.y) + (top(line, middle) + (4 - Double(best.height) / 2) * gap(line) - a.bottom) * scale)
                    sheet.bars[bar].voices[first.voice].events[first.event].length = half
                    sheet.bars[bar].voices[first.voice].events.insert(note, at: first.event + 1)
                    sheet.bars[bar].repair = "\(note.name) was read from the picture by itself"
                    isNew = true
                    said.append("bar \(bar + 1): \(note.name) was left out and is put in")
                }
            }
        }
        return isNew
    }

    /// What the key makes of a step.
    private static func sign(of step: Int, _ sharps: Int) -> Int {
        let letter = [3, 0, 4, 1, 5, 2, 6].firstIndex(of: ((step % 7) + 7) % 7)!
        return sharps > letter ? 1 : -sharps > 6 - letter ? -1 : 0
    }

    private lazy var heads = [1, 0.66].map { size in [UInt16(0xE0A4), 0xE0A3, 0xE0A2].compactMap { ScanInk.sign($0, space: u * size, edge: max(1, Int(0.25 * u * size)))?.soft(max(0.6, 0.08 * u)) } }

    /// Where heads of these heights may stand, near the place that the reader gives: it may be several spaces off.
    private mutating func places(_ x: Double, _ ys: [Double], isGrace: Bool, reach: Double, isBlack: Bool = false) -> [(like: Double, x: Double, down: Double)] {
        let from = Int(x - reach * u), to = Int(x + reach * u), down = Int(0.35 * u)
        var row = [(like: Double, x: Double, down: Double)]()
        for at in from...max(from, to) {
            var best = (like: 0.0, x: Double(at), down: 0.0)
            for shape in heads[isGrace ? 1 : 0].prefix(isBlack ? 1 : 3) { for y in ys { for off in -down...down {
                let like = soft.likeness(of: shape, at - shape.width / 2, Int(y.rounded()) + off - shape.height / 2) - (isBlack ? 0.3 * Double(abs(off)) / u : 0)
                if like > best.like { best = (like, Double(at), Double(off)) }
            } } }
            row.append(best)
        }
        // Only the best within half a space.
        let half = max(1, Int(0.5 * u))
        return row.indices.filter { i in row[i].like > 0.5 && !row[max(0, i - half)...min(row.count - 1, i + half)].enumerated().contains { $0.element.like > row[i].like || $0.element.like == row[i].like && max(0, i - half) + $0.offset < i } }.map { row[$0] }
    }

    /// The heads of one staff in one line, from left to right: each at a place that looks like it, in the order of their time.
    private mutating func settle(_ own: [Int]) {
        let own = own.sorted { (columns[$0].bar, columns[$0].tick, columns[$0].isGrace ? 0 : 1, columns[$0].x) < (columns[$1].bar, columns[$1].tick, columns[$1].isGrace ? 0 : 1, columns[$1].x) }
        struct Way { var value: Double, before: Int, x: Double, down: Double, isSure: Bool }
        var ways: [[Way]] = []
        for i in own {
            let c = columns[i], all = places(c.x, c.heads, isGrace: c.isGrace, reach: c.isGrace ? 2.2 : 6).map { Way(value: $0.like - 0.05 * abs($0.x - c.x) / u, before: -1, x: $0.x, down: $0.down, isSure: true) } + [Way(value: 0.4, before: -1, x: c.x, down: 0, isSure: false)]
            guard let last = ways.last else { ways.append(all); continue }
            ways.append(all.map { way in
                let best = last.indices.max { a, b in last[a].value - (last[a].x + 0.7 * u > way.x ? 2 : 0) < last[b].value - (last[b].x + 0.7 * u > way.x ? 2 : 0) }!
                var way = way
                way.value += last[best].value - (last[best].x + 0.7 * u > way.x ? 2 : 0)
                way.before = best
                return way
            })
        }
        guard var at = ways.last?.indices.max(by: { ways[ways.count - 1][$0].value < ways[ways.count - 1][$1].value }) else { return }
        for k in ways.indices.reversed() {
            let way = ways[k][at]
            (columns[own[k]].x, columns[own[k]].down, columns[own[k]].isSure) = (way.x, way.down, way.isSure)
            at = way.before
        }
    }

    /// Where a line begins: one of its staves may have been followed from later on only.
    private func start(_ line: Int) -> Double { min(staves[line].left, staves[line + 1].left) / scale - 2 * u }

    /// The bar and the time at this place of a line.
    private func time(_ line: Int, _ x: Double, isEnd: Bool = false) -> (bar: Int, tick: Int)? {
        let own = columns.filter { $0.line == line && !$0.isGrace }
        guard let last = own.map(\.bar).max(), let first = own.map(\.bar).min() else { return nil }
        let bar = (first...last).last { bar in own.filter { $0.bar == bar }.map(\.x).min().map { $0 - 1.5 * u <= x } ?? false } ?? first
        let inside = own.filter { $0.bar == bar }, whole = sheet.ticks(of: bar)
        if isEnd, let end = inside.map(\.x).max(), let next = own.filter({ $0.bar == bar + 1 }).map(\.x).min(), x > max(end + u, (end + next) / 2) { return (bar, whole) }
        if isEnd, bar == last, let end = inside.map(\.x).max(), x > end + 2 * u { return (bar, whole) }
        guard let near = inside.min(by: { abs($0.x - x) < abs($1.x - x) }) else { return nil }
        // Between two notes far apart the time runs evenly.
        if abs(near.x - x) > 1.5 * u, let next = inside.filter({ ($0.x - x) * (near.x - x) < 0 }).min(by: { abs($0.x - x) < abs($1.x - x) }), next.tick != near.tick {
            return (bar, Int(((Double(near.tick) + (x - near.x) / (next.x - near.x) * Double(next.tick - near.tick)) / 240).rounded()) * 240)
        }
        return (bar, near.tick)
    }

    // MARK: Thin strokes

    private struct Stroke {
        var points: [(x: Double, y: Double)]
        var from: (x: Double, y: Double) { points[0] }
        var to: (x: Double, y: Double) { points[points.count - 1] }
        var length: Double { to.x - from.x }
        func y(at x: Double) -> Double {
            let i = points.partitioned { $0.x < x }
            if i == 0 { return from.y }
            if i == points.count { return to.y }
            let (a, b) = (points[i - 1], points[i])
            return a.y + (b.y - a.y) * (x - a.x) / max(0.001, b.x - a.x)
        }
        func slope(atEnd: Bool, _ reach: Int) -> Double {
            let own = atEnd ? points.suffix(reach) : points.prefix(reach)
            return (own.last!.y - own.first!.y) / max(1, own.last!.x - own.first!.x)
        }
        /// How far it leaves the line between its ends, up positive, and whether it stays on that side.
        var bulge: (high: Double, isEven: Bool) {
            let off = points.map { from.y + (to.y - from.y) * ($0.x - from.x) / max(1, length) - $0.y }, high = off.max { abs($0) < abs($1) }!
            return (high, Double(off.count { $0 * (high < 0 ? -1 : 1) > -0.6 }) > 0.9 * Double(off.count))
        }
    }

    /// Thin ink that goes on from column to column. `isOutside`: only what stands outside the staves.
    private func chains(isOutside: Bool) -> [Stroke] {
        struct Chain { var points: [(x: Double, y: Double)], from: Int, to: Int, slope: Double }
        let (w, h) = (page.width, page.height), most = max(3, Int(((ink.isPale ? 0.55 : 0.38) * u).rounded())), all = black.values.map { $0 >= 0.4 }
        var ink = all
        for staff in staves where isOutside {
            for x in max(0, min(w, Int(staff.left / scale - 3 * u)))..<max(0, min(w, Int(staff.right / scale + 3 * u))) {
                let y = staff.top(at: Double(x) * scale) / scale
                for y in max(0, min(h, Int(y - 0.15 * u)))..<max(0, min(h, Int(y + 4 * staff.gap / scale + 0.15 * u) + 1)) { ink[y * w + x] = false }
            }
        }
        var live: [Chain] = [], done: [Chain] = []
        for x in 0..<w {
            var runs: [(from: Int, to: Int)] = [], y = 0
            while y < h {
                if ink[y * w + x] { let from = y; while y < h, ink[y * w + x] { y += 1 }; if y - from <= most {
                    // What the staff cuts off is as thick as it is with it: the rim of a beam is no line.
                    var (over, under) = (from, y)
                    while over > 0, all[(over - 1) * w + x], under - over <= most + 2 { over -= 1 }
                    while under < h, all[under * w + x], under - over <= most + 2 { under += 1 }
                    if under - over <= most + (over < from || under > y ? 2 : 0) { runs.append((from, y)) }
                } } else { y += 1 }
            }
            var isUsed = [Bool](repeating: false, count: runs.count), next: [Chain] = []
            for var chain in live {
                var best: (off: Double, run: Int)?
                for (i, run) in runs.enumerated() where !isUsed[i] && run.from <= chain.to + 1 && run.to >= chain.from - 1 {
                    let off = abs(Double(run.from + run.to) / 2 - Double(chain.from + chain.to) / 2 - chain.slope)
                    if off < best?.off ?? max(1.6, 0.16 * u) { best = (off, i) }
                }
                guard let best else { done.append(chain); continue }
                isUsed[best.run] = true
                (chain.from, chain.to) = runs[best.run]
                chain.points.append((Double(x), Double(chain.from + chain.to) / 2))
                let tail = chain.points.suffix(8)
                chain.slope = (tail.last!.y - tail.first!.y) / max(1, tail.last!.x - tail.first!.x)
                next.append(chain)
            }
            for (i, run) in runs.enumerated() where !isUsed[i] { next.append(Chain(points: [(Double(x), Double(run.from + run.to) / 2)], from: run.from, to: run.to, slope: 0)) }
            live = next
        }
        return (done + live).filter { Double($0.points.count) >= max(4, 0.35 * u) }.map { Stroke(points: $0.points) }
    }

    /// Across a stem, a bar line or a worn place. What is straight stays straight.
    private func joined(_ all: [Stroke], gap: Double, isStraight: Bool) -> [Stroke] {
        var out = all.sorted { $0.from.x < $1.from.x }, reach = max(3, Int(u)), hasChanged = true
        if isStraight { reach = max(3, Int(2.5 * u)) }
        while hasChanged {
            hasChanged = false
            var i = 0
            while i < out.count {
                var best: (cost: Double, at: Int)?
                for j in out.indices where j != i {
                    let wide = out[j].from.x - out[i].to.x
                    if wide > gap * u { if out[j].from.x > out[i].to.x + gap * u { break } }
                    guard wide > 0, wide <= gap * u else { continue }
                    let a = out[i].slope(atEnd: true, reach), b = out[j].slope(atEnd: false, reach), off = abs(out[j].from.y - out[i].to.y - (a + b) / 2 * wide)
                    guard off <= 0.14 * u + 0.08 * wide, abs(a - b) <= (isStraight ? 0.05 : 0.35) else { continue }
                    if off + wide / 10 < best?.cost ?? .infinity { best = (off + wide / 10, j) }
                }
                if let best {
                    out[i].points += out[best.at].points
                    out.remove(at: best.at)
                    if best.at < i { i -= 1 }
                    hasChanged = true
                } else { i += 1 }
            }
        }
        return out
    }

    /// With its ends that lie among the lines of a staff, which `chains` leaves out.
    private func whole(_ stroke: Stroke, isUp: Bool) -> Stroke {
        var out = stroke
        let most = max(3, Int((0.45 * u).rounded()))
        for way in [1, -1] {
            var own: [(x: Double, y: Double)] = way > 0 ? out.points : out.points.reversed(), x = Int(own.last!.x), missed = 0
            let first = own.count
            while missed < Int(0.7 * u) {
                x += way
                let tail = own.suffix(max(4, Int(0.8 * u))), slope = (tail.last!.y - tail.first!.y) / max(1, abs(tail.last!.x - tail.first!.x)), y = own.last!.y + slope * abs(Double(x) - own.last!.x)
                guard (0..<page.width).contains(x) else { break }
                func isInk(_ y: Int) -> Bool { (0..<page.height).contains(y) && page.values[y * page.width + x] >= 0.4 }
                guard let near = (Int(y - 0.25 * u)...Int(y + 0.25 * u) + 1).filter(isInk).min(by: { abs(Double($0) - y) < abs(Double($1) - y) }) else { missed += 1; continue }
                var (from, to) = (near, near + 1)
                while isInk(from - 1), to - from <= most { from -= 1 }
                while isInk(to), to - from <= most { to += 1 }
                guard to - from <= most else { missed += 1; continue }
                // Outwards it only goes on to bend towards the notes: what turns back is the next slur.
                let next = Double(from + to) / 2, back = own.suffix(max(3, Int(0.5 * u))).first!.y
                if (next - back) * (isUp ? 1 : -1) < -0.5 { break }
                own.append((Double(x), next))
                missed = 0
            }
            guard own.count > first + 2 else { continue }
            out.points = way > 0 ? own : own.reversed()
        }
        return out
    }

    // MARK: Hairpins

    private struct Pin { var from: Double, to: Double, y: Double, open: Double, close: Double }

    /// Two lines that meet at one end.
    private mutating func hairpins() {
        let strokes = joined(chains(isOutside: true), gap: 2.5, isStraight: true).filter { stroke in stroke.length >= 1.2 * u && abs(stroke.to.y - stroke.from.y) < 0.35 * stroke.length && abs(stroke.bulge.high) < 0.2 * u + 0.006 * stroke.length && !boxes.contains { $0.minX < stroke.from.x + 0.3 * stroke.length && stroke.to.x - 0.3 * stroke.length < $0.maxX && $0.minY < stroke.from.y && stroke.from.y < $0.maxY } }
        for (i, a) in strokes.enumerated() {
            for (j, b) in strokes.enumerated() where i != j {
                let from = max(a.from.x, b.from.x), to = min(a.to.x, b.to.x)
                guard to - from >= 1.2 * u, to - from >= 0.5 * min(a.length, b.length) else { continue }
                let steps = 12, gaps = (0...steps).map { k -> Double in let x = from + (to - from) * Double(k) / Double(steps); return b.y(at: x) - a.y(at: x) }
                guard gaps.min()! > -0.1 * u, gaps.max()! < 2.6 * u, gaps.max()! > 0.3 * u else { continue }
                /// One half or the whole of it: the distance only grows, or only falls.
                func add(_ range: ClosedRange<Int>) {
                    let own = gaps[range], first = own.first!, last = own.last!, wide = (to - from) / Double(steps)
                    guard range.count > 2, abs(last - first) > 0.28 * u, min(first, last) < max(0.75 * u, 0.6 * max(first, last)) else { return }
                    let x0 = from + Double(range.lowerBound) * wide, x1 = from + Double(range.upperBound) * wide
                    // Both are straight: a slur beside one is none.
                    func isStraight(_ line: Stroke) -> Bool { let (from, to) = (line.y(at: x0), line.y(at: x1)); return (1...3).allSatisfy { abs(line.y(at: x0 + (x1 - x0) * Double($0) / 4) - from - (to - from) * Double($0) / 4) < 0.13 * u + 0.004 * (x1 - x0) } }
                    guard x1 - x0 >= u, isStraight(a), isStraight(b) else { return }
                    pins.append(Pin(from: x0, to: x1, y: (a.y(at: x0) + b.y(at: x1)) / 2, open: first, close: last))
                }
                let top = gaps.indices.max { gaps[$0] < gaps[$1] }!, low = gaps.indices.min { gaps[$0] < gaps[$1] }!
                if gaps[top] - max(gaps[0], gaps[steps]) > 0.25 * u { add(0...top); add(top...steps) } else if min(gaps[0], gaps[steps]) - gaps[low] > 0.25 * u { add(0...low); add(low...steps) } else { add(0...steps) }
            }
        }
        strokes.forEach { Self.trace("line \(Int($0.from.x)),\(Int($0.from.y)) to \(Int($0.to.x)),\(Int($0.to.y))") }
        // The parts of one that a bar line cut.
        pins.sort { $0.from < $1.from }
        var out: [Pin] = []
        for pin in pins {
            if let i = out.firstIndex(where: { old in
                (-0.5 * u...3 * u).contains(pin.from - old.to) && abs(old.y - pin.y) < u && (old.close > old.open) == (pin.close > pin.open) && abs(old.close + (old.close - old.open) / (old.to - old.from) * (pin.from - old.to) - pin.open) < 0.35 * u
            }) { (out[i].to, out[i].close) = (pin.to, pin.close) } else { out.append(pin) }
        }
        // Of several that lie over each other the longest is one.
        out = out.sorted { $0.to - $0.from > $1.to - $1.from }.reduce(into: []) { kept, pin in
            if !kept.contains(where: { min($0.to, pin.to) - max($0.from, pin.from) > 0.25 * (pin.to - pin.from) && abs($0.y - pin.y) < 2.2 * u }) { kept.append(pin) }
        }.sorted { $0.from < $1.from }
        // Up to the point where the two lines meet: there they are one, and thick.
        out = out.map { pin in
            var own = pin
            let grows = (pin.close - pin.open) / (pin.to - pin.from), far = min(4 * u, min(pin.open, pin.close) / abs(grows))
            if grows > 0 { own.from -= far } else { own.to += far }
            return own
        }
        // An accent is as short as a head is wide, or two.
        out = out.filter { pin in
            guard pin.to - pin.from > 2.8 * u else { return false }
            var (crossings, wasIn) = (0, false)
            for x in Int(pin.from)...Int(pin.to) {
                let share = (Double(x) - pin.from) / (pin.to - pin.from), half = (pin.open + (pin.close - pin.open) * share) / 2, from = Int(pin.y - half - 0.9 * u), to = Int(pin.y + half + 0.9 * u)
                let isIn = (from...max(from, to)).allSatisfy { (0..<page.width).contains(x) && (0..<page.height).contains($0) && black.values[$0 * page.width + x] >= 0.4 }
                if isIn, !wasIn { crossings += 1 }
                wasIn = isIn
            }
            return Double(crossings) <= 1 + (pin.to - pin.from) / (9 * u)
        }
        pins = out
        said.append("\(out.count) hairpins")
        for bar in sheet.bars.indices where sheet.bars[bar].signs != nil { sheet.bars[bar].signs!.removeAll(where: \.isHairpin) }
        let lines = Set(columns.map(\.line)).sorted()
        /// Between the staves of a line, or close above or below them.
        func line(_ pin: Pin) -> Int? {
            let middle = (pin.from + pin.to) / 2
            func off(_ line: Int) -> Double { abs(pin.y - (top(line, middle) + top(line + 1, middle) + 4 * gap(line)) / 2) }
            return lines.filter { top($0, middle) - 6 * u < pin.y && pin.y < top($0 + 1, middle) + 9 * u && left($0) - u < pin.from && pin.to < right($0) + u }.min { off($0) < off($1) }
        }
        var placed = out.compactMap { pin in line(pin).map { (line: $0, first: pin, last: pin, end: $0) } }.sorted { ($0.line, $0.first.from) < ($1.line, $1.first.from) }
        // One that goes on in the next line begins there with its lines apart, or ends here so.
        for (a, b) in zip(lines, lines.dropFirst()) {
            guard let i = placed.lastIndex(where: { $0.line == a && $0.end == a }), let j = placed.firstIndex(where: { $0.line == b }), let start = columns.filter({ $0.line == b }).map(\.x).min() else { continue }
            let (old, new) = (placed[i].last, placed[j].first), grows = new.close > new.open
            guard (old.close > old.open) == grows, old.to > right(a) - 6 * u, new.from < start + 2 * u, grows ? new.open > 0.4 * u || new.from < start - u : old.close > 0.4 * u else { continue }
            (placed[i].last, placed[i].end) = (placed[j].last, b)
            placed.remove(at: j)
        }
        var number = 1
        for (line, pin, last, end) in placed {
            guard let from = time(line, pin.from), let to = time(end, last.to, isEnd: true), (from.bar, from.tick) < (to.bar, to.tick) else { continue }
            Self.trace("pin \(Int(pin.from)) to \(Int(last.to)) y \(Int(pin.y)) \(pin.open) \(last.close) bars \(from.bar + 1):\(from.tick) to \(to.bar + 1):\(to.tick)")
            let staff = pin.y > top(line + 1, (pin.from + pin.to) / 2) + 4 * gap(line + 1) ? 1 : 0
            sheet.bars[from.bar].signs = (sheet.bars[from.bar].signs ?? []) + [Sheet.Sign(name: pin.close > pin.open ? "crescendo" : "diminuendo", number: number, staff: staff, tick: from.tick)]
            sheet.bars[to.bar].signs = (sheet.bars[to.bar].signs ?? []) + [Sheet.Sign(name: "stop", number: number, staff: staff, tick: to.tick)]
            number = number % 6 + 1
        }
    }

    // MARK: Slurs

    private struct Arc { let staff: Int, from: Int?, to: Int?, line: Int, isUp: Bool, start: Double, length: Double }

    private mutating func slurs() {
        var strokes: [(own: Stroke, isUp: Bool, high: Double)] = joined(chains(isOutside: true), gap: ink.isPale ? 2.5 : 1.6, isStraight: false).filter { $0.length >= 0.9 * u }.compactMap { stroke in
            let rough = stroke.bulge
            guard rough.isEven || stroke.length < 2 * u else { Self.trace("uneven \(Int(stroke.from.x)),\(Int(stroke.from.y)) to \(Int(stroke.to.x)),\(Int(stroke.to.y)) \(rough)"); return nil }
            let own = whole(stroke, isUp: rough.high > 0), (high, isEven) = own.bulge
            guard isEven, abs(high) >= 0.16 * u + min(0.4 * u, 0.025 * own.length) || own.length < 1.7 * u else {
                Self.trace("flat \(Int(own.from.x)),\(Int(own.from.y)) to \(Int(own.to.x)),\(Int(own.to.y)) high \(high) even \(isEven) before \(Int(stroke.from.x)) to \(Int(stroke.to.x)) \(rough)")
                return nil
            }
            return (own, high > 0, high)
        }
        // Two traces of one curve.
        strokes = strokes.sorted { $0.own.length > $1.own.length }.reduce(into: []) { kept, stroke in
            let xs = (0...4).map { stroke.own.from.x + stroke.own.length * Double($0) / 4 }
            if !kept.contains(where: { old in old.own.from.x - u < stroke.own.from.x && stroke.own.to.x < old.own.to.x + u && xs.allSatisfy { abs(old.own.y(at: $0) - stroke.own.y(at: $0)) < 0.8 * u } }) { kept.append(stroke) }
        }
        var arcs: [Arc] = []
        for (stroke, isUp, high) in strokes {
            // The two halves of a short hairpin that swells and falls look like two of them.
            let middle = (stroke.from.x + stroke.to.x) / 2, height = stroke.y(at: middle)
            guard !pins.contains(where: { $0.from - 0.6 * u < stroke.from.x && stroke.to.x < $0.to + 0.6 * u && abs($0.y - height) < 1.2 * u || $0.from - u < middle && middle < $0.to + u && abs($0.y - height) < 1.2 * u && stroke.length < 9 * u }) else { continue }
            let covered = pins.filter { abs($0.y - height) < 1.2 * u }.reduce(0) { $0 + max(0, min($1.to, stroke.to.x) - max($1.from, stroke.from.x)) }
            guard covered < 0.6 * stroke.length, !boxes.contains(where: { $0.contains(CGPoint(x: middle, y: height)) }) else { continue }
            let arc = arc(stroke, isUp: isUp)
            Self.trace("arc \(Int(stroke.from.x)),\(Int(stroke.from.y)) to \(Int(stroke.to.x)),\(Int(stroke.to.y)) high \(high) \(arc.map { a in "staff \(a.staff) \(a.from.map { "\(columns[$0].bar + 1):\(columns[$0].tick)" } ?? "open") to \(a.to.map { "\(columns[$0].bar + 1):\(columns[$0].tick)" } ?? "open")" } ?? "none")")
            // A very short one is only the end of a slur from the line before.
            if let arc, arc.from == nil || stroke.length >= 1.7 * u { arcs.append(arc) }
        }
        // From a small note only the short one to its main note begins.
        func main(_ i: Int) -> Int { columns[i].isGrace ? columns.firstIndex { !$0.isGrace && $0.bar == columns[i].bar && $0.staff == columns[i].staff && $0.tick == columns[i].tick } ?? i : i }
        arcs = arcs.filter { arc in
            guard let from = arc.from else { return true }
            if arc.to == nil { return sheet.bars[columns[from].bar].edge == nil && arc.length > 3 * u }
            // The short one from a small note to its main note is known already.
            if arc.length < 3.5 * u, columns.contains(where: { $0.isGrace && $0.bar == columns[from].bar && $0.staff == arc.staff && $0.tick == columns[from].tick && arc.start < $0.x + 0.8 * u }) { return false }
            guard let to = arc.to, let small = columns.firstIndex(where: { $0.isGrace && $0.bar == columns[to].bar && $0.staff == columns[to].staff && $0.tick == columns[to].tick }) else { return true }
            return columns[from].isGrace || columns[from].x < columns[small].x - 4 * u || columns[to].x - columns[from].x > 7 * u
        }.map { arc in Arc(staff: arc.staff, from: arc.from.map { from in main(from) == arc.to ? from : main(from) }, to: arc.to, line: arc.line, isUp: arc.isUp, start: arc.start, length: arc.length) }.filter { $0.from == nil || $0.from != $0.to }
        // What the line before left open goes on here.
        var found: Set<[Int]> = []
        for (i, arc) in arcs.enumerated() {
            if let from = arc.from, let to = arc.to { found.insert([from, to]) } else if let from = arc.from {
                let lines = Set(columns.map(\.line)).sorted()
                guard let next = lines.first(where: { $0 > arc.line }) else { continue }
                // Without an end that can be seen it ends with the first note there, as nearly all do.
                let rest = arcs.enumerated().first(where: { $0.offset != i && $0.element.from == nil && $0.element.line == next && $0.element.staff == arc.staff })?.element.to
                if let to = rest ?? columns.firstIndex(where: { $0.line == next && $0.staff == arc.staff && !$0.isGrace }) { found.insert([from, to]) }
            }
        }
        write(found)
    }

    /// The notes from which and to which it goes; none where it runs over the end of the line.
    private func arc(_ stroke: Stroke, isUp: Bool) -> Arc? {
        let middle = (stroke.from.x + stroke.to.x) / 2
        var best: (cost: Double, arc: Arc)?
        for line in Set(columns.map(\.line)) {
            guard top(line, middle) - 9 * u < stroke.from.y, stroke.from.y < top(line + 1, middle) + 13 * u else { continue }
            for staff in 0...1 {
                let own = columns.indices.filter { columns[$0].line == line && columns[$0].staff == staff }
                guard let first = own.first, let last = own.last else { continue }
                /// It begins over its note or a little after it, and ends over it or a little before: the steep end is often too pale, or a finger stands there.
                func near(_ point: (x: Double, y: Double), isEnd: Bool) -> (cost: Double, at: Int)? {
                    let steep = min(1, max(0, stroke.slope(atEnd: isEnd, max(3, Int(1.5 * u))) * (isEnd == isUp ? 1 : -1)))
                    return own.compactMap { i -> (Double, Int)? in
                        let c = columns[i], finger = figures.first { $0.column == i && abs($0.y - point.y) < 1.8 * u && (isEnd ? -0.5 * u...3.6 * u : -3.6 * u...0.5 * u).contains($0.x - point.x) }
                        let off = (isEnd ? (finger?.x ?? point.x) - c.x : c.x - (finger?.x ?? point.x)) / u, y = point.y + (off < 0 && finger == nil ? -off * steep * u * (isUp ? 1 : -1) : 0)
                        let down = (isUp ? c.top - y : y - c.bottom) / u
                        guard (-3...1.7).contains(off), (-1.2...8).contains(down) else { return nil }
                        return (1.5 * (off > 0.6 ? 2 * off - 1 : off > 0 ? off / 3 : -off / (1 + 3 * steep)) + (down < 0 ? -2 * down : 0.4 * abs(down - 1.2)) - (finger == nil ? 0 : 0.5), i)
                    }.min { $0.0 < $1.0 }
                }
                let isOpenRight = stroke.to.x > columns[last].x + 0.7 * u && stroke.to.x > right(line) - 4 * u, isOpenLeft = stroke.from.x < columns[first].x - 0.8 * u
                let from = isOpenLeft ? nil : near(stroke.from, isEnd: false), to = isOpenRight ? nil : near(stroke.to, isEnd: true)
                guard from != nil || isOpenLeft, to != nil || isOpenRight, from != nil || to != nil, from?.at != to?.at else { continue }
                let cost = ((from?.cost ?? to!.cost) + (to?.cost ?? from!.cost)) / 2
                if cost < best?.cost ?? 3.5 { best = (cost, Arc(staff: staff, from: from?.at, to: to?.at, line: line, isUp: isUp, start: stroke.from.x, length: stroke.length)) }
            }
        }
        return best?.arc
    }

    private mutating func write(_ found: Set<[Int]>) {
        // The reader's own, by the notes where they begin and end.
        var at: [Sheet.Place: Int] = [:]
        for (i, column) in columns.enumerated() { for own in column.events { at[Sheet.Place(bar: column.bar, voice: own.voice, event: own.event)] = i } }
        let read = sheet.slurs.compactMap { own in at[own.from].flatMap { a in at[own.to].map { [a, $0] } } }
        func isNext(_ a: Int, _ b: Int) -> Bool {
            let own = columns.indices.filter { columns[$0].staff == columns[a].staff && !columns[$0].isGrace }
            guard let i = own.firstIndex(of: a), let j = own.firstIndex(of: b) else { return false }
            return abs(i - j) == 1
        }
        // Where both see one that differs by a note at one end, the reader knows the note better.
        var all = Set(found.map { own in read.first { !found.contains($0) && ($0[1] == own[1] && isNext($0[0], own[0]) || $0[0] == own[0] && isNext($0[1], own[1])) } ?? own })
        all.formUnion(read.filter { own in
            let (a, b) = (columns[own[0]], columns[own[1]])
            return a.isGrace && a.bar == b.bar && a.tick == b.tick || !all.contains { !columns[$0[0]].isGrace && $0[0] < own[1] && own[0] < $0[1] && columns[$0[0]].staff == a.staff }
        })
        said.append("\(found.count) slurs seen, \(read.count) by the reader, \(all.count) kept")
        var slurs: [Sheet.Slur] = []
        for own in all {
            let (a, b) = (columns[own[0]], columns[own[1]]), lanes = b.events.map { sheet.lane(b.bar, $0.voice).number }
            guard (a.bar, a.tick, a.isGrace ? 0 : 1) < (b.bar, b.tick, b.isGrace ? 0 : 1) else { continue }
            let begin = a.events.first { lanes.contains(sheet.lane(a.bar, $0.voice).number) } ?? a.events[0], end = b.events.first { sheet.lane(b.bar, $0.voice).number == sheet.lane(a.bar, begin.voice).number } ?? b.events[0]
            slurs.append(Sheet.Slur(from: Sheet.Place(bar: a.bar, voice: begin.voice, event: begin.event), to: Sheet.Place(bar: b.bar, voice: end.voice, event: end.event)))
        }
        // One key twice with dots under one curve is played twice: no tie.
        for bar in sheet.bars.indices { for voice in sheet.bars[bar].voices.indices { for event in sheet.bars[bar].voices[voice].events.indices {
            let own = sheet.bars[bar].voices[voice].events[event]
            guard own.marks.contains("staccato"), own.pitches.contains(where: \.isTied) else { continue }
            for pitch in own.pitches.indices { sheet.bars[bar].voices[voice].events[event].pitches[pitch].isTied = false }
            let slur = Sheet.Slur(from: Sheet.Place(bar: bar, voice: voice, event: event), to: Sheet.Place(bar: bar, voice: voice, event: event + 1))
            if event + 1 < sheet.bars[bar].voices[voice].events.count, !slurs.contains(where: { $0.from.bar == bar && $0.to.bar == bar && $0.from.voice == voice && $0.from.event <= event && event < $0.to.event }) { slurs.append(slur) }
        } } }
        sheet.set(slurs: slurs)
    }

    // MARK: Groups

    /// The number that is printed at a group of notes, and how far its bracket reaches on each side. The reader has no word for either and gives only lengths:
    /// a 12 comes as four triplets.
    private struct Number { var values: [(value: Int, like: Double)], x: Double, y: Double, width: Double, high: Double, from: Double?, to: Double? }

    /// The figures as they stand at groups, slanted in most prints.
    private static let slanted: [(digit: Int, values: [Float], wide: Double)] = {
        ["TimesNewRomanPS-BoldItalicMT", "TimesNewRomanPS-ItalicMT", "Didot-Italic", "Baskerville-BoldItalic", "Georgia-BoldItalic"].flatMap { name -> [(Int, [Float], Double)] in
            let font = CTFontCreateWithName(name as CFString, 90, nil)
            return (0...9).compactMap { drawn(font, UInt16(48 + $0), $0) }
        } + (0...9).compactMap { digit in ScanInk.sign(UInt16(0xE880 + digit), space: 60, edge: 0).map { (digit, ScanInk.figure($0, 16, 24), Double($0.width) / Double($0.height)) } }
    }()

    /// The bracket beside a number: a thin straight line that runs on from there. Where it ends, and whether it turns to the notes there, which a slur does not.
    private func arm(_ x: Double, _ y: Double, _ way: Int) -> (end: Double, isTurned: Bool)? {
        let (w, h) = (black.width, black.height), most = max(2, Int((0.34 * u).rounded()))
        /// The ink of a column that touches these rows.
        func run(_ x: Int, _ rows: ClosedRange<Int>) -> ClosedRange<Int>? {
            guard (0..<w).contains(x), rows.lowerBound >= 0, rows.upperBound < h, let hit = rows.first(where: { black.values[$0 * w + x] >= 0.4 }) else { return nil }
            var (over, under) = (hit, hit)
            while over > 0, under - over <= 4 * most, black.values[(over - 1) * w + x] >= 0.4 { over -= 1 }
            while under < h - 1, under - over <= 4 * most, black.values[(under + 1) * w + x] >= 0.4 { under += 1 }
            return over...under
        }
        var lines: [Double] = []
        for staff in staves.indices { for line in 0...4 { lines.append(top(staff, x) + Double(line) * gap(staff)) } }
        let near = max(1.0, 0.1 * u), steps = Int(2.3 * u)
        for step in 1...max(1, steps) {
            let start = Int(x.rounded()) + way * step
            var best: (end: Double, isTurned: Bool)?, y0 = Int(y - 0.5 * u)
            while y0 <= Int(y + 0.5 * u) {
                guard let first = run(start, y0...y0) else { y0 += 1; continue }
                y0 = first.upperBound + 2
                let begin = Double(first.lowerBound + first.upperBound) / 2
                guard first.count <= most, !lines.contains(where: { abs($0 - begin) < 0.3 * u }) else { continue }
                var (at, last, slope, missed, height) = (0, 0, 0.0, 0, begin)
                while Double(missed) <= max(2, last > Int(1.5 * u) ? 0.5 * u : 0) {
                    at += 1
                    // Once it is long enough its slope is known.
                    let guess = last > Int(u) ? begin + slope * Double(at) : height
                    guard guess > 2 * near, guess < Double(h) - 2 * near, let next = run(start + way * at, Int(guess - near)...Int(guess + near + 0.5)) else { missed += 1; continue }
                    // A stem may cross it.
                    if next.count <= most { height = Double(next.lowerBound + next.upperBound) / 2; if abs(height - guess) <= near + 1 { slope = (height - begin) / Double(at) } }
                    (last, missed) = (at, 0)
                }
                guard Double(last) >= 0.8 * u, Double(last) > abs((best?.end ?? Double(start)) - Double(start)) else { continue }
                let end = start + way * last, foot = begin + slope * Double(last)
                let isTurned = (-2...2).contains { more in run(end + more, Int(foot - near)...Int(foot + near + 0.5)).map { Double($0.count) >= 0.4 * u } ?? false }
                best = (Double(end), isTurned)
            }
            if best != nil { return best }
        }
        return nil
    }

    /// Numbers from 2 to 99 that stand near the notes.
    private mutating func numbers() -> [Number] {
        struct Figure { let x0: Int, x1: Int, y0: Int, y1: Int, likes: [Double]; var middle: Double { Double(y0 + y1) / 2 }; var high: Double { Double(y1 - y0) }; var best: Double { likes.max()! } }
        var figures: [Figure] = []
        /// These columns, no higher than their ink.
        func tight(_ x0: Int, _ x1: Int, _ y0: Int, _ y1: Int) -> (x0: Int, x1: Int, y0: Int, y1: Int)? {
            let rows = (y0..<y1).filter { y in (x0..<x1).contains { page.values[y * page.width + $0] >= 0.4 } }
            return rows.first.map { (x0, x1, $0, rows.last! + 1) }
        }
        func add(_ x0: Int, _ x1: Int, _ y0: Int, _ y1: Int) -> Bool {
            let likes = likes(x0, x1, y0, y1, Self.figures + Self.slanted).likes
            guard likes.max()! >= 0.4 else { return false }
            figures.append(Figure(x0: x0, x1: x1, y0: y0, y1: y1, likes: likes))
            return true
        }
        let lines = Set(columns.map(\.line)).sorted()
        for spot in spots {
            let (wide, high) = (Double(spot.x1 - spot.x0), Double(spot.y1 - spot.y0)), x = Double(spot.x0 + spot.x1) / 2, y = Double(spot.y0 + spot.y1) / 2
            guard (0.7 * u...2.2 * u).contains(high), (0.2 * u...3 * u).contains(wide), Double(spot.count) >= 0.1 * u * u,
                  lines.contains(where: { top($0, x) - 10 * u < y && y < top($0 + 1, x) + 14 * u }), !columns.contains(where: { c in abs(c.x - x) < 1.1 * u && c.heads.contains { abs($0 + c.down - y) < 0.8 * u } }) else { continue }
            if wide < 1.25 * high { _ = add(spot.x0, spot.x1, spot.y0, spot.y1) }
            // Two figures that touch.
            guard wide > 0.95 * high else { continue }
            let inks = (spot.x0..<spot.x1).map { x in (spot.y0..<spot.y1).reduce(Float(0)) { $0 + page.values[$1 * page.width + x] } }, inner = Int(0.25 * wide)..<Int(0.75 * wide)
            guard let cut = inner.min(by: { inks[$0] < inks[$1] }).map({ spot.x0 + $0 }), let a = tight(spot.x0, cut, spot.y0, spot.y1), let b = tight(cut, spot.x1, spot.y0, spot.y1) else { continue }
            if Double(a.y1 - a.y0) > 0.7 * high, Double(b.y1 - b.y0) > 0.7 * high { _ = add(a.x0, a.x1, a.y0, a.y1); _ = add(b.x0, b.x1, b.y0, b.y1) }
        }
        // A figure beside other letters belongs to a word.
        let letters = spots.filter { (0.6 * u...2.2 * u).contains(Double($0.y1 - $0.y0)) && $0.x1 - $0.x0 < 2 * ($0.y1 - $0.y0) }.sorted { $0.x0 < $1.x0 }
        func isWord(_ x0: Int, _ x1: Int, _ y0: Int, _ y1: Int) -> Bool {
            let from = letters.partitioned { Double($0.x0) < Double(x0) - 5 * u }
            return letters[from...].prefix { Double($0.x0) < Double(x1) + 0.9 * u }.contains { one in
                (one.x1 <= x0 + 1 && Double(x0 - one.x1) < 0.9 * u || one.x0 >= x1 - 1) && abs(Double(one.y0 + one.y1 - y0 - y1)) / 2 < 0.6 * Double(y1 - y0)
            }
        }
        figures.sort { $0.x0 < $1.x0 }
        func likely(_ one: Figure) -> [(digit: Int, like: Double)] { one.likes.enumerated().filter { $0.element >= max(0.35, one.best - 0.25) }.map { ($0.offset, $0.element) }.sorted { $0.like > $1.like } }
        var out: [Number] = [], used: Set<Int> = []
        func number(_ values: [(value: Int, like: Double)], _ x0: Int, _ x1: Int, _ y0: Int, _ y1: Int) -> Number {
            let y = Double(y0 + y1) / 2, x = Double(x0 + x1) / 2, left = arm(Double(x0), y, -1), right = arm(Double(x1), y, 1), isBracket = left != nil && right != nil && (left!.isTurned || right!.isTurned)
            return Number(values: values, x: x, y: y, width: Double(x1 - x0), high: Double(y1 - y0), from: isBracket ? left?.end : nil, to: isBracket ? right?.end : nil)
        }
        for (i, a) in figures.enumerated() {
            for (j, b) in figures.enumerated().dropFirst(i + 1) {
                if Double(b.x0) > Double(a.x1) + 0.7 * u { break }
                guard Double(b.x0) > Double(a.x1) - 0.35 * u, abs(a.middle - b.middle) < 0.3 * max(a.high, b.high), min(a.high, b.high) > 0.75 * max(a.high, b.high) else { continue }
                var values: [(value: Int, like: Double)] = []
                for one in likely(a) where one.digit > 0 { for other in likely(b) { values.append((10 * one.digit + other.digit, (one.like + other.like) / 2)) } }
                values.sort { $0.like > $1.like }
                if isWord(a.x0, b.x1, min(a.y0, b.y0), max(a.y1, b.y1)) { continue }
                guard !values.isEmpty else { continue }
                used.formUnion([i, j])
                out.append(number(values, a.x0, b.x1, min(a.y0, b.y0), max(a.y1, b.y1)))
            }
        }
        for (i, one) in figures.enumerated() where !used.contains(i) && !isWord(one.x0, one.x1, one.y0, one.y1) {
            let values = likely(one).filter { $0.digit > 1 }.map { (value: $0.digit, like: $0.like) }
            if !values.isEmpty { out.append(number(values, one.x0, one.x1, one.y0, one.y1)) }
        }
        for one in out { Self.trace("number \(one.values.prefix(4).map { "\($0.value) \(String(format: "%.2f", $0.like))" }.joined(separator: ", ")) at \(Int(one.x * scale)) \(Int(one.y * scale)) high \(String(format: "%.2f", one.high / u)) bracket \(one.from.map { "\(Int($0 * scale))" } ?? "-") to \(one.to.map { "\(Int($0 * scale))" } ?? "-")") }
        return out
    }

    /// These lengths, changed as little as can be, with so many of one kind in all. What it costs grows with what the reader would have misread.
    private static func counted(_ own: [Sheet.Length], _ count: Int, _ wide: [Double], most changes: Int) -> [(lengths: [Sheet.Length], unit: Double, cost: Double)] {
        let plain = own.map { Sheet.Length(type: $0.type, dots: $0.dots) }, most = plain.map(\.plain).max()!, least = plain.map(\.plain).min()!
        func unit(_ sum: Double) -> Double? { [15, 30, 60, 120, 240, 480, 960].first { abs($0 * Double(count) - sum) < 0.01 } }
        var out: [(lengths: [Sheet.Length], unit: Double, cost: Double)] = []
        func take(_ all: [Sheet.Length], _ cost: Double) {
            guard let unit = unit(all.reduce(0) { $0 + $1.plain }), all.contains(where: { $0.plain <= 2 * unit }), all.allSatisfy({ $0.plain >= unit / 4 && $0.plain <= unit * Double(count) / 1.4 }), !out.contains(where: { $0.unit == unit && $0.cost <= cost }) else { return }
            out.append((all, unit, cost))
        }
        func times(_ one: Sheet.Length, _ more: Int) -> Sheet.Length? { let type = more > 0 ? one.type / 2 : one.type * 2; return one.type > 0 && (1...128).contains(type) && (more < 0 || one.type > 1) ? Sheet.Length(type: type, dots: one.dots) : nil }
        take(plain, 0)
        // A flag more or less at all of them, or dots that stand for two in the time of three.
        for more in [1, -1] { let all = plain.compactMap { times($0, more) }; if all.count == plain.count, most == least { take(all, 0.5) } }
        if plain.allSatisfy({ $0.dots == 1 }), most == least { take(plain.map { Sheet.Length(type: $0.type) }, 0.1) }
        guard out.isEmpty, changes > 0 else { return out }
        func others(_ k: Int) -> [(Sheet.Length, Double)] {
            let one = plain[k]
            // A note may be missing after this one: the wider the room, the likelier.
            let room = max(0, 0.25 * (wide[k] - 1))
            return [(times(one, 1), 0.7 - min(0.35, room)), (times(one, -1), 0.7), (Sheet.Length(type: one.type, dots: 1 - min(1, one.dots)), 0.6)].compactMap { a, b in a.map { ($0, b) } }
        }
        for k in plain.indices { for (new, cost) in others(k) { var all = plain; all[k] = new; take(all, cost) } }
        guard out.isEmpty, changes > 1, plain.count <= 16 else { return out }
        for k in plain.indices { for (a, one) in others(k) { for l in plain.indices where l > k { for (b, two) in others(l) { var all = plain; (all[k], all[l]) = (a, b); take(all, one + two) } } } }
        return out
    }

    /// Puts the printed numbers into the lengths of the notes that they count, before the bars are made to add up, as Audiveris links them: the notes around the
    /// number that are together as many as it says. Gives back the groups, each by its first note, and its last one; and where the numbers stand in the picture.
    static func groups(in sheet: inout Sheet, ink: ScanInk, picture: CGImage) -> (groups: [Sheet.Place: Int], numbers: [CGRect], said: [String]) {
        guard var own = ScanSigns(sheet, ink, picture, isFirst: true) else { return ([:], [], []) }
        let out = own.setGroups()
        sheet = own.sheet
        return (out.groups, out.numbers, own.said)
    }

    /// The notes and rests of a voice from left to right, the silence that the reader left before each of them and at the end, and where they stand.
    private struct Row { var own: [Int] = [], gaps: [Double] = [0], xs: [Double] = [], ys: [[Double]] = [], ends = 0.0 }

    private func row(_ bar: Int, _ v: Int, _ places: [Sheet.Place: Int]) -> Row {
        let events = sheet.bars[bar].voices[v].events
        var out = Row(), xs: [Double?] = []
        for (e, event) in events.enumerated() where !event.isGrace {
            if let gap = event.gap { out.gaps[out.gaps.count - 1] += Double(gap); continue }
            let at = places[Sheet.Place(bar: bar, voice: v, event: e)]
            out.own.append(e)
            out.gaps.append(0)
            xs.append(at.map { columns[$0].x })
            out.ys.append(at.map { i in columns[i].heads.map { $0 + columns[i].down } } ?? [])
        }
        out.ends = Double(Sheet.starts(events, bar: sheet.ticks(of: bar)).last!)
        let known = xs.compactMap { $0 }, step = known.count > 1 ? (known.last! - known[0]) / Double(known.count - 1) : 2 * u
        // A rest stands where the reader saw it, if that is between its neighbours.
        for k in xs.indices where xs[k] == nil {
            let before = xs[..<k].compactMap { $0 }.last, after = xs[(k + 1)...].compactMap { $0 }.first
            let from: Double = before ?? (after ?? 0) - 2.4 * step, to: Double = after ?? (before ?? 0) + 2.4 * step
            let seen: Double = events[out.own[k]].spot.map { Double($0.x) / scale } ?? -1
            xs[k] = from + 0.3 * u < seen && seen < to - 0.3 * u ? seen : before == nil ? to - step : after == nil ? from + step : (from + to) / 2
        }
        out.xs = xs.map { $0! }
        return out
    }

    /// Notes that may be one group: `value` of them in the time of `normal`. `number`: the one that says so; none where the bar decides.
    private struct Group { let number: Int?, from: Int, to: Int, value: Int, normal: Int, lengths: [Sheet.Length], ticks: Double, cost: Double }

    /// So many in the time of the next smaller power of two; two, four and eight in the time of three quarters as many.
    private static func usual(_ value: Int) -> Int {
        var out = 1
        while 2 * out < value { out *= 2 }
        return value & (value - 1) != 0 ? out : value == 2 ? 3 : 3 * value / 4
    }

    /// The groups of this voice that a number may count. `isFull`: the reader's own lengths fill the bar.
    private func groups(_ n: Int, _ number: Number, _ row: Row, _ events: [Sheet.Event], isCompound: Bool, isFull: Bool) -> [Group] {
        var out: [Group] = []
        for i in row.own.indices.dropLast() {
            for j in (i + 1)..<row.own.count {
                let middle = (row.xs[i] + row.xs[j]) / 2, span = row.xs[j] - row.xs[i], count = j - i + 1
                if middle > number.x + 2.5 * u + 0.1 * span { break }
                let inside = row.own[i...j].map { events[$0] }
                guard inside.last!.length.type > 0, inside[0].length.type > 0 else { break }
                guard inside.contains(where: { !$0.pitches.isEmpty }) else { continue }
                let isCut = inside[0].beam == true || j + 1 < row.own.count && events[row.own[j + 1]].beam == true
                // Where a rest stands is less sure.
                let left = row.ys[i].isEmpty ? 1.5 : 0, right = row.ys[j].isEmpty ? 1.5 : 0
                var cost = 0.0, isBracket = false
                // A bracket ends at its last notes, or a little further out.
                if let from = number.from, let to = number.to {
                    let a = max(0, abs((row.xs[i] - from) / u - 0.6) - left), b = max(0, abs((to - row.xs[j]) / u - 0.6) - right)
                    isBracket = max(a, b) < 1.7
                    cost = isBracket ? 0.15 * (a + b) : 0.4
                }
                if !isBracket {
                    // Without one it stands at whole beams, in their middle.
                    let off = max(0, abs(middle - number.x) / u - (left + right) / 2)
                    guard off < 0.8 + 0.05 * span / u, !isCut else { continue }
                    cost += 0.4 * off
                }
                var far = 10.0
                for k in i...j { for y in row.ys[k] { far = min(far, hypot(row.xs[k] - number.x, y - number.y) / u) } }
                guard far > 0.9 else { continue }
                cost += 0.06 * far
                let step = max(1, span / Double(count - 1)), now = inside.reduce(0.0) { $0 + $1.length.ticks }
                let wide: [Double] = (i...j).map { $0 + 1 < row.xs.count ? (row.xs[$0 + 1] - row.xs[$0]) / step : 1 }
                for (value, like) in number.values where value > 1 && count <= 2 * value && 5 * count >= 3 * value {
                    let doubt = 3 * (number.values[0].like - like), usual = Self.usual(value), isEven = value & (value - 1) == 0
                    guard isBracket || value > 5 || doubt < 0.36 else { continue }
                    // A finger's number stands over notes that were read as plain ones.
                    let finger: Double = !isBracket && value < 6 && !inside.contains { $0.length.isTuplet } ? 1 : 0
                    for own in Self.counted(inside.map(\.length), value, wide, most: isBracket ? 2 : 1) {
                        // Another time than the usual one is rare, and at a small number without a bracket there is none; two in the time of three stands where the beats have three parts.
                        let normals = value < 5 ? [usual] : Array(1...2 * value).filter { $0 != value && 5 * $0 > (value > 7 ? value : 2 * value) && 5 * $0 < 8 * value }
                        for normal in normals {
                            let isUsual = normal == usual && (!isEven || isCompound), ticks = Double(normal) * own.unit
                            // Most small numbers are fingers. In a bar that the lengths fill already, one only names what they say; elsewhere it mends them, without a bracket only where it counts just these notes.
                            // Two or four in the time of three stand where the beats have three parts. A group that is mended is no part of a beam, and up to seven notes have their usual time.
                            let isKept = own.cost == 0 && zip(own.lengths, inside).allSatisfy { abs($0.plain * Double(normal) / Double(value) - $1.length.ticks) < 1 }
                            guard isKept || !isFull && !isCut && (value > 7 || normal == usual) && (value > 4 || !isEven || isCompound) && (isBracket || isUsual && own.cost == 0 && count == value) else { continue }
                            let odd: Double = isUsual ? 0 : abs(ticks - now) < 1 ? 0.05 : value < normal && !isEven ? 0.6 : 0.35
                            out.append(Group(number: n, from: i, to: j, value: value, normal: normal, lengths: own.lengths, ticks: ticks, cost: cost + own.cost + odd + doubt + finger))
                        }
                    }
                }
            }
        }
        return out
    }

    /// Without a number the bar decides: the notes of one beam are plain, as a finger's 3 is easily taken for that of a triplet, or they are one group.
    private func groups(_ row: Row, _ events: [Sheet.Event]) -> [Group] {
        var out: [Group] = []
        for i in row.own.indices where events[row.own[i]].beam != true {
            var j = i
            while j + 1 < row.own.count, events[row.own[j + 1]].beam == true { j += 1 }
            let own = row.own[i...j].map { events[$0].length }, plain = own.map { Sheet.Length(type: $0.type, dots: $0.dots) }, count = j - i + 1
            guard count > 1, own.allSatisfy({ $0.type > 0 }) else { continue }
            if own.contains(where: \.isTuplet) { out.append(Group(number: nil, from: i, to: j, value: 1, normal: 1, lengths: plain, ticks: plain.reduce(0) { $0 + $1.plain }, cost: 0.5)) }
            guard count > 4, count & (count - 1) != 0, plain[0].dots == 0, plain.allSatisfy({ $0 == plain[0] }) else { continue }
            out.append(Group(number: nil, from: i, to: j, value: count, normal: Self.usual(count), lengths: plain, ticks: Double(Self.usual(count)) * plain[0].plain, cost: 1.2))
        }
        return out
    }

    private mutating func setGroups() -> (groups: [Sheet.Place: Int], numbers: [CGRect]) {
        let numbers = numbers()
        var places: [Sheet.Place: Int] = [:], groups: [Sheet.Place: Int] = [:], taken: Set<Int> = []
        for (i, column) in columns.enumerated() { for one in column.events { places[Sheet.Place(bar: column.bar, voice: one.voice, event: one.event)] = i } }
        let bars = Dictionary(grouping: columns, by: \.bar).sorted { $0.key < $1.key }.map { bar, own in
            let line = own[0].line, left = own.map(\.x).min()! - 3 * u, right = own.map(\.x).max()! + 2 * u
            let near = numbers.indices.filter { left < numbers[$0].x && numbers[$0].x < right && top(line, numbers[$0].x) - 10 * u < numbers[$0].y && numbers[$0].y < top(line + 1, numbers[$0].x) + 14 * u }
            return (bar: bar, near: near, rows: sheet.bars[bar].voices.indices.map { row(bar, $0, places) })
        }
        // Many pages print no number at triplets that go on and on. Where three bars in ten have one that fits, a group without a number may be misread.
        let grouped = bars.compactMap { bar, near, rows -> Bool? in
            let voices = sheet.bars[bar].voices, with = voices.indices.filter { voices[$0].events.contains { $0.length.isTuplet } }
            return with.isEmpty ? nil : near.contains { n in with.contains { !self.groups(n, numbers[n], rows[$0], voices[$0].events, isCompound: false, isFull: true).isEmpty } }
        }, isNumbered = 10 * grouped.count { $0 } >= 3 * grouped.count
        for (bar, near, rows) in bars {
            let whole = Double(sheet.ticks(of: bar)), voices = sheet.bars[bar].voices
            /// The other voices of its staff.
            func others(_ v: Int) -> [Int] { voices.indices.filter { $0 != v && voices[$0].staff == voices[v].staff } }
            /// After a 3 that is none the reader leaves a silence that nobody wrote.
            func isHoled(_ v: Int) -> Bool { others(v).isEmpty && rows[v].gaps.contains { $0 > 0 } && voices[v].events.contains { $0.length.isTuplet } }
            func isFilled(_ v: Int) -> Bool { others(v).contains { abs(rows[$0].ends - whole) < 2 } }
            func isFull(_ v: Int) -> Bool { !isHoled(v) && (abs(rows[v].ends - whole) < 1.5 || isFilled(v) && rows[v].ends < whole) }
            let time = sheet.time(at: bar), isCompound = time.unit >= 8 && time.beats % 3 == 0
            var found: [[Group]] = voices.indices.map { v in !isFilled(v) && (abs(rows[v].ends - whole) > 1.5 || isHoled(v)) ? self.groups(rows[v], voices[v].events) : [] }
            for n in near {
                // It belongs to the voice where it fits best.
                let all = voices.indices.map { self.groups(n, numbers[n], rows[$0], voices[$0].events, isCompound: isCompound, isFull: isFull($0)) }
                if let best = all.indices.filter({ !all[$0].isEmpty }).min(by: { a, b in all[a].map(\.cost).min()! < all[b].map(\.cost).min()! }) { found[best] += all[best] }
            }
            var emptied: [Int] = []
            for v in voices.indices where !found[v].isEmpty {
                let row = rows[v], count = row.own.count, holed = isHoled(v), filled = isFilled(v)
                /// What it costs to take a number for something else: a finger, a letter.
                func ignored(_ n: Int?) -> Double {
                    guard let one = n.map({ numbers[$0] }) else { return 0 }
                    return one.from != nil ? 3 : one.values[0].value > 5 ? 2 * max(0, one.values[0].like - 0.3) : 0.5
                }
                for (n, all) in Dictionary(grouping: found[v], by: \.number) {
                    let one = all.min { $0.cost < $1.cost }!
                    Self.trace("bar \(bar + 1) voice \(v) \(count) notes: \(one.value):\(one.normal) at \(n.map { Int(numbers[$0].x * scale) } ?? 0) from \(one.from) to \(one.to) \(Int(one.ticks)) costs \(String(format: "%.2f", one.cost)) of \(all.count)")
                }
                struct Way { var cost: Double, ticks: Double, last: Int, group: Group? = nil, isClosed = false }
                // The cheapest way to each note for each time that may have passed.
                var ways = [[Int: Way]](repeating: [:], count: count + 1)
                ways[0][0] = Way(cost: 0, ticks: 0, last: 0)
                let begins = Dictionary(grouping: found[v], by: \.from)
                for k in 0..<count {
                    let length = voices[v].events[row.own[k]].length, own = length.type == 0 ? whole : length.ticks
                    for (time, way) in ways[k] {
                        for isClosed in row.gaps[k] > 0 && holed ? [false, true] : [false] {
                            let from = way.ticks + (isClosed ? 0 : row.gaps[k]), before = way.cost + (holed && row.gaps[k] > 0 && !isClosed ? 1.2 : 0)
                            func go(_ next: Int, _ ticks: Double, _ cost: Double, _ group: Group?) {
                                let at = Int((from + ticks).rounded())
                                if before + cost < ways[next][at]?.cost ?? .infinity { ways[next][at] = Way(cost: before + cost, ticks: from + ticks, last: time, group: group, isClosed: isClosed) }
                            }
                            go(k + 1, own, 0, nil)
                            for group in begins[k] ?? [] { go(group.to + 1, group.ticks, group.cost - ignored(group.number), group) }
                        }
                    }
                }
                // What stands after all its notes in another voice may have been put there only because the bar was too full.
                let tail = others(v).first { w in rows[w].gaps[0] > 0 && !rows[w].own.isEmpty && !emptied.contains(w) && rows[w].xs[0] > row.xs.last! && !voices[w].events.contains { $0.length.type == 0 } }
                let more = tail.map { rows[$0].own.reduce(0.0) { $0 + voices[tail!].events[$1].length.ticks } } ?? 0
                func isWhole(_ ticks: Double) -> Bool { abs(ticks - whole) < 1.5 }
                func off(_ way: Way) -> Double { isWhole(way.ticks) || tail != nil && isWhole(way.ticks + more) ? 0 : way.ticks < whole && filled ? 0.3 : 2 }
                guard let best = ways[count].values.min(by: { ($0.cost + off($0), $0.ticks) < ($1.cost + off($1), $1.ticks) }) else { continue }
                var way = best, at = count, read: [String] = [], lengths: [Int: Sheet.Length] = [:], blocks: [(first: Int, last: Int)] = [], closed: Set<Int> = []
                while at > 0 {
                    let from = way.group?.from ?? at - 1
                    if way.isClosed { closed.insert(from) }
                    if let group = way.group {
                        if let n = group.number { taken.insert(n); read.insert("\(group.value) in the time of \(group.normal)", at: 0); blocks.append((group.from, group.to)) }
                        closed.formUnion(group.from + 1..<group.to + 1)
                        for (k, own) in zip(group.from...group.to, group.lengths) { lengths[k] = Sheet.Length(type: own.type, dots: own.dots, actual: group.value, normal: group.normal) }
                    }
                    at = from
                    way = ways[at][way.last]!
                }
                guard !lengths.isEmpty || !closed.isEmpty, isNumbered || !read.isEmpty else { continue }
                // The voice anew: without the silences inside a group.
                var events: [Sheet.Event] = [], new: [Int: Int] = [:], k = 0
                for (e, event) in voices[v].events.enumerated() {
                    if event.gap != nil, closed.contains(k) { continue }
                    var event = event
                    if k < count, row.own[k] == e { event.length = lengths[k] ?? event.length; new[k] = events.count; k += 1 }
                    events.append(event)
                }
                if let tail, !blocks.isEmpty, !isWhole(best.ticks), isWhole(best.ticks + more) { events += voices[tail].events.filter { $0.gap == nil }; emptied.append(tail) }
                for block in blocks { groups[Sheet.Place(bar: bar, voice: v, event: new[block.first]!)] = new[block.last]! }
                if events != voices[v].events, !read.isEmpty { said.append("bar \(bar + 1): \(read.joined(separator: ", ")) by the printed number") }
                sheet.bars[bar].voices[v].events = events
            }
            for v in emptied.sorted(by: >) {
                sheet.bars[bar].voices.remove(at: v)
                groups = Dictionary(uniqueKeysWithValues: groups.map { place, last in (place.bar == bar && place.voice > v ? Sheet.Place(bar: bar, voice: place.voice - 1, event: place.event) : place, last) })
            }
        }
        func box(_ n: Int) -> CGRect { let one = numbers[n]; return CGRect(x: (one.x - one.width / 2) * scale, y: (one.y - one.high / 2) * scale, width: one.width * scale, height: one.high * scale) }
        return (groups, numbers.indices.filter { taken.contains($0) || numbers[$0].from != nil }.map(box))
    }

    // MARK: Fingers

    private static func drawn(_ font: CTFont, _ code: UInt16, _ digit: Int) -> (Int, [Float], Double)? {
        var character = code, glyph = CGGlyph()
        guard CTFontGetGlyphsForCharacters(font, &character, &glyph, 1), let path = CTFontCreatePathForGlyph(font, glyph, nil), let shape = ScanInk.drawn(path, scale: 90 / CTFontGetSize(font), edge: 0) else { return nil }
        return (digit, ScanInk.figure(shape, 16, 24), Double(shape.width) / Double(shape.height))
    }

    /// What the figures 0 to 9 look like at 16 by 24 points, and how wide they are.
    private static let figures: [(digit: Int, values: [Float], wide: Double)] = {
        ["TimesNewRomanPS-BoldMT", "TimesNewRomanPSMT", "Helvetica-Bold", "Baskerville-Bold", "Didot-Bold", "Georgia-Bold"].flatMap { name -> [(Int, [Float], Double)] in
            let font = CTFontCreateWithName(name as CFString, 90, nil)
            return (0...9).compactMap { drawn(font, UInt16(48 + $0), $0) }
        } + (0...5).compactMap { digit in ScanInk.sign(UInt16(0xED10 + digit), space: 60, edge: 0).map { (digit, ScanInk.figure($0, 16, 24), Double($0.width) / Double($0.height)) } }
    }()

    private static let common: [Float] = {
        let own = figures.filter { (1...5).contains($0.digit) }
        return (0..<384).map { i in own.reduce(0) { $0 + $1.values[i] } / Float(own.count) }
    }()

    private struct Digit { var digit: Int, like: Double; let x: Double, y: Double, width: Double, height: Double; var figure: [Float] = [], likes: [Double] = [] }

    /// Ink that holds together, without the staff lines.
    private lazy var spots: [(x0: Int, x1: Int, y0: Int, y1: Int, count: Int)] = {
        let (w, h) = (page.width, page.height)
        var isNew = page.values.map { $0 >= 0.4 }, out: [(x0: Int, x1: Int, y0: Int, y1: Int, count: Int)] = []
        for start in isNew.indices where isNew[start] {
            var stack = [start], spot = (x0: w, x1: 0, y0: h, y1: 0, count: 0)
            isNew[start] = false
            while let i = stack.popLast() {
                let (x, y) = (i % w, i / w)
                spot = (min(spot.x0, x), max(spot.x1, x + 1), min(spot.y0, y), max(spot.y1, y + 1), spot.count + 1)
                for b in max(0, y - 1)...min(h - 1, y + 1) { for a in max(0, x - 1)...min(w - 1, x + 1) where isNew[b * w + a] { isNew[b * w + a] = false; stack.append(b * w + a) } }
            }
            out.append(spot)
        }
        return out
    }()

    /// How much this ink looks like each of the figures 0 to 9.
    private func likes(_ x0: Int, _ x1: Int, _ y0: Int, _ y1: Int, _ figures: [(digit: Int, values: [Float], wide: Double)]) -> (figure: [Float], likes: [Double]) {
        let own = ScanInk.figure((ink.isPale ? shade : page).part(x0, y0, x1 - x0, y1 - y0), 16, 24)
        var likes = [Double](repeating: -1, count: 10)
        // In a blurred picture all figures are dark in the middle: what they have in common says nothing.
        let common = ink.isPale ? Self.common : [Float](repeating: 0, count: own.count)
        for figure in figures {
            var (sum, a, b): (Float, Float, Float) = (0, 0, 0)
            for i in own.indices { let (p, q) = (own[i] - common[i], figure.values[i] - common[i]); sum += p * q; a += p * p; b += q * q }
            sum /= max(1e-6, (a * b).squareRoot())
            likes[figure.digit] = max(likes[figure.digit], Double(sum) - 0.5 * abs(Foundation.log(Double(x1 - x0) / Double(y1 - y0) / figure.wide)))
        }
        return (own, likes)
    }

    /// Figures that stand alone.
    private mutating func digits() -> [Digit] {
        var out: [Digit] = []
        for spot in spots {
            let (x0, x1, y0, y1) = (spot.x0, spot.x1, spot.y0, spot.y1), (wide, high) = (Double(x1 - x0), Double(y1 - y0))
            guard (0.75 * u...1.9 * u).contains(high), (0.25 * u...1.5 * u).contains(wide), Double(spot.count) >= 0.12 * u * u else { continue }
            // A head, or what stands where no figure can be, is none.
            let middle = Digit(digit: 0, like: 0, x: Double(x0 + x1) / 2, y: Double(y0 + y1) / 2, width: wide, height: high)
            guard column(of: middle, isAlone: true) != nil, !boxes.contains(where: { $0.contains(CGPoint(x: middle.x, y: middle.y)) }), !columns.contains(where: { c in abs(c.x - middle.x) < 1.2 * u && c.heads.contains { abs($0 + c.down - middle.y) < 0.8 * u } }) else { continue }
            let (own, likes) = likes(x0, x1, y0, y1, Self.figures)
            let digit = likes.indices.max { likes[$0] < likes[$1] }!
            Self.trace("alone \(digit) \(likes.map { String(format: "%.2f", $0) }.joined(separator: " ")) at \(Double(x0 + x1) / 2) \(Double(y0 + y1) / 2) size \(wide / u) \(high / u) ink \(Double(spot.count) / u / u) holes 0")
            if likes[digit] >= 0.35 { out.append(Digit(digit: digit, like: likes[digit], x: Double(x0 + x1) / 2, y: Double(y0 + y1) / 2, width: wide, height: high, figure: own, likes: likes)) }
        }
        return out
    }

    private mutating func fingers() {
        var blocks: [(x: Double, y: Double)] = []
        defer { for one in blocks { for i in columns.indices where abs(columns[i].x - one.x) < 0.9 * u && abs(one.y - columns[i].top) < 7 * u && !figures.contains(where: { abs($0.x - one.x) < 0.5 * u && abs($0.y - one.y) < u }) { figures.append((one.x, one.y, i)) } } }
        var alone = digits()
        let clear = alone.filter { (1...5).contains($0.digit) && $0.like >= 0.55 }
        guard clear.count >= 4 else { return }
        // A page prints all its figures alike: those that look the same are one figure, and all of them together tell which.
        let high = ScanInk.median(clear.map(\.height)), size = Int(high.rounded())
        blocks = alone.filter { abs($0.height - high) < 0.16 * high + 1 }.map { ($0.x, $0.y) }
        alone = alone.filter { abs($0.height - high) < 0.16 * high + 1 }
        var kinds: [(sum: [Float], width: Double, members: [Int])] = []
        for i in alone.indices.sorted(by: { alone[$0].like > alone[$1].like }) {
            func like(_ kind: (sum: [Float], width: Double, members: [Int])) -> Double {
                var (ab, bb): (Float, Float) = (0, 0)
                for k in kind.sum.indices { ab += kind.sum[k] * alone[i].figure[k]; bb += kind.sum[k] * kind.sum[k] }
                return Double(ab / bb.squareRoot()) - 0.5 * abs(Foundation.log(alone[i].width / (kind.width / Double(kind.members.count))))
            }
            if let best = kinds.indices.max(by: { like(kinds[$0]) < like(kinds[$1]) }), like(kinds[best]) > 0.72 {
                for k in kinds[best].sum.indices { kinds[best].sum[k] += alone[i].figure[k] }
                kinds[best].width += alone[i].width
                kinds[best].members.append(i)
            } else { kinds.append((alone[i].figure, alone[i].width, [i])) }
        }
        var shapes: [(digit: Int, shape: ScanInk.Shape)] = [], found: [(digit: Digit, column: Int)] = []
        for kind in kinds {
            let likes = (0...9).map { digit in kind.members.reduce(0) { $0 + alone[$1].likes[digit] } / Double(kind.members.count) }, order = (1...5).sorted { likes[$0] > likes[$1] }, digit = order[0], isMany = kind.members.count > 2
            Self.trace("kind \(digit) then \(order[1]) \(likes.map { String(format: "%.2f", $0) }.joined(separator: " ")) members \(kind.members.count): \(kind.members.map { "\(alone[$0].x),\(alone[$0].y)" }.joined(separator: " "))")
            // A wedge over a note is wide at one end and pointed at the other: no 1.
            if digit == 1 {
                let ends = kind.members.map { i -> (Double, Double) in
                    let one = alone[i], left = Int(one.x - one.width / 2), top = Int(one.y - one.height / 2), third = max(1, Int(one.height / 3))
                    func ink(_ rows: Range<Int>) -> Double { rows.reduce(0) { sum, y in sum + (left...left + Int(one.width)).reduce(0) { (0..<page.width).contains($1) && (0..<page.height).contains(y) ? $0 + Double(page.values[y * page.width + $1]) : $0 } } }
                    return (ink(top..<top + third), ink(top + Int(one.height) - third..<top + Int(one.height)))
                }
                let over = ends.reduce(0) { $0 + $1.0 }, under = ends.reduce(0) { $0 + $1.1 }
                Self.trace("kind 1 over \(over) under \(under) members \(ends.count)")
                if max(over, under) > 1.7 * min(over, under) { continue }
            }
            guard likes[digit] >= (isMany ? 0.45 : 0.55), likes[digit] - likes[order[1]] > (ink.isPale ? 0.2 : isMany ? 0.04 : 0.08), likes[digit] > likes.max()! - (isMany ? 0.1 : 0.02) else { continue }
            for i in kind.members {
                (alone[i].digit, alone[i].like) = (digit, max(likes[digit], 0.6))
                if let column = column(of: alone[i], isAlone: true) { found.append((alone[i], column)) }
            }
            guard kind.members.count > 1 else { continue }
            // Cut close: a figure on a beam or a stem has no paper below it.
            let own = kind.members.map { alone[$0] }, wide = Int(((digit == 1 ? 0.52 : 0.68) * high).rounded())
            var sum = ScanInk.Shape(wide, size)
            for one in own { let part = soft.part(Int((one.x - Double(wide) / 2).rounded()), Int((one.y - Double(size) / 2).rounded()), wide, size); for i in sum.values.indices { sum.values[i] += part.values[i] / Float(own.count) } }
            shapes.append((digit, sum))
        }
        var unsure = 0, maybe: Set<Int> = []
        // Where one touches a slur or another figure it is looked for with the page's own shapes.
        for i in columns.indices where !ink.isPale {
            let c = columns[i], staff = index(c), over = min(c.top, top(staff, c.x)), under = max(c.bottom, top(staff, c.x) + 4 * gap(staff))
            for range in [over - 6.5 * u...over + 1.2 * u, under - 0.5 * u...under + 5 * u] {
                var best: [Digit] = []
                for (digit, shape) in shapes {
                    for y in stride(from: Int(range.lowerBound), through: Int(range.upperBound), by: 1) {
                        for x in Int(c.x - 0.8 * u)...Int(c.x + 0.8 * u) {
                            let like = soft.likeness(of: shape, x - shape.width / 2, y - shape.height / 2)
                            if like >= Self.least { best.append(Digit(digit: digit, like: like, x: Double(x), y: Double(y), width: Double(shape.width - 2), height: high)) }
                        }
                    }
                }
                // The narrow 1 fits into a 4, a 2 and a letter, too: where another one is nearly as like it is that one.
                best = best.filter { one in one.digit != 1 || !best.contains { $0.digit != 1 && abs($0.x - one.x) < 0.5 * u && abs($0.y - one.y) < 0.4 * high && $0.like > one.like - 0.03 } }
                for one in best.sorted(by: { $0.like > $1.like }) where !found.contains(where: { abs($0.digit.x - one.x) < 0.8 * u && abs($0.digit.y - one.y) < 0.6 * high }) {
                    guard !boxes.contains(where: { $0.contains(CGPoint(x: one.x, y: one.y)) }), let column = column(of: one, isAlone: false) else { continue }
                    let c = columns[column], off = abs(one.x - c.x) / u, far = min(abs(one.y - min(c.top, top(index(c), c.x))), abs(one.y - max(c.bottom, top(index(c), c.x) + 4 * gap(index(c))))) / u
                    if (0.4...(one.like > 0.88 ? 6 : 4.5)).contains(far), one.like > (one.digit == 1 ? 0.86 : 0.84) && off <= 0.5 || one.like > (one.digit == 1 ? 0.86 : 0.8) && off <= 0.36 { found.append((one, column)) } else {
                        unsure += 1
                        if off <= 0.36, c.heads.allSatisfy({ abs($0 + c.down - one.y) > 1.25 * u }) { maybe.insert(column) }
                        Self.trace("unsure \(one.digit) \(one.like) at \(one.x) \(one.y) bar \(columns[column].bar + 1)") }
                }
            }
        }
        for one in found { let c = columns[one.column]; Self.trace("finger \(one.digit.digit) like \(one.digit.like) at \(one.digit.x) \(one.digit.y) for \(c.bar + 1) \(c.staff) \(c.tick) \(c.isGrace ? 1 : 0) note \(c.x) \(c.top) \(c.bottom)") }
        maybe.subtract(found.map(\.column))
        said.append("\(found.count) fingers, \(unsure) places not sure, \(maybe.count) of them likely")
        // Many of them on one page are something else.
        if maybe.count <= 12 {
            doubts = maybe.sorted().enumerated().map { ScanRepair.Change(id: $0, kind: .bar, bars: columns[$1].bar...columns[$1].bar, staff: columns[$1].staff, text: "A finger number in @ is not clear.", notes: []) }
        }
        for (i, own) in Dictionary(grouping: found, by: \.column) {
            // High figures belong to high notes.
            let c = columns[i]
            figures += own.map { ($0.digit.x, $0.digit.y, i) }
            var places = c.events.flatMap { one in sheet.bars[c.bar].voices[one.voice].events[one.event].pitches.indices.map { (one.voice, one.event, $0) } }
            var fingers = own.map { (text: String($0.digit.digit), x: $0.digit.x, y: $0.digit.y) }.sorted { $0.y > $1.y }
            // Two side by side over one note are one after the other.
            if places.count == 1, fingers.count > 1 {
                fingers = fingers.sorted { $0.x < $1.x }.reduce(into: []) { all, one in
                    if let last = all.last, abs(last.y - one.y) < 0.4 * high, (0.4 * high...1.1 * high).contains(one.x - last.x) { all[all.count - 1] = (last.text + "-" + one.text, one.x, one.y) } else { all.append(one) }
                }.sorted { $0.y > $1.y }
            }
            func step(_ p: (Int, Int, Int)) -> Int { sheet.bars[c.bar].voices[p.0].events[p.1].pitches[p.2].step }
            places.sort { step($0) < step($1) }
            if fingers.count < places.count, fingers.allSatisfy({ $0.y < c.top }) { places.removeFirst(places.count - fingers.count) }
            if fingers.count == 1, places.count > 1, c.x - fingers[0].x > 0.8 * u {
                // Before a chord it belongs to the note at its height.
                let k = c.heads.indices.min { abs(c.heads[$0] - fingers[0].y) < abs(c.heads[$1] - fingers[0].y) }!, all = c.events.flatMap { one in sheet.bars[c.bar].voices[one.voice].events[one.event].pitches.indices.map { (one.voice, one.event, $0) } }
                if k < all.count { places = [all[k]] }
            }
            for (one, p) in zip(fingers, places) { sheet.bars[c.bar].voices[p.0].events[p.1].pitches[p.2].finger = one.text }
            for one in c.events {
                for (p, pitch) in sheet.bars[c.bar].voices[one.voice].events[one.event].pitches.enumerated() {
                    let before = sheet.bars[c.bar].voices[one.voice].events[..<one.event].flatMap(\.pitches).last { $0.step == pitch.step }?.alter ?? Self.sign(of: pitch.step, sheet.sharps(at: c.bar))
                    // Only a figure that stands where the sign would: before the head, or close above a small one.
                    guard pitch.alter != before, let head = c.heads.min(by: { abs($0 - fingers[0].y) < abs($1 - fingers[0].y) }), fingers.contains(where: { (-3.6 * u...0.5 * u).contains($0.x - c.x) && abs($0.y - head) < 2 * u }), !hasSign(c, pitch, one.voice) else { continue }
                    said.append("bar \(c.bar + 1): a figure had been read as a sign")
                    Self.trace("no sign at bar \(c.bar + 1) staff \(c.staff) tick \(c.tick) step \(pitch.step): \(pitch.alter) becomes \(before)")
                    sheet.bars[c.bar].voices[one.voice].events[one.event].pitches[p].alter = before
                }
            }
            // The reader had taken it for one of these.
            for one in c.events { sheet.bars[c.bar].voices[one.voice].events[one.event].marks.subtract(["staccatissimo", "strong-accent", "breath-mark"]) }
        }
    }
    private static let least = 0.76

    /// A sharp, flat or natural sign stands before this head.
    private mutating func hasSign(_ c: Column, _ pitch: Sheet.Pitch, _ voice: Int) -> Bool {
        let staff = index(c), low = sheet.bars[...c.bar].flatMap(\.clefs).last { $0.staff == c.staff }?.low ?? (c.staff == 0 ? Sheet.Clef.treble : .bass).low
        let written = top(staff, c.x) + (4 - Double(pitch.step - low) / 2) * gap(staff), y = c.heads.min { abs($0 - written) < abs($1 - written) } ?? written
        let like = [UInt16(0xE260), 0xE261, 0xE262].flatMap { code in (c.isGrace ? [0.6, 0.7] : [0.9, 1]).compactMap { ScanInk.sign(code, space: u * $0, edge: 1) } }.map { shape -> Double in
            let own = shape.soft(max(0.6, 0.06 * u)), top = Int(y - shape.line)
            var best = 0.0
            for x in Int(c.x - 6 * u)...Int(c.x - 0.6 * u) { for down in -Int(0.4 * u)...Int(0.4 * u) { if figures.contains(where: { abs($0.x - Double(x)) < 0.9 * u && abs($0.y - y) < 1.4 * u }) { continue }; best = max(best, soft.likeness(of: own, x - shape.width / 2, top + down)) } }
            return best
        }.max() ?? 0
        Self.trace("sign \(like) before bar \(c.bar + 1) staff \(c.staff) tick \(c.tick) step \(pitch.step)")
        return like > 0.58
    }

    /// The note to which a figure belongs: it stands above or below it, or close before a chord.
    private func column(of one: Digit, isAlone: Bool) -> Int? {
        var best: (cost: Double, at: Int)?
        for (i, c) in columns.enumerated() {
            let staff = index(c), over = min(c.top, top(staff, c.x)), under = max(c.bottom, top(staff, c.x) + 4 * gap(staff)), aside = abs(one.x - c.x) / u
            guard aside < 1.1 else { continue }
            let far = one.y < c.top - 0.8 * u ? c.top - one.y : one.y > c.bottom + 0.8 * u ? one.y - c.bottom : .infinity
            // Deep in a staff there are none.
            guard far < 9 * u, one.y < over + 0.9 * u && one.y > over - 7 * u || one.y > under - 0.4 * u && one.y < under + 6 * u else { continue }
            let cost = 1.5 * aside + 0.35 * far / u
            if cost < best?.cost ?? .infinity { best = (cost, i) }
        }
        if best == nil, isAlone {
            best = columns.indices.filter { i in let c = columns[i]; return c.heads.count > 1 && (0.9 * u...3.4 * u).contains(c.x - one.x) && c.top - 0.6 * u < one.y && one.y < c.bottom + 0.6 * u }.map { (columns[$0].x - one.x, $0) }.min { $0.0 < $1.0 }
        }
        return best?.at
    }

    // MARK: The stroke of a grace note

    /// The stroke rises across the stem of a small note, or from the stem across its flag, which falls: how much of such a line is ink. None where no stem is seen.
    private func stroke(_ c: Column) -> Double? {
        let (w, h) = (page.width, page.height), x = c.x, y = c.top + c.down, skip = Int(0.35 * u)
        func isInk(_ x: Int, _ y: Int, _ values: [Float]) -> Bool { (0..<w).contains(x) && (0..<h).contains(y) && values[y * w + x] >= 0.4 }
        // The longest upright ink from the head: up at its right side, or down at its left.
        var stem = (length: 0, x: 0, way: -1)
        for way in [-1, 1] {
            for at in Int(x - (way < 0 ? 0 : 0.8) * u)...Int(x + (way < 0 ? 0.8 : 0) * u) {
                var (length, missed) = (skip, 0)
                while missed < 3, Double(length) < 3.6 * u { if isInk(at, Int(y) + way * length, black.values) || isInk(at + 1, Int(y) + way * length, black.values) { missed = 0 } else { missed += 1 }; length += 1 }
                if length - missed > stem.length { stem = (length - missed, at, way) }
            }
        }
        guard Double(stem.length) > 1.4 * u else { return nil }
        var best = 0.0
        for from in stride(from: 0.8 * u, through: min(Double(stem.length), 2.6 * u), by: 1) {
            for lean in stride(from: 0.35, through: 1.3, by: 0.12) {
                for side in [1.0, -1] {
                    // Along the line, away from the stem: up at its right, down at its left.
                    let count = max(5, Int((side > 0 ? 0.95 : 0.6) * u)), own = (0..<count).filter { k in
                        let far = (side > 0 ? 0.22 : 0.18) * u + Double(k) / (1 + lean * lean).squareRoot(), a = Double(stem.x) + side * far, b = y + Double(stem.way) * (from + side * far * lean)
                        return isInk(Int(a.rounded()), Int(b.rounded()), page.values) || isInk(Int(a.rounded()), Int(b.rounded()) + 1, page.values)
                    }
                    best = max(best, Double(own.count) / Double(count))
                }
            }
        }
        return best
    }

    /// By how much the whole note looks more like the font's one with the stroke than like the other.
    private func lookAlike(_ c: Column) -> Double {
        func best(_ codes: [UInt16]) -> Double {
            codes.flatMap { code in [0.85, 1, 1.15].compactMap { ScanInk.sign(code, space: u * $0, edge: 1)?.soft(max(0.6, 0.06 * u)) } }.map { shape -> Double in
                var out = 0.0
                for y in Int(c.top - 0.5 * u)...Int(c.top + 0.5 * u) { for x in Int(c.x - 1.6 * u)...Int(c.x + 0.6 * u) { out = max(out, soft.likeness(of: shape, x, y - Int(shape.line))) } }
                return out
            }.max() ?? 0
        }
        return best([0xE560, 0xE561]) - best([0xE562, 0xE563])
    }

    private mutating func strokes() {
        var places: [(place: Sheet.Place, share: Double?)] = []
        for c in columns where c.isGrace && c.events.count == 1 && columns.count(where: { $0.isGrace && $0.bar == c.bar && $0.staff == c.staff && $0.tick == c.tick }) == 1 {
            // Several flags look like strokes; and small sixteenths alone are printed without one, all but 2 of 1,352.
            // One that looks like the font's with the stroke has one flag, whatever was read.
            if sheet.bars[c.bar].voices[c.events[0].voice].events[c.events[0].event].length.type == 16, lookAlike(c) > 0.06 { sheet.bars[c.bar].voices[c.events[0].voice].events[c.events[0].event].length.type = 8 }
            let share = sheet.bars[c.bar].voices[c.events[0].voice].events[c.events[0].event].length.type == 8 ? stroke(c).flatMap { $0 < 0.68 && lookAlike(c) > 0.04 ? nil : $0 } : 0
            Self.trace("small bar \(c.bar + 1) \(c.tick) stroke \(share.map { String(format: "%.2f", $0) } ?? "no stem")")
            places.append((Sheet.Place(bar: c.bar, voice: c.events[0].voice, event: c.events[0].event), share.flatMap { (0.68...0.8).contains($0) ? nil : $0 }))
        }
        guard !places.isEmpty else { return }
        // Where the picture does not show it, it is as in the others of the page; without any that is clear, as most are printed: an eighth has the stroke, a sixteenth none.
        let clear = places.compactMap(\.share), most = clear.isEmpty ? nil : Optional(2 * clear.count { $0 > 0.75 } >= clear.count)
        for (place, share) in places {
            let has = share.map { $0 > 0.75 } ?? most ?? (sheet.bars[place.bar].voices[place.voice].events[place.event].length.type == 8)
            if has { sheet.bars[place.bar].voices[place.voice].events[place.event].marks.insert("slash") }
            if share == nil { unclear.append(place) }
        }
        said.append("\(places.count) single small notes, \(clear.count { $0 > 0.75 }) with the stroke, \(clear.count { $0 <= 0.75 }) without, \(unclear.count) not clear")
    }

    // MARK: Ornaments

    /// What the ornaments look like at 24 by 16 points, and how wide they are for their height. The reader takes every mordent and turn for the same one.
    private static let drawnOrnaments: [(name: String, values: [Float], wide: Double)] = [("trill-mark", 0xE566), ("mordent", 0xE56D), ("inverted-mordent", 0xE56C), ("inverted-mordent", 0xE56E), ("turn", 0xE567), ("inverted-turn", 0xE568), ("fermata", 0xE4C0)].compactMap { name, code in
        ScanInk.sign(UInt16(code), space: 60, edge: 0).map { (name, ScanInk.figure($0, 24, 16), Double($0.width) / Double($0.height)) }
    }

    /// What the reader saw and no ink by itself shows touches its note or the staff: the signs are laid over the note, else over those nearby that have none.
    private mutating func findTouching(_ names: Set<String>, _ found: inout [(name: String, column: Int, x: Double)]) {
        func isMarked(_ i: Int) -> Bool { columns[i].events.contains { !sheet.bars[columns[i].bar].voices[$0.voice].events[$0.event].marks.isDisjoint(with: names) } }
        let open = columns.indices.filter { i in isMarked(i) && !found.contains { $0.column == i } }
        guard !open.isEmpty else { return }
        let kinds = [("trill-mark", 0xE566), ("mordent", 0xE56D), ("inverted-mordent", 0xE56C), ("inverted-mordent", 0xE56E), ("turn", 0xE567), ("inverted-turn", 0xE568)].flatMap { name, code in
            [0.9, 1, 1.1].compactMap { size in ScanInk.sign(UInt16(code), space: u * size, edge: 1).map { (name: name, shape: $0.soft(max(0.6, 0.06 * u))) } }
        }
        func look(_ i: Int) -> (name: String, like: Double, other: Double) {
            let c = columns[i], over = min(c.top + c.down, top(index(c), c.x))
            var likes: [String: Double] = [:]
            for (name, shape) in kinds {
                for y in Int(over - 3.4 * u)...Int(over - 0.4 * u) { for x in Int(c.x - 1.2 * u)...Int(c.x + 1.2 * u) { likes[name] = max(likes[name] ?? 0, soft.likeness(of: shape, x - shape.width / 2, y - shape.height / 2)) } }
            }
            let order = likes.sorted { $0.value > $1.value }
            return (order[0].key, order[0].value, order[1].value)
        }
        func isClear(_ own: (name: String, like: Double, other: Double)) -> Bool { own.like > 0.62 && own.like - own.other > 0.03 }
        var taken: Set<Int> = []
        for j in open {
            let own = look(j)
            Self.trace("touching \(own) bar \(columns[j].bar + 1) staff \(columns[j].staff) tick \(columns[j].tick)")
            if isClear(own) { found.append((own.name, j, columns[j].x)); continue }
            // In thin print what stands nearby is too often a speck.
            guard !ink.isPale else { continue }
            let near = { [columns, u] (i: Int) in columns[i].line == columns[j].line && !columns[i].isGrace && abs(columns[i].x - columns[j].x) < 14 * u }
            // One that was found nearby, and to which the reader put nothing, is the one that it meant.
            var goes = false
            if let k = found.map(\.column).filter({ near($0) && !isMarked($0) && !taken.contains($0) }).min(by: { abs(columns[$0].x - columns[j].x) < abs(columns[$1].x - columns[j].x) }) {
                (goes, _) = (true, taken.insert(k))
            } else if let best = columns.indices.filter({ i in near(i) && !isMarked(i) && !found.contains { $0.column == i } }).map({ ($0, look($0)) }).max(by: { $0.1.like < $1.1.like }), isClear(best.1) {
                (goes, _) = (true, taken.insert(best.0))
                found.append((best.1.name, best.0, columns[best.0].x))
            }
            guard goes else { continue }
            for one in columns[j].events { sheet.bars[columns[j].bar].voices[one.voice].events[one.event].marks.subtract(names) }
        }
    }

    /// Over the notes, and after them for a turn.
    private mutating func ornaments() {
        guard !ink.isPale || !ink.isBlurred else { return }
        let names: Set = ["mordent", "inverted-mordent", "turn", "inverted-turn", "delayed-turn", "delayed-inverted-turn", "trill-mark"]
        var found: [(name: String, column: Int, x: Double)] = []
        for spot in spots {
            let (w, h, x, y) = (Double(spot.x1 - spot.x0), Double(spot.y1 - spot.y0), Double(spot.x0 + spot.x1) / 2, Double(spot.y0 + spot.y1) / 2)
            guard (1.2 * u...4.5 * u).contains(w), (0.55 * u...2.4 * u).contains(h), w > 0.9 * h, !boxes.contains(where: { $0.contains(CGPoint(x: x, y: y)) }) else { continue }
            // Over the note that began last there.
            let near = columns.indices.filter { i in
                let c = columns[i], over = min(c.top + c.down, top(index(c), x))
                return !c.isGrace && c.x < x + 1.1 * u && x - c.x < 9 * u && (0.4 * u...7 * u).contains(over - y)
            }
            guard let i = near.max(by: { a, b in (columns[a].line, columns[a].staff, columns[a].x) < (columns[b].line, columns[b].staff, columns[b].x) }) else { continue }
            var shape = ScanInk.Shape(spot.x1 - spot.x0, spot.y1 - spot.y0)
            shape.values = page.part(spot.x0, spot.y0, shape.width, shape.height).values
            let own = ScanInk.figure(shape, 24, 16)
            let likes = Self.drawnOrnaments.map { sign in (name: sign.name, like: Double(zip(own, sign.values).reduce(0) { $0 + $1.0 * $1.1 }) - 0.4 * abs(Foundation.log(w / h / sign.wide))) }.sorted { $0.like > $1.like }
            let best = likes[0], other = likes.first { $0.name != best.name }!, off = (x - columns[i].x) / u
            Self.trace("ornament \(best.name) \(String(format: "%.2f", best.like)) then \(other.name) \(String(format: "%.2f", other.like)) at \(x) \(y) off \(String(format: "%.1f", off)) bar \(columns[i].bar + 1) staff \(columns[i].staff) tick \(columns[i].tick)")
            // A blurred one is less like the drawn one, but like no other. The thumb's + of old prints is a little like a mordent.
            guard best.like > 0.6 && best.like - other.like > 0.03 || best.like > 0.45 && best.like - other.like > (best.name.hasSuffix("turn") ? 0.25 : 0.3), names.contains(best.name) else { continue }
            let isAfter = off > 1.6
            guard !isAfter || best.name.hasSuffix("turn") else { continue }
            found.append((isAfter ? "delayed-" + best.name : best.name, i, x))
        }
        findTouching(names, &found)
        // The same sign was put to a note of the other hand, or beside it.
        for (name, i, x) in found where name.hasSuffix("turn") {
            for (j, c) in columns.enumerated() where j != i && c.line == columns[i].line && (-3 * u...(name.hasPrefix("delayed") ? 10 : 3) * u).contains(x - c.x) && !found.contains(where: { $0.column == j }) {
                for one in c.events { sheet.bars[c.bar].voices[one.voice].events[one.event].marks.subtract(["turn", "inverted-turn", "delayed-turn", "delayed-inverted-turn"]) }
            }
        }
        for (name, i, _) in found {
            let c = columns[i], old = c.events.first { !sheet.bars[c.bar].voices[$0.voice].events[$0.event].marks.isDisjoint(with: names) } ?? c.events[0], was = sheet.bars[c.bar].voices[old.voice].events[old.event].marks
            // Specks of thin print look like mordents: there the reader has to have seen one, too.
            guard !was.contains(name), !ink.isPale || name.hasSuffix("turn") || !was.isDisjoint(with: names) else { continue }
            sheet.bars[c.bar].voices[old.voice].events[old.event].marks = was.subtracting(names).union([name])
            said.append("bar \(c.bar + 1): \(name) in place of \(was.intersection(names).sorted().first ?? "nothing")")
        }
    }

    // MARK: Words

    /// Frequent words of music. No word has to be one of these: a letter that was misread is set right by them.
    private static let frequent = ["cresc.", "crescendo", "dimin.", "decresc.", "decrescendo", "diminuendo", "dolcissimo", "sempre", "simile", "legato", "leggiero", "staccato", "marcato", "tenuto", "sostenuto", "cantabile", "espressivo", "espress.", "tranquillo", "agitato", "animato", "ritard.", "ritardando", "ritenuto", "rallentando", "accelerando", "stringendo", "allargando", "calando", "morendo", "smorzando", "perdendosi", "grazioso", "scherzando", "pesante", "brillante", "sinistra", "delicato", "risoluto", "maestoso", "giocoso", "appassionato"]
    private static func plain(_ word: String) -> [Character] { Array(word.lowercased().filter(\.isLetter)) }
    /// Letters that look the same in two alphabets are those of the word's other ones.
    private static let twins: [Character: Character] = ["а": "a", "е": "e", "о": "o", "р": "p", "с": "c", "у": "y", "х": "x", "і": "i", "ѕ": "s", "ј": "j", "к": "k", "м": "m", "т": "t", "А": "A", "Е": "E", "О": "O", "Р": "P", "С": "C", "Т": "T", "М": "M", "К": "K", "В": "B", "Н": "H", "Х": "X"]
    private static func spelled(_ read: String) -> String {
        let letters = read.filter(\.isLetter), isMixed = letters.contains { $0.unicodeScalars.first!.value < 0x250 } && letters.contains { twins[$0] != nil }
        let word = isMixed && letters.allSatisfy { $0.unicodeScalars.first!.value < 0x250 || twins[$0] != nil } ? String(read.map { twins[$0] ?? $0 }) : read
        let own = plain(word)
        guard own.count >= 5, let near = frequent.first(where: { other in let other = plain(other); return other.count == own.count && (1...own.count / 4).contains(zip(own, other).count { $0 != $1 }) }) else { return word }
        return word.first!.isUppercase ? near.prefix(1).uppercased() + near.dropFirst() : near
    }
    /// Loudness is the reader's; and what is no word.
    private static func isWord(_ text: Text) -> Bool {
        let letters = text.text.filter(\.isLetter)
        return text.sure >= 0.5 && letters.count * 10 >= text.text.count * 5 && (!letters.lowercased().allSatisfy { "pfmsz".contains($0) } || text.text.lowercased().hasPrefix("m.s"))
    }

    /// Long enough to be one and no scrap of a sign: three letters, two of a script that writes a word with them, or "m.d.".
    private static func isWhole(_ word: String) -> Bool {
        let letters = word.filter(\.isLetter)
        return letters.count > 2 || letters.count == 2 && (letters.unicodeScalars.allSatisfy { $0.value > 0x2E00 } || word.range(of: "^\\W{0,3}\\p{L}\\. ?\\p{L}\\.?\\W{0,3}$", options: .regularExpression) != nil)
    }

    private struct Text { var text: String, from: Double, to: Double, y: Double, sure: Double, height = 0.0 }

    /// The system's reading of one part of the picture, enlarged.
    private func texts(_ part: CGRect) -> [Text] {
        let part = part.intersection(CGRect(x: 0, y: 0, width: picture.width, height: picture.height)).integral, size = max(1, 32 / ink.space), edge = 60
        guard part.width > 20, part.height > 8, let own = picture.cropping(to: part),
              let context = CGContext(data: nil, width: Int(part.width * size) + 2 * edge, height: Int(part.height * size) + 2 * edge, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return [] }
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
        context.interpolationQuality = .high
        context.draw(own, in: CGRect(x: Double(edge), y: Double(edge), width: part.width * size, height: part.height * size))
        guard let image = context.makeImage() else { return [] }
        defer { Self.trace("read \(part)") }
        // In the letters of most music first; where that gives nothing sure, in every script that the system reads.
        func ask(_ languages: [String]?) -> [VNRecognizedTextObservation] {
            let request = VNRecognizeTextRequest()
            (request.recognitionLevel, request.usesLanguageCorrection, request.customWords) = (.accurate, false, Self.frequent)
            if let languages { request.recognitionLanguages = languages } else { request.automaticallyDetectsLanguage = true }
            try? VNImageRequestHandler(cgImage: image).perform([request])
            // A short word alone may be read upside down.
            return (request.results ?? []).filter { $0.topRight.x > $0.topLeft.x }
        }
        func sure(_ all: [VNRecognizedTextObservation]) -> Float { all.compactMap { $0.topCandidates(1).first?.confidence }.max() ?? 0 }
        var results = ask(["en-US", "it-IT", "de-DE", "fr-FR"])
        if sure(results) <= 0.5 { let other = ask(nil); if sure(other) > sure(results) || sure(other) == sure(results) && sure(other) > 0 { results = other } }
        return results.flatMap { result -> [Text] in
            guard let best = result.topCandidates(1).first else { return [] }
            return best.string.split(separator: " ").compactMap { word in
                guard let box = (try? best.boundingBox(for: word.startIndex..<word.endIndex))?.boundingBox else { return nil }
                func x(_ at: CGFloat) -> Double { (Double(at) * Double(image.width) - Double(edge)) / size + part.minX }
                return Text(text: String(word), from: x(box.minX) / scale, to: x(box.maxX) / scale, y: ((1 - Double(box.midY)) * Double(image.height) - Double(edge)) / size / scale + part.minY / scale, sure: Double(best.confidence), height: Double(box.height) * Double(image.height) / size / scale)
            }
        }
    }

    /// The most strokes that stand side by side in one row of its points.
    private func strokes(_ spot: (x0: Int, x1: Int, y0: Int, y1: Int, count: Int)) -> Int {
        (spot.y0..<spot.y1).map { y in (spot.x0..<spot.x1).count { page.values[y * page.width + $0] >= 0.4 && ($0 == spot.x0 || page.values[y * page.width + $0 - 1] < 0.4) } }.max() ?? 0
    }

    /// Rows of small spots outside the staves, as letters stand: where to read.
    private mutating func rows() -> [CGRect] {
        let letters = spots.filter { spot in
            let (w, h, x, y) = (Double(spot.x1 - spot.x0), Double(spot.y1 - spot.y0), Double(spot.x0 + spot.x1) / 2, Double(spot.y0 + spot.y1) / 2)
            // Letters that touch make one wide spot; other than a slur, a hairpin or a beam it has many strokes side by side.
            return (0.3 * u...2.6 * u).contains(h) && (0.1 * u...14 * u).contains(w) && (w <= 4 * u || h > 0.9 * u && Double(spot.count) > 0.3 * w * h && strokes(spot) > 5)
                && !staves.indices.contains { staves[$0].left / scale - 6 * u < x && x < staves[$0].right / scale + 3 * u && top($0, x) + 0.3 * u < y && y < top($0, x) + 4 * gap($0) - 0.3 * u }
                && !columns.contains { c in abs(c.x - x) < 0.9 * u && c.heads.contains { abs($0 + c.down - y) < 0.7 * u } }
        }.sorted { $0.x0 < $1.x0 }
        var rows: [(box: CGRect, count: Int)] = []
        // What stands close before heads at their height are flats and sharps.
        let signs = letters.map { spot in columns.contains { c in (0.5 * u...2.6 * u).contains(c.x - Double(spot.x0 + spot.x1) / 2) && c.heads.contains { abs($0 + c.down - Double(spot.y0 + spot.y1) / 2) < 1.4 * u } } }
        for (spot, isSign) in zip(letters, signs) where !isSign {
            let box = CGRect(x: spot.x0, y: spot.y0, width: spot.x1 - spot.x0, height: spot.y1 - spot.y0), count = box.width > 4 * u ? Int(box.width / (1.5 * u)) : 1
            if let i = rows.lastIndex(where: { box.minX - $0.box.maxX < 1.1 * u && $0.box.minX <= box.minX && min($0.box.maxY, box.maxY) - max($0.box.minY, box.minY) > 0.3 * min($0.box.height, box.height) }) { rows[i] = (rows[i].box.union(box), rows[i].count + count) } else { rows.append((box, count)) }
        }
        // Words of one line are read together.
        var out: [CGRect] = []
        for row in rows.filter({ $0.count > 2 && $0.box.width > 1.4 * u && $0.box.height < 4 * u || $0.count == 2 && $0.box.width > 2 * u && $0.box.height < 3 * u }).map(\.box) {
            if let i = out.lastIndex(where: { row.minX - $0.maxX < 4 * u && row.maxX > $0.minX && abs(row.midY - $0.midY) < u }) { out[i] = out[i].union(row) } else { out.append(row) }
        }
        return out
    }

    private mutating func words() {
        let lines = Set(columns.map(\.line)).sorted()
        guard !lines.isEmpty else { return }
        var count = 0, dropped: [String] = []
        // The places are read side by side: it is by far the longest part.
        let places = rows().map { box in CGRect(x: (box.minX - 1.5 * u) * scale, y: (box.minY - 0.8 * u) * scale, width: (box.width + 3 * u) * scale, height: (box.height + 1.6 * u) * scale) }
        var reads = [[Text]](repeating: [], count: places.count)
        reads.withUnsafeMutableBufferPointer { out in
            nonisolated(unsafe) let out = out
            DispatchQueue.concurrentPerform(iterations: places.count) { [self] in out[$0] = texts(places[$0]).sorted { $0.from < $1.from } }
        }
        for (read, place) in zip(reads, places) {
            count += 1
            let before = said.count
            if read.isEmpty { dropped.append("nothing read at \(Int(place.midX)), \(Int(place.midY)) of the picture") }
            var why = "not sure"
            defer { if said.count == before, read.contains(where: { $0.text.contains(where: \.isLetter) }) { dropped.append(read.map { "\"\($0.text)\" \(String(format: "%.1f", $0.sure))" }.joined(separator: " ") + ": " + why) } }
            read.forEach { Self.trace("text \($0)") }
            // No letter is a finger, those of the loudness neither.
            for text in read where text.sure >= 0.5 && text.text.contains(where: \.isLetter) { boxes.append(CGRect(x: text.from, y: text.y - 0.9 * u, width: text.to - text.from, height: 1.8 * u)) }
            // From one word to the next a gap; a larger one parts two markings.
            var groups: [[Text]] = []
            for text in read where text.sure >= 0.5 { if let last = groups.last?.last, text.from - last.to < 3.6 * u, abs(text.y - last.y) < 0.8 * u { groups[groups.count - 1].append(text) } else { groups.append([text]) } }
            for group in groups {
                let own = group.drop { !Self.isWord($0) && $0.text.count(where: \.isLetter) < 1 }
                guard own.contains(where: { Self.isWord($0) && Self.isWhole($0.text) }) || own.count == 2 && own.allSatisfy({ $0.text.count(where: \.isLetter) == 1 && $0.text.hasSuffix(".") }), let start = own.first else { why = "no whole word"; continue }
                var words = own.map { Self.spelled($0.text) }
                // The ornate sign of the pedal is read as "Led.", "Set." and the like; alone it is no word.
                if let first = words.first?.split(separator: ".").first.map({ $0.filter(\.isLetter) }), first.count == 3, let second = first.dropFirst().first, "eеoё".contains(second), "dtlozosдтгл".contains(first.last!.lowercased()), words.count == 1 || words[0].hasSuffix(".") {
                    let rest = words[0].split(separator: ".").dropFirst().joined(separator: ".")
                    if words.count == 1, rest.isEmpty { why = "pedal"; continue }
                    words[0] = rest.isEmpty ? "Ped." : "Ped. " + rest
                }
                // The speed in numbers.
                if let metronome = words.indices.first(where: { $0 > 0 && (words[$0].hasPrefix("(") || words[$0].hasPrefix("[")) }), words[words.count - 1].contains(where: \.isNumber) { words = Array(words[..<metronome]) }
                // Dashes that lead on, and what stands beside a word: a bar line, the edge of a sign.
                words = words.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "|'’‘`´_~<>=*^•·\"!¡")) }
                while let last = words.last, !last.contains(where: { $0.isLetter || $0.isNumber || $0 == ")" }) { words.removeLast() }
                while let first = words.first, !first.contains(where: { $0.isLetter || $0.isNumber || $0 == "(" }) || words.count > 1 && ["I", "L", "l", "i"].contains(first) { words.removeFirst() }
                // Single figures after a word are fingers.
                while words.count > 1, let last = words.last, last.count == 1, last.first!.isNumber, "12345".contains(last) || words[0] == "Ped." { words.removeLast() }
                guard !words.isEmpty else { why = "no letters"; continue }
                guard words.contains(where: Self.isWhole) || words.count == 2 else { why = "a scrap"; continue }
                let text = words.joined(separator: " "), x = start.from, y = start.y
                // The line to which it stands nearest: above, between its staves, or below.
                func off(_ line: Int) -> Double { y < top(line, x) ? top(line, x) - y : max(0, y - top(line + 1, x) - 4 * gap(line + 1)) }
                guard let line = lines.min(by: { off($0) < off($1) }) else { continue }
                let isAbove = y < top(line, x), isBelow = y > top(line + 1, x) + 4 * gap(line + 1)
                guard x > self.start(line) - 6 * u, off(line) < (isAbove ? 9 : 7) * u, let at = time(line, x + u) else { why = "far from the notes"; continue }
                let begins = columns.filter { $0.line == line }.map(\.bar).min().map { $0 == 0 || sheet.bars[$0].time != nil || sheet.bars[$0 - 1].edge != nil } ?? false, isFirst = isAbove && begins && x < self.start(line) + 16 * u && text.first!.isUppercase
                // The name of the piece may stand below the page, too.
                if text.range(of: #"\b[Oo]p(us)?[.:]? ?\d"#, options: .regularExpression) != nil { why = "a name"; continue }
                // The heading of the page, over its first line: title, composer.
                if isAbove, !isFirst, line == lines[0], off(line) > 4.5 * u, !Sheet.Sign.isTempo(text) { why = "heading"; continue }
                let name = isFirst ? Sheet.Sign.isTempo(text) ? "tempo" : "movement" : Sheet.Sign.isJump(text) ? "jump" : isAbove && Sheet.Sign.isTempo(text) ? "tempo" : "words", place = isFirst ? (bar: columns.filter { $0.line == line }.map(\.bar).min()!, tick: 0) : at
                guard !(sheet.bars[place.bar].signs ?? []).contains(where: { $0.text == text }) else { why = "there already"; continue }
                sheet.bars[place.bar].signs = (sheet.bars[place.bar].signs ?? []) + [Sheet.Sign(name: name, staff: isBelow ? 1 : 0, tick: place.tick, text: text, isAbove: name == "words" ? isAbove ? true : isBelow ? false : nil : nil)]
                said.append("bar \(place.bar + 1): \"\(text)\"")
            }
        }
        said.append("\(count) places read for words\(dropped.isEmpty ? "" : ", taken for none: \(dropped.joined(separator: ", "))")")
    }
    /// For tools/check-picture: what was seen where, and what became of it.
    nonisolated(unsafe) static var traced: ((String) -> Void)?
    private static func trace(_ text: @autoclosure () -> String) { if let traced { traced(text()) } }
}

/// How a page lies in a picture: taken from above it may come on its side or upside down.
enum ScanTurn {
    /// What there is of staves in one position.
    struct Look: CustomStringConvertible {
        var staves = 0, clefs = 0, space = 0.0, isPale = false, edge = 0.0
        var isBlurred = false
        var description: String {
            (staves == 0 ? "no staff seen" : "\(staves) staves seen, \(clefs) with a clef, lines \(String(format: "%.1f", space)) points apart\(isPale ? ", pale" : "")")
                + (edge > 0 ? ", edges \(String(format: "%.1f", edge)) points wide" : "") + (isBlurred ? ": blurred" : "")
        }
    }

    /// The quarter turns to the right after which its clefs stand at the left.
    static func needed(_ picture: CGImage) -> (turns: Int, look: Look) {
        func look(_ turns: Int) -> Look {
            guard let own = turned(picture, turns, most: 2000).flatMap(ScanInk.init) else { return Look() }
            return Look(staves: own.staves.count, clefs: own.staves.count { staff in staff.clefs.contains { $0.x < staff.left + 0.3 * (staff.right - staff.left) } }, space: own.space * max(1, Double(max(picture.width, picture.height)) / 2000), isPale: own.isPale, edge: turns == 0 ? own.edge : 0, isBlurred: turns == 0 && own.isBlurred)
        }
        let own = look(0)
        if own.clefs > 0, 3 * own.clefs >= own.staves { return (0, own) }
        let best = (1...3).map { (turns: $0, seen: look($0)) }.max { ($0.seen.clefs, $0.seen.staves) < ($1.seen.clefs, $1.seen.staves) }!
        guard best.seen.clefs > own.clefs + 1, 3 * best.seen.clefs >= best.seen.staves else { return (0, own) }
        var seen = best.seen
        (seen.edge, seen.isBlurred) = (own.edge, own.isBlurred)
        return (best.turns, seen)
    }

    static func turned(_ picture: CGImage, _ turns: Int, most: Int? = nil) -> CGImage? {
        let scale = min(1, Double(most ?? .max) / Double(max(picture.width, picture.height))), (w, h) = (Double(picture.width) * scale, Double(picture.height) * scale), size = turns % 2 == 0 ? (w, h) : (h, w)
        guard let context = CGContext(data: nil, width: max(1, Int(size.0)), height: max(1, Int(size.1)), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.translateBy(x: size.0 / 2, y: size.1 / 2)
        context.rotate(by: -Double(turns) * .pi / 2)
        context.draw(picture, in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h))
        return context.makeImage()
    }
}

private extension Array {
    /// The first place where this no longer holds.
    func partitioned(_ holds: (Element) -> Bool) -> Int {
        var (low, high) = (0, count)
        while low < high { let middle = (low + high) / 2; if holds(self[middle]) { low = middle + 1 } else { high = middle } }
        return low
    }
}
