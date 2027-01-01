import Foundation

/// Ticks and seconds of one who plays, from point to point.
struct Timeline {
    private(set) var points: [(tick: Double, time: Double)]

    init(_ points: [(tick: Double, time: Double)]) { self.points = points }
    /// One tempo all the time, in quarter notes a minute.
    init(from: Double, to: Double, tempo: Double) { points = [(from, from / 8 / tempo), (max(to, from + 1), max(to, from + 1) / 8 / tempo)] }

    /// The point at which the stretch with a value begins; before the first and after the last one the tempo of its neighbours goes on.
    private func place(_ value: Double, _ of: (((tick: Double, time: Double)) -> Double)) -> Int {
        var low = 0, high = points.count - 2
        while low < high {
            let middle = (low + high + 1) / 2
            if of(points[middle]) <= value { low = middle } else { high = middle - 1 }
        }
        return low
    }
    func time(_ tick: Double) -> Double {
        let at = place(tick) { $0.tick }, (a, b) = (points[at], points[at + 1])
        return a.time + (tick - a.tick) * (b.time - a.time) / (b.tick - a.tick)
    }
    func tick(_ time: Double) -> Double {
        let at = place(time) { $0.time }, (a, b) = (points[at], points[at + 1])
        return a.tick + (time - a.time) * (b.tick - a.tick) / max(1e-6, b.time - a.time)
    }
    /// So much longer, all of it alike.
    func times(_ much: Double) -> Timeline { Timeline(points.map { ($0.tick, $0.time * much) }) }
    /// Seconds for a tick.
    func pace(_ tick: Double) -> Double {
        let at = place(tick) { $0.tick }, (a, b) = (points[at], points[at + 1])
        return (b.time - a.time) / (b.tick - a.tick)
    }

    /// `paces`: how much longer than usual a tick takes at a place; `holds`: seconds that are waited from a place on.
    init(from: Double, to: Double, tempo: Double, holds: [Double: Double] = [:], paces: (Double) -> Double) {
        var all: [(tick: Double, time: Double)] = [(from, 0)], now = from, time = 0.0
        let step = 60.0, held = holds.sorted { $0.key < $1.key }
        while now < to {
            let next = min(to, now + step)
            time += (next - now) / 8 / tempo * paces((now + next) / 2) + held.filter { now <= $0.key && $0.key < next }.map(\.value).reduce(0, +)
            now = next
            all.append((now, time))
        }
        if all.count < 2 { all.append((from + 1, 1 / 8 / tempo)) }
        points = all
        let zero = self.time(0)
        points = points.map { ($0.tick, $0.time - zero) }
    }

    /// Through the times of bar lines, without a corner at any of them, and without going back (Fritsch and Carlson).
    init(through lines: [(tick: Double, time: Double)], tempo: Double) {
        guard lines.count > 2 else { self.init(from: lines.first?.tick ?? 0, to: lines.last?.tick ?? 480, tempo: tempo); return }
        let slopes = zip(lines, lines.dropFirst()).map { ($1.time - $0.time) / ($1.tick - $0.tick) }
        var ends = [slopes[0]] + zip(slopes, slopes.dropFirst()).map { 2 * $0 * $1 / ($0 + $1) } + [slopes.last!]
        for (at, slope) in slopes.enumerated() { (ends[at], ends[at + 1]) = (min(ends[at], 3 * slope), min(ends[at + 1], 3 * slope)) }
        var all: [(tick: Double, time: Double)] = []
        for (at, (a, b)) in zip(lines, lines.dropFirst()).enumerated() {
            let long = b.tick - a.tick, count = max(1, Int(long / 60))
            for part in 0..<count {
                let x = Double(part) / Double(count), x2 = x * x, x3 = x2 * x
                all.append((a.tick + long * x, (2 * x3 - 3 * x2 + 1) * a.time + (x3 - 2 * x2 + x) * long * ends[at] + (3 * x2 - 2 * x3) * b.time + (x3 - x2) * long * ends[at + 1]))
            }
        }
        self.init(all + [lines.last!])
        let zero = self.time(0)
        points = points.map { ($0.tick, $0.time - zero) }
    }
}

/// Some bars with a partner. Times are ticks, 480 to a quarter, in the order in which it is performed: 0 is the first bar on the page, before it the partner may
/// play alone, and where things go wrong the order is another one than that of the page.
struct OthersExercise {
    /// What the user has to play at a time. `isFree`: it says nothing, because the partner has just jumped.
    struct Moment { let tick: Double, keys: Set<Int>, page: Int; var isFree = false }
    struct Note { let key: Int, on: Double, off: Double; var force = 1.0, by = Sheet.Instrument.piano }
    struct Word: Hashable { let tick: Int, text: String }
    struct Jump { let at: Double, what: String }
    /// The page asks the leader for something.
    struct Ask { enum Kind { case slower, hold }; let kind: Kind, from: Double, to: Double }

