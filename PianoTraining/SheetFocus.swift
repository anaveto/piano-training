import Foundation

/// One step of what is chosen: along the hand by note, beat or bar, up and down by note, hand or row of the page.
struct Step: Hashable {
    enum Size: String { case note = "Note", beat = "Beat", bar = "Bar", hand = "Hand", row = "Row" }
    /// `isOn`: to the right, or down.
    let size: Size, isUpright: Bool, isOn: Bool
    static let along: [Size] = [.note, .beat, .bar], upright: [Size] = [.note, .hand, .row]
    var way: Int { isOn ? 1 : -1 }
    /// Its button, for those who do not see it, and in the log.
    var name: String { "\(size.rawValue) \(isUpright ? isOn ? "down" : "up" : isOn ? "right" : "left")" }
}

/// The rows of a page, and how far from its left edge a time in the piece stands there.
struct PageRows {
    let bars: [Range<Int>], x: (Int, Int) -> Double
    func row(_ bar: Int) -> Int? { bars.firstIndex { $0.contains(bar) } }
}

// MARK: - What is chosen stays

extension Sheet {
    /// The place in the new list of what stood in the old one: the same thing, also after others before it came or went; in place of one that is gone what stands there now.
    private static func place<T: Equatable>(_ index: Int, _ old: [T], _ new: [T]) -> Int? {
        if new.isEmpty || old.count == new.count { return new.isEmpty ? nil : index }
        let less = min(old.count, new.count), before = zip(old, new).prefix { $0 == $1 }.count, after = min(less - before, zip(old.reversed(), new.reversed()).prefix { $0 == $1 }.count)
        if index < before { return index }
        if index >= old.count - after { return index + new.count - old.count }
        return min(before + min(index - before, max(0, new.count - after - before - 1)), new.count - 1)
    }

    /// What was chosen in the sheet before a change.
    func follow(_ choice: Pick, from old: Sheet) -> Pick {
        if let range = choice.bars {
            guard let first = Self.place(min(range.lowerBound, old.bars.count - 1), old.bars, bars), let last = Self.place(min(range.upperBound, old.bars.count) - 1, old.bars, bars), first <= last else { return Pick() }
            return Pick(bars: first..<last + 1, hand: choice.hand)
        }
        return Pick(Set(choice.notes.compactMap { follow($0, from: old) }))
    }

    func follow(_ spot: Spot, from old: Sheet) -> Spot? {
        guard let was = old.event(spot), let bar = Self.place(spot.bar, old.bars, bars), let voice = Self.place(spot.voice, old.bars[spot.bar].voices, bars[bar].voices),
              let event = Self.place(spot.event, old.bars[spot.bar].voices[spot.voice].events, bars[bar].voices[voice].events) else { return nil }
        let now = bars[bar].voices[voice].events[event]
        // Silence is nothing that can be chosen.
        if now.gap != nil { return bars[bar].voices[voice].events.indices.filter { bars[bar].voices[voice].events[$0].gap == nil }.min { abs($0 - event) < abs($1 - event) }.map { Spot(bar: bar, voice: voice, event: $0, pitch: nil) } }
        let a = was.pitches.map(\.key), b = now.pitches.map(\.key)
        var pitch: Int?
        // A note of a chord: by its key, or by the one that it became.
        if let own = spot.pitch, a.indices.contains(own), !b.isEmpty {
            let gone = a.filter { !b.contains($0) }, new = b.filter { !a.contains($0) }
            pitch = b.firstIndex(of: a[own]) ?? gone.firstIndex(of: a[own]).flatMap { $0 < new.count ? b.firstIndex(of: new[$0]) : nil } ?? min(own, b.count - 1)
        }
        return Spot(bar: bar, voice: voice, event: event, pitch: pitch)
    }
}

// MARK: - Steps

extension Sheet {
    /// What a step goes to, or why it stays, in words. `tick`: where the way up and down in a bar began; it goes back to the same notes.
    struct Stepped { var choice: Pick, tick: Int, text: String? }
    private struct Stop { let spot: Spot, start: Int, end: Int }
    private struct Hand: Equatable { var staff: Int, number: Int }

