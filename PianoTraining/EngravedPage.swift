import CoreGraphics
import Foundation

/// The notes of a page that a program for notes made: read from what it drew, so nothing is guessed from a picture.
/// Lengths follow from heads, flags, beams and dots, times from the columns; a bar that does not come out even is named in `doubts`.
struct EngravedPage {
    /// Five lines. Places on it count from the top line, one for each line and each space: 8 is the lowest line.
    struct Staff {
        var top: Double, gap: Double, left: Double, right: Double
        var bottom: Double { top + 4 * gap }
        func place(_ y: Double) -> Double { (y - top) / gap * 2 }
        func y(_ place: Double) -> Double { top + place * gap / 2 }
    }
    /// Words on the page, one line of one size.
    struct Line { var text: String, font: String, size: Double, left: Double, right: Double, y: Double }
    /// Staves that sound together, from the left edge to the right one.
    struct System {
        var staves: [Staff], bars: [Sheet.Bar] = []
        /// Its key and metre where they are written at its beginning.
        var sharps = 0, time: Sheet.Time?
        /// Where each bar begins and ends on the page.
        var edges: [(from: Double, to: Double)] = []
        /// It ends with the thick line that closes a piece.
        var isLast = false
        /// What each bar's columns are: where they stand and when they sound.
        var columns: [[(x: Double, tick: Int)]] = []
        var doubts: [(bar: Int, text: String)] = []
        /// It has what is not read here: more than two staves, a clef for another octave, a metre in signs that are not known.
        var isStrange = false
        /// The page of the file that it stands on, counted from 0.
        var page = 0
        /// Ties that go on at the end of the line, and those that come from the line before: staff and step.
        var goesOn: [(staff: Int, step: Int)] = [], comes: [(staff: Int, step: Int)] = []
        /// Slurs that do the same.
        var slursOut: [(id: Int, isUp: Bool)] = [], slursIn: [(id: Int, isUp: Bool)] = []
        var top: Double { staves[0].top }
        var bottom: Double { staves[staves.count - 1].bottom }
    }

    let ink: EngravedInk
    private(set) var systems: [System] = [], lines: [Line] = []

    init(_ page: CGPDFPage) { self.init(EngravedInk(page)) }
    init(_ ink: EngravedInk) {
        self.ink = ink
        lines = Self.lines(ink)
        let groups = Self.groups(Self.staves(ink), ink)
        for (index, staves) in groups.enumerated() {
            var reader = Reader(ink, staves, before: systems.last)
            // What stands between two systems belongs to the nearer one.
            if index > 0 { reader.reach.from = (groups[index - 1].last!.bottom + staves[0].top) / 2 }
            if index + 1 < groups.count { reader.reach.to = (staves.last!.bottom + groups[index + 1][0].top) / 2 }
            systems.append(reader.system())
        }
    }

    /// Systems as one piece.
    /// `keepsPlaces`: each note says where on its page it stands.
    static func sheet(_ systems: [System], keepsPlaces: Bool = false) -> Sheet {
        var out = Sheet()
        var time: Sheet.Time?, sharps: Int?, clefs = [Sheet.Clef.treble, .bass]
        for (number, system) in systems.enumerated() {
            // The numbers of slurs hold for one line: one over its end gets that of its beginning.
            var names: [Int: Int] = [:]
            var open = number > 0 ? systems[number - 1].slursOut : []
            for slur in system.slursIn { names[slur.id] = open.firstIndex { $0.isUp == slur.isUp }.map { open.remove(at: $0).id + (number - 1) * 1_000_000 } ?? 0 }
            let next = number + 1 < systems.count ? systems[number + 1].slursIn : []
            for isUp in [true, false] { for slur in system.slursOut.filter({ $0.isUp == isUp }).dropFirst(next.count { $0.isUp == isUp }) { names[slur.id] = 0 } }
            for (index, var bar) in system.bars.enumerated() {
                if !keepsPlaces { for voice in bar.voices.indices { for event in bar.voices[voice].events.indices { bar.voices[voice].events[event].spot = nil } } }
                for voice in bar.voices.indices {
                    for event in bar.voices[voice].events.indices where bar.voices[voice].events[event].slurs != nil {
                        let own = bar.voices[voice].events[event].slurs!.compactMap { slur in names[slur.id] == 0 ? nil : Sheet.SlurEnd(id: names[slur.id] ?? slur.id + number * 1_000_000, begins: slur.begins) }
                        bar.voices[voice].events[event].slurs = own.isEmpty ? nil : own
                    }
                }
                // A tie over the end of a line: a sharp or flat before it holds for the note behind it.
                let next = number + 1 < systems.count ? systems[number + 1].comes : [], before = number > 0 ? systems[number - 1].goesOn : []
                for voice in bar.voices.indices {
                    if index == system.bars.count - 1, let last = bar.voices[voice].events.lastIndex(where: { !$0.pitches.isEmpty }) {
                        for pitch in bar.voices[voice].events[last].pitches.indices where bar.voices[voice].events[last].pitches[pitch].isTied {
                            let step = bar.voices[voice].events[last].pitches[pitch].step
                            if system.goesOn.contains(where: { $0.step == step }), !next.contains(where: { $0.step == step }) { bar.voices[voice].events[last].pitches[pitch].isTied = false }
                        }
                    }
                    if index == 0, let held = out.bars.last, let first = bar.voices[voice].events.firstIndex(where: { !$0.pitches.isEmpty }) {
                        for pitch in bar.voices[voice].events[first].pitches.indices {
                            let own = bar.voices[voice].events[first].pitches[pitch]
                            guard before.contains(where: { $0.step == own.step }), let old = held.voices.compactMap({ $0.events.last?.pitches.first { $0.step == own.step && $0.isTied } }).first else { continue }
                            bar.voices[voice].events[first].pitches[pitch].alter = old.alter
                        }
                    }
                }
                if index == 0 {
                    if system.sharps != sharps { bar.sharps = system.sharps }
                    if let own = system.time, own != time { bar.time = own }
                }
                sharps = bar.sharps ?? sharps
                time = bar.time ?? time
                // A clef is written again on each line: only a change counts.
                bar.clefs = bar.clefs.sorted { $0.tick < $1.tick }.filter { clef in
                    guard let place = clefs.firstIndex(where: { $0.staff == clef.staff }) else { return false }
                    defer { clefs[place] = clef }
                    return (clefs[place].sign, clefs[place].line) != (clef.sign, clef.line)
                }
                let whole = (time ?? Sheet.Time()).ticks, own = Self.ticks(bar)
                if own != whole { bar.ticks = own }
                out.bars.append(bar)
            }
        }
        if !out.bars.isEmpty {
            out.bars[0].time = out.bars[0].time ?? Sheet.Time()
            out.bars[0].sharps = out.bars[0].sharps ?? 0
        }
        return out
    }
    static func ticks(_ bar: Sheet.Bar) -> Int {
        bar.voices.map { Int($0.events.reduce(0.0) { $0 + ($1.isGrace ? 0 : $1.gap.map(Double.init) ?? $1.length.ticks) }.rounded()) }.max() ?? 0
    }

    // MARK: Lines of the staff

    private static func staves(_ ink: EngravedInk) -> [Staff] {
        // Lines that are drawn bar by bar become one.
        var levels: [(y: Double, left: Double, right: Double)] = []
        for line in ink.strokes.filter({ $0.isLevel && $0.width < 2 }).sorted(by: { ($0.from.y, $0.left) < ($1.from.y, $1.left) }) {
            if let last = levels.indices.last, abs(levels[last].y - line.from.y) < 0.06, line.left < levels[last].right + 0.6 { levels[last].right = max(levels[last].right, line.right) } else { levels.append((line.from.y, line.left, line.right)) }
        }
        let long = levels.filter { $0.right - $0.left > 30 }
        var out: [Staff] = [], used: Set<Int> = []
        for first in long.indices where !used.contains(first) {
            for second in long.indices where second > first && !used.contains(second) {
                let gap = long[second].y - long[first].y
                guard (2.0...15).contains(gap), abs(long[second].left - long[first].left) < gap, abs(long[second].right - long[first].right) < gap else { continue }
                let rest = (2...4).map { step in long.indices.first { !used.contains($0) && abs(long[$0].y - long[first].y - Double(step) * gap) < 0.06 * gap && abs(long[$0].left - long[first].left) < gap && abs(long[$0].right - long[first].right) < gap } }
                guard rest.allSatisfy({ $0 != nil }), let last = rest[2] else { continue }
                used.formUnion([first, second] + rest.compactMap { $0 })
                out.append(Staff(top: long[first].y, gap: (long[last].y - long[first].y) / 4, left: long[first].left, right: long[first].right))
                break
            }
        }
        return out.sorted { ($0.top, $0.left) < ($1.top, $1.left) }
    }

    /// Staves that one line at their left edge holds together.
    private static func groups(_ staves: [Staff], _ ink: EngravedInk) -> [[Staff]] {
        var out: [[Staff]] = []
        for staff in staves {
            // The line may be drawn in one piece for each staff.
            var lines: [(top: Double, bottom: Double, x: Double)] = []
            for line in ink.strokes.filter({ $0.isUpright && abs($0.from.x - staff.left) < 2 * staff.gap }).sorted(by: { $0.top < $1.top }) {
                if let own = lines.lastIndex(where: { abs($0.x - line.from.x) < 0.3 && line.top < $0.bottom + 0.5 }) { lines[own].bottom = max(lines[own].bottom, line.bottom) } else { lines.append((line.top, line.bottom, line.from.x)) }
            }
            let isJoined = out.last?.last.map { above in lines.contains { $0.top < above.bottom && $0.bottom > staff.top + staff.gap && $0.top > above.top - 12 * above.gap } } ?? false
            if isJoined { out[out.count - 1].append(staff) } else { out.append([staff]) }
        }
        return out
    }

