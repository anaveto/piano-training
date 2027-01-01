import CoreGraphics
import Foundation

/// What is known of the piece on a page that was read: its name, and its notes where the picture leaves two readings.
/// The page counts as printed. A known note comes in only where the ink agrees with it or leaves it open, each bar as a change that can be taken back alone.
enum KnownPiece {
    /// Bars of the reading, and the piece that they are.
    /// `item`: the typed score in the collection that its notes were found in.
    /// `weight`: the notes of these bars, each as sure as the piece was found there.
    struct Part { let bars: Range<Int>, piece: Identifier.Piece; var index = -1, item: Int?, weight = 0.0 }

    /// Two notes that stand in the same place, or one that only one of the two has.
    struct Difference {
        enum Kind: String { case sign, other, extra, missing }
        let kind: Kind
        private(set) var event: Sheet.Spot?
        let tick: Int
        let read: Sheet.Pitch?, known: Sheet.Pitch?
        /// How much a head stands where the reading has it, and where the known note would be; nothing where the staff was not found.
        let atRead: Double?, atKnown: Double?
        /// The reader saw something there: a rest.
        var isRest = false
        var isSmall = false
        /// The same key was read beside it.
        var isThere = false
        /// How much each sign stands before the note, by its alteration; and whether the read note and the known one need one.
        var signs: [Int: Double] = [:], readNeeds = false, knownNeeds = false

        func moved(to spot: Sheet.Spot) -> Difference { var own = self; own.event = spot; return own }
    }

    // MARK: Bars side by side

    fileprivate struct Tone { let tick: Int, end: Int, pitch: Sheet.Pitch, spot: Sheet.Spot, at: CGPoint?, isGrace: Bool }

    /// The notes of one hand in a bar.
    private static func tones(_ sheet: Sheet, _ bar: Int, _ hand: Int) -> [Tone] {
        let whole = sheet.ticks(of: bar)
        return sheet.bars[bar].voices.enumerated().flatMap { number, voice -> [Tone] in
            let starts = Sheet.starts(voice.events, bar: whole)
            return voice.events.enumerated().flatMap { place, event in
                event.pitches.enumerated().filter { ($1.isAcross ? 1 - voice.staff : voice.staff) == hand }.map { rank, pitch in
                    Tone(tick: starts[place], end: starts[place + 1], pitch: pitch, spot: .init(bar: bar, voice: number, event: place, pitch: rank), at: event.spot, isGrace: event.isGrace)
                }
            }
        }
    }

    private static func bag(_ sheet: Sheet, _ bar: Int) -> [Int: Int] {
        (0...1).reduce(into: [:]) { all, hand in for tone in tones(sheet, bar, hand) where !tone.isGrace { all[tone.pitch.key * 2 + hand, default: 0] += 1 } }
    }

    /// The keys of a hand in a bar.
    static func keys(_ sheet: Sheet, _ bar: Int, _ hand: Int) -> [Int] { tones(sheet, bar, hand).map(\.pitch.key) }

    /// Which bar of the known piece each bar of the reading is; the page may begin and end anywhere in it.
    static func bars(_ read: Sheet, _ known: Sheet) -> (pairs: [Int: Int], agreement: Double) {
        let a = read.bars.indices.map { bag(read, $0) }, b = known.bars.indices.map { bag(known, $0) }, sizes = (a.map { Double($0.values.reduce(0, +)) }, b.map { Double($0.values.reduce(0, +)) })
        func shared(_ i: Int, _ j: Int) -> Double { Double(a[i].reduce(0) { $0 + min($1.value, b[j][$1.key] ?? 0) }) }
        var cost = [[Double]](repeating: [Double](repeating: 0, count: b.count + 1), count: a.count + 1), step = cost
        for i in 1...max(1, a.count) where i <= a.count {
            cost[i][0] = cost[i - 1][0] + sizes.0[i - 1] + 0.5
            for j in 1...max(1, b.count) where j <= b.count {
                // However little was read of a bar, in its place it costs less than left out: else those before a bar of rests move on by one.
                step[i][j] = cost[i - 1][j - 1] + min(max(sizes.0[i - 1], sizes.1[j - 1]) - shared(i - 1, j - 1), sizes.0[i - 1] + 0.25)
                cost[i][j] = min(step[i][j], cost[i - 1][j] + sizes.0[i - 1] + 0.5, cost[i][j - 1] + (i == a.count ? 0 : sizes.1[j - 1] + 0.5))
            }
        }
        var i = a.count, j = b.indices.isEmpty ? 0 : (0...b.count).min { cost[a.count][$0] < cost[a.count][$1] }!, pairs: [Int: Int] = [:], same = 0.0
        while i > 0, j > 0 {
            if abs(cost[i][j] - step[i][j]) < 1e-9 { (i, j) = (i - 1, j - 1); pairs[i] = j; same += shared(i, j) } else if abs(cost[i][j] - cost[i - 1][j] - sizes.0[i - 1] - 0.5) < 1e-9 { i -= 1 } else { j -= 1 }
        }
        return (pairs, same / max(1, sizes.0.reduce(0, +)))
    }

    /// The chords of a hand, those that belong together side by side.
    private static func chords(_ own: [Tone], _ other: [Tone]) -> [(read: [Tone], known: [Tone])] {
        func grouped(_ tones: [Tone]) -> [[Tone]] { Dictionary(grouping: tones.filter { !$0.isGrace }, by: \.tick).sorted { $0.key < $1.key }.map(\.value) }
        let a = grouped(own), b = grouped(other)
        func apart(_ x: [Tone], _ y: [Tone]) -> Double {
            let (keys, others, steps, more) = (Set(x.map(\.pitch.key)), Set(y.map(\.pitch.key)), Set(x.map(\.pitch.step)), Set(y.map(\.pitch.step))), same = keys.intersection(others).count, near = steps.intersection(more).count
            return Double(max(keys.count, others.count) - same) - 0.5 * Double(max(0, near - same)) + (same == 0 && near == 0 ? 0.6 : 0) + (x[0].tick == y[0].tick ? 0 : 0.1)
        }
        var cost = [[Double]](repeating: [Double](repeating: 0, count: b.count + 1), count: a.count + 1)
        for i in 0...a.count { for j in 0...b.count where i + j > 0 {
            cost[i][j] = min(i > 0 && j > 0 ? cost[i - 1][j - 1] + apart(a[i - 1], b[j - 1]) : .infinity, i > 0 ? cost[i - 1][j] + Double(a[i - 1].count) + 0.05 : .infinity, j > 0 ? cost[i][j - 1] + Double(b[j - 1].count) + 0.05 : .infinity)
        } }
        var (i, j) = (a.count, b.count), out: [(read: [Tone], known: [Tone])] = []
        while i > 0 || j > 0 {
            if i > 0, j > 0, abs(cost[i][j] - cost[i - 1][j - 1] - apart(a[i - 1], b[j - 1])) < 1e-9 { (i, j) = (i - 1, j - 1); out.append((a[i], b[j])) } else if i > 0, abs(cost[i][j] - cost[i - 1][j] - Double(a[i - 1].count) - 0.05) < 1e-9 { i -= 1; out.append((a[i], [])) } else { j -= 1; out.append(([], b[j])) }
        }
        return out.reversed()
    }

