import Foundation

/// A reader of pictures sees the notes and their keys nearly always, their lengths less often: the metre, a triplet or a
/// silent beat of a second voice are missed, and the bar does not fit. These rules find the lengths that do.
extension Sheet.Event {
    /// Its notes by their letters, or that it is a rest.
    var name: String { pitches.isEmpty ? "a rest" : pitches.map { Written(step: $0.step, alter: max(-2, min(2, $0.alter))).name }.joined(separator: " ") }
}
extension Sheet.Length {
    /// "a dotted quarter", "a triplet eighth".
    var name: String {
        let own = [0: "whole bar", 1: "whole note", 2: "half", 4: "quarter", 8: "eighth", 16: "sixteenth", 32: "thirty-second", 64: "sixty-fourth"][type] ?? "\(type)th", more = (dots > 1 ? "doubly dotted " : dots > 0 ? "dotted " : "") + (isTuplet ? actual == 3 ? "triplet " : "\(actual):\(normal) " : "")
        return ((more + own).first.map { "aeiou".contains($0) } == true ? "an " : "a ") + more + own
    }
}

extension Sheet {
    /// `file`: what the reader wrote, with its beams.
    mutating func repairRhythm(_ file: Data? = nil) {
        for bar in bars.indices {
            bars[bar].ticks = nil
            // The reader has one word for all double bar lines with a thick one.
            if bars[bar].edge == "heavy-heavy" { bars[bar].edge = "light-heavy" }
        }
        repairMetre(file.map(Self.lying) ?? [])
        for bar in bars.indices where excess(bar) != 0 || tooEarly(bar) {
            let before = bars[bar]
            for voice in bars[bar].voices.indices where isOdd(voice, in: bar) {
                if let new = fitting(bars[bar].voices[voice].events, bar: bar, voice: voice) { bars[bar].voices[voice].events = new }
            }
            bars[bar].isRepaired = bars[bar] != before && excess(bar) == 0
            bars[bar].repair = bars[bar].isRepaired ? Self.told(before, bars[bar]) : nil
        }
    }

    /// What was changed, note by note: "B: a half in place of a quarter".
    private static func told(_ old: Bar, _ new: Bar) -> String {
        var out: [String] = []
        for (a, b) in zip(old.voices, new.voices) where a != b {
            var left = a.events.filter { $0.gap == nil && !$0.isGrace }[...]
            for event in b.events where event.gap == nil && !event.isGrace {
                guard let index = left.firstIndex(where: { $0.spot == event.spot && $0.pitches == event.pitches }) else { continue }
                out += left[left.startIndex..<index].map { "\($0.name) left out" }
                if left[index].length != event.length { out.append("\(event.name): \(event.length.name) in place of \(left[index].length.name)") }
                left = left[(index + 1)...]
            }
            out += left.map { "\($0.name) left out" }
        }
        // The same said of several notes in a row is said once.
        let all = out.reduce(into: [String]()) { if $0.last != $1 { $0.append($1) } }
        return all.isEmpty ? "a silence was put in" : all.prefix(3).joined(separator: "; ") + (all.count > 3 ? " and \(all.count - 3) more" : "")
    }

