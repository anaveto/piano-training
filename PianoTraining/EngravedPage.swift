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
        /// The metre that holds at its end, also from a line before; none where none was written since the last thick line.
        var metre: Sheet.Time?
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
        /// Ties that go on at the end of the line, and those that come from the line before: staff, step, and where the curve meets the head.
        var goesOn: [(staff: Int, step: Int, off: Double)] = [], comes: [(staff: Int, step: Int, off: Double)] = []
        /// Slurs that do the same.
        var slursOut: [(id: Int, isUp: Bool)] = [], slursIn: [(id: Int, isUp: Bool)] = []
        /// What each of `goesOn` and `comes` is where no tie comes of it: a slur from the last note or to the first one.
        var elseOut: [(id: Int, isUp: Bool)] = [], elseIn: [(id: Int, isUp: Bool)] = []
        var top: Double { staves[0].top }
        var bottom: Double { staves[staves.count - 1].bottom }
    }

    /// By how much a tie begins farther right on its head than it ends on the next one, at least, in widths of a space.
    private static let tied = 0.08
    let ink: EngravedInk
    private(set) var systems: [System] = [], lines: [Line] = []

    /// `metre`: the one that holds at the end of the page before; a page that says none goes on in it.
    init(_ page: CGPDFPage, metre: Sheet.Time? = nil) { self.init(EngravedInk(page), metre: metre) }
    init(_ ink: EngravedInk, metre: Sheet.Time? = nil) {
        self.ink = ink
        lines = Self.lines(ink)
        let groups = Self.groups(Self.staves(ink), ink)
        var taken: Set<CGPoint> = [], lost: [(system: Int, at: CGPoint)] = []
        for (index, staves) in groups.enumerated() {
            var reader = Reader(ink, staves, before: systems.last, metre: systems.isEmpty ? metre : systems.last?.metre)
            // What stands between two systems belongs to the nearer one.
            if index > 0 { reader.reach.from = (groups[index - 1].last!.bottom + staves[0].top) / 2 }
            if index + 1 < groups.count { reader.reach.to = (staves.last!.bottom + groups[index + 1][0].top) / 2 }
            reader.others = (index > 0 ? [groups[index - 1].last!] : []) + (index + 1 < groups.count ? [groups[index + 1][0]] : [])
            systems.append(reader.system())
            taken.formUnion(reader.taken)
            lost += reader.lost.map { (index, $0) }
        }
        // Without it a note is a wrong one: exercise 9 of version 35.8 had D for the printed D flat, and nobody was told.
        for (index, at) in lost where !taken.contains(at) {
            systems[index].doubts.append((systems[index].edges.firstIndex { at.x < $0.to } ?? max(0, systems[index].edges.count - 1), "a sharp, flat or natural without its note"))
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
            for slur in system.elseOut + system.elseIn { names[slur.id] = 0 }
            var open = slurs(systems, over: number - 1).out
            for slur in slurs(systems, over: number - 1).into { names[slur.id] = open.firstIndex { $0.isUp == slur.isUp }.map { open.remove(at: $0).id + (number - 1) * 1_000_000 } ?? 0 }
            let (own, next) = slurs(systems, over: number)
            for isUp in [true, false] { for (place, slur) in own.filter({ $0.isUp == isUp }).enumerated() { names[slur.id] = place < next.count { $0.isUp == isUp } ? nil : 0 } }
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
                            let own = system.goesOn.filter { $0.step == step }
                            if !own.isEmpty, !own.contains(where: { one in next.contains { $0.step == step && one.off - $0.off > tied } }) { bar.voices[voice].events[last].pitches[pitch].isTied = false }
                        }
                    }
                    if index == 0, let held = out.bars.last, let first = bar.voices[voice].events.firstIndex(where: { !$0.pitches.isEmpty }) {
                        for pitch in bar.voices[voice].events[first].pitches.indices {
                            let own = bar.voices[voice].events[first].pitches[pitch]
                            // Where a clef stands at the end of the line there is no room for the first half of a tie: the second half tells of it.
                            if system.comes.contains(where: { $0.step == own.step && $0.staff == bar.voices[voice].staff && $0.off < 0.5 }), !before.contains(where: { $0.step == own.step }),
                               let place = held.voices.indices.first(where: { held.voices[$0].staff == bar.voices[voice].staff && held.voices[$0].events.last?.pitches.contains { $0.step == own.step } == true }) {
                                let last = held.voices[place].events.count - 1, note = held.voices[place].events[last].pitches.firstIndex { $0.step == own.step }!
                                out.bars[out.bars.count - 1].voices[place].events[last].pitches[note].isTied = true
                                bar.voices[voice].events[first].pitches[pitch].alter = held.voices[place].events[last].pitches[note].alter
                            }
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
                let whole = (time ?? Sheet.Time()).ticks, own = Self.ticks(bar, whole: whole)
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
    /// The slurs over the end of a line, and those that come into the next one.
    private static func slurs(_ systems: [System], over number: Int) -> (out: [(id: Int, isUp: Bool)], into: [(id: Int, isUp: Bool)]) {
        let before = systems.indices.contains(number) ? systems[number] : nil, next = systems.indices.contains(number + 1) ? systems[number + 1] : nil
        let goesOn = before?.goesOn ?? [], comes = next?.comes ?? []
        func isTie(_ one: (staff: Int, step: Int, off: Double), _ other: (staff: Int, step: Int, off: Double)) -> Bool { one.step == other.step && one.off - other.off > tied }
        let out = zip(goesOn, before?.elseOut ?? []).filter { one, _ in !comes.contains { isTie(one, $0) } }.map(\.1)
        let into = zip(comes, next?.elseIn ?? []).filter { other, _ in
            let isHeld = other.off < 0.5 && !goesOn.contains { $0.step == other.step } && before?.bars.last?.voices.contains { $0.staff == other.staff && $0.events.last?.pitches.contains { $0.step == other.step } == true } == true
            return !isHeld && !goesOn.contains { isTie($0, other) }
        }.map(\.1)
        return ((before?.slursOut ?? []) + out, (next?.slursIn ?? []) + into)
    }
    /// `whole`: by its metre, for a bar with nothing but rests that last as long as it.
    static func ticks(_ bar: Sheet.Bar, whole: Int = 0) -> Int {
        if bar.voices.allSatisfy({ $0.events.allSatisfy { $0.length.type == 0 && $0.gap == nil } }) { return whole }
        return bar.voices.map { Int($0.events.reduce(0.0) { $0 + ($1.isGrace ? 0 : $1.gap.map(Double.init) ?? $1.length.ticks) }.rounded()) }.max() ?? 0
    }

    // MARK: Lines of the staff

    private static func staves(_ ink: EngravedInk) -> [Staff] {
        // Lines that are drawn bar by bar become one.
        var levels: [(y: Double, left: Double, right: Double)] = []
        for line in ink.strokes.filter({ $0.isLevel && $0.width < 2 }).sorted(by: { ($0.from.y, $0.left) < ($1.from.y, $1.left) }) {
            if let last = levels.indices.last, abs(levels[last].y - line.from.y) < 0.06, line.left < levels[last].right + 0.6, line.right > levels[last].left - 0.6 {
                // The edge of a beam may lie on a line of the staff: the longer one says where.
                if line.right - line.left > levels[last].right - levels[last].left { levels[last].y = line.from.y }
                (levels[last].left, levels[last].right) = (min(levels[last].left, line.left), max(levels[last].right, line.right))
            } else { levels.append((line.from.y, line.left, line.right)) }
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
            var plain: Int { isBar ? 0 : 1920 / max(1, type) * ((2 << dots) - 1) / (1 << dots) * (type == 0 ? 2 : 1) }
        }
        let ink: EngravedInk, staves: [Staff], before: System?, metre: Sheet.Time?
        let gap: Double
        var out: System
        /// The signs, lines and areas near this system.
        var glyphs: [EngravedInk.Glyph] = [], uprights: [EngravedInk.Stroke] = [], ledgers: [EngravedInk.Stroke] = [], beams: [[CGPoint]] = [], arcs: [(from: CGPoint, to: CGPoint, isUp: Bool)] = []

        init(_ ink: EngravedInk, _ staves: [Staff], before: System?, metre: Sheet.Time?) {
            (self.ink, self.staves, self.before, self.metre, out) = (ink, staves, before, metre, System(staves: staves))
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
                // LilyPond draws the thick line of a repeat or an end as an area.
                + ink.shapes.filter { $0.isFilled && !$0.isCurved && $0.box.width > 0.4 * gap && $0.box.width < gap && $0.box.height > 3.8 * gap && $0.box.maxY > top && $0.box.minY < bottom }.map { shape in
                    EngravedInk.Stroke(from: CGPoint(x: shape.box.midX, y: shape.box.minY), to: CGPoint(x: shape.box.midX, y: shape.box.maxY), width: shape.box.width)
                }
            ledgers = ink.strokes.filter { $0.isLevel && isNear($0.from.y) && $0.right - $0.left < 6 * gap && $0.width < 0.35 * gap }
            // A beam is as thick as half a space; the ground of the page is an area, too.
            beams = ink.shapes.filter { shape in
                let box = shape.box, end = shape.points.filter { $0.x < box.minX + 0.1 * box.width }.map(\.y)
                return shape.isFilled && !shape.isCurved && isNear(box.midY) && box.width > 0.6 * gap && end.max()! - end.min()! < 1.1 * gap
            }.map(\.points)
                + ink.strokes.filter { !$0.isUpright && $0.width > 0.35 * gap && isNear($0.from.y) && $0.right - $0.left > 0.6 * gap }.map { line in
                    [CGPoint(x: line.from.x, y: line.from.y - line.width / 2), CGPoint(x: line.to.x, y: line.to.y - line.width / 2), CGPoint(x: line.to.x, y: line.to.y + line.width / 2), CGPoint(x: line.from.x, y: line.from.y + line.width / 2)]
                }
            // Steeper than wide it is a slur only from one note to another: a brace and brackets around a note begin and end at one place from left to right.
            let curves = ink.shapes.filter { [gap] in $0.isCurved && isNear($0.box.midY) && $0.box.width > 0.5 * gap && $0.points.count >= 4 && ($0.box.width > $0.box.height || Self.tips($0.points).to.x - Self.tips($0.points).from.x > gap) }
            for curve in curves where curve.isFilled || !curves.contains(where: { $0.isFilled && abs($0.points[0].x - curve.points[0].x) < 0.3 && abs($0.points[0].y - curve.points[0].y) < 0.3 }) {
                let ends = curve.points.sorted { $0.x < $1.x }, box = curve.box
                let (from, to) = box.width > box.height ? (ends[0], ends[ends.count - 1]) : Self.tips(curve.points)
                arcs.append((from, to, box.minY < min(from.y, to.y) - 0.1))
            }
        }

        /// The two points of a curve that are farthest from each other, from left to right.
        private static func tips(_ points: [CGPoint]) -> (from: CGPoint, to: CGPoint) {
            func farthest(_ from: CGPoint) -> CGPoint { points.max { hypot($0.x - from.x, $0.y - from.y) < hypot($1.x - from.x, $1.y - from.y) }! }
            let one = farthest(points[0]), other = farthest(one)
            return one.x < other.x ? (one, other) : (other, one)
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
        /// The two dots of a repeat stand in the same two spaces of every staff, beside a line of several strokes: those of two chords may stand there, too.
        private mutating func findRepeats() {
            let lines = edges().filter { $0.isDouble || $0.isThick }, all = glyphs.filter { glyph in isDot(glyph) && lines.contains { glyph.x > $0.from - 1.8 * gap && glyph.x < $0.to + 1.8 * gap } }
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
            let staff = staves.indices.min { cost(glyph, staves[$0]) < cost(glyph, staves[$1]) }!
            return (staff, Int(staves[staff].place(glyph.y).rounded()))
        }
        private func cost(_ glyph: EngravedInk.Glyph, _ staff: Staff) -> Double {
            let exact = staff.place(glyph.y), place = Int(exact.rounded()), beyond = place < 0 ? -place : max(0, place - 8)
            var missing = 0.0
            for step in stride(from: 2, through: beyond, by: 2) {
                let y = staff.y(Double(place < 0 ? -step : 8 + step))
                if !ledgers.contains(where: { abs($0.from.y - y) < 0.15 * gap && $0.left < glyph.x + 0.9 * gap && $0.right > glyph.x + 0.5 * gap }) { missing += 1 }
            }
            return 10 * missing + 5 * abs(exact - Double(place)) + 0.1 * Double(beyond)
        }

        private mutating func findHeads() {
            for glyph in glyphs {
                guard case .head(let kind)? = glyph.sign else { continue }
                let own = place(glyph), staff = staves[own.staff]
                // One of the system above or below. Far from the staff it is a note only if all ledger lines lead to it.
                guard glyph.y > staff.top - 8 * gap && glyph.y < staff.bottom + 8 * gap || cost(glyph, staff) < 10, !others.contains(where: { cost(glyph, $0) < cost(glyph, staff) }) else { continue }
                heads.append(Head(glyph: glyph, staff: own.staff, place: own.place, kind: kind))
            }
            heads.sort { ($0.glyph.x, $0.glyph.y) < ($1.glyph.x, $1.glyph.y) }
            // Fonts for notes are as large as the staff is high: where small notes are more than the others, these still say what is usual.
            let sizes = heads.map(\.glyph.size).sorted(), full = sizes.filter { $0 > 3.2 * gap }, most = full.isEmpty ? sizes : full
            usual = most.dropFirst(most.count / 2).first ?? 1
        }
        /// Nearer to this system than to any other on the page.
        private func isOwn(_ y: Double) -> Bool { y >= reach.from && y <= reach.to }
        var reach = (from: -Double.infinity, to: Double.infinity)
        /// The nearest staves of the lines of music above and below: a note far from its staff may stand nearer to them than to its own.
        var others: [Staff] = []

        private mutating func findStems() {
            let bars = Set(edges().flatMap { [$0.from, $0.to] })
            let lines = uprights.filter { !bars.contains($0.from.x) && $0.bottom - $0.top > 1.2 * gap && $0.width < 0.4 * gap }
            func rises(_ line: EngravedInk.Stroke, _ head: Head) -> Bool { (0.95...1.75).contains(off(line.from.x, head)) && abs(line.bottom - head.glyph.y) < 0.45 * gap }
            func hangs(_ line: EngravedInk.Stroke, _ head: Head) -> Bool { (-0.25...0.4).contains(off(line.from.x, head)) && abs(line.top - head.glyph.y) < 0.45 * gap }
            for line in lines {
                // A bracket that shows what one hand takes has hooks and no head.
                let foot = heads.first { rises(line, $0) }, head = heads.first { hangs(line, $0) }
                guard (foot == nil) != (head == nil) else {
                    guard let foot, let head else { continue }
                    // From one head to another: the stem of both, or of two voices that cross each has its own.
                    let others = lines.filter { abs($0.from.x - line.from.x) > 0.1 * gap }, beside = abs(off(line.from.x, head) - 0.05)
                    let isOther = others.contains { hangs($0, head) && abs(off($0.from.x, head) - 0.05) < beside }
                    if isOther || !others.contains(where: { rises($0, foot) }) { stems.append(Stem(stroke: line, isUp: true)) }
                    if !isOther { stems.append(Stem(stroke: line, isUp: false)) }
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
            // A stem goes on beyond its last head: one at its tip is that of another stem.
            for head in heads.indices where heads[head].stems.count > 1 {
                func rest(_ stem: Int) -> Double { stems[stem].isUp ? heads[head].glyph.y - stems[stem].stroke.top : stems[stem].stroke.bottom - heads[head].glyph.y }
                for index in heads[head].stems where rest(index) < 1.5 * gap && heads[head].stems.contains(where: { rest($0) > 2 * gap }) {
                    stems[index].heads.removeAll { $0 == head }
                    heads[head].stems.removeAll { $0 == index }
                }
            }
            // Between two stems it is that of the one beside whose other heads it stands.
            for head in heads.indices where heads[head].stems.count == 2 && stems[heads[head].stems[0]].isUp != stems[heads[head].stems[1]].isUp {
                for index in heads[head].stems where heads[head].stems.count == 2 {
                    let x = stems[index].stroke.from.x, others = stems[index].heads.filter { heads[$0].stems == [index] }.map { off(x, heads[$0]) }.filter { stems[index].isUp ? $0 > 0.9 : $0 < 0.5 }.sorted()
                    guard !others.isEmpty, abs(off(x, heads[head]) - others[others.count / 2]) > 0.2 else { continue }
                    stems[index].heads.removeAll { $0 == head }
                    heads[head].stems.removeAll { $0 == index }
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
            // Both voices on one stem are drawn twice.
            for index in stems.indices where !stems[index].heads.isEmpty {
                let own = Set(stems[index].heads)
                if stems.indices.contains(where: { $0 != index && stems[$0].isUp == stems[index].isUp && abs(stems[$0].stroke.from.x - stems[index].stroke.from.x) < 0.1 * gap && own.isSubset(of: stems[$0].heads) && (own.count < stems[$0].heads.count || $0 < index) }) { stems[index].heads = [] }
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
            let own = glyphs.filter { glyph in isDot(glyph) && !repeats.contains { abs($0 - glyph.x) < 0.1 * gap } && glyph.x > right && glyph.x < right + 2.4 * gap && places.contains { abs(staff.place(glyph.y) - $0) < 1.3 }
                // Behind the next note it is that one's.
                && !heads.contains { $0.glyph.x > right + 0.15 * gap && $0.glyph.x + 0.9 * gap < glyph.x && abs($0.glyph.y - glyph.y) < 0.7 * gap } }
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
                items.append(Item(heads: [index], rest: nil, staff: own.staff, x: own.glyph.x, isUp: nil, type: own.kind, dots: dots(own.glyph.x + 1.3 * gap, [Double(own.place)], staves[own.staff]), place: Double(own.place), isGrace: false))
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

        /// Notes under one beam, from left to right.
        var beamed: [[Int]] = []
        /// These, and the same with the rest beside them.
        private var groups: [[Int]] = []
        /// Those with a number that says only how many they are.
        private var numbered: [(run: [Int], actual: Int)] = []
        /// Those under each single beam: a triplet of short notes beside a longer one.
        private var runs: [[Int]] = []
        private mutating func findBeamed() {
            for corners in beams {
                let from = corners.map { Double($0.x) }.min()!, to = corners.map { Double($0.x) }.max()!
                func isUnder(_ stem: Stem) -> Bool {
                    let x = Double(stem.stroke.from.x)
                    guard x > from - 0.15 * gap, x < to + 0.15 * gap else { return false }
                    let y = Self.middle(corners, at: x)
                    return y > stem.stroke.top - 0.6 * gap && y < stem.stroke.bottom + 0.6 * gap
                }
                let own = stems.filter(isUnder)
                let under = items.indices.filter { item in !items[item].isGrace && own.contains { !Set($0.heads).isDisjoint(with: items[item].heads) && $0.isUp == items[item].isUp } }
                if !under.isEmpty {
                    runs.append(under)
                    let old = beamed.filter { !Set($0).isDisjoint(with: under) }
                    beamed.removeAll { !Set($0).isDisjoint(with: under) }
                    beamed.append(Set(old.flatMap { $0 } + under).sorted { items[$0].x < items[$1].x })
                    continue
                }
                // Beams that touch no stem, between two notes of one length: a tremolo. Both are written as long as both together.
                guard let two = items.indices.first(where: { $0 > 0 && items[$0].rest == nil && !items[$0].isGrace && items[$0].x > to - 0.3 * gap }) else { continue }
                guard let one = items.indices.last(where: { $0 < two && items[$0].staff == items[two].staff && items[$0].rest == nil && !items[$0].isGrace && items[$0].type == items[two].type && items[$0].dots == items[two].dots && items[$0].x < from }),
                      (1...4).contains(items[one].type), to - from > 0.35 * (items[two].x - items[one].x), !items.indices.contains(where: { $0 > one && $0 < two && items[$0].staff == items[one].staff && items[$0].isUp == items[one].isUp }) else { continue }
                let ys = (items[one].heads + items[two].heads).map { Double(heads[$0].glyph.y) } + stems.filter { !Set($0.heads).isDisjoint(with: items[one].heads + items[two].heads) }.flatMap { [$0.stroke.top, $0.stroke.bottom] }, y = Self.middle(corners, at: (from + to) / 2)
                guard y > ys.min()! - gap, y < ys.max()! + gap else { continue }
                let count = (items[one].marks.first { $0.hasPrefix("tremolo-to-") }.flatMap { Int($0.dropFirst(11)) } ?? 0) + 1
                items[one].marks = items[one].marks.filter { !$0.hasPrefix("tremolo-to-") }.union(["tremolo-to-\(count)"])
                for index in [one, two] { (items[index].actual, items[index].normal, items[index].own) = (2, 1, items[index].plain / 2) }
            }
            beamed.sort { items[$0[0]].x < items[$1[0]].x }
            // A rest beside a beam may be one of three.
            groups = beamed
            for run in beamed where Set(run.map { items[$0].plain }).count == 1 {
                let line = items.indices.filter { items[$0].staff == items[run[0]].staff && !items[$0].isGrace }.sorted { items[$0].x < items[$1].x }
                guard let from = line.firstIndex(of: run[0]), let to = line.firstIndex(of: run[run.count - 1]) else { continue }
                func isRest(_ place: Int) -> Bool { line.indices.contains(place) && items[line[place]].rest != nil && items[line[place]].plain == items[run[0]].plain }
                if isRest(from - 1) { groups.append([line[from - 1]] + run) }
                if isRest(to + 1) { groups.append(run + [line[to + 1]]) }
            }
        }

        /// Where the numbers of triplets and the like stand: they are none for fingers.
        private var counts: Set<CGPoint> = []
        /// A slanted number, with a bracket or without, says how many notes share the time of fewer.
        private mutating func findTuplets(_ edges: [Edge]) {
            var numbers: [(actual: Int, normal: Int?, x: Double, left: Double, right: Double, y: Double)] = []
            for line in EngravedPage.lines(ink) where isOwn(line.y) && line.size > gap && line.size < 3.2 * gap && ["ital", "obli"].contains(where: line.font.lowercased().contains) {
                guard let match = line.text.trimmingCharacters(in: .whitespaces).wholeMatch(of: #/(\d{1,2})(?::(\d{1,2}))?/#), let actual = Int(match.1) else { continue }
                // "33": the number of each staff, one beside the other.
                if actual > 15, actual % 11 == 0, match.2 == nil, line.left > staves[0].left + gap {
                    let half = (line.right - line.left) / 2
                    for left in [line.left, line.left + half] { numbers.append((actual / 11, nil, left + half / 2, left, left + half, line.y - 0.35 * line.size)) }
                }
                guard (2...15).contains(actual) else { continue }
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
                    let voices = runs.filter { $0.allSatisfy(here.contains) } + ([nil, true, false] as [Bool?]).map { voice in here.filter { voice == nil || items[$0].isUp == voice || items[$0].isUp == nil } }
                    for (kind, all) in voices.enumerated() {
                        if kind == voices.count - 3, zip(all, all.dropFirst()).contains(where: { abs(items[$0].x - items[$1].x) < 0.9 * gap }) { continue }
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
                                if first == nil || last == nil {
                                    let run = Array(all[start...stop])
                                    if run.contains(where: { items[$0].type < 8 }) { cost += 1 }
                                    if !runs.contains(run) { cost += 2 }
                                }
                                if cost < best?.cost ?? 6 { best = (cost, Array(all[start...stop])) }
                            }
                        }
                    }
                }
                guard let run = best?.run else { say(number.x, "a triplet without its notes"); continue }
                counts.insert(CGPoint(x: number.left, y: number.y))
                share(run, number.actual, number.normal ?? Self.shares(number.actual).last!)
                if number.normal == nil { numbered.append((run, number.actual)) }
            }
        }
        /// So many notes in the time of so many.
        private mutating func share(_ run: [Int], _ actual: Int, _ normal: Int) {
            var sum = 0
            for index in run {
                let before = (sum * normal + actual / 2) / actual
                sum += items[index].plain
                (items[index].actual, items[index].normal, items[index].own) = (actual, normal, (sum * normal + actual / 2) / actual - before)
            }
        }
        /// In the time of how many others so many notes are, where the page does not say it: five in that of four. In a metre of dotted beats such a beat holds three, six or
        /// twelve: there five are in the time of three, or of six; the likeliest first.
        private static func shares(_ count: Int, in time: Sheet.Time = Sheet.Time()) -> [Int] {
            let plain = count & (count - 1) == 0 ? count / 2 * 3 / (count > 2 ? 2 : 1) : 1 << (Int.bitWidth - 1 - count.leadingZeroBitCount)
            guard time.beats % 3 == 0, time.unit >= 8 || time.beats > 3, [5, 7, 9, 10, 11, 13, 14, 15].contains(count) else { return [plain] }
            let dotted = count < 6 ? 3 : count < 12 ? 6 : 12
            return (4 * dotted < 3 * count ? [dotted, 2 * dotted] : [dotted]) + [plain]
        }
        /// The groups of a bar whose number says only how many they are: each kind gets the share with which the bar comes out even.
        private mutating func share(_ notes: [Int], _ time: Sheet.Time) {
            let own = numbered.filter { $0.run.allSatisfy(notes.contains) }, kinds = own.map { [$0.actual, $0.run.reduce(0) { $0 + items[$1].plain }] }
            var ways: [[[Int]: Int]] = [[:]]
            for kind in Set(kinds).sorted(by: { ($0[0], $0[1]) < ($1[0], $1[1]) }) { ways = ways.flatMap { way in Self.shares(kind[0], in: time).map { way.merging([kind: $0]) { a, _ in a } } } }
            func take(_ way: [[Int]: Int]) { for (group, kind) in zip(own, kinds) { share(group.run, group.actual, way[kind]!) } }
            guard ways.count > 1 else { return }
            let costs = ways.prefix(81).map { way in take(way); return tried(notes, time, Way()).cost }
            take(ways[costs.firstIndex(of: costs.min()!)!])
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
            // A line of a staff is no dash, nor is one that leads to a note beyond it.
            func isOfStaff(_ line: EngravedInk.Stroke) -> Bool {
                staves.indices.contains { staff in
                    let place = staves[staff].place(line.from.y)
                    if (-0.2...8.2).contains(place) { return abs(place - 2 * (place / 2).rounded()) < 0.2 }
                    return line.right - line.left < 6 * gap && heads.contains { $0.staff == staff && line.left < $0.glyph.x + 0.6 * gap && line.right > $0.glyph.x + 0.6 * gap && (place < 0 ? Double($0.place) < place + 0.5 : Double($0.place) > place - 0.5) }
                }
            }
            for sign in signs {
                // Above the staff it is meant for, or below it.
                let near = staves.indices.min { min(abs(staves[$0].top - sign.y), abs(staves[$0].bottom - sign.y)) < min(abs(staves[$1].top - sign.y), abs(staves[$1].bottom - sign.y)) }!, isAbove = sign.y < staves[near].top + 2 * gap
                var end = sign.right
                for line in ink.strokes.filter({ $0.isLevel && $0.width < 0.3 * gap && $0.from.y < sign.y + 0.5 * gap && $0.from.y > sign.y - 2.5 * gap && $0.right > sign.right && !isOfStaff($0) }).sorted(by: { $0.left < $1.left }) where line.left < end + 3 * gap { end = max(end, line.right) }
                if end < sign.right + gap { said.append((sign.x, "an octave line without its end")) }
                // Where it ends with a hook, no note behind that is under it, however close.
                let hasHook = ink.strokes.contains { !$0.isLevel && abs($0.from.x - $0.to.x) < 0.1 * gap && abs($0.from.x - end) < 0.3 * gap && $0.top < sign.y + 0.5 * gap && $0.bottom > sign.y - 2.5 * gap && $0.bottom - $0.top < 2 * gap }
                octaves.append((near, sign.x - gap, end + (hasHook ? -0.6 : 0.3) * gap, isAbove ? sign.count : -sign.count))
            }
        }

        /// Where a line changes its key or metre: written at its beginning or behind a bar line.
        private var keySigns: Set<CGPoint> = []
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
                var found: [Int?] = [], signs: [CGPoint] = []
                for staff in staves.indices {
                    // The key stands behind the clef; another one may follow it.
                    let first = glyphs.filter { glyph in if case .accidental? = glyph.sign { return glyph.x > from && glyph.x < next && (-3.5...10.5).contains(staves[staff].place(glyph.y)) && isOwn(glyph.y) }; return false }.map(\.x).min() ?? next
                    let clef = clefs.last { $0.clef.staff == staff && $0.x > from && $0.x < first }?.x ?? from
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
                        if value == 0 { isTaken = true; signs.append(glyph.at); continue }
                        guard abs(value) == 1, sign == 0 || sign == value, letters.count < 7, letter == (value > 0 ? [3, 0, 4, 1, 5, 2, 6] : [6, 2, 5, 1, 4, 0, 3])[letters.count] else { break }
                        sign = value
                        letters.append(letter)
                        signs.append(glyph.at)
                    }
                    found.append(number == 0 || isTaken || !letters.isEmpty ? sign * letters.count : nil)
                }
                let all = found.compactMap { $0 }
                if let first = all.first {
                    if Set(all).count > 1 { say(from + gap, "the staves differ in their key: \(all)") }
                    if number == 0 || all.count == staves.count { keys.append((from, first)); keySigns.formUnion(signs) }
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
            out.isStrange = staves.count > 2 || glyphs.contains { $0.sign == .octaveClef && isOwn($0.y) } || out.time == nil && before == nil && metre == nil && hasUnknown()
                || glyphs.contains { glyph in glyph.sign == nil && glyph.text == "8" && clefs.contains { $0.x < glyph.x + gap && $0.x > glyph.x - 2.5 * gap && (9.0...15).contains(staves[$0.clef.staff].place(glyph.y)) } }
            out.isLast = edges.last.map { $0.isThick && !$0.opens && $0.to > staves[0].right - 2 * gap } ?? false
            // A repeat that opens at the beginning of the line stands behind the key.
            var opens = false
            if let first = edges.first, !items.contains(where: { $0.x < first.from }) { opens = first.opens; edges.removeFirst() }
            if edges.last.map({ $0.to < staves[0].right - 2 * gap }) ?? true { edges.append(Edge(from: staves[0].right, to: staves[0].right)) }
            findBeamed()
            findTuplets(edges)
            alter(edges, signs.keys)
            fingers()
            var time = out.time ?? metre ?? Sheet.Time()
            let isMetred = !signs.times.isEmpty || metre != nil
            // A repeat at the end of a line does not end the piece.
            out.metre = out.isLast && edges.last?.closes != true ? nil : signs.times.last?.time ?? metre
            /// Notes, columns and changes of each bar; its first tick on the line.
            var bars: [(own: [Int], columns: [Column], bar: Sheet.Bar, from: Double, to: Double)] = [], now = 0
            var from = staves[0].left
            for edge in edges {
                let own = items.indices.filter { items[$0].x > from && items[$0].x < edge.from }
                guard !own.isEmpty else { from = edge.to; opens = edge.opens; continue }
                var bar = Sheet.Bar()
                if let new = signs.times.last(where: { $0.x > from - gap && $0.x < edge.from }), !bars.isEmpty { bar.time = new.time; time = new.time }
                if let new = signs.keys.dropFirst().last(where: { $0.x > from - gap && $0.x < edge.from }) { bar.sharps = new.sharps }
                let number = bars.count, columns = timed(own, time, number, isMetred: isMetred)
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
                let signs = pedals(own.columns, number == 0 ? 0 : bars[number - 1].to, number == bars.count - 1 ? .infinity : own.to)
                if !signs.isEmpty { own.bar.signs = signs }
                out.bars.append(own.bar)
                out.edges.append((own.from, own.to))
                out.columns.append(own.columns.map { ($0.x, $0.tick) })   // no fault: only tools/engraved.swift reads them
            }
            for (x, text) in said { out.doubts.append((out.edges.firstIndex { x < $0.to } ?? max(0, out.edges.count - 1), text)) }
            return out
        }

        var signed: Set<Int> = []
        /// The sharps, flats and naturals that a note here has, and those that none has.
        private(set) var taken: Set<CGPoint> = [], lost: [CGPoint] = []
        /// Sharps and flats hold to the end of the bar, on their own line, and over a tie.
        private mutating func alter(_ edges: [Edge], _ keys: [(x: Double, sharps: Int)]) {
                        var before: [Int: [Int]] = [:]
            for glyph in glyphs where glyph.isUnknownAccidental && isOwn(glyph.y) { say(glyph.x, "a sign before a note that is not known") }
            for index in glyphs.indices {
                guard case .accidental(let value)? = glyphs[index].sign, !keySigns.contains(glyphs[index].at) else { continue }
                let glyph = glyphs[index]
                let own = heads.indices.filter { let away = heads[$0].glyph.x - glyph.x; return away > 0.4 * gap && away < 5 * gap && abs(staves[heads[$0].staff].y(Double(heads[$0].place)) - glyph.y) < 0.25 * gap }.min { heads[$0].glyph.x < heads[$1].glyph.x }
                guard let own, isOwn(glyph.y) || heads[own].glyph.x - glyph.x < 2.1 * gap, !edges.contains(where: { $0.from > glyph.x + glyph.width && $0.from < heads[own].glyph.x }) else {
                    // One above or below a turn or a trill is for the ornament.
                    if isOwn(glyph.y), !glyphs.contains(where: { $0.isOrnament && abs($0.x - glyph.x) < 1.5 * gap && abs($0.y - glyph.y) < 4 * gap }) { lost.append(glyph.at) }
                    continue
                }
                signed.insert(own)
                taken.insert(glyph.at)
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

        private mutating func timed(_ own: [Int], _ time: Sheet.Time, _ number: Int, isMetred: Bool) -> [Column] {
            // A rest in the middle of an empty bar lasts as long as the bar, and so do those of both hands above each other.
            let isEmpty = own.allSatisfy { items[$0].rest != nil && items[$0].type == 1 && abs(items[$0].x - items[own[0]].x) < gap }
            for index in own where items[index].rest != nil && items[index].type == 1 {
                items[index].isBar = time.ticks <= 1920 || isEmpty || !own.contains { $0 != index && abs(items[$0].x - items[index].x) < gap }
            }
            let notes = own.filter { !items[$0].isGrace && !items[$0].isBar }
            share(notes, time)
            // A dot beside two voices on one place may be of both or of one of them: the way in which the bar comes out even.
            let dotted = notes.filter { items[$0].dots > 0 }
            let pairs = dotted.flatMap { first in dotted.filter { $0 > first && items[$0].staff == items[first].staff && abs(items[$0].x - items[first].x) < 2.1 * gap && items[$0].isUp != items[first].isUp && isDoubtful(first, $0) }.map { (first, $0) } }.prefix(4)
            var ways: [[Int: Int]] = [[:]]
            for (first, second) in pairs { ways = ways.flatMap { way in [way, way.merging([second: 0]) { a, _ in a }, way.merging([first: 0]) { a, _ in a }] } }
            // Where two heads stand side by side, the other staff may stand between them, or its next note may be as near.
            var best = Way(), cost = Int.max
            for across in [1, 1.6] {
                for dots in ways {
                    let way = Way(across: across, dots: dots), own = tried(notes, time, way).cost
                    if own < cost { (best, cost) = (way, own) }
                }
            }
            // A bar that is only shorter, all voices to the same end, is one: an upbeat, or a part of one at a repeat.
            if cost > 0, isMetred, !(cost == 1 && tried(notes, time, best).isShort), let even = even(notes, time, best) { best = even }
            take(best, time)
            var (columns, ends, _) = laid(notes, time, best)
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
            if ends.count > 1 { say(columns.last?.x ?? 0, "the voices end at different times: \(ends.sorted().map { Double($0) / 480 })") } else if end < time.ticks, !isEven(notes, end) { say(columns.last?.x ?? 0, "the staves end at different times") }
            if !columns.isEmpty { columns[columns.count - 1].end = end } else { columns = [Column(x: 0, tick: 0, end: time.ticks, items: [])] }
            for index in own where items[index].isGrace { items[index].start = columns.first { $0.x > items[index].x }?.tick ?? end }
            return columns
        }

        /// Whether a dot can be meant for either.
        private func isDoubtful(_ first: Int, _ second: Int) -> Bool { items[first].heads.contains { one in items[second].heads.contains { abs(heads[one].place - heads[$0].place) < 2 } } }

        /// One way to read a bar: how near notes of both staves stand that sound together, which dots count, which notes begin a column of their own or
        /// belong to the one before although they stand farther away, and which beams are triplets or the like without a number.
        private struct Way { var across = 1.0, dots: [Int: Int] = [:], splits: Set<Int> = [], joins: Set<Int> = [], groups: Set<Int> = [] }
        private mutating func take(_ way: Way, _ time: Sheet.Time) {
            for (index, dots) in way.dots { items[index].dots = dots }
            // From left to right: a rest between two beams would be one of either, and the first that takes notes has them.
            for group in way.groups.sorted() {
                let run = groups[group]
                guard let count = implied(run) else { continue }
                // Without a number it is what fills dotted beats, where there are such.
                let all = run.reduce(0) { $0 + items[$1].plain }, shares = Self.shares(count, in: time)
                share(run, count, shares.first { all * $0 % (count * 3 * 1920 / time.unit) == 0 } ?? shares.last!)
            }
        }
        /// How many notes of one kind a beam holds that can be in the time of fewer: a triplet also with a longer and a shorter one.
        private func implied(_ run: [Int]) -> Int? {
            guard run.count > 1, run.allSatisfy({ items[$0].actual == 1 && items[$0].own == nil }), Set(run.map { items[$0].staff }).count == 1 else { return nil }
            let all = run.reduce(0) { $0 + items[$1].plain }
            if Set(run.map { items[$0].plain }).count == 1 { return [3, 5, 6, 7, 9, 10, 11, 12, 13].contains(run.count) ? run.count : nil }
            guard all % 3 == 0 else { return nil }   // no fault: no sum of written lengths lies one or two ticks above three times one of these
            return [960, 480, 240, 120, 60].contains(all / 3) ? 3 : nil
        }
        private mutating func tried(_ notes: [Int], _ time: Sheet.Time, _ way: Way) -> (cost: Int, orphans: Int, isShort: Bool) {
            let kept = items
            defer { items = kept }
            take(way, time)
            let own = laid(notes, time, way)
            // A note that begins when nothing on its staff ends.
            let ends = Set(notes.map { [items[$0].staff, items[$0].start + items[$0].ticks] })
            var orphans = notes.count { items[$0].start > 0 && !ends.contains([items[$0].staff, items[$0].start]) }
            // Notes so near to each other are near in time, too.
            let steps = zip(own.columns, own.columns.dropFirst()).map { (time: $1.tick - $0.tick, isSplit: $1.items.first.map(way.splits.contains) ?? false) }
            if let least = steps.filter({ !$0.isSplit }).map(\.time).min() { orphans += steps.count { $0.isSplit && $0.time > least } }
            return (own.cost, orphans, own.ends.max() ?? 0 < time.ticks)
        }
        /// The way with the fewest changes in which a bar comes out even that did not; none if there is no such way.
        private mutating func even(_ notes: [Int], _ time: Sheet.Time, _ first: Way) -> Way? {
            var now = first, (cost, orphans, _) = tried(notes, time, first)
            let begun = orphans
            let possible = groups.indices.filter { groups[$0].allSatisfy(notes.contains) && implied(groups[$0]) != nil }
            // Beams with as many notes are read alike: one, all of a staff, or all.
            var sets = possible.map { Set([$0]) }
            for count in Set(possible.map { groups[$0].count }) {
                let alike = possible.filter { groups[$0].count == count }
                sets += [Set(alike)] + [0, 1].map { staff in Set(alike.filter { items[groups[$0][0]].staff == staff }) }
            }
            sets = Set(sets.filter { !$0.isEmpty }).sorted { ($0.count, $0.min()!) < ($1.count, $1.min()!) }
            func moves(_ way: Way) -> [Way] {
                var out: [Way] = []
                for set in sets where way.groups.isDisjoint(with: set) { var own = way; own.groups.formUnion(set); out.append(own) }
                for (one, two) in zip(notes, notes.dropFirst()) {
                    let away = (items[two].x - items[one].x) / gap
                    // Two voices of one staff that stand side by side sound together.
                    let isPair = items[one].staff == items[two].staff && away < 1.55
                    if away > 0.15, away < 2.6, !isPair, !way.splits.contains(two), !way.joins.contains(two) { var own = way; own.splits.insert(two); out.append(own) }
                    if away > 0.9, away < 3.3, !way.splits.contains(two), !way.joins.contains(two) { var own = way; own.joins.insert(two); out.append(own) }
                }
                return out
            }
            var looks = 0
            for _ in 0..<6 {
                var found: (cost: Int, orphans: Int, way: Way)?
                func look(_ way: Way) {
                    looks += 1
                    let own = tried(notes, time, way)
                    if own.cost < cost, own.orphans <= begun, (own.cost, own.orphans) < (found?.cost ?? .max, found?.orphans ?? .max) { found = (own.cost, own.orphans, way) }
                }
                let all = moves(now)
                for way in all { look(way) }
                if found == nil, all.count < 40 { for way in all where looks < 2000 { for next in moves(way) { look(next) } } }
                // A bar that is shorter than the metre, as an upbeat is, comes out even when its voices end together.
                guard let found else { return cost == 1 && now.groups != first.groups && orphans <= begun ? now : nil }
                (cost, orphans, now) = found
                if cost == 0 { return orphans <= begun ? now : nil }
            }
            return nil
        }

        /// Notes in columns: the next column sounds when the shortest note so far ends. `cost`: how badly it comes out.
        private mutating func laid(_ notes: [Int], _ time: Sheet.Time, _ way: Way) -> (columns: [Column], ends: Set<Int>, cost: Int) {
            let across = way.across
            var columns: [Column] = []
            for index in notes {
                let item = items[index]
                if let last = columns.indices.last {
                    let isSame = columns[last].items.contains { items[$0].staff == item.staff && items[$0].isUp == item.isUp && item.isUp != nil }
                    // A rest stands closer to the note that it sounds with than two notes side by side do.
                    let isClose = columns[last].items.contains { abs(items[$0].x - item.x) < (items[$0].staff != item.staff ? across : (items[$0].rest == nil) != (item.rest == nil) ? 1.4 : items[$0].type < 2 && item.type < 2 ? 2.6 : 1.95) * gap }
                    if !way.splits.contains(index), !isSame && isClose || way.joins.contains(index) { columns[last].items.append(index); continue }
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
            if let end = ends.max(), end < time.ticks, !isEven(notes, end) { cost += 1 }
            return (columns, ends, cost + min(3, max(0, ends.count - 1)) + ((ends.max() ?? 0) == time.ticks ? 0 : (ends.max() ?? 0) > time.ticks ? 2 : 1))
        }

        /// Whether each staff that has notes or rests has them up to the end of the bar, and each of its voices where two of them sound at once.
        private func isEven(_ notes: [Int], _ end: Int) -> Bool {
            func last(_ own: [Int]) -> Int { own.map { items[$0].start + items[$0].ticks }.max() ?? end }
            return Dictionary(grouping: notes) { items[$0].staff }.values.allSatisfy { own in
                let isTwo = zip(own, own.dropFirst()).contains { items[$1].start < items[$0].start + items[$0].ticks }
                return last(own) == end && (!isTwo || [true, false].allSatisfy { isUp in last(own.filter { items[$0].isUp == isUp }) == end })
            }
        }

        private mutating func voices(_ own: [Int], _ end: Int, _ number: Int) -> [Sheet.Voice] {
            var out: [Sheet.Voice] = []
            for staff in 0..<max(2, staves.count) {
                let here = own.filter { items[$0].staff == staff }.sorted { (items[$0].start, items[$0].isGrace ? items[$0].x : .infinity, items[$0].place) < (items[$1].start, items[$1].isGrace ? items[$1].x : .infinity, items[$1].place) }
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
                        if !item.isGrace, item.start < until[part] {
                            // The other voice, or one more: a third or fourth begins where a note on this staff ends, or with the bar.
                            if let other = parts.indices.first(where: { $0 != part && item.start >= until[$0] }) { part = other } else {
                                part = parts.count
                                parts.append([]); until.append(0)
                            }
                        }
                    }
                    if !item.isGrace { until[part] = max(until[part], item.start + item.ticks) }
                    parts[part].append(index)
                }
                if parts.count > 4 { say(items[notes[0]].x, "more than four voices on one staff") }
                for part in parts.indices where part == 0 || isTwo {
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
                    if events.isEmpty, part == 0 || !whole.isEmpty { events = [Sheet.Event(length: Sheet.Length(type: 0), marks: whole.reduce(into: []) { $0.formUnion(items[$1].marks) })] } else if now < end, !events.isEmpty { events.append(gap(end - now)) }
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

        /// A tie runs from the right half of one head to the left half of the next; a slur between notes of one pitch runs from middle to middle, or begins at a small note between them.
        private func isTie(_ arc: (from: CGPoint, to: CGPoint, isUp: Bool), _ one: Int, _ other: Int) -> Bool {
            // From a small note the curve is short: a tie is level and close to both heads.
            if items.contains(where: { $0.isGrace && $0.heads.contains(one) }) {
                let first = arc.from.y - heads[one].glyph.y, last = arc.to.y - heads[other].glyph.y
                return abs(first - last) < 0.05 * gap && abs(first) < gap
            }
            return off(arc.from.x, heads[one]) - off(arc.to.x, heads[other]) > EngravedPage.tied
                && !items.contains { item in item.isGrace && item.heads.contains { heads[$0].glyph.x > heads[one].glyph.x && heads[$0].glyph.x < heads[other].glyph.x && (-0.3...1.6).contains(off(arc.from.x, heads[$0])) && abs(heads[$0].glyph.y - arc.from.y) < 1.9 * gap } }
        }
        private var isLilyPond: Bool { heads.first.map { head in ["emmentaler", "feta"].contains(where: head.glyph.font.lowercased().contains) } ?? false }
        /// Notes that are held into the next one: item and head.
        var ties: Set<[Int]> = []
        private mutating func curves() {
            let last = items.map(\.x).max() ?? 0, first = items.map(\.x).min() ?? 0, end = items.filter { !$0.isGrace }.map { $0.at + $0.ticks }.max() ?? 0
            // From left to right: a sharp or flat goes on over one tie after the other.
            for (number, arc) in arcs.sorted(by: { $0.from.x < $1.from.x }).enumerated() {
                let id = Int(staves[0].top) * 100 + number + 1
                /// How far a head stands from an end of the curve.
                func away(_ item: Int, _ head: Int, _ end: CGPoint, isLeft: Bool, below: Double = 1.9) -> Double? {
                    let x = heads[head].glyph.x + 0.7 * gap, across = (end.x - x) / gap, down = abs(heads[head].glyph.y - end.y) / gap
                    guard down < below, isLeft ? (-0.9...2.6).contains(across) : (-2.6...0.9).contains(across) else { return nil }
                    // The upper voice has its ties above, the lower one below.
                    return abs(across) + down + (items[item].isUp.map { $0 == arc.isUp ? 0 : 0.6 } ?? 0)
                }
                func near(_ end: CGPoint, isLeft: Bool, below: Double = 1.9) -> [(item: Int, head: Int, away: Double)] {
                    items.indices.flatMap { item in items[item].heads.compactMap { head in away(item, head, end, isLeft: isLeft, below: below).map { (item, head, $0) } } }
                }
                let left = near(arc.from, isLeft: true), right = near(arc.to, isLeft: false)
                /// A note and the next one of the same height, right behind it, that this curve can tie. Where LilyPond ties a whole chord, not one that has its tie already.
                func tied(_ left: [(item: Int, head: Int, away: Double)], _ right: [(item: Int, head: Int, away: Double)]) -> [((item: Int, head: Int, away: Double), (item: Int, head: Int, away: Double))] {
                    left.filter { !isLilyPond || !ties.contains([$0.item, $0.head]) }.flatMap { one in
                        right.filter { other in
                            heads[one.head].staff == heads[other.head].staff && heads[one.head].place == heads[other.head].place && one.item != other.item
                                && items[one.item].at + (items[one.item].isGrace ? 0 : items[one.item].ticks) == items[other.item].at && isTie(arc, one.head, other.head)
                        }.map { (one, $0) }
                    }
                }
                var pairs = tied(left, right)
                // Where voices are close LilyPond moves a tie up or down from its notes; it still runs from behind the one to before the other. Its slurs run from middle to middle.
                if pairs.isEmpty, isLilyPond {
                    pairs = tied(near(arc.from, isLeft: true, below: 3.4), near(arc.to, isLeft: false, below: 3.4)).filter { abs(arc.from.y - arc.to.y) < 0.05 * gap && off(arc.from.x, heads[$0.0.head]) - off(arc.to.x, heads[$0.1.head]) > 1.1 }
                }
                if let (one, other) = pairs.min(by: { $0.0.away + $0.1.away < $1.0.away + $1.1.away }) {
                    ties.insert([one.item, one.head])
                    if items[one.item].bar != items[other.item].bar, !signed.contains(other.head) { heads[other.head].alter = heads[one.head].alter }
                } else if right.isEmpty && arc.to.x > last + 1.5 * gap || isLilyPond && arc.to.x > staves[0].right - 0.6 * gap, let one = left.filter({ items[$0.item].at + items[$0.item].ticks >= end && !(isLilyPond && ties.contains([$0.item, $0.head])) }).min(by: { $0.away < $1.away }) {
                    ties.insert([one.item, one.head])
                    out.goesOn.append((heads[one.head].staff, step(heads[one.head].staff, heads[one.head].place, at: heads[one.head].glyph.x), off(arc.from.x, heads[one.head])))
                    out.elseOut.append((id, arc.isUp))
                    items[one.item].slurs.append(Sheet.SlurEnd(id: id, begins: true))
                } else if left.isEmpty, arc.from.x < first, let one = right.filter({ items[$0.item].at == 0 }).min(by: { $0.away < $1.away }) {
                    out.comes.append((heads[one.head].staff, step(heads[one.head].staff, heads[one.head].place, at: heads[one.head].glyph.x), off(arc.to.x, heads[one.head])))
                    out.elseIn.append((id, arc.isUp))
                    items[one.item].slurs.append(Sheet.SlurEnd(id: id, begins: false))
                } else if isOwn((arc.from.y + arc.to.y) / 2) {
                    // A slur: from the chord at its one end to the chord at its other one.
                    func chord(_ end: CGPoint) -> Int? {
                        let all = items.indices.filter { !items[$0].heads.isEmpty && abs(items[$0].x + 0.7 * gap - end.x) < 2 * gap }
                        return all.min { a, b in far(a, end) < far(b, end) }
                    }
                    func far(_ item: Int, _ end: CGPoint) -> Double {
                        let ys = items[item].heads.map { Double(heads[$0].glyph.y) } + stems.filter { $0.heads.contains { items[item].heads.contains($0) } && $0.isUp == items[item].isUp }.flatMap { [$0.stroke.top, $0.stroke.bottom] }
                        return ys.map { abs($0 - end.y) }.min()! + abs(items[item].x + 0.7 * gap - end.x)
                    }
                    if arc.to.x > last + 1.5 * gap, chord(arc.to) == nil, let one = chord(arc.from) {
                        items[one].slurs.append(Sheet.SlurEnd(id: id, begins: true))
                        out.slursOut.append((id, arc.isUp))
                    } else if arc.from.x < first, chord(arc.from) == nil, let other = chord(arc.to) {
                        items[other].slurs.append(Sheet.SlurEnd(id: id, begins: false))
                        out.slursIn.append((id, arc.isUp))
                    } else if let one = chord(arc.from), let other = chord(arc.to), one != other {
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
            }.map { (text: $0.text, left: $0.left, right: $0.right, y: $0.y - 0.35 * $0.size) }.filter { !counts.contains(CGPoint(x: $0.left, y: $0.y)) }
            var stacks: [(staff: Int, isBelow: Bool, x: Double, at: Double, all: [(y: Double, text: String)])] = []
            for word in numbers {
                // "3", or "4-5" where the finger changes on the key.
                let parts = word.text.split(omittingEmptySubsequences: false) { "-–‐".contains($0) }
                guard parts.allSatisfy({ $0.count == 1 && "12345".contains($0) }) else { continue }
                let text = parts.joined(separator: "-")
                let x = (word.left + word.right) / 2 - 0.7 * gap
                guard let head = heads.min(by: { abs($0.glyph.x - x) < abs($1.glyph.x - x) }), abs(head.glyph.x - x) < 1.4 * gap else { continue }
                var side: (staff: Int, isBelow: Bool)?
                if word.y < staves[0].top { side = (0, false) } else if word.y > staves[staves.count - 1].bottom { side = (staves.count - 1, true) } else if word.y > staves[0].bottom, word.y < staves[1].top {
                    // Between the staves: at the note that is nearer, with its stem.
                    let own = [0, 1].map { staff in heads.filter { $0.staff == staff && abs($0.glyph.x - head.glyph.x) < 1.5 * gap } }
                    let low = own[0].flatMap { one in [Double(one.glyph.y)] + one.stems.map { stems[$0].stroke.bottom } }.max().map { max($0, staves[0].bottom) }
                    let high = own[1].flatMap { one in [Double(one.glyph.y)] + one.stems.map { stems[$0].stroke.top } }.min().map { min($0, staves[1].top) }
                    side = low.map { abs(word.y - $0) } ?? .infinity <= high.map { abs($0 - word.y) } ?? .infinity ? (0, true) : (1, false)
                }
                guard let side else { continue }
                let own = stacks.firstIndex { ($0.staff, $0.isBelow) == side && ($0.x == head.glyph.x || abs($0.at - x) < 0.8 * gap) }
                if let own { stacks[own].all.append((word.y, text)) } else { stacks.append((side.staff, side.isBelow, head.glyph.x, x, [(word.y, text)])) }
            }
            for stack in stacks {
                // Each note has the numbers that are nearest to it: the next note may be as close as the other one of a second.
                let near = heads.indices.filter { head in
                    let away = abs(heads[head].glyph.x - stack.x)
                    return away < 1.5 * gap && !stacks.contains { ($0.staff, $0.isBelow) == (stack.staff, stack.isBelow) && abs(heads[head].glyph.x - $0.x) < away }
                }.sorted { (heads[$0].staff, heads[$0].place) < (heads[$1].staff, heads[$1].place) }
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
                let isOfNotes = !["fermata", "breath-mark", "caesura"].contains(name)
                // Of two voices the one on the side where the sign stands.
                func far(_ item: Int) -> Double { abs(items[item].x - glyph.x) + (items[item].isUp.map { $0 == (isAbove ?? (glyph.y < staves[staff].top + 2 * gap)) ? 0 : 0.5 * gap } ?? 0) + (items[item].rest == nil ? 0 : isOfNotes ? gap : 0.3 * gap) }
                guard let own = near.min(by: { far($0) < far($1) }) else { continue }
                // A fermata over the last bar line is that of the last notes.
                if name != "fermata", abs(items[own].x - glyph.x) > 2.5 * gap || isOfNotes && items[own].rest != nil { continue }
                items[own].marks.formUnion(name.split(separator: " ").map(String.init))
            }
        }

        /// `from`: where the bar before ends, so that a sign on the bar line is not lost.
        private func pedals(_ columns: [Column], _ from: Double, _ to: Double) -> [Sheet.Sign] {
            var out: [Sheet.Sign] = []
            for glyph in glyphs where isOwn(glyph.y) && glyph.x >= from && glyph.x < to {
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
            for (line, var system) in EngravedPage(own, metre: page == seen + 1 ? found.last?.systems.last?.metre : nil).systems.enumerated() {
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
                let ticks = EngravedPage.ticks(bar, whole: whole), begun = open.map { EngravedPage.ticks(bars(systems, $0)) } ?? 0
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