    private static func lines(_ ink: EngravedInk) -> [Line] {
        var out: [Line] = []
        for glyph in ink.glyphs where glyph.sign == nil {
            if let last = out.indices.last, abs(out[last].y - glyph.y) < 0.45 * glyph.size, glyph.x > out[last].right - 0.3 * glyph.size, glyph.x < out[last].right + 0.6 * glyph.size {
                if glyph.x > out[last].right + 0.2 * glyph.size, !out[last].text.hasSuffix(" ") { out[last].text += " " }
                out[last].text += glyph.text
                out[last].right = glyph.x + glyph.width
            } else { out.append(Line(text: glyph.text, font: glyph.font, size: glyph.size, left: glyph.x, right: glyph.x + glyph.width, y: glyph.y)) }
        }
        return out.filter { !$0.text.allSatisfy(\.isWhitespace) }.sorted { ($0.y, $0.left) < ($1.y, $1.left) }
    }

    // MARK: One system

    private struct Reader {
        struct Head { var glyph: EngravedInk.Glyph, staff: Int, place: Int, kind: Int, alter: Int? = nil, stems: [Int] = [], finger: String? = nil, isBelow: Bool? = nil }
        struct Stem { var stroke: EngravedInk.Stroke, isUp: Bool, heads: [Int] = [], beams = 0 }
        /// Notes on one stem, a note without one, or a rest.
        struct Item {
            var heads: [Int], rest: EngravedInk.Glyph?, staff: Int, x: Double, isUp: Bool?, type: Int, dots: Int, place: Double, isGrace: Bool, marks: Set<String> = []
            var start = 0, at = 0, bar = 0, isBar = false, slurs: [Sheet.SlurEnd] = []
            /// Of a triplet or the like: so many in the time of so many, and how long this one is, so that all of them come out even.
            var actual = 1, normal = 1, own: Int?
            var ticks: Int { own ?? plain }
            var plain: Int { isBar ? 0 : 1920 / max(1, type) * ((2 << dots) - 1) / (1 << dots) / (type == 0 ? 1 : 1) * (type == 0 ? 2 : 1) }
        }
        let ink: EngravedInk, staves: [Staff], before: System?
        let gap: Double
        var out: System
        /// The signs, lines and areas near this system.
        var glyphs: [EngravedInk.Glyph] = [], uprights: [EngravedInk.Stroke] = [], ledgers: [EngravedInk.Stroke] = [], beams: [[CGPoint]] = [], arcs: [(from: CGPoint, to: CGPoint, isUp: Bool)] = []

        init(_ ink: EngravedInk, _ staves: [Staff], before: System?) {
            (self.ink, self.staves, self.before, out) = (ink, staves, before, System(staves: staves))
            gap = staves[0].gap
            let top = staves[0].top - 14 * gap, bottom = staves[staves.count - 1].bottom + 14 * gap
            func isNear(_ y: Double) -> Bool { y > top && y < bottom }
            glyphs = ink.glyphs.filter { isNear($0.y) }.map { glyph in
                // The digits of a font for notes are also those of fingers, which are smaller.
                guard case .digit(let own)? = glyph.sign, glyph.size < 3 * staves[0].gap else { return glyph }
                var out = glyph
                (out.sign, out.text) = (nil, "\(own)")
                return out
            }
            uprights = ink.strokes.filter { $0.isUpright && $0.bottom > top && $0.top < bottom }
            ledgers = ink.strokes.filter { $0.isLevel && isNear($0.from.y) && $0.right - $0.left < 6 * gap && $0.width < 0.35 * gap }
            // A beam is as thick as half a space; the ground of the page is an area, too.
            beams = ink.shapes.filter { shape in
                let box = shape.box, end = shape.points.filter { $0.x < box.minX + 0.1 * box.width }.map(\.y)
                return shape.isFilled && !shape.isCurved && isNear(box.midY) && box.width > 0.6 * gap && end.max()! - end.min()! < 1.1 * gap
            }.map(\.points)
                + ink.strokes.filter { !$0.isUpright && $0.width > 0.35 * gap && isNear($0.from.y) && $0.right - $0.left > 0.6 * gap }.map { line in
                    [CGPoint(x: line.from.x, y: line.from.y - line.width / 2), CGPoint(x: line.to.x, y: line.to.y - line.width / 2), CGPoint(x: line.to.x, y: line.to.y + line.width / 2), CGPoint(x: line.from.x, y: line.from.y + line.width / 2)]
                }
            let curves = ink.shapes.filter { $0.isCurved && isNear($0.box.midY) && $0.box.width > gap && $0.box.width > $0.box.height && $0.points.count >= 4 }
            for curve in curves where curve.isFilled || !curves.contains(where: { $0.isFilled && abs($0.points[0].x - curve.points[0].x) < 0.3 && abs($0.points[0].y - curve.points[0].y) < 0.3 }) {
                let ends = curve.points.sorted { $0.x < $1.x }, box = curve.box
                let from = ends[0], to = ends[ends.count - 1]
                arcs.append((from, to, box.minY < min(from.y, to.y) - 0.1))
            }
        }

        // MARK: Bars

        /// A bar line, single or of several strokes, and what its dots say.
        struct Edge { var from: Double, to: Double, isDouble = false, isThick = false, closes = false, opens = false }

        private func edges() -> [Edge] {
            let left = staves[0].left, right = staves[0].right
            var lines: [(x: Double, width: Double)] = []
            for line in uprights where line.from.x > left + gap && line.from.x < right + gap {
                let covers = staves.allSatisfy { staff in
                    uprights.contains { own in abs(own.from.x - line.from.x) < 0.05 * gap && own.top < staff.top + 0.08 * gap && own.bottom > staff.bottom - 0.08 * gap && staves.contains { abs($0.top - own.top) < 0.08 * gap } }
                }
                guard covers, staves.count > 1 || !heads.contains(where: { isAt(line, $0) }) else { continue }
                if !lines.contains(where: { abs($0.x - line.from.x) < 0.05 * gap }) { lines.append((line.from.x, line.width)) }
            }
            lines.sort { $0.x < $1.x }
            var out: [Edge] = []
            for line in lines {
                let isThick = line.width > 0.4 * gap
                if let last = out.indices.last, line.x - out[last].to < 1.3 * gap { (out[last].to, out[last].isDouble, out[last].isThick) = (line.x, true, out[last].isThick || isThick) } else { out.append(Edge(from: line.x, to: line.x, isThick: isThick)) }
            }
            let dots = glyphs.filter { glyph in isDot(glyph) && [3.0, 5].contains { abs(staves[0].place(glyph.y) - $0) < 0.3 } }
            for index in out.indices {
                let pairs = { (from: Double, to: Double) in Set(dots.filter { $0.x > from && $0.x < to }.map { staves[0].place($0.y).rounded() }).count == 2 }
                // Only a line of several strokes has the dots of a repeat; others are those of notes.
                if out[index].isDouble || out[index].isThick {
                    out[index].closes = pairs(out[index].from - 1.8 * gap, out[index].from)
                    out[index].opens = pairs(out[index].to, out[index].to + 1.8 * gap)
                }
            }
            return out
        }
        private func isDot(_ glyph: EngravedInk.Glyph) -> Bool { glyph.sign == .dot }
        /// The two dots of a repeat stand in the same two spaces of every staff.
        private mutating func findRepeats() {
            let all = glyphs.filter(isDot)
            repeats = all.map(\.x).filter { x in staves.allSatisfy { staff in [3.0, 5].allSatisfy { place in all.contains { abs($0.x - x) < 0.1 * gap && abs(staff.place($0.y) - place) < 0.2 } } } }
        }

        // MARK: Heads and stems

        var heads: [Head] = [], stems: [Stem] = [], items: [Item] = [], repeats: [Double] = []
        /// How large most heads are; grace notes are smaller.
        private var usual = 1.0
        /// How far a line stands from the left edge of a head, in widths of a space; those of a small note are narrower.
        private func off(_ x: Double, _ head: Head) -> Double { (x - head.glyph.x) / (gap * min(1, head.glyph.size / usual)) }
        private func isAt(_ stem: EngravedInk.Stroke, _ head: Head) -> Bool {
            let off = off(stem.from.x, head)
            return ((-0.25...0.4).contains(off) || (0.95...1.75).contains(off)) && head.glyph.y > stem.top - 0.6 * gap && head.glyph.y < stem.bottom + 0.6 * gap
        }

        /// The staff of a sign between two staves is the one whose ledger lines lead to it.
        private func place(_ glyph: EngravedInk.Glyph) -> (staff: Int, place: Int) {
            let all = staves.enumerated().map { number, staff -> (staff: Int, place: Int, cost: Double) in
                let exact = staff.place(glyph.y), place = Int(exact.rounded()), beyond = place < 0 ? -place : max(0, place - 8)
                var missing = 0.0
                for step in stride(from: 2, through: beyond, by: 2) {
                    let y = staff.y(Double(place < 0 ? -step : 8 + step))
                    if !ledgers.contains(where: { abs($0.from.y - y) < 0.15 * gap && $0.left < glyph.x + 0.9 * gap && $0.right > glyph.x + 0.5 * gap }) { missing += 1 }
                }
                return (number, place, 10 * missing + 5 * abs(exact - Double(place)) + 0.1 * Double(beyond))
            }
            let best = all.min { $0.cost < $1.cost }!
            return (best.staff, best.place)
        }