    let step: OthersStep, stage: Int, title: String, partner: String, mark: String, level: Double
    private(set) var tempo: Double
    /// Slower than the app would have it, by the user's own choice: the step does not get known by it.
    private(set) var isSlow = false
    /// The tempo that the app gave it, and whether that was slow already.
    private var given: (tempo: Double, isSlow: Bool)?
    /// The player left out the beat: the partner waits for each note of the player's.
    var isLoose = false
    /// The same at the tempo that the player sets, with all that happens on the way.
    func at(_ tempo: Double) -> OthersExercise {
        var own = self
        let first = given ?? (self.tempo, isSlow)
        (own.given, own.tempo, own.plan, own.isSlow) = (first, tempo, plan.times(self.tempo / tempo), first.isSlow || tempo < 0.95 * first.tempo)
        return own
    }
    /// How much of the tempo that the app gave it.
    var share: Double { given.map { tempo / $0.tempo } ?? 1 }
    var beatsAMinute: Int { Int((480 * tempo / beat).rounded()) }
    /// The user has the tune because the piano part goes farther than the keys: how hard the next music is stays as it was.
    var isInstead = false
    /// The page: the user's part, and the partner's staff above it.
    let sheet: Sheet
    var above: Sheet?
    var moments: [Moment] = [], notes: [Note] = [], plan: Timeline
    /// Where it begins, and where it ends.
    var from = 0.0, total: Double
    /// The bar lines in the order of the performance, with the tick on the page that stands there.
    var lines: [(tick: Double, page: Int)] = []
    /// On the page: what is covered, and what stands above the bars.
    var covered: [Range<Int>] = [], words: [Word] = []
    var leads: [Range<Double>] = [], asks: [Ask] = [], jumps: [Jump] = []
    /// The partner waits there for the user.
    var cues: [Double] = []
    /// Where the partner breathes, for the sign on the page.
    var breaths: [Double] = []
    /// Only there the distance counts, where that is said.
    var windows: [Range<Double>] = []
    /// The bars in which the user plays what they like.
    var solos: [Range<Double>] = []
    var symbols: [Word] = []
    let beat: Double
    /// How strongly the partner follows, 1 for as much as a good accompanist does.
    var give = 0.0
    /// How much of the distance that the stage allows the settings give.
    var loose = 1.0
    var limit: Int { Int((Double(step.limits[stage - 1]) * loose).rounded()) }
    /// The strokes of the band's drums, and the style that they are from.
    var strokes: [Style.Beat] = [], groove = "", isSwung = false
    /// Seconds of a beat at a tick. The band keeps its tempo; where it swings, the halves of a beat are not equally long.
    func pulse(_ tick: Double) -> Double { step == .band ? beat / 8 / tempo : beat * plan.pace(tick) }
    /// How long the first bar is, or the upbeat, in ticks.
    var firstBar: Double { lines.count > 1 ? lines[1].tick - lines[0].tick : 1920 }
    /// The count-off: as many beats as fill the time that is set, at the tempo in which it begins, each with whether a bar begins there. Before an upbeat the last bar is shorter by it.
    func countOff(_ set: Int) -> [Bool] {
        let full = Double(sheet.time(at: 0).ticks)
        let whole = max(1, Int((full / beat).rounded())), upbeat = from == 0 && firstBar < full ? Int((firstBar / beat).rounded()) : 0
        return (0..<max(1, SoloExercise.counted(Double(set), pulse(from + 1)))).reversed().map { ($0 + 1 + upbeat) % whole == 0 }
    }
    var showsBreath: Bool { !breaths.isEmpty && !(step == .entries && stage == 3) }

    func leads(at tick: Double) -> Bool { isLoose || leads.contains { $0.contains(tick) } }
    func waits(at tick: Double) -> Bool { isLoose || cues.contains(tick) }
    var follows: Double { isLoose ? 1 : give }
    /// It begins with the first key of the player.
    var waitsForStart: Bool { moments.first.map { waits(at: $0.tick) } ?? false }
    /// The place on the page at a time of the performance.
    func page(_ tick: Double) -> Double {
        guard let line = lines.last(where: { $0.tick <= tick }) else { return tick }
        return Double(line.page) + tick - line.tick
    }

    // MARK: From a piece

