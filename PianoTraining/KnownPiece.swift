import CoreGraphics
import Foundation

/// What is known of the piece on a page that was read: its name, and its notes where the picture leaves two readings.
/// The page counts as printed. A known note comes in only where the ink agrees with it or leaves it open, each bar as a change that can be taken back alone.
enum KnownPiece {
    /// Bars of the reading, and the piece that they are.
    struct Part { let bars: Range<Int>, piece: Identifier.Piece }

    /// Two notes that stand in the same place, or one that only one of the two has.
    struct Difference {
        enum Kind: String { case sign, other, extra, missing }
        let kind: Kind
        let event: Sheet.Spot?, tick: Int
        let read: Sheet.Pitch?, known: Sheet.Pitch?
        /// How much a head stands where the reading has it, and where the known note would be; nothing where the staff was not found.
        let atRead: Double?, atKnown: Double?
        /// How much of its sign stands before the note, of the read one and of the known one; nothing where it needs none.
        let signRead: Double?, signKnown: Double?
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

    /// Which bar of the known piece each bar of the reading is; the page may begin and end anywhere in it.
    static func bars(_ read: Sheet, _ known: Sheet) -> (pairs: [Int: Int], agreement: Double) {
        let a = read.bars.indices.map { bag(read, $0) }, b = known.bars.indices.map { bag(known, $0) }, sizes = (a.map { Double($0.values.reduce(0, +)) }, b.map { Double($0.values.reduce(0, +)) })
        func shared(_ i: Int, _ j: Int) -> Double { Double(a[i].reduce(0) { $0 + min($1.value, b[j][$1.key] ?? 0) }) }
        var cost = [[Double]](repeating: [Double](repeating: 0, count: b.count + 1), count: a.count + 1), step = cost
        for i in 1...max(1, a.count) where i <= a.count {
            cost[i][0] = cost[i - 1][0] + sizes.0[i - 1] + 0.5
            for j in 1...max(1, b.count) where j <= b.count {
                step[i][j] = cost[i - 1][j - 1] + max(sizes.0[i - 1], sizes.1[j - 1]) - shared(i - 1, j - 1)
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

    // MARK: The picture

    /// Looks into the picture at the heights that the steps have there.
    final class Eye {
        /// How far down its page stands in the picture of all.
        let top: Double
        private let ink: ScanInk, systems: [[ScanInk.Staff]], signs: [Int: (line: Double, shape: ScanInk.Shape)]
        private var u: Double { ink.space }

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
            // The reader gives one place for a chord, that of one of its notes.
            struct Mark { let x: Double, y: Double; var steps: [Int] }
            func marks(_ staff: Int) -> [Mark] {
                var out: [[Int]: Mark] = [:]
                for tone in KnownPiece.tones(sheet, bar, staff) {
                    guard let at = tone.at else { continue }
                    out[[tone.spot.voice, tone.spot.event], default: Mark(x: Double(at.x), y: Double(at.y) - top, steps: [])].steps.append(tone.pitch.step - 7 * sheet.up(bar, staff, tone.tick))
                }
                return Array(out.values)
            }
            let own = marks(hand), both = own + marks(1 - hand)
            // Under another clef the same step stands elsewhere: the first one of the bar counts.
            let low = Double(sheet.clef(hand, at: bar).low), half = u / 2, u = u
            guard !both.isEmpty, !sheet.bars[bar].clefs.contains(where: { $0.staff == hand && $0.tick > 0 }) else { return nil }
            let xs = both.map(\.x), x: Double = (xs.min()! + xs.max()!) / 2, y = ScanInk.median(both.map(\.y))
            func far(_ pair: [ScanInk.Staff]) -> Double {
                let middle: Double = (pair[0].top(at: x) + pair[1].top(at: x)) / 2 + 2 * u
                return abs(middle - y)
            }
            if let pair = systems.min(by: { far($0) < far($1) }) {
                let staff = pair[hand], rows = Rows(base: { staff.top(at: $0) + 4 * u + low * half }, half: half)
                let off = own.map { mark -> Double in mark.steps.map { abs(rows.y($0, mark.x) - mark.y) }.min()! }
                if off.isEmpty || ScanInk.median(off) < 0.8 * u { return rows }
            }
            let single = own.filter { $0.steps.count == 1 }
            guard single.count >= 4 else { return nil }
            let level = ScanInk.median(single.map { mark -> Double in mark.y + Double(mark.steps[0]) * half })
            return Rows(base: { _ in level }, half: half)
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

        /// How much the sign of an alteration stands left of a head.
        func sign(_ alter: Int, _ step: Int, near x: Double, _ rows: Rows) -> Double? {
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
        func isFree(_ pitch: Sheet.Pitch, _ tick: Int, _ all: [Tone]) -> Bool {
            let before = all.filter { $0.pitch.step == pitch.step && $0.tick < tick }.max { $0.tick < $1.tick }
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
            func sign(_ tone: Tone, _ all: [Tone]) -> Double? {
                if isFree(tone.pitch, tick, all) { return nil }
                guard let at, let rows, let eye else { return -1 }
                return eye.sign(tone.pitch.alter, shown(tone.pitch.step, tick), near: at, rows) ?? -1
            }
            for tone in extra { if let k = missing.firstIndex(where: { $0.pitch.step == tone.pitch.step }) {
                out.append(Difference(kind: .sign, event: tone.spot, tick: tick, read: tone.pitch, known: missing[k].pitch, atRead: head(tone), atKnown: nil, signRead: sign(tone, own), signKnown: sign(missing[k], others)))
                missing.remove(at: k)
                extra.removeAll { $0.spot == tone.spot }
            } }
            func nearest() -> (Tone, Tone)? {
                var best: (Tone, Tone)?
                for a in extra { for b in missing where best.map({ abs(a.pitch.key - b.pitch.key) < abs($0.0.pitch.key - $0.1.pitch.key) }) ?? true { best = (a, b) } }
                return best
            }
            while let near = nearest() {
                out.append(Difference(kind: .other, event: near.0.spot, tick: tick, read: near.0.pitch, known: near.1.pitch, atRead: head(near.0), atKnown: head(near.1), signRead: nil, signKnown: nil))
                extra.removeAll { $0.spot == near.0.spot }
                missing.removeAll { $0.spot == near.1.spot }
            }
            for tone in extra { out.append(Difference(kind: .extra, event: tone.spot, tick: tick, read: tone.pitch, known: nil, atRead: head(tone), atKnown: nil, signRead: nil, signKnown: nil)) }
            for tone in missing { out.append(Difference(kind: .missing, event: pair.read.first?.spot ?? silent?.spot, tick: tick, read: nil, known: tone.pitch, atRead: nil, atKnown: head(tone), signRead: nil, signKnown: nil)) }
        }
        return out
    }

    // MARK: What the known piece decides

    /// Of 44 scanned pages, each difference held against what the page shows (work: known.md).
    private static func takes(_ own: Difference, isOdd: Bool) -> Bool {
        switch own.kind {
        // A sign that was read and cannot be seen, or a known one that can.
        case .sign: isOdd || own.signRead.map { $0 < 0.6 } ?? (own.signKnown ?? 0 >= 0.7)
        case .other: (own.atKnown ?? 0) - (own.atRead ?? 1) >= (isOdd ? 0 : 0.2)
        case .extra: own.atRead ?? 1 < (isOdd ? 0.45 : 0.3)
        case .missing: own.atKnown ?? 0 >= 0.85
        }
    }

    /// The reading with what the known piece decides, each bar as one change.
    static func compared(_ read: Sheet, with known: Sheet, _ eyes: [Eye], first id: Int) -> [ScanRepair.Change] {
        let (pairs, agreement) = bars(read, known)
        // Another edition or arrangement decides nothing.
        guard agreement >= 0.85 else { return [] }
        var out: [ScanRepair.Change] = []
        for bar in read.bars.indices {
            guard let other = pairs[bar] else { continue }
            var new = read.bars[bar], words: [String] = [], hands: Set<Int> = []
            let isOdd = isOdd(read, bar), high = read.bars[bar].voices.flatMap(\.events).compactMap(\.spot?.y).min() ?? 0, eye = eyes.last { $0.top <= high + 1 }
            for hand in 0...1 {
                let found = differences(read, bar, known, other, hand, eye)
                // What the other hand has already is only written on the other staff.
                let far = Set(tones(read, bar, 1 - hand).map(\.pitch.key)), farther = Set(tones(known, other, 1 - hand).map(\.pitch.key))
                let real = found.filter { !($0.known.map { far.contains($0.key) } ?? false) && !($0.read.map { farther.contains($0.key) } ?? false) || $0.kind == .sign }
                let taken = real.filter { takes($0, isOdd: isOdd) }
                if isOdd, taken.count == found.count, let voices = voices(read, bar, known, other, hand), voices != read.bars[bar].voices.filter({ $0.staff == hand }) {
                    new.voices = new.voices.filter { $0.staff != hand } + voices
                    hands.insert(hand)
                    words += taken.map(Self.words)
                } else if !taken.isEmpty {
                    for own in taken.sorted(by: { ($0.event?.event ?? 0, $0.event?.pitch ?? 0) > ($1.event?.event ?? 0, $1.event?.pitch ?? 0) }) { if put(own, into: &new) { hands.insert(hand); words.append(Self.words(own)) } }
                }
            }
            guard !hands.isEmpty else { continue }
            new.voices = new.voices.enumerated().sorted { ($0.element.staff, $0.offset) < ($1.element.staff, $1.offset) }.map(\.element)
            if isOdd, hands.count == 2 || sums(new, read.time(at: max(0, bar - 1)).ticks) {
                (new.isRepaired, new.ticks) = (false, known.bars[other].ticks)
                if bar > 0 { new.time = nil }
            }
            if new == read.bars[bar] { continue }
            let text = words.isEmpty ? "The lengths" : words.count > 3 ? "\(words.count) notes" : words.joined(separator: ", ")
            var change = ScanRepair.Change(id: id + out.count, kind: .known, bars: bar...bar, staff: hands.count == 1 ? hands.first! : 0, text: "\(text.prefix(1).uppercased() + text.dropFirst()) in bar \(bar + 1), as the piece is known.", notes: [])
            change.swap = .init(was: read.bars[bar], now: new)
            out.append(change)
        }
        return out
    }

    /// Both hands fill the bar.
    private static func sums(_ bar: Sheet.Bar, _ whole: Int) -> Bool {
        (0...1).allSatisfy { hand in bar.voices.filter { $0.staff == hand }.map { Sheet.starts($0.events, bar: whole).last! }.max() == whole }
    }

    private static func words(_ own: Difference) -> String {
        func name(_ pitch: Sheet.Pitch) -> String { Music.letters[((pitch.step % 7) + 7) % 7] + ([-2: "𝄫", -1: "♭", 1: "♯", 2: "𝄪"][pitch.alter] ?? "") }
        return switch own.kind {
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
            guard let best = identifier.find(window.notes, cores: cores).first, best.worth >= bound(window.notes) else { continue }
            let piece = identifier.pieces[best.piece]
            if let last = out.last, last.piece.title == piece.title, last.piece.composer == piece.composer { out[out.count - 1] = Part(bars: last.bars.lowerBound..<window.bars.upperBound, piece: piece) } else { out.append(Part(bars: window.bars, piece: piece)) }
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
        // Pages of one work, and beside them what else was found on them.
        for own in Dictionary(grouping: works.reduce(into: [ListedPiece]()) { if !$0.contains($1) { $0.append($1) } }, by: { whole($0.id) }).values.sorted(by: { $0.count > $1.count }) { if let name = name(own) { out.append(name) } }
        if let numbered { let own = name([numbered])!; if let at = works.first(where: { whole($0.id) == whole(numbered.id) }) { _ = at } else { out.insert(own, at: 0) } }
        let others = parts.filter { $0.piece.source != .checked || $0.piece.id.flatMap { list[$0] } == nil }.map { part in part.piece.id.flatMap { list[$0] }.flatMap { name([$0]) } ?? Name(title: part.piece.title, composer: part.piece.composer) }
        // An uploader's name counts more than a heading only if the page has none.
        if let printed { out.append(printed) }
        out += others
        return out.reduce(into: []) { if !$0.contains($1), !$1.title.isEmpty { $0.append($1) } }
    }

    private static let plain: Set<String> = ["allegro", "andante", "moderato", "presto", "adagio", "largo", "lento", "vivace", "allegretto", "andantino", "prestissimo", "larghetto", "grave", "tempo", "con", "moto", "molto", "poco", "assai", "ma", "non", "troppo", "di", "dolce", "cantabile", "espressivo", "cresc", "legato", "piano", "pianoforte", "edited", "arranged", "arr", "copyright", "page", "allargando", "marcato", "sempre", "simile", "ped"]

    /// What stands printed over the music: the largest line, and the one with a composer's name.
    static func heading(_ lines: [Line], _ list: PieceList) -> Name? {
        let names = Dictionary(list.composers.enumerated().flatMap { place, one in PieceList.split(one.name).filter { $0.count > 3 }.map { ($0, place) } }) { first, _ in first }
        func composer(_ line: Line) -> Int? { let own = PieceList.split(line.text); return own.count <= 6 ? own.compactMap { names[$0] }.first : nil }
        let by = lines.first { composer($0) != nil }
        let titles = lines.filter { line in
            let own = PieceList.split(line.text).filter { $0.count > 2 && $0.first!.isLetter }
            return !own.isEmpty && line.text != by?.text && own.contains { !plain.contains($0) } && line.text.count { $0.isLetter } * 2 > line.text.count
        }
        guard let title = titles.max(by: { $0.height < $1.height }) else { return nil }
        // What stands small right under it belongs to it: "(In G)".
        let under = lines.first { $0.y > title.y && $0.y - title.y < 3 * title.height && $0.text.hasPrefix("(") && $0.text.hasSuffix(")") }
        let text = [title.text, under?.text ?? ""].filter { !$0.isEmpty }.joined(separator: " "), isLoud = text == text.uppercased()
        return Name(title: isLoud ? text.capitalized : text, composer: by.flatMap { composer($0) }.map(list.name) ?? "")
    }

    /// Once for a reading, after all its pages are read, repaired and joined. `score`: a typed score of the app.
    static func look(_ sheet: Sheet, _ fixes: ScanFixes, words: [Line], pictures: [(image: CGImage, top: Double)], identifier: Identifier?, list: PieceList, cores: Int = 4, score: (String) -> Sheet?) -> Found {
        var out = Found(sheet: sheet, fixes: fixes)
        let parts = identifier.map { Self.parts(sheet, $0, cores: cores) } ?? []
        out.names = names(parts, words, list)
        if out.sheet.title.isEmpty, let name = out.names.first { (out.sheet.title, out.sheet.composer) = (name.title, name.composer) }
        var known = Sheet()
        var ids: [String] = []
        for part in parts { if let id = part.piece.id, !ids.contains(id) { ids.append(id); known.bars += score(id)?.bars ?? [] } }
        if !known.bars.isEmpty {
            let changes = compared(sheet, with: known, pictures.compactMap { Eye($0.image, top: $0.top) }, first: (fixes.items.map(\.id).max() ?? -1) + 1)
            out.fixes.add(changes, to: &out.sheet)
        }
        return out
    }
}
