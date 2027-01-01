import Foundation

/// A place where two playings are shaped differently. It says what differs, never which one is better.
struct Difference: Identifiable, Equatable {
    /// Bars of the sheet, from 0.
    let bars: Range<Int>
    let side: Shaping.Side
    /// The first playing against the second, both seen from their own middle: above 0 faster, louder, longer, or with the tune more in front.
    let amount: Double
    var id: String { "\(bars.lowerBound)-\(bars.upperBound)-\(side.rawValue)" }

    /// What a recording that was written down is wrong by in one bar of 200, for length in one of 50, measured on 54 recordings with known keys: tempo and length in powers of two, loudness and tune in steps of 127.
    /// Two pianists differ by more in about one bar of ten (tools/check-alike.swift).
    static let least: [Shaping.Side: Double] = [.tempo: 0.2, .loudness: 16, .length: 1.1, .tune: 16]

    /// Where one of the two lacks a note, the other's does not count either: loudness, length and the top voice are taken from the same notes.
    static func find(_ a: Take, _ b: Take, on ground: Ground) -> [Difference] { find(a.shape(beside: b, on: ground), b.shape(beside: a, on: ground), bars: ground.bars) }

    /// How far two playings differ in each bar. The tempo goes by the time of the whole bar: a beat that is laid wrongly makes the one beside it wrong the other way.
    /// A bar of which half the beats or more were left out says nothing: there the tempo is wrong by nine times as much, measured on the 54 recordings.
    static func byBar(_ side: Shaping.Side, _ a: Shaping, _ b: Shaping, bars beats: [Int]) -> [Int: Double] {
        var sums: [Int: (a: Double, b: Double, count: Double)] = [:], missed: [Int: Double] = [:]
        for beat in beats.indices {
            if a.missed.contains(beat) || b.missed.contains(beat) { missed[beats[beat], default: 0] += 1; continue }
            guard let x = a.off(side, beat), let y = b.off(side, beat) else { continue }
            let old = sums[beats[beat]] ?? (0, 0, 0), new = side == .tempo ? (exp2(-x), exp2(-y)) : (x, y)
            sums[beats[beat]] = (old.a + new.0, old.b + new.1, old.count + 1)
        }
        return sums.filter { $0.value.count > missed[$0.key] ?? 0 }.mapValues { side == .tempo ? log2($0.b / $0.a) : ($0.a - $0.b) / $0.count }
    }

    /// The bars that `byBar` leaves out: half their beats or more were not found in one of the two.
    static func silent(_ a: Shaping, _ b: Shaping, bars beats: [Int]) -> Set<Int> {
        var missed: [Int: Int] = [:], found: [Int: Int] = [:]
        for beat in beats.indices {
            if a.missed.contains(beat) || b.missed.contains(beat) { missed[beats[beat], default: 0] += 1 } else if a.off(.tempo, beat) != nil, b.off(.tempo, beat) != nil { found[beats[beat], default: 0] += 1 }
        }
        return Set(missed.filter { $0.value >= found[$0.key] ?? 0 }.keys)
    }

    /// All places that differ, the largest first; bars next to each other that differ in the same way are one. `beats`: the bar of each beat.
    static func find(_ a: Shaping, _ b: Shaping, bars beats: [Int]) -> [Difference] {
        var all: [Difference] = []
        for side in Shaping.Side.allCases {
            // The middle of what differs is no difference: one plays the whole passage faster or louder.
            let values = byBar(side, a, b, bars: beats), sorted = values.values.sorted()
            guard !sorted.isEmpty else { continue }
            let middle = sorted[sorted.count / 2], least = least[side]!
            var run: (from: Int, to: Int, sum: Double)?
            func close() { if let one = run { all.append(Difference(bars: one.from..<one.to, side: side, amount: one.sum / Double(one.to - one.from))) }; run = nil }
            for bar in values.keys.sorted() {
                let value = values[bar]! - (values.count > 3 ? middle : 0)
                guard abs(value) > least else { close(); continue }
                if let one = run, one.to == bar, (one.sum > 0) == (value > 0), one.to - one.from < 4 { run = (one.from, bar + 1, one.sum + value) } else { close(); run = (bar, bar + 1, value) }
            }
            close()
        }
        func weight(_ one: Difference) -> Double { abs(one.amount) / least[one.side]! * (1 + 0.25 * Double(one.bars.count - 1)) }
        // One place for each stretch of bars: the side that differs most there.
        var out: [Difference] = []
        for one in all.sorted(by: { weight($0) > weight($1) }) where !out.contains(where: { $0.bars.overlaps(one.bars) && $0.side == one.side }) { out.append(one) }
        return out
    }

    /// "You go faster here than Arrau." `first`, `second`: how the two are named; the user is "you".
    func text(_ first: String, _ second: String) -> String {
        let up = amount > 0, you = first == "You", s = you ? "" : "s", are = you ? "are" : "is"
        let other = second == "You" ? "you" : second
        switch side {
        case .tempo: return "\(first) \(up ? "move\(s) on" : "take\(s) more time") here than \(other)".replacingOccurrences(of: "move on here than", with: "move on more here than").replacingOccurrences(of: "moves on here than", with: "moves on more here than")
        case .loudness: return "\(first) \(are) \(up ? "louder" : "softer") here than \(other)"
        case .length: return "\(first) let\(s) the notes sound \(up ? "longer" : "shorter") than \(other)"
        case .tune: return "\(first) bring\(s) the top voice out \(up ? "more" : "less") than \(other)"
        }
    }
}

