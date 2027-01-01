import Foundation

/// Changes to a sheet, note by note: what the editor's buttons and the piano's keys do.
extension Sheet {
    typealias Spot = Engraving.Spot

    func event(_ spot: Spot) -> Event? {
        guard bars.indices.contains(spot.bar), bars[spot.bar].voices.indices.contains(spot.voice) else { return nil }
        let events = bars[spot.bar].voices[spot.voice].events
        return events.indices.contains(spot.event) ? events[spot.event] : nil
    }

    mutating func change(_ spot: Spot, _ how: (inout Event) -> Void) {
        guard event(spot) != nil else { return }
        how(&bars[spot.bar].voices[spot.voice].events[spot.event])
        bars[spot.bar].isRepaired = false
    }

    /// The chosen note, or all of the chord.
    mutating func changePitches(_ spot: Spot, _ how: (inout Pitch) -> Void) {
        change(spot) { event in
            for index in event.pitches.indices where spot.pitch == nil || spot.pitch == index { how(&event.pitches[index]) }
            event.pitches = Self.sorted(event.pitches)
        }
    }

    /// The lowest first, and none twice.
    private static func sorted(_ pitches: [Pitch]) -> [Pitch] {
        pitches.reduce(into: [Pitch]()) { all, pitch in if !all.contains(where: { $0.key == pitch.key }) { all.append(pitch) } }.sorted { $0.key < $1.key }
    }

    /// Up or down the scale: a letter takes the sign that the signature gives it.
    mutating func move(_ spot: Spot, steps: Int) {
        guard event(spot) != nil else { return }
        let key = key(at: spot.bar)
        changePitches(spot) { pitch in
            // From the lowest key of a piano to the highest.
            let step = min(max(5, pitch.step + steps), 56)
            (pitch.step, pitch.alter, pitch.isTied) = (step, steps % 7 == 0 ? pitch.alter : key.sign(ofStep: step), false)
        }
    }

    /// The keys in place of the chosen notes; a rest becomes a note.
    mutating func set(_ spot: Spot, keys: [Int], length: Length? = nil) {
        guard event(spot) != nil else { return }
        let sharps = sharps(at: spot.bar), isMinor = isMinor
        change(spot) { event in
            let old = event.pitches, isAcross = old.first?.isAcross ?? false
            // One key for one note of a chord: the others stay.
            if let own = spot.pitch, old.count > 1, old.indices.contains(own), keys.count == 1 {
                var new = Pitch(key: keys[0], sharps: sharps, isMinor: isMinor)
                (new.isAcross, new.finger) = (old[own].isAcross, old[own].finger)
                event.pitches[own] = new
                return event.gap = nil
            }
            event.pitches = keys.sorted().map { var new = Pitch(key: $0, sharps: sharps, isMinor: isMinor); new.isAcross = isAcross; return new }
            if old.count == event.pitches.count { for index in old.indices { event.pitches[index].finger = old[index].finger } }
            event.gap = nil
            if event.length.type == 0 { event.length = length ?? Length() }
        }
    }

    /// The event, or one note of a chord. A voice that has none left rests.
    mutating func delete(_ spot: Spot) {
        guard let event = event(spot) else { return }
        if let pitch = spot.pitch, event.pitches.count > 1 {
            change(spot) { $0.pitches.remove(at: pitch) }
        } else {
            bars[spot.bar].voices[spot.voice].events.remove(at: spot.event)
            if bars[spot.bar].voices[spot.voice].events.isEmpty { bars[spot.bar].voices[spot.voice].events = [Event(length: Length(type: 0))] }
            bars[spot.bar].isRepaired = false
        }
    }