    /// A bar that does not add up, made to: triplets that lack a note become plain, then the lengths that the picture suggests, then a rest at the end. Says what was done.
    mutating func fit(_ bar: Int) -> String? {
        guard excess(bar) != 0 else { return nil }
        let old = self, whole = ticks(of: bar)
        for spot in looseTuplets(bar) { bars[bar].voices[spot.voice].events[spot.event].length.groups = [] }
        if excess(bar) != 0 {
            self = old
            for voice in bars[bar].voices.indices where isOdd(voice, in: bar) { if let new = fitting(bars[bar].voices[voice].events, bar: bar, voice: voice) { bars[bar].voices[voice].events = new } }
        }
        if excess(bar) != 0 {
            self = old
            for staff in 0...1 {
                // Only the longest voice has to fill it.
                guard let voice = bars[bar].voices.indices.filter({ bars[bar].voices[$0].staff == staff }).max(by: { Self.starts(bars[bar].voices[$0].events, bar: whole).last! < Self.starts(bars[bar].voices[$1].events, bar: whole).last! }) else { continue }
                let left = whole - Self.starts(bars[bar].voices[voice].events, bar: whole).last!
                if left > 2 { bars[bar].voices[voice].events += rests(left, upTo: whole, in: bar) }
                while Self.starts(bars[bar].voices[voice].events, bar: whole).last! > whole, let last = bars[bar].voices[voice].events.last, last.pitches.isEmpty, bars[bar].voices[voice].events.count > 1 { bars[bar].voices[voice].events.removeLast() }
            }
        }
        guard excess(bar) == 0, bars[bar] != old.bars[bar] else { self = old; return nil }
        (bars[bar].isRepaired, bars[bar].repair) = (false, nil)
        return Self.told(old.bars[bar], bars[bar])
    }

    // MARK: The metre

    /// The length on which both staves agree; none if they do not, or if there are only rests.
    private func agreed(_ bar: Int) -> Int? {
        let lengths = (0...1).compactMap { staff in
            bars[bar].voices.filter { voice in voice.staff == staff && voice.events.contains { !$0.pitches.isEmpty } }.map { Self.starts($0.events, bar: 0).last! }.max()
        }
        guard let first = lengths.first, first >= 240, first % 120 == 0, lengths.allSatisfy({ $0 == first }) else { return nil }
        return lengths.count == 2 ? first : nil
    }

    /// The length that the notes of one staff and the written rests of the other fill together.
    private func full(_ bar: Int) -> Int? {
        let lengths = (0...1).compactMap { staff in bars[bar].voices.filter { $0.staff == staff && $0.events.allSatisfy { $0.length.type != 0 } }.map { Self.starts($0.events, bar: 0).last! }.max() }
        guard lengths.count == 2, lengths[0] == lengths[1], lengths[0] > 0, lengths[0] % 30 == 0, !bars[bar].isBare else { return nil }
        return lengths[0]
    }

    private static func time(of ticks: Int, like time: Time) -> Time {
        if ticks % (1920 / time.unit) == 0 { return Time(beats: ticks / (1920 / time.unit), unit: time.unit) }
        return ticks % 480 == 0 ? Time(beats: ticks / 480, unit: 4) : ticks % 240 == 0 ? Time(beats: ticks / 240, unit: 8) : Time(beats: ticks / 120, unit: 16)
    }

    /// From where to where in its bar each note, rest and beam of the reader's file goes.
    private static func lying(_ file: Data) -> [[Range<Int>]] {
        var out: [[Range<Int>]] = []
        for part in Node.read(file)?.all("part") ?? [] {
            var divisions = 1.0
            for (bar, measure) in part.all("measure").enumerated() {
                var now = 0.0, last = 0.0, open: [String: Double] = [:]
                if out.count <= bar { out.append([]) }
                for e in measure.children where e.first("grace") == nil {
                    let long = (e.text("duration").flatMap(Double.init) ?? 0) * 480 / divisions
                    func add(_ from: Double, _ to: Double) { if from >= 0, to > from, to < 100_000 { out[bar].append(Int(from.rounded())..<Int(to.rounded())) } }
                    switch e.name {
                    case "attributes": divisions = e.text("divisions").flatMap(Double.init).flatMap { $0 > 0 ? $0 : nil } ?? divisions
                    case "backup": now -= long
                    case "forward": now += long
                    case "note":
                        if e.first("chord") == nil { (last, now) = (now, now + long) }
                        add(last, last + long)
                        let voice = e.text("voice") ?? ""
                        switch e.all("beam").first(where: { $0.attributes["number"] ?? "1" == "1" })?.text {
                        case "begin": open[voice] = last
                        case "end": if let from = open.removeValue(forKey: voice) { add(from, last + long) }
                        default: break
                        }
                    default: break
                    }
                }
            }
        }
        return out
    }

