import Foundation

/// What was heard of a piece on the way to learning it. Where it stands is kept in PieceTurns.swift.
struct Way: Codable, Equatable {
    /// One reading of the whole piece, in the player's own tempo.
    struct Reading: Codable, Equatable { let day: Int, share: Double, slow: Int }
    /// The first one, and the best of the later ones.
    var readings: [Reading] = []
    /// The first bars of the sections where the user set them; none: as proposed.
    var begins: [Int]?
    /// The bars of which the whole piece was played with the metronome, and freely, after the first reading.
    var wholes: [Reading] = [], frees: [Reading] = []
    /// The tempo of each bar in quarter notes a minute, the last time that it was played freely.
    var curve: [Double?]?
    /// The bars from which the user wants to be able to begin (Takes.swift); none: as proposed.
    var starts: [Int]?
    /// What was too easy for the player before there were cycles: "read", "whole", or the bars of a section, "4-8".
    var known: [String]?
}

extension Work {
    /// The sections, from the first bar to the last: those that the user set, else so many bars each, in every movement by itself. An upbeat belongs to the first one, and one bar
    /// that is left at the end to the last.
    func sections(of count: Int) -> [Range<Int>] {
        let all = sheet.bars.count
        guard all > 0 else { return [] }
        if let begins = way?.begins.map({ Set($0).filter { $0 > 0 && $0 < all }.sorted() }) {
            let edges = [0] + begins + [all]
            return zip(edges, edges.dropFirst()).map { $0..<$1 }
        }
        return sheet.movements.flatMap { own in
            let hasUpbeat = own.count > 1 && sheet.ticks(of: own.lowerBound) < sheet.time(at: own.lowerBound).ticks
            var begins = [own.lowerBound] + stride(from: own.lowerBound + (hasUpbeat ? 1 : 0) + count, to: own.upperBound, by: count)
            if count > 1, begins.count > 1, own.upperBound - begins.last! == 1 { begins.removeLast() }
            return zip(begins, begins.dropFirst() + [own.upperBound]).map { $0..<$1 }
        }
    }

    /// Three right passes in a row, the last ones.
    func isFirm(_ bar: Int) -> Bool { let last = (plays[bar] ?? []).suffix(3); return last.count == 3 && last.allSatisfy { $0.share >= 0.95 && !$0.isSlow } }
}

// MARK: - A section that begins and ends within a bar

extension Sheet {
    /// By how many ticks a bar is divided: its beats, those of its signature where it has only one.
    private func beat(_ bar: Int) -> Int { let time = time(at: bar); return time.beat < ticks(of: bar) ? time.beat : 1920 / time.unit }

    /// The beat of a bar nearest to a place, of two the later one, at which no note of a group such as a triplet sounds on; nothing where there is none within the bar.
    private func beat(in bar: Int, near place: Double) -> Int? {
        let whole = ticks(of: bar), groups = bars[bar].voices.flatMap { voice in
            let starts = Self.starts(voice.events, bar: whole)
            return voice.events.indices.filter { voice.events[$0].length.isTuplet && !voice.events[$0].isGrace }.map { starts[$0]..<max(starts[$0], starts[$0 + 1]) }
        }
        return stride(from: beat(bar), to: whole, by: beat(bar)).filter { at in !groups.contains { $0.lowerBound < at && at < $0.upperBound } }
            .min { (abs(Double($0) - place), -$0) < (abs(Double($1) - place), -$1) }
    }

    /// The keys of an event that sound on from the one before it.
    private func held(_ bar: Int, _ voice: Int, _ event: Int) -> Set<Int> {
        let own = bars[bar].voices[voice]
        func tied(_ events: some BidirectionalCollection<Event>) -> [Int] { events.last { !$0.isGrace }.map { $0.pitches.filter(\.isTied).map(\.key) } ?? [] }
        let before = own.events[..<event].contains { !$0.isGrace } ? tied(own.events[..<event]) : bar == 0 ? [] : bars[bar - 1].voices.filter { $0.staff == own.staff }.flatMap { tied($0.events) }
        return Set(before).intersection(own.events[event].pitches.map(\.key))
    }

    /// Where notes begin in a bar, without those that only sound on.
    private func onsets(_ bar: Int) -> [Int] {
        bars[bar].voices.indices.flatMap { voice in
            let events = bars[bar].voices[voice].events, starts = Self.starts(events, bar: ticks(of: bar))
            return events.indices.filter { !events[$0].isGrace && events[$0].pitches.contains { [held = held(bar, voice, $0)] in !held.contains($0.key) } }.map { starts[$0] }
        }
    }

