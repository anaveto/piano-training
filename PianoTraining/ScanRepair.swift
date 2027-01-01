import CoreGraphics
import CoreText
import Foundation

/// What the picture of a page shows plainly and the reader took otherwise: an octave line that it missed, let run on or took from a finger number;
/// a change of clef that it missed; double sharps and flats that it took for naturals; turns, which it misses, or sees in a finger number. Each change
/// stands alone and can be taken back alone.
enum ScanRepair {
    struct Change: Identifiable, Equatable {
        enum Kind: String, CaseIterable { case octaveLine, clef, doubleSign, sign, turn, bar, metre, known, later }
        /// One note: its chord by bar, voice and place in the picture, which one of the chord from below, and what changes in it.
        struct Note: Equatable { let bar: Int, voice: Int, spot: CGPoint, rank: Int, steps: Int, was: Int, now: Int }
        let id: Int, kind: Kind, bars: ClosedRange<Int>, staff: Int
        /// With a place holder for the bars and the hand.
        let text: String
        var words: String {
            let bars = bars.count == 1 ? "bar \(bars.lowerBound + 1)" : "bars \(bars.lowerBound + 1) to \(bars.upperBound + 1)", first = "bar \(self.bars.lowerBound + 1)", hand = staff == 0 ? ", right hand" : ", left hand"
            return text.replacingOccurrences(of: "@bar", with: "bar \(self.bars.lowerBound + 1)").replacingOccurrences(of: "@first", with: first + " on" + hand).replacingOccurrences(of: "@", with: bars + hand)
        }
        let notes: [Note]
        /// The clef that comes in with it, in the first bar.
        var clef: Sheet.Clef?
        /// An ornament's name in MusicXML that its first note had, and the one that it gets.
        var mark: (was: String?, now: String?) = (nil, nil)
        /// Its bar before and after, where the known piece decided (KnownPiece.swift); with its slurs all that stands in it, where a later version read it otherwise (ScanKept.swift).
        struct Swap: Codable, Equatable {
            struct Arcs: Codable, Equatable { var was: [Arc], now: [Arc] }
            var was: [Sheet.Bar], now: [Sheet.Bar], arcs: Arcs? = nil
        }
        var swap: Swap?

        static func == (a: Change, b: Change) -> Bool { a.id == b.id && a.kind == b.kind && a.bars == b.bars && a.staff == b.staff && a.text == b.text && a.notes == b.notes && a.clef == b.clef && a.mark == b.mark && a.swap == b.swap }

        func made(in sheet: Sheet) -> Sheet { moved(sheet, 1) }
        func undone(in sheet: Sheet) -> Sheet { moved(sheet, -1) }
        /// For a page that comes after others: so many bars before it, and its picture that far down.
        func placed(after count: Int, down: Double, id: Int) -> Change {
            let notes = notes.map { Note(bar: $0.bar + count, voice: $0.voice, spot: CGPoint(x: $0.spot.x, y: $0.spot.y + down), rank: $0.rank, steps: $0.steps, was: $0.was, now: $0.now) }
            return Change(id: id, kind: kind, bars: bars.lowerBound + count...bars.upperBound + count, staff: staff, text: text, notes: notes, clef: clef, mark: mark, swap: swap)
        }

        private func moved(_ sheet: Sheet, _ way: Int) -> Sheet {
            var out = sheet
            // What stands beside the notes stays: signs may have come since.
            if let swap, swap.arcs != nil { out = out.with(swap, at: bars.lowerBound, back: way < 0) } else if let swap, out.bars.indices.contains(bars.lowerBound) { let own = way > 0 ? swap.now[0] : swap.was[0]; (out.bars[bars.lowerBound].voices, out.bars[bars.lowerBound].time, out.bars[bars.lowerBound].ticks, out.bars[bars.lowerBound].isRepaired) = (own.voices, own.time, own.ticks, own.isRepaired) }
            for note in notes where out.bars.indices.contains(note.bar) && out.bars[note.bar].voices.indices.contains(note.voice) {
                guard let event = out.bars[note.bar].voices[note.voice].events.firstIndex(where: { $0.spot == note.spot && $0.pitches.indices.contains(note.rank) }) else { continue }
                var pitch = out.bars[note.bar].voices[note.voice].events[event].pitches[note.rank]
                pitch.step += way * note.steps
                // Another change may have given it a sign since.
                if pitch.alter == (way > 0 ? note.was : note.now) { pitch.alter = way > 0 ? note.now : note.was }
                out.bars[note.bar].voices[note.voice].events[event].pitches[note.rank] = pitch
                if let old = way > 0 ? mark.was : mark.now { out.bars[note.bar].voices[note.voice].events[event].marks.remove(old) }
                if let new = way > 0 ? mark.now : mark.was { out.bars[note.bar].voices[note.voice].events[event].marks.insert(new) }
            }
            if let clef, out.bars.indices.contains(bars.lowerBound) {
                if way > 0 { out.bars[bars.lowerBound].clefs.append(clef) } else if let own = out.bars[bars.lowerBound].clefs.lastIndex(of: clef) { out.bars[bars.lowerBound].clefs.remove(at: own) }
            }
            return out
        }
    }