    /// Where the bars agree on another length than the metre says, that is the metre. `lying`: from where to where its notes, rests and beams go.
    private mutating func repairMetre(_ lying: [[Range<Int>]]) {
        var first = 0
        while first < bars.count {
            let end = bars.indices.first { $0 > first && bars[$0].time != nil } ?? bars.count, whole = time(at: first).ticks
            let lengths = (first..<end).compactMap { agreed($0) }, counts = Dictionary(lengths.map { ($0, 1) }, uniquingKeysWith: +)
            if let best = counts.max(by: { ($0.value, $0.key) < ($1.value, $1.key) }), best.key != whole, best.value > 1, best.value > counts[whole] ?? 0 {
                // An odd metre is none that was printed.
                bars[first].time = Self.time(of: best.key, like: time(at: first).unit > 8 || time(at: first).beats % 2 == 1 && time(at: first).unit == 8 && time(at: first).beats % 3 != 0 ? Time() : time(at: first))
            }
            first = end
        }
        // Single bars of another length: an upbeat, the end after it, or a change of metre that was not seen.
        let metres = bars.indices.map { time(at: $0) }
        // At a repeat, a double bar line or a new metre a bar may be cut in two, as at the ends of a piece.
        func isCut(before bar: Int) -> Bool {
            guard bar > 0, bar < bars.count else { return true }
            return bars[bar].opens == true || bars[bar].time != nil || bars[bar - 1].closes != nil || bars[bar - 1].edge != nil
        }
        let cut = bars.indices.map { isCut(before: $0) || isCut(before: $0 + 1) }
        for bar in bars.indices {
            if cut[bar], let own = full(bar), own < metres[bar].ticks { bars[bar].ticks = own; continue }
            guard let own = agreed(bar), own != metres[bar].ticks else { continue }
            if cut[bar], own < metres[bar].ticks { bars[bar].ticks = own } else if own % 480 == 0 || metres[bar].unit == 8 {
                bars[bar].time = Self.time(of: own, like: metres[bar])
                if bar + 1 < bars.count, bars[bar + 1].time == nil { bars[bar + 1].time = metres[bar + 1] }
            }
        }
        // Three quarters are as long as six eighths, and where no time signature was seen the reader writes quarters. Where much less lies across threes of eighths than across
        // twos these are the beats: so it is in 98 of 100 pages in 6/8 of the app's own pieces, and in 1 of 100 in 3/4.
        let times = bars.indices.map { time(at: $0) }
        for bar in bars.indices {
            guard let time = bars[bar].time, time.unit == 4, let twin = time.twin else { continue }
            let own = bars.indices.filter { times[$0] == time && lying.indices.contains($0) && lying[$0].map(\.upperBound).max() == time.ticks }.map { lying[$0] }
            let crossed = [2, 3].map { group in own.reduce(0) { $0 + Metre.crossed(Array(repeating: group, count: twin.beats / group), 8, $1) } }
            if crossed[1] <= crossed[0] - 2, 2 * crossed[1] <= crossed[0] { bars[bar].time = twin }
        }
        // The same metre is not written twice.
        for bar in bars.indices.dropFirst().reversed() where bars[bar].time != nil && bars[bar].time == time(at: bar - 1) { bars[bar].time = nil }
    }

    /// The page that comes after another: without a time signature of its own it goes on in the metre before it, where the reader, which sees each page alone, writes quarters. Says whether that one has dotted beats.
    mutating func goOn(after before: Sheet) -> Bool {
        let last = before.time(at: before.bars.count - 1)
        guard let time = bars.first?.time, time.unit == 4, time.ticks == last.ticks, last.unit != 4 else { return false }
        for bar in bars.indices where bars[bar].time == time { bars[bar].time = last }
        return last == time.twin
    }

