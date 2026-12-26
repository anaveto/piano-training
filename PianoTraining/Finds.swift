import Foundation

/// What makes a passage hard to play, by name, and the exercise of Technique that trains it.
struct Find: Hashable, Identifiable {
    let name: String
    /// Nothing where Technique has none.
    var material: String?, form: Drill.Form?
    var id: String { name }
}

extension Sheet {
    func finds(_ range: Range<Int>) -> [Find] {
        var out: [Find] = []
        func add(_ find: Find) { if !out.contains(find) { out.append(find) } }
        let minor = isMinor
        for staff in 0...1 {
            // What one hand plays, moment by moment.
            var moments: [(tick: Int, keys: [Int], steps: [Int])] = [], begun = 0
            for bar in range {
                let whole = ticks(of: bar)
                var own: [Int: [Pitch]] = [:]
                for voice in bars[bar].voices {
                    for (event, start) in zip(voice.events, Self.starts(voice.events, bar: whole)) where !event.isGrace {
                        let pitches = event.pitches.filter { ($0.isAcross ? 1 - voice.staff : voice.staff) == staff }
                        if !pitches.isEmpty { own[start, default: []] += pitches }
                    }
                }
                moments += own.sorted { $0.key < $1.key }.map { tick, pitches in
                    let sorted = pitches.sorted { $0.key < $1.key }
                    return (begun + tick, sorted.map(\.key), sorted.map(\.step))
                }
                begun += whole
            }
            /// Neighbours for which something holds, as many in a row as there are.
            func rows(_ least: Int, _ holds: (Int) -> Bool) -> [Range<Int>] {
                var out: [Range<Int>] = [], first = 0
                while first < moments.count {
                    var end = first + 1
                    while end < moments.count, holds(end) { end += 1 }
                    if end - first >= least { out.append(first..<end) }
                    first = end
                }
                return out
            }
            let single = moments.map { $0.keys.count == 1 ? $0.keys[0] : nil }
            func step(_ i: Int) -> Int? { i > 0 ? single[i].flatMap { a in single[i - 1].map { a - $0 } } : nil }

            if !rows(4, { abs(step($0) ?? 0) == 12 && ($0 < 2 || step($0 - 1) == nil || abs(step($0 - 1)!) < 12 || step($0)! * step($0 - 1)! < 0) }).isEmpty { add(Find(name: "Broken octaves", material: minor ? "harmonic" : "major", form: .brokenOctaves)) }
            func isOctave(_ i: Int) -> Bool { moments[i].keys.count == 2 && moments[i].keys[1] - moments[i].keys[0] == 12 }
            if !rows(3, { isOctave($0) && isOctave($0 - 1) && moments[$0].keys != moments[$0 - 1].keys }).isEmpty { add(Find(name: "Octaves", material: minor ? "harmonic" : "major", form: .octaves)) }
            if !rows(3, { moments[$0].keys.count > 2 && moments[$0 - 1].keys.count > 2 }).isEmpty { add(Find(name: "Block chords", material: minor ? "m" : "M", form: .solid)) }

            // Stepwise in one direction.
            func isScale(_ i: Int) -> Bool {
                guard let now = step(i), (1...2).contains(abs(now)) else { return false }
                guard i > 1, let before = step(i - 1), (1...2).contains(abs(before)) else { return true }
                return now * before > 0
            }
            for row in rows(5, isScale) {
                let keys = row.compactMap { single[$0] }, sizes = zip(keys, keys.dropFirst()).map { abs($1 - $0) }
                if sizes.allSatisfy({ $0 == 1 }) { add(Find(name: "Chromatic run", material: "chromatic", form: .run)) } else if sizes.allSatisfy({ $0 == 2 }), sizes.count > 4 {
                    add(Find(name: "Whole-tone run", material: "wholeTone", form: .run))
                } else {
                    add(Find(name: "Scale run", material: minor ? "harmonic" : "major", form: .run))
                    if row.count > 5 { add(Find(name: "Thumb under and hand over", material: minor ? "harmonic" : "major", form: .run)) }
                }
            }
            // The tones of one chord, one after the other: in one direction an arpeggio, else a broken chord.
            func isLeap(_ i: Int) -> Bool { step(i).map { (3...9).contains(abs($0)) } ?? false }
            for row in rows(4, isLeap) {
                let keys = row.compactMap { single[$0] }
                for first in stride(from: 0, to: keys.count - 3, by: 1) {
                    var end = first + 4
                    guard let chord = Self.chord(Array(keys[first..<end])) else { continue }
                    while end < keys.count, chord.tones.contains(keys[end] % 12) { end += 1 }
                    let own = keys[first..<end], turns = zip(zip(own, own.dropFirst()), own.dropFirst(2)).filter { ($0.0.1 - $0.0.0) * ($0.1 - $0.0.1) < 0 }.count
                    if turns == 0 { add(Find(name: "Arpeggio", material: chord.material, form: .run)) } else if turns * 3 >= own.count { add(Find(name: "Broken chords", material: chord.material, form: .broken)) }
                    break
                }
            }
            if zip(moments, moments.dropFirst()).contains(where: { a, b in b.tick - a.tick <= 960 && min(abs(b.keys.first! - a.keys.first!), abs(b.keys.last! - a.keys.last!)) > 12 }) { add(Find(name: "Leaps")) }
        }
        // Two hands, or voices, that divide a beat differently.
        for bar in range {
            let whole = ticks(of: bar)
            let parts = bars[bar].voices.map { voice in Set(zip(voice.events, Self.starts(voice.events, bar: whole)).filter { !$0.0.isGrace && !$0.0.pitches.isEmpty }.map(\.1)) }
            for beat in stride(from: 0, to: whole, by: 480) {
                let inside = parts.map { $0.filter { $0 > beat && $0 < beat + 480 }.map { $0 - beat } }
                let three = inside.contains { $0.contains { abs($0 - 160) < 3 } && $0.contains { abs($0 - 320) < 3 } }
                if three, inside.contains(where: { $0 == [240] }) { add(Find(name: "3 against 2")) }
                if three, inside.contains(where: { $0.contains(120) && $0.contains(360) }) { add(Find(name: "3 against 4")) }
            }
        }
        return out
    }

    /// The triad or seventh chord that four tones belong to.
    private static func chord(_ keys: [Int]) -> (material: String, tones: Set<Int>)? {
        let tones = Set(keys.map { $0 % 12 })
        guard tones.count > 2 else { return nil }
        for (name, steps) in [("M", [0, 4, 7]), ("m", [0, 3, 7]), ("dim", [0, 3, 6]), ("aug", [0, 4, 8]), ("7", [0, 4, 7, 10]), ("dim7", [0, 3, 6, 9]), ("m7", [0, 3, 7, 10]), ("maj7", [0, 4, 7, 11]), ("m7b5", [0, 3, 6, 10])] {
            for root in 0..<12 {
                let own = Set(steps.map { (root + $0) % 12 })
                if tones.isSubset(of: own) { return (name, own) }
            }
        }
        return nil
    }
}
