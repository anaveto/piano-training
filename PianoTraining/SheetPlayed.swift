import Foundation

// A sheet as the app plays it: with its ornaments, repeats, tempo and pedal.

extension Sheet {
    /// How the signs are carried out that leave it open.
    struct Manner {
        /// The notes as they are written, each bar once: no ornament, repeat, change of tempo or pedal. Otherwise: notes of a trill or a tremolo a second, the seconds of one note of a mordent, a turn, a rolled chord and a short grace note, and how much longer a fermata is.
        var isPlain = false, trill = 12.0, quick = 0.07, rolled = 0.045, grace = 0.08, fermata = 1.8, caesura = 0.4
        static let plain = Manner(isPlain: true, rolled: 0, grace: 0.03)
    }

    /// Whether a jump leads to a place in its movement. "Bourrée I da capo" at the end of Bourrée II means another piece, and "play repeats after D.C." is a remark: what stands before the jump has to be the name of something here, unless there is a Fine to go to.
    private func isHere(_ jump: String, in movement: Range<Int>) -> Bool {
        let name = Sign.named(in: jump), words = Sign.words(jump)
        if name.isEmpty { return true }
        if words.contains("fine") || words.contains("fin"), bars[movement].contains(where: { $0.signs?.contains { $0.text.map { $0 != jump && Sign.isFine($0) } ?? false } == true }) { return true }
        return names(name, in: movement, besides: jump)
    }

    /// By what the music comes to a bar that is not the next one on the page: a repeat, the ending of this time, D.C., D.S., or over to the coda.
    enum Jump { case again, ending, capo, segno, coda }

    /// The bars as they come, each movement by itself.
    var order: [Int] { order(bars.indices) }
    func order(_ chosen: Range<Int>) -> [Int] { played(chosen).map(\.bar) }
    /// `chosen`: these alone. Nothing leads out of them: a section that begins before them is played through.
    func played(_ chosen: Range<Int>) -> [(bar: Int, by: Jump?)] { movements.flatMap { played($0.clamped(to: chosen), of: $0) } }

    /// Repeats twice, or as often as they say; first and second endings; D.C. and D.S. once, without the repeats, up to Fine or over to the coda.
    private func played(_ range: Range<Int>, of movement: Range<Int>) -> [(bar: Int, by: Jump?)] {
        func has(_ bar: Int, _ name: String, _ test: (String) -> Bool = { _ in true }) -> Bool { bars[bar].signs?.contains { $0.name == name && test(($0.text ?? "").lowercased().replacingOccurrences(of: " ", with: "")) } == true }
        func passes(_ bar: Int) -> [Int] { Self.passes(bars[bar].ending ?? "") }
        func leads(_ bar: Int) -> Bool { bars[bar].signs?.contains { $0.name == "jump" && isHere($0.text ?? "", in: movement) } ?? false }
        var out: [(bar: Int, by: Jump?)] = [], bar = range.lowerBound, by: Jump?
        // Begun in the middle of a section, whose beginning is not among them.
        if let section = sections(movement).first(where: { $0.lowerBound < bar && $0.contains(bar) }) {
            out = section.clamped(to: range).map { ($0, nil) }
            bar = section.upperBound
        }
        // Without a Fine on the page the first part ends where its trio begins.
        let trio = bars[movement].contains { $0.signs?.contains { $0.name == "jump" && Sign.isFine($0.text ?? "") } == true } ? nil
            : movement.dropFirst().first { bars[$0].signs?.contains { ["words", "tempo", "movement"].contains($0.name) && Sign.isTrio($0.text ?? "") } == true }
        var start = bar, time = 1, isBack = false, takesCoda = false
        while bar < range.upperBound, out.count < 20 * range.count {
            if isBack, let trio, bar >= trio { return out }
            if bars[bar].opens == true, start != bar { (start, time) = (bar, 1) }
            let own = passes(bar)
            // The other endings are left out; after a jump back it is the last one.
            if !own.isEmpty, isBack ? bars[bar].closes != nil && bar + 1 < movement.upperBound && !passes(bar + 1).isEmpty || (bars[(bar + 1)..<movement.upperBound].first { $0.ending != bars[bar].ending }?.ending != nil) : !own.contains(time) {
                (bar, by) = (bar + 1, by ?? .ending)
                continue
            }
            out.append((bar, by))
            by = nil
            if isBack {
                if bars[bar].signs?.contains(where: { $0.name == "jump" && Sign.isFine($0.text ?? "") }) == true { return out }
                if takesCoda, has(bar, "jump", { $0.contains("tocoda") }), let coda = range.last(where: { has($0, "coda") }), coda > bar { (bar, takesCoda, by) = (coda, false, .coda); continue }
            } else {
                if let times = bars[bar].closes, time < max(times, own.max() ?? 0) { (bar, time, by) = (start, time + 1, .again); continue }
                if bars[bar].closes != nil { (start, time) = (bar + 1, bar + 1 < movement.upperBound && !passes(bar + 1).isEmpty ? time : 1) } else if own.isEmpty, time > 1, bars[start...bar].contains(where: { $0.closes != nil }) { (start, time) = (bar, 1) }
                if range.lowerBound == movement.lowerBound, has(bar, "jump", { $0.contains("d.c") || $0.contains("dacapo") }), leads(bar) { (takesCoda, isBack, bar, by) = (true, true, movement.lowerBound, .capo); continue }
                if has(bar, "jump", { $0.contains("d.s") || $0.contains("dalsegno") }), leads(bar), let segno = range.first(where: { has($0, "segno") }), segno <= bar { (takesCoda, isBack, bar, by) = (true, true, segno, .segno); continue }
            }
            bar += 1
        }
        return out
    }