    // MARK: The lengths

    /// A voice goes on past the end of the bar, or is the only one of its staff and does not reach it.
    private func isOdd(_ voice: Int, in bar: Int) -> Bool {
        let own = bars[bar].voices[voice], whole = ticks(of: bar), end = Self.starts(own.events, bar: whole).last!
        guard !own.events.isEmpty, own.events.contains(where: { !$0.pitches.isEmpty }) else { return false }
        if end > whole { return true }
        return end < whole && !bars[bar].voices.indices.contains { $0 != voice && bars[bar].voices[$0].staff == own.staff && Self.starts(bars[bar].voices[$0].events, bar: whole).last! >= whole }
    }

    private func tooEarly(_ bar: Int) -> Bool { bars[bar].voices.indices.contains { isOdd($0, in: bar) } }

    /// When something at this place in the picture sounds, by the voices that fit.
    private func times(_ bar: Int) -> (time: (CGFloat) -> Double, last: Double)? {
        let whole = ticks(of: bar)
        var known: [(x: CGFloat, tick: Double)] = []
        for (index, voice) in bars[bar].voices.enumerated() where !isOdd(index, in: bar) && voice.events.allSatisfy({ $0.gap == nil }) {
            let starts = Self.starts(voice.events, bar: whole)
            for (place, event) in voice.events.enumerated() where !event.isGrace && !event.pitches.isEmpty { if let spot = event.spot { known.append((spot.x, Double(starts[place]))) } }
        }
        // One place for each time, in the middle of what was seen there.
        let places = Dictionary(grouping: known, by: \.tick).map { (x: $0.value.map(\.x).reduce(0, +) / CGFloat($0.value.count), tick: $0.key) }.sorted { $0.tick < $1.tick }
        guard places.count > 1, zip(places, places.dropFirst()).allSatisfy({ $0.x < $1.x }) else { return nil }
        return ({ x in
            let next = min(places.count - 1, max(1, places.firstIndex { $0.x > x } ?? places.count - 1)), a = places[next - 1], b = places[next]
            return a.tick + (b.tick - a.tick) * Double((x - a.x) / (b.x - a.x))
        }, places.last!.tick)
    }

    /// What fills a half beat, a beat or more; `gap` for a silence that is not written.
    private struct Cell { let ticks: Int, items: [(ticks: Int, isGap: Bool)], cost: Double, onBeat: Bool }
    private static let cells: [Cell] = {
        func cell(_ items: [Int], _ cost: Double = 0, onBeat: Bool = false) -> Cell { Cell(ticks: items.map { abs($0) }.reduce(0, +), items: items.map { (abs($0), $0 < 0) }, cost: cost, onBeat: onBeat) }
        return [cell([240]), cell([120, 120]), cell([60, 60, 60, 60]), cell([120, 60, 60], 0.1), cell([60, 60, 120], 0.1), cell([80, 80, 80], 0.1), cell([180, 60], 0.1),
                cell([-240]), cell([-120, 120], 0.2), cell([120, -120], 0.2), cell([-60, 60, 60, 60], 0.2),
                cell([480]), cell([160, 160, 160], onBeat: true), cell([360, 120], onBeat: true), cell([320, 160], 0.2, onBeat: true), cell([160, 320], 0.3, onBeat: true), cell([120, 240, 120], 0.2, onBeat: true),
                cell([120, 360], 0.4, onBeat: true), cell([360, 60, 60], 0.1, onBeat: true), cell([-160, 160, 160], 0.2, onBeat: true), cell([160, 160, -160], 0.2, onBeat: true), cell([160, -160, 160], 0.3, onBeat: true),
                cell([720]), cell([960]), cell([1440]), cell([1920]), cell([320, 320, 320], 0.3, onBeat: true)]
    }()

