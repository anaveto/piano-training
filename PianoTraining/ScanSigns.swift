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
    /// The distance of the staff lines there.
    private let u: Double
    private let staves: [ScanInk.Staff]
    private(set) var sheet: Sheet
    /// The notes of one staff that begin together, from left to right on the page.
    private var columns: [Column] = []

    struct Column {
        let bar: Int, staff: Int, tick: Int, isGrace: Bool, line: Int
        var x: Double
        /// The heights of its highest and lowest head.
        let top: Double, bottom: Double
        let events: [(voice: Int, event: Int)], heads: [Double]
        var isSure = false
    }

    static func added(to sheet: Sheet, ink: ScanInk, picture: CGImage) -> Sheet {
        guard var own = ScanSigns(sheet, ink, picture) else { return sheet }
        own.slurs()
        own.hairpins()
        own.fingers()
        own.strokes()
        own.words()
        return own.sheet
    }

    private init?(_ sheet: Sheet, _ ink: ScanInk, _ picture: CGImage) {
        var page = ink.signs, black = ScanInk.Shape(ink.width, ink.height), scale = 1.0
        black.values = ink.fine.map(Float.init)
        while ink.space / scale > 14 { (page, black, scale) = (page.halved, black.halved, scale * 2) }
        (self.sheet, self.ink, self.picture, self.page, self.black, self.scale, u, staves) = (sheet, ink, picture, page, black, scale, ink.space / scale, ink.staves)
        soft = page.soft(max(0.6, 0.06 * u))
        guard staves.count > 1 else { return nil }
        findColumns()
        guard !columns.isEmpty else { return nil }
    }

    private func top(_ staff: Int, _ x: Double) -> Double { staves[staff].top(at: x * scale) / scale }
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
            func y(_ note: Note, _ height: Double, _ line: Int) -> Double { top(line + note.staff, note.spot.x) + 4 * u - height * u / 2 }
            let lines = staves.count % 2 == 0 ? Array(stride(from: 0, to: staves.count, by: 2)) : Array(0..<staves.count - 1)
            func off(_ line: Int) -> Double { ScanInk.median(notes.map { note in note.heights.map { abs(y(note, $0, line) - note.spot.y) }.min()! }) }
            guard let line = lines.filter({ $0 >= last }).min(by: { off($0) < off($1) }), off(line) < 5 * u else { continue }
            last = line
            var groups: [[Note]] = []
            for note in notes { if let i = groups.firstIndex(where: { $0[0].staff == note.staff && $0[0].tick == note.tick && $0[0].isGrace == note.isGrace && $0[0].order == note.order }) { groups[i].append(note) } else { groups.append([note]) } }
            for group in groups {
                let heads = group.flatMap { note in note.heights.map { y(note, $0, line) } }, isFar = heads.map { abs($0 - group[0].spot.y) }.min()! > 4 * u
                let ys = isFar ? group.map(\.spot.y).map(Double.init) : heads, found = place(ScanInk.median(group.map { Double($0.spot.x) }), ys, isGrace: group[0].isGrace)
                columns.append(Column(bar: number, staff: group[0].staff, tick: group[0].tick, isGrace: group[0].isGrace, line: line, x: found.x, top: ys.min()!, bottom: ys.max()!, events: group.map(\.place), heads: ys, isSure: found.isSure))
            }
        }
        columns.sort { ($0.line, $0.x) < ($1.line, $1.x) }
    }

    private lazy var heads = [1, 0.66].map { size in [UInt16(0xE0A4), 0xE0A3, 0xE0A2].compactMap { ScanInk.sign($0, space: u * size, edge: max(1, Int(0.25 * u * size)))?.soft(max(0.6, 0.08 * u)) } }

    /// The head nearest to where the reader saw it.
    private mutating func place(_ x: Double, _ ys: [Double], isGrace: Bool) -> (x: Double, isSure: Bool) {
        var best = (like: 0.0, x: x)
        for shape in heads[isGrace ? 1 : 0] {
            for y in ys {
                for at in Int(x - 2.2 * u)...Int(x + 2.2 * u) {
                    for down in -Int(0.35 * u)...Int(0.35 * u) {
                        let like = soft.likeness(of: shape, at - shape.width / 2, Int(y) + down - shape.height / 2) - 0.06 * abs(Double(at) - x) / u
                        if like > best.like { best = (like, Double(at)) }
                    }
                }
            }
        }
        return best.like > 0.5 ? (best.x, true) : (x, false)
    }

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
        let (w, h) = (page.width, page.height), most = max(3, Int((0.38 * u).rounded()))
        var ink = black.values.map { $0 >= 0.4 }
        for staff in staves where isOutside {
            for x in max(0, min(w, Int(staff.left / scale - 3 * u)))..<max(0, min(w, Int(staff.right / scale + 3 * u))) {
                let y = staff.top(at: Double(x) * scale) / scale
                for y in max(0, min(h, Int(y - 0.15 * u)))..<max(0, min(h, Int(y + 4.15 * u) + 1)) { ink[y * w + x] = false }
            }
        }
        var live: [Chain] = [], done: [Chain] = []
        for x in 0..<w {
            var runs: [(from: Int, to: Int)] = [], y = 0
            while y < h {
                if ink[y * w + x] { let from = y; while y < h, ink[y * w + x] { y += 1 }; if y - from <= most { runs.append((from, y)) } } else { y += 1 }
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

    // MARK: Hairpins

    /// Two lines that meet at one end.
    private mutating func hairpins() {
        let lines = joined(chains(isOutside: true), gap: 2.5, isStraight: true).filter { $0.length >= 1.2 * u && abs($0.to.y - $0.from.y) < 0.35 * $0.length }
        struct Pin { var from: Double, to: Double, y: Double, open: Double, close: Double }
        var pins: [Pin] = []
        for (i, a) in lines.enumerated() {
            for (j, b) in lines.enumerated() where i != j {
                let from = max(a.from.x, b.from.x), to = min(a.to.x, b.to.x)
                guard to - from >= 1.2 * u, to - from >= 0.5 * max(a.length, b.length) else { continue }
                let steps = 12, gaps = (0...steps).map { k -> Double in let x = from + (to - from) * Double(k) / Double(steps); return b.y(at: x) - a.y(at: x) }
                guard gaps.min()! > -0.1 * u, gaps.max()! < 2.6 * u, gaps.max()! > 0.3 * u else { continue }
                /// One half or the whole of it: the distance only grows, or only falls.
                func add(_ range: ClosedRange<Int>) {
                    let own = gaps[range], first = own.first!, last = own.last!, wide = (to - from) / Double(steps)
                    guard range.count > 2, abs(last - first) > 0.28 * u, min(first, last) < max(0.75 * u, 0.6 * max(first, last)) else { return }
                    let x0 = from + Double(range.lowerBound) * wide, x1 = from + Double(range.upperBound) * wide
                    guard x1 - x0 >= u else { return }
                    pins.append(Pin(from: x0, to: x1, y: (a.y(at: x0) + b.y(at: x1)) / 2, open: first, close: last))
                }
                let top = gaps.indices.max { gaps[$0] < gaps[$1] }!, low = gaps.indices.min { gaps[$0] < gaps[$1] }!
                if gaps[top] - max(gaps[0], gaps[steps]) > 0.25 * u { add(0...top); add(top...steps) } else if min(gaps[0], gaps[steps]) - gaps[low] > 0.25 * u { add(0...low); add(low...steps) } else { add(0...steps) }
            }
        }
        // The parts of one that a bar line cut.
        pins.sort { $0.from < $1.from }
        var out: [Pin] = []
        for pin in pins {
            if out.contains(where: { $0.from <= pin.from + 0.3 * u && pin.to <= $0.to + 0.3 * u && abs($0.y - pin.y) < 2 * u }) { continue }
            if let i = out.firstIndex(where: { old in
                (-0.5 * u...3 * u).contains(pin.from - old.to) && abs(old.y - pin.y) < u && (old.close > old.open) == (pin.close > pin.open) && abs(old.close + (old.close - old.open) / (old.to - old.from) * (pin.from - old.to) - pin.open) < 0.35 * u
            }) { (out[i].to, out[i].close) = (pin.to, pin.close) } else { out.append(pin) }
        }
        for bar in sheet.bars.indices where sheet.bars[bar].signs != nil { sheet.bars[bar].signs!.removeAll(where: \.isHairpin) }
        var number = 1
        for pin in out {
            // Between the staves of a line, or close above or below them.
            let middle = (pin.from + pin.to) / 2
            guard let line = Set(columns.map(\.line)).first(where: { line in top(line, middle) - 6 * u < pin.y && pin.y < top(line + 1, middle) + 9 * u && left(line) - u < pin.from && pin.to < right(line) + u }) ?? nil else { continue }
            guard let from = time(line, pin.from), let to = time(line, pin.to, isEnd: true), (from.bar, from.tick) < (to.bar, to.tick) else { continue }
            let staff = pin.y > top(line + 1, middle) + 4 * u ? 1 : 0
            sheet.bars[from.bar].signs = (sheet.bars[from.bar].signs ?? []) + [Sheet.Sign(name: pin.close > pin.open ? "crescendo" : "diminuendo", number: number, staff: staff, tick: from.tick)]
            sheet.bars[to.bar].signs = (sheet.bars[to.bar].signs ?? []) + [Sheet.Sign(name: "stop", number: number, staff: staff, tick: to.tick)]
            number = number % 6 + 1
        }
    }

    // MARK: Slurs

    private struct Arc { let staff: Int, from: Int?, to: Int?, line: Int, isUp: Bool }

    private mutating func slurs() {
        let long = 1.7 * u
        let strokes = joined(chains(isOutside: true), gap: 1.6, isStraight: false).filter { $0.length >= long }
        var arcs: [Arc] = []
        for stroke in strokes {
            let (high, isEven) = stroke.bulge
            guard isEven, abs(high) >= max(0.16 * u, 0.035 * stroke.length) else { continue }
            let arc = arc(stroke, isUp: high > 0)
            Self.trace("arc \(Int(stroke.from.x)),\(Int(stroke.from.y)) to \(Int(stroke.to.x)),\(Int(stroke.to.y)) high \(high) \(arc.map { a in "staff \(a.staff) \(a.from.map { "\(columns[$0].bar + 1):\(columns[$0].tick)" } ?? "open") to \(a.to.map { "\(columns[$0].bar + 1):\(columns[$0].tick)" } ?? "open")" } ?? "none")")
            if let arc { arcs.append(arc) }
        }
        // What the line before left open goes on here.
        var found: Set<[Int]> = []
        for (i, arc) in arcs.enumerated() {
            if let from = arc.from, let to = arc.to { found.insert([from, to]) } else if let from = arc.from {
                let lines = Set(columns.map(\.line)).sorted()
                guard let next = lines.first(where: { $0 > arc.line }) else { continue }
                if let rest = arcs.enumerated().first(where: { $0.offset != i && $0.element.from == nil && $0.element.line == next && $0.element.staff == arc.staff })?.element.to { found.insert([from, rest]) }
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
                /// It begins over its note or a little after it, and ends over it or a little before.
                func near(_ point: (x: Double, y: Double), isEnd: Bool) -> (cost: Double, at: Int)? {
                    own.compactMap { i -> (Double, Int)? in
                        let c = columns[i], down = isUp ? c.top - point.y : point.y - c.bottom, off = (isEnd ? point.x - c.x : c.x - point.x) / u, aside = off > 0 ? 2 * off : -off
                        guard abs(off) < 1.7, (-1.2 * u...8 * u).contains(down) else { return nil }
                        return (1.5 * aside + (down < 0 ? -2 : 0.3) * down / u, i)
                    }.min { $0.0 < $1.0 }
                }
                let isOpenRight = stroke.to.x > columns[last].x + 0.7 * u && stroke.to.x > right(line) - 4 * u, isOpenLeft = stroke.from.x < columns[first].x - 0.8 * u
                let from = isOpenLeft ? nil : near(stroke.from, isEnd: false), to = isOpenRight ? nil : near(stroke.to, isEnd: true)
                guard from != nil || isOpenLeft, to != nil || isOpenRight, from != nil || to != nil, from?.at != to?.at else { continue }
                let cost = ((from?.cost ?? to!.cost) + (to?.cost ?? from!.cost)) / 2
                if cost < best?.cost ?? 3.5 { best = (cost, Arc(staff: staff, from: from?.at, to: to?.at, line: line, isUp: isUp)) }
            }
        }
        return best?.arc
    }

    private mutating func write(_ found: Set<[Int]>) {
        // The reader's own, by the notes where they begin and end.
        var at: [[Int]: Int] = [:], open: [Int: [Int]] = [:], read: Set<[Int]> = []
        for (i, column) in columns.enumerated() { for own in column.events { at[[column.bar, own.voice, own.event]] = i } }
        for (b, bar) in sheet.bars.enumerated() {
            for (v, voice) in bar.voices.enumerated() {
                for (e, event) in voice.events.enumerated() {
                    let own = at[[b, v, e]] ?? -1
                    for _ in 0..<event.slurEnds { if let from = open[v]?.popLast(), from >= 0, own >= 0 { read.insert([from, own]) } }
                    for _ in 0..<event.slurBegins { open[v, default: []].append(own) }
                    sheet.bars[b].voices[v].events[e].slurBegins = 0
                    sheet.bars[b].voices[v].events[e].slurEnds = 0
                }
            }
        }
        let all = found.union(Self.keepsRead ? read.filter { own in columns[own[0]].isGrace && columns[own[0]].bar == columns[own[1]].bar && columns[own[0]].tick == columns[own[1]].tick || !found.contains { !columns[$0[0]].isGrace && $0[0] < own[1] && own[0] < $0[1] && columns[$0[0]].staff == columns[own[0]].staff } } : [])
        for own in all.sorted(by: { ($0[0], -$0[1]) < ($1[0], -$1[1]) }) {
            let (a, b) = (columns[own[0]], columns[own[1]])
            guard (a.bar, a.tick, a.isGrace ? 0 : 1) < (b.bar, b.tick, b.isGrace ? 0 : 1) else { continue }
            let end = b.events.first { one in a.events.contains { $0.voice == one.voice } } ?? b.events[0], begin = a.events.first { $0.voice == end.voice } ?? a.events[0]
            sheet.bars[a.bar].voices[begin.voice].events[begin.event].slurBegins += 1
            sheet.bars[b.bar].voices[end.voice].events[end.event].slurEnds += 1
        }
    }
    nonisolated(unsafe) static var keepsRead = true

    // MARK: Fingers

    /// What the figures 0 to 9 look like at 16 by 24 points, and how wide they are.
    private static let figures: [(digit: Int, values: [Float], wide: Double)] = {
        func drawn(_ font: CTFont, _ code: UInt16, _ digit: Int) -> (Int, [Float], Double)? {
            var character = code, glyph = CGGlyph()
            guard CTFontGetGlyphsForCharacters(font, &character, &glyph, 1), let path = CTFontCreatePathForGlyph(font, glyph, nil), let shape = ScanInk.drawn(path, scale: 90 / CTFontGetSize(font), edge: 0) else { return nil }
            return (digit, ScanInk.figure(shape, 16, 24), Double(shape.width) / Double(shape.height))
        }
        return ["TimesNewRomanPS-BoldMT", "TimesNewRomanPSMT", "Helvetica-Bold", "Baskerville-Bold", "Didot-Bold", "Georgia-Bold"].flatMap { name -> [(Int, [Float], Double)] in
            let font = CTFontCreateWithName(name as CFString, 90, nil)
            return (0...9).compactMap { drawn(font, UInt16(48 + $0), $0) }
        }
    }()

    private struct Digit { let digit: Int, like: Double, x: Double, y: Double, height: Double }

    /// Figures that stand alone.
    private func digits() -> [Digit] {
        let (w, h) = (page.width, page.height)
        var number = page.values.map { $0 >= 0.4 ? -1 : 0 }, out: [Digit] = []
        for start in number.indices where number[start] == -1 {
            var stack = [start], all: [Int] = [], (x0, x1, y0, y1) = (w, 0, h, 0)
            number[start] = 1
            while let i = stack.popLast() {
                all.append(i)
                let (x, y) = (i % w, i / w)
                (x0, x1, y0, y1) = (min(x0, x), max(x1, x + 1), min(y0, y), max(y1, y + 1))
                for b in max(0, y - 1)...min(h - 1, y + 1) { for a in max(0, x - 1)...min(w - 1, x + 1) where number[b * w + a] == -1 { number[b * w + a] = 1; stack.append(b * w + a) } }
            }
            let (wide, high) = (Double(x1 - x0), Double(y1 - y0))
            guard (0.75 * u...1.9 * u).contains(high), (0.25 * u...1.5 * u).contains(wide), Double(all.count) >= 0.12 * u * u else { continue }
            var shape = ScanInk.Shape(x1 - x0, y1 - y0)
            for i in all { shape.values[(i / w - y0) * shape.width + i % w - x0] = 1 }
            let own = ScanInk.figure(shape, 16, 24)
            var likes = [Double](repeating: -1, count: 10)
            for figure in Self.figures {
                var sum: Float = 0
                for i in own.indices { sum += own[i] * figure.values[i] }
                likes[figure.digit] = max(likes[figure.digit], Double(sum) - 0.5 * abs(Foundation.log(wide / high / figure.wide)))
            }
            let digit = likes.indices.max { likes[$0] < likes[$1] }!
            if likes[digit] >= 0.42 { out.append(Digit(digit: digit, like: likes[digit], x: Double(x0 + x1) / 2, y: Double(y0 + y1) / 2, height: high)) }
        }
        return out
    }

    private mutating func fingers() {
        let alone = digits(), clear = alone.filter { (1...5).contains($0.digit) && $0.like >= 0.6 }
        guard clear.count >= 4 else { return }
        let high = ScanInk.median(clear.map(\.height)), size = Int(high.rounded())
        // The figures as this page prints them, from the clear ones.
        var shapes: [Int: ScanInk.Shape] = [:]
        for digit in 1...5 {
            let own = clear.filter { $0.digit == digit && abs($0.height - high) < 0.18 * high + 1 }, wide = Int(((digit == 1 ? 0.5 : 0.62) * high).rounded()) + 2
            guard own.count >= 2 else { continue }
            var sum = ScanInk.Shape(wide, size + 4)
            for one in own { let part = soft.part(Int((one.x - Double(wide) / 2).rounded()), Int((one.y - Double(size + 4) / 2).rounded()), wide, size + 4); for i in sum.values.indices { sum.values[i] += part.values[i] / Float(own.count) } }
            shapes[digit] = sum
        }
        var found: [(digit: Digit, column: Int)] = []
        for one in alone where (1...5).contains(one.digit) && one.like >= 0.5 && abs(one.height - high) < 0.25 * high + 1 { if let column = column(of: one, isAlone: true) { found.append((one, column)) } }
        // Where one touches a slur or another figure it is looked for with the page's own shapes.
        for i in columns.indices {
            let c = columns[i], staff = index(c), over = min(c.top, top(staff, c.x)), under = max(c.bottom, top(staff, c.x) + 4 * u)
            for range in [over - 6.5 * u...over + 1.2 * u, under - 0.5 * u...under + 5 * u] {
                var best: [Digit] = []
                for (digit, shape) in shapes {
                    for y in stride(from: Int(range.lowerBound), through: Int(range.upperBound), by: 1) {
                        for x in Int(c.x - 0.8 * u)...Int(c.x + 0.8 * u) {
                            let like = soft.likeness(of: shape, x - shape.width / 2, y - shape.height / 2)
                            if like >= Self.least { best.append(Digit(digit: digit, like: like, x: Double(x), y: Double(y), height: high)) }
                        }
                    }
                }
                for one in best.sorted(by: { $0.like > $1.like }) where !found.contains(where: { abs($0.digit.x - one.x) < 0.8 * u && abs($0.digit.y - one.y) < 0.6 * high }) {
                    if let column = column(of: one, isAlone: false) { found.append((one, column)) }
                }
            }
        }
        for (i, own) in Dictionary(grouping: found, by: \.column) {
            // High figures belong to high notes.
            let c = columns[i], fingers = own.map(\.digit).sorted { $0.y > $1.y }
            var places = c.events.flatMap { one in sheet.bars[c.bar].voices[one.voice].events[one.event].pitches.indices.map { (one.voice, one.event, $0) } }
            func step(_ p: (Int, Int, Int)) -> Int { sheet.bars[c.bar].voices[p.0].events[p.1].pitches[p.2].step }
            places.sort { step($0) < step($1) }
            if fingers.count < places.count, fingers.allSatisfy({ $0.y < c.top }) { places.removeFirst(places.count - fingers.count) }
            for (one, p) in zip(fingers, places) { sheet.bars[c.bar].voices[p.0].events[p.1].pitches[p.2].finger = String(one.digit) }
            // The reader had taken it for one of these.
            for one in c.events { sheet.bars[c.bar].voices[one.voice].events[one.event].marks.subtract(["staccatissimo", "strong-accent", "breath-mark"]) }
        }
    }
    nonisolated(unsafe) static var least = 0.78

    /// The note to which a figure belongs: it stands above or below it, or close before a chord.
    private func column(of one: Digit, isAlone: Bool) -> Int? {
        var best: (cost: Double, at: Int)?
        for (i, c) in columns.enumerated() {
            let staff = index(c), over = min(c.top, top(staff, c.x)), under = max(c.bottom, top(staff, c.x) + 4 * u), aside = abs(one.x - c.x) / u
            guard aside < 1.1 else { continue }
            let far = one.y < c.top - 0.8 * u ? c.top - one.y : one.y > c.bottom + 0.8 * u ? one.y - c.bottom : .infinity
            // Deep in a staff there are none.
            guard far < 9 * u, one.y < over + 0.9 * u && one.y > over - 7 * u || one.y > under - 0.4 * u && one.y < under + 6 * u else { continue }
            let cost = 1.5 * aside + 0.35 * far / u
            if cost < best?.cost ?? .infinity { best = (cost, i) }
        }
        return best?.at
    }

    // MARK: The stroke of a grace note

    /// Each single small note is laid against the font's two kinds.
    private mutating func strokes() {
        let kinds = [(UInt16(0xE560), UInt16(0xE562)), (0xE561, 0xE563)]
        let shapes = [0.85, 0.95, 1.05, 1.15].flatMap { size in kinds.compactMap { with, without -> (ScanInk.Shape, ScanInk.Shape)? in
            guard let a = ScanInk.sign(with, space: u * size, edge: 1), let b = ScanInk.sign(without, space: u * size, edge: 1) else { return nil }
            return (a.soft(max(0.6, 0.06 * u)), b.soft(max(0.6, 0.06 * u)))
        } }
        for c in columns where c.isGrace && c.events.count == 1 && columns.count(where: { $0.isGrace && $0.bar == c.bar && $0.staff == c.staff && $0.tick == c.tick }) == 1 {
            func best(_ shape: ScanInk.Shape) -> Double {
                var out = 0.0
                for y in Int(c.top - 0.5 * u)...Int(c.top + 0.5 * u) { for x in Int(c.x - 1.6 * u)...Int(c.x + 0.6 * u) { out = max(out, soft.likeness(of: shape, x, y - Int(shape.line))) } }
                return out
            }
            let with = shapes.map { best($0.0) }.max() ?? 0, without = shapes.map { best($0.1) }.max() ?? 0
            Self.trace("grace bar \(c.bar + 1) \(c.tick) with \(with) without \(without)")
            if with > without, with > 0.4 { sheet.bars[c.bar].voices[c.events[0].voice].events[c.events[0].event].marks.insert("slash") }
        }
    }

    // MARK: Words

    /// As they are printed, with their dot. What is read is one of these, a letter or two aside.
    private static let known = ["cresc.", "crescendo", "decresc.", "decrescendo", "dim.", "dimin.", "diminuendo", "dolce", "dolcissimo", "poco", "a", "più", "meno", "molto", "sempre", "simile", "sim.", "legato", "leggiero", "leggero", "legg.", "staccato", "stacc.", "marcato", "marc.", "tenuto", "ten.", "sostenuto", "sost.", "cantabile", "espressivo", "espress.", "espr.", "con", "senza", "Ped.", "pedale", "tranquillo", "agitato", "animato", "mosso", "rit.", "ritard.", "ritardando", "ritenuto", "riten.", "rall.", "rallentando", "accel.", "accelerando", "string.", "stringendo", "allargando", "allarg.", "calando", "morendo", "smorz.", "smorzando", "perdendosi", "tempo", "rubato", "sotto", "mezza", "voce", "subito", "sub.", "grazioso", "scherzando", "semplice", "pesante", "brillante", "ma", "non", "troppo", "e", "ed", "mano", "destra", "sinistra", "m.d.", "m.s.", "una", "tre", "corda", "corde", "loco", "Fine", "D.C.", "D.S.", "al", "fine", "delicato", "risoluto", "maestoso", "giocoso", "appassionato", "teneramente", "ben", "il", "la", "melodia", "basso", "canto"]
    private static func plain(_ word: String) -> [Character] { Array(word.lowercased().filter(\.isLetter)) }
    private static func word(_ read: String) -> String? {
        let own = plain(read)
        guard !own.isEmpty else { return nil }
        /// How many letters differ, are too many or missing.
        func off(_ other: [Character]) -> Int {
            var row = Array(0...other.count)
            for (i, a) in own.enumerated() { var last = row[0]; row[0] = i + 1; for (j, b) in other.enumerated() { let now = min(last + (a == b ? 0 : 1), row[j] + 1, row[j + 1] + 1); (last, row[j + 1]) = (row[j + 1], now) } }
            return row[other.count]
        }
        let best = known.map { ($0, off(plain($0))) }.min { $0.1 < $1.1 }!
        return best.1 <= (own.count > 6 ? 2 : own.count > 3 ? 1 : 0) ? best.0 : nil
    }

    private struct Text { var text: String, from: Double, to: Double, y: Double, sure: Double }

    /// The system's reading of one part of the picture, enlarged.
    private func texts(_ part: CGRect) -> [Text] {
        let part = part.intersection(CGRect(x: 0, y: 0, width: picture.width, height: picture.height)).integral, size = max(1, 32 / ink.space)
        guard part.width > 20, part.height > 8, let own = picture.cropping(to: part),
              let context = CGContext(data: nil, width: Int(part.width * size) + 40, height: Int(part.height * size) + 40, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return [] }
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
        context.interpolationQuality = .high
        context.draw(own, in: CGRect(x: 20, y: 20, width: part.width * size, height: part.height * size))
        guard let image = context.makeImage() else { return [] }
        let request = VNRecognizeTextRequest()
        (request.recognitionLevel, request.usesLanguageCorrection, request.recognitionLanguages, request.customWords) = (.accurate, true, ["it-IT", "en-US"], Self.known)
        try? VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).flatMap { result -> [Text] in
            guard let best = result.topCandidates(1).first else { return [] }
            return best.string.split(separator: " ").compactMap { word in
                guard let box = (try? best.boundingBox(for: word.startIndex..<word.endIndex))?.boundingBox else { return nil }
                func x(_ at: CGFloat) -> Double { (Double(at) * Double(image.width) - 20) / size + part.minX }
                return Text(text: String(word), from: x(box.minX) / scale, to: x(box.maxX) / scale, y: ((1 - Double(box.midY)) * Double(image.height) - 20) / size / scale + part.minY / scale, sure: Double(best.confidence))
            }
        }
    }

    private mutating func words() {
        let space = ink.space
        for line in Set(columns.map(\.line)).sorted() {
            let (upper, lower) = (staves[line], staves[line + 1]), ends = [upper.left, upper.right]
            let from = ends.map { upper.top(at: $0) }.min()! + 4.1 * space, to = ends.map { lower.top(at: $0) }.max()! + 0.2 * space
            var found: [Text] = []
            for x in stride(from: upper.left, to: upper.right, by: 20 * space) {
                for text in texts(CGRect(x: x, y: from, width: 27 * space, height: to - from)) {
                    Self.trace("text line \(line) \(text)")
                    if let word = Self.word(text.text), !found.contains(where: { $0.from < text.to && text.from < $0.to }) { found.append(Text(text: word, from: text.from, to: text.to, y: text.y, sure: text.sure)) }
                }
            }
            var signs: [(bar: Int, tick: Int, text: Text)] = []
            for text in found.sorted(by: { $0.from < $1.from }) {
                guard let at = time(line, text.from) else { continue }
                if let last = signs.last, last.bar == at.bar, text.from - last.text.to < 4.5 * u, abs(text.y - last.text.y) < u {
                    (signs[signs.count - 1].text.text, signs[signs.count - 1].text.to) = (last.text.text + " " + text.text, text.to)
                } else { signs.append((at.bar, at.tick, text)) }
            }
            for sign in signs where sign.text.text.count > 2 && !(sheet.bars[sign.bar].signs ?? []).contains(where: { $0.name == "words" && $0.text == sign.text.text }) {
                sheet.bars[sign.bar].signs = (sheet.bars[sign.bar].signs ?? []) + [Sheet.Sign(name: "words", staff: 0, tick: sign.tick, text: sign.text.text)]
            }
            // Above the first notes of a movement stands its name or its tempo.
            guard let first = columns.filter({ $0.line == line }).map(\.bar).min(), first == 0 || sheet.bars[first].time != nil || sheet.bars[first - 1].edge != nil else { continue }
            let over = upper.top(at: upper.left), names = texts(CGRect(x: upper.left - space, y: over - 8 * space, width: 30 * space, height: 7.6 * space)).filter { $0.text.count(where: \.isLetter) > 2 }.sorted { $0.from < $1.from }
            names.forEach { Self.trace("name line \(line) \($0)") }
            guard let start = names.first, start.sure > 0.4, start.text.first!.isUppercase, start.from < upper.left / scale + 12 * u, !(sheet.bars[first].signs ?? []).contains(where: { $0.name == "tempo" }) else { continue }
            var name = [start]
            for text in names.dropFirst() where abs(text.y - start.y) < 0.8 * u && text.from - name.last!.to < 2 * u { name.append(text) }
            sheet.bars[first].signs = (sheet.bars[first].signs ?? []) + [Sheet.Sign(name: "tempo", staff: 0, tick: 0, text: name.map(\.text).joined(separator: " "))]
        }
    }
    nonisolated(unsafe) static var trace: (String) -> Void = { _ in }
}

private extension Array {
    /// The first place where this no longer holds.
    func partitioned(_ holds: (Element) -> Bool) -> Int {
        var (low, high) = (0, count)
        while low < high { let middle = (low + high) / 2; if holds(self[middle]) { low = middle + 1 } else { high = middle } }
        return low
    }
}