    /// `file`: what the reader wrote for this picture, which `sheet` was made from. `changes` are made in the sheet; `doubts` are not, and can be with
    /// `made(in:)`. A doubt about a whole bar has no notes: it is only a place to look at.
    static func plain(_ sheet: Sheet, file: Data, picture: CGImage, ink: ScanInk? = nil) -> (sheet: Sheet, changes: [Change], doubts: [Change]) {
        guard let root = Node.read(file) else { return (sheet, [], []) }
        let metres = (try? Sheet(root)).map { Self.metres(sheet, $0) } ?? []
        guard let ink = ink ?? ScanInk(picture) else { return (sheet, [], metres) }
        var page = Page(sheet, root, ink)
        page.clefs()
        // In a blurred picture and in thin print noise stands in rows, too.
        if !ink.isPale { page.octaveLines() }
        page.signs()
        page.turns()
        page.bars()
        return (page.changes.reduce(sheet) { $1.made(in: $0) }, page.changes, page.doubts + metres)
    }

    /// A time signature that the reader did not write: it comes from the notes (SheetRepair.swift). Each is told once.
    private static func metres(_ sheet: Sheet, _ read: Sheet) -> [Change] {
        var told: [Sheet.Time] = []
        return sheet.bars.indices.compactMap { bar in
            guard let time = sheet.bars[bar].time, bar < read.bars.count, time.ticks != read.time(at: bar).ticks || time.unit != read.time(at: bar).unit, !told.contains(time) else { return nil }
            told.append(time)
            return metre(time, at: bar, from: "notes")
        }
    }
    /// `from`: what says so.
    static func metre(_ time: Sheet.Time, at bar: Int, from: String) -> Change {
        Change(id: 1000 + bar, kind: .metre, bars: bar...bar, staff: 0, text: "The time signature of @bar is taken from the \(from): \(time.name). \(time.twin.map { "\($0.name) is as long. " } ?? "")Please compare.", notes: [])
    }
    static func doubts(_ sheet: Sheet, file: Data, picture: CGImage) -> [Change] { plain(sheet, file: file, picture: picture).doubts }

    // MARK: Octave lines in the picture

    struct OctaveLine { var from: Double, to: Double, y: Double, toY: Double, isBelow = false, count: Int, octaves = 1 }