    /// How likely a length was read as another one, and by what it differs.
    private static func misread(_ printed: Length, as ticks: Int) -> (cost: Double, factor: Double) {
        if abs(printed.ticks - Double(ticks)) < 0.5 { return (0, 1) }
        // The same note, the 3 not seen or seen where none is; a flag or a beam too many or too few; a dot.
        for (factor, cost) in [(2.0 / 3, 0.25), (1.5, printed.isTuplet ? 0.25 : 0.7), (4.0 / 3, 0.5), (0.75, 0.5), (2, 0.8), (0.5, 0.8), (1.0 / 3, 1), (3, 1)] where abs(printed.ticks * factor - Double(ticks)) < 0.5 { return (cost, factor) }
        return (1.6, 0)
    }

    /// The cells with the fewest misreadings that these notes fill the bar with, each note about where the picture shows it.
    private func fitting(_ events: [Event], bar: Int, voice: Int) -> [Event]? {
        // All of a staff may stand a little to the left or right of the other one, as its first note shows.
        let own = bars[bar].voices.filter { $0.staff == bars[bar].voices[voice].staff }.compactMap { voice in voice.events.first { !$0.isGrace } }.filter { $0.gap == nil }.compactMap(\.spot?.x).min()
        let off = own.flatMap { x in times(bar).map { $0.time(x) } } ?? 0
        return (abs(off) < 20 || abs(off) > 200 ? [0] : [0, -off]).compactMap { fitting(events, bar: bar, voice: voice, shift: $0) }.min { $0.cost < $1.cost }?.events
    }