    /// One more of the same length after it.
    mutating func insert(after spot: Spot) -> Spot {
        guard let event = event(spot) else { return spot }
        var new = Event(pitches: event.pitches, length: event.length.type == 0 ? Length() : event.length)
        for index in new.pitches.indices { new.pitches[index].isTied = false }
        var before = [event]
        // A rest for the whole bar that something follows has a length.
        if event.length.type == 0, event.gap == nil {
            before = Self.lengths(ticks(of: spot.bar)).map { Event(length: $0) }
            before[0].marks = event.marks
        }
        bars[spot.bar].voices[spot.voice].events.replaceSubrange(spot.event...spot.event, with: before + [new])
        bars[spot.bar].isRepaired = false
        return Spot(bar: spot.bar, voice: spot.voice, event: spot.event + before.count, pitch: nil)
    }

    /// The places in the picture so much further down.
    func moved(down: CGFloat) -> Sheet {
        var own = self
        for bar in own.bars.indices { for voice in own.bars[bar].voices.indices { for event in own.bars[bar].voices[voice].events.indices { own.bars[bar].voices[voice].events[event].spot?.y += down } } }
        return own
    }

    /// The bars of the next page after its own.
    mutating func append(_ other: Sheet) {
        let before = slurs, count = bars.count, after = other.slurs
        bars += other.bars
        if !before.isEmpty || !after.isEmpty { set(slurs: before + after.map { Slur(from: $0.from.moved(count), to: $0.to.moved(count)) }) }
    }

    mutating func insertBar(after bar: Int) { bars.insert(Bar(), at: min(bar + 1, bars.count)) }

    /// What holds from it on stays.
    mutating func deleteBar(_ bar: Int) {
        guard bars.count > 1, bars.indices.contains(bar) else { return }
        let old = self
        bars.remove(at: bar)
        guard bar < bars.count else { return }
        if bars[bar].sharps == nil, old.bars[bar].sharps != nil { bars[bar].sharps = old.sharps(at: bar) }
        if bars[bar].time == nil, old.bars[bar].time != nil { bars[bar].time = old.time(at: bar) }
        if bars[bar].swing == nil { bars[bar].swing = old.bars[bar].swing }
        // A movement begins with the bar that is its first one now, and keeps its name.
        if old.bars[bar].isFirst == true { bars[bar].isFirst = true }
        func name(_ bar: Bar) -> [Sign] { (bar.signs ?? []).filter { $0.name == "movement" && $0.tick == 0 } }
        if name(bars[bar]).isEmpty, !name(old.bars[bar]).isEmpty { bars[bar].signs = name(old.bars[bar]) + (bars[bar].signs ?? []) }
        for staff in 0...1 where !bars[bar].clefs.contains(where: { $0.staff == staff && $0.tick == 0 }) {
            var last = old.bars[bar].clefs.last { $0.staff == staff } ?? old.clef(staff, at: bar)
            last.tick = 0
            if last != clef(staff, at: bar) { bars[bar].clefs.insert(last, at: 0) }
        }
    }

    // MARK: Writing on

    /// Lengths that make up so many ticks: first the rest of a beat that was divided by three, then the longest ones.
    static func lengths(_ ticks: Int) -> [Length] {
        var out: [Length] = [], left = ticks
        if left % 30 != 0 {
            var part = left % 480
            for (type, size) in [(4, 320), (8, 160), (16, 80), (32, 40)] {
                while part >= size {
                    out.append(Length(type: type, actual: 3, normal: 2))
                    (part, left) = (part - size, left - size)
                }
            }
        }
        while left >= 30 {
            let next = Length.filling(left)
            out.append(next)
            left -= Int(next.plain)
        }
        return out
    }

    /// The same from a place in its bar on, `into` ticks after its beginning, so that the beats are seen: each of them in rests, triplets and compound metres, and the middle of a bar of four.
    static func lengths(_ ticks: Int, from into: Int, in time: Time, isRest: Bool) -> [Length] {
        let whole = time.ticks, beat = time.beat, middle = whole == 4 * beat ? 2 * beat : 0
        if isRest, into == 0, ticks == whole { return [Length(type: 0)] }
        var out: [Length] = [], into = into, left = ticks
        while left > 0 {
            let isOff = into % beat != 0, isParted = isRest || into % 30 != 0 || left % 30 != 0, next = beat - into % beat
            var part = left
            if left > next {
                if isOff, isParted || beat == 720 { part = next } else if isOff || isRest, into < middle, into + left > middle { part = middle - into } else if !isOff, isParted { part = left / beat * beat }
            }
            out += lengths(part)
            (into, left) = (into + part, left - part)
        }
        return out
    }