    /// The voice of a hand in a bar: the one that has the same number, or its first one.
    private func voice(_ hand: Hand, in bar: Int) -> Int? {
        let own = bars[bar].voices.indices.filter { voice in bars[bar].voices[voice].staff == hand.staff && bars[bar].voices[voice].events.contains { $0.gap == nil } }
        return own.first { lane(bar, $0).number == hand.number } ?? own.first
    }
    private func places(_ hand: Hand, in bar: Int, begins: [Int]) -> [Stop] {
        guard bars.indices.contains(bar), let voice = voice(hand, in: bar) else { return [] }
        let events = bars[bar].voices[voice].events, starts = Self.starts(events, bar: ticks(of: bar))
        return events.indices.filter { events[$0].gap == nil }.map { Stop(spot: Spot(bar: bar, voice: voice, event: $0, pitch: nil), start: begins[bar] + starts[$0], end: begins[bar] + (events[$0].isGrace ? starts[$0] : starts[$0 + 1])) }
    }

    /// The beats that begin in a bar, from its beginning; an upbeat has the last ones.
    private func beats(in bar: Int) -> [Int] {
        let lengths = metres[bar].lengths, whole = lengths.reduce(0, +), own = length(of: bar), late = own < whole ? whole - own : 0
        var out: [Int] = [], now = -late, index = 0
        while now < own { if now >= 0 { out.append(now) }; now += lengths[index % lengths.count]; index += 1 }
        return out.first == 0 ? out : [0] + out
    }

    /// The staff on which a note is seen.
    private func staff(of spot: Spot, _ pitch: Int?) -> Int {
        let staff = bars[spot.bar].voices[spot.voice].staff
        return event(spot)!.pitches.indices.contains(pitch ?? 0) && event(spot)!.pitches[pitch ?? 0].isAcross ? 1 - staff : staff
    }

    /// The note of a chord that a step comes to: the whole chord where a whole one was chosen, the highest from the highest, the lowest from the lowest, else the
    /// nearest; from a single note the highest of the right hand, the lowest of the left one.
    private func entered(_ spot: Spot, from old: Spot?) -> Spot {
        let count = event(spot)!.pitches.count, was = old.flatMap { event($0)?.pitches } ?? []
        var pitch: Int? = count == 0 ? nil : bars[spot.bar].voices[spot.voice].staff == 0 ? count - 1 : 0
        if let old, !was.isEmpty, count > 0 {
            if let own = old.pitch, was.count > 1 {
                let step = was[min(own, was.count - 1)].step
                pitch = own == 0 ? 0 : own == was.count - 1 ? count - 1 : event(spot)!.pitches.indices.min { abs(event(spot)!.pitches[$0].step - step) < abs(event(spot)!.pitches[$1].step - step) }
            } else if old.pitch == nil { pitch = nil }
        }
        return Spot(bar: spot.bar, voice: spot.voice, event: spot.event, pitch: pitch)
    }

    /// Every note and rest that sounds at a time in a bar, from the top of the page down.
    private func column(_ tick: Int, in bar: Int, begins: [Int], small: Spot?) -> [Spot] {
        var out: [(spot: Spot, staff: Int, height: Int)] = []
        for (voice, own) in bars[bar].voices.enumerated() {
            let starts = Self.starts(own.events, bar: ticks(of: bar)), number = lane(bar, voice).number
            for (index, event) in own.events.enumerated() where event.gap == nil {
                let from = begins[bar] + starts[index], spot = Spot(bar: bar, voice: voice, event: index, pitch: nil)
                guard event.isGrace ? small.map({ $0.voice == voice && $0.event == index }) == true : from <= tick && tick < begins[bar] + starts[index + 1] else { continue }
                if event.pitches.isEmpty { out.append((spot, own.staff, number == 0 ? 1000 : -1000)) }
                for pitch in event.pitches.indices { out.append((Spot(bar: bar, voice: voice, event: index, pitch: pitch), staff(of: spot, pitch), event.pitches[pitch].step)) }
            }
        }
        return out.sorted { ($0.staff, -$0.height, $0.spot.voice) < ($1.staff, -$1.height, $1.spot.voice) }.map(\.spot)
    }

