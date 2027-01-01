import Foundation

/// A whole tune as it is played, with its repeats, endings and jumps (tools/sight-reading/make-songs.py). 755 of the 902 tunes have one.
struct Song: Decodable {
    /// `bars`: those that differ. `order`: the way through them. `phrases`: the ticks at which one begins, that of the first note among them.
    /// `swing`: from which tick on it is swung, and in which notes, as in the extracts.
    let time: [Int], sharps: Int, bars: [Tune.Bar], order: [Int], phrases: [Int], swing: [[Int]]?

    var count: Int { order.count }
    /// Ticks of a bar.
    var whole: Int { 1920 * time[0] / time[1] }

    /// Some bars of it, as those of an extract; what has no chord of its own at the beginning goes on with the last one.
    func extract(_ range: Range<Int>, level: Double) -> Tune.Extract {
        var own = range.map { bars[order[$0]] }
        if own[0].c.first?.tick != 0, let last = order[..<range.lowerBound].last(where: { !bars[$0].c.isEmpty }).flatMap({ bars[$0].c.last }) { own[0] = Tune.Bar(n: own[0].n, c: [last.moved(to: 0)] + own[0].c) }
        return Tune.Extract(time: time, sharps: sharps, bars: own, level: level, number: nil, swing: swing.map { marks in
            let from = range.lowerBound * whole
            return (marks.last { $0[0] <= from }.map { [[0, $0[1]]] } ?? []) + marks.filter { $0[0] > from && $0[0] < range.upperBound * whole }.map { [$0[0] - from, $0[1]] }
        })
    }

    /// Where each phrase begins and ends, in ticks from the first bar; the last one ends with the song.
    var parts: [Range<Int>] { phrases.indices.map { phrases[$0]..<($0 + 1 < phrases.count ? phrases[$0 + 1] : count * whole) } }

    /// The notes of the tune as they sound, tied ones in one; keys as written.
    var line: [(key: Int, start: Int, end: Int)] { written.map { ($0.note.key, $0.start, $0.end) } }

    /// Its lowest and its highest key; nothing without a note.
    var reach: ClosedRange<Int>? {
        let keys = Set(order).flatMap { bars[$0].n }.filter { $0[0] >= 0 }.map { Written(step: $0[0], alter: $0[1]).key }
        return keys.min().map { $0...keys.max()! }
    }

    var written: [(note: Written, start: Int, end: Int)] {
        var line: [(note: Written, start: Int, end: Int)] = [], isHeld = false
        for (number, index) in order.enumerated() {
            var at = Double(number * whole)
            for n in bars[index].n {
                let from = Int(at.rounded())
                at += n[2] == 0 ? Double(whole) : 1920 / Double(n[2]) * (2 - pow(0.5, Double(n[3]))) * Double(n[5]) / Double(n[4])
                guard n[0] >= 0 else { isHeld = false; continue }
                let note = Written(step: n[0], alter: n[1])
                if isHeld, line.last?.note.key == note.key { line[line.count - 1].end = Int(at.rounded()) } else { line.append((note, from, Int(at.rounded()))) }
                isHeld = n[6] == 1
            }
        }
        return line
    }

    /// The chords as they come, each until the next one; nothing before the first.
    var changes: [(from: Int, to: Int, chord: Tune.Change)] {
        let all = order.enumerated().flatMap { number, index in bars[index].c.map { (number * whole + $0.tick, $0) } }
        return all.indices.map { (all[$0].0, $0 + 1 < all.count ? all[$0 + 1].0 : count * whole, all[$0].1) }
    }
}

extension Tune.Extract {
    /// The bars at which an accompaniment changes its style: the part whose tune comes back after something else keeps one style each time, what stands beside it has the
    /// other one. Where no part comes back, or the changes would come too often, that is the middle.
    var turns: [Int] {
        let tunes = tunes, half = max(1, Int((Double(tunes.count) / 8).rounded())) * 4
        /// Four bars each, with the same number where the tune is the same: two notes of three at the same place.
        func parts(from begin: Int) -> [Int] {
            let all = stride(from: begin, to: max(begin, tunes.count - 2), by: 4).map { from in Set(tunes[from..<min(from + 4, tunes.count)].enumerated().flatMap { bar, notes in notes.map { [bar] + $0 } }) }
            var out: [Int] = []
            for (number, own) in all.enumerated() { out.append((0..<number).first { !own.isEmpty && 3 * own.intersection(all[$0]).count >= own.count + all[$0].count }.map { out[$0] } ?? number) }
            return out
        }
        // After an upbeat of some bars more of it is the same.
        let ways = (0..<4).map { (begin: $0, parts: parts(from: $0)) }, own = ways.max { ($0.parts.count - Set($0.parts).count, -$0.begin) < ($1.parts.count - Set($1.parts).count, -$1.begin) }!
        let count = own.parts.count
        var best: (rank: [Int], changes: [Int])?
        for size in 1..<max(2, count / 2 + 1) {
            for start in 0..<max(0, count - size) {
                let word = own.parts[start..<start + size]
                var places: [Int] = [], at = start
                while at + size <= count { if own.parts[at..<at + size].elementsEqual(word) { places.append(at); at += size } else { at += 1 } }
                guard places.count > 1 else { continue }
                // Where the same goes on, or stood before it, each time, it is a piece of something longer.
                let after = Set(places.map { $0 + size < count ? own.parts[$0 + size] : -1 }), before = Set(places.map { $0 > 0 ? own.parts[$0 - 1] : -1 })
                if after.count == 1 && after != [-1] || before.count == 1 && before != [-1] { continue }
                // Eight bars at least, if the song is not short; four bars between two of them are another ending.
                let isLong = count >= 8, unit = isLong && zip(places, places.dropFirst()).contains { $1 - $0 == size + 1 } ? size + 1 : size
                if isLong, unit < 2 { continue }
                var inside = (0..<count).map { part in places.contains { ($0..<$0 + unit).contains(part) } }
                if unit > 1 { for part in inside.indices where !inside[part] && (part == 0 || inside[part - 1]) && (part + 1 == count || inside[part + 1]) { inside[part] = true } }
                let changes = (1..<count).filter { inside[$0] != inside[$0 - 1] }
                guard changes.contains(where: { inside[$0] && inside[..<$0].contains(true) }), 2 * changes.count < count, changes.count < 5 else { continue }
                let rank = [inside.count(where: { $0 }), size, -start]
                if best.map({ $0.rank.lexicographicallyPrecedes(rank) }) ?? true { best = (rank, changes.map { own.begin + 4 * $0 }) }
            }
        }
        return best?.changes ?? [min(half, tunes.count - 1)]
    }