    /// Rows of even dots or dashes that begin at an 8 or a 15. `isBelow`: 8vb, the line belongs to the staff above it.
    static func octaveLines(_ ink: ScanInk) -> [OctaveLine] {
        struct Row { var x0: Double, x1: Double, y0: Double, y1: Double, gap: Double, count: Int, eights: [(gap: Double, holes: Int, like: Double, height: Double, five: Double)] = [], isShort = false, down = 0.0, up = 0.0, isStaff = false, isThin = false }
        let u = ink.space, spots = ink.spots
        let dots = spots.indices.filter { i in
            let s = spots[i], (w, h) = (Double(s.width), Double(s.height))
            return (0.04 * u...0.62 * u).contains(h) && (0.1 * u...2 * u).contains(w) && Double(s.area) >= 0.012 * u * u && Double(s.area) > 0.5 * w * h
        }.sorted { spots[$0].x < spots[$1].x }
        let tall = spots.indices.filter { (0.9 * u...2.6 * u).contains(Double(spots[$0].height)) && (0.4 * u...3.2 * u).contains(Double(spots[$0].width)) }
        /// An 8 that touches its first dash is looked at alone.
        func wide(_ i: Int) -> Int { Double(spots[i].width) > 1.6 * u ? Int(1.2 * u) : spots[i].width }

        func next(_ i: Int, gap: Double?, lean: Double) -> Int? {
            let a = spots[dots[i]]
            for j in dots.indices[(i + 1)...] {
                let b = spots[dots[j]], dx = b.x - a.x
                if dx >= 2.6 * u { return nil }
                guard dx >= 0.2 * u, abs(b.y - a.y - lean * dx) <= 0.16 * u, Double(max(a.width, b.width)) <= 2.2 * Double(min(a.width, b.width)) + 0.1 * u else { continue }
                if let gap, !(0.6 * gap < dx && dx < 1.5 * gap), !(1.75 * gap < dx && dx < 2.3 * gap) { continue }
                return j
            }
            return nil
        }
        var used = Set<Int>(), rows: [Row] = []
        for i in dots.indices where !used.contains(i) {
            var chain = [i], j = next(i, gap: nil, lean: 0)
            while let own = j {
                chain.append(own)
                let last = chain.suffix(8).map { spots[dots[$0]] }, gaps = zip(chain, chain.dropFirst()).map { spots[dots[$1]].x - spots[dots[$0]].x }
                j = next(own, gap: ScanInk.median(gaps), lean: chain.count > 4 ? max(-0.05, min(0.05, (last.last!.y - last[0].y) / (last.last!.x - last[0].x))) : 0)
            }
            guard chain.count >= 5 else { continue }
            let own = chain.map { spots[dots[$0]] }, gaps = zip(own, own.dropFirst()).map { $1.x - $0.x }, gap = ScanInk.median(gaps)
            guard Double(gaps.count { abs($0 - gap) < 0.3 * gap }) >= 0.7 * Double(gaps.count), own.last!.x - own[0].x >= 1.8 * u, gap <= 2.2 * u else { continue }
            used.formUnion(chain)
            // A worn slur falls into dots too, but it bends.
            let bend = own.map { abs($0.y - own[0].y - (own.last!.y - own[0].y) * ($0.x - own[0].x) / (own.last!.x - own[0].x)) }.max()!
            if bend > 0.3 * u, own.count < 20 { continue }
            rows.append(Row(x0: own[0].x, x1: own.last!.x, y0: own[0].y, y1: own.last!.y, gap: gap, count: own.count, isThin: 5 * own.count { Double($0.height) < 0.08 * u || Double($0.area) < 0.02 * u * u } >= own.count))
        }
        // Joined where the row goes on after a slur or a sign that lies over it.
        var joined: [Row] = []
        for row in rows.sorted(by: { $0.x0 < $1.x0 }) {
            let to = joined.firstIndex { a in row.x0 - a.x1 < 6 * u && abs(row.y0 - (a.y0 + (a.y1 - a.y0) * (row.x0 - a.x0) / max(1, a.x1 - a.x0))) < 0.4 * u && min(row.gap / a.gap, a.gap / row.gap) > 0.2 }
            guard let to else { joined.append(row); continue }
            joined[to].count = row.x0 < joined[to].x1 ? max(joined[to].count, row.count) : joined[to].count + row.count
            if row.x1 > joined[to].x1 { (joined[to].x1, joined[to].y1) = (row.x1, row.y1) }
            joined[to].gap = min(joined[to].gap, row.gap)
        }
        /// The corner at the end: down for 8va, up for 8vb.
        func corner(_ row: inout Row) -> Bool {
            let ends = spots.filter { s in
                let right = Double(s.right), top = Double(s.top), bottom = Double(s.bottom)
                return (0.45 * u...1.9 * u).contains(bottom - top) && Double(s.width) <= 1.5 * u && right > row.x1 + 0.05 * u && right <= row.x1 + max(2.4 * row.gap, 1.6 * u) && (abs(top - row.y1) < 0.3 * u || abs(bottom - row.y1) < 0.3 * u)
            }
            guard let end = ends.min(by: { $0.left < $1.left }) else { return false }
            (row.down, row.up) = abs(Double(end.top) - row.y1) < 0.3 * u ? (1, 0) : (0, 1)
            row.x1 = Double(end.right)
            return true
        }
        for index in joined.indices {
            var row = joined[index]
            for i in tall {
                let s = spots[i], gap = Double(s.left + wide(i)) - row.x0
                guard -5.5 * u < gap, gap < 0.6 * u, Double(s.top) - 0.9 * u < row.y0, row.y0 < Double(s.bottom) + 0.9 * u else { continue }
                let shape = ink.shape(of: i, width: wide(i)), holes = shape.holes, isTall = Double(s.height) > 0.85 * Double(shape.width), like = isTall ? likeness(shape, eights) : 0
                if gap >= -3.2 * u || holes == 2 || like > 0.5 { row.eights.append((gap / u, holes, like, Double(s.height) / u, isTall && holes == 0 ? likeness(shape, fives) : 0)) }
            }
            // A broken staff line has others beside it.
            row.isStaff = [row.y1 - u, row.y1 + u].allSatisfy { y in
                let columns = Int(row.x0)..<Int(row.x1) + 1
                return Double(columns.count { x in (max(0, min(ink.height, Int(y) - 2))..<max(0, min(ink.height, Int(y) + 3))).contains { ink.black[$0 * ink.width + min(x, ink.width - 1)] == 1 } }) > 0.35 * Double(columns.count)
            }
            if !corner(&row) {
                let columns = max(0, Int(row.x1 - 0.6 * row.gap))..<max(1, min(ink.width, Int(row.x1 + row.gap) + Int(0.3 * u)))
                func reach(_ way: Int) -> Double {
                    Double((Int(0.2 * u)..<Int(1.8 * u)).count { k in let y = Int(row.y1) + way * k; return (0..<ink.height).contains(y) && columns.contains { ink.black[y * ink.width + $0] == 1 } }) / (1.6 * u)
                }
                (row.down, row.up) = (reach(1), reach(-1))
            }
            joined[index] = row
        }
        // An 8 with few dashes and a corner.
        for i in tall {
            let s = spots[i], (left, right, top, bottom) = (Double(s.left), Double(s.left + wide(i)), Double(s.top), Double(s.bottom))
            guard (1.35 * u...2.2 * u).contains(bottom - top), bottom - top > 0.85 * (right - left),
                  !joined.contains(where: { $0.x0 - 3.4 * u < left && left < $0.x1 && $0.y0 - 2.5 * u < top && top < $0.y0 + u && $0.count >= 5 }) else { continue }
            let shape = ink.shape(of: i, width: wide(i))
            guard shape.holes == 2, likeness(shape, eights) >= 0.25 else { continue }
            var chain: [ScanInk.Spot] = []
            let near = spots.filter { b in
                (0.06 * u...0.5 * u).contains(Double(b.height)) && (0.1 * u...1.3 * u).contains(Double(b.width)) && (right - 0.3 * u...right + 5 * u).contains(Double(b.left)) && (top - 0.5 * u...bottom + 0.3 * u).contains(b.y)
            }.sorted { $0.left < $1.left }
            for b in near {
                if let last = chain.last { if abs(b.y - last.y) < 0.2 * u, Double(b.left - last.right) < 1.1 * u { chain.append(b) } } else if Double(b.left) - right < 1.2 * u { chain = [b] }
            }
            guard let first = chain.first, let last = chain.last else { continue }
            var row = Row(x0: first.x, x1: last.x, y0: first.y, y1: last.y, gap: chain.count > 1 ? ScanInk.median(zip(chain, chain.dropFirst()).map { $1.x - $0.x }) : 1.1 * u, count: chain.count)
            row.eights = [(0, 2, 1, (bottom - top) / u, 0)]
            if corner(&row) || chain.count >= 3 { row.isShort = true; joined.append(row) }
        }
        return joined.compactMap { row in
            let tall = row.eights.filter { 1.35...2.2 ~= $0.height || 1.2...2.2 ~= $0.height && $0.holes == 2 && $0.like > 0.5 }
            let eight = tall.max { ($0.holes >= 1 && $0.like > 0.2 ? 1 : 0, $0.like) < ($1.holes >= 1 && $1.like > 0.2 ? 1 : 0, $1.like) }
            let isEight = eight.map { $0.holes == 2 && $0.like > 0.2 || $0.like > 0.55 } ?? false
            // A 5 right before the row, and a 1 before that.
            let five = row.eights.first { 1.2...2.2 ~= $0.height && $0.gap > -1.5 && $0.five > 0.6 && $0.five > $0.like }, isFifteen = five.map { five in row.eights.contains { -1.6 ..< -0.3 ~= $0.gap - five.gap && abs($0.height - five.height) < 0.3 && $0.holes == 0 } } ?? false
            let hasText = row.eights.contains { $0.height < 1.35 && $0.gap > -2.5 }, first = isFifteen ? five : eight
            let isRow = 0.4 * u...1.4 * u ~= row.gap && ((isEight || isFifteen) && row.count >= 5 || (eight?.gap ?? -9) > -3.2 && row.count >= 12 || (eight?.like ?? 0) > 0.3 && row.count >= 8 || row.count >= 15 && !hasText)
            guard row.isShort || isEight && row.count >= 8 && row.gap <= 1.9 * u || isRow, !row.isStaff, row.x1 - row.x0 >= u else { return nil }
            // Dashes as thin as a hair are also what is left of a worn staff line.
            if row.isThin, row.count < (isEight && eight!.holes == 2 && eight!.like > 0.6 || isFifteen ? 12 : 20) { return nil }
            return OctaveLine(from: row.x0 - (first.map { max(2, 1.2 - $0.gap) } ?? 0.5) * u, to: row.x1 + 0.3 * row.gap, y: row.y0, toY: row.y1, isBelow: row.up > row.down + 0.4 && row.up > 0.5, count: row.count, octaves: isFifteen ? 2 : 1)
        }
    }