    /// Where only the notes of a piece are known, not its hands and lengths: the reading with these notes in place of its own, chord beside chord.
    static func bars(_ read: Sheet, notes: [Identifier.Note]) -> (sheet: Sheet, places: Set<SIMD2<Int>>) {
        var out = read, places: Set<SIMD2<Int>> = []
        let known = Identifier.Chords(notes)
        guard known.count > 0 else { return (out, places) }
        // The chords of both hands together, in their order.
        var chords: [(bar: Int, tick: Int, own: [Tone])] = []
        for bar in read.bars.indices {
            let own = (tones(read, bar, 0) + tones(read, bar, 1)).filter { !$0.isGrace }
            chords += Dictionary(grouping: own, by: \.tick).sorted { $0.key < $1.key }.map { (bar, $0.key, $0.value) }
        }
        let a = chords.map { Set($0.own.map(\.pitch.key)) }, b = (0..<known.count).map { place in Set(known.keys[known.starts[place]..<known.starts[place + 1]].map(Int.init)) }
        guard !a.isEmpty else { return (out, places) }
        // As bits: many chords are held against many.
        func bits(_ keys: Set<Int>) -> SIMD2<UInt64> { keys.reduce(into: SIMD2()) { if 0..<128 ~= $1 { $0[$1 / 64] |= 1 << UInt64($1 % 64) } } }
        let x = a.map(bits), y = b.map(bits), sizes = (a.map { Double($0.count) }, b.map { Double($0.count) })
        func apart(_ i: Int, _ j: Int) -> Double {
            let both = x[i] & y[j], same = Double(both[0].nonzeroBitCount + both[1].nonzeroBitCount)
            return max(sizes.0[i], sizes.1[j]) - same + (same == 0 ? 0.6 : 0)
        }
        // The page may begin and end anywhere in the piece.
        var cost = [[Double]](repeating: [Double](repeating: 0, count: b.count + 1), count: a.count + 1)
        for i in 1...a.count {
            let last = cost[i - 1], own = sizes.0[i - 1] + 0.05
            var row = last
            row[0] = last[0] + own
            for j in 1...b.count { row[j] = min(last[j - 1] + apart(i - 1, j - 1), last[j] + own, row[j - 1] + (i == a.count ? 0 : sizes.1[j - 1] + 0.05)) }
            cost[i] = row
        }
        var i = a.count, j = (0...b.count).min { cost[a.count][$0] < cost[a.count][$1] }!
        while i > 0, j > 0 {
            if abs(cost[i][j] - cost[i - 1][j - 1] - apart(i - 1, j - 1)) < 1e-9 {
                (i, j) = (i - 1, j - 1)
                let (bar, tick, own) = chords[i], extra = own.filter { !b[j].contains($0.pitch.key) }
                var missing = b[j].subtracting(a[i]).sorted()
                // A chord that has nothing in common is another place.
                guard !a[i].isDisjoint(with: b[j]) || a[i].count == 1 && b[j].count == 1 else { continue }
                places.insert([bar, tick])
                if extra.isEmpty, missing.isEmpty { continue }
                for tone in extra.sorted(by: { $0.spot.event == $1.spot.event ? $0.spot.pitch! > $1.spot.pitch! : $0.spot.event > $1.spot.event }) {
                    let near = missing.min { abs($0 - tone.pitch.key) < abs($1 - tone.pitch.key) }
                    if let near, let rank = tone.spot.pitch {
                        missing.removeAll { $0 == near }
                        out.bars[bar].voices[tone.spot.voice].events[tone.spot.event].pitches[rank] = spelled(near, like: tone.pitch, read.sharps(at: bar), read.isMinor)
                    } else if let rank = tone.spot.pitch { out.bars[bar].voices[tone.spot.voice].events[tone.spot.event].pitches.remove(at: rank) }
                }
                for key in missing { if let near = own.min(by: { abs($0.pitch.key - key) < abs($1.pitch.key - key) }) { out.bars[bar].voices[near.spot.voice].events[near.spot.event].pitches.append(spelled(key, like: nil, read.sharps(at: bar), read.isMinor, isAcross: near.pitch.isAcross)) } }
            } else if abs(cost[i][j] - cost[i - 1][j] - Double(a[i - 1].count) - 0.05) < 1e-9 { i -= 1 } else { j -= 1 }
        }
        return (out, places)
    }

    /// On the line or space where the note was read, if a sign makes it that key.
    private static func spelled(_ key: Int, like read: Sheet.Pitch?, _ sharps: Int, _ isMinor: Bool, isAcross: Bool = false) -> Sheet.Pitch {
        if let read { let alter = read.alter + key - read.key; if abs(alter) <= 2, abs(key - read.key) <= 2, abs(alter) < 2 || abs(read.alter) == 1 { return .init(step: read.step, alter: alter, isAcross: read.isAcross) } }
        var out = Sheet.Pitch(key: key, sharps: sharps, isMinor: isMinor)
        out.isAcross = read?.isAcross ?? isAcross
        return out
    }

    // MARK: The picture

    /// Looks into the picture at the heights that the steps have there.
    final class Eye {
        /// How far down its page stands in the picture of all.
        let top: Double
        private let ink: ScanInk, systems: [[ScanInk.Staff]], signs: [Int: (line: Double, shape: ScanInk.Shape)]
        private var u: Double { ink.space }
        var space: Double { ink.space }

        init?(_ picture: CGImage, top: Double = 0) {
            guard let ink = ScanInk(picture) else { return nil }
            (self.ink, self.top) = (ink, top)
            // A staff at the edge of a photo may stand alone.
            systems = zip(ink.staves, ink.staves.dropFirst()).map { [$0, $1] }
            let size = (2 * ink.space).rounded() / 2, edge = max(1, Int(0.12 * size)), soft = max(0.6, 0.07 * ink.space)
            signs = Dictionary(uniqueKeysWithValues: [(-1, 0xE260), (0, 0xE261), (1, 0xE262), (2, 0xE263)].compactMap { alter, code in ScanInk.sign(UInt16(code), space: size, edge: edge).map { (alter, ($0.line, $0.soft(soft))) } })
        }

        /// Where the steps of a hand stand in a bar.
        struct Rows {
            /// The height of step 0, at x 0, and how much it leans.
            fileprivate let base: (Double) -> Double, half: Double
            func y(_ step: Int, _ x: Double) -> Double { base(x) - Double(step) * half }
        }

        /// By the staff lines where the picture has them, else by the notes that were read.
        func rows(_ sheet: Sheet, _ bar: Int, _ hand: Int) -> Rows? {
            guard let rows = placed(sheet, bar, hand) else { return nil }
            // Right only if heads stand where the notes would be that were read.
            let heads = KnownPiece.tones(sheet, bar, hand).filter { !$0.isGrace }.compactMap { tone in tone.at.map { head(tone.pitch.step - 7 * sheet.up(bar, hand, tone.tick), near: Double($0.x), rows) } }
            return heads.isEmpty || ScanInk.median(heads) >= 0.6 ? rows : nil
        }

