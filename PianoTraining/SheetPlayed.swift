import Foundation

// A sheet as the app plays it: with its ornaments, repeats, tempo and pedal.

extension Sheet {
    /// How the signs are carried out that leave it open.
    struct Manner {
        /// The notes as they are written, each bar once: no ornament, repeat, change of tempo or pedal. Otherwise: notes of a trill or a tremolo a second, the seconds of one note of a mordent, a turn, a rolled chord and a short grace note, and how much longer a fermata is.
        var isPlain = false, trill = 12.0, quick = 0.07, rolled = 0.045, grace = 0.08, fermata = 1.8, caesura = 0.4
        static let plain = Manner(isPlain: true, rolled: 0, grace: 0.03)
    }

    /// Whether a jump leads to a place on this page. "Bourrée I da capo" at the end of Bourrée II means another piece, and "play repeats after D.C." is a remark: what stands before the jump has to be the name of something here, unless there is a Fine to go to.
    private func isHere(_ jump: String) -> Bool {
        func words(_ text: String) -> [String] { text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init) }
        guard let begin = jump.range(of: #"(?i)\bd\. ?[cs]\b|\bd\.[cs]\.|\bda ?capo|\bdal ?segno"#, options: .regularExpression) else { return true }
        let name = words(String(jump[..<begin.lowerBound]))
        guard !name.isEmpty else { return true }
        let texts = bars.flatMap { ($0.signs ?? []).compactMap { $0.text }.filter { $0 != jump } }
        if words(jump).contains("fine") || words(jump).contains("fin"), texts.contains(where: Sign.isFine) { return true }
        // "Menuett" names a "Menuetto", but "Menuet I" no "Menuet II".
        func isSame(_ a: String, _ b: String) -> Bool { a == b || a.count > 4 && b.count > 4 && a.prefix(5) == b.prefix(5) }
        return ([title] + texts).contains { text in
            let all = words(text)
            return all.count >= name.count && (0...all.count - name.count).contains { from in zip(all[from...], name).allSatisfy(isSame) }
        }
    }

    /// The bars as they come: repeats twice, or as often as they say; first and second endings; D.C. and D.S. once, without the repeats, up to Fine or over to the coda.
    var order: [Int] {
        func has(_ bar: Int, _ name: String, _ test: (String) -> Bool = { _ in true }) -> Bool { bars[bar].signs?.contains { $0.name == name && test(($0.text ?? "").lowercased().replacingOccurrences(of: " ", with: "")) } == true }
        func passes(_ bar: Int) -> [Int] { Self.passes(bars[bar].ending ?? "") }
        func leads(_ bar: Int) -> Bool { bars[bar].signs?.contains { $0.name == "jump" && isHere($0.text ?? "") } ?? false }
        // Without a Fine on the page the first part ends where its trio begins.
        let trio = bars.contains { $0.signs?.contains { $0.name == "jump" && Sign.isFine($0.text ?? "") } == true } ? nil
            : bars.indices.dropFirst().first { bars[$0].signs?.contains { ["words", "tempo", "movement"].contains($0.name) && Sign.isTrio($0.text ?? "") } == true }
        var out: [Int] = [], bar = 0, start = 0, time = 1, isBack = false, takesCoda = false
        while bar < bars.count, out.count < 20 * bars.count {
            if isBack, let trio, bar >= trio { return out }
            if bars[bar].opens == true, start != bar { (start, time) = (bar, 1) }
            let own = passes(bar)
            // The other endings are left out; after a jump back it is the last one.
            if !own.isEmpty, isBack ? bars[bar].closes != nil && bars.indices.contains(bar + 1) && !passes(bar + 1).isEmpty || (bars[(bar + 1)...].first { $0.ending != bars[bar].ending }?.ending != nil) : !own.contains(time) { bar += 1; continue }
            out.append(bar)
            if isBack {
                if bars[bar].signs?.contains(where: { $0.name == "jump" && Sign.isFine($0.text ?? "") }) == true { return out }
                if takesCoda, has(bar, "jump", { $0.contains("tocoda") }), let coda = bars.indices.last(where: { has($0, "coda") }), coda > bar { (bar, takesCoda) = (coda, false); continue }
            } else {
                if let times = bars[bar].closes, time < max(times, own.max() ?? 0) { (bar, time) = (start, time + 1); continue }
                if bars[bar].closes != nil { (start, time) = (bar + 1, bars.indices.contains(bar + 1) && !passes(bar + 1).isEmpty ? time : 1) } else if own.isEmpty, time > 1, bars[start...bar].contains(where: { $0.closes != nil }) { (start, time) = (bar, 1) }
                if has(bar, "jump", { $0.contains("d.c") || $0.contains("dacapo") }), leads(bar) { (takesCoda, isBack, bar) = (true, true, 0); continue }
                if has(bar, "jump", { $0.contains("d.s") || $0.contains("dalsegno") }), leads(bar), let segno = bars.indices.first(where: { has($0, "segno") }), segno <= bar { (takesCoda, isBack, bar) = (true, true, segno); continue }
            }
            bar += 1
        }
        return out
    }

