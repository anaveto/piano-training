import Foundation

/// How hard each thing of a training is, on one scale through all of its kinds, from single notes to whole progressions. A whole number is a level: by these "Too easy" and "Too hard" go up and down (Levels.swift).
extension Course {
    /// The hardest level; the easiest one is -1. So 14 presses at most lead from one end of a training to the other, the last of them to the easiest thing of the lowest level.
    static let topLevel = 12

    /// The level of each thing.
    var graded: [String: Int] {
        // Where the path itself goes from easy to hard, it is divided into so many levels at most.
        let count = ladder.count, ranks = Dictionary(uniqueKeysWithValues: ladder.enumerated().map { ($1, $0) })
        func along(_ thing: String) -> Double { Double(ranks[thing] ?? 0) * min(1, Double(Self.topLevel) / Double(max(1, count))) }
        let kinds = [.theory, .solo].contains(subject) ? Dictionary(grouping: ladder) { part(of: things[$0]![0]) } : [:]
        // How far a thing stands in its kind, 0 to 1.
        let places = Dictionary(uniqueKeysWithValues: kinds.values.flatMap { all in all.enumerated().map { ($1, Double($0) / Double(max(1, all.count))) } })
        return Dictionary(uniqueKeysWithValues: ladder.map { ($0, Int(min(Double(Self.topLevel), height($0, in: places[$0] ?? 0) ?? along($0)).rounded(.down))) })
    }

    /// Nothing where the path itself says it.
    private func height(_ thing: String, in share: Double) -> Double? {
        switch subject {
        case .notes: Self.height(heard: thing)
        case .byEar: Self.tunes[thing]
        case .shift: Self.shifted[thing]
        case .theory: scale(thing) ?? Quiz.kind(thing).flatMap { Quiz.taught[$0] }.map { $0.lowerBound + share * ($0.upperBound - $0.lowerBound) }
        case .chords: Self.height(chord: thing)
        // The way in which the chords are played, and how many different ones there are.
        case .harmony: (Harmony.style(thing)?.level ?? Harmony.split(thing)?.voicing.level).map { 0.75 * ($0 + 2) + Self.size(thing) }
        // Songs stand in their path from the easiest on.
        case .solo: Solo.way(thing).map { 0.8 * ($0.level + 1.2) + ($0.isOnSongs ? 2 + 4 * share : Self.size(thing)) }
        // The ways to play a rhythm stand between its level and the next one.
        case .rhythm: Rhythm.split(thing).flatMap { $0.skill?.level ?? $0.ratio?.level }.map { $0 + 0.1 * Double(min(9, Rhythm.step(thing))) }
        case .keys: Self.key(thing).map { Double($0.grade) }
        // One stage after the other, whatever the passage.
        case .fingers: parts.firstIndex(of: part(of: thing)).map(Double.init)
        default: nil
        }
    }

    /// A scale that is built note by note, where the books place it; the path begins with the frequent ones.
    private func scale(_ thing: String) -> Double? { Material.all.first { "scale:\($0.id)" == thing }.map { min(9, max(3, $0.level)) } }

    private static func size(_ thing: String) -> Double { 0.6 * Double(min(10, Progression.sizes[String(thing.prefix { $0 != ":" })] ?? 1) - 1) }

    /// A single note is the easiest that is named by ear; only whether a note is higher or lower comes before it.
    private static func height(heard thing: String) -> Double {
        if let key = Int(thing) {
            let isBlack = [1, 3, 6, 8, 10].contains(key % 12)
            return (60...72).contains(key) ? isBlack ? 1 : 0 : (48..<84).contains(key) && !isBlack ? 1 : 2
        }
        let count = Double(Int(thing.split(separator: ":").last ?? "") ?? Int(thing.dropFirst()) ?? 1)
        switch thing.first {
        case "x" where Int(thing.dropFirst()) != nil: return count
        case "p" where thing.hasPrefix("p:"): return 2 + count
        case "m" where thing.hasPrefix("m:"): return 3 + count
        case "b" where thing.hasPrefix("b:"): return 5 + count
        case "r" where thing.hasPrefix("r:"): return 7 + count
        // As in Progressions: by the different chords and by sevenths, not by how often tunes have them. Their bass alone is easier.
        case "b" where thing.hasPrefix("bass:"): return 2 + size(Quiz.rest(thing))
        case "p" where thing.hasPrefix("progression:"): return 3.5 + size(Quiz.rest(thing))
        default: return Quiz.kind(thing) == .side ? -1 : max(1, Quiz.heights[thing] ?? 1)
        }
    }