        private func placed(_ sheet: Sheet, _ bar: Int, _ hand: Int) -> Rows? {
            // The reader gives one place for a chord, that of one of its notes.
            struct Mark { let x: Double, y: Double; var steps: [Int] }
            func marks(_ staff: Int, _ bar: Int) -> [Mark] {
                var out: [[Int]: Mark] = [:]
                for tone in KnownPiece.tones(sheet, bar, staff) {
                    guard let at = tone.at else { continue }
                    out[[tone.spot.voice, tone.spot.event], default: Mark(x: Double(at.x), y: Double(at.y) - top, steps: [])].steps.append(tone.pitch.step - 7 * sheet.up(bar, staff, tone.tick))
                }
                return Array(out.values)
            }
            let own = marks(hand, bar), both = own + marks(1 - hand, bar)
            // Under another clef the same step stands elsewhere: the first one of the bar counts.
            let low = Double(sheet.clef(hand, at: bar).low), half = u / 2, u = u
            guard !both.isEmpty, !sheet.bars[bar].clefs.contains(where: { $0.staff == hand && $0.tick > 0 }) else { return nil }
            let xs = both.map(\.x), x: Double = (xs.min()! + xs.max()!) / 2, y = ScanInk.median(both.map(\.y))
            /// How far the notes that were read stand from where they would on this staff.
            func off(_ marks: [Mark], _ staff: ScanInk.Staff, _ low: Double) -> Double? {
                marks.isEmpty ? nil : ScanInk.median(marks.map { mark -> Double in
                    let top = staff.top(at: mark.x) + 4 * u + low * half
                    return mark.steps.map { abs(top - Double($0) * half - mark.y) }.min()!
                })
            }
            let others = marks(1 - hand, bar), lows = Double(sheet.clef(1 - hand, at: bar).low)
            // A staff of one line and one of the next are no pair: the notes of both hands tell.
            func far(_ pair: [ScanInk.Staff]) -> Double { (off(own, pair[hand], low) ?? 0) + (off(others, pair[1 - hand], lows) ?? 0) }
            if let pair = systems.min(by: { far($0) < far($1) }), off(own, pair[hand], low) ?? 0 < 0.8 * u, off(others, pair[1 - hand], lows) ?? 0 < 2 * u {
                let staff = pair[hand]
                return Rows(base: { staff.top(at: $0) + 4 * u + low * half }, half: half)
            }
            // Else by the notes that stand alone, of the bars beside it in the same line too.
            var single = own.filter { $0.steps.count == 1 }, clef = sheet.clef(hand, at: bar)
            clef.tick = 0
            for near in [bar - 1, bar + 1, bar - 2, bar + 2] where sheet.bars.indices.contains(near) && single.count < 12 {
                let other = marks(hand, near).filter { $0.steps.count == 1 && abs($0.y - y) < 9 * u && ($0.x < x) == (near < bar) }
                var beside = sheet.clef(hand, at: near)
                beside.tick = 0
                if beside == clef, !sheet.bars[near].clefs.contains(where: { $0.staff == hand && $0.tick > 0 }) { single += other }
            }
            guard single.count >= 4 else { return nil }
            let levels = single.map { mark -> Double in mark.y + Double(mark.steps[0]) * half }, mean = single.map(\.x).reduce(0, +) / Double(single.count), level = ScanInk.median(levels)
            let spread = single.reduce(0) { $0 + ($1.x - mean) * ($1.x - mean) }, lean = spread < 100 * u * u ? 0 : zip(single, levels).reduce(0) { $0 + ($1.0.x - mean) * ($1.1 - level) } / spread
            let base = ScanInk.median(zip(single, levels).map { $1 - lean * ($0.x - mean) })
            return Rows(base: { base + lean * ($0 - mean) }, half: half)
        }

        /// 0 to 1: a round head, full or hollow, with less beside it.
        func head(_ step: Int, near x: Double, _ rows: Rows) -> Double {
            let y = rows.y(step, x)
            var best = 0.0
            for dx in stride(from: -1.2, through: 1.2, by: 0.15) { for dy in [-0.12, 0, 0.12] { best = max(best, head(at: x + dx * u, y + dy * u)) } }
            return best
        }

        private func head(at x: Double, _ y: Double) -> Double {
            var full = (0, 0), rim = (0, 0), beside = (0, 0)
            for j in -10...10 { for i in -15...15 {
                let (a, b) = (Double(i) / 10, Double(j) / 10), r = (a / 0.62) * (a / 0.62) + (b / 0.45) * (b / 0.45)
                guard r <= 1.15 || r > 2.2 && abs(b) < 0.3 else { continue }
                let column = Int((x + a * u).rounded()), row = Int((y + b * u).rounded())
                guard column >= 0, column < ink.width, row >= 0, row < ink.height else { continue }
                let dark = Int(ink.black[row * ink.width + column])
                if r <= 1 { full = (full.0 + dark, full.1 + 1) }
                if r > 0.5, r <= 1.15 { rim = (rim.0 + dark, rim.1 + 1) }
                if r > 2.2 { beside = (beside.0 + dark, beside.1 + 1) }
            } }
            func share(_ own: (Int, Int)) -> Double { own.1 == 0 ? 0 : Double(own.0) / Double(own.1) }
            return max(share(full), 0.9 * share(rim)) - 0.5 * share(beside)
        }

        /// How much each sign stands left of a head, by its alteration.
        func signs(_ step: Int, near x: Double, _ rows: Rows) -> [Int: Double] {
            signs.keys.reduce(into: [:]) { $0[$1] = sign($1, step, near: x, rows) }
        }

        private func sign(_ alter: Int, _ step: Int, near x: Double, _ rows: Rows) -> Double? {
            guard let (line, shape) = signs[alter] else { return nil }
            let y = rows.y(step, x)
            let up = 0.38 * u, left = Int(x - 5 * u), top = Int((y - up - line).rounded(.up)), bottom = Int(y + up - line), right = Int(x + 0.6 * u)
            guard bottom >= top, right - left > shape.width else { return nil }
            let part = ink.signs.part(left, top, right - left, bottom - top + shape.height).soft(max(0.6, 0.07 * u))
            return (0...right - left - shape.width).map { at in (0...bottom - top).map { part.likeness(of: shape, at, $0) }.max()! }.max()
        }
    }

    // MARK: What differs

    /// The reading does not add up there, or was changed until it did.
    static func isOdd(_ sheet: Sheet, _ bar: Int) -> Bool {
        let own = sheet.bars[bar]
        return own.isRepaired || own.ticks != nil || own.time != nil && bar > 0 || sheet.excess(bar) != 0
    }

    static func differences(_ read: Sheet, _ bar: Int, _ known: Sheet, _ other: Int, _ hand: Int, _ eye: Eye?) -> [Difference] {
        let own = tones(read, bar, hand), others = tones(known, other, hand), rows = eye?.rows(read, bar, hand), sharps = read.sharps(at: bar)
        let places = Dictionary(own.filter { !$0.isGrace }.compactMap { tone in tone.at.map { (tone.tick, Double($0.x)) } }) { first, _ in first }.sorted { $0.key < $1.key }
        func x(_ tick: Int) -> Double? {
            guard let after = places.first(where: { $0.key >= tick }) ?? places.last, let before = places.last(where: { $0.key <= tick }) ?? places.first else { return nil }
            return after.key == before.key ? after.value : before.value + (after.value - before.value) * Double(tick - before.key) / Double(after.key - before.key)
        }
        // Under an octave line the note stands that much lower.
        func shown(_ step: Int, _ tick: Int) -> Int { step - 7 * read.up(bar, hand, tick) }
        /// Without a sign: as the key has it, or as a note before it in the bar.
        func isFree(_ tone: Tone, _ tick: Int, _ all: [Tone]) -> Bool {
            // A small note stands before the note of its time: the sign of that one is the last.
            func order(_ tick: Int, _ isGrace: Bool) -> Int { 2 * tick + (isGrace ? 0 : 1) }
            let pitch = tone.pitch, before = all.filter { $0.pitch.step == pitch.step && order($0.tick, $0.isGrace) < order(tick, tone.isGrace) }.max { order($0.tick, $0.isGrace) < order($1.tick, $1.isGrace) }
            return pitch.alter == before?.pitch.alter ?? MusicKey(rawValue: sharps + 7).sign(ofStep: ((pitch.step % 7) + 7) % 7)
        }
        /// A rest where the piece has a note.
        func rest(_ tick: Int) -> (spot: Sheet.Spot, x: Double?)? {
            for (number, voice) in read.bars[bar].voices.enumerated() where voice.staff == hand {
                let starts = Sheet.starts(voice.events, bar: read.ticks(of: bar))
                if let place = voice.events.indices.first(where: { starts[$0] == tick && voice.events[$0].pitches.isEmpty && voice.events[$0].gap == nil && voice.events[$0].length.type > 0 }) { return (.init(bar: bar, voice: number, event: place, pitch: nil), voice.events[place].spot.map { Double($0.x) }) }
            }
            return nil
        }
        let small = (own.filter(\.isGrace), others.filter(\.isGrace)), graces = small.0.count == small.1.count ? zip(small.0, small.1).map { (read: [$0], known: [$1]) } : []
        var out: [Difference] = []
        for pair in chords(own, others) + graces {
            var extra = pair.read.filter { tone in !pair.known.contains { $0.pitch.key == tone.pitch.key } }, missing = pair.known.filter { tone in !pair.read.contains { $0.pitch.key == tone.pitch.key } }
            guard !extra.isEmpty || !missing.isEmpty else { continue }
            let tick = pair.read.first?.tick ?? pair.known[0].tick, silent = pair.read.isEmpty ? rest(tick) : nil, at = pair.read.first?.at.map { Double($0.x) } ?? silent?.x ?? x(tick)
            func head(_ tone: Tone) -> Double? {
                guard let at, let rows, let eye else { return nil }
                return eye.head(shown(tone.pitch.step, tick), near: at, rows)
            }
            func signs(_ tone: Tone) -> [Int: Double] {
                guard let at, let rows, let eye else { return [:] }
                return eye.signs(shown(tone.pitch.step, tick), near: at, rows)
            }
            for tone in extra { if let k = missing.firstIndex(where: { $0.pitch.step == tone.pitch.step }) {
                out.append(Difference(kind: .sign, event: tone.spot, tick: tick, read: tone.pitch, known: missing[k].pitch, atRead: head(tone), atKnown: nil, isSmall: tone.isGrace, signs: signs(tone), readNeeds: !isFree(tone, tick, own), knownNeeds: !isFree(missing[k], tick, others)))
                missing.remove(at: k)
                extra.removeAll { $0.spot == tone.spot }
            } }
            func nearest() -> (Tone, Tone)? {
                var best: (Tone, Tone)?
                for a in extra { for b in missing where best.map({ abs(a.pitch.key - b.pitch.key) < abs($0.0.pitch.key - $0.1.pitch.key) }) ?? true { best = (a, b) } }
                return best
            }
            while let near = nearest() {
                out.append(Difference(kind: .other, event: near.0.spot, tick: tick, read: near.0.pitch, known: near.1.pitch, atRead: head(near.0), atKnown: head(near.1), isSmall: near.0.isGrace))
                extra.removeAll { $0.spot == near.0.spot }
                missing.removeAll { $0.spot == near.1.spot }
            }
            for tone in extra { out.append(Difference(kind: .extra, event: tone.spot, tick: tick, read: tone.pitch, known: nil, atRead: head(tone), atKnown: nil)) }
            for tone in missing { out.append(Difference(kind: .missing, event: pair.read.first?.spot ?? silent?.spot, tick: tick, read: nil, known: tone.pitch, atRead: nil, atKnown: head(tone), isRest: silent != nil, isThere: own.contains { near in near.pitch.key == tone.pitch.key && near.at.map { abs(Double($0.x) - (at ?? 0)) < 1.5 * (eye?.space ?? 0) } ?? false })) }
        }
        return out
    }