    private func fitting(_ events: [Event], bar: Int, voice: Int, shift: Double) -> (events: [Event], cost: Double)? {
        let whole = ticks(of: bar), time = times(bar), sounding = events.filter { $0.gap == nil && !$0.isGrace && $0.length.type != 0 }, count = sounding.count
        guard whole % 240 == 0, count > 0 else { return nil }
        guard count <= 64 else { return nil }   // no fault: so many fill no bar, and to find that out takes long
        let isAlone = !bars[bar].voices.indices.contains { $0 != voice && bars[bar].voices[$0].staff == bars[bar].voices[voice].staff }
        let places = sounding.map { event in event.spot.flatMap { spot in time.map { $0.time(spot.x) + shift } } }
        // Where the reader had put a silence, one is likely, as long as it was.
        var gaps: [Int: Int] = [:], number = 0
        for event in events { if let gap = event.gap { gaps[number, default: 0] += gap } else if !event.isGrace, event.length.type != 0 { number += 1 } }
        // A staff that has triplets elsewhere has more of them.
        let staff = bars[bar].voices[voice].staff
        let hasTriplets = bars.contains { $0.voices.contains { $0.staff == staff && $0.events.count { $0.length.isTuplet } >= 3 } }
        // Several rests in a row that belong to another voice are one mistake.
        func leftOut(_ isMore: Bool) -> Double { isMore ? 0.1 : isAlone ? 0.9 : 0.4 }
        // In 6/8, 9/8 or 12/8 each beat has a dot, which is easily missed.
        let metre = self.time(at: bar), dotted = metre.beats > 3 && metre.beats % 3 == 0 ? 5760 / metre.unit : .max
        /// The event of each item of the cell, none for a silence. `silent`: how long it is silent before the next one.
        struct Step { var cost = Double.infinity, from = 0, cell = 0, taken: [Int?] = [], silent = 0 }
        var table = Array(repeating: Array(repeating: Step(), count: whole / 240 + 1), count: count + 1)
        table[0][0].cost = 0
        for now in 0..<whole / 240 {
            for first in 0...count where table[first][now].cost < .infinity {
                for (index, cell) in Self.cells.enumerated() where now * 240 + cell.ticks <= whole && !(cell.onBeat && now % 2 != 0 && whole % 720 != 0) {
                    func go(_ item: Int, _ tick: Int, _ next: Int, _ cost: Double, _ taken: [Int?], _ before: Double, _ silent: Int, isMore: Bool = false) {
                        guard item < cell.items.count else {
                            if cost < table[next][now + cell.ticks / 240].cost { table[next][now + cell.ticks / 240] = Step(cost: cost, from: first, cell: index, taken: taken, silent: silent) }
                            return
                        }
                        let (ticks, isGap) = cell.items[item]
                        if isGap {
                            let isSame = silent > 0 && silent + ticks <= gaps[next] ?? 0
                            return go(item + 1, tick + ticks, next, cost + (isSame ? 0 : (gaps[next] != nil ? 0.6 : 1.2) + (isAlone ? 0.4 : 0)), taken + [nil], before, silent + ticks)
                        }
                        guard next < count else { return }
                        // Past the last note of the other voices it is a guess.
                        let far = places[next].map { min(1.2, abs($0 - Double(tick)) / 100) * (Double(tick) > time!.last ? 0.2 : 1) } ?? 0
                        // One beam or one 3 that was misread changes all its notes.
                        var (misread, factor) = Self.misread(sounding[next].length, as: ticks)
                        if factor == 1.5, !sounding[next].length.isTuplet, tick % dotted == 0, ticks % dotted == 0 { misread = 0.1 }
                        go(item + 1, tick + ticks, next + 1, cost + (factor == before ? min(0.1, misread) : misread) + far, taken + [next], factor, 0)
                        // A rest that belongs to another voice is left out.
                        if sounding[next].pitches.isEmpty { go(item, tick, next + 1, cost + leftOut(isMore), taken, before, 0, isMore: true) }
                    }
                    // A long note that begins off the beat is rarer.
                    go(0, now * 240, first, table[first][now].cost + cell.cost - (hasTriplets && cell.items.contains { $0.ticks % 30 != 0 } ? 0.3 : 0) + (cell.ticks > 240 && now % 2 != 0 && whole % 720 != 0 ? 0.3 : 0), [], 1, table[first][now].silent)
                }
            }
        }
        // Rests at the end may belong to another voice too.
        var last = count, dropped = 0.0, best = (cost: table[count][whole / 240].cost, first: count)
        while last > 0, sounding[last - 1].pitches.isEmpty {
            (last, dropped) = (last - 1, dropped + leftOut(last < count))
            if table[last][whole / 240].cost + dropped < best.cost { best = (table[last][whole / 240].cost + dropped, last) }
        }
        guard best.cost < 1.5 + 0.9 * Double(count) else { return nil }
        var out: [Event] = [], (first, now) = (best.first, whole / 240)
        while now > 0 {
            let step = table[first][now], cell = Self.cells[step.cell]
            for (item, taken) in zip(cell.items, step.taken).reversed() {
                guard let taken else { out.append(Event(gap: item.ticks)); continue }
                var event = sounding[taken]
                event.length = Self.length(item.ticks) ?? event.length
                out.append(event)
            }
            (first, now) = (step.from, now - cell.ticks / 240)
        }
        out.reverse()
        // Grace notes stay before their note, or before what is left after it.
        var place = 0
        for (index, event) in events.enumerated() where event.isGrace {
            let at = events[index...].lazy.filter { !$0.isGrace && $0.gap == nil }.compactMap { next in out[place...].firstIndex { $0.spot == next.spot && $0.pitches == next.pitches } }.first ?? out.endIndex
            out.insert(event, at: at)
            place = at + 1
        }
        return (out, best.cost)
    }

    private static func length(_ ticks: Int) -> Length? {
        for dots in 0...1 {
            for type in [1, 2, 4, 8, 16, 32] {
                for (actual, normal) in [(1, 1), (3, 2)] {
                    let new = Length(type: type, dots: dots, actual: actual, normal: normal)
                    if abs(new.ticks - Double(ticks)) < 0.5 { return new }
                }
            }
        }
        return nil
    }
}