    /// The sections of a movement that are repeated, each with all its endings. The first one may begin without a sign.
    private func sections(_ movement: Range<Int>) -> [Range<Int>] {
        var out: [Range<Int>] = [], start = movement.lowerBound
        for bar in movement where bar >= start {
            if bars[bar].opens == true { start = bar }
            guard bars[bar].closes != nil else { continue }
            var end = bar + 1
            if bars[bar].ending != nil { while end < movement.upperBound, bars[end].ending != nil, bars[end].opens != true { end += 1 } }
            out.append(start..<end)
            start = end
        }
        return out
    }

    /// Whether the page is played in another order than bar after bar.
    var hasRepeats: Bool { hasRepeats(bars.indices) }
    func hasRepeats(_ chosen: Range<Int>) -> Bool { order(chosen) != Array(chosen) }

    /// A place where the music goes on at another bar than the next one on the page. `at`: which of the bars written out it is; `name`: what is said above it.
    struct Way: Equatable { let at: Int, name: String, isBack: Bool }

    /// Bars written out as they are played, one after the other, to be read and practised in one go; `bars`: which bar of the page each of them is.
    var writtenOut: (sheet: Sheet, bars: [Int], ways: [Way]) { writtenOut(bars.indices) }
    func writtenOut(_ chosen: Range<Int>) -> (sheet: Sheet, bars: [Int], ways: [Way]) {
        let played = played(chosen), order = played.map(\.bar)
        guard var out = order.first.map({ excerpt($0..<$0 + 1) }) else { return (self, [], []) }
        out.bars = []
        // What follows on the page stays together: slurs and ties go on in it, and only where the music jumps it begins anew with its clefs, key and metre.
        var from = 0
        for to in 1...order.count where to == order.count || order[to] != order[to - 1] + 1 {
            out.bars += excerpt(order[from]..<order[to - 1] + 1).bars
            from = to
        }
        // The signs for a repeat stand where it is still to come: the second time the music goes on there.
        var isBack = false
        for place in order.indices {
            if played[place].by == .capo || played[place].by == .segno { isBack = true }
            if isBack || played[place].by == .again { out.bars[place].opens = nil }
            // The name of a part stands there once: again it would begin another one.
            if order[..<place].contains(order[place]) { out.bars[place].isFirst = nil; out.bars[place].signs?.removeAll { $0.name == "movement" && $0.tick == 0 } }
            if place + 1 == order.count || played[place + 1].by != .again { out.bars[place].closes = nil }
        }
        let ways = order.indices.compactMap { place -> Way? in
            guard let by = played[place].by else { return nil }
            let number = number(order[place]), bar = number == 0 ? "the upbeat" : "bar \(number)"
            return switch by {
            case .again: Way(at: place, name: "Repeat from \(bar)", isBack: true)
            case .capo: Way(at: place, name: "Da capo: back to \(bar)", isBack: true)
            case .segno: Way(at: place, name: "Dal segno: back to \(bar)", isBack: true)
            case .ending: Way(at: place, name: "\(bars[order[place]].ending.map { "Ending \($0.trimmingCharacters(in: CharacterSet(charactersIn: " .")))" } ?? "On"): \(bar)", isBack: false)
            case .coda: Way(at: place, name: "Coda: \(bar)", isBack: false)
            }
        }
        return (out, order, ways)
    }