    /// Some beats more for a section, `share` per cent of a bar on either side where its movement has music: the tick of the bar before it from which on notes that begin belong to it,
    /// and the one of the bar after it up to which they do. A bar that cannot be divided is taken whole.
    func overlap(_ section: Range<Int>, _ share: Int) -> (from: Int?, to: Int?) {
        guard share > 0, let own = movements.first(where: { $0.contains(section.lowerBound) }) else { return (nil, nil) }
        func wish(_ bar: Int) -> Double { Double(time(at: bar).ticks * share) / 100 }
        var from: Int?, to: Int?
        if section.lowerBound > own.lowerBound {
            let bar = section.lowerBound - 1, place = Double(ticks(of: bar)) - wish(bar), least = place <= 0 ? 0 : beat(in: bar, near: place) ?? 0
            // Silence before the first note is left out, as far as whole beats of it go.
            if let first = onsets(bar).filter({ $0 >= least }).min() { from = max(least, Array(stride(from: least, through: first, by: beat(bar))).last { beat(in: bar, near: Double($0)) == $0 } ?? least) }
        }
        if section.upperBound < own.upperBound {
            let bar = section.upperBound, whole = ticks(of: bar), most = wish(bar) >= Double(whole) ? whole : beat(in: bar, near: wish(bar)) ?? whole
            if onsets(bar).contains(where: { $0 < most }) { to = most }
        }
        return (from, to)
    }

    /// Some bars, with the notes that begin from a tick of the bar before them on, and up to one of the bar after them. No note is cut: one that sounds longer keeps its length,
    /// and one that began before is not there.
    func excerpt(_ range: Range<Int>, from: Int?, to: Int?) -> Sheet {
        guard from != nil || to != nil else { return excerpt(range) }
        var out = excerpt(range.lowerBound - (from == nil ? 0 : 1)..<range.upperBound + (to == nil ? 0 : 1))
        let slurs = out.slurs
        out.set(slurs: [])
        /// Where each event of a bar that was cut stands now.
        var places: [Int: [[Int?]]] = [:]
        if let to { places[out.bars.count - 1] = out.cut(after: to) }
        if let from { places[0] = out.cut(before: from) }
        out.set(slurs: slurs.compactMap { out.mend($0, places) })
        return out
    }

    /// Rests from one tick to another: up to the next beat, then the beats, then what is left.
    private static func rests(_ from: Int, _ to: Int, _ beat: Int) -> [Event] {
        guard to > from else { return [] }
        let up = min(to, (from + beat - 1) / beat * beat), down = max(up, to / beat * beat)
        return [up - from, down - up, to - down].filter { $0 > 0 }.flatMap { part in
            let own = lengths(part)
            // What no rest can say is silence that is not written.
            return abs(own.reduce(0) { $0 + $1.ticks } - Double(part)) < 1 ? own.map { Event(length: $0) } : [Event(gap: part)]
        }
    }

    /// The first bar from a tick on. Gives back where its events stand now.
    private mutating func cut(before from: Int) -> [[Int?]] {
        let whole = ticks(of: 0), beat = beat(0)
        var places: [[Int?]] = []
        for voice in bars[0].voices.indices {
            let events = bars[0].voices[voice].events, starts = Self.starts(events, bar: whole), first = events.indices.first { starts[$0] >= from } ?? events.count
            var kept = Array(events[first...]), next = 0
            // What began before sounds no more.
            var held = Set(events[..<first].last { !$0.isGrace }?.pitches.filter(\.isTied).map(\.key) ?? [])
            while !held.isEmpty, next < kept.count {
                let on = kept[next].pitches.filter { held.contains($0.key) }
                kept[next].pitches.removeAll { held.contains($0.key) }
                if kept[next].pitches.isEmpty { kept[next].marks = [] }
                (held, next) = (Set(on.filter(\.isTied).map(\.key)), next + 1)
            }
            let isBare = kept.allSatisfy(\.pitches.isEmpty), rests = isBare ? [Event(length: Length(type: 0))] : Self.rests(from, starts[first], beat)
            places.append(events.indices.map { isBare || $0 < first || kept[$0 - first].pitches.isEmpty ? nil : $0 - first + rests.count })
            bars[0].voices[voice].events = rests + (isBare ? [] : kept)
        }
        func moved(_ tick: Int) -> Int { max(0, tick - from) }
        let clefs = bars[0].clefs
        bars[0].clefs = (0...1).flatMap { staff in
            let own = clefs.filter { $0.staff == staff }
            return own.filter { $0.tick <= from }.suffix(1).map { var clef = $0; clef.tick = 0; return clef } + own.filter { $0.tick > from }.map { var clef = $0; clef.tick = moved($0.tick); return clef }
        }
        bars[0].signs = bars[0].signs?.filter { $0.tick >= from }.map { var sign = $0; sign.tick = moved($0.tick); return sign }
        bars[0].octaves = bars[0].octaves?.filter { $0.to ?? whole > from }.map { var own = $0; (own.from, own.to) = (moved($0.from), $0.to.map(moved)); return own }
        (bars[0].opens, bars[0].ticks) = (nil, whole - from)
        return places
    }