/// A piece with its beats, for laying playings on it.
struct Ground {
    let notes: [Sheet.Sounding]
    /// Where each beat begins, in quarter notes, and the end; the bar of each beat; where each bar begins, and the end.
    let beats: [Double], bars: [Int], begins: [Double]
    /// The places in `notes` of what each hand plays, where there are two.
    let hands: [[Int]]

    init(_ sheet: Sheet) {
        // As written, each bar once: the beats below count them so.
        notes = sheet.sounding(tempo: 60, .plain).sorted { ($0.on, $0.key) < ($1.on, $1.key) }
        let all = notes.map { [$0.on, Double($0.key)] }
        hands = [0, 1].map { staff in let own = Set(sheet.sounding(tempo: 60, staff: staff, .plain).map { [$0.on, Double($0.key)] }); return all.indices.filter { own.contains(all[$0]) } }.filter { !$0.isEmpty && $0.count < all.count }
        var beats: [Double] = [], own: [Int] = [], begins: [Double] = [], at = 0
        for bar in sheet.bars.indices {
            let ticks = sheet.ticks(of: bar), time = sheet.time(at: bar)
            // Three eighths make one beat where the metre counts so.
            let beat = max(1, 1920 / time.unit * (time.unit >= 8 && time.beats % 3 == 0 && time.beats > 3 ? 3 : 1))
            begins.append(Double(at) / 480)
            for place in stride(from: 0, to: max(1, ticks), by: beat) { beats.append(Double(at + place) / 480); own.append(bar) }
            at += ticks
        }
        (self.beats, bars, self.begins) = (beats + [Double(at) / 480], own, begins + [Double(at) / 480])
    }

    /// Without a score a recording is its own ground: a solo that is learned from it note for note. One unit is a second, a "bar" four of them.
    init(_ strokes: [Stroke]) {
        notes = strokes.map { Sheet.Sounding(key: $0.key, on: $0.on, off: $0.off, velocity: $0.velocity) }
        let count = max(1, Int(((strokes.last?.on ?? 0) / 4).rounded(.up)))
        beats = (0...count * 8).map { Double($0) / 2 }
        bars = (0..<count * 8).map { $0 / 8 }
        begins = (0...count).map { Double($0 * 4) }
        hands = []
    }

    func bar(at place: Double) -> Int { max(0, (begins.firstIndex { $0 > place + 0.001 } ?? begins.count) - 1) }
}

/// A playing laid on a piece.
struct Take {
    let strokes: [Stroke], laid: Laid, shape: Shaping, lengths: Bool
    /// The places of its notes, where one hand plays alone.
    let hand: [Int]?
    init?(_ strokes: [Stroke], on ground: Ground, lengths: Bool = true) {
        guard let laid = Laid(strokes, on: ground.notes) else { return nil }
        self.init(strokes, laid, ground, lengths: lengths)
    }
    private init(_ strokes: [Stroke], _ laid: Laid, _ ground: Ground, lengths: Bool = true, hand: [Int]? = nil) {
        (self.strokes, self.laid, self.lengths, self.hand) = (strokes, laid, lengths, hand)
        shape = Shaping(laid, strokes, on: ground.notes, beats: ground.beats, lengths: lengths, hand: hand)
    }
    /// The user's own playing: of both hands, or of one alone where hardly any note of the other was struck.
    static func own(_ strokes: [Stroke], on ground: Ground) -> Take? {
        let both = Laid(strokes, on: ground.notes)
        if let both, both.share >= 0.7 { return Take(strokes, both, ground) }
        let one = ground.hands.compactMap { hand in Laid(strokes, on: hand.map { ground.notes[$0] }).map { (laid: $0.among(hand), hand: hand) } }.max { $0.laid.pairs.count < $1.laid.pairs.count }
        if let one, one.laid.share > both?.share ?? 0, Double(one.laid.pairs.count) > 0.9 * Double(both?.pairs.count ?? 0) { return Take(strokes, one.laid, ground, hand: one.hand) }
        return both.map { Take(strokes, $0, ground) }
    }
    func shape(beside other: Take, on ground: Ground) -> Shaping { Shaping(laid, strokes, on: ground.notes, beats: ground.beats, lengths: lengths, common: Set(other.laid.pairs.map(\.note)), hand: hand) }
    /// The bars that were played, those at the ends when at least their second half was.
    func bars(_ ground: Ground) -> Range<Int> { let a = ground.bar(at: laid.range.lowerBound), b = ground.bar(at: laid.range.upperBound); return a..<b + 1 }

    /// The strokes of these bars, from second 0 on, a touch of what sounds before left out.
    func passage(_ bars: Range<Int>, _ ground: Ground) -> (strokes: [Sheet.Sounding], from: Double, to: Double) {
        let from = laid.time(at: ground.begins[bars.lowerBound]), last = min(ground.begins[bars.upperBound], laid.range.upperBound), to = max(from + 0.5, laid.time(at: last) + (ground.begins[bars.upperBound] > laid.range.upperBound ? 1.5 : 0))
        let own = strokes.filter { $0.on > from - 0.08 && $0.on < to - 0.03 }
        return (own.map { Sheet.Sounding(key: $0.key, on: max(0, $0.on - from + 0.08), off: min($0.off, to + 0.6) - from + 0.08, velocity: $0.velocity) }, from, to)
    }
}