    private static let tunes = spread(Quiz.heights), shifted = spread(Shift.heights)
    /// Whole tunes, songs and the music of many levels stand in their order, each a little above the one before, and most of a thousand tunes far above the highest level: one press would put them all away. So each kind that goes beyond
    /// it is spread from its own first level to the highest one.
    private static func spread(_ all: [String: Double]) -> [String: Double] {
        let top = Double(topLevel) + 0.99
        let ends = Dictionary(all.map { (String($0.prefix { $0 != ":" }), $1...$1) }) { min($0.lowerBound, $1.lowerBound)...max($0.upperBound, $1.upperBound) }
        return Dictionary(uniqueKeysWithValues: all.map { thing, height in
            let own = ends[String(thing.prefix { $0 != ":" })]!
            return (thing, own.upperBound <= top ? height : own.lowerBound + (height - own.lowerBound) * (top - own.lowerBound) / max(0.01, own.upperBound - own.lowerBound))
        })
    }

    /// As hard as it is to tell it from the others; one that is not asked by ear as the hardest of those with as many notes.
    private static func height(chord thing: String) -> Double {
        guard let type = ChordType(rawValue: thing) else { return 3 }
        return ranks[thing] ?? alike[type.intervals.count] ?? (type.intervals.count < 3 ? 1.5 : 11)
    }
    private static let ranks = Dictionary(Quiz.chords.map { ($0.type, $0.level) }) { one, _ in one }
    private static let alike = Dictionary(Quiz.chords.compactMap { own in ChordType(rawValue: own.type).map { ($0.intervals.count, own.level) } }, uniquingKeysWith: max)
}

extension Quiz {
    /// From which level to which the questions of each kind go in Theory, from the names of the keys to new harmony.
    static let taught: [Kind: ClosedRange<Double>] = [
        .name: 0...1, .staff: 1...2, .sign: 2...4, .word: 2...5, .repeats: 2...4, .place: 2...5, .above: 2...5, .signature: 2...6, .scale: 3...9, .circle: 3...6, .home: 3...5, .far: 3...5,
        .goes: 4...6, .ornament: 4...7, .returns: 4...5, .section: 4...6, .cadence: 4...8, .chart: 4...8, .numeral: 4...10, .made: 4...10, .built: 5...6, .ending: 5...8, .pattern: 5...7, .tune: 5...9, .leads: 5...9,
        .foreign: 6...9, .moved: 6...9, .tones: 6...9, .aims: 6...9, .clef: 6...8, .onward: 6...9, .carry: 6...9, .chain: 7...9, .between: 7...9, .modal: 7...9, .figures: 7...10,
        .suits: 8...10, .swap: 8...11, .subject: 8...10, .long: 8...10, .modern: 9...11,
    ]
}

extension Subject {
    /// The training whose things are easier, or harder, than all of this one: single notes before tunes by ear, chords before progressions. Nothing: there is none.
    func beside(_ level: Level) -> Subject? {
        switch (self, level) {
        case (.byEar, .hard), (.rapid, .hard): .notes
        case (.shift, .hard), (.notes, .easy): .byEar
        case (.byEar, .easy): .shift
        case (.harmony, .hard), (.leads, .hard): .chords
        case (.solo, .hard), (.chords, .easy): .harmony
        case (.harmony, .easy): .leads
        case (.leads, .easy): .solo
        case (.chords, .hard), (.keys, .hard): .theory
        case (.transposing, .hard), (.spare, .hard), (.others, .hard), (.mistakes, .hard), (.performing, .hard): .keys
        case (.keys, .easy): .transposing
        default: nil
        }
    }
}