    /// The last bar with the notes that begin before a tick, each as long as it is.
    private mutating func cut(after to: Int) -> [[Int?]] {
        let last = bars.count - 1, whole = ticks(of: last), beat = beat(last)
        var places: [[Int?]] = [], ends: [Int] = []
        for voice in bars[last].voices.indices {
            let events = bars[last].voices[voice].events, starts = Self.starts(events, bar: whole)
            var kept = Array(events.indices.prefix { starts[$0] < to }.map { events[$0] })
            // A note that is tied on goes on to its end.
            while kept.count < events.count, let tied = kept.last.map({ Set($0.pitches.filter(\.isTied).map(\.key)) }), !tied.isEmpty {
                var next = events[kept.count]
                next.pitches.removeAll { !tied.contains($0.key) }
                guard !next.pitches.isEmpty else { break }
                kept.append(next)
            }
            while let rest = kept.last, rest.pitches.isEmpty, rest.length.type > 0 { kept.removeLast() }
            places.append(events.indices.map { $0 < kept.count && !kept[$0].pitches.isEmpty ? $0 : nil })
            ends.append(kept.contains { !$0.pitches.isEmpty } ? Self.starts(kept, bar: whole).last! : 0)
            bars[last].voices[voice].events = kept
        }
        let end = min(whole, max(to, ((ends.max() ?? 0) + beat - 1) / beat * beat))
        for voice in bars[last].voices.indices {
            let isFirst = !bars[last].voices[..<voice].contains { $0.staff == bars[last].voices[voice].staff }
            if ends[voice] == 0 { bars[last].voices[voice].events = [Event(length: Length(type: 0))] } else if isFirst { bars[last].voices[voice].events += Self.rests(ends[voice], end, beat) }
        }
        bars[last].clefs.removeAll { $0.tick >= to && $0.tick > 0 }
        bars[last].signs = bars[last].signs?.filter { $0.tick < to }
        bars[last].octaves = bars[last].octaves?.filter { $0.from < to }.map { var own = $0; own.to = $0.to.map { min($0, end) }; return own }
        (bars[last].closes, bars[last].ending, bars[last].edge, bars[last].ticks) = (nil, nil, nil, end)
        return places
    }

    /// A slur after its bars were cut: from the first note that is left, or to the last one; nothing where it has no two notes any more.
    private func mend(_ slur: Slur, _ places: [Int: [[Int?]]]) -> Slur? {
        func now(_ place: Place) -> Place? { guard let own = places[place.bar] else { return place }; return own[place.voice][place.event].map { Place(bar: place.bar, voice: place.voice, event: $0) } }
        func note(_ lane: (staff: Int, number: Int), _ bars: some Sequence<Int>, first: Bool) -> Place? {
            for bar in bars {
                guard let voice = self.bars[bar].voices.indices.first(where: { self.lane(bar, $0) == lane }) else { continue }
                let events = self.bars[bar].voices[voice].events, isNote = { (event: Event) in !event.pitches.isEmpty && !event.isGrace }
                if let event = first ? events.firstIndex(where: isNote) : events.lastIndex(where: isNote) { return Place(bar: bar, voice: voice, event: event) }
            }
            return nil
        }
        guard let from = now(slur.from) ?? (slur.from.bar == 0 ? note(lane(0, slur.from.voice), 0..<bars.count, first: true) : nil),
              let to = now(slur.to) ?? (slur.to.bar == bars.count - 1 ? note(lane(slur.to.bar, slur.to.voice), (0..<bars.count).reversed(), first: false) : nil),
              from.bar < to.bar || from.bar == to.bar && (from.voice != to.voice || from.event < to.event) else { return nil }
        return Slur(from: from, to: to)
    }
}
