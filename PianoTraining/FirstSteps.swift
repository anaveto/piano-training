import Foundation

/// Pieces of four bars for those who begin to read, easier than the easiest extracts: first one hand that stays in its place, a finger
/// for each of five notes, then the hands in turns, at last both. The same number gives the same piece.
struct FirstSteps: Equatable {
    /// 0 to 1, where the levels of the extracts begin.
    let level: Double, key: MusicKey, seed: Int
    /// Sixteen bars, as the songs for beginners are built: a line, the same again, another one, and the first once more.
    var isWhole = false

    static let style = "First steps"
    static let end = 1.0
    static func isOne(_ id: String) -> Bool { id.hasPrefix("first:") }

    enum Stage: Int, CaseIterable {
        case steps, five, turns, skips, both
        var name: String {
            switch self {
            case .steps: "one hand, three notes"
            case .five: "one hand, five notes"
            case .turns: "one hand after the other"
            case .skips: "one hand after the other, with skips and eighth notes"
            case .both: "both hands"
            }
        }
        /// How many notes of the scale, and how far from one to the next.
        var notes: Int { self == .steps ? 3 : 5 }
        var most: Int { self == .skips || self == .both ? 2 : 1 }
    }
    var stage: Stage { Stage(rawValue: min(Stage.allCases.count - 1, max(0, Int(level * Double(Stage.allCases.count) + 1e-9))))! }
    var id: String { "first:\(stage.rawValue):\(seed)\(isWhole ? ":whole" : "")" }

    /// Bars of four and of three quarters, by the types of their notes; a negative one has a dot.
    private static let four = [[2, 2], [4, 4, 2], [2, 4, 4], [4, 4, 4, 4]], three = [[4, 4, 4], [2, 4], [4, 2]]
    private static let livelyFour = [[4, 4, 8, 8, 4], [8, 8, 4, 2], [-4, 8, 2], [4, 8, 8, 4, 4]], livelyThree = [[8, 8, 4, 4], [-4, 8, 4], [4, 8, 8, 4]]

    var sheet: Sheet {
        guard isWhole else { return line }
        var out = line, other: FirstSteps?
        let first = out
        // The line in between goes on in the same metre with other notes.
        for number in 1...200 where other == nil {
            let own = FirstSteps(level: level, key: key, seed: seed + 1_000_000 * number)
            if own.line.time(at: 0) == first.time(at: 0), own.line.bars.map(\.voices) != first.bars.map(\.voices) { other = own }
        }
        for own in [first, other?.line ?? first, first] {
            var bars = own.bars
            (bars[0].time, bars[0].sharps, bars[0].clefs) = (nil, nil, [])
            out.bars += bars
        }
        return out
    }

    private var line: Sheet {
        var dice = Leap.Dice(state: UInt64(bitPattern: Int64(seed))), sheet = Sheet()
        (sheet.title, sheet.isMinor) = (Self.style, key.isMinor)
        let isThree = stage != .steps && Bool.random(using: &dice), time = Sheet.Time(beats: isThree ? 3 : 4), first = Bool.random(using: &dice) ? 1 : 0
        let plain = isThree ? Self.three : Self.four, lively = isThree ? Self.livelyThree : Self.livelyFour
        let rows: [[Int]] = (0..<3).map { bar in (stage == .skips && bar > 0 ? lively : plain).randomElement(using: &dice)! } + [[isThree ? -2 : 1]]
        let count = rows.joined().count
        // By steps and skips, no note more than twice in a row, and home at the end.
        var line = [stage == .steps ? 0 : [0, 2, 4].randomElement(using: &dice)!]
        while line.count < count {
            let left = count - line.count - 1, last = line.last!, isTwice = line.count > 1 && line[line.count - 2] == last
            let open = (0..<stage.notes).filter { abs($0 - last) <= stage.most && !($0 == last && (isTwice || left == 0)) && $0 <= left * stage.most && (left != 1 || $0 != 0) }
            // Rather on than on the spot.
            let moves = open.filter { $0 != last }
            line.append((moves.isEmpty || Int.random(in: 0..<6, using: &dice) == 0 ? open : moves).randomElement(using: &dice) ?? max(0, last - 1))
        }
        let right = scale(from: 59), low = scale(from: 47)
        var at = 0
        for (number, row) in rows.enumerated() {
            var bar = Sheet.Bar()
            if number == 0 {
                (bar.time, bar.sharps, bar.clefs) = (time, key.sharps, [.treble, .bass])
            }
            let hand: Int = switch stage {
            case .steps, .five: first
            case .turns, .skips: number / 2 == 0 ? first : 1 - first
            case .both: 0
            }
            let notes = hand == 0 ? right : low
            bar.voices[hand].events = row.map { type in
                defer { at += 1 }
                return Sheet.Event(pitches: [notes[line[at]]], length: Sheet.Length(type: abs(type), dots: type < 0 ? 1 : 0))
            }
            if stage == .both {
                // The left hand holds the first or the fifth note, whichever goes with the bar's first one.
                let begins = line[at - row.count], own = number == 3 || begins == 0 || begins == 2 ? 0 : 4
                bar.voices[1].events = [Sheet.Event(pitches: [low[own]], length: isThree ? Sheet.Length(type: 2, dots: 1) : Sheet.Length(type: 1))]
            }
            sheet.bars.append(bar)
        }
        // The finger of the first note of each hand says where the hand lies.
        for (hand, notes) in [right, low].enumerated() {
            guard let bar = sheet.bars.firstIndex(where: { !$0.voices[hand].events[0].pitches.isEmpty }), let place = notes.firstIndex(of: sheet.bars[bar].voices[hand].events[0].pitches[0]) else { continue }
            sheet.bars[bar].voices[hand].events[0].pitches[0].finger = "\(hand == 0 ? place + 1 : 5 - place)"
        }
        return sheet
    }

    /// The first five notes of the key, from the first key note that is no lower than `low` up.
    private func scale(from low: Int) -> [Sheet.Pitch] {
        let home = ((key.sharps * 7) % 12 + 12 + (key.isMinor ? 9 : 0)) % 12, root = (low...low + 11).first { $0 % 12 == home }!, tonic = Sheet.Pitch(key: root, sharps: key.sharps)
        return zip(0..<5, key.isMinor ? [0, 2, 3, 5, 7] : [0, 2, 4, 5, 7]).map { place, half in
            let step = tonic.step + place
            return Sheet.Pitch(step: step, alter: root + half - Sheet.Pitch(step: step, alter: 0).key)
        }
    }
}