    /// The last note before a place in its voice, or in that staff's first voice of the bar before.
    func written(before spot: Spot) -> Spot? {
        guard event(spot) != nil else { return nil }
        if let last = bars[spot.bar].voices[spot.voice].events[..<spot.event].lastIndex(where: { !$0.pitches.isEmpty }) { return Spot(bar: spot.bar, voice: spot.voice, event: last, pitch: nil) }
        guard spot.bar > 0, let voice = bars[spot.bar - 1].voices.firstIndex(where: { $0.staff == bars[spot.bar].voices[spot.voice].staff }),
              let last = bars[spot.bar - 1].voices[voice].events.lastIndex(where: { !$0.pitches.isEmpty }) else { return nil }
        return Spot(bar: spot.bar - 1, voice: voice, event: last, pitch: nil)
    }

    /// The next event of a voice, over the bar line in that staff's first voice.
    func event(after spot: Spot) -> Spot? {
        guard event(spot) != nil else { return nil }
        if spot.event + 1 < bars[spot.bar].voices[spot.voice].events.count { return Spot(bar: spot.bar, voice: spot.voice, event: spot.event + 1, pitch: nil) }
        guard spot.bar + 1 < bars.count, let voice = bars[spot.bar + 1].voices.firstIndex(where: { $0.staff == bars[spot.bar].voices[spot.voice].staff && !$0.events.isEmpty }) else { return nil }
        return Spot(bar: spot.bar + 1, voice: voice, event: 0, pitch: nil)
    }

    /// Writes a chord, or a rest, over what stands there, tied on into the next bar where it is longer than this one, and
    /// names the place after it. A new bar follows the last one.
    mutating func write(_ pitches: [Pitch], _ length: Length, at spot: Spot) -> Spot {
        guard event(spot) != nil else { return spot }
        var spot = spot, left = Int(length.ticks.rounded())
        let all = left
        while left > 2 {
            let whole = ticks(of: spot.bar), start = Self.starts(bars[spot.bar].voices[spot.voice].events, bar: whole)[spot.event]
            // What stands behind a full bar is there because the user put it there: it makes the bar longer.
            let own = start < whole ? min(left, max(30, whole - start)) : left
            let parts = own == all ? [length] : Self.lengths(own)
            for (index, part) in parts.enumerated() {
                spot = put(pitches.map { var new = $0; new.isTied = new.isTied || index + 1 < parts.count || own < left; return new }, part, at: spot)
            }
            left -= own
        }
        return spot
    }

    /// The rests that fill a bar up to there. An upbeat ends with its metre.
    func rests(_ ticks: Int, upTo end: Int, in bar: Int) -> [Event] {
        let time = time(at: bar), before = bar == 0 ? max(0, time.ticks - self.ticks(of: bar)) : 0
        return Self.lengths(ticks, from: before + end - ticks, in: time, isRest: true).map { Event(length: $0) }
    }

