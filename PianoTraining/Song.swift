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