    /// Upright and slanted, thick and thin: what an 8 and a 5 look like at 16 by 24 points.
    private static let eights = figures("8"), fives = figures("5")
    private static func figures(_ digit: Character) -> [[Float]] {
        ["TimesNewRomanPS-BoldMT", "TimesNewRomanPSMT", "Helvetica", "Helvetica-Bold"].flatMap { name -> [[Float]] in
            let font = CTFontCreateWithName(name as CFString, 1, nil)
            var character = digit.utf16.first!, glyph = CGGlyph()
            guard CTFontGetGlyphsForCharacters(font, &character, &glyph, 1) else { return [] }
            return [0, 0.2, 0.4].compactMap { slant in
                var lean = CGAffineTransform(a: 1, b: 0, c: slant, d: 1, tx: 0, ty: 0)
                return CTFontCreatePathForGlyph(font, glyph, &lean).flatMap { ScanInk.drawn($0, scale: 90, edge: 0) }.map { ScanInk.figure($0, 16, 24) }
            }
        }
    }
    private static func likeness(_ shape: ScanInk.Shape, _ figures: [[Float]]) -> Double {
        let own = ScanInk.figure(shape, 16, 24)
        return figures.map { Double(zip($0, own).reduce(0) { $0 + $1.0 * $1.1 }) }.max() ?? 0
    }

    // MARK: The page as it was read

    /// A note as the reader wrote it, with its own place in the picture.
    private struct Note {
        let bar: Int, staff: Int, time: Double, spot: CGPoint, sharps: Int
        /// Of its chord, and where that stands in the sheet.
        let chord: CGPoint, voice: Int, rank: Int
        /// Without the octave line; the sign that was read before it.
        var step: Int, alter: Int
        let hasSign: Bool
        /// Octaves by an octave line; how many changes of clef came before.
        var line: Int
        let clefs: Int
        let isGrace: Bool, marks: Set<String>
        /// The reader's two looks at this bar differ.
        let isApart: Bool
    }

