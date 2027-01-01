import Foundation

/// What is kept of the way in which a piece is learned.
struct Way: Codable, Equatable {
    /// One reading of the whole piece, in the player's own tempo.
    struct Reading: Codable, Equatable { let day: Int, share: Double, slow: Int }
    /// The first one, and the best of the later ones.
    var readings: [Reading] = []
    /// The first bars of the sections where the user set them; none: as proposed.
    var begins: [Int]?
    /// The bars of which the whole piece was played with the metronome, and freely, at the end.
    var wholes: [Reading] = [], frees: [Reading] = []
    /// The tempo of each bar in quarter notes a minute, the last time that it was played freely.
    var curve: [Double?]?
    /// The bars from which the user wants to be able to begin (Takes.swift); none: as proposed.
    var starts: [Int]?
    /// The steps that were too easy for the player (PieceLevels.swift).
    var known: [String]?
}

extension Work {
    /// Where a phrase seems to end after a bar, as points: slurs that close, a rest or a long note at its end, a double bar, a change of key or metre, and the usual four and eight bars.
    func ends(after bar: Int) -> Double {
        let bars = sheet.bars
        guard bars.indices.contains(bar), bar + 1 < bars.count else { return 100 }
        var points = 0.0
        let own = bars[bar], next = bars[bar + 1]
        if next.sharps != nil || next.time != nil { points += 2 }
        let place = sheet.number(bar)
        if place > 0, place % 4 == 0 { points += 1.5 }
        if place > 0, place % 8 == 0 { points += 1 }
        let ticks = sheet.ticks(of: bar)
        for staff in 0...1 {
            let voices = own.voices.filter { $0.staff == staff && $0.events.contains { !$0.pitches.isEmpty } }
            guard let voice = voices.first else { points += 0.5; continue }
            let events = voice.events.filter { !$0.isGrace }, weight = staff == 0 ? 1.0 : 0.5
            guard let last = events.last else { continue }
            if last.pitches.isEmpty { points += 1.2 * weight } else if last.pitches.contains(where: \.isTied) { points -= 2 * weight } else if last.length.ticks * 3 >= Double(ticks) { points += 1 * weight }
            // Slurs that are still open go over the bar line.
            let open = voice.events.reduce(0) { $0 + $1.slurBegins - $1.slurEnds + ($1.slurs ?? []).reduce(0) { $0 + ($1.begins ? 1 : -1) } }
            if open > 0 { points -= 1.5 * weight } else if last.slurEnds > 0 || last.slurs?.contains(where: { !$0.begins }) == true { points += 1.2 * weight }
        }
        return points
    }

    /// About so many bars are learned at once: fewer where they are full of notes.
    var stretch: Int {
        let notes = sheet.bars.map { $0.voices.reduce(0) { $0 + $1.events.reduce(0) { $0 + $1.pitches.count } } }, usual = notes.isEmpty ? 0 : notes.sorted()[notes.count / 2]
        return usual > 28 ? 2 : usual > 7 ? 4 : 8
    }

    /// The sections, from the first bar to the last: those that the user set, else the ones that end best and are of about the same length.
    var sections: [Range<Int>] {
        let count = sheet.bars.count
        guard count > 0 else { return [] }
        if let begins = way?.begins.map({ Set($0).filter { $0 > 0 && $0 < count }.sorted() }) {
            let all = [0] + begins + [count]
            return zip(all, all.dropFirst()).map { $0..<$1 }
        }
        let wish = stretch, longest = 2 * wish
        guard count > wish + 1 else { return [0..<count] }
        // The best way to the end of each bar.
        var best = [(points: 0.0, from: 0)] + Array(repeating: (points: -Double.infinity, from: 0), count: count)
        let ends = sheet.bars.indices.map { min(6, self.ends(after: $0)) }
        for end in 1...count {
            for length in 1...min(longest, end) {
                let points = best[end - length].points + ends[end - 1] - 0.9 * Double(abs(length - wish)) - (length == 1 ? 5 : 2)
                if points > best[end].points { best[end] = (points, end - length) }
            }
        }
        var out: [Range<Int>] = [], end = count
        while end > 0 { out.insert(best[end].from..<end, at: 0); end = best[end].from }
        return out
    }

    enum Hold: Int, Comparable {
        case new, begun, firm, done
        static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }

