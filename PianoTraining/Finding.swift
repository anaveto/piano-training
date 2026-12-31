import Foundation

/// Finding mistakes: a passage is heard twice, once with a mistake as players make it, or once and nobody says whether it is right. What is asked is
/// which one, where, and what. An item is a step and a kind of mistake, "hands:missed".
struct Finding: Codable, Equatable {
    /// The steps, the easy ones first; each is an area of the training.
    enum Step: String, CaseIterable {
        case which, place, what, hands, played, hard, alone, heart, own

        var name: String {
            switch self {
            case .which: "Which one is wrong"
            case .place: "Where it is wrong"
            case .what: "What is wrong"
            case .hands: "Two hands"
            case .played: "How it is played"
            case .hard: "Hardly noticeable"
            case .alone: "One version only"
            case .heart: "Without the page"
            case .own: "Your own playing"
            }
        }

        /// What sounds and what is asked, in a few words.
        var about: String {
            switch self {
            case .which: "the same music twice: say which one has a mistake"
            case .place: "the same music twice: say which one has a mistake, and where"
            case .what: "the same music twice: say which one has a mistake, where, and what it is"
            case .hands: "the same for both hands"
            case .played: "mistakes of loudness, pedal and tempo too"
            case .hard: "mistakes that are easy to miss, in harder music"
            case .alone: "one version only: say whether it is right, and what is wrong"
            case .heart: "first the right version, then another one, with no page to read along"
            case .own: "something that you played yourself"
            }
        }

        /// Two versions sound, one of them right; else one, with no mistake, with one or with several.
        var isPair: Bool { self < .alone }
        var asksPlace: Bool { self != .which }
        var asksKind: Bool { self >= .what }
        /// One hand plays.
        var isOneHand: Bool { self <= .what }
        /// One hand has no other one to cover, and what is asked for by its place alone has to have one.
        func has(_ kind: Kind) -> Bool { !(isOneHand && kind == .covered) && (kind.hasPlace || !asksPlace || asksKind) }
        /// Bars at most, and how hard the music is to read at first.
        var bars: Int { self <= .hands ? 2 : 4 }
        var level: Double { switch self { case .which: 1.5; case .place: 2; case .what: 2.5; case .hands: 3; case .played, .alone, .heart: 3.5; case .hard, .own: 4.5 } }

        static func < (a: Step, b: Step) -> Bool { a.number < b.number }
        static func <= (a: Step, b: Step) -> Bool { a.number <= b.number }
        static func >= (a: Step, b: Step) -> Bool { a.number >= b.number }
        private var number: Int { Self.allCases.firstIndex(of: self)! }
    }

    /// What can be wrong, as a button says it.
    enum Kind: String, CaseIterable {
        case missed, extra, wrong, length, stop, loud, covered, pedal, tempo

        var name: String {
            switch self {
            case .missed: "Missing note"
            case .extra: "Extra note"
            case .wrong: "Wrong key"
            case .length: "Rhythm"
            case .stop: "Stop"
            case .loud: "Loud note"
            case .covered: "Tune covered"
            case .pedal: "Pedal"
            case .tempo: "Tempo"
            }
        }
        /// It is in one place; else in the whole passage.
        var hasPlace: Bool { self != .covered && self != .tempo }
        /// Of how a passage is played, not of its notes and their time.
        var isPlayed: Bool { [.loud, .covered, .pedal, .tempo].contains(self) }
    }

    /// The items of each step, the mistakes that players make most often first: up to the two hands as beginners make them, then as a pianist on stage.
    static let all: [String] = Step.allCases.flatMap { step in
        let kinds: [String] = switch step {
        case .which, .place: ["missed", "wrong"]
        case .what, .hands: ["missed", "length", "wrong", "stop", "extra"]
        case .played: ["loud", "covered", "pedal", "tempo"]
        case .hard: ["extra", "missed", "wrong", "length"]
        case .alone: ["notes", "rhythm", "played"]
        case .heart: ["notes", "rhythm"]
        case .own: ["today"]
        }
        return kinds.map { "\(step.rawValue):\($0)" }
    }
    static let own = "own:today"
    /// It takes its passages from the extracts.
    static let isThere = Bundle.main.urls(forResourcesWithExtension: "scores", subdirectory: nil)?.isEmpty == false

    static func split(_ item: String) -> (step: Step, kinds: [Kind])? {
        let parts = item.split(separator: ":").map(String.init)
        guard parts.count == 2, let step = Step(rawValue: parts[0]) else { return nil }
        switch parts[1] {
        case "notes": return (step, [.missed, .extra, .wrong])
        case "rhythm": return (step, [.length, .stop])
        case "played": return (step, [.loud, .covered, .pedal, .tempo])
        case "today": return (step, [])
        default: return Kind(rawValue: parts[1]).map { (step, [$0]) }
        }
    }

    static func name(_ item: String) -> String? {
        guard let (step, kinds) = split(item) else { return nil }
        let what = kinds.count == 1 ? kinds[0].name.lowercased() : ["notes": "notes", "rhythm": "rhythm and stops", "played": "loudness, pedal, tempo"][item.split(separator: ":").last.map(String.init) ?? ""]
        return step.name + (what.map { ": \($0)" } ?? "")
    }

    /// Quarter notes a minute.
    var tempo = 90
    /// Seconds from the answer to the next question.
    var spacing = 2.0
    /// Seconds in which a key may come to play the beat as it should be; 0: it is not asked for.
    var fix = 4.0
    /// The first time with a kind of mistake the answer stands there from the beginning, and nothing counts.
    var showNew = true
    /// Without the automatic mode: the steps and the kinds of mistakes that are asked, all where none is chosen.
    var chosen: Set<String> = [], kinds: Set<String> = []
    /// The music between two levels, in tenths of the own measure; its bars at most, 0: as the step has them; and its keys, with all of them each passage in its own.
    var levelLow = 0, levelHigh = 40
    var bars = 0
    var keys = Finding.everyKey
    static let everyKey = MusicKey.major.union(MusicKey.minor)

    /// Where "Your own playing" looks, how many days back, today the first of them, and how many mistakes a passage may have.
    enum Source: String, CaseIterable {
        case reading, pieces, takes
        var about: String {
            switch self {
            case .reading: "Exercises that were played in time."
            case .pieces: "Four bars at a time, played in time."
            case .takes: "Four bars at a time, where the music did not stop."
            }
        }
        var name: String { switch self { case .reading: Subject.keys.title; case .pieces: Subject.passages.title; case .takes: Subject.performing.title } }
    }
    var sources: Set<String> = [Source.reading.rawValue]
    var days = 1, most = 3

    var levels: ClosedRange<Double> { Double(levelLow) / 10...Double(max(levelLow, levelHigh)) / 10 }

    /// With kinds chosen each one by itself, in the steps that can have it.
    var list: [String] {
        let steps = Step.allCases.filter { chosen.isEmpty || chosen.contains($0.rawValue) }, kinds = Kind.allCases.filter { self.kinds.contains($0.rawValue) }
        guard !kinds.isEmpty else { return Self.all.filter { item in steps.contains { item.hasPrefix($0.rawValue + ":") } } }
        return steps.flatMap { step in step == .own ? chosen.isEmpty ? [] : [Self.own] : kinds.filter(step.has).map { "\(step.rawValue):\($0.rawValue)" } }
    }
    /// Nothing of it can be asked.
    var isEmpty: Bool { list.isEmpty || keys.isEmpty && list != [Self.own] }
}