    /// The signs that were read and that the piece has too: how they look in the picture.
    static func agreed(_ read: Sheet, _ bar: Int, _ known: Sheet, _ other: Int, _ hand: Int, _ eye: Eye) -> [(alter: Int, signs: [Int: Double])] {
        guard let rows = eye.rows(read, bar, hand) else { return [] }
        let own = tones(read, bar, hand), sharps = read.sharps(at: bar)
        return chords(own, tones(known, other, hand)).flatMap { pair in
            pair.read.filter { tone in pair.known.contains { $0.pitch.key == tone.pitch.key } }.compactMap { tone -> (alter: Int, signs: [Int: Double])? in
                let before = own.filter { $0.pitch.step == tone.pitch.step && $0.tick < tone.tick }.max { $0.tick < $1.tick }
                guard tone.pitch.alter != before?.pitch.alter ?? MusicKey(rawValue: sharps + 7).sign(ofStep: ((tone.pitch.step % 7) + 7) % 7), let at = tone.at else { return nil }
                return (tone.pitch.alter, eye.signs(tone.pitch.step - 7 * read.up(bar, hand, tone.tick), near: Double(at.x), rows))
            }
        }
    }

    // MARK: What the known piece decides

    /// Another score or recording of the piece, laid over the reading: bar for bar the same, with its own notes.
    struct Witness {
        let sheet: Sheet
        /// The chords that it has, by bar and tick; elsewhere it says nothing.
        let places: Set<SIMD2<Int>>
        /// A recording may lack a note that was played too softly.
        let isTyped: Bool

        /// It has what was read there, or a score has not what the other one has.
        func speaks(against own: Difference, _ read: Sheet, _ bar: Int, _ hand: Int) -> Bool {
            let there = Set((0...1).flatMap { KnownPiece.tones(sheet, bar, $0) }.filter { $0.tick == own.tick }.map(\.pitch.key))
            guard places.contains([bar, own.tick]), !own.isSmall else { return false }
            if let key = own.read?.key, there.contains(key) { return true }
            return isTyped && own.known.map { !there.contains($0.key) } ?? false
        }
    }

    /// What the page prints plainly stays, whatever the piece has elsewhere: editions differ. The piece fills only what the reader left open, and only
    /// as far as the picture shows it (work: scan-errors.md).
    private static func takes(_ own: Difference, isOdd: Bool, extra: Set<Int>) -> Bool {
        switch own.kind {
        case .sign:
            guard let read = own.read, let known = own.known else { return false }
            // A sign that was read and is not to be seen: a finger number, a stroke. A double flat is no shape of its own here.
            if own.readNeeds, own.signs[read.alter].map({ $0 >= 0.7 }) ?? true { return false }
            if !own.knownNeeds { return own.readNeeds }
            return isOdd && own.signs.max { $0.value < $1.value }.map { $0.key == known.alter && $0.value >= 0.7 } ?? false
        case .other: return own.atRead ?? 1 < (isOdd ? 0.6 : 0.45) && own.atKnown ?? 0 >= 0.65 && !extra.contains(own.known!.key)
        // Where no head is found the place may be wrong: nothing that was read goes out.
        case .extra: return false
        // A rest was read where a head stands; a note that is there already does not come twice.
        case .missing: return (isOdd || own.isRest) && own.atKnown ?? 0 >= (own.isRest ? 0.65 : 0.8) && !extra.contains(own.known!.key) && !own.isThere
        }
    }

    /// The page is plain there and the score has it otherwise: the page stays, the bar gets a mark, and one tap takes the score's version. Only of the kinds in which the score is mostly right (scan-errors.md).
    private static func marks(_ own: Difference, isOdd: Bool) -> Bool {
        switch own.kind {
        case .sign: isOdd || own.readNeeds || own.signs.max { $0.value < $1.value }.map { $0.key == own.known?.alter && $0.value >= 0.6 } ?? false
        // Where the staff was not found in the picture, the ink says nothing against the score.
        case .other: isOdd || own.atKnown.map { $0 - (own.atRead ?? 0) >= -0.1 } ?? true
        case .missing: own.event != nil && own.atKnown ?? 0 >= 0.85 && !own.isThere
        case .extra: false
        }
    }