        private mutating func findHeads() {
            for glyph in glyphs {
                guard case .head(let kind)? = glyph.sign else { continue }
                let own = place(glyph), staff = staves[own.staff]
                // One of the system above or below.
                guard glyph.y > staff.top - 8 * gap, glyph.y < staff.bottom + 8 * gap, isOwn(glyph.y) else { continue }
                heads.append(Head(glyph: glyph, staff: own.staff, place: own.place, kind: kind))
            }
            heads.sort { ($0.glyph.x, $0.glyph.y) < ($1.glyph.x, $1.glyph.y) }
            usual = heads.map(\.glyph.size).sorted().dropFirst(heads.count / 2).first ?? 1
        }
        /// Nearer to this system than to any other on the page.
        private func isOwn(_ y: Double) -> Bool { y >= reach.from && y <= reach.to }
        var reach = (from: -Double.infinity, to: Double.infinity)

        private mutating func findStems() {
            let bars = Set(edges().flatMap { [$0.from, $0.to] })
            for line in uprights where !bars.contains(line.from.x) && line.bottom - line.top > 1.2 * gap && line.width < 0.4 * gap {
                // A bracket that shows what one hand takes has hooks and no head.
                let foot = heads.indices.first { let off = off(line.from.x, heads[$0]); return (0.95...1.75).contains(off) && abs(line.bottom - heads[$0].glyph.y) < 0.45 * gap }
                let head = heads.indices.first { let off = off(line.from.x, heads[$0]); return (-0.25...0.4).contains(off) && abs(line.top - heads[$0].glyph.y) < 0.45 * gap }
                guard (foot == nil) != (head == nil) else {
                    if foot != nil { stems.append(Stem(stroke: line, isUp: true)); stems.append(Stem(stroke: line, isUp: false)) }
                    continue
                }
                stems.append(Stem(stroke: line, isUp: foot != nil))
            }
            // Each head on the side where its stem is; those on the other side stand a second away from one that is.
            for index in stems.indices {
                for head in heads.indices where isAt(stems[index].stroke, heads[head]) {
                    let off = off(stems[index].stroke.from.x, heads[head])
                    if stems[index].isUp ? off > 0.9 : off < 0.5 { stems[index].heads.append(head); heads[head].stems.append(index) }
                }
            }
            for index in stems.indices {
                for head in heads.indices where heads[head].stems.isEmpty && heads[head].kind > 1 && isAt(stems[index].stroke, heads[head]) {
                    if stems[index].heads.contains(where: { abs(heads[$0].glyph.y - heads[head].glyph.y) < 0.7 * gap }) { stems[index].heads.append(head); heads[head].stems.append(index) }
                }
            }
            // Two heads on one place are one of each voice: each stem has the one that stands right for it.
            var spare: Set<Int> = []
            for first in heads.indices {
                guard let second = heads.indices.first(where: { $0 > first && heads[$0].place == heads[first].place && heads[$0].staff == heads[first].staff && abs(heads[$0].glyph.x - heads[first].glyph.x) < 1.95 * gap }) else { continue }
                let own = stems.indices.filter { stems[$0].heads.contains(first) || stems[$0].heads.contains(second) }, gap = gap, kept = (stems, heads)
                func off(_ stem: Int, _ head: Int) -> Double { abs((kept.0[stem].stroke.from.x - kept.1[head].glyph.x) / gap - (kept.0[stem].isUp ? 1.4 : 0.09)) }
                guard own.count == 2 else {
                    if own.count == 1 {
                        let far = off(own[0], first) > off(own[0], second) ? first : second
                        stems[own[0]].heads.removeAll { $0 == far }
                        if heads[first].kind == heads[second].kind { spare.insert(far) }
                    }
                    continue
                }
                let isStraight = off(own[0], first) + off(own[1], second) <= off(own[0], second) + off(own[1], first)
                stems[own[0]].heads = stems[own[0]].heads.filter { $0 != first && $0 != second } + [isStraight ? first : second]
                stems[own[1]].heads = stems[own[1]].heads.filter { $0 != first && $0 != second } + [isStraight ? second : first]
            }
            if !spare.isEmpty {
                let now = heads.indices.reduce(into: [Int: Int]()) { if !spare.contains($1) { $0[$1] = $0.count } }
                heads = heads.indices.filter { !spare.contains($0) }.map { heads[$0] }
                for index in stems.indices { stems[index].heads = stems[index].heads.compactMap { now[$0] } }
            }
            stems.removeAll { $0.heads.isEmpty }
            for index in heads.indices { heads[index].stems = stems.indices.filter { stems[$0].heads.contains(index) } }
            for index in stems.indices {
                let line = stems[index].stroke, x = line.from.x
                let flags = glyphs.compactMap { glyph -> Int? in
                    guard case .flag(let count, _)? = glyph.sign, abs(glyph.x - x) < 0.45 * gap, glyph.y > line.top - 1.5 * gap, glyph.y < line.bottom + 1.5 * gap else { return nil }
                    return count
                }
                // Beams on each side of the stem.
                let sides = [-0.35, 0.35].map { side in
                    beams.filter { corners in
                        let from = corners.map(\.x).min()!, to = corners.map(\.x).max()!, at = x + side * gap
                        guard at > from, at < to else { return false }
                        let y = Self.middle(corners, at: x)
                        return y > line.top - 0.6 * gap && y < line.bottom + 0.6 * gap
                    }.count
                }
                stems[index].beams = max(flags.max() ?? 0, sides.max()!)
            }
        }

        /// How high a beam stands at a place.
        private static func middle(_ corners: [CGPoint], at x: Double) -> Double {
            let from = corners.map { Double($0.x) }.min()!, to = corners.map { Double($0.x) }.max()!, half = (from + to) / 2
            let left = corners.filter { $0.x < half }.map { Double($0.y) }, right = corners.filter { $0.x >= half }.map { Double($0.y) }
            let first = left.reduce(0, +) / Double(max(1, left.count)), last = right.reduce(0, +) / Double(max(1, right.count))
            return first + (last - first) * (x - from) / (to - from)
        }

        private func dots(_ right: Double, _ places: [Double], _ staff: Staff) -> Int {
            let own = glyphs.filter { glyph in isDot(glyph) && !repeats.contains { abs($0 - glyph.x) < 0.1 * gap } && glyph.x > right && glyph.x < right + 2.4 * gap && places.contains { abs(staff.place(glyph.y) - $0) < 1.3 } }
            return Set(own.map { ($0.x / gap * 2).rounded() }).count
        }

        private mutating func findItems() {
            for stem in stems {
                let own = stem.heads.sorted { heads[$0].place < heads[$1].place }, side = own.filter { let off = off(stem.stroke.from.x, heads[$0]); return stem.isUp ? off > 0.9 : off < 0.5 }
                let first = heads[(side.first ?? own[0])], staff = Dictionary(grouping: own) { heads[$0].staff }.max { ($0.value.count, $1.key) < ($1.value.count, $0.key) }!.key
                let kind = own.map { heads[$0].kind }.max()!, right = own.map { heads[$0].glyph.x }.max()! + 1.3 * gap
                items.append(Item(heads: own, rest: nil, staff: staff, x: first.glyph.x, isUp: stem.isUp, type: kind < 4 ? kind : 4 << stem.beams, dots: own.map { dots(right, [Double(heads[$0].place)], staves[heads[$0].staff]) }.max()!,
                                  place: own.map { Double(heads[$0].place) }.reduce(0, +) / Double(own.count), isGrace: first.glyph.size < 0.8 * usual))
            }
            // Whole notes above each other are a chord, but two of them in music for two voices are one of each.
            let hasTwo = staves.indices.map { staff in items.contains { first in first.staff == staff && first.isUp == true && items.contains { $0.staff == staff && $0.isUp == false && abs($0.x - first.x) < 2.1 * gap } } }
            var used: Set<Int> = []
            for index in heads.indices where heads[index].stems.isEmpty && !used.contains(index) {
                let own = heads[index]
                let stack = heads.indices.filter { heads[$0].stems.isEmpty && heads[$0].staff == own.staff && heads[$0].kind == own.kind && abs(heads[$0].glyph.x - own.glyph.x) < 2.6 * gap }
                if stack.count == Set(stack.map { heads[$0].place }).count, stack.count > 2 || stack.count == 2 && !hasTwo[own.staff] {
                    used.formUnion(stack)
                    let places = stack.map { Double(heads[$0].place) }, right = stack.map { heads[$0].glyph.x }.max()!
                    items.append(Item(heads: stack, rest: nil, staff: own.staff, x: own.glyph.x, isUp: nil, type: own.kind, dots: dots(right + 1.3 * gap, places, staves[own.staff]), place: places.reduce(0, +) / Double(places.count), isGrace: false))
                    continue
                }
                items.append(Item(heads: [index], rest: nil, staff: own.staff, x: own.glyph.x, isUp: nil, type: own.kind > 1 ? own.kind : own.kind, dots: dots(own.glyph.x + 1.3 * gap, [Double(own.place)], staves[own.staff]), place: Double(own.place), isGrace: false))
                if own.kind > 1 { say(own.glyph.x, "a head without a stem") }
            }
            for glyph in glyphs {
                guard case .rest(let type)? = glyph.sign, isOwn(glyph.y) else { continue }
                let staff = staves.indices.min { abs(staves[$0].place(glyph.y) - 4) < abs(staves[$1].place(glyph.y) - 4) }!, place = staves[staff].place(glyph.y)
                // One that was left behind the notes of another voice.
                if heads.contains(where: { $0.staff == staff && abs($0.glyph.x - glyph.x) < 1.3 * gap && abs($0.glyph.y - glyph.y) < 1.3 * gap }) { continue }
                items.append(Item(heads: [], rest: glyph, staff: staff, x: glyph.x, isUp: nil, type: type, dots: dots(glyph.x + 0.8 * gap, [place], staves[staff]), place: place, isGrace: false))
            }
            items.sort { ($0.x, $0.staff, $0.place) < ($1.x, $1.staff, $1.place) }
        }

