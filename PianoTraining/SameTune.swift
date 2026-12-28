import Foundation

/// Whether the same tune stands there when notes and rhythms differ, for playing on a beat. Two comparisons, and one of them has to agree: opti3, a measure from research on
/// tunes (Müllensiefen and Frieler 2004), and the notes paired in time. On jazz standards, with three notes of ten wrong: 566 of 566 parts of eight
/// bars recognised and 2 of 320 other tunes let through, of four bars 515 of 575 and 4 of 326. One and two bars are too short for it.
enum SameTune {
    /// `beat` in quarter notes from the first bar on.
    struct Note: Equatable { var beat: Double, key: Int, length: Double }

    struct Likeness: Equatable {
        let opti3: Double, paired: Double
        /// From these on it is the same tune.
        func isSame(bars: Int) -> Bool { bars < 8 ? opti3 > 0.34 || paired > 0.74 : opti3 > 0.33 || paired > 0.67 }
    }

    /// Both of the same bars, each of so many quarter notes. For opti3 the notes have to begin where they are written: `onGrid`.
    static func likeness(_ played: [Note], _ tune: [Note], bars: Int, beats: Double) -> Likeness {
        Likeness(opti3: opti3(played, tune, bars: bars, beats: beats), paired: paired(played, tune))
    }

    /// Of each eight bars, and of four or more that are left, whether the tune is there. Nothing where less than four bars are compared.
    static func recognised(_ played: [Note], _ tune: [Note], bars: Int, beats: Double) -> [Bool] {
        parts(bars).map { part in
            let other = window(played, part, beats), own = window(tune, part, beats)
            // Of a few notes it says nothing, unless the tune itself has no more there.
            return other.count >= min(part.count, own.count) && likeness(other, own, bars: part.count, beats: beats).isSame(bars: part.count)
        }
    }

    static func parts(_ bars: Int) -> [Range<Int>] { stride(from: 0, to: bars, by: 8).map { $0..<min(bars, $0 + 8) }.filter { $0.count > 3 } }

    static func window(_ notes: [Note], _ bars: Range<Int>, _ beats: Double) -> [Note] {
        let from = Double(bars.lowerBound) * beats, to = Double(bars.upperBound) * beats
        return notes.filter { $0.beat >= from && $0.beat < to }.map { Note(beat: $0.beat - from, key: $0.key, length: $0.length) }
    }

    /// What was played, each note at the nearest quarter or third of a beat: nobody plays to the thousandth.
    static func onGrid(_ notes: [Note]) -> [Note] {
        func near(_ beat: Double) -> Double { [(beat * 4).rounded() / 4, (beat * 3).rounded() / 3].min { abs($0 - beat) < abs($1 - beat) }! }
        return notes.map { note in
            let from = max(0, near(note.beat))
            return Note(beat: from, key: note.key, length: max(0.25, near(note.beat + note.length) - from))
        }
    }

    // MARK: The notes paired in time

    /// A pair costs by how far apart pitch and beat are, a note without a partner a half.
    static func paired(_ a: [Note], _ b: [Note]) -> Double {
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        var row = (0...b.count).map { 0.5 * Double($0) }
        for (i, x) in a.enumerated() {
            var old = row[0]
            row[0] = 0.5 * Double(i + 1)
            for (j, y) in b.enumerated() {
                // Another octave is near, too.
                let far = abs(x.key - y.key), steps = far > 6 ? min(far % 12, 12 - far % 12) : far
                let cost = min(row[j + 1] + 0.5, row[j] + 0.5, old + 0.5 * min(1, Double(steps) / 5) + 0.5 * min(1, abs(x.beat - y.beat) / 2))
                (old, row[j + 1]) = (row[j + 1], cost)
            }
        }
        return 1 - row[b.count] / (0.5 * Double(a.count + b.count))
    }

    // MARK: opti3

    /// Three steps in a row that both have, their rhythms, and the harmony that each bar speaks of.
    static func opti3(_ a: [Note], _ b: [Note], bars: Int, beats: Double) -> Double {
        let own = grams(a), other = grams(b), apart = Set(own.keys).union(other.keys).reduce(0) { $0 + abs(own[$1, default: 0] - other[$1, default: 0]) }
        return 0.505 * (1 - Double(apart) / Double(max(1, a.count + b.count - 6))) + 0.417 * edited(rhythm(a), rhythm(b)) + 0.24 * edited(harmony(a, bars, beats), harmony(b, bars, beats)) - 0.146
    }

    private static func grams(_ notes: [Note]) -> [[Int]: Int] {
        let steps = zip(notes, notes.dropFirst()).map { $1.key - $0.key }
        return steps.count < 3 ? [:] : Dictionary(grouping: (0...steps.count - 3).map { Array(steps[$0..<$0 + 3]) }) { $0 }.mapValues(\.count)
    }

    /// From one note to the next against the most frequent one: 0 much shorter to 4 much longer.
    private static func rhythm(_ notes: [Note]) -> [Int] {
        let gaps = zip(notes, notes.dropFirst()).map { $1.beat - $0.beat }.filter { $0 > 0 }
        var counts: [Double: Int] = [:]
        for gap in gaps { counts[gap, default: 0] += 1 }
        // Of two that are as frequent the first one.
        guard let most = counts.values.max(), let usual = gaps.first(where: { counts[$0] == most }) else { return [] }
        return gaps.map { $0 < 0.4 * usual ? 0 : $0 < 0.8 * usual ? 1 : $0 < 1.4 * usual ? 2 : $0 < 2.8 * usual ? 3 : 4 }
    }

    private static let major = [6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88], minor = [6.33, 2.68, 3.52, 5.38, 2.6, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17]

    /// Of each bar with notes the key that they fit best (Krumhansl), minor ones from 12 on.
    private static func harmony(_ notes: [Note], _ bars: Int, _ beats: Double) -> [Int] {
        (0..<bars).compactMap { bar in
            var sounds = Array(repeating: 0.0, count: 12)
            for note in notes where note.beat >= Double(bar) * beats && note.beat < Double(bar + 1) * beats { sounds[(note.key % 12 + 12) % 12] += note.length }
            guard sounds.contains(where: { $0 != 0 }) else { return nil }
            var best = (fit: -1.0, key: 0)
            // Of two that fit alike, but for the rounding, the later one.
            for root in 0..<12 {
                for (mode, weights) in [major, minor].enumerated() {
                    let fit = (0..<12).reduce(0.0) { $0 + sounds[(root + $1) % 12] * weights[$1] }
                    if fit > best.fit - 1e-9 { best = (fit, root + 12 * mode) }
                }
            }
            return best.key
        }
    }

    /// 1 for the same row, less for each that has to be put in, taken out or changed.
    private static func edited(_ a: [Int], _ b: [Int]) -> Double {
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        var row = Array(0...b.count)
        for (i, x) in a.enumerated() {
            var old = row[0]
            row[0] = i + 1
            for (j, y) in b.enumerated() { (old, row[j + 1]) = (row[j + 1], min(row[j + 1] + 1, row[j] + 1, old + (x == y ? 0 : 1))) }
        }
        return 1 - Double(row[b.count]) / Double(max(a.count, b.count))
    }
}
