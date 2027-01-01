import Foundation

/// The level of a piece from its notes, for one that nobody graded once its score is there: what the hands have to do, counted, and small trees that learned from graded pieces what that means. scripts/levels/notes makes the numbers.
struct LevelNotes: Decodable {
    /// The names of what is counted, in the order of the trees; other ones than here and the file is not used.
    let names: [String]
    let start: Double
    /// Each tree: rows of [what is counted, up to, row if so, row if not], or of one number, what the tree adds.
    let trees: [[[Double]]]
    /// So far to both sides two of three pieces lie; and how much the notes count beside the guess by the title.
    let wide: Double, share: Double

    /// One hand's strokes: what begins together.
    private struct Stroke { var on: Double, low: Int, high: Int, count: Int; var middle: Double { Double(low + high) / 2 } }

    private static func strokes(_ notes: [Sheet.Sounding]) -> [Stroke] {
        notes.sorted { ($0.on, $0.key) < ($1.on, $1.key) }.reduce(into: []) { all, one in
            if let last = all.last, one.on - last.on < 0.02 { all[all.count - 1] = Stroke(on: last.on, low: min(last.low, one.key), high: max(last.high, one.key), count: last.count + 1) } else { all.append(Stroke(on: one.on, low: one.key, high: one.key, count: 1)) }
        }
    }
    /// The value below which such a share of them lies.
    private static func part(_ share: Double, _ all: [Double]) -> Double { let own = all.sorted(); return own.isEmpty ? 0 : own[min(own.count - 1, Int(share * Double(own.count)))] }
    private static func mean(_ all: [Double]) -> Double { all.isEmpty ? 0 : all.reduce(0, +) / Double(all.count) }
    /// How many begin in the seconds after each of them.
    private static func rate(_ times: [Double], _ seconds: Double) -> [Double] {
        var end = 0
        return times.indices.map { from in while end < times.count, times[end] < times[from] + seconds { end += 1 }; return Double(end - from) / seconds }
    }
    private static func spread(_ all: [Int]) -> Double { Dictionary(all.map { ($0, 1.0) }, uniquingKeysWith: +).values.reduce(0) { let share = $1 / Double(all.count); return $0 - share * log2(share) } }