        /// A slanted number, with a bracket or without, says how many notes share the time of fewer.
        private mutating func findTuplets(_ edges: [Edge]) {
            var numbers: [(actual: Int, normal: Int?, x: Double, left: Double, right: Double, y: Double)] = []
            for line in EngravedPage.lines(ink) where isOwn(line.y) && line.size > gap && line.size < 3.2 * gap && ["ital", "obli"].contains(where: line.font.lowercased().contains) {
                guard let match = line.text.trimmingCharacters(in: .whitespaces).wholeMatch(of: #/(\d{1,2})(?::(\d{1,2}))?/#), let actual = Int(match.1), (2...15).contains(actual) else { continue }
                // At the beginning of a line it counts the bars.
                if line.left < staves[0].left + gap { continue }
                numbers.append((actual, match.2.flatMap { Int($0) }, (line.left + line.right) / 2, line.left, line.right, line.y - 0.35 * line.size))
            }
            // The digits of a font for notes: SMuFL has some for this alone.
            for glyph in glyphs where isOwn(glyph.y) {
                guard let code = glyph.text.unicodeScalars.first?.value, (0xE882...0xE889).contains(code) else { continue }
                numbers.append((Int(code) - 0xE880, nil, glyph.x + glyph.width / 2, glyph.x, glyph.x + glyph.width, glyph.y - 0.5 * gap))
            }
            for number in numbers.sorted(by: { $0.x < $1.x }) {
                let from = edges.last { $0.to < number.x }?.to ?? -.infinity, to = edges.first { $0.from > number.x }?.from ?? .infinity
                /// Whether a line runs from the number to one side, and where it ends.
                let level = ink.strokes.filter { !$0.isUpright && abs(($0.from.y + $0.to.y) / 2 - number.y) < 1.6 * gap && $0.width < 0.3 * gap && $0.right - $0.left > 0.4 * gap && $0.left > from && $0.right < to }
                let first = level.filter { abs($0.right - number.left) < 1.2 * gap }.max { $0.width < $1.width }?.left, last = level.filter { abs($0.left - number.right) < 1.2 * gap }.max { $0.width < $1.width }?.right
                var best: (cost: Double, run: [Int])?
                for staff in staves.indices {
                    let here = items.indices.filter { items[$0].staff == staff && !items[$0].isGrace && items[$0].x > from && items[$0].x < to }
                    // Both voices as one, or one of them with the rests.
                    for voice in [nil, true, false] as [Bool?] {
                        let all = here.filter { voice == nil || items[$0].isUp == voice || items[$0].isUp == nil }
                        if voice == nil, zip(all, all.dropFirst()).contains(where: { abs(items[$0].x - items[$1].x) < 0.9 * gap }) { continue }
                        for start in all.indices {
                            var sum = 0, shortest = Int.max
                            for stop in start..<min(all.count, start + 2 * number.actual) {
                                let item = items[all[stop]]
                                if item.own != nil { break }
                                (sum, shortest) = (sum + item.plain, min(shortest, 1920 / max(1, item.type)))
                                // As many of one kind of note as the number says; a dotted one and a short one may stand for two of them.
                                guard stop > start, sum % number.actual == 0, [1920, 960, 480, 240, 120, 60, 30].contains(sum / number.actual), sum / number.actual >= shortest else { continue }
                                let left = items[all[start]].x, right = items[all[stop]].x + 1.3 * gap
                                var cost = abs((left + right) / 2 - number.x) / gap
                                if let first, let last {
                                    guard abs(first - left) < 1.8 * gap, last > items[all[stop]].x - 0.5 * gap, stop + 1 == all.count || last < items[all[stop + 1]].x + 0.7 * gap else { continue }
                                    cost = abs(first - left) / gap / 2
                                } else if cost > 1.6 { continue }
                                // The nearer staff, and the voice on its side; without a bracket all of them hang on one beam.
                                let ys = all[start...stop].flatMap { item in items[item].heads.map { Double(heads[$0].glyph.y) } + stems.filter { $0.heads.contains { items[item].heads.contains($0) } }.flatMap { [$0.stroke.top, $0.stroke.bottom] } }
                                cost += 0.35 * (ys.map { abs($0 - number.y) }.min() ?? 8 * gap) / gap
                                if first == nil || last == nil, all[start...stop].contains(where: { items[$0].type < 8 }) { cost += 1 }
                                if cost < best?.cost ?? 6 { best = (cost, Array(all[start...stop])) }
                            }
                        }
                    }
                }
                guard let run = best?.run else { say(number.x, "a triplet without its notes"); continue }
                let normal = number.normal ?? (number.actual & (number.actual - 1) == 0 ? number.actual / 2 * 3 / (number.actual > 2 ? 2 : 1) : 1 << (Int.bitWidth - 1 - number.actual.leadingZeroBitCount))
                var sum = 0
                for index in run {
                    let before = (sum * normal + number.actual / 2) / number.actual
                    sum += items[index].plain
                    (items[index].actual, items[index].normal, items[index].own) = (number.actual, normal, (sum * normal + number.actual / 2) / number.actual - before)
                }
            }
        }

        // MARK: Clefs, keys, signs

        var clefs: [(x: Double, clef: Sheet.Clef)] = []
        private mutating func findClefs() {
            for glyph in glyphs {
                guard case .clef(let sign)? = glyph.sign, isOwn(glyph.y) else { continue }
                let staff = staves.indices.min { abs(staves[$0].place(glyph.y) - 4) < abs(staves[$1].place(glyph.y) - 4) }!
                clefs.append((glyph.x, Sheet.Clef(staff: staff, sign: sign, line: max(1, min(5, 5 - Int((staves[staff].place(glyph.y) / 2).rounded()))))))
            }
            clefs.sort { $0.x < $1.x }
        }
        private func clef(_ staff: Int, at x: Double) -> Sheet.Clef {
            clefs.last { $0.clef.staff == staff && $0.x < x }?.clef ?? clefs.first { $0.clef.staff == staff }?.clef ?? (staff == 0 && staves.count > 1 || staves.count == 1 ? .treble : .bass)
        }
        private func step(_ staff: Int, _ place: Int, at x: Double) -> Int { clef(staff, at: x).low + 8 - place + (octaves.first { $0.staff == staff && x > $0.from && x < $0.to }?.by ?? 0) }

        /// Notes under an octave line sound higher than they stand, by so many steps; those over one lower.
        var octaves: [(staff: Int, from: Double, to: Double, by: Int)] = []
        private mutating func findOctaves() {
            var signs: [(x: Double, right: Double, y: Double, count: Int)] = glyphs.compactMap { glyph in
                guard case .octave(let count)? = glyph.sign, isOwn(glyph.y), !clefs.contains(where: { abs($0.x - glyph.x) < 2 * gap }) else { return nil }
                return (glyph.x, glyph.x + glyph.width, glyph.y, abs(count) == 15 ? 14 : 7)
            }
            for line in EngravedPage.lines(ink) where isOwn(line.y) {
                guard let match = line.text.trimmingCharacters(in: .whitespaces).wholeMatch(of: #/\(?(8|15)(va|vb|ma|mb)( bassa)?[\s\-–.]*\)?/#) else { continue }
                signs.append((line.left, line.right, line.y, match.1 == "15" ? 14 : 7))
            }
            for sign in signs {
                // Above the staff it is meant for, or below it.
                let near = staves.indices.min { min(abs(staves[$0].top - sign.y), abs(staves[$0].bottom - sign.y)) < min(abs(staves[$1].top - sign.y), abs(staves[$1].bottom - sign.y)) }!, isAbove = sign.y < staves[near].top + 2 * gap
                var end = sign.right
                for line in ink.strokes.filter({ $0.isLevel && $0.width < 0.3 * gap && $0.from.y < sign.y + 0.5 * gap && $0.from.y > sign.y - 2.5 * gap && $0.right > sign.right }).sorted(by: { $0.left < $1.left }) where line.left < end + 3 * gap { end = max(end, line.right) }
                if end < sign.right + gap { said.append((sign.x, "an octave line without its end")) }
                octaves.append((near, sign.x - gap, end + 0.3 * gap, isAbove ? sign.count : -sign.count))
            }
        }

        /// Where a line changes its key or metre: written at its beginning or behind a bar line.
        private mutating func signatures(_ edges: [Edge]) -> (keys: [(x: Double, sharps: Int)], times: [(x: Double, time: Sheet.Time)]) {
            var keys: [(x: Double, sharps: Int)] = [], times: [(x: Double, time: Sheet.Time)] = []
            let starts = [staves[0].left - gap] + edges.map(\.to), near = gap
            for (number, from) in starts.enumerated() {
                let next = min(items.first { $0.x > from }?.x ?? .infinity, number + 1 < starts.count ? starts[number + 1] : .infinity)
                let digits = glyphs.filter { glyph in
                    if case .digit? = glyph.sign { return glyph.x > from && glyph.x < next && isOwn(glyph.y) && (-0.5...8.5).contains(staves[0].place(glyph.y)) }
                    return false
                }
                if let whole = glyphs.first(where: { [.common, .cut].contains($0.sign) && $0.x > from && $0.x < next && isOwn($0.y) }) {
                    times.append((whole.x, whole.sign == .cut ? Sheet.Time(beats: 2, unit: 2) : Sheet.Time()))
                } else if let high = digits.map(\.y).min(), let low = digits.map(\.y).max(), low - high > gap {
                    func value(_ y: Double) -> Int { digits.filter { abs($0.y - y) < near }.sorted { $0.x < $1.x }.reduce(0) { sum, glyph in if case .digit(let own)? = glyph.sign { return sum * 10 + own }; return sum } }
                    if value(high) > 0, [1, 2, 4, 8, 16, 32].contains(value(low)) { times.append((digits[0].x, Sheet.Time(beats: value(high), unit: value(low)))) }
                }
                var found: [Int?] = []
                for staff in staves.indices {
                    let clef = clefs.last { $0.clef.staff == staff && $0.x > from && $0.x < next }?.x ?? from
                    let after = number == 0 ? max(from, clef) : from
                    let own = glyphs.filter { glyph in
                        if case .accidental? = glyph.sign { return glyph.x > after && glyph.x < next && (-3.5...10.5).contains(staves[staff].place(glyph.y)) && isOwn(glyph.y) }
                        return false
                    }.sorted { $0.x < $1.x }
                    var letters: [Int] = [], sign = 0, last = max(after, clef) + (number == 0 ? 6 : 2) * gap, isTaken = false
                    for glyph in own {
                        guard case .accidental(let value)? = glyph.sign, glyph.x - last < 2 * gap else { break }
                        let place = Int(staves[staff].place(glyph.y).rounded()), letter = ((step(staff, place, at: glyph.x) % 7) + 7) % 7
                        // Close before a note of the same height it is that note's.
                        if heads.contains(where: { $0.staff == staff && $0.place == place && $0.glyph.x > glyph.x && $0.glyph.x - glyph.x < 2.1 * gap }) { break }
                        last = glyph.x
                        if value == 0 { isTaken = true; continue }
                        guard abs(value) == 1, sign == 0 || sign == value, letters.count < 7, letter == (value > 0 ? [3, 0, 4, 1, 5, 2, 6] : [6, 2, 5, 1, 4, 0, 3])[letters.count] else { break }
                        sign = value
                        letters.append(letter)
                    }
                    found.append(number == 0 || isTaken || !letters.isEmpty ? sign * letters.count : nil)
                }
                let all = found.compactMap { $0 }
                if let first = all.first {
                    if Set(all).count > 1 { say(from + gap, "the staves differ in their key: \(all)") }
                    if number == 0 || all.count == staves.count { keys.append((from, first)) }
                }
            }
            return (keys, times)
        }

        /// Whether a sign that has no meaning here stands on the staff before the first note, where the metre is.
        private func hasUnknown() -> Bool {
            guard let first = items.first?.x else { return false }
            return glyphs.contains { glyph in
                guard glyph.x < first, glyph.x > staves[0].left, !glyph.text.allSatisfy(\.isWhitespace), staves.contains(where: { (0...8).contains($0.place(glyph.y)) }) else { return false }
                return glyph.sign == .other || glyph.sign == nil && glyph.size > 2 * gap
            }
        }

        /// What was not certain, by where it stands; told by bars at the end.
        var said: [(x: Double, text: String)] = []
        private mutating func say(_ x: Double, _ text: String) { said.append((x, text)) }

        // MARK: Putting it together

        mutating func system() -> System {
            findHeads()
            findClefs()
            findOctaves()
            findStems()
            findRepeats()
            findItems()
            var edges = self.edges()
            let signs = signatures(edges)
            out.sharps = signs.keys.first?.sharps ?? 0
            out.time = signs.times.first { time in !(items.contains { $0.x < time.x }) }?.time
            out.isStrange = staves.count > 2 || glyphs.contains { $0.sign == .octaveClef && isOwn($0.y) } || out.time == nil && before == nil && hasUnknown()
                || glyphs.contains { glyph in glyph.sign == nil && glyph.text == "8" && clefs.contains { $0.x < glyph.x + gap && $0.x > glyph.x - 2.5 * gap && (9.0...15).contains(staves[$0.clef.staff].place(glyph.y)) } }
            out.isLast = edges.last.map { $0.isThick && !$0.opens && $0.to > staves[0].right - 2 * gap } ?? false
            // A repeat that opens at the beginning of the line stands behind the key.
            var opens = false
            if let first = edges.first, !items.contains(where: { $0.x < first.from }) { opens = first.opens; edges.removeFirst() }
            if edges.last.map({ $0.to < staves[0].right - 2 * gap }) ?? true { edges.append(Edge(from: staves[0].right, to: staves[0].right)) }
            findTuplets(edges)
            alter(edges, signs.keys)
            fingers()
            var time = out.time ?? before.flatMap { $0.bars.last(where: { $0.time != nil })?.time ?? $0.time } ?? Sheet.Time()
            /// Notes, columns and changes of each bar; its first tick on the line.
            var bars: [(own: [Int], columns: [Column], bar: Sheet.Bar, from: Double, to: Double)] = [], now = 0
            var from = staves[0].left
            for edge in edges {
                let own = items.indices.filter { items[$0].x > from && items[$0].x < edge.from }
                guard !own.isEmpty else { from = edge.to; opens = edge.opens; continue }
                var bar = Sheet.Bar()
                if let new = signs.times.last(where: { $0.x > from - gap && $0.x < edge.from }), !bars.isEmpty { bar.time = new.time; time = new.time }
                if let new = signs.keys.dropFirst().last(where: { $0.x > from - gap && $0.x < edge.from }) { bar.sharps = new.sharps }
                let number = bars.count, columns = timed(own, time, number)
                for index in own { items[index].at = now + items[index].start; items[index].bar = number }
                now += columns.last?.end ?? 0
                for clef in clefs where clef.x > (number == 0 ? 0 : from - 2 * gap) && clef.x < edge.from {
                    let tick = number == 0 && clef.x < staves[0].left + 3 * gap ? 0 : columns.first { $0.x > clef.x }?.tick ?? columns.last?.end ?? 0
                    bar.clefs.removeAll { $0.staff == clef.clef.staff && $0.tick == tick }
                    bar.clefs.append(Sheet.Clef(staff: clef.clef.staff, tick: tick, sign: clef.clef.sign, line: clef.clef.line))
                }
                if opens { bar.opens = true }
                if edge.closes { bar.closes = 2 }
                if !edge.closes, edge.isDouble || edge.isThick { bar.edge = edge.isThick ? "light-heavy" : "light-light" }
                bars.append((own, columns, bar, from, edge.from))
                (from, opens) = (edge.to, edge.opens)
            }
            curves()
            marks()
            for (number, var own) in bars.enumerated() {
                own.bar.voices = voices(own.own, own.columns.last?.end ?? 0, number)
                let signs = pedals(own.columns, own.from, own.to, isFirst: number == 0, isLast: number == bars.count - 1)
                if !signs.isEmpty { own.bar.signs = signs }
                out.bars.append(own.bar)
                out.edges.append((own.from, own.to))
                out.columns.append(own.columns.map { ($0.x, $0.tick) })
            }
            for (x, text) in said { out.doubts.append((out.edges.firstIndex { x < $0.to } ?? max(0, out.edges.count - 1), text)) }
            return out
        }

        var signed: Set<Int> = []
        /// Sharps and flats hold to the end of the bar, on their own line, and over a tie.
        private mutating func alter(_ edges: [Edge], _ keys: [(x: Double, sharps: Int)]) {
                        var before: [Int: [Int]] = [:]
            for index in glyphs.indices {
                guard case .accidental(let value)? = glyphs[index].sign, isOwn(glyphs[index].y) else { continue }
                let glyph = glyphs[index]
                let own = heads.indices.filter { let away = heads[$0].glyph.x - glyph.x; return away > 0.4 * gap && away < 5 * gap && abs(staves[heads[$0].staff].y(Double(heads[$0].place)) - glyph.y) < 0.25 * gap }.min { heads[$0].glyph.x < heads[$1].glyph.x }
                guard let own, !edges.contains(where: { $0.from > glyph.x && $0.from < heads[own].glyph.x }), heads[own].glyph.x - glyph.x < 2.1 * gap || !(keys.contains { $0.x < glyph.x && !items.contains { [x = $0.x] item in item.x > x && item.x < glyph.x } }) else { continue }
                signed.insert(own)
                before[own, default: []].append(value)
            }
            var held: [Int: Int] = [:], last = -Double.infinity
            for index in heads.indices {
                let head = heads[index], x = head.glyph.x, line = edges.last { $0.from < x }?.from ?? -.infinity
                if line != last { (held, last) = ([:], line) }
                let own = step(head.staff, head.place, at: x), sharps = keys.last { $0.x < x }?.sharps ?? 0, key = own * 10 + head.staff
                if let value = before[index]?.last {
                    held[key] = value
                    // The second head of a unison stands beside the first one.
                    for other in heads.indices where other != index && heads[other].staff == head.staff && heads[other].place == head.place && abs(heads[other].glyph.x - x) < 1.6 * gap { heads[other].alter = value }
                }
                let letter = ((own % 7) + 7) % 7, order = sharps > 0 ? [3, 0, 4, 1, 5, 2, 6] : [6, 2, 5, 1, 4, 0, 3]
                heads[index].alter = held[key] ?? (order.prefix(abs(sharps)).contains(letter) ? sharps.signum() : 0)
            }
        }

        // MARK: Times

        struct Column { var x: Double, tick: Int, end: Int, items: [Int] }

        private mutating func timed(_ own: [Int], _ time: Sheet.Time, _ number: Int) -> [Column] {
            // A rest in the middle of an empty bar lasts as long as the bar.
            for index in own where items[index].rest != nil && items[index].type == 1 {
                items[index].isBar = time.ticks <= 1920 || !own.contains { $0 != index && abs(items[$0].x - items[index].x) < gap }
            }
            let notes = own.filter { !items[$0].isGrace && !items[$0].isBar }
            // A dot beside two voices on one place may be of both or of one of them: the way in which the bar comes out even.
            let dotted = notes.filter { items[$0].dots > 0 }
            let pairs = dotted.flatMap { first in dotted.filter { $0 > first && items[$0].staff == items[first].staff && abs(items[$0].x - items[first].x) < 2.1 * gap && items[$0].isUp != items[first].isUp && isDoubtful(first, $0) }.map { (first, $0) } }.prefix(4)
            var ways: [[Int: Int]] = [[:]]
            for (first, second) in pairs { ways = ways.flatMap { way in [way, way.merging([second: 0]) { a, _ in a }, way.merging([first: 0]) { a, _ in a }] } }
            var best: (cost: Int, way: [Int: Int], across: Double)?
            // Where two heads stand side by side, the other staff may stand between them, or its next note may be as near.
            for across in [1, 1.6] {
                for way in ways {
                    let kept = items
                    for (index, dots) in way { items[index].dots = dots }
                    let laid = laid(notes, time, across)
                    if laid.cost < best?.cost ?? .max { best = (laid.cost, way, across) }
                    items = kept
                }
            }
            for (index, dots) in best?.way ?? [:] { items[index].dots = dots }
            var (columns, ends, _) = laid(notes, time, best?.across ?? 1)
            // A triplet whose number is left out: one voice begins a note before its last one ends.
            var last: [Int: Int] = [:]
            for column in columns {
                for index in column.items {
                    guard let isUp = items[index].isUp else { continue }
                    let voice = 2 * items[index].staff + (isUp ? 0 : 1)
                    if last[voice] ?? 0 > items[index].start { say(items[index].x, "two notes of one voice at once") }
                    last[voice] = max(last[voice] ?? 0, items[index].start + items[index].ticks)
                }
            }
            let end = ends.max() ?? time.ticks
            if ends.count > 1 { say(columns.last?.x ?? 0, "the voices end at different times: \(ends.sorted().map { Double($0) / 480 })") }
            if !columns.isEmpty { columns[columns.count - 1].end = end } else { columns = [Column(x: 0, tick: 0, end: time.ticks, items: [])] }
            for index in own where items[index].isGrace { items[index].start = columns.first { $0.x > items[index].x }?.tick ?? end }
            return columns
        }

        /// Whether a dot can be meant for either.
        private func isDoubtful(_ first: Int, _ second: Int) -> Bool { items[first].heads.contains { one in items[second].heads.contains { abs(heads[one].place - heads[$0].place) < 2 } } }

        /// Notes in columns: the next column sounds when the shortest note so far ends. `cost`: how badly it comes out.
        private mutating func laid(_ notes: [Int], _ time: Sheet.Time, _ across: Double) -> (columns: [Column], ends: Set<Int>, cost: Int) {
            var columns: [Column] = []
            for index in notes {
                let item = items[index]
                if let last = columns.indices.last {
                    let isSame = columns[last].items.contains { items[$0].staff == item.staff && items[$0].isUp == item.isUp && item.isUp != nil }
                    // A rest stands closer to the note that it sounds with than two notes side by side do.
                    let isClose = columns[last].items.contains { abs(items[$0].x - item.x) < (items[$0].staff != item.staff ? across : (items[$0].rest == nil) != (item.rest == nil) ? 1.4 : items[$0].type < 2 && item.type < 2 ? 2.6 : 1.95) * gap }
                    if !isSame, isClose { columns[last].items.append(index); continue }
                }
                columns.append(Column(x: item.x, tick: 0, end: 0, items: [index]))
            }
            var sounding: [Int] = [], now = 0, until: [Int: Int] = [:], cost = 0
            for index in columns.indices {
                if index > 0 { now = sounding.filter { $0 > now }.min() ?? now }
                columns[index].tick = now
                for item in columns[index].items {
                    items[item].start = now
                    sounding.append(now + items[item].ticks)
                    if let isUp = items[item].isUp {
                        let voice = 2 * items[item].staff + (isUp ? 0 : 1)
                        if until[voice] ?? 0 > now { cost += 2 }
                        until[voice] = now + items[item].ticks
                    }
                }
                sounding.removeAll { $0 <= now }
            }
            let ends = Set(sounding)
            return (columns, ends, cost + (ends.count > 1 ? 2 : 0) + ((ends.max() ?? 0) == time.ticks ? 0 : (ends.max() ?? 0) > time.ticks ? 2 : 1))
        }

        private mutating func voices(_ own: [Int], _ end: Int, _ number: Int) -> [Sheet.Voice] {
            var out: [Sheet.Voice] = []
            for staff in 0..<max(2, staves.count) {
                let here = own.filter { items[$0].staff == staff }.sorted { (items[$0].start, items[$0].isGrace ? 0 : 1, items[$0].place) < (items[$1].start, items[$1].isGrace ? 0 : 1, items[$1].place) }
                let whole = here.filter { items[$0].isBar }, notes = here.filter { !items[$0].isBar }
                // Two voices where two notes sound at once that are not on one stem.
                var isTwo = !whole.isEmpty && !notes.isEmpty
                for (place, first) in notes.enumerated() where !items[first].isGrace {
                    if notes.dropFirst(place + 1).contains(where: { !items[$0].isGrace && items[$0].start < items[first].start + items[first].ticks && items[$0].start + items[$0].ticks > items[first].start }) { isTwo = true }
                }
                var parts: [[Int]] = [[], []], until = [0, 0]
                for index in notes {
                    let item = items[index]
                    var part = 0
                    if isTwo {
                        let at = notes.filter { $0 != index && items[$0].start < item.start + item.ticks && items[$0].start + items[$0].ticks > item.start }
                        if let isUp = item.isUp, item.rest == nil { part = isUp ? 0 : 1 } else if let other = at.first { part = items[other].isUp.map { $0 ? 1 : 0 } ?? (items[other].place < item.place ? 1 : 0) } else { part = item.place > 4 ? 1 : 0 }
                        // Alone for its time: the melody of the upper staff, the bass of the lower one.
                        if at.isEmpty { part = staff == 0 ? 0 : 1 }
                        if !item.isGrace, item.start < until[part], item.start >= until[1 - part] { part = 1 - part }
                    }
                    if !item.isGrace {
                        if item.start < until[part] { say(item.x, "three voices on one staff") ; continue }
                        until[part] = item.start + item.ticks
                    }
                    parts[part].append(index)
                }
                for part in 0..<2 where part == 0 || isTwo {
                    var events: [Sheet.Event] = [], now = 0
                    for index in parts[part] {
                        let item = items[index]
                        if item.start > now { events.append(gap(item.start - now)); now = item.start }
                        var event = Sheet.Event(pitches: item.heads.sorted { heads[$0].place > heads[$1].place }.map { pitch($0, staff, ties.contains([index, $0])) }, length: Sheet.Length(type: item.type, dots: item.dots, actual: item.actual, normal: item.normal))
                        event.isGrace = item.isGrace
                        event.spot = item.heads.first.map { heads[$0].glyph.at } ?? item.rest?.at
                        event.marks = item.marks
                        if !item.slurs.isEmpty { event.slurs = item.slurs }
                        events.append(event)
                        if !item.isGrace { now += item.ticks }
                    }
                    if events.isEmpty, part == 0 || !whole.isEmpty { events = [Sheet.Event(length: Sheet.Length(type: 0))] } else if now < end, !events.isEmpty { events.append(gap(end - now)) }
                    if !events.isEmpty { out.append(Sheet.Voice(staff: staff, events: events)) }
                }
            }
            // A note that two voices share has its finger once.
            var given: Set<[Int]> = []
            for voice in out.indices {
                var now = 0.0
                for event in out[voice].events.indices {
                    let own = out[voice].events[event]
                    for pitch in own.pitches.indices where own.pitches[pitch].finger != nil && !given.insert([out[voice].staff, Int(now), own.pitches[pitch].step]).inserted { out[voice].events[event].pitches[pitch].finger = nil }
                    now += own.isGrace ? 0 : own.gap.map(Double.init) ?? own.length.ticks
                }
            }
            return out
        }
        private func gap(_ ticks: Int) -> Sheet.Event { var out = Sheet.Event(); out.gap = ticks; return out }
        private func pitch(_ index: Int, _ staff: Int, _ isTied: Bool) -> Sheet.Pitch {
            let head = heads[index]
            var out = Sheet.Pitch(step: step(head.staff, head.place, at: head.glyph.x), alter: head.alter ?? 0, isTied: isTied, isAcross: head.staff != staff)
            out.finger = head.finger
            out.isFingerBelow = head.isBelow
            return out
        }

        // MARK: Curves, fingers, marks

        /// Notes that are held into the next one: item and head.
        var ties: Set<[Int]> = []
        private mutating func curves() {
            let last = items.map(\.x).max() ?? 0, first = items.map(\.x).min() ?? 0, end = items.map { $0.at + $0.ticks }.max() ?? 0
            for (number, arc) in arcs.enumerated() where isOwn((arc.from.y + arc.to.y) / 2) {
                /// How far a head stands from an end of the curve.
                func away(_ item: Int, _ head: Int, _ end: CGPoint, isLeft: Bool) -> Double? {
                    let x = heads[head].glyph.x + 0.7 * gap, across = (end.x - x) / gap, down = abs(heads[head].glyph.y - end.y) / gap
                    guard down < 1.9, isLeft ? (-0.9...2.6).contains(across) : (-2.6...0.9).contains(across) else { return nil }
                    // The upper voice has its ties above, the lower one below.
                    return abs(across) + down + (items[item].isUp.map { $0 == arc.isUp ? 0 : 0.6 } ?? 0)
                }
                let left = items.indices.flatMap { item in items[item].heads.compactMap { head in away(item, head, arc.from, isLeft: true).map { (item: item, head: head, away: $0) } } }
                let right = items.indices.flatMap { item in items[item].heads.compactMap { head in away(item, head, arc.to, isLeft: false).map { (item: item, head: head, away: $0) } } }
                let pairs = left.flatMap { one in right.filter { other in heads[one.head].staff == heads[other.head].staff && heads[one.head].place == heads[other.head].place && items[one.item].at + items[one.item].ticks == items[other.item].at }.map { (one, $0) } }
                if let (one, other) = pairs.min(by: { $0.0.away + $0.1.away < $1.0.away + $1.1.away }) {
                    ties.insert([one.item, one.head])
                    if items[one.item].bar != items[other.item].bar, !signed.contains(other.head) { heads[other.head].alter = heads[one.head].alter }
                } else if right.isEmpty, arc.to.x > last + 1.5 * gap, let one = left.filter({ items[$0.item].at + items[$0.item].ticks >= end }).min(by: { $0.away < $1.away }) {
                    ties.insert([one.item, one.head])
                    out.goesOn.append((heads[one.head].staff, step(heads[one.head].staff, heads[one.head].place, at: heads[one.head].glyph.x)))
                } else if left.isEmpty, arc.from.x < first, let one = right.filter({ items[$0.item].at == 0 }).min(by: { $0.away < $1.away }) {
                    out.comes.append((heads[one.head].staff, step(heads[one.head].staff, heads[one.head].place, at: heads[one.head].glyph.x)))
                } else {
                    // A slur: from the chord at its one end to the chord at its other one.
                    func near(_ end: CGPoint) -> Int? {
                        let all = items.indices.filter { !items[$0].heads.isEmpty && abs(items[$0].x + 0.7 * gap - end.x) < 2 * gap }
                        return all.min { a, b in far(a, end) < far(b, end) }
                    }
                    func far(_ item: Int, _ end: CGPoint) -> Double {
                        let ys = items[item].heads.map { Double(heads[$0].glyph.y) } + stems.filter { $0.heads.contains { items[item].heads.contains($0) } && $0.isUp == items[item].isUp }.flatMap { [$0.stroke.top, $0.stroke.bottom] }
                        return ys.map { abs($0 - end.y) }.min()! + abs(items[item].x + 0.7 * gap - end.x)
                    }
                    let id = Int(staves[0].top) * 100 + number + 1
                    if arc.to.x > last + 1.5 * gap, near(arc.to) == nil, let one = near(arc.from) {
                        items[one].slurs.append(Sheet.SlurEnd(id: id, begins: true))
                        out.slursOut.append((id, arc.isUp))
                    } else if arc.from.x < first, near(arc.from) == nil, let other = near(arc.to) {
                        items[other].slurs.append(Sheet.SlurEnd(id: id, begins: false))
                        out.slursIn.append((id, arc.isUp))
                    } else if let one = near(arc.from), let other = near(arc.to), one != other {
                        items[one].slurs.append(Sheet.SlurEnd(id: id, begins: true))
                        items[other].slurs.append(Sheet.SlurEnd(id: id, begins: false))
                    } else { say(arc.from.x, "a curve without its notes") }
                }
            }
        }

        /// Numbers beside the notes, one above the other as the notes of the hand are: the upper hand's from the top, the lower hand's from the bottom.
        private mutating func fingers() {
            var words: [(text: String, left: Double, right: Double, y: Double, size: Double)] = []
            for glyph in glyphs.filter({ $0.sign == nil && isOwn($0.y) && !$0.text.allSatisfy(\.isWhitespace) }).sorted(by: { $0.x < $1.x }) {
                if let last = words.lastIndex(where: { abs($0.y - glyph.y) < 0.2 * glyph.size && glyph.x < $0.right + 0.15 * glyph.size }) { words[last].text += glyph.text; words[last].right = glyph.x + glyph.width } else { words.append((glyph.text, glyph.x, glyph.x + glyph.width, glyph.y, glyph.size)) }
            }
            // Numbers in a line of words are none for fingers.
            let numbers = words.filter { word in
                (1...2.8).contains(word.size / gap) && !words.contains { $0.text.contains(where: \.isLetter) && abs($0.y - word.y) < 0.5 * word.size && $0.left < word.right + 1.5 * word.size && $0.right > word.left - 1.5 * word.size }
            }.map { (text: $0.text, left: $0.left, right: $0.right, y: $0.y - 0.35 * $0.size) }
            var stacks: [String: (staff: Int, isBelow: Bool, x: Double, all: [(y: Double, text: String)])] = [:]
            for word in numbers {
                // "3", or "4-5" where the finger changes on the key.
                let parts = word.text.split(omittingEmptySubsequences: false) { "-–‐".contains($0) }
                guard parts.allSatisfy({ $0.count == 1 && "12345".contains($0) }) else { continue }
                let text = parts.joined(separator: "-")
                let x = (word.left + word.right) / 2 - 0.7 * gap
                guard let head = heads.min(by: { abs($0.glyph.x - x) < abs($1.glyph.x - x) }), abs(head.glyph.x - x) < 1.4 * gap else { continue }
                var side: (staff: Int, isBelow: Bool)?
                if word.y < staves[0].top { side = (0, false) } else if word.y > staves[staves.count - 1].bottom { side = (staves.count - 1, true) } else if staves.count > 1, word.y > staves[0].bottom, word.y < staves[1].top {
                    // Between the staves: at the note that is nearer, with its stem.
                    let own = [0, 1].map { staff in heads.filter { $0.staff == staff && abs($0.glyph.x - head.glyph.x) < 1.5 * gap } }
                    let low = own[0].flatMap { one in [Double(one.glyph.y)] + one.stems.map { stems[$0].stroke.bottom } }.max().map { max($0, staves[0].bottom) }
                    let high = own[1].flatMap { one in [Double(one.glyph.y)] + one.stems.map { stems[$0].stroke.top } }.min().map { min($0, staves[1].top) }
                    side = low.map { abs(word.y - $0) } ?? .infinity <= high.map { abs($0 - word.y) } ?? .infinity ? (0, true) : (1, false)
                }
                guard let side else { continue }
                let key = "\(side.staff) \(side.isBelow) \(Int((head.glyph.x / gap / 2).rounded()))"
                stacks[key, default: (side.staff, side.isBelow, head.glyph.x, [])].all.append((word.y, text))
            }
            for stack in stacks.values {
                let near = heads.indices.filter { abs(heads[$0].glyph.x - stack.x) < 1.5 * gap }.sorted { (heads[$0].staff, heads[$0].place) < (heads[$1].staff, heads[$1].place) }
                // Where one hand takes a note of the other staff, its numbers go on to that staff.
                let others = near.filter { heads[$0].staff != stack.staff }, own = near.filter { heads[$0].staff == stack.staff }
                let order = stack.isBelow ? own.reversed() + (stack.staff > 0 ? others.reversed() : []) : own + (stack.staff == 0 ? others : [])
                let numbers = stack.all.sorted { stack.isBelow ? $0.y > $1.y : $0.y < $1.y }
                if numbers.count > order.count { say(stack.x, "more fingers than notes") }
                for (head, number) in zip(order, numbers) {
                    heads[head].finger = number.text
                    if stack.isBelow != (heads[head].staff == 1) { heads[head].isBelow = stack.isBelow }
                }
            }
        }

        private mutating func marks() {
            for glyph in glyphs where isOwn(glyph.y) {
                var name: String?, isAbove: Bool?
                switch glyph.sign {
                case .fermata(let above)?: (name, isAbove) = ("fermata", above)
                case .mark(let own)?: name = own
                default: break
                }
                guard let name else { continue }
                let staff = staves.indices.min { abs(staves[$0].place(glyph.y) - 4) < abs(staves[$1].place(glyph.y) - 4) }!
                let near = items.indices.filter { items[$0].staff == staff && !items[$0].isGrace }
                // Of two voices the one on the side where the sign stands.
                func far(_ item: Int) -> Double { abs(items[item].x - glyph.x) + (items[item].isUp.map { $0 == (isAbove ?? (glyph.y < staves[staff].top + 2 * gap)) ? 0 : 0.5 * gap } ?? 0) + (items[item].rest == nil ? 0 : 0.3 * gap) }
                guard let own = near.min(by: { far($0) < far($1) }) else { continue }
                // A fermata over the last bar line is that of the last notes.
                if name != "fermata", abs(items[own].x - glyph.x) > 2.5 * gap { continue }
                items[own].marks.insert(name)
            }
        }

        private func pedals(_ columns: [Column], _ from: Double, _ to: Double, isFirst: Bool, isLast: Bool) -> [Sheet.Sign] {
            var out: [Sheet.Sign] = []
            for glyph in glyphs where isOwn(glyph.y) && glyph.x > (isFirst ? 0 : from) && glyph.x < (isLast ? .infinity : to) {
                guard case .pedal(let isDown)? = glyph.sign else { continue }
                let column = columns.min { abs($0.x - glyph.x) < abs($1.x - glyph.x) }
                out.append(Sheet.Sign(name: isDown ? "pedal start" : "pedal stop", staff: 1, tick: glyph.x > (columns.last?.x ?? 0) + 2 * gap ? columns.last?.end ?? 0 : column?.tick ?? 0))
            }
            return out
        }
    }
}

/// The pieces on the pages of a file, with their notes as they are printed.
struct EngravedPiece: Identifiable {
    /// Its first page and line of music, counted from 0; `isAlone`: nothing else begins on that page.
    let page: Int, line: Int
    var isAlone = true
    /// How many pieces are in it: with more than one it is all that the pages hold, one after the other.
    var parts = 1
    let sheet: Sheet
    /// The bars that did not come out even, or in which something found no place. They are marked in the sheet.
    var doubts: [Int] = []
    /// The page of each bar.
    var pages: [Int] = []
    var id: String { parts > 1 ? "all" : "\(page)/\(line)" }
    /// What tells versions of one piece apart.
    var about: String {
        let voices = sheet.bars.map { bar in
            let sounds = bar.voices.flatMap { voice in zip(voice.events, Sheet.starts(voice.events, bar: EngravedPage.ticks(bar))).flatMap { event, start in event.pitches.map { (key: $0.key, from: start, to: start + Int(event.length.ticks)) } } }
            return sounds.map { one in Set(sounds.filter { $0.from <= one.from && one.from < $0.to }.map(\.key)).count }.max() ?? 0
        }.sorted()
        return ["\(counted(sheet.bars.count, "bar"))", sheet.key(at: 0).name, voices.isEmpty ? "" : "\(counted(voices[voices.count / 2], "note")) at once", sheet.bars.contains { $0.voices.contains { $0.events.contains { $0.pitches.contains { $0.finger != nil } } } } ? "with fingers" : ""].filter { !$0.isEmpty }.joined(separator: ", ")
    }
    var name: String { parts > 1 ? "All \(parts)" : "Page \(page + 1)" + (isAlone ? "" : ", line \(line + 1)") }