    private struct Page {
        var changes: [Change] = [], doubts: [Change] = []
        private let ink: ScanInk
        private var notes: [Note] = []
        /// The two staves of each bar, where the picture has them in pairs.
        private var staves: [Int: [ScanInk.Staff]] = [:]
        private var u: Double { ink.space }
        private static let low = ["G": 30, "F": 18]

        init(_ sheet: Sheet, _ root: Node, _ ink: ScanInk) {
            self.ink = ink
            let all = root.all("part"), piano = all.first { $0.every("staves").contains { Int($0.text) == 2 } }
            for (number, part) in (piano.map { [$0] } ?? Array(all.prefix(2))).enumerated() {
                var divisions = 1.0, sharps = 0, lines = [0, 0], clefs = [0, 0], signs = ["", ""]
                for (bar, measure) in part.all("measure").enumerated() where bar < sheet.bars.count {
                    var now = 0.0, last = 0.0, chord: CGPoint?
                    func staff(_ e: Node) -> Int { piano == nil ? number : min(1, max(0, (e.number("staff") ?? 1) - 1)) }
                    func ticks(_ e: Node) -> Double { e.duration * 480 / divisions }
                    for e in measure.children {
                        switch e.name {
                        case "attributes":
                            divisions = e.divisions ?? divisions
                            sharps = e.number("key/fifths") ?? sharps
                            for clef in e.all("clef") {
                                let own = piano == nil ? number : min(1, max(0, (Int(clef.attributes["number"] ?? "1") ?? 1) - 1)), sign = clef.text("sign") ?? ""
                                if signs[own] != sign { (signs[own], clefs[own]) = (sign, clefs[own] + 1) }
                            }
                        case "backup": now -= ticks(e)
                        case "forward": now += ticks(e)
                        case "direction": if let shift = e.first("direction-type/octave-shift") { lines[staff(e)] = ["down": 1, "up": -1][shift.attributes["type"] ?? ""] ?? 0 }
                        case "note":
                            let isGrace = e.first("grace") != nil, isChord = e.first("chord") != nil, at = isChord ? last : now
                            let numbers = (e.attributes["comment"] ?? "").components(separatedBy: "imgpos:").dropFirst().first?.split { !"-0123456789".contains($0) }.prefix(2).compactMap { Int($0) } ?? []
                            let spot = numbers.count == 2 ? CGPoint(x: numbers[0], y: numbers[1]) : nil
                            if !isChord { chord = spot; last = now; if !isGrace { now += ticks(e) } }
                            guard let step = e.text("pitch/step").flatMap({ Music.letters.firstIndex(of: $0) }), let octave = e.number("pitch/octave"), let spot, let chord else { continue }
                            let own = staff(e), alter = max(-3, min(3, e.number("pitch/alter") ?? 0)), whole = step + 7 * octave
                            for (voice, line) in sheet.bars[bar].voices.enumerated() {
                                guard let event = line.events.first(where: { $0.spot == chord && $0.pitches.contains { $0.step == whole && $0.alter == alter } }) else { continue }
                                notes.append(Note(bar: bar, staff: own, time: at - (isGrace ? 60 : 0), spot: spot, sharps: sharps, chord: chord, voice: voice, rank: event.pitches.firstIndex { $0.step == whole && $0.alter == alter }!,
                                                  step: whole - 7 * lines[own], alter: alter, hasSign: e.first("accidental") != nil, line: lines[own], clefs: clefs[own], isGrace: isGrace, marks: event.marks, isApart: (e.attributes["comment"] ?? "").contains("apart")))
                                break
                            }
                        default: break
                        }
                    }
                }
            }
            let found = ink.staves
            guard !found.isEmpty, found.count % 2 == 0 else { return }
            let pairs = stride(from: 0, to: found.count, by: 2).map { [found[$0], found[$0 + 1]] }
            for (bar, own) in Dictionary(grouping: notes, by: \.bar) {
                let x = (own.map(\.spot.x).min()! + own.map(\.spot.x).max()!) / 2, y = ScanInk.median(own.map { Double($0.spot.y) })
                staves[bar] = pairs.min { abs(($0[0].top(at: x) + $0[1].top(at: x)) / 2 + 2 * u - y) < abs(($1[0].top(at: x) + $1[1].top(at: x)) / 2 + 2 * u - y) }
            }
        }

        /// The height at which a note stands under this clef.
        private func height(_ note: Note, _ staff: ScanInk.Staff, _ sign: String) -> Double { staff.top(at: note.spot.x) + 4 * u - Double(note.step - Self.low[sign]!) * u / 2 }
        private static func sign(ofStep step: Int, _ sharps: Int) -> Int { sharps > 0 && Music.fifths.prefix(sharps).contains(Music.letters[step % 7]) ? 1 : sharps < 0 && Music.fifths.suffix(-sharps).contains(Music.letters[step % 7]) ? -1 : 0 }