    /// The reading with what the known piece decides, each bar as one change, and the places where only a mark is made.
    /// `hasLengths`: the known piece is a score, not notes alone. `others`: the same bars by other scores and recordings of the piece; where they side with the page, it stays.
    static func compared(_ read: Sheet, with known: Sheet, _ eyes: [Eye], first id: Int, hasLengths: Bool = true, others: [Witness] = []) -> (changes: [ScanRepair.Change], doubts: [ScanRepair.Change]) {
        let (pairs, agreement) = bars(read, known)
        // Another edition or arrangement decides nothing.
        guard agreement >= 0.85 else { return ([], []) }
        var out: [ScanRepair.Change] = [], doubts: [ScanRepair.Change] = []
        for bar in read.bars.indices {
            guard let other = pairs[bar] else { continue }
            let isOdd = isOdd(read, bar), high = read.bars[bar].voices.flatMap(\.events).compactMap(\.spot?.y).min() ?? 0, eye = eyes.last { $0.top <= high + 1 }
            let sides = (0...1).map { hand -> (found: Int, taken: [Difference], left: [Difference]) in
                let found = differences(read, bar, known, other, hand, eye)
                // What the other hand has already is only written on the other staff.
                let far = Set(keys(read, bar, 1 - hand)), farther = Set(keys(known, other, 1 - hand))
                let real = found.filter { $0.kind == .sign || !($0.known.map { far.contains($0.key) } ?? false) && !($0.read.map { farther.contains($0.key) } ?? false) }
                let extra = Set(found.filter { $0.kind == .extra }.map { $0.read!.key })
                let free = real.filter { own in !others.contains { $0.speaks(against: own, read, bar, hand) } }
                return (found.count, free.filter { takes($0, isOdd: isOdd, extra: extra) }, free.filter { !takes($0, isOdd: isOdd, extra: extra) && marks($0, isOdd: isOdd) })
            }
            var new = read.bars[bar], words: [String] = [], hands: Set<Int> = [], isWhole = false
            // Where the lengths do not add up, a hand comes in with its lengths, if all its notes are there and the bar is full then. A voice that goes through both hands stays as it was read.
            let crosses = (read.bars[bar].voices + known.bars[other].voices).contains { $0.events.contains { $0.pitches.contains(where: \.isAcross) } }
            if isOdd, !crosses, hasLengths {
                var whole = new
                for hand in 0...1 where sides[hand].found == sides[hand].taken.count {
                    if let voices = voices(read, bar, known, other, hand), voices != whole.voices.filter({ $0.staff == hand }) { whole.voices = whole.voices.filter { $0.staff != hand } + voices }
                }
                (whole.ticks, whole.isRepaired) = (known.bars[other].ticks, false)
                if bar > 0 { whole.time = known.time(at: other) == read.time(at: bar - 1) ? nil : whole.time }
                whole.voices = whole.voices.enumerated().sorted { ($0.element.staff, $0.offset) < ($1.element.staff, $1.offset) }.map(\.element)
                var tried = read
                tried.bars[bar] = whole
                if sums(whole, known.ticks(of: other)), sounds(tried, bar) != sounds(read, bar) || tried.ticks(of: bar) != read.ticks(of: bar) {
                    (new, isWhole) = (whole, true)
                    for hand in 0...1 where whole.voices.filter({ $0.staff == hand }) != read.bars[bar].voices.filter({ $0.staff == hand }) { hands.insert(hand); words += sides[hand].taken.map(Self.words) }
                }
            }
            if !isWhole {
                for hand in 0...1 { for own in sides[hand].taken.sorted(by: { ($0.event?.event ?? 0, $0.event?.pitch ?? 0) > ($1.event?.event ?? 0, $1.event?.pitch ?? 0) }) where put(own, into: &new) { hands.insert(hand); words.append(Self.words(own)) } }
            }
            // Later notes first, so that the places of the others hold.
            func inOrder(_ all: [Difference]) -> [Difference] { all.sorted { ($0.event?.event ?? 0, $0.event?.pitch ?? 0) > ($1.event?.event ?? 0, $1.event?.pitch ?? 0) } }
            var otherwise = new
            // A hand that did not come in with its lengths has its voices as they were, in another place perhaps.
            func inNew(_ own: Difference, _ hand: Int) -> Difference? {
                guard isWhole else { return own }
                guard let at = own.event, !hands.contains(hand), let rank = read.bars[bar].voices.indices.filter({ read.bars[bar].voices[$0].staff == hand }).firstIndex(of: at.voice) else { return nil }
                let place = new.voices.indices.filter { new.voices[$0].staff == hand }[rank]
                return own.moved(to: .init(bar: at.bar, voice: place, event: at.event, pitch: at.pitch))
            }
            let open = (0...1).map { hand in inOrder(sides[hand].left).compactMap { inNew($0, hand) }.filter { put($0, into: &otherwise) } }
            if open.contains(where: { !$0.isEmpty }) {
                let all = open.flatMap(\.self), said = all.count > 3 ? "\(all.count) notes otherwise" : all.map(Self.words).joined(separator: ", ")
                var mark = ScanRepair.Change(id: id + read.bars.count + bar, kind: .known, bars: bar...bar, staff: open[0].isEmpty ? 1 : 0, text: "The score of the piece has \(said) in bar \(bar + 1).", notes: [])
                mark.swap = .init(was: [new], now: [otherwise])
                doubts.append(mark)
                log.notice("known piece: bar \(bar + 1) stays as printed, with a mark; bar \(other + 1) of the score has \(all.map(Self.reason).joined(separator: "; "), privacy: .public)")
            }
            if new == read.bars[bar] { continue }
            log.notice("known piece: bar \(bar + 1) as bar \(other + 1) of the score, \(isWhole ? "with its lengths, it did not add up" : isOdd ? "it did not add up" : "it adds up", privacy: .public); \(sides.flatMap(\.taken).map(Self.reason).joined(separator: "; "), privacy: .public); was \(Self.line(read.bars[bar]), privacy: .public); is \(Self.line(new), privacy: .public)")
            let text = words.isEmpty ? "The lengths" : words.count > 3 ? "\(words.count) notes" : words.joined(separator: ", ")
            var change = ScanRepair.Change(id: id + out.count, kind: .known, bars: bar...bar, staff: hands.count == 1 ? hands.first! : 0, text: "\(text.prefix(1).uppercased() + text.dropFirst()) in bar \(bar + 1), as the piece is known.", notes: [])
            change.swap = .init(was: [read.bars[bar]], now: [new])
            out.append(change)
        }
        return (out, doubts)
    }

    /// Why a note came in: what the picture has at both places.
    private static func reason(_ own: Difference) -> String {
        func figure(_ value: Double?) -> String { value.map { String(format: "%.2f", $0) } ?? "-" }
        return words(own) + " at \(own.tick)" + (own.kind == .sign ? ", signs seen " + own.signs.sorted { $0.key < $1.key }.map { "\($0.key): \(figure($0.value))" }.joined(separator: " ") : ", head seen where read \(figure(own.atRead)), where known \(figure(own.atKnown))" + (own.isRest ? ", a rest was read" : ""))
    }

    /// The hands of a bar: keys and lengths in ticks.
    private static func line(_ bar: Sheet.Bar) -> String {
        bar.voices.map { voice in (voice.staff == 0 ? "R " : "L ") + voice.events.map { ($0.isGrace ? "g" : "") + ($0.pitches.isEmpty ? "r" : $0.pitches.map { "\($0.key)" }.joined(separator: "+")) + "/\(Int($0.length.ticks))" }.joined(separator: " ") }.joined(separator: " ")
    }

    /// What is heard of a bar. Where that is the same, only rests and voices are written otherwise, and the page keeps its own.
    private static func sounds(_ sheet: Sheet, _ bar: Int) -> Set<[Int]> {
        Set((0...1).flatMap { hand in tones(sheet, bar, hand).map { [hand, $0.tick, $0.end, $0.pitch.key, $0.pitch.isTied ? 1 : 0, $0.isGrace ? 1 : 0] } })
    }

    /// Both hands fill the bar.
    private static func sums(_ bar: Sheet.Bar, _ whole: Int) -> Bool {
        (0...1).allSatisfy { hand in bar.voices.filter { $0.staff == hand }.map { Sheet.starts($0.events, bar: whole).last! }.max().map { abs($0 - whole) < 2 } ?? false }
    }

    private static func words(_ own: Difference) -> String {
        func name(_ pitch: Sheet.Pitch) -> String { Music.letters[((pitch.step % 7) + 7) % 7] + ([-2: "𝄫", -1: "♭", 1: "♯", 2: "𝄪"][pitch.alter] ?? "") }
        return switch own.kind {
        // The same letter in another octave.
        case .other where name(own.known!) == name(own.read!): "\(name(own.known!)) \(own.known!.step > own.read!.step ? "higher" : "lower")"
        case .sign, .other: "\(name(own.known!)) for \(name(own.read!))"
        case .extra: "no \(name(own.read!))"
        case .missing: "\(name(own.known!)) added"
        }
    }

    /// One note by itself; the lengths stay as they were read.
    private static func put(_ own: Difference, into bar: inout Sheet.Bar) -> Bool {
        guard let at = own.event, bar.voices.indices.contains(at.voice), bar.voices[at.voice].events.indices.contains(at.event) else { return false }
        var event = bar.voices[at.voice].events[at.event]
        if let read = own.read {
            guard let rank = event.pitches.firstIndex(where: { $0.step == read.step && $0.alter == read.alter }) else { return false }
            if let known = own.known { (event.pitches[rank].step, event.pitches[rank].alter) = (known.step, known.alter) } else { event.pitches.remove(at: rank) }
        } else if let known = own.known {
            event.pitches.append(Sheet.Pitch(step: known.step, alter: known.alter, isAcross: event.pitches.first?.isAcross ?? false))
            event.pitches.sort { $0.key < $1.key }
        }
        bar.voices[at.voice].events[at.event] = event
        return true
    }