    /// Whether the page is played in another order than bar after bar.
    var hasRepeats: Bool { order != Array(bars.indices) }

    /// The bars written out as they are played, one after the other, to be read and practised in one go; `bars`: which bar of the page each of them is.
    var writtenOut: (sheet: Sheet, bars: [Int]) {
        let order = order
        guard var out = order.first.map({ excerpt($0..<$0 + 1) }) else { return (self, []) }
        out.bars = []
        // What follows on the page stays together: slurs and ties go on in it, and only where the music jumps it begins anew with its clefs, key and metre.
        var from = 0
        for to in 1...order.count where to == order.count || order[to] != order[to - 1] + 1 {
            out.bars += excerpt(order[from]..<order[to - 1] + 1).bars
            from = to
        }
        for bar in out.bars.indices {
            (out.bars[bar].opens, out.bars[bar].closes, out.bars[bar].ending) = (nil, nil, nil)
            out.bars[bar].signs?.removeAll { ["jump", "segno", "coda"].contains($0.name) }
        }
        return (out, order)
    }

    /// Where these bars of the page, played one after the other, go at another tempo than the first bar of the piece: as parts of it.
    func bends(_ bars: [Int]) -> [Bend] {
        var speeds: [Double] = [], now = Double(tempo)
        for bar in self.bars.indices { speeds.append(now); for sign in self.bars[bar].signs ?? [] { if let own = sign.speed { now = own } } }
        var out: [Bend] = [], at = 0
        for bar in bars {
            let whole = ticks(of: bar), changes = (self.bars[bar].signs ?? []).compactMap { sign in sign.speed.map { (tick: min(whole, sign.tick), speed: $0) } }.sorted { $0.tick < $1.tick }
            var from = 0, speed = speeds[bar]
            for next in changes + [(whole, 0)] {
                let part = min(4, max(0.25, speed / Double(max(1, tempo))))
                if next.tick > from, abs(part - 1) > 0.01 {
                    if let last = out.last, last.end == at + from, last.to == part { out[out.count - 1] = Bend(start: last.start, end: at + next.tick, from: part, to: part) } else { out.append(Bend(start: at + from, end: at + next.tick, from: part, to: part)) }
                }
                (from, speed) = (next.tick, next.speed)
            }
            at += whole
        }
        return out
    }

    /// The ticks of the page by the seconds in which they are played.
    struct Clock {
        fileprivate struct Span { let time: Double, tick: Int, end: Int, second: Double }
        fileprivate var spans: [Span] = []
        /// Pairs of eighths or sixteenths that the page wants swung.
        fileprivate var swung: Swung?
        private(set) var end = 0.0
        fileprivate mutating func add(_ tick: Int, _ end: Int, _ second: Double) {
            guard end > tick else { return }
            spans.append(Span(time: self.end, tick: tick, end: end, second: second))
            self.end += Double(end - tick) * second
        }
        /// Where the music stands, in ticks from the first bar of the page.
        func tick(_ time: Double) -> Double {
            guard let own = spans.last(where: { $0.time <= time }) ?? spans.first else { return 0 }
            let tick = min(Double(own.end), Double(own.tick) + max(0, time - own.time) / own.second)
            return swung?.written(tick) ?? tick
        }
    }

    /// `tempo`: of the first bar; signs for another one change it in the same measure.
    func clock(tempo: Int, _ manner: Manner = Manner()) -> Clock { pass(tempo: tempo, manner).clock }