    /// The tune by bars: where each note begins, and its key; a tied one once.
    private var tunes: [[[Int]]] {
        var held: Int?
        return bars.map { bar in
            var at = 0.0, out: [[Int]] = []
            for n in bar.n {
                let key = n[0] < 0 ? nil : Written(step: n[0], alter: n[1]).key
                if let key, key != held { out.append([Int(at.rounded()), key]) }
                held = n[6] == 1 ? key : nil
                at += n[2] == 0 ? Double(1920 * time[0] / time[1]) : 1920 / Double(n[2]) * (2 - pow(0.5, Double(n[3]))) * Double(n[5]) / Double(n[4])
            }
            return out
        }
    }

    /// The same music in a metre that the styles have (`Style.counted`): two bars of 2/4 as one of 4/4, a bar of 6/4 or 12/8 as two of 3/4 or 6/8.
    var counted: Tune.Extract {
        let other = Style.counted(time), from = 1920 * time[0] / time[1], to = 1920 * other[0] / other[1]
        guard from != to else { return self }
        if from < to {
            // An upbeat stays before the first beat. What is missing at the end is a rest.
            let rest = Tune.Bar(n: [[-1, 0, 2, 0, 1, 1, 0]], c: []), early = bars[0].c.first?.tick == 0 ? [] : [rest], late = (early.count + bars.count) % 2 == 1 ? [rest] : []
            let all = early + bars + late
            let joined = stride(from: 0, to: all.count, by: 2).map { bar in Tune.Bar(n: all[bar].n + all[bar + 1].n, c: all[bar].c + all[bar + 1].c.map { $0.moved(to: $0.tick + from) }) }
            return Tune.Extract(time: other, sharps: sharps, bars: joined, level: level, number: number, swing: swing?.map { [$0[0] == 0 ? 0 : $0[0] + early.count * from, $0[1]] })
        }
        let halves = bars.flatMap { bar -> [Tune.Bar] in
            var at = 0, parts: [[[Int]]] = [[], []]
            for n in bar.n {
                let end = at + Int(Sheet.Length(type: n[2], dots: n[3], actual: n[4], normal: n[5]).ticks.rounded())
                if at < to, end > to {
                    // A note over the middle is two, tied.
                    for (part, ticks) in [(0, to - at), (1, end - to)] {
                        var left = ticks
                        while left >= 30 {
                            let own = Sheet.Length.filling(left)
                            left -= Int(own.plain)
                            parts[part].append([n[0], n[1], own.type, own.dots, 1, 1, n[0] < 0 ? 0 : part == 1 && left < 30 ? n[6] : 1])
                        }
                    }
                } else { parts[at < to ? 0 : 1].append(n) }
                at = end
            }
            return [0, 1].map { part in Tune.Bar(n: parts[part], c: bar.c.filter { $0.tick / to == part }.map { $0.moved(to: $0.tick - part * to) }) }
        }
        return Tune.Extract(time: other, sharps: sharps, bars: halves, level: level, number: number, swing: swing)
    }

    /// The same bars several times, each time after two bars of rest, swung or not.
    func rounds(_ swung: [Bool]) -> Tune.Extract {
        // A rest for the whole bar in its metre.
        let whole = 1920 * time[0] / time[1], rest = Tune.Bar(n: [[-1, 0, whole == 1920 ? 1 : 2, whole == 1440 ? 1 : 0, 1, 1, 0]], c: [])
        return Tune.Extract(time: time, sharps: sharps, bars: swung.flatMap { _ in [rest, rest] + bars }, level: level, number: number,
                            swing: swung.indices.filter { $0 == 0 ? swung[0] : swung[$0] != swung[$0 - 1] }.map { [$0 * (bars.count + 2) * whole, swung[$0] ? 8 : 0] })
    }
}

extension Tune {
    /// As hard as its parts are on the average.
    var level: Double { extracts.map(\.level).reduce(0, +) / Double(max(1, extracts.count)) }
}