        private func change(_ kind: Change.Kind, _ own: [(note: Note, steps: Int, now: Int)], _ text: String, clef: Sheet.Clef? = nil) -> Change {
            let bars = own.map(\.note.bar).min()!...own.map(\.note.bar).max()!, staff = own[0].note.staff
            // A head that two voices share is in both.
            return Change(id: changes.count + doubts.count, kind: kind, bars: bars, staff: staff, text: text, notes: own.map { Change.Note(bar: $0.note.bar, voice: $0.note.voice, spot: $0.note.chord, rank: $0.note.rank, steps: $0.steps, was: $0.note.alter, now: $0.now) }, clef: clef)
        }

        // MARK: Clefs

        /// After a clef that the reader did not see, all notes stand twelve steps off.
        mutating func clefs() {
            for staff in 0...1 {
                var places: [String: [Int]] = [:]
                for (index, note) in notes.enumerated() where note.staff == staff {
                    guard let own = staves[note.bar]?[staff] else { continue }
                    let before = own.clefs.filter { $0.x <= note.spot.x + 0.3 * u }
                    if before.count > 1 { places["\(own.middle) \(before.count)", default: []].append(index) }
                }
                for own in places.values.sorted(by: { $0[0] < $1[0] }) {
                    let line = staves[notes[own[0]].bar]![staff], clef = line.clefs.filter { $0.x <= notes[own[0]].spot.x + 0.3 * u }.last!, way = clef.sign == "F" ? 1.0 : -1
                    // The reader saw a change there itself.
                    let before = notes.filter { $0.staff == staff && staves[$0.bar]?[staff].middle == line.middle && $0.spot.x < clef.x - 0.3 * u }.max { ($0.bar, $0.time) < ($1.bar, $1.time) }?.clefs
                    let chords = Dictionary(grouping: own) { [Double(notes[$0].bar), notes[$0].time] }.sorted { ($0.key[0], $0.key[1]) < ($1.key[0], $1.key[1]) }
                    let off = chords.map { way * ScanInk.median($0.value.map { (notes[$0].spot.y - height(notes[$0], line, clef.sign)) / (u / 2) }) }
                    // From where on: the reader may lose the clef only at the next bar.
                    let from = (0...off.count).max { a, b in off[a...].reduce(0) { $0 + (7..<16 ~= $1 ? 1 : -2) } < off[b...].reduce(0) { $0 + (7..<16 ~= $1 ? 1 : -2) } }!, rest = off[from...]
                    guard rest.count >= 3, Double(rest.count { 7..<16 ~= $0 }) >= 0.7 * Double(rest.count), 9..<14 ~= ScanInk.median(Array(rest)) else { continue }
                    let moved = chords[from...].flatMap(\.value).sorted(), other = clef.sign == "F" ? "G" : "F"
                    // Where the reader saw another change after it, and something like that clef stands there, the reader is right.
                    if moved.contains(where: { notes[$0].clefs != before }), line.hints.contains(where: { $0.sign == other && $0.x > clef.x + 1.5 * u && $0.x < notes[moved[0]].spot.x + u }) { continue }
                    let steps = clef.sign == "F" ? -12 : 12
                    /// Without a sign of its own it has the last one before it on its line in the bar, under this clef, else that of the key.
                    func now(_ i: Int) -> Int {
                        let step = notes[i].step + steps, signed = own.filter { j in
                            notes[j].hasSign && notes[j].bar == notes[i].bar && notes[j].time <= notes[i].time && notes[j].step + (moved.contains(j) ? steps : 0) == step
                        }.max { notes[$0].time < notes[$1].time }
                        return notes[i].hasSign ? notes[i].alter : signed.map { notes[$0].alter } ?? Self.sign(ofStep: step, notes[i].sharps)
                    }
                    let moves = moved.map { i in (note: notes[i], steps: steps, now: now(i)) }
                    changes.append(change(.clef, moves, "\(clef.sign == "F" ? "Bass" : "Treble") clef from @first.",
                                          clef: Sheet.Clef(staff: staff, tick: max(0, Int(chords[from].key[1].rounded())), sign: clef.sign, line: clef.sign == "F" ? 4 : 2)))
                    for (i, new) in zip(moved, moves) { notes[i].step += steps; notes[i].alter = new.now }
                    // Nor did the reader see the clef that comes back after them.
                    func isBefore(_ a: Int, _ b: Int) -> Bool { (notes[a].bar, notes[a].time) < (notes[b].bar, notes[b].time) }
                    let last = moved.max(by: isBefore)!
                    guard let next = notes.indices.filter({ notes[$0].staff == staff && isBefore(last, $0) }).min(by: isBefore), notes[next].clefs == notes[last].clefs, staves[notes[next].bar]?[staff].clef(at: notes[next].spot.x)?.sign != clef.sign else { continue }
                    changes.append(change(.clef, [(notes[next], 0, notes[next].alter)], "\(other == "F" ? "Bass" : "Treble") clef from @first.",
                                          clef: Sheet.Clef(staff: staff, tick: max(0, Int(notes[next].time.rounded())), sign: other, line: other == "F" ? 4 : 2)))
                }
            }
        }

        // MARK: Octaves