    /// Each bar as it comes, with the seconds at each of its ticks.
    private func pass(tempo: Int, _ manner: Manner) -> (clock: Clock, bars: [(bar: Int, first: Int, count: Int)]) {
        var clock = Clock(swung: manner.isPlain || !bars.contains { $0.swing ?? 0 > 0 } ? nil : swung(tempo: tempo)), rows: [(bar: Int, first: Int, count: Int)] = []
        let begins = begins, share = Double(tempo) / Double(max(1, self.tempo))
        // What the page says on the way to each bar holds there also after a jump.
        var speeds: [Double] = [], now = Double(self.tempo)
        for bar in bars.indices { speeds.append(now); for sign in manner.isPlain ? [] : bars[bar].signs ?? [] { if let own = sign.speed { now = own } } }
        for bar in manner.isPlain ? Array(bars.indices) : order {
            let whole = ticks(of: bar), first = clock.spans.count
            var speed = speeds[bar], longer: [(from: Int, to: Int)] = [], pauses: Set<Int> = []
            for voice in manner.isPlain ? [] : bars[bar].voices {
                let starts = Self.starts(voice.events, bar: whole)
                for (index, event) in voice.events.enumerated() where !event.isGrace {
                    if event.marks.contains("fermata") { longer.append((starts[index], min(whole, starts[index + 1]))) }
                    if event.marks.contains("caesura") { pauses.insert(min(whole, starts[index + 1])) }
                }
            }
            // The last part of the longest note under a fermata holds the time.
            let held = Dictionary(longer.map { ($0.to, $0.from) }) { max($0, $1) }
            let changes = manner.isPlain ? [] : (bars[bar].signs ?? []).compactMap { sign in sign.speed.map { (min(whole, sign.tick), $0) } }
            let edges = Set([0, whole] + changes.map(\.0) + held.flatMap { [$0.key, $0.value] } + pauses.flatMap { [$0, max(0, $0 - 1)] }).sorted()
            for (from, to) in zip(edges, edges.dropFirst()) {
                for change in changes where change.0 == from { speed = change.1 }
                var second = 1 / (8 * speed * share)
                if held.contains(where: { $0.value <= from && to <= $0.key }) { second *= manner.fermata }
                if pauses.contains(to), to - from == 1 { second += manner.caesura }
                clock.add(begins[bar] + from, begins[bar] + to, second)
            }
            rows.append((bar, first, clock.spans.count - first))
        }
        return (clock, rows)
    }