    /// None where the pages are pictures, or hold more than is read of such a file: triplets, or more than two staves. Several are offered as one, too, which comes first: a sonata has a thick line after each movement.
    static func all(_ document: CGPDFDocument, _ pages: [Int]) -> [EngravedPiece] {
        var found: [(page: Int, line: Int, systems: [EngravedPage.System])] = []
        var seen = -1
        for page in pages {
            guard let own = document.page(at: page + 1) else { continue }
            for (line, var system) in EngravedPage(own).systems.enumerated() {
                system.page = page
                // A thick line ends a piece, and the next one says its metre, if they have any; so does one that says again the metre that holds already. A page of words parts them, too.
                let before = found.last?.systems ?? [], metre = before.flatMap { [$0.time] + $0.bars.map(\.time) }.compactMap(\.self).last
                let begins = before.last.map { $0.isLast && (system.time != nil || metre == nil) || system.time != nil && system.time == metre } ?? true
                if begins || page > seen + 1 { found.append((page, line, [system])) } else { found[found.count - 1].systems.append(system) }
                seen = page
            }
        }
        let doubts = found.map { doubtful($0.systems) }, bars = found.flatMap(\.systems).map(\.bars.count).reduce(0, +), wrong = doubts.map(\.count).reduce(0, +)
        guard bars > 0 else { return [] }
        log.notice("notes in the file: pages \(pages.count), pieces \(found.count), bars \(bars), doubtful \(wrong)\(found.contains { $0.systems.contains(where: \.isStrange) } ? ", with signs that are not read" : "")")
        // Lines of one staff between those of two are a voice with its piano.
        guard wrong * 10 <= bars, !found.contains(where: { $0.systems.contains(where: \.isStrange) || Set($0.systems.map(\.staves.count)).count > 1 }) else { return [] }
        func made(_ piece: (page: Int, line: Int, systems: [EngravedPage.System]), _ doubts: [Int: String], keepsPlaces: Bool) -> EngravedPiece {
            var sheet = EngravedPage.sheet(piece.systems, keepsPlaces: keepsPlaces)
            for (bar, words) in doubts {
                (sheet.bars[bar].isRepaired, sheet.bars[bar].repair) = (true, "not certain, \(words)")
                // Shown as too long or too short.
                if words == wrongLength { sheet.bars[bar].ticks = nil }
            }
            // The last note of the bass tells minor from major.
            if let end = sheet.bars.last?.voices.flatMap({ $0.events.last?.pitches ?? [] }).map(\.key).min() { sheet.isMinor = end % 12 == ((7 * sheet.sharps(at: sheet.bars.count - 1) + 9) % 12 + 12) % 12 }
            return EngravedPiece(page: piece.page, line: piece.line, isAlone: found.count { $0.page == piece.page } == 1, sheet: sheet, doubts: doubts.keys.sorted(), pages: piece.systems.flatMap { system in system.bars.map { _ in system.page } })
        }
        // To be compared with its pages a piece has to say where on them its notes stand.
        let all = zip(found, doubts).map { made($0, $1, keepsPlaces: !$1.isEmpty) }
        guard all.count > 1 else { return all }
        return [joined(zip(found, doubts).map { made($0, $1, keepsPlaces: wrong > 0) })] + all
    }