        /// The octave that the lines in the picture give; one that the reader put in and the picture does not show goes out.
        mutating func octaveLines() {
            var lines = [Int](repeating: 0, count: notes.count), own = lines
            for (number, line) in ScanRepair.octaveLines(ink).enumerated() {
                func below(_ spot: CGPoint) -> Double { let y = spot.y - line.y - (line.toY - line.y) * (spot.x - line.from) / max(1, line.to - line.from); return line.isBelow ? -y : y }
                let near = Dictionary(grouping: notes.filter { line.from - 6 * u...line.to + 6 * u ~= $0.spot.x }) { [$0.bar, $0.staff] }.mapValues { ScanInk.median($0.map { below($0.spot) }) }.filter { $0.value > 0 }
                guard let staff = near.min(by: { $0.value < $1.value }), staff.value <= (line.count > 1 ? 16 : 5) * u else { continue }
                for chord in Dictionary(grouping: notes.indices.filter { notes[$0].staff == staff.key[1] }, by: { [Double(notes[$0].bar), notes[$0].time] }).values {
                    let spot = CGPoint(x: ScanInk.median(chord.map { notes[$0].spot.x }), y: ScanInk.median(chord.map { notes[$0].spot.y }))
                    if line.from - u...line.to + 0.7 * u ~= spot.x, -3 * u < below(spot), below(spot) < staff.value + 11 * u { for i in chord { (lines[i], own[i]) = (line.isBelow ? -line.octaves : line.octaves, number) } }
                }
            }
            // One change for each line of the picture, and for each line of the reader that goes out.
            let order = notes.indices.sorted { (notes[$0].staff, notes[$0].bar, notes[$0].time) < (notes[$1].staff, notes[$1].bar, notes[$1].time) }
            var runs = [Int](repeating: 0, count: notes.count), groups: [[Int]: [Int]] = [:]
            for (last, i) in zip(order, order.dropFirst()) { runs[i] = runs[last] + (notes[last].staff == notes[i].staff && notes[last].line == notes[i].line ? 0 : 1) }
            for i in order where notes[i].line != lines[i] { groups[lines[i] == 0 ? [0, runs[i]] : [1, own[i], notes[i].line], default: []].append(i) }
            for group in groups.values.sorted(by: { (notes[$0[0]].bar, notes[$0[0]].time, $0[0]) < (notes[$1[0]].bar, notes[$1[0]].time, $1[0]) }) {
                let (was, now) = (notes[group[0]].line, lines[group[0]]), name = [-2: "15mb", -1: "8vb", 1: "8va", 2: "15ma"][now == 0 ? was : now] ?? "8va"
                let new = change(.octaveLine, group.map { (notes[$0], 7 * (now - was), notes[$0].alter) }, now == 0 ? "No \(name) in @." : "\(name) in @.")
                // Off the keyboard it cannot be.
                let keys = group.map { Sheet.Pitch(step: notes[$0].step + 7 * now, alter: notes[$0].alter).key }
                if keys.allSatisfy({ 21...108 ~= $0 }) { changes.append(new) } else { doubts.append(new); for i in group { lines[i] = was } }
            }
            for i in notes.indices { notes[i].line = lines[i] }    // no fault: nothing after this asks for the line of a note
        }

        // MARK: Turns

        /// The reader's writer calls every turn an inverted one.
        mutating func turns() {
            var left = notes.indices.filter { notes[$0].marks.contains("inverted-turn") && notes[$0].rank == 0 }
            for sign in ink.turns.sorted(by: { $0.isClear && !$1.isClear }) {
                let own = notes.indices.filter { !notes[$0].isGrace && staves[notes[$0].bar]?[notes[$0].staff].middle == sign.staff && notes[$0].rank == 0 }
                // It stands over its note or after it; with several voices it is the nearest one's.
                let last = Dictionary(grouping: own.filter { -0.8 * u...14 * u ~= sign.x - notes[$0].spot.x }, by: { notes[$0].voice }).values.compactMap { $0.max { (notes[$0].bar, notes[$0].time) < (notes[$1].bar, notes[$1].time) } }
                guard let note = last.min(by: { abs(notes[$0].spot.y - sign.y) < abs(notes[$1].spot.y - sign.y) }) else { continue }
                let seen = left.filter { own.contains($0) && notes[$0].bar == notes[note].bar }.min { abs(notes[$0].spot.x - sign.x) < abs(notes[$1].spot.x - sign.x) }
                // What only looks a little like one counts where the reader saw it too.
                guard sign.isClear || seen != nil else { continue }
                // The reader's word for an inverted one is right as it stands; one that it did not see is for ScanSigns.
                if sign.isInverted && seen == nil { continue }
                left.removeAll { $0 == seen }
                if sign.isInverted || seen == nil && notes[note].marks.contains("turn") { continue }
                var new = change(.turn, [(notes[seen ?? note], 0, notes[seen ?? note].alter)], "Turn in @.")
                new.mark = (seen == nil ? nil : "inverted-turn", "turn")
                changes.append(new)
            }
            for i in left {
                // Where no staff was found nothing can be looked for: most are plain ones.
                let isSeen = staves[notes[i].bar] == nil
                var new = change(.turn, [(notes[i], 0, notes[i].alter)], isSeen ? "Turn in @. It may be an inverted one." : "No turn is seen in @. It may be a finger number.")
                new.mark = ("inverted-turn", isSeen ? "turn" : nil)
                changes.append(new)
            }
        }