    /// What is counted, each bar once and 100 quarters a minute: a scan seldom tells the tempo, and with it nothing got better.
    static func counts(_ sheet: Sheet) -> [String: Double]? {
        let hands = (0...1).map { sheet.sounding(tempo: 100, staff: $0, .plain) }, all = (hands[0] + hands[1]).sorted { $0.on < $1.on }
        guard all.count >= 24, let end = all.map(\.off).max() else { return nil }
        var out: [String: Double] = [:], both: [[String: Double]] = []
        let strokes = hands.map(strokes)
        for hand in 0...1 {
            let own = strokes[hand], notes = hands[hand], wide = own.filter { $0.count > 1 }.map { Double($0.high - $0.low) }
            let steps = zip(own, own.dropFirst()).map { (far: abs($1.middle - $0.middle), time: max(0.05, $1.on - $0.on)) }
            var f: [String: Double] = [:]
            f["size"] = mean(own.map { Double($0.count) })
            f["three"] = mean(own.map { $0.count > 2 ? 1 : 0 })
            f["span"] = part(0.9, wide)
            f["octaves"] = mean(own.map { $0.high - $0.low >= 12 ? 1 : 0 })
            f["move"] = mean(steps.map(\.far))
            f["move90"] = part(0.9, steps.map(\.far))
            f["speed90"] = part(0.9, steps.map { $0.far / $0.time })
            f["leaps"] = mean(steps.map { $0.far > 7 ? 1 : 0 })
            f["strokes50"] = part(0.5, rate(own.map(\.on), 2))
            f["strokes90"] = part(0.9, rate(own.map(\.on), 2))
            f["notes90"] = part(0.9, rate(notes.map(\.on).sorted(), 4))
            f["repeats"] = mean(zip(own, own.dropFirst()).map { $0.low == $1.low && $0.high == $1.high ? 1 : 0 })
            f["range"] = notes.isEmpty ? 0 : Double(notes.map(\.key).max()! - notes.map(\.key).min()!)
            f["keys"] = Double(Set(notes.map(\.key)).count)
            // More than one voice in the hand: keys that are still held when others begin.
            var held = 0
            for (place, one) in notes.enumerated() where notes[max(0, place - 12)..<place].contains(where: { $0.on < one.on - 0.02 && $0.off > one.on + 0.05 }) { held += 1 }
            f["held"] = notes.isEmpty ? 0 : Double(held) / Double(notes.count)
            both.append(f)
        }
        for (name, right) in both[0] {
            let left = both[1][name]!
            (out["right " + name], out["left " + name], out["most " + name], out["least " + name]) = (right, left, max(right, left), min(right, left))
        }
        let times = Set(all.map { Int(($0.on * 50).rounded()) }), keys = sheet.bars.indices.map { sheet.sharps(at: $0) }
        out["notes"] = Foundation.log(Double(all.count))
        out["seconds"] = Foundation.log(max(1, end))
        out["density"] = Double(all.count) / max(1, end)
        out["dense90"] = part(0.9, rate(all.map(\.on), 2))
        out["together"] = Double(strokes[0].count + strokes[1].count) / Double(max(1, times.count))
        out["left share"] = Double(hands[1].count) / Double(all.count)
        out["black"] = mean(all.map { [1, 3, 6, 8, 10].contains($0.key % 12) ? 1 : 0 })
        out["signs"] = mean(keys.map { Double(abs($0)) })
        out["keys used"] = spread(all.map { $0.key % 12 })
        out["keys"] = Double(Set(all.map(\.key)).count)
        out["high"] = part(0.98, all.map { Double($0.key) })
        out["low"] = part(0.02, all.map { Double($0.key) })
        let on = times.sorted()
        out["rhythm"] = spread(zip(on, on.dropFirst()).map { min(200, $1 - $0) })
        let events = sheet.bars.flatMap { $0.voices.flatMap(\.events) }, sounding = events.filter { !$0.pitches.isEmpty }, written = Double(max(1, sounding.count))
        out["tuplets"] = Double(sounding.count { $0.length.isTuplet }) / written
        out["ornaments"] = Double(sounding.count { event in event.isGrace || event.marks.contains { $0.contains("trill") || $0.contains("mordent") || $0.contains("turn") || $0.contains("tremolo") } }) / written
        // A sharp, a flat or a natural that the key does not have.
        var strange = 0, pitches = 0
        for (bar, own) in sheet.bars.enumerated() {
            let sharps = keys[bar], order = sharps < 0 ? [6, 2, 5, 1, 4, 0, 3] : [3, 0, 4, 1, 5, 2, 6], signed = Set(order.prefix(abs(sharps)))
            for pitch in own.voices.flatMap(\.events).flatMap(\.pitches) { pitches += 1; if pitch.alter != (signed.contains((pitch.step % 7 + 7) % 7) ? sharps.signum() : 0) { strange += 1 } }
        }
        out["strange"] = Double(strange) / Double(max(1, pitches))
        return out
    }

    /// `title`: the guess from the composer and the title.
    func guess(_ sheet: Sheet, beside title: Guess) -> Guess? {
        guard let level = level(sheet) else { return nil }
        let both = share * level + (1 - share) * title.level
        return Guess(level: both, span: [both - wide, both + wide].map { min(12, max(0, Int($0.rounded()))) })
    }

    func level(_ sheet: Sheet) -> Double? {
        guard let counts = Self.counts(sheet) else { return nil }
        let own = names.compactMap { counts[$0] }
        guard own.count == names.count else { return nil }
        var level = start
        for tree in trees {
            var row = tree[0]
            while row.count == 4 { row = tree[Int(own[Int(row[0])] <= row[1] ? row[2] : row[3])] }
            level += row[0]
        }
        return min(11, max(0.1, level))
    }
}