    /// `speed`: a share of the tempo of the piece. `set`: the tempo that the user chose, in quarter notes a minute.
    init?(_ step: OthersStep, _ stage: Int, _ piece: DuetPiece, _ cut: DuetPiece.Cut, _ music: (own: Sheet, other: Sheet, more: [Sheet]), curves: [[Double]], turn: Int, tempo speed: Double, least: Int = 0, at set: Double? = nil) {
        let count = min(music.own.bars.count, music.other.bars.count), bars = cut.bars.clamped(to: 0..<count)
        guard bars.count > 1 else { return nil }
        // Bars that the partner has before the user comes in stand before the page.
        let isCounted = step == .entries && cut.kind != "entry", alone = !isCounted ? 0 : cut.kind == "wait" ? min(cut.count, bars.count - 1) : min(bars.count - 1, [1 + turn / 2 % 2, 4, 4][stage - 1])
        let shown = bars.lowerBound + alone..<bars.upperBound, begins = music.own.begins, zero = begins[shown.lowerBound]
        let metre = music.own.time(at: shown.lowerBound)
        (self.step, self.stage, level, mark, partner) = (step, stage, cut.level, Duets.mark(piece, cut), piece.partner)
        title = piece.name + (shown.count == count ? "" : ", bars \(shown.lowerBound + 1) to \(shown.upperBound)")
        beat = metre.unit >= 8 && metre.beats % 3 == 0 && metre.beats > 3 ? 3 * 1920 / Double(metre.unit) : 1920 / Double(metre.unit)
        // Not below the slowest tempo that is set, but no faster than the piece is.
        tempo = set ?? max(20, Double(min(least, piece.tempo)), Double(piece.tempo) * speed)
        isSlow = tempo < 0.95 * max(20, Double(piece.tempo) * speed)
        sheet = music.own.excerpt(shown)
        above = piece.isSung ? music.other.excerpt(shown) : nil
        total = Double(begins[shown.upperBound] - zero)
        from = Double(begins[bars.lowerBound] - zero)
        plan = Timeline(from: from, to: total, tempo: tempo)

        // A quarter a second, so that seconds are quarters.
        func played(_ sheet: Sheet) -> [(on: Double, off: Double, key: Int)] { sheet.sounding(tempo: 60).map { ((480 * $0.on).rounded() - Double(zero), (480 * $0.off).rounded() - Double(zero), $0.key) } }
        var graces: Set<[Int]> = []
        for bar in bars { for voice in music.own.bars[bar].voices { for (event, start) in zip(voice.events, Sheet.starts(voice.events, bar: music.own.ticks(of: bar))) where event.isGrace { event.pitches.forEach { graces.insert([begins[bar] - zero + max(0, start - 60), $0.key]) } } } }
        let mine = played(music.own).filter { $0.on >= from && $0.on < total && !graces.contains([Int($0.on), $0.key]) }, voices = ([music.other] + music.more).map { played($0).filter { $0.on >= from && $0.on < total } }, theirs = voices.flatMap { $0 }.sorted { ($0.on, $0.key) < ($1.on, $1.key) }
        func moments(_ all: [(on: Double, off: Double, key: Int)], _ isFree: Bool = false, at shift: Double = 0) -> [Moment] {
            Dictionary(grouping: all) { $0.on }.map { Moment(tick: $0.key + shift, keys: Set($0.value.map(\.key)), page: Int($0.key), isFree: isFree) }.sorted { $0.tick < $1.tick }
        }
        self.moments = moments(mine.filter { $0.on >= 0 })
        // The app's voice reaches up to D♯6: a part that goes higher is played by a violin.
        let by = piece.instrument == .singer && (theirs.map(\.key).max() ?? 0) > 88 ? .violin : piece.instrument
        notes = voices.enumerated().flatMap { index, all in all.map { Note(key: $0.key, on: $0.on, off: min($0.off, total), by: piece.with.map { $0[min(index, $0.count - 1)] } ?? by) } }.sorted { $0.on < $1.on }
        lines = (shown.lowerBound...shown.upperBound).map { (Double(begins[$0] - zero), begins[$0] - zero) }
        /// The user's own part is played by the app where the user counts.
        if alone > 0 { notes += mine.filter { $0.on < 0 }.map { Note(key: $0.key, on: $0.on, off: min($0.off, 0), force: 0.8) } }
        // Where the partner comes in after a silence of a beat.
        var last = -Double.infinity, entries: [Double] = []
        for note in theirs { if note.on - last >= beat - 5 { entries.append(note.on) }; last = max(last, note.off) }
        let tempo = tempo, total = total, from = from, beat = beat
        breaths = piece.isSung ? entries.filter { $0 >= beat || $0 > 0 && step == .entries } : []
        /// Bars at which the partner begins a phrase, two bars at least from one to the next.
        var phrases: [Int] = [0]
        for bar in 1..<max(2, shown.count) where bar < shown.count {
            let line = lines[bar].tick, early = entries.contains { $0 > line - (lines[bar].tick - lines[bar - 1].tick) / 2 && $0 <= line + beat }
            if bar - phrases.last! >= 2 && early && shown.count - bar >= 2 || bar - phrases.last! >= 4 && shown.count - bar >= 2 { phrases.append(bar) }
        }
        let lines = lines, long = lines.count > 1 ? lines[1].tick - lines[0].tick : 1920
        func random(_ number: Int) -> Double { let x = sin(Double(turn * 37 + number * 101 + 7)) * 43758.5453; return x - x.rounded(.down) }

        switch step {
        case .strict: break
        case .goesOn:
            // Never the first bar, never the last one, and never two of them side by side.
            let open = Array(1..<max(1, shown.count - 1)), wanted = (stage == 1 ? 1 : 2) * max(1, shown.count / 16)
            guard !open.isEmpty else { return nil }
            var holes: [Int] = []
            for number in 0..<8 * max(1, shown.count / 16) where holes.count < min(wanted, max(1, open.count / 2)) {
                let own = open[Int(random(number) * Double(open.count))]
                if !holes.contains(where: { abs($0 - own) < 2 }) { holes.append(own) }
            }
            covered = holes.sorted().map { lines[$0].page..<lines[$0 + 1].page }
            let covered = covered
            self.moments.removeAll { own in covered.contains { $0.contains(own.page) } }
        case .entries:
            // The entry itself counts, and two bars after it.
            let entry = alone > 0 ? 0 : entries.first { $0 >= Double(cut.count) * long - beat } ?? 0
            windows = [entry - 1..<entry + 2 * long + 1]
            if alone > 0 { words = [] }
        case .changes:
            let share = stage == 1 ? 0.5 : stage == 2 ? 1 : [0.7, 1, 1.35][Int(random(1) * 3)]
            let marks = piece.changes.filter { bars.contains($0.bar) }.map { (tick: Double(begins[$0.bar] + $0.tick - zero), what: $0.what) }
            plan = Self.changed(marks, from: from, to: total, tempo: tempo, bar: long, beat: beat, share: share)
            words = marks.filter { $0.tick >= 0 }.map { Word(tick: Int($0.tick), text: ["slow": "rit.", "fast": "accel.", "slower": "meno mosso", "faster": "più mosso", "back": "a tempo", "hold": "𝄐"][$0.what] ?? $0.what) }
            windows = marks.filter { $0.what != "back" }.map { $0.tick - 1..<$0.tick + 2.5 * long }
        case .free:
            let share = stage == 1 ? 0.5 : 1.0, all = piece.timing ?? []
            var parts: [Double], whole = long / 8 / tempo
            if !all.isEmpty {
                let row = all[turn % all.count], here = Array(row[min(shown.lowerBound, max(0, row.count - 1))..<min(row.count, shown.upperBound)])
                guard here.count > 1 else { return nil }
                // The singer's own tempo, and as much of it as is asked for.
                let sung = Double(here.sorted()[here.count / 2]) / 100
                parts = here.map { Double($0) / 100 / sung }
                if set == nil { whole = min(sung / speed, max(sung, long / 8 / Double(least))) }
                (self.tempo, isSlow) = (long / 8 / whole, whole > sung / speed / 0.95)
            } else {
                guard !curves.isEmpty else { return nil }
                // A phrase begins where one began there: at a multiple of four bars.
                let row = curves[turn % curves.count], first = max(0, min(row.count - shown.count, 4 * Int(random(2) * Double(row.count / 4))))
                parts = shown.indices.map { row[(first + $0 - shown.lowerBound) % row.count] }
            }
            while parts.count < shown.count { parts.append(1) }
            var time = 0.0, through: [(tick: Double, time: Double)] = [(0, 0)]
            for bar in 0..<shown.count {
                time += max(0.3, 1 + (min(2, max(0.6, parts[bar])) - 1) * share) * whole * (lines[bar + 1].tick - lines[bar].tick) / long
                through.append((lines[bar + 1].tick, time))
            }
            plan = Timeline(through: through, tempo: tempo)
            if stage == 3 {
                let base = plan, extra = entries.filter { $0 > beat }.enumerated().map { (tick: $1, wait: 0.1 + 0.15 * random($0 + 5)) }
                plan = Timeline(base.points.map { point in (point.tick, point.time + extra.map { min(1, max(0, (point.tick - $0.tick + beat / 2) / (beat / 2))) * $0.wait }.reduce(0, +)) })
            }
        case .balance:
            let size = shown.count
            notes = notes.map { note in
                var note = note
                let bar = max(0, lines.lastIndex { $0.tick <= note.on } ?? 0)
                note.force = switch stage {
                case 1: (bar < size / 2) == (turn % 2 == 0) ? 1.05 : 0.6
                case 2: (bar / 2 + turn) % 2 == 0 ? 1.05 : 0.6
                default: 0.83 + 0.25 * cos(2 * .pi * note.on / (4 * long) + (turn % 2 == 0 ? 0 : .pi))
                }
                return note
            }
        case .leads:
            leads = [-Double.infinity..<Double.infinity]
            give = [1, 0.75, 0.5][stage - 1]
            cues = self.moments.first.map { [$0.tick] } ?? []
            let end = shown.count
            if stage == 1 || end < 6 {
                asks = [Ask(kind: .slower, from: lines[end - 2].tick, to: total)]
                words = [Word(tick: lines[end - 2].page, text: "slow down")]
            } else {
                let middle = end / 2 - 1
                asks = [Ask(kind: .slower, from: lines[middle].tick, to: lines[middle + 1].tick)]
                words = [Word(tick: lines[middle].page, text: "slow down"), Word(tick: lines[middle + 1].page, text: "in tempo")]
                // The first note of the last bar but one is held, and all wait for what comes after it.
                let first = self.moments.filter { $0.tick >= lines[end - 2].tick }
                if first.count > 1, first[1].tick - first[0].tick <= 2 * beat {
                    asks.append(Ask(kind: .hold, from: first[0].tick, to: first[1].tick))
                    words.append(Word(tick: first[0].page, text: "hold"))
                    cues.append(first[1].tick)
                }
            }
        case .turns:
            let isFirst = turn % 2 == 0, ends = phrases.dropFirst().map { lines[$0].tick } + [Double.infinity]
            var ranges: [(range: Range<Double>, isUser: Bool)] = []
            for (number, end) in ends.enumerated() { ranges.append((number == 0 ? -Double.infinity..<end : lines[phrases[number]].tick..<end, (number % 2 == 0) == isFirst)) }
            leads = ranges.filter(\.isUser).map(\.range)
            (give, cues) = (0.9, isFirst ? self.moments.first.map { [$0.tick] } ?? [] : [])
            let much = [0.12, 0.2, 0.2][stage - 1], theirs = ranges.filter { !$0.isUser }.map { max(0, $0.range.lowerBound)..<min(total, $0.range.upperBound) }.filter { $0.upperBound > $0.lowerBound }
            // A phrase of the partner's goes on a little in the middle, and slows down to its end.
            plan = Timeline(from: from, to: total, tempo: tempo) { tick in
                guard let own = theirs.first(where: { $0.contains(tick) }) else { return 1 }
                let place = (tick - own.lowerBound) / (own.upperBound - own.lowerBound)
                return 1 - 0.4 * much * sin(.pi * min(1, place / 0.7)) + (place > 0.7 ? much * (place - 0.7) / 0.3 : 0)
            }
            words = ranges.enumerated().filter { stage < 3 || $0.offset == 0 }.map { Word(tick: Int(max(0, $1.range.lowerBound)), text: $1.isUser ? "you lead" : "\(piece.partner) leads") }
        case .trouble:
            // The performance goes from stretch to stretch of the page.
            var stretches: [(from: Int, to: Int, what: String?, isFree: Bool)] = [], now = 0
            let size = shown.count, every = max(4, size / (stage + 1))
            for number in 0..<stage {
                let bar = (number + 1) * every
                guard bar < size - 1, bar > now + 1 else { continue }
                let kind = (turn + number) % 3
                stretches.append((now, bar, nil, false))
                switch kind {
                // It comes in a bar late: the bar before is played once more.
                case 0: stretches.append((bar - 1, bar, "came in a bar late", true)); now = bar
                case 1: now = bar + 1; stretches.append((now, now, "left out a bar", true))
                default:
                    let back = phrases.last { $0 <= bar - 2 } ?? max(0, bar - 2)
                    now = max(back, bar - 4)
                    stretches.append((now, now, "went back \(bar - now) bars", true))
                }
            }
            stretches.append((now, size, nil, false))
            var at = 0.0, order: [(tick: Double, page: Int)] = [], own: [Moment] = [], sung: [Note] = [], free = -1.0
            for stretch in stretches {
                if let what = stretch.what { jumps.append(Jump(at: at, what: what)); free = at }
                guard stretch.to > stretch.from else { continue }
                let begin = lines[stretch.from].tick, end = lines[stretch.to].tick, shift = at - begin
                order += (stretch.from..<stretch.to).map { (lines[$0].tick + shift, lines[$0].page) }
                own += self.moments.filter { begin <= $0.tick && $0.tick < end }.map { Moment(tick: $0.tick + shift, keys: $0.keys, page: $0.page, isFree: $0.tick + shift < free + long && free >= 0) }
                if !stretch.isFree { sung += notes.filter { begin <= $0.on && $0.on < end }.map { Note(key: $0.key, on: $0.on + shift, off: min($0.off, end) + shift, force: $0.force, by: $0.by) } }
                at += end - begin
            }
            guard !jumps.isEmpty else { return nil }
            (self.moments, notes, self.lines, self.total) = (own, sung, order + [(at, lines[size].page)], at)
            breaths = []
            plan = Timeline(from: 0, to: at, tempo: tempo)
        case .band: return nil
        }
        notes.sort { ($0.on, $0.key) < ($1.on, $1.key) }
        guard self.moments.contains(where: { !$0.isFree }), !notes.isEmpty else { return nil }
    }