    /// The notes by seconds at so many quarter notes a minute, those tied together as one.
    func sounding(tempo: Int, staff: Int? = nil, _ manner: Manner = Manner()) -> [Sounding] {
        let (clock, rows) = pass(tempo: tempo, manner), begins = begins
        var out: [Sounding] = [], open: [Int: Int] = [:], pedals: [(time: Double, isDown: Bool)] = []
        let velocity = loudness
        for (row, own) in rows.enumerated() {
            let bar = own.bar, whole = ticks(of: bar), spans = clock.spans[own.first..<own.first + own.count]
            func time(_ tick: Double) -> Double {
                let written = Double(begins[bar]) + tick, at = clock.swung?.sounds(written) ?? written
                guard let span = spans.last(where: { Double($0.tick) <= at }) ?? spans.first else { return 0 }
                return span.time + (at - Double(span.tick)) * span.second
            }
            // A tie goes on only into the bar that follows on the page.
            if row > 0, rows[row - 1].bar + 1 != bar { open = [:] }
            var all: [(on: Double, off: Double, pitch: Pitch, velocity: Int?, isTied: Bool)] = []
            for voice in bars[bar].voices {
                let starts = Self.starts(voice.events, bar: whole)
                for (index, event) in voice.events.enumerated() where event.gap == nil {
                    let pitches = event.pitches.filter { staff == nil || ($0.isAcross ? 1 - voice.staff : voice.staff) == staff }
                    guard !pitches.isEmpty else { continue }
                    let force = velocity(voice.staff, begins[bar] + starts[index], event, bars[bar], starts[index])
                    if event.isGrace {
                        // Short ones come before the beat, one after the other; a long one takes half of the note after it.
                        let after = voice.events[index...].prefix { $0.isGrace }.count, main = index + after
                        if event.marks.contains("long"), main < voice.events.count {
                            let on = time(Double(starts[main])), half = (time(Double(starts[main + 1])) - on) / 2, before = voice.events[..<index].reversed().prefix { $0.isGrace }.count, count = Double(before + after)
                            all += pitches.map { (on + half * Double(before) / count, on + half * Double(before + 1) / count, $0, force, false) }
                        } else {
                            let on = time(Double(starts[index])) - Double(after) * manner.grace
                            all += pitches.map { (max(0, on), max(0, on) + manner.grace, $0, force, false) }
                        }
                        continue
                    }
                    var on = time(Double(starts[index]))
                    let end = time(Double(min(whole, starts[index + 1]))), length = end - on
                    let small = voice.events[..<index].reversed().prefix { $0.isGrace }
                    if small.contains(where: { $0.marks.contains("long") }) { on += length / 2 }
                    let isShort = event.marks.contains("staccato") || event.marks.contains("staccatissimo") || event.marks.contains("spiccato")
                    let off = isShort ? on + (end - on) / (event.marks.contains("staccatissimo") ? 4 : 2) : event.marks.contains("breath-mark") ? on + (end - on) * 0.75 : end
                    if !manner.isPlain, let notes = played(event, pitches, from: on, to: off, bar: bar, tick: starts[index], next: index + 1 < voice.events.count ? voice.events[index + 1] : nil, manner) {
                        all += notes.map { ($0.on, $0.off, $0.pitch, force, false) }
                        continue
                    }
                    // The second of a tremolo's two chords is in the first one's time already.
                    if !manner.isPlain, index > 0, Self.areTurned(voice.events[index - 1], event) { continue }
                    let order = event.marks.contains("arpeggiate-down") ? pitches.reversed() : pitches, isRolled = event.marks.contains("arpeggiate") || event.marks.contains("arpeggiate-down")
                    let step = isRolled ? min(manner.rolled, length / 2 / Double(max(1, order.count))) : 0
                    all += order.enumerated().map { (on + Double($0.offset) * step, off, $0.element, force, $0.element.isTied && !isShort) }
                }
            }
            for note in all.sorted(by: { $0.on < $1.on }) {
                if let before = open.removeValue(forKey: note.pitch.key), abs(out[before].off - note.on) < 0.01 { out[before] = Sounding(key: note.pitch.key, on: out[before].on, off: note.off, velocity: out[before].velocity) } else { out.append(Sounding(key: note.pitch.key, on: note.on, off: note.off, velocity: note.velocity)) }
                if note.isTied { open[note.pitch.key] = out.lastIndex { $0.key == note.pitch.key } }
            }
            for sign in bars[bar].signs ?? [] where sign.name.hasPrefix("pedal ") && !manner.isPlain {
                if sign.name != "pedal start" { pedals.append((time(Double(sign.tick)), false)) }
                if sign.name != "pedal stop" { pedals.append((time(Double(sign.tick)), true)) }
            }
        }
        guard !pedals.isEmpty else { return out }
        // A key that is let go while the pedal is down sounds on until it comes up.
        return out.map { note in
            guard let last = pedals.last(where: { $0.time < note.off - 0.001 }), last.isDown else { return note }
            return Sounding(key: note.key, on: note.on, off: max(note.off, pedals.first { !$0.isDown && $0.time >= note.off - 0.001 }?.time ?? clock.end), velocity: note.velocity)
        }
    }

    /// The note above one with an ornament, or below it: with the sign at the ornament, else with the one that holds there in the bar, else as the key has it.
    func neighbour(of main: Pitch, _ up: Bool, _ event: Event, bar: Int, tick: Int) -> Pitch {
        let step = max(0, main.step + (up ? 1 : -1)), sign = event.marks.first { $0.hasPrefix(up ? "above " : "below ") }?.components(separatedBy: " ")
        let before = bars[bar].voices.flatMap { voice in
            zip(voice.events, Self.starts(voice.events, bar: ticks(of: bar))).filter { $0.1 <= tick }.flatMap { event, start in event.pitches.filter { $0.step == step }.map { (start: start, alter: $0.alter) } }
        }
        return Pitch(step: step, alter: sign.flatMap { Music.marks[$0[1]] } ?? before.max { $0.start < $1.start }?.alter ?? key(at: bar).sign(ofStep: step))
    }