    /// How firm some bars are: firm after three right passes in a row or where the player said so, done when the first try on a later day was right as well.
    func hold(_ bars: Range<Int>) -> Hold { isKnown(.section(bars)) ? max(.firm, played(bars)) : played(bars) }
    private func played(_ bars: Range<Int>) -> Hold {
        let all = bars.map { plays[$0] ?? [] }
        guard all.contains(where: { !$0.isEmpty }) else { return .new }
        func isRight(_ play: Play) -> Bool { play.share >= 0.95 && !play.isSlow }
        guard all.allSatisfy({ $0.count >= 3 && $0.suffix(3).allSatisfy(isRight) }) else { return .begun }
        let isDone = all.allSatisfy { plays in
            // The first try of each day, after a day on which it had become firm.
            var before: [Play] = [], day: Int?
            for play in plays {
                if let now = play.day, now != day {
                    if day != nil, before.count >= 3, before.suffix(3).allSatisfy(isRight), isRight(play) { return true }
                    day = now
                }
                before.append(play)
            }
            return false
        }
        return isDone ? .done : .firm
    }

    /// Where two sections meet: the last bar of the one and the first of the next.
    var joins: [Range<Int>] { zip(sections, sections.dropFirst()).map { $0.upperBound - 1..<$1.lowerBound + 1 } }

    enum Stage: Hashable { case firstReading, secondReading, section(Range<Int>), join(Range<Int>), spot(Range<Int>), whole, free }

    /// How much trouble a bar was: the share of its tries that were not right, the last one counted three times.
    private func trouble(_ bar: Int) -> Double {
        let wrong = (plays[bar] ?? []).map { $0.share < 0.95 || $0.isSlow ? 1.0 : 0 }
        guard let last = wrong.last else { return 0 }
        return (wrong.reduce(0, +) + 2 * last) / Double(wrong.count + 2)
    }

    /// The spots that were the hardest, three at most and up to four bars long, in the order of the piece. A return begins with them.
    var spots: [Range<Int>] {
        let all = sheet.bars.indices.map(trouble), least = max(0.1, all.max().map { $0 / 3 } ?? 0)
        let groups = all.indices.filter { all[$0] >= least }.reduce(into: [Range<Int>]()) { out, bar in
            if let last = out.last, last.upperBound == bar, last.count < 4 { out[out.count - 1] = last.lowerBound..<bar + 1 } else { out.append(bar..<bar + 1) }
        }
        return groups.map { (worst: all[$0].max()!, bars: $0) }.sorted { ($1.worst, $0.bars.lowerBound) < ($0.worst, $1.bars.lowerBound) }.prefix(3).map(\.bars).sorted { $0.lowerBound < $1.lowerBound }
    }

    /// Learned, and for a week not all of it was played, on whichever page.
    func isBack(on day: Int) -> Bool {
        guard let way, way.wholes.contains(where: { $0.share >= 0.95 }) || isKnown(.whole), let last = plays.values.compactMap({ $0.last?.day }).min() else { return false }
        return day - last >= 7
    }

    /// A hard spot is over for the day when it was right once, or after three tries.
    func isOver(_ spot: Range<Int>, on day: Int) -> Bool {
        isKnown(.spot(spot), on: day) || spot.allSatisfy { bar in
            let own = (plays[bar] ?? []).filter { $0.day == day }
            return own.count >= 3 || own.last.map { $0.share >= 0.95 && !$0.isSlow } ?? false
        }
    }

    /// What comes next on the way: read twice, then the sections one after the other, each joined to the one before as soon as both are firm, at last the whole piece with the beat and without.
    /// A piece that comes back begins with its hard spots, then comes the whole of it.
    var next: Stage { next(on: Date.days(since: 2026)) }
    func next(on day: Int) -> Stage {
        let way = way ?? Way(), sections = sections
        if isBack(on: day) { return spots.first { !isOver($0, on: day) }.map(Stage.spot) ?? .whole }
        if way.readings.count < 2, !isKnown(.firstReading) { return way.readings.isEmpty ? .firstReading : .secondReading }
        let joins = joins
        for (number, section) in sections.enumerated() {
            if hold(section) < .firm { return .section(section) }
            if number > 0 { let join = joins[number - 1]; if hold(join) < .firm { return .join(join) } }
        }
        return way.wholes.contains { $0.share >= 0.95 } || isKnown(.whole) ? .free : .whole
    }
}