    /// The tempo as a singer changes it at these signs.
    static func changed(_ marks: [(tick: Double, what: String)], from: Double, to: Double, tempo: Double, bar: Double, beat: Double, share: Double) -> Timeline {
        struct Span { let from: Double, to: Double, first: Double, last: Double }
        var spans: [Span] = [], base = 1.0, holds: [Double: Double] = [:]
        for (at, mark) in marks.enumerated() {
            let next = marks[(at + 1)...].first { $0.what != "hold" }?.tick ?? .infinity
            switch mark.what {
            case "hold": holds[mark.tick] = share * beat / 8 / tempo
            case "slow": spans.append(Span(from: mark.tick, to: min(next, mark.tick + 2 * bar), first: base, last: base * (1 + 0.45 * share)))
            case "fast": spans.append(Span(from: mark.tick, to: min(next, mark.tick + 2 * bar), first: base, last: base * (1 - 0.2 * share)))
            case "slower": base = 1 + 0.25 * share; spans.append(Span(from: mark.tick, to: .infinity, first: base, last: base))
            case "faster": base = 1 - 0.15 * share; spans.append(Span(from: mark.tick, to: .infinity, first: base, last: base))
            default: base = 1; spans.append(Span(from: mark.tick, to: .infinity, first: 1, last: 1))
            }
        }
        let all = spans
        return Timeline(from: from, to: to, tempo: tempo, holds: holds) { tick in
            // After a written change without "a tempo" the tempo from before comes back.
            guard let own = all.last(where: { $0.from <= tick && tick < $0.to }) else { return 1 }
            return own.to == .infinity ? own.last : own.first + (own.last - own.first) * (tick - own.from) / (own.to - own.from)
        }
    }