    /// An ornament, a tremolo or a glissando note by note; nothing where the note is struck once.
    private func played(_ event: Event, _ pitches: [Pitch], from: Double, to: Double, bar: Int, tick: Int, next: Event?, _ manner: Manner) -> [(pitch: Pitch, on: Double, off: Double)]? {
        let length = to - from, main = pitches.last!, rest = pitches.dropLast().map { (pitch: $0, on: from, off: to) }
        func near(_ up: Bool) -> Pitch { neighbour(of: main, up, event, bar: bar, tick: tick) }
        func turns(_ groups: [[Pitch]], _ count: Int) -> [(pitch: Pitch, on: Double, off: Double)] {
            let own = length / Double(count)
            return (0..<count).flatMap { place in groups[place % groups.count].map { ($0, from + Double(place) * own, from + Double(place + 1) * own) } }
        }
        /// The quick notes first, the note itself for the rest of its time.
        func quickly(_ notes: [Pitch]) -> [(pitch: Pitch, on: Double, off: Double)] {
            let own = min(manner.quick, length / Double(notes.count + 1))
            return rest + notes.enumerated().map { ($0.element, from + Double($0.offset) * own, from + Double($0.offset + 1) * own) } + [(main, from + Double(notes.count) * own, to)]
        }
        if event.marks.contains("trill-mark") || event.marks.contains("wavy-line") { return rest + turns([[main], [near(true)]], max(3, Int(length * manner.trill) / 2 * 2 + 1)) }
        if event.marks.contains("mordent") { return quickly([main, near(false)]) }
        if event.marks.contains("inverted-mordent") { return quickly([main, near(true)]) }
        if event.marks.contains("turn") { return quickly([near(true), main, near(false)]) }
        if event.marks.contains("inverted-turn") { return quickly([near(false), main, near(true)]) }
        for (name, first) in [("delayed-turn", true), ("delayed-inverted-turn", false)] where event.marks.contains(name) {
            let own = min(manner.quick, length / 6), start = to - 4 * own
            return rest + [(main, from, start)] + [near(first), main, near(!first), main].enumerated().map { ($0.element, start + Double($0.offset) * own, start + Double($0.offset + 1) * own) }
        }
        if let next, Self.areTurned(event, next) {
            let own = length * (1 + next.length.ticks / event.length.ticks), count = max(2, Int(own * manner.trill) / 2 * 2)
            return (0..<count).flatMap { place in (place % 2 == 0 ? pitches : next.pitches).map { ($0, from + Double(place) * own / Double(count), from + Double(place + 1) * own / Double(count)) } }
        }
        if let mark = event.marks.first(where: { $0.hasPrefix("tremolo-") && !$0.contains("to") }) {
            // One stroke is eighths, two are sixteenths.
            let strokes = Double(String(mark.last!)) ?? 3, count = max(2, Int((event.length.ticks / (480 / pow(2, strokes))).rounded()))
            return turns([pitches], min(count, max(2, Int(length * 1.5 * manner.trill))))
        }
        if event.marks.contains("glissando"), let next, let goal = next.pitches.last, abs(goal.step - main.step) > 1 {
            let steps = Array(stride(from: main.step, to: goal.step, by: (goal.step - main.step).signum())), hold = length / 3, own = (length - hold) / Double(steps.count)
            return rest + steps.enumerated().map { (Pitch(step: $0.element, alter: $0.offset == 0 ? main.alter : 0), $0.offset == 0 ? from : from + hold + Double($0.offset) * own, from + hold + Double($0.offset + 1) * own) }
        }
        return nil
    }

    /// How hard a note is struck by the signs, or nothing where the sheet has none for it.
    private var loudness: (_ staff: Int, _ tick: Int, _ event: Event, _ bar: Bar, _ here: Int) -> Int? {
        var signs: [Piece.Sign] = [], open: [Int: (sign: Sign, at: Int)] = [:], begun = 0
        for bar in bars.indices {
            for sign in bars[bar].signs ?? [] {
                if let level = Piece.Sign.level(sign.name) { signs.append(.init(kind: .level(level), staff: sign.staff, start: begun + sign.tick, end: begun + sign.tick)) }
                if sign.name == "stop", let own = open.removeValue(forKey: sign.number) { signs.append(.init(kind: own.sign.name == "crescendo" ? .louder : .softer, staff: own.sign.staff, start: own.at, end: begun + sign.tick)) }
                if sign.isHairpin, sign.name != "stop" { open[sign.number] = (sign, begun + sign.tick) }
            }
            begun += ticks(of: bar)
        }
        let asked = signs.isEmpty ? nil : Expression.asked(signs.sorted { $0.start < $1.start }, ticks: begun)
        return { staff, tick, event, bar, here in
            let more = event.marks.contains("strong-accent") ? 24.0 : event.marks.contains("accent") || bar.signs?.contains { $0.tick == here && Sign.accents.contains($0.name) } == true ? 16 : 0
            guard let own = asked?(staff, tick) ?? (more > 0 ? 64 : nil) else { return nil }
            return min(120, Int((own + more).rounded()))
        }
    }
}