    /// A hand as the piece has it, with the places, slurs, touch and fingers that were read. Only where all that sounds is there in time.
    private static func voices(_ read: Sheet, _ bar: Int, _ known: Sheet, _ other: Int, _ hand: Int) -> [Sheet.Voice]? {
        let side = chords(tones(read, bar, hand), tones(known, other, hand))
        var twins: [Sheet.Spot: Tone] = [:]
        for pair in side { for tone in pair.known { twins[tone.spot] = pair.read.first { $0.pitch.key == tone.pitch.key } ?? pair.read.first { $0.pitch.step == tone.pitch.step } ?? pair.read.first } }
        let small = (tones(read, bar, hand).filter(\.isGrace), tones(known, other, hand).filter(\.isGrace))
        // Small notes stay as they were read, unless the piece has as many.
        guard small.0.count == small.1.count else { return nil }
        for (a, b) in zip(small.0, small.1) { twins[b.spot] = a }
        var used: Set<Sheet.Spot> = []
        let out = known.bars[other].voices.enumerated().filter { $1.staff == hand }.map { number, voice in
            Sheet.Voice(staff: hand, events: voice.events.enumerated().map { place, event in
                let twin = event.pitches.indices.compactMap { twins[.init(bar: other, voice: number, event: place, pitch: $0)] }.first
                var new = Sheet.Event(pitches: event.pitches.map { Sheet.Pitch(step: $0.step, alter: $0.alter, isTied: $0.isTied, isAcross: $0.isAcross) }, length: event.length, gap: event.gap, isGrace: event.isGrace)
                guard let twin else { return new }
                let own = read.bars[bar].voices[twin.spot.voice].events[twin.spot.event], spot = Sheet.Spot(bar: bar, voice: twin.spot.voice, event: twin.spot.event, pitch: nil)
                new.spot = own.spot
                for index in new.pitches.indices { new.pitches[index].finger = own.pitches.first { $0.step == new.pitches[index].step }?.finger }
                // Two chords of the piece may stand where one was read.
                if used.insert(spot).inserted { (new.marks, new.slurBegins, new.slurEnds) = (own.marks, own.slurBegins, own.slurEnds) }
                return new
            })
        }
        return out.isEmpty ? nil : out
    }

    // MARK: Which piece it is

    /// The pieces on the page in their order, each from the bar where it begins to be found.
    static func parts(_ sheet: Sheet, _ identifier: Identifier, cores: Int = 4) -> [Part] {
        var windows: [(bars: Range<Int>, notes: [Identifier.Note])] = []
        let begins = sheet.begins
        func note(_ tone: Tone, _ begin: Int) -> Identifier.Note {
            let tick = max(0, begin + tone.tick - (tone.isGrace ? 60 : 0))
            return Identifier.Note(time: Double(tick) / 480, key: tone.pitch.key, length: max(0.1, Double(tone.end - tone.tick) / 480))
        }
        let all: [[Identifier.Note]] = sheet.bars.indices.map { bar in
            let own = tones(sheet, bar, 0) + tones(sheet, bar, 1)
            return own.filter { 0..<128 ~= $0.pitch.key }.map { note($0, begins[bar]) }
        }
        let size = max(80, all.reduce(0) { $0 + $1.count } / 10)
        for bar in sheet.bars.indices {
            if let last = windows.last, last.notes.count < size { windows[windows.count - 1] = (last.bars.lowerBound..<bar + 1, last.notes + all[bar]) } else { windows.append((bar..<bar + 1, all[bar])) }
        }
        // A short rest of the page goes with what stands before it.
        if windows.count > 1, let last = windows.last, last.notes.count < size / 2 { windows.removeLast(); windows[windows.count - 1] = (windows.last!.bars.lowerBound..<last.bars.upperBound, windows.last!.notes + last.notes) }
        var out: [Part] = []
        for window in windows {
            let found = identifier.find(window.notes, cores: cores), least = bound(window.notes)
            log.notice("known piece: bars \(window.bars.lowerBound + 1) to \(window.bars.upperBound), \(window.notes.count) notes, needs \(least): \(found.prefix(5).map { identifier.line($0) }.joined(separator: " | "), privacy: .public)")
            guard let best = found.first, best.worth >= least else { continue }
            let piece = identifier.pieces[best.piece], item = identifier.isTyped(best.item) ? best.item : nil, weight = best.worth * Double(window.notes.count)
            if let last = out.last, last.piece.title == piece.title, last.piece.composer == piece.composer { out[out.count - 1] = Part(bars: last.bars.lowerBound..<window.bars.upperBound, piece: piece, index: best.piece, item: last.item ?? item, weight: last.weight + weight) } else { out.append(Part(bars: window.bars, piece: piece, index: best.piece, item: item, weight: weight)) }
        }
        return out
    }

    /// Pages that are not in the collection reached 0.32 at most (138 pages); a few notes have to fit better.
    private static func bound(_ notes: [Identifier.Note]) -> Double { Likelihood.bound(notes, isPage: true) == nil ? 2 : notes.count < 40 ? 0.7 : 0.5 }

    // MARK: All of it

    /// A line of text on a page: what it says, and its place from 0 to 1 from the top left.
    struct Line { let text: String, x: Double, y: Double, height: Double }

    struct Found {
        var sheet: Sheet, fixes: ScanFixes
        /// Other names that it may have, the likeliest first.
        var names: [Name] = []
    }
    struct Name: Hashable { var title: String, composer: String }