    // MARK: With a band

    /// What the bass plays the second time under a chord, in half steps above its first note: the fifth that the chord has, which is a half step lower in a diminished chord and a half step higher in an augmented one.
    /// Over a bass note that is not the root the fifth above it counts only where it is a note of the chord; else the same note comes again.
    static func second(_ chord: Tune.Change) -> Int {
        let low = chord.bass.map { ($0.semitones - chord.semitones + 24) % 12 } ?? 0
        if low > 0 { return chord.type.intervals.contains { ($0.semitones - low + 24) % 12 == 7 } ? 7 : 0 }
        let fifths = chord.type.intervals.filter { $0.letters == 4 }.map(\.semitones)
        return fifths.contains(7) ? 7 : fifths.first ?? 0
    }

    /// A tune for the band, of those that the user's choices leave, and first one that was not played yet.
    static func band(_ stage: Int, _ own: Others, of book: LeadBook, tempo: Double, turn: Int, swings: [String: Bool] = [:], at set: Double? = nil, on room: Room = .whole, isSeen: (String) -> Bool) -> OthersExercise? {
        typealias Place = (tune: Int, extract: Int)
        let style = own.style.flatMap { kind in Others.styles.first { $0.kind == kind } }, isOpen = own.tunes.isEmpty
        let all = book.tunes.indices.filter { isOpen || own.tunes.contains(book.tunes[$0].id) }.flatMap { tune in
            book.tunes[tune].extracts.indices.filter { book.tunes[tune].extracts[$0].bars.count >= (isOpen ? 8 : 4) && Style.hasDrums(book.tunes[tune].extracts[$0].time) }.map { Place(tune, $0) }
        }
        func bars(_ place: Place) -> Tune.Extract { book.tunes[place.tune].extracts[place.extract] }
        // Tunes in the metre of the chosen style, and in the chosen keys, where there are enough of them; the others are moved into one of these keys.
        func some(_ list: [Place], _ least: Int, _ fits: (Place) -> Bool) -> [Place] { let some = list.filter(fits); return some.count >= least ? some : list }
        let near = some(some(all, 1) { place in style.map { $0.suits(Style.counted(bars(place).time)) } ?? true }, isOpen ? 10 : 1) { own.takes(bars($0).sharps) }
        let open = near.filter { !isSeen("w:\(book.tunes[$0.tune].id):\($0.extract)") }, left = open.isEmpty ? near : open, keys = own.keys.sorted()
        for number in 0..<min(room.isWhole ? 8 : 20, left.count) {
            let place = left[abs((turn &+ number) &* 7919) % left.count], tune = book.tunes[place.tune], here = bars(place)
            // As long as the user wants it: from its whole song, where that is there.
            var played = here
            if own.bars > 0, own.bars < here.bars.count {
                played = Tune.Extract(time: here.time, sharps: here.sharps, bars: Array(here.bars.prefix(own.bars)), level: here.level, number: here.number, swing: here.swing)
            } else if own.bars > here.bars.count, let song = tune.song, song.count > here.bars.count, Style.hasDrums(song.time), book.songs.contains(where: { $0.tune == place.tune }) {
                let count = min(own.bars, song.count), from = 8 * (abs(turn) % ((song.count - count) / 8 + 1))
                played = song.extract(from..<from + count, level: tune.level)
            }
            let key = own.takes(played.sharps) ? played.sharps : keys[abs(turn) % keys.count]
            if var made = OthersExercise(band: tune, played, "\(place.extract)", sharps: key, stage: stage, tempo: set ?? tempo, turn: turn, swings: swings[tune.id], style: style, hasTune: own.part == .tune), made.fits(room) {
                made.isSlow = made.tempo < 0.95 * tempo
                return made
            }
        }
        return nil
    }