    /// Where a step goes from what is chosen; from nothing to the first note of a bar that is seen.
    func stepped(_ choice: Pick, _ step: Step, rows: PageRows, seen: Int = 0, tick: Int? = nil) -> Stepped {
        let begins = begins, all = chosen(choice, rests: true)
        if let range = bars(of: choice), choice.bars != nil { return stepped(range, choice.hand, step, rows, begins) }
        guard let here = step.isUpright || !step.isOn ? all.first : all.last else {
            let bar = min(max(0, seen), bars.count - 1), first = places(Hand(staff: 0, number: 0), in: bar, begins: begins).first
            return Stepped(choice: first.map { Pick([entered($0.spot, from: nil)]) } ?? Pick(), tick: begins[bar], text: nil)
        }
        let own = choice.notes.filter { $0.place == here.spot.place }.max { ($0.pitch ?? 100) < ($1.pitch ?? 100) }!, at = tick ?? here.start, lane = lane(own.bar, own.voice), hand = Hand(staff: lane.staff, number: lane.number)
        func gone(_ place: Stop?, _ text: String) -> Stepped {
            guard let place else { return Stepped(choice: all.count == 1 ? choice : Pick([own]), tick: at, text: text) }
            return Stepped(choice: Pick([entered(place.spot, from: own)]), tick: step.isUpright && place.spot.bar == own.bar ? at : place.start, text: nil)
        }
        let end = step.isOn ? "Nothing comes after it." : "Nothing comes before it."
        if !step.isUpright { return gone(along(step, hand, own, here.start, begins), end) }
        switch step.size {
        case .row: return gone(nearest(at, hand, own.bar, step.way, rows, begins), "This is the \(step.isOn ? "last" : "first") row.")
        case .hand:
            let staff = staff(of: own, own.pitch), other = step.isOn ? 1 : 0
            if staff == other { return gone(nearest(at, Hand(staff: 1 - other, number: 0), own.bar, step.way, rows, begins), "This is the \(step.isOn ? "last" : "first") row.") }
            let there = places(Hand(staff: other, number: 0), in: own.bar, begins: begins).filter { !event($0.spot)!.isGrace }
            return gone(there.last { $0.start <= at } ?? there.first, "The other hand has nothing here.")
        default:
            let column = column(at, in: own.bar, begins: begins, small: event(own)!.isGrace ? own : nil), mine = column.indices.filter { column[$0].place == own.place && (own.pitch == nil || column[$0].pitch == own.pitch) }
            guard let first = mine.first, let last = mine.last else { return gone(nil, "") }
            // From a whole chord to its outer notes.
            let next = mine.count > 1 ? step.isOn ? last : first : step.isOn ? last + 1 : first - 1
            guard column.indices.contains(next) else { return Stepped(choice: Pick([own]), tick: at, text: "Nothing stands \(step.isOn ? "below" : "above") it here.") }
            return Stepped(choice: Pick([column[next]]), tick: at, text: nil)
        }
    }

    private func along(_ step: Step, _ hand: Hand, _ own: Spot, _ start: Int, _ begins: [Int]) -> Stop? {
        let mine = places(hand, in: own.bar, begins: begins)
        /// The bars from here on, one after the other.
        func search(_ from: Int, _ found: ([Stop]) -> Stop?) -> Stop? {
            var bar = from
            while bars.indices.contains(bar) { if let own = found(places(hand, in: bar, begins: begins)) { return own }; bar += step.way }
            return nil
        }
        switch step.size {
        case .note:
            guard let index = mine.firstIndex(where: { $0.spot.place == own.place }) else { return nil }
            return mine.indices.contains(index + step.way) ? mine[index + step.way] : search(own.bar + step.way) { step.isOn ? $0.first : $0.last }
        case .beat:
            let beats = (max(0, own.bar - 1)...min(bars.count - 1, own.bar + 1)).flatMap { bar in beats(in: bar).map { begins[bar] + $0 } }
            if step.isOn {
                let beat = beats.first { $0 > start } ?? start + 1
                return search(own.bar) { $0.first { $0.start >= beat - 5 && !event($0.spot)!.isGrace } }
            }
            guard let beat = beats.last(where: { $0 < start - 5 }) else { return nil }
            func before(_ places: [Stop]) -> Stop? { places.first { $0.start >= beat - 5 && $0.start < start && !event($0.spot)!.isGrace } ?? places.last { $0.start < start && !event($0.spot)!.isGrace } }
            return search(own.bar, before)
        default:
            func first(_ places: [Stop]) -> Stop? { places.first { !event($0.spot)!.isGrace } }
            if !step.isOn, let begin = first(mine), begin.start < start { return begin }
            return search(own.bar + step.way, first)
        }
    }

    /// In the row above or below what stands nearest under or over it.
    private func nearest(_ tick: Int, _ hand: Hand, _ bar: Int, _ way: Int, _ rows: PageRows, _ begins: [Int]) -> Stop? {
        guard let row = rows.row(bar), rows.bars.indices.contains(row + way) else { return nil }
        let x = rows.x(row, tick)
        return rows.bars[row + way].flatMap { places(hand, in: $0, begins: begins) }.filter { !event($0.spot)!.isGrace }.min { abs(rows.x(row + way, $0.start) - x) < abs(rows.x(row + way, $1.start) - x) }
    }

