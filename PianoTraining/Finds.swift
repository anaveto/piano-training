import Foundation

/// What makes a passage hard to play, by name, and the exercise of Technique that trains it.
struct Find: Hashable, Identifiable {
    let name: String
    /// Nothing where Technique has none.
    var material: String?, form: Drill.Form?
    /// How often each note is struck there.
    var repeats = 1
    /// Of Rhythm: what the hands play against each other.
    var ratio: Ratio?
    var id: String { name }
}

extension Sheet {
    /// `staves`: of one hand only; without what both do together.
    func finds(_ range: Range<Int>, staves: ClosedRange<Int> = 0...1) -> [Find] {
        var out: [Find] = []
        func add(_ find: Find) { if !out.contains(where: { $0.name == find.name && $0.material == find.material && $0.form == find.form && $0.repeats == find.repeats }) { out.append(find) } }
        let minor = isMinor
        for staff in staves {
            // What one hand plays, moment by moment.
            var moments: [(tick: Int, keys: [Int], steps: [Int])] = [], begun = 0, lasting: [(key: Int, from: Int, to: Int)] = []
            for bar in range {
                let whole = ticks(of: bar)
                var own: [Int: [Pitch]] = [:]
                for voice in bars[bar].voices {
                    for (event, start) in zip(voice.events, Self.starts(voice.events, bar: whole)) where !event.isGrace {
                        let pitches = event.pitches.filter { ($0.isAcross ? 1 - voice.staff : voice.staff) == staff }
                        if !pitches.isEmpty { own[start, default: []] += pitches }
                        lasting += pitches.map { ($0.key, begun + start, begun + start + Int(event.length.ticks)) }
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

/// Two keys an octave apart, then the next two; not one octave after the other in one direction.
            func isBroken(_ i: Int) -> Bool {
                guard let now = step(i) else { return false }
                let before = i > 1 ? step(i - 1) ?? 0 : 0
                if abs(now) == 12 { return before != now }
                return abs(before) == 12 && now * before < 0 && i + 1 < moments.count && abs(step(i + 1) ?? 0) == 12
            }
            let brokenOctaves = !rows(6, isBroken).isEmpty
            if brokenOctaves { add(Find(name: "Broken octaves", material: minor ? "harmonic" : "major", form: .brokenOctaves)) }
            func isOctave(_ i: Int) -> Bool { moments[i].keys.count == 2 && moments[i].keys[1] - moments[i].keys[0] == 12 }
            if !rows(3, { isOctave($0) && isOctave($0 - 1) && moments[$0].keys != moments[$0 - 1].keys }).isEmpty { add(Find(name: "Octaves", material: minor ? "harmonic" : "major", form: .octaves)) }
            /// An octave over a key between its two that the hand holds from before.
            func isOverHeld(_ i: Int) -> Bool {
                let now = moments[i]
                guard let low = now.keys.first(where: { now.keys.contains($0 + 12) }) else { return false }
                return lasting.contains { $0.from < now.tick && $0.to > now.tick && low < $0.key && $0.key < low + 12 && !now.keys.contains($0.key) }
            }
            if !rows(3, isOverHeld).isEmpty { add(Find(name: "Octaves with held notes inside", material: minor ? "harmonic" : "major", form: .heldOctaves)) }
            if !rows(3, { moments[$0].keys.count > 2 && moments[$0 - 1].keys.count > 2 }).isEmpty { add(Find(name: "Block chords", material: minor ? "m" : "M", form: .solid)) }

            /// Two keys at once, so many letters apart, that move.
            func isDouble(_ i: Int, _ apart: Int) -> Bool { [i - 1, i].allSatisfy { moments[$0].steps.count == 2 && moments[$0].steps[1] - moments[$0].steps[0] == apart } && moments[i].keys != moments[i - 1].keys }
            /// The same again after two moments, and something else between.
            func isBack(_ i: Int) -> Bool { i < 2 || moments[i].keys == moments[i - 2].keys && moments[i].keys != moments[i - 1].keys }
            for row in rows(6, isBack) {
                let two = [moments[row.lowerBound], moments[row.lowerBound + 1]].sorted { $0.keys[0] < $1.keys[0] }, apart = two[1].keys[0] - two[0].keys[0]
                guard moments[row.lowerBound].keys != moments[row.lowerBound + 1].keys, moments[row.lowerBound + 1].tick - moments[row.lowerBound].tick <= 240 else { continue }
                if two.allSatisfy({ $0.keys.count == 1 }), apart < 3 { add(Find(name: "Trill", material: "major", form: .trills)) } else if two.allSatisfy({ $0.steps.count == 2 && $0.steps[1] - $0.steps[0] == 2 }), apart < 3 {
                    add(Find(name: "Trill in thirds", material: minor ? "harmonic" : "major", form: .doubleTrills))
                } else if apart > 2, two[0].keys.last! <= two[1].keys[0] { add(Find(name: "Tremolo", material: minor ? "m" : "M", form: .tremolo)) }
            }
            if !rows(3, { isDouble($0, 2) }).isEmpty { add(Find(name: "Thirds in one hand", material: minor ? "harmonic" : "major", form: .thirds)) }
            if !rows(3, { isDouble($0, 5) }).isEmpty { add(Find(name: "Sixths in one hand", material: minor ? "harmonic" : "major", form: .sixths)) }
            if !rows(4, { step($0) == 0 && moments[$0].tick - moments[$0 - 1].tick <= 240 }).isEmpty { add(Find(name: "Repeated notes", material: minor ? "harmonic" : "major", form: .run, repeats: 4)) }
            if staff == 1, moments.count > 7 {
                // Low, high, middle, high; and root, fifth, tenth.
                let four = stride(from: 0, to: moments.count - 3, by: 1).compactMap { first -> [Int]? in
                    let own = (first..<first + 4).compactMap { single[$0] }
                    return own.count == 4 && moments[first].tick % 480 == 0 && moments[first + 3].tick - moments[first].tick <= 720 ? own : nil
                }
                if four.filter({ $0[1] == $0[3] && $0[0] < $0[2] && $0[2] < $0[1] && $0[1] - $0[0] <= 12 }).count > 1 { add(Find(name: "Alberti bass", material: minor ? "cadenceMinor" : "cadence", form: .alberti)) }
                if four.filter({ $0[1] - $0[0] == 7 && (15...16).contains($0[2] - $0[0]) }).count > 1 { add(Find(name: "Broken tenths", material: minor ? "cadenceMinor" : "cadence", form: .tenths)) }
            }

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
                    add(turns * 3 >= own.count ? Find(name: "Broken chords", material: chord.material, form: .broken) : Find(name: "Arpeggio", material: chord.material, form: .run))
                    break
                }
            }
            if !brokenOctaves, zip(moments, moments.dropFirst()).contains(where: { a, b in b.tick - a.tick <= 960 && min(abs(b.keys.first! - a.keys.first!), abs(b.keys.last! - a.keys.last!)) > 12 }) { add(Find(name: "Leaps", material: "major", form: .leaps)) }
        }
        guard staves.count == 2 else { return out }
        // Two hands, or voices, that divide a beat differently.
        for bar in range {
            let whole = ticks(of: bar)
            let hands = bars[bar].voices.map(\.staff), parts = bars[bar].voices.map { voice in Set(zip(voice.events, Self.starts(voice.events, bar: whole)).filter { !$0.0.isGrace && !$0.0.pitches.isEmpty }.map(\.1)) }
            for beat in stride(from: 0, to: whole, by: 480) {
                let inside = parts.map { $0.filter { $0 > beat && $0 < beat + 480 }.map { $0 - beat } }
                let three = inside.indices.filter { voice in inside[voice].contains { abs($0 - 160) < 3 } && inside[voice].contains { abs($0 - 320) < 3 } }
                for (many, other) in [(2, inside.indices.filter { inside[$0] == [240] }), (4, inside.indices.filter { inside[$0].contains(120) && inside[$0].contains(360) })] where !three.isEmpty && !other.isEmpty {
                    let isLeft = three.allSatisfy { hands[$0] == 1 } && other.contains { hands[$0] == 0 }
                    add(Find(name: "3 against \(many)", ratio: isLeft ? Ratio(right: many, left: 3) : Ratio(right: 3, left: many)))
                }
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