    /// All of them as one: each is a movement of it, and after one the app waits for the pedal (SheetSigns.swift).
    private static func joined(_ all: [EngravedPiece]) -> EngravedPiece {
        var sheet = all[0].sheet, doubts = all[0].doubts
        for (number, one) in all.enumerated().dropFirst() {
            let count = sheet.bars.count
            sheet.append(one.sheet)
            doubts += one.doubts.map { $0 + count }
            // Its bars are counted anew, and it begins with its own clefs, not with those that held at the end of the one before.
            sheet.bars[count].isFirst = true
            sheet.bars[count].signs = [Sheet.Sign(name: "movement", staff: 0, tick: 0, text: "Movement \(number + 1)")] + (sheet.bars[count].signs ?? [])
            for staff in 0...1 where sheet.clef(staff, at: count) != one.sheet.clef(staff, at: 0) { sheet.bars[count].clefs.insert(one.sheet.clef(staff, at: 0), at: 0) }
        }
        return EngravedPiece(page: all[0].page, line: all[0].line, parts: all.count, sheet: sheet, doubts: doubts, pages: all.flatMap(\.pages))
    }

    private static let wrongLength = "its notes do not fill the bar"
    /// Bars with a wrong length, or with something that found no place, and what it is.
    private static func doubtful(_ systems: [EngravedPage.System]) -> [Int: String] {
        var out: [Int: String] = [:], time: Sheet.Time?, open: Int?, place = 0
        let count = systems.map(\.bars.count).reduce(0, +)
        for system in systems {
            // A finger or a slur without its note changes no note.
            for doubt in system.doubts where !["a curve without its notes", "more fingers than notes"].contains(doubt.text) { out[place + doubt.bar] = doubt.text }
            for (index, bar) in system.bars.enumerated() {
                time = bar.time ?? (index == 0 ? system.time : nil) ?? time
                defer { place += 1 }
                // Exercises may have no metre at all: their bars are as long as they are.
                guard let whole = time?.ticks else { continue }
                let ticks = EngravedPage.ticks(bar), begun = open.map { EngravedPage.ticks(bars(systems, $0)) } ?? 0
                // An upbeat, the last bar, and a bar in two parts are shorter.
                let ends = ticks < whole && (place == 0 || place == count - 1 || open != nil && begun + ticks == whole)
                if let open, !(ends && begun + ticks == whole) { out[open] = wrongLength }
                open = nil
                if ticks != whole, !ends { if ticks < whole { open = place } else { out[place] = wrongLength } }
            }
        }
        if let open { out[open] = wrongLength }
        return out
    }
    private static func bars(_ systems: [EngravedPage.System], _ place: Int) -> Sheet.Bar { systems.flatMap(\.bars)[place] }
}