    /// The same for one event that ends in this bar.
    private mutating func put(_ pitches: [Pitch], _ length: Length, at spot: Spot) -> Spot {
        let whole = ticks(of: spot.bar), voice = bars[spot.bar].voices[spot.voice], starts = Self.starts(voice.events, bar: whole)
        let end = starts[spot.event] + Int(length.ticks.rounded())
        var new = voice.events[..<spot.event] + [Event(pitches: pitches, length: length)]
        let after = voice.events.indices.first { $0 >= spot.event && starts[$0] >= end - 1 && !voice.events[$0].isGrace }
        let left = (after.map { starts[$0] } ?? whole) - end
        if left > 2 { new += rests(left, upTo: end + left, in: spot.bar) }
        if let after { new += voice.events[after...] }
        bars[spot.bar].voices[spot.voice].events = Array(new)
        bars[spot.bar].isRepaired = false
        if spot.event + 1 < new.count { return Spot(bar: spot.bar, voice: spot.voice, event: spot.event + 1, pitch: nil) }
        if spot.bar + 1 == bars.count { insertBar(after: spot.bar) }
        return Spot(bar: spot.bar + 1, voice: bars[spot.bar + 1].voices.firstIndex { $0.staff == voice.staff } ?? 0, event: 0, pitch: nil)
    }

    // MARK: Played in time

    /// Notes of each staff, in ticks from the beginning, as bars with their rests and ties. `upbeat`: the ticks of a first bar that is not whole.
    init(_ staves: [[(pitches: [Pitch], start: Int, end: Int)]], time: Time, upbeat: Int = 0, key: MusicKey, tempo: Int) {
        let whole = time.ticks, end = staves.joined().map(\.end).max() ?? 0, first = upbeat > 0 ? 1 : 0, count = max(1, first + max(0, end - upbeat + whole - 1) / whole)
        (self.tempo, isMinor) = (tempo, key.isMinor)
        bars = (0..<count).map { _ in Bar() }
        (bars[0].time, bars[0].sharps, bars[0].ticks) = (time, key.sharps, upbeat > 0 ? upbeat : nil)
        for (staff, notes) in staves.enumerated() where !notes.isEmpty {
            for bar in bars.indices { bars[bar].voices[staff].events = [] }
            func put(_ pitches: [Pitch], _ from: Int, _ to: Int) {
                var at = from
                while at < to {
                    let bar = at < upbeat ? 0 : first + (at - upbeat) / whole, into = at < upbeat ? whole - upbeat + at : (at - upbeat) % whole
                    let stop = min(to, at + whole - into), lengths = Self.lengths(stop - at, from: into, in: time, isRest: pitches.isEmpty)
                    for (index, length) in lengths.enumerated() {
                        let isLast = stop == to && index + 1 == lengths.count
                        bars[bar].voices[staff].events.append(Event(pitches: pitches.map { var own = $0; own.isTied = !isLast; return own }, length: length))
                    }
                    at = stop
                }
            }
            var now = 0
            for note in notes {
                put([], now, note.start)
                put(note.pitches, note.start, note.end)
                now = note.end
            }
            put([], now, upbeat + (count - first) * whole)
        }
    }

    struct Played { var key: Int, on: Double, off: Double }

