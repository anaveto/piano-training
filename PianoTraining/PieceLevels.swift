import Foundation

/// "Too easy" and "Too hard" (Levels.swift) for a piece that is opened by itself and for the steps of "Learn it step by step".
extension SightReader.Part {
    /// The step above or below this one, at the tempo at which it is played now; nothing: this is the last one. `real`: the tempo of the piece; `top`: as it was begun, up to which a step of
    /// "Learn it step by step" goes, a piece else to its own tempo. From below: the right hand alone, the left, both in free tempo, with the metronome from 60 % of the piece's tempo on in tenths.
    func stepped(_ level: Level, at now: Int, real: Int, top: Self, hasBoth: Bool) -> Self? {
        var own = self
        let first = min(top.tempo, Self.tempo(6, of: real)), most = top.stage == nil ? max(real, top.tempo) : top.tempo, tenth = max(1, Self.tempo(1, of: real))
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
        } else if now - tenth < Self.tempo(6, of: real) { own.isFree = true } else { own.tempo = now - tenth }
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

    /// What is played in a step of "Learn it step by step". A section begins well below the piece's tempo.
    @MainActor func part(_ stage: Stage) -> SightReader.Part {
        func tempo(_ bar: Int) -> Int { max(10, Int(sheet.speed(at: bar))) }
        var own = switch stage {
        case .section(let bars), .join(let bars): SightReader.Part.steady(section(bars))
        case .spot(let bars): SightReader.Part(id: id, bars: bars, tempo: tempo(bars.lowerBound))
        case .firstReading, .secondReading, .free, .whole: SightReader.Part(id: id, bars: 0..<sheet.bars.count, tempo: tempo(0), isFree: stage != .whole, asPrinted: stage == .whole || stage == .free)
        }
        own.stage = stage
        return own
    }
    func section(_ bars: Range<Int>) -> SightReader.Part { SightReader.Part(id: id, bars: bars, tempo: max(10, Int(sheet.speed(at: bars.lowerBound)) * 60 / 100), pushes: true) }

    func name(_ stage: Stage) -> String {
        switch stage {
        case .firstReading: "First reading"
        case .secondReading: "Second reading"
        case .section(let bars), .spot(let bars): sheet.name(bars).capitalizedFirst
        case .join(let bars): "Into the next section, \(sheet.name(bars))"
        case .whole: "The whole piece with the metronome"
        case .free: "The whole piece, free"
        }
    }

    /// In the record of the steps that were too easy. The two readings are one, and a hard spot is known for one day.
    private static func mark(_ stage: Stage, _ day: Int) -> String {
        switch stage {
        case .firstReading, .secondReading: "read"
        case .section(let bars), .join(let bars): "\(bars.lowerBound)-\(bars.upperBound)"
        case .spot(let bars): "\(bars.lowerBound)-\(bars.upperBound) \(day)"
        case .whole: "whole"
        case .free: "free"
        }
    }
    /// The player said that it is too easy.
    func isKnown(_ stage: Stage, on day: Int = Date.days(since: 2026)) -> Bool { way?.known?.contains(Self.mark(stage, day)) == true }

    /// A step was too easy: it counts as done, and with two sections the way from one into the other. Or it was too hard, and does not count as done any more.
    mutating func set(_ stage: Stage, known: Bool, on day: Int = Date.days(since: 2026)) {
        var way = way ?? Way(), all = (way.known ?? []).filter { $0 != Self.mark(stage, day) }
        if known { all.append(Self.mark(stage, day)) }
        way.known = all.isEmpty ? nil : all
        self.way = way
        guard known, case .section = stage else { return }
        for (number, join) in joins.enumerated() where !isKnown(.join(join)) && sections[number...number + 1].allSatisfy({ isKnown(.section($0)) }) { set(.join(join), known: true) }
    }
}