    /// Whether the page gives a number for the tempo of a bar. Without one it is the app's own.
    func givesTempo(at bar: Int) -> Bool { tempo != Sheet().tempo || bars[...bar].contains { $0.signs?.contains { $0.speed != nil } == true } }

    /// Quarter notes a minute at the beginning of a bar.
    func speed(at bar: Int) -> Double {
        var now = Double(tempo)
        for (number, own) in bars[...bar].enumerated() { for sign in own.signs ?? [] where number < bar || sign.tick == 0 { if let speed = sign.speed { now = speed } } }
        return now
    }

    /// Where these bars of the page, played one after the other, go at another tempo than the first of them: as parts of it.
    func bends(_ bars: [Int]) -> [Bend] {
        let tempo = bars.first.map(speed) ?? Double(tempo)
        var speeds: [Double] = [], now = Double(tempo)
        for bar in self.bars.indices { speeds.append(now); for sign in self.bars[bar].signs ?? [] { if let own = sign.speed { now = own } } }
        var out: [Bend] = [], at = 0
        for bar in bars {
            let whole = length(of: bar), changes = (self.bars[bar].signs ?? []).compactMap { sign in sign.speed.map { (tick: min(whole, sign.tick), speed: $0) } }.sorted { $0.tick < $1.tick }
            var from = 0, speed = speeds[bar]
            for next in changes + [(whole, 0)] {
                let part = min(4, max(0.25, speed / max(1, tempo)))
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
    func clock(tempo: Int, order: [Int]? = nil, _ manner: Manner = Manner()) -> Clock { pass(tempo: tempo, order, manner).clock }

    /// Each bar as it comes, with the seconds at each of its ticks.
    private func pass(tempo: Int, _ order: [Int]?, _ manner: Manner) -> (clock: Clock, bars: [(bar: Int, first: Int, count: Int)]) {
        var clock = Clock(swung: manner.isPlain || !bars.contains { $0.swing ?? 0 > 0 } ? nil : swung(tempo: tempo)), rows: [(bar: Int, first: Int, count: Int)] = []
        let begins = begins, share = Double(tempo) / Double(max(1, self.tempo))
        // What the page says on the way to each bar holds there also after a jump.
        var speeds: [Double] = [], now = Double(self.tempo)
        for bar in bars.indices { speeds.append(now); for sign in manner.isPlain ? [] : bars[bar].signs ?? [] { if let own = sign.speed { now = own } } }
        for bar in manner.isPlain ? Array(bars.indices) : order ?? self.order {
            let whole = length(of: bar), first = clock.spans.count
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
    /// `order`: the bars as they come, if not as the whole of it is played.
    func sounding(tempo: Int, staff: Int? = nil, order: [Int]? = nil, _ manner: Manner = Manner()) -> [Sounding] {
        let (clock, rows) = pass(tempo: tempo, order, manner), begins = begins
        var out: [Sounding] = [], open: [Int: Int] = [:], pedals: [(time: Double, isDown: Bool)] = []
        let velocity = loudness, portati = portati
        for (row, own) in rows.enumerated() {
            let bar = own.bar, whole = length(of: bar), spans = clock.spans[own.first..<own.first + own.count]
            func time(_ tick: Double) -> Double {
                let written = Double(begins[bar]) + tick, at = clock.swung?.sounds(written) ?? written
                guard let span = spans.last(where: { Double($0.tick) <= at }) ?? spans.first else { return 0 }
                return span.time + (at - Double(span.tick)) * span.second
            }
            // A tie goes on only into the bar that follows on the page.
            if row > 0, rows[row - 1].bar + 1 != bar { open = [:] }
            var all: [(on: Double, off: Double, pitch: Pitch, velocity: Int?, isTied: Bool)] = []
            for (number, voice) in bars[bar].voices.enumerated() {
                let starts = Self.starts(voice.events, bar: whole)
                for (index, event) in voice.events.enumerated() where event.gap == nil {
                    let pitches = event.pitches.filter { staff == nil || ($0.isAcross ? 1 - voice.staff : voice.staff) == staff }
                    guard !pitches.isEmpty else { continue }
                    let force = velocity(voice.staff, begins[bar] + starts[index], event, bars[bar], starts[index])
                    if event.isGrace {
                        // Short ones come before the beat, one after the other; a long one, always by itself, takes its share of the note after it.
                        let after = voice.events[index...].prefix { $0.isGrace }.count, main = index + after
                        if event.marks.contains("long"), after == 1, index == 0 || !voice.events[index - 1].isGrace, main < voice.events.count {
                            let on = time(Double(starts[main])), share = (time(Double(starts[main + 1])) - on) * Self.leaning(voice.events[main].length.dots)
                            all += pitches.map { (on, on + share, $0, force, false) }
                        } else {
                            let on = time(Double(starts[index])) - Double(after) * manner.grace
                            all += pitches.map { (max(0, on), max(0, on) + manner.grace, $0, force, false) }
                        }
                        continue
                    }
                    var on = time(Double(starts[index]))
                    let end = time(Double(min(whole, starts[index + 1]))), length = end - on
                    let small = voice.events[..<index].reversed().prefix { $0.isGrace }
                    if small.count == 1, small.first!.marks.contains("long") { on += length * Self.leaning(event.length.dots) }
                    let isPortato = event.marks.contains("detached-legato") || event.marks.isSuperset(of: ["staccato", "tenuto"]) || portati.contains(Place(bar: bar, voice: number, event: index))
                    let isShort = !isPortato && !event.marks.isDisjoint(with: ["staccato", "staccatissimo", "spiccato"])
                    // "Staccatissimo means hold the note for one quarter of its time value", staccato "only half its written length", portato "three-quarters of their written duration" (Dolmetsch, "musictheory21").
                    let share = isPortato ? 0.75 : !isShort ? event.marks.contains("breath-mark") ? 0.75 : 1 : event.marks.contains("staccatissimo") || event.marks.contains("spiccato") ? 0.25 : 0.5, off = on + (end - on) * share
                    if !manner.isPlain, let notes = played(event, pitches, from: on, to: off, bar: bar, tick: starts[index], next: index + 1 < voice.events.count ? voice.events[index + 1] : nil, manner) {
                        all += notes.map { ($0.on, $0.off, $0.pitch, force, false) }
                        continue
                    }
                    // The second of a tremolo's two chords is in the first one's time already.
                    if !manner.isPlain, index > 0, Self.areTurned(voice.events[index - 1], event) { continue }
                    let order = event.marks.contains("arpeggiate-down") ? pitches.reversed() : pitches, isRolled = event.marks.contains("arpeggiate") || event.marks.contains("arpeggiate-down")
                    let step = isRolled ? min(manner.rolled, length / 2 / Double(max(1, order.count))) : 0
                    all += order.enumerated().map { place, pitch in (on + Double(place) * step, pitch.isTied && !isShort ? end : off, pitch, force, pitch.isTied && !isShort) }
                }
            }
            for note in all.sorted(by: { $0.on < $1.on }) {
                if let before = open.removeValue(forKey: note.pitch.key), abs(out[before].off - note.on) < 0.01 { out[before] = Sounding(key: note.pitch.key, on: out[before].on, off: note.off, velocity: out[before].velocity) } else { out.append(Sounding(key: note.pitch.key, on: note.on, off: note.off, velocity: note.velocity)) }
                if note.isTied { open[note.pitch.key] = out.lastIndex { $0.key == note.pitch.key } }
            }
            for sign in bars[bar].signs ?? [] where sign.isPedal && !manner.isPlain {
                if sign.name != "pedal start" { pedals.append((time(Double(sign.tick)), false)) }
                if !sign.lifts { pedals.append((time(Double(sign.tick)), true)) }
            }
        }
        guard !pedals.isEmpty else { return out }
        // A key that is let go while the pedal is down sounds on until it comes up.
        return out.map { note in
            guard let last = pedals.last(where: { $0.time < note.off - 0.001 }), last.isDown else { return note }
            return Sounding(key: note.key, on: note.on, off: max(note.off, pedals.first { !$0.isDown && $0.time >= note.off - 0.001 }?.time ?? clock.end), velocity: note.velocity)
        }
    }

    /// The part of its note that a long grace note takes: "for an undotted principal note, the appoggiatura, as performed, takes half its value", of a dotted one "two thirds its value" (Dolmetsch, "musictheory23").
    static func leaning(_ dots: Int) -> Double { dots > 0 ? 2 / 3 : 0.5 }

    /// The notes with a dot under a slur; its last one is such a note only where the first one is.
    private var portati: Set<Place> {
        slurs.reduce(into: []) { out, slur in
            func isDotted(_ place: Place) -> Bool { bars[place.bar].voices[place.voice].events[place.event].marks.contains("staccato") }
            let own = lane(slur.from.bar, slur.from.voice)
            for bar in slur.from.bar...max(slur.from.bar, slur.to.bar) { for voice in bars[bar].voices.indices where lane(bar, voice) == own { for event in bars[bar].voices[voice].events.indices {
                let place = Place(bar: bar, voice: voice, event: event)
                if isDotted(place), (slur.from.bar, slur.from.event) <= (bar, event), (bar, event) < (slur.to.bar, slur.to.event) || place == slur.to && isDotted(slur.from) { out.insert(place) }
            } } }
        }
    }

    /// The note above one with an ornament, or below it: with the sign at the ornament, else with the one that holds on its line in the bar, or else that of the key, as the page is read and judged (Engraver.ornament).
    func neighbour(of main: Pitch, _ up: Bool, _ event: Event, bar: Int, tick: Int) -> Pitch {
        let way = up ? 1 : -1, step = max(0, main.step + way), natural = Pitch(step: step, alter: 0).key - main.key
        if let own = event.marks.first(where: { $0.hasPrefix(up ? "above " : "below ") }).flatMap({ Music.marks[$0.components(separatedBy: " ")[1]] }) { return Pitch(step: step, alter: own) }
        let before = bars[bar].voices.flatMap { voice in zip(Self.starts(voice.events, bar: ticks(of: bar)), voice.events).filter { $0.0 <= tick }.flatMap { start, own in own.pitches.filter { $0.step == step }.map { (start: start, alter: $0.alter) } } }
        return Pitch(step: step, alter: Piece.Ornament.steps([before.max { $0.start < $1.start }?.alter, key(at: bar).sign(ofStep: step)].compactMap { $0 }, natural: natural, way: way)[0] - natural)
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
        if !event.marks.isDisjoint(with: ["trill-mark", "wavy-line", "wavy-line-end"]) { return rest + turns([[main], [near(true)]], max(3, Int(length * manner.trill) / 2 * 2 + 1)) }
        if event.marks.contains("mordent") { return quickly([main, near(false)]) }
        // Up to the note by two steps.
        if event.marks.contains("schleifer") { return quickly([Pitch(step: max(0, main.step - 2), alter: key(at: bar).sign(ofStep: max(0, main.step - 2))), near(false)]) }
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
            // One stroke is eighths, two are sixteenths; the flags or beams of the note come to them ("Tremolo", Wikipedia).
            let strokes = (Double(String(mark.last!)) ?? 3) + ([8: 1, 16: 2, 32: 3, 64: 4][event.length.type] ?? 0), count = max(2, Int((event.length.ticks / (480 / pow(2, strokes))).rounded()))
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
                signs += Piece.Sign.read(sign.name, staff: sign.staff, at: begun + sign.tick)
                if sign.name == "stop", let own = open.removeValue(forKey: sign.number) { signs.append(.init(kind: own.sign.name == "crescendo" ? .louder : .softer, staff: own.sign.staff, start: own.at, end: begun + sign.tick)) }
                if sign.isHairpin, sign.name != "stop" { open[sign.number] = (sign, begun + sign.tick) }
            }
            begun += length(of: bar)
        }
        let asked = signs.isEmpty ? nil : Expression.asked(signs.sorted { $0.start < $1.start }, ticks: begun)
        return { staff, tick, event, bar, here in
            let more = event.marks.contains("strong-accent") ? 24.0 : event.marks.contains("accent") || bar.signs?.contains { $0.tick == here && Piece.Sign.letters($0.name)?.isAccent == true } == true ? 16 : 0
            guard let own = asked?(staff, tick) ?? (more > 0 ? 64 : nil) else { return nil }
            return min(120, Int((own + more).rounded()))
        }
    }
}