    /// Writes down what was played to the metronome, from a bar on: times in ticks from its beginning. Each beat is divided by two, three,
    /// four or six, by whichever the notes fit best; a hand takes what lies together.
    mutating func write(played: [Played], from bar: Int) {
        guard let last = played.map(\.on).max() else { return }
        let whole = ticks(of: bar), count = max(1, Int(((last + 60) / Double(whole)).rounded(.up)))
        // The grid of each beat.
        func grid(_ beat: Int) -> Double {
            let own = played.map { $0.on - Double(beat * 480) }.filter { $0 >= -60 && $0 < 420 }
            let grids: [(step: Double, cost: Double)] = [(480, 0), (240, 6), (160, 12), (120, 14), (80, 26)]
            return grids.min { a, b in
                func off(_ grid: (step: Double, cost: Double)) -> Double { own.isEmpty ? grid.cost : own.map { abs($0 - ($0 / grid.step).rounded() * grid.step) }.reduce(0, +) / Double(own.count) + grid.cost }
                return off(a) < off(b)
            }!.step
        }
        func place(_ time: Double) -> Int {
            let beat = Int(((time + 60) / 480).rounded(.down)), step = grid(beat)
            return max(0, beat * 480 + Int(((time - Double(beat * 480)) / step).rounded() * step))
        }
        var notes = played.map { (key: $0.key, on: place($0.on), off: $0.off, staff: 0) }.sorted { ($0.on, $0.key) < ($1.on, $1.key) }
        for index in notes.indices {
            let near = notes.filter { abs($0.on - notes[index].on) <= 480 }.map(\.key).sorted()
            // Wider than one hand: the largest gap divides them.
            if let low = near.first, let high = near.last, high - low > 14 {
                let gap = zip(near, near.dropFirst()).max { $0.1 - $0.0 < $1.1 - $1.0 }!
                notes[index].staff = notes[index].key >= gap.1 ? 0 : 1
            } else { notes[index].staff = Double(near.reduce(0, +)) / Double(near.count) >= 59.5 ? 0 : 1 }
        }
        while bars.count < bar + count { insertBar(after: bars.count - 1) }
        for index in bar..<bar + count { bars[index].voices = Bar().voices }
        let sharps = sharps(at: bar), time = time(at: bar)
        for staff in 0...1 {
            let moments = Dictionary(grouping: notes.filter { $0.staff == staff }, by: \.on).sorted { $0.key < $1.key }
            var spot = Spot(bar: bar, voice: staff, event: 0, pitch: nil), now = 0
            func go(_ ticks: Int, _ pitches: [Pitch]) {
                var left = ticks
                while left > 2 {
                    let room = whole - now % whole, part = min(room, left)
                    let lengths = Self.lengths(part, from: now % whole, in: time, isRest: pitches.isEmpty)
                    for (index, length) in lengths.enumerated() {
                        let isLast = index + 1 == lengths.count && part == left
                        // A bar of silence has its rest already.
                        if length.type == 0 { spot = Spot(bar: spot.bar + 1, voice: staff, event: 0, pitch: nil); continue }
                        spot = write(pitches.map { var new = $0; new.isTied = !isLast; return new }, length, at: spot)
                    }
                    (now, left) = (now + part, left - part)
                }
            }
            for (index, moment) in moments.enumerated() {
                if moment.key > now { go(moment.key - now, []) }
                let next = index + 1 < moments.count ? moments[index + 1].key : count * whole
                // A short silence before the next note is touch, not a rest.
                let held = moment.value.map(\.off).max()! - Double(moment.key), room = next - moment.key
                var length = room
                if held < Double(room) - 200 {
                    let size = [80, 120, 160, 240, 480, 720, 960, 1440, 1920].first { Double($0) >= held * 0.9 } ?? room
                    length = min(room, moment.key % 480 % 120 != 0 ? max(160, size) : size)
                }
                go(length, moment.value.map { Pitch(key: $0.key, sharps: sharps, isMinor: isMinor) }.sorted { $0.key < $1.key })
            }
        }
        // Writing on adds a bar after the last one.
        while bars.count > bar + count, bars.last == Bar() { bars.removeLast() }
    }
}

extension Sheet {
    /// From a bar on, until the next one that is written.
    mutating func setClef(_ clef: Clef, at bar: Int) {
        bars[bar].clefs.removeAll { $0.staff == clef.staff && $0.tick == 0 }
        if self.clef(clef.staff, at: bar) != clef { bars[bar].clefs.insert(clef, at: 0) }
    }
    mutating func setTime(_ time: Time, at bar: Int) {
        guard time != self.time(at: bar) else { return }
        bars[bar].time = time
        bars[bar].ticks = nil
    }
    /// Notes stay where they are; the signs before them change.
    mutating func setSharps(_ sharps: Int, at bar: Int) { if sharps != self.sharps(at: bar) || bar == 0 { bars[bar].sharps = sharps } }
}

extension MusicKey {
    /// The sign that this signature gives a letter: C0 is step 0.
    func sign(ofStep step: Int) -> Int {
        let place = [1, 3, 5, 0, 2, 4, 6][step % 7]      // F C G D A E B
        return sharps > 0 ? (place < sharps ? 1 : 0) : (6 - place < -sharps ? -1 : 0)
    }
}
