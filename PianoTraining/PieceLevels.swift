import Foundation

/// "Too easy" and "Too hard" (Levels.swift) for a piece that is opened by itself and for the steps of "Learn it step by step".
extension SightReader.Part {
    /// The step above or below this one, at the tempo at which it is played now; nothing: this is the last one. `real`: the tempo of the piece; `top`: as it was begun, up to which a step of
    /// "Learn it step by step" goes, a piece else to its own tempo; `least`: the slowest with the metronome. From below: the right hand alone, the left, both in free tempo, with the metronome from 60 % of the piece's tempo on in tenths.
    func stepped(_ level: Level, at now: Int, real: Int, top: Self, hasBoth: Bool, least: Int) -> Self? {
        var own = self
        let least = max(least, Self.tempo(6, of: real)), first = min(top.tempo, least), most = top.stage == nil ? max(real, top.tempo) : top.tempo, tenth = max(1, Self.tempo(1, of: real))
        if isFree {
            switch (level, isAlone ? hand : nil) {
            case (.easy, 0?): own.hand = 1
            case (.easy, 1?): (own.hand, own.isAlone) = (nil, false)
            case (.easy, _):
                guard top.stage == nil || !top.isFree else { return nil }
                (own.isFree, own.tempo) = (false, first)
            case (.hard, nil):
                guard hasBoth, hand == nil else { return nil }
                (own.hand, own.isAlone) = (0, true)
            case (.hard, 0?): return nil
            case (.hard, _): own.hand = 0
            }
            return own
        }
        if level == .easy {
            guard now < most else { return nil }
            own.tempo = min(most, now + tenth)
        } else if now - tenth < least { own.isFree = true } else { own.tempo = now - tenth }
        return own
    }
    private static func tempo(_ tenths: Int, of real: Int) -> Int { max(10, Int((Double(real * tenths) / 10).rounded())) }

    /// How the step is called, at this tempo.
    func words(at now: Int, real: Int) -> String {
        isAlone ? "the \(hand == 0 ? "right" : "left") hand alone in free tempo" : isFree ? "free tempo" : now == real ? "the tempo of the piece" : "\(Int((100 * Double(now) / Double(max(1, real))).rounded())) % of its tempo"
    }
}

extension Work {
    /// Both staves have notes in these bars.
    func hasBoth(_ bars: Range<Int>) -> Bool { (0...1).allSatisfy { staff in sheet.bars[bars].contains { $0.voices.contains { $0.staff == staff && $0.events.contains { !$0.pitches.isEmpty } } } } }

    func name(_ kind: PieceTurns.Kind) -> String {
        switch kind {
        case .free: "The whole piece in free tempo"
        case .metronome: "The whole piece with the metronome"
        case .section(let bars): sheet.name(bars).capitalizedFirst
        }
    }
}