    /// The names, the likeliest first: what heading and music say together, the music alone where its name is checked, the heading by itself, and what is not checked.
    static func names(_ parts: [Part], _ words: [Line], _ list: PieceList) -> [Name] {
        let above = words.filter { $0.y < 0.4 }.sorted { ($0.y, $0.x) < ($1.y, $1.x) }, numbered = Heading(above.map(\.text)).work(in: list), printed = heading(above, list)
        /// Movements lead to the work that they are of; one alone keeps its own name after it.
        func whole(_ id: String) -> String { id.replacingOccurrences(of: #"-(m\d+|prelude|fugue)$"#, with: "", options: .regularExpression) }
        func name(_ works: [ListedPiece]) -> Name? {
            guard let first = works.first else { return nil }
            guard let parent = list[whole(first.id)], parent.id != first.id else { return Name(title: first.title, composer: list.composer(first)) }
            return Name(title: parent.title + (works.count == 1 ? ": " + first.t : ""), composer: list.composer(parent))
        }
        let checked = parts.filter { $0.piece.source == .checked }, works = checked.compactMap { $0.piece.id.flatMap { list[$0] } }
        var out: [Name] = []
        // The work that has more of the page, and more surely, stands first; of two alike the one that begins first.
        let weights = checked.reduce(into: [String: Double]()) { sums, part in if let work = part.piece.id.flatMap({ list[$0] }) { sums[whole(work.id), default: 0] += part.weight } }
        let ids = works.map { whole($0.id) }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        for id in ids.enumerated().sorted(by: { (weights[$0.element] ?? 0, -$0.offset) > (weights[$1.element] ?? 0, -$1.offset) }).map(\.element) {
            if let name = name(works.filter { whole($0.id) == id }.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }) { out.append(name) }
        }
        // What the notes say stands first.
        if let numbered, !works.contains(where: { whole($0.id) == whole(numbered.id) }) { out.insert(name([numbered])!, at: min(1, out.count)) }
        /// What an uploader wrote is often a file's name. The list has the right one where composer and number are in it, or composer and a title of two words and more.
        func listed(_ piece: Identifier.Piece) -> ListedPiece? {
            if let own = Heading([piece.title, piece.composer]).work(in: list) { return own }
            let words = Set(PieceList.split(piece.title + " " + piece.composer)), composers = Set(list.composers.indices.filter { PieceList.split(list.composers[$0].name).last.map { $0.count > 3 && words.contains($0) } ?? false })
            let found = list.works.filter { composers.contains($0.c) }.map { (work: $0, words: PieceList.split($0.t)) }.filter { $0.words.count(where: { $0.count > 3 }) > 1 && $0.words.allSatisfy(words.contains) }, most = found.map(\.words.count).max()
            let best = found.filter { $0.words.count == most }
            return best.count == 1 ? best[0].work : nil
        }
        let others = parts.filter { $0.piece.source != .checked || $0.piece.id.flatMap { list[$0] } == nil }.enumerated().sorted { ($0.element.weight, -$0.offset) > ($1.element.weight, -$1.offset) }.map(\.element).map { part -> (name: Name, isListed: Bool) in
            if let own = (part.piece.id.flatMap { list[$0] } ?? listed(part.piece)).flatMap({ name([$0]) }) { return (own, true) }
            return (Name(title: part.piece.title, composer: part.piece.composer), false)
        }
        // The name by the notes stands before the heading; an uploader's alone only where both say the same, as it has the composer.
        if let printed {
            let words = Set(PieceList.split(printed.title).filter { $0.count > 4 }), isSame = { (one: (name: Name, isListed: Bool)) in one.isListed || !words.isDisjoint(with: PieceList.split(one.name.title)) }
            out += others.filter(isSame).map(\.name) + [printed] + others.filter { !isSame($0) }.map(\.name)
        } else { out += others.map(\.name) }
        return out.reduce(into: []) { if !$0.contains($1), !$1.title.isEmpty { $0.append($1) } }
    }

    /// Words of tempo and character, of the publisher and of a dedication: a line of nothing else is no title.
    private static let plain: Set<String> = Set("""
        adagio adagietto adagissimo allegro allegretto allegrissimo andante andantino largo larghetto larghissimo lento lentamente moderato presto prestissimo vivace vivo vivacissimo grave tempo menuetto minuetto menuett menuet marcia
        con moto molto poco assai ma non troppo tanto di del della e ed quasi un una piu meno mosso piuttosto sempre subito giusto comodo commodo rubato primo come prima a al alla il la lo in
        cantabile cantando espressivo espressione dolce dolcissimo legato leggiero leggero staccato marcato tenuto sostenuto tranquillo agitato animato animando ritardando ritenuto rallentando rall rit ritard accelerando stringendo string allargando
        calando morendo smorzando perdendosi grazioso grazia gracioso scherzando pesante brillante brio fuoco spirito spiritoso delicato delicatamente risoluto maestoso giocoso appassionato passione semplice sentimento anima affettuoso amabile energico
        furioso mesto lugubre sotto voce simile cresc crescendo dim dimin diminuendo decresc decrescendo piano pianoforte forte sf ped
        langsam langsamer schnell schneller lebhaft bewegt bewegter massig massige gehend ruhig ruhiger rasch frisch und munter sehr nicht zu zart innig innigem einfach leicht kraftig feierlich fliessend etwas mit im zeitmass ausdruck breit getragen gemachlich heiter
        lent lente lentement modere vif vivement vite anime tres assez doux douce plus moins calme gai gaiement expressif avec sans expression grand grande emotion emu mouvement mouvt mouvemente retenu cedez reprenez le au et de delicatement delicat simplement gracieux gracieusement
        slow slowly fast quick quickly lively moderate moderately gently brightly steady steadily freely smoothly flowing tenderly briskly very not too with expression feeling and swing time of
        edited arranged arr copyright page fur das for the pour scen scendo piano klavier werke werk von by verlag edition gewidmet dedicated dedie dediee
        """.split(whereSeparator: \.isWhitespace).map(String.init))
    /// A word of the list, one letter of a longer one misread: "1dagio cautabile".
    private static func isPlain(_ word: String) -> Bool {
        let own = Array(word.utf8)
        return plain.contains(word) || own.count > 4 && plain.contains { $0.utf8.count > 4 && PieceList.slips(own, Array($0.utf8), most: 1) <= 1 }
    }
    /// Its words without accents, a figure within a word left where it stands.
    private static func words(of line: String) -> [String] {
        line.replacingOccurrences(of: "ß", with: "ss").folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "en")).split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }
    /// No title: tempo and character, a collected edition, a dedication.
    static func isNoTitle(_ line: String) -> Bool {
        let own = words(of: line).filter { $0.contains(where: \.isLetter) && $0.count > 1 }
        guard let last = own.last else { return true }
        // The edge of the picture may cut the last word; and a tempo may be a whole sentence: "Assez doux, mais d'une sonorité large".
        let known = own.count(where: isPlain), isCut = last.count > 3 && plain.contains { $0.hasPrefix(last) }
        return known == own.count || own.dropLast().allSatisfy(isPlain) && isCut || own.count > 3 && isPlain(own[0]) && 5 * known > 3 * own.count || own.contains { ["gewidmet", "dedicated", "dedie", "dediee"].contains($0) } || ["werke", "werk", "works", "oeuvres"].contains(last)
    }

    /// What stands printed over the music: the largest line, and the one with a composer's name.
    static func heading(_ lines: [Line], _ list: PieceList) -> Name? {
        let names = Dictionary(grouping: list.composers.enumerated().compactMap { place, one in PieceList.split(one.name).last.map { (word: $0, place: place) } }) { $0.word }.mapValues { $0.map(\.place) }
        // Print on a photo is often read with a wrong letter: "Beerhoven".
        let long = names.filter { $0.key.count > 6 }.map { (letters: Array($0.key.utf8), places: $0.value) }
        /// The line is a name and nothing else: the surname last, before it given names, their first letters, "von"; before a long surname also one word that was misread.
        func composer(_ line: Line) -> Int? {
            var own = PieceList.split(line.text).filter { $0.first!.isLetter }
            guard let last = own.popLast(), last.count > 3, own.count <= 6, names[last] != nil || !isPlain(last),
                  let places = names[last] ?? (last.count > 6 ? long.first { PieceList.slips(Array(last.utf8), $0.letters, most: 1) <= 1 }?.places : nil) else { return nil }
            func fits(_ place: Int) -> Bool {
                let given = PieceList.split(list.composers[place].given ?? "")
                return own.allSatisfy { word in word.count == 1 || ["von", "by", "van", "de", "di", "par", "music", "musik", "composed", "komponiert"].contains(word) || given.contains { $0.hasPrefix(word) || PieceList.slips(Array(word.utf8), Array($0.utf8), most: 1) <= 1 } }
            }
            return places.first(where: fits) ?? (own.count == 1 && last.count > 6 && !["madame", "frau", "herrn", "fraulein", "clara"].contains(own[0]) ? places.first : nil)
        }
        let by = lines.first { composer($0) != nil }
        // The largest line that is no tempo, no name and no scrap of a word.
        let titles = lines.filter { line in
            let own = PieceList.split(line.text).filter { $0.count > 3 && $0.first!.isLetter }
            return !own.isEmpty && composer(line) == nil && !isNoTitle(line.text) && line.text.count { $0.isLetter } * 2 > line.text.count
        }
        guard let title = titles.max(by: { $0.height < $1.height }) else { return nil }
        // What stands small right under it belongs to it: "(In G)".
        let under = lines.first { $0.y > title.y && $0.y - title.y < 3 * title.height && $0.text.hasPrefix("(") && $0.text.hasSuffix(")") }
        let text = [title.text, under?.text ?? ""].filter { !$0.isEmpty }.joined(separator: " "), isLoud = text == text.uppercased()
        return Name(title: isLoud ? text.capitalized : text, composer: by.flatMap { composer($0) }.map(list.name) ?? "")
    }

    /// Every score and recording of the pieces in the collection, as far as it goes with the page.
    private static func witnesses(_ sheet: Sheet, _ parts: [Part], _ identifier: Identifier) -> [Witness] {
        let pieces = Set(parts.map(\.index))
        return identifier.items.indices.filter { pieces.contains(identifier.items[$0].piece) }.prefix(24).compactMap { item in
            let laid = bars(sheet, notes: identifier.notes(of: item)), own = Witness(sheet: laid.sheet, places: laid.places, isTyped: identifier.isTyped(item)), agreement = bars(sheet, own.sheet).agreement
            log.notice("known piece: beside it item \(item), \(own.isTyped ? "a score" : "a recording", privacy: .public), \(String(format: "%.2f", agreement), privacy: .public) of the notes the same")
            return agreement >= 0.85 ? own : nil
        }
    }

    /// Small notes at which the picture does not show whether they have the stroke: as the known score has them, else as the clear ones of the same page, which the reading did already,
    /// else as is usual in print: a single small eighth has it in 94 of 100 cases in Romantic music and 73 in Classical music, but in 26 in Baroque music.
    static func strokes(_ sheet: Sheet, _ unclear: [Sheet.Place], known: Sheet, tops: [Double], isBaroque: Bool) -> (sheet: Sheet, guessed: [Sheet.Place]) {
        var out = sheet, guessed: [Sheet.Place] = []
        func has(_ sheet: Sheet, _ place: Sheet.Place) -> Bool { sheet.bars[place.bar].voices[place.voice].events[place.event].marks.contains("slash") }
        /// Small notes that stand alone.
        func single(_ sheet: Sheet, _ bar: Int) -> [Sheet.Place] {
            sheet.bars[bar].voices.enumerated().flatMap { number, voice in
                voice.events.indices.filter { voice.events[$0].isGrace && ($0 == 0 || !voice.events[$0 - 1].isGrace) && ($0 + 1 == voice.events.count || !voice.events[$0 + 1].isGrace) }.map { Sheet.Place(bar: bar, voice: number, event: $0) }
            }
        }
        func page(_ bar: Int) -> Int { tops.lastIndex { $0 <= Double(sheet.bars[bar].voices.flatMap(\.events).compactMap(\.spot?.y).min() ?? 0) + 1 } ?? 0 }
        let (pairs, agreement) = known.bars.isEmpty ? ([:], 0) : bars(sheet, known), clear = Set(sheet.bars.indices.flatMap { single(sheet, $0) }).subtracting(unclear), clearPages = Set(clear.map { page($0.bar) })
        var said: [String] = []
        for place in unclear where sheet.bars.indices.contains(place.bar) && sheet.bars[place.bar].voices.indices.contains(place.voice) && sheet.bars[place.bar].voices[place.voice].events.indices.contains(place.event) {
            let own = sheet.bars[place.bar].voices[place.voice], keys = own.events[place.event].pitches.map(\.key)
            let twin = agreement >= 0.85 ? pairs[place.bar].flatMap { bar in single(known, bar).first { known.bars[bar].voices[$0.voice].staff == own.staff && known.bars[bar].voices[$0.voice].events[$0.event].pitches.map(\.key) == keys } } : nil
            let isOn: Bool, why: String
            if let twin { (isOn, why) = (has(known, twin), "the score") } else if clearPages.contains(page(place.bar)) { (isOn, why) = (has(sheet, place), "the others of the page") } else {
                (isOn, why) = (!isBaroque, "what is usual")
                guessed.append(place)
            }
            if isOn { out.bars[place.bar].voices[place.voice].events[place.event].marks.insert("slash") } else { out.bars[place.bar].voices[place.voice].events[place.event].marks.remove("slash") }
            said.append("bar \(place.bar + 1) \(isOn ? "with" : "without") by \(why)")
        }
        if !said.isEmpty { log.notice("known piece: strokes of small notes: \(said.joined(separator: ", "), privacy: .public)") }
        return (out, guessed)
    }

    /// A small note whose stroke was guessed: what stands there, and its bar the other way round.
    static func otherwise(_ sheet: Sheet, _ place: Sheet.Place, id: Int) -> ScanRepair.Change {
        let was = sheet.bars[place.bar], has = was.voices[place.voice].events[place.event].marks.contains("slash")
        var now = was
        if has { now.voices[place.voice].events[place.event].marks.remove("slash") } else { now.voices[place.voice].events[place.event].marks.insert("slash") }
        var change = ScanRepair.Change(id: id, kind: .known, bars: place.bar...place.bar, staff: was.voices[place.voice].staff,
                                       text: "The small note in bar \(place.bar + 1) was not clear. It stands \(has ? "with a stroke, short" : "without a stroke, long"), as is usual; it may be the other.", notes: [])
        change.swap = .init(was: [was], now: [now])
        return change
    }

    /// Once for a reading, after all its pages are read, repaired and joined. `score`: a typed score of the app. `unclear`: small notes at which the picture does not show the stroke.
    static func look(_ sheet: Sheet, _ fixes: ScanFixes, _ unclear: [Sheet.Place] = [], words: [Line], pictures: [(image: CGImage, top: Double)], identifier: Identifier?, list: PieceList, cores: Int = 4, score: (String) -> Sheet?) -> Found {
        var sheet = sheet, out = Found(sheet: sheet, fixes: fixes)
        let parts = identifier.map { Self.parts(sheet, $0, cores: cores) } ?? []
        // A title stands over the music, not in it.
        let high = sheet.bars.first.flatMap { $0.voices.flatMap(\.events).compactMap(\.spot?.y).min() }.map(Double.init), height = pictures.first.map { Double($0.image.height) }
        let words = words.filter { line in high.flatMap { high in height.map { line.y * $0 < high } } ?? true }
        out.names = names(parts, words, list)
        if out.sheet.title.isEmpty, let name = out.names.first { (out.sheet.title, out.sheet.composer) = (name.title, name.composer) }
        log.notice("known piece: words \(words.map(\.text), privacy: .public); found \(parts.map { "\($0.piece.id ?? $0.piece.title) in bars \($0.bars.lowerBound + 1) to \($0.bars.upperBound), \($0.piece.source)" }, privacy: .public); names \(out.names.map { "\($0.composer): \($0.title)" }, privacy: .public); filled in \(out.sheet.title, privacy: .public)")
        var known = Sheet(), ids: [String] = [], notes: [Identifier.Note] = []
        for part in parts {
            if let id = part.piece.id, ids.contains(id) { continue }
            if let id = part.piece.id, let own = score(id) { ids.append(id); known.bars += own.bars } else if let item = part.item, let identifier {
                let end = notes.map(\.time).max().map { $0 + 4 } ?? 0
                notes += identifier.notes(of: item).map { .init(time: $0.time + end, key: $0.key, length: $0.length) }
            }
        }
        if !unclear.isEmpty {
            let composer = out.names.first?.composer ?? "", eras = composer.isEmpty ? [] : list.works.filter { list.composer($0) == composer }.compactMap(\.era)
            let guessed: [Sheet.Place]
            (sheet, guessed) = strokes(sheet, unclear, known: known, tops: pictures.map(\.top), isBaroque: 2 * eras.count { $0 == .baroque } > eras.count)
            out.sheet.bars = sheet.bars
            // A guess is told, and can be turned round.
            let first = (out.fixes.items.map(\.id).max() ?? -1) + 1
            out.fixes.add(doubts: guessed.enumerated().map { index, place in otherwise(sheet, place, id: first + index) })
        }
        guard !known.bars.isEmpty || !notes.isEmpty else { return out }
        let eyes = pictures.compactMap { Eye($0.image, top: $0.top) }
        func first() -> Int { (out.fixes.items.map(\.id).max() ?? -1) + 1 }
        let others = identifier.map { witnesses(sheet, parts, $0) } ?? []
        // Two parts of one value cannot be changed at once: the system ends the app.
        func take(_ own: (changes: [ScanRepair.Change], doubts: [ScanRepair.Change])) {
            var (sheet, fixes) = (out.sheet, out.fixes)
            fixes.add(own.changes, to: &sheet)
            fixes.add(doubts: own.doubts)
            (out.sheet, out.fixes) = (sheet, fixes)
        }
        if !known.bars.isEmpty { take(compared(sheet, with: known, eyes, first: first(), others: others)) }
        if !notes.isEmpty { take(compared(out.sheet, with: bars(out.sheet, notes: notes).sheet, eyes, first: first(), hasLengths: false, others: others)) }
        return out
    }
}