        // MARK: Bars

        /// Bars of one hand that the reader read in two ways.
        mutating func bars() {
            for own in Dictionary(grouping: notes.filter(\.isApart), by: { [$0.bar, $0.staff] }).sorted(by: { ($0.key[0], $0.key[1]) < ($1.key[0], $1.key[1]) }) {
                let (bar, staff) = (own.key[0], own.key[1])
                doubts.append(Change(id: changes.count + doubts.count, kind: .bar, bars: bar...bar, staff: staff, text: "Two readings of @.", notes: []))
            }
        }

        // MARK: Signs

        private static let codes: [(name: String, code: UInt16)] = [("flat", 0xE260), ("natural", 0xE261), ("sharp", 0xE262), ("double", 0xE263)]

        /// What stands left of a note at exactly its height.
        mutating func signs() {
            let size = (2 * u).rounded() / 2, edge = max(1, Int(0.12 * size)), soft = max(0.6, 0.07 * u)
            let shapes = Dictionary(uniqueKeysWithValues: Self.codes.compactMap { sign in ScanInk.sign(sign.code, space: size, edge: edge).map { (sign.name, $0, $0.soft(soft)) } }.map { ($0.0, (line: $0.1.line, shape: $0.2)) })
            guard shapes.count == 4 else { return }
            /// How alike each place in the row left of the note is, and where it is.
            func row(_ name: String, _ x: Double, _ y: Double, from: Double) -> [(like: Double, right: Double)] {
                let (line, shape) = shapes[name]!, up = 0.38 * u, left = Int(x - from * u), top = Int((y - up - line).rounded(.up)), bottom = Int(y + up - line), right = Int(x + 1.6 * u)
                guard bottom >= top, right - left > shape.width else { return [] }
                let part = ink.signs.part(left, top, right - left, bottom - top + shape.height).soft(soft)
                return (0...right - left - shape.width).map { at in ((0...bottom - top).map { part.likeness(of: shape, at, $0) }.max()!, (Double(left + at + shape.width) - x) / u) }
            }
            /// Where a note stands by its staff, if that is near the place that the reader gave.
            func place(_ note: Note) -> Double? {
                guard let staff = staves[note.bar]?[note.staff], let clef = staff.clef(at: note.spot.x) else { return nil }
                let y = height(note, staff, clef.sign)
                return abs(note.spot.y - y) <= 3.5 * u ? y : nil
            }
            /// The later notes of the bar on its line, up to the next one with a sign. Where the reader took a double sign for a natural it writes none after it, either: the picture shows that one.
            func held(_ i: Int) -> [Int] {
                let later = notes.indices.filter { notes[$0].bar == notes[i].bar && notes[$0].staff == notes[i].staff && notes[$0].step == notes[i].step && notes[$0].time > notes[i].time }.sorted { notes[$0].time < notes[$1].time }
                return later.prefix { j in
                    !notes[j].hasSign && !(place(notes[j]).map { row("natural", notes[j].spot.x, $0, from: 6) } ?? []).contains { $0.like >= 0.8 && -3 < $0.right && $0.right < 0.8 }
                }.filter { notes[$0].alter == notes[i].alter }
            }
            for i in notes.indices {
                let note = notes[i]
                guard let y = place(note) else { continue }
                let key = Self.sign(ofStep: note.step, note.sharps), letter = Music.letters[note.step % 7]
                func best(_ name: String) -> (like: Double, right: Double) { row(name, note.spot.x, y, from: 6).max { $0.like < $1.like } ?? (0, 0) }
                if note.alter == 0 {
                    var new: Int?
                    if note.hasSign, key == -1, best("natural").like < 0.85 {
                        // Two flats side by side.
                        let flats = row("flat", note.spot.x, y, from: 6).map(\.like)
                        for gap in Int(0.7 * u)...Int(1.25 * u) where gap < flats.count { if (0..<flats.count - gap).contains(where: { min(flats[$0], flats[$0 + gap]) > 0.72 }) { new = -2 } }
                    }
                    if new == nil { let double = best("double"); if double.like > 0.72, -3 < double.right, double.right < 0.8, best("natural").like < 0.8, best("sharp").like < 0.8 { new = 2 } }
                    guard let new else { continue }
                    let own = [i] + notes.indices.filter { $0 != i && notes[$0].bar == note.bar && notes[$0].staff == note.staff && notes[$0].step == note.step && notes[$0].alter == 0 && notes[$0].time == note.time } + held(i)
                    changes.append(change(.doubleSign, own.map { (notes[$0], 0, new) }, "Double \(new > 0 ? "sharp" : "flat") before \(letter) in @."))
                    for j in own { notes[j].alter = new }
                } else if note.alter == -1, note.hasSign, key != -1, best("flat").like < 0.6 {
                    doubts.append(change(.sign, ([i] + held(i)).map { (notes[$0], 0, key) }, "No flat to be seen before \(letter) in @. It may be a finger number."))
                }
            }
        }
    }
}