    init?(band tune: Tune, extract: Int, stage: Int, tempo: Double, turn: Int, swings: Bool? = nil, style: Style? = nil) {
        self.init(band: tune, tune.extracts[extract], "\(extract)", sharps: tune.extracts[extract].sharps, stage: stage, tempo: tempo, turn: turn, swings: swings, style: style)
    }

    /// Chords without their root over the bass and the drums; the app plays the tune. `hasTune`: the user has it, and the app the chords.
    /// `swings`: whether it is swung, where the user says it. `style`: the band's, where the user chose one.
    init?(band tune: Tune, _ bars: Tune.Extract, _ name: String, sharps: Int, stage: Int, tempo: Double, turn: Int, swings: Bool? = nil, style chosen: Style? = nil, hasTune: Bool = false) {
        let time = Style.counted(bars.time), style = chosen.flatMap { $0.suits(time) ? $0 : nil }, sways = bars.time[1] < 8 ? style?.isSwung ?? swings ?? Style.swings(tune) : nil
        guard let made = LeadExercise(tune, bars, .spread, sharps: sharps, tempo: Int(tempo), swings: sways) else { return nil }
        // Where the beat has three parts it is a dotted quarter.
        let metre = made.sheet.time(at: 0), whole = metre.ticks, count = made.sheet.bars.count, own = Double(whole), pulse = metre.unit == 8 ? 720 : 480
        guard Style.hasDrums(bars.time), count >= 4 else { return nil }
        (step, self.stage, title, partner, mark) = (.band, stage, "\(tune.by.isEmpty ? "" : tune.by + ": ")\(tune.title)", "the band", "w:\(tune.id):\(name)")
        (level, self.tempo, beat, total) = (min(10, bars.level), tempo, Double(pulse), own * Double(count))
        /// The chords from the page of Lead sheets: when each begins, and what each hand has.
        var chords: [(tick: Int, hands: [[Sheet.Pitch]])] = []
        for (number, bar) in made.sheet.bars.enumerated() {
            for voice in bar.voices {
                for (event, start) in zip(voice.events, Sheet.starts(voice.events, bar: whole)) where !event.pitches.isEmpty && !event.isGrace {
                    let tick = number * whole + start, pitches = event.pitches.map { Sheet.Pitch(step: $0.step, alter: $0.alter) }
                    if let at = chords.firstIndex(where: { $0.tick == tick }) { chords[at].hands[voice.staff] = pitches } else { chords.append((tick, voice.staff == 0 ? [pitches, []] : [[], pitches])) }
                }
            }
        }
        chords.sort { $0.tick < $1.tick }
        guard chords.count > 1 else { return nil }
        // Each chord sounds until the next one; four bars are the user's own; a push comes half a beat early; after a stop the band is silent to the end of the bar.
        let solo = stage == 3 ? stride(from: 4, to: count, by: 8).map { $0..<min(count, $0 + 4) } : [], stops = stage == 2 ? stride(from: 3, to: count - 1, by: 4).map { $0 } : []
        var played: [(from: Int, to: Int, hands: [[Sheet.Pitch]])] = [], pushes: Set<Int> = []
        for (at, chord) in chords.enumerated() {
            let bar = chord.tick / whole, end = min(at + 1 < chords.count ? chords[at + 1].tick : count * whole, (bar + 1) * whole)
            if solo.contains(where: { $0.contains(bar) }) || stops.contains(bar) && chord.tick % whole != 0 { continue }
            let isPushed = stage == 2 && chord.tick > 0 && chord.tick % whole == 0 && (bar + turn) % 2 == 0 && !stops.contains(bar - 1) && !stops.contains(bar), from = chord.tick - (isPushed ? 240 : 0)
            if isPushed { pushes.insert(from) }
            if isPushed, let last = played.indices.last, played[last].to > from { played[last].to = from }
            played.append((from, stops.contains(bar) ? chord.tick + pulse : end, chord.hands))
        }
        var page = Sheet()
        (page.title, page.composer, page.tempo, page.isMinor) = (tune.title, tune.by, Int(tempo), tune.minor)
        for bar in 0..<count {
            let begin = bar * whole, end = begin + whole
            page.bars.append(Sheet.Bar(voices: (0...1).map { staff in
                var events: [Sheet.Event] = [], now = begin
                func add(_ pitches: [Sheet.Pitch], to tick: Int, isTied: Bool) {
                    // What no single note is long enough for is tied; a note over the middle of the bar is easier to read so, too.
                    while now < tick {
                        let part = Sheet.Length.filling(tick - now), last = now + Int(part.ticks.rounded()) >= tick
                        events.append(Sheet.Event(pitches: pitches.map { Sheet.Pitch(step: $0.step, alter: $0.alter, isTied: !last || isTied) }, length: part))
                        now += max(1, Int(part.ticks.rounded()))
                    }
                }
                for chord in played where chord.to > begin && chord.from < end && !chord.hands[staff].isEmpty {
                    if chord.from > now { add([], to: chord.from, isTied: false) }
                    add(chord.hands[staff], to: min(end, chord.to), isTied: chord.to > end)
                }
                if now == begin { events = [Sheet.Event(length: Sheet.Length(type: 0))] } else if now < end { add([], to: end, isTied: false) }
                return Sheet.Voice(staff: staff, events: events)
            }, time: bar == 0 ? metre : nil, sharps: bar == 0 ? made.sheet.sharps(at: 0) : nil))
        }
        for staff in 0...1 where !page.bars[0].clefs.contains(where: { $0.staff == staff }) { page.bars[0].clefs.append(made.sheet.clef(staff, at: 0)) }
        // The tune on the page, with rests in the user's own four bars.
        if hasTune {
            guard var line = try? tune.line(bars, tempo: Int(tempo), swings: sways).transposed(to: sharps) else { return nil }
            for bar in line.bars.indices {
                if solo.contains(where: { $0.contains(bar) }) { line.bars[bar].voices[0].events = [Sheet.Event(length: Sheet.Length(type: 0))] }
                if solo.contains(where: { $0.lowerBound == bar + 1 }), let last = line.bars[bar].voices[0].events.indices.last { for pitch in line.bars[bar].voices[0].events[last].pitches.indices { line.bars[bar].voices[0].events[last].pitches[pitch].isTied = false } }
                line.bars[bar].voices.append(Sheet.Voice(staff: 1, events: [Sheet.Event(length: Sheet.Length(type: 0))]))
            }
            page = line
        }
        sheet = page
        moments = hasTune ? made.line.filter { note in !solo.contains { $0.contains(note.start / whole) } }.map { Moment(tick: Double($0.start), keys: [$0.key], page: $0.start) }
            : played.map { Moment(tick: Double($0.from), keys: Set($0.hands.flatMap { $0 }.map(\.key)), page: $0.from) }
        symbols = made.symbols.map { Word(tick: $0.tick, text: $0.name) }
        lines = (0...count).map { (Double($0 * whole), $0 * whole) }
        func isStopped(_ tick: Int) -> Bool { stops.contains(tick / whole) && tick % whole >= pulse }
        func cutOff(_ start: Int, _ end: Int) -> Int { stops.contains(start / whole) ? min(end, start / whole * whole + pulse) : end }
        // In the user's four bars there are only bass and drums.
        notes = hasTune ? played.flatMap { chord in chord.hands.flatMap { $0 }.map { Note(key: $0.key, on: Double(chord.from), off: Double(chord.to), force: 0.7) } } : made.line.filter { note in !isStopped(note.start) && !solo.contains { $0.contains(note.start / whole) } }.map { Note(key: $0.key, on: Double($0.start), off: Double(cutOff($0.start, $0.end)), force: 0.85) }
        // A root on each chord, and the fifth of the chord or the same note once more in the middle of a bar that has one: on the third beat of four, on the second of 6/8.
        let changes = bars.bars.enumerated().flatMap { index, bar in bar.c.map { (tick: index * whole + $0.tick, chord: $0) } }
        let middle = whole == 2880 ? 1440 : pulse == 720 ? 720 : whole == 1920 ? 960 : whole
        for (at, note) in made.bass.enumerated() where !isStopped(note.start) {
            let end = at + 1 < made.bass.count ? made.bass[at + 1].start : note.end, half = note.start + middle
            let first = end - note.start > middle ? half : end, isEarly = pushes.contains(note.start - 240), on = note.start - (isEarly ? 240 : 0)
            notes.append(Note(key: note.key, on: Double(on), off: Double(cutOff(note.start, first)), force: 0.95, by: .bass))
            let more = changes.last { $0.tick <= note.start }.map { Self.second($0.chord) } ?? 0, again = note.key + (more == 0 || note.key + more <= 55 ? more : more - 12)
            if first == half, !isStopped(half) { notes.append(Note(key: again, on: Double(half), off: Double(end), force: 0.85, by: .bass)) }
        }
        notes.sort { ($0.on, $0.key) < ($1.on, $1.key) }
        solos = solo.map { Double($0.lowerBound * whole)..<Double($0.upperBound * whole) }
        isSwung = made.sheet.swings.contains { $0.unit > 0 }
        words = solo.flatMap { [Word(tick: $0.lowerBound * whole, text: "your own")] + ($0.upperBound < count ? [Word(tick: $0.upperBound * whole, text: hasTune ? "the tune" : "chords")] : []) } + stops.map { Word(tick: $0 * whole, text: "stop") }
        if isSwung { words.insert(Word(tick: 0, text: "Swing"), at: 0) }
        // Swing moves all of the band, as it does in Lead sheets.
        let swung = Swung(made.sheet.swings, upbeat: 0, pace: 1 / 8 / tempo, times: made.line.flatMap { [$0.start, $0.end] })
        let points: [(tick: Double, time: Double)] = stride(from: -whole, through: (count + 1) * whole, by: 40).map { (Double($0), swung.sounds(Double($0)) / 8 / tempo) }
        plan = isSwung ? Timeline(points) : Timeline(from: 0, to: total, tempo: tempo)
        if let style = style ?? Style.drummed(tune, time, isSwung: isSwung) {
            // At a stop the bass drum has the one stroke with all, and it comes early with a chord that does. Before the bars change hands the last beat says so.
            let turns = solo.flatMap { [$0.lowerBound * whole, $0.upperBound * whole] }.filter { $0 < count * whole }
            groove = style.id
            strokes = style.beats((count * whole + style.ticks - 1) / style.ticks).filter { beat in
                guard beat.tick < count * whole else { return false }
                let into = beat.tick % whole, next = beat.tick - into + whole
                if stops.contains(beat.tick / whole), into > 0 || beat.key == 36 { return false }
                if beat.key == 36, pushes.contains(beat.tick) || pushes.contains(beat.tick - 240) { return false }
                return !turns.contains(next) || into < whole - pulse || [42, 44, 51].contains(beat.key)
            }
            for tick in stops.map({ $0 * whole }) + pushes { strokes.append(Style.Beat(key: 36, tick: tick, force: 1)) }
            for tick in turns { strokes += [Style.Beat(key: 38, tick: tick - pulse, force: 1), Style.Beat(key: 45, tick: tick - 240, force: 1)] }
            strokes.sort { ($0.tick, $0.key) < ($1.tick, $1.key) }
        }
        guard !moments.isEmpty else { return nil }
    }

    /// Where the metronome is silent, too: what follows a stop.
    func isStop(_ tick: Double) -> Bool {
        guard step == .band, stage == 2, let line = lines.last(where: { $0.tick <= tick }) else { return false }
        return words.contains { $0.text == "stop" && Double($0.tick) == line.tick } && tick - line.tick >= beat
    }
}