    /// The note or rest of a voice that stands nearest to a place across the page, in some bars.
    func near(_ x: Double, staff: Int, number: Int, in range: Range<Int>, x place: (Int) -> Double) -> Spot? {
        let begins = begins
        return range.clamped(to: bars.indices).flatMap { places(Hand(staff: staff, number: number), in: $0, begins: begins) }.filter { !event($0.spot)!.isGrace }.min { abs(place($0.start) - x) < abs(place($1.start) - x) }?.spot
    }

    /// From whole bars: by bar, hand and row they stay bars; by note and beat it goes to the notes in them.
    private func stepped(_ range: Range<Int>, _ hand: Int, _ step: Step, _ rows: PageRows, _ begins: [Int]) -> Stepped {
        let bar = step.isOn && !step.isUpright ? range.upperBound - 1 : range.lowerBound, at = begins[range.lowerBound], stays = Pick(bars: range, hand: hand)
        func bars(_ to: Int?, _ hand: Int, _ text: String) -> Stepped { to.map { Stepped(choice: Pick(bars: $0..<$0 + 1, hand: hand), tick: begins[$0], text: nil) } ?? Stepped(choice: stays, tick: at, text: text) }
        func row() -> Int? {
            guard let row = rows.row(bar), rows.bars.indices.contains(row + step.way) else { return nil }
            return rows.bars[row + step.way].min { abs(rows.x(row + step.way, begins[$0]) - rows.x(row, at)) < abs(rows.x(row + step.way, begins[$1]) - rows.x(row, at)) }
        }
        let edge = "This is the \(step.isOn ? "last" : "first") row."
        switch (step.size, step.isUpright) {
        case (.bar, _): return bars(self.bars.indices.contains(bar + step.way) ? bar + step.way : nil, hand, "This is the \(step.isOn ? "last" : "first") bar.")
        case (.row, _): return bars(row(), hand, edge)
        case (.hand, _):
            let other = step.isOn ? 1 : 0
            return hand == other ? bars(row(), 1 - other, edge) : Stepped(choice: Pick(bars: range, hand: other), tick: at, text: nil)
        case (_, true):
            let column = column(at, in: range.lowerBound, begins: begins, small: nil)
            return Stepped(choice: (step.isOn ? column.last : column.first).map { Pick([$0]) } ?? stays, tick: at, text: nil)
        default:
            let own = Hand(staff: hand == 1 ? 1 : 0, number: 0), first = places(own, in: range.lowerBound, begins: begins).first { !event($0.spot)!.isGrace }
            let to = step.isOn ? first : first.flatMap { along(step, own, $0.spot, $0.start, begins) } ?? first
            return Stepped(choice: to.map { Pick([entered($0.spot, from: nil)]) } ?? stays, tick: to?.start ?? at, text: nil)
        }
    }

    // MARK: Words

    /// "12 notes, bar 4, right hand"; one note or chord by its letters.
    func said(of choice: Pick) -> String {
        let own = chosen(choice, rests: true), hands = Set(own.map { staff(of: $0.spot, $0.pitches?.min()) })
        guard let range = bars(of: choice), !own.isEmpty || choice.bars != nil else { return "" }
        let place = name(range)
        if choice.bars != nil { return place.prefix(1).uppercased() + place.dropFirst() + [", right hand", ", left hand", ""][choice.hand] }
        let hand = hands.count == 2 ? "both hands" : hands.contains(0) ? "right hand" : "left hand"
        if own.count == 1, let event = event(own[0].spot) {
            let letters = event.pitches.indices.filter { own[0].pitches?.contains($0) ?? true }.map { Music.letters[event.pitches[$0].step % 7] + ["𝄫", "♭", "", "♯", "𝄪"][min(4, max(0, event.pitches[$0].alter + 2))] + "\(event.pitches[$0].step / 7)" }
            return (letters.isEmpty ? "Rest" : letters.joined(separator: " ")) + ", \(place), \(hand)"
        }
        let notes = own.count { event($0.spot)?.pitches.isEmpty == false }, rests = own.count - notes
        return [notes > 0 ? counted(notes, "note") : nil, rests > 0 ? counted(rests, "rest") : nil].compactMap { $0 }.joined(separator: " and ") + ", \(place), \(hand)"
    }
}
