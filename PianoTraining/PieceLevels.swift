import Foundation

/// "Too easy" and "Too hard" (Levels.swift) for a piece that is opened by itself and for the steps of "Learn it step by step".
extension SightReader.Part {
    /// The step above or below this one: the right hand alone, the left, both. Its tempo stays. Nothing: this is the last one.
    func stepped(_ level: Level, hasBoth: Bool) -> Self? {
        var own = self
        switch (level, isAlone ? hand : nil) {
        case (.easy, 0?): own.hand = 1
        case (.easy, 1?): (own.hand, own.isAlone) = (nil, false)
        case (.hard, nil) where hasBoth && hand == nil: (own.hand, own.isAlone) = (0, true)
        case (.hard, 1?): own.hand = 0
        default: return nil
        }
        return own
    }

    /// How the step is called.
    var words: String { isAlone ? "the \(hand == 0 ? "right" : "left") hand alone" : hand == nil ? "both hands" : "one hand" }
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
