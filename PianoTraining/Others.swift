import Foundation

/// Playing with others: ten things that a partner asks for, each in three stages.
enum OthersStep: String, CaseIterable, Codable, Identifiable {
    case strict, goesOn, entries, changes, free, balance, leads, turns, band, trouble
    var id: String { rawValue }

    var name: String {
        switch self {
        case .strict: "In strict time"
        case .goesOn: "Going on"
        case .entries: "Entries"
        case .changes: "Written changes of tempo"
        case .free: "A free singer"
        case .balance: "Balance"
        case .leads: "You lead"
        case .turns: "Leading in turns"
        case .band: "With a band"
        case .trouble: "Things go wrong"
        }
    }
    var details: String {
        switch self {
        case .strict: "The app plays the other part, never slower and never faster. You stay together with it."
        case .goesOn: "Some bars are covered: let them go, and come back in on time. The other part never waits."
        case .entries: "You play alone before the singer comes in, or you count bars and come in yourself."
        case .changes: "The singer slows down, speeds up and holds notes where the page says so. You follow."
        case .free: "The singer breathes and stretches as singers did on nine recordings of Schubert's Winterreise. The page does not say where."
        case .balance: "The singer gets softer and louder. You stay a little softer, and follow."
        case .leads: "You set the tempo, and the app follows, though not all the way. The page asks you to slow down or to hold."
        case .turns: "You lead one phrase and follow in the next."
        case .band: "Bass and drums with you: chords without their root, then chords that come early and stops, then four bars of your own in turns with the band."
        case .trouble: "The singer comes in late, skips a bar or goes back. You find each other again within a bar."
        }
    }
    /// The partner does not keep one tempo, or goes after the user.
    var isFree: Bool { [.changes, .free, .leads, .turns, .trouble].contains(self) }
    /// Thousandths of a second between two notes that belong together, at the most on average, for each stage.
    var limits: [Int] { isFree ? [100, 70, 50] : [80, 50, 30] }

    /// All of them: a step comes back later with less help and a closer limit.
    static let path: [String] = ["strict:1", "goesOn:1", "entries:1", "strict:2", "changes:1", "entries:2", "free:1", "balance:1", "goesOn:2", "leads:1", "changes:2", "turns:1", "band:1", "free:2", "leads:2", "trouble:1",
                                 "balance:2", "band:2", "strict:3", "entries:3", "turns:2", "goesOn:3", "trouble:2", "changes:3", "free:3", "leads:3", "balance:3", "band:3", "turns:3", "trouble:3"]
    static func split(_ item: String) -> (step: OthersStep, stage: Int)? {
        let parts = item.split(separator: ":")
        guard parts.count == 2, let step = OthersStep(rawValue: String(parts[0])), let stage = Int(parts[1]), 1...3 ~= stage else { return nil }
        return (step, stage)
    }
    /// What is new in a stage.
    func stage(_ number: Int) -> String {
        let all = switch self {
        case .strict: ["easy songs and hymns", "all songs", "as close as players are who know each other"]
        case .goesOn: ["one bar is covered", "two bars are covered", "you do not see beforehand which"]
        case .entries: ["1 or 2 bars", "3 or 4 bars", "up to 8 bars, without a sign"]
        case .changes: ["half as much as a singer does", "as much as a singer does", "each time another amount"]
        case .free: ["half as free as the real singers", "as free as they are", "and with a breath before each phrase"]
        case .balance: ["loud, then soft", "it changes every two bars", "it swells and fades"]
        case .leads: ["slow down once", "slow down, go on in tempo, and hold a note", "the app follows less"]
        case .turns: ["the page shows who leads", "the one who leads is freer", "only the first phrase is marked"]
        case .band: ["chords without their root", "chords that come early, and stops", "four bars of your own in turns"]
        case .trouble: ["once", "twice", "three times, in a whole song"]
        }
        return all[number - 1]
    }
}

/// Who can play with the user, beside the band.
enum Partner: String, CaseIterable, Codable, Identifiable {
    case singer, hymn, pianist, violin, cello, flute, several
    var id: String { rawValue }
    var name: String { switch self { case .singer: "A singer"; case .hymn: "People who sing hymns"; case .pianist: "A second pianist"; case .violin: "A violin"; case .cello: "A cello"; case .flute: "A flute"; case .several: "Two to four players" } }
}

/// What is chosen for Playing with others.
struct Others: Codable, Equatable {
    /// With whom, and in which keys by their signs, 7 flats to 7 sharps; where none is chosen, all. The band's style, as a band calls it; nothing: as the song has it.
    var partners: Set<Partner> = [], keys: Set<Int> = [], style: Style.Kind?
    /// Single pieces, and tunes for the band; where none is chosen, all. How many bars: 0 as the step has them, `whole` all that there are.
    var pieces: Set<String> = [], tunes: Set<String> = [], bars = 0, part = Part.any
    /// Which part the user has.
    enum Part: String, CaseIterable, Codable {
        case any, upper, lower, tune
        var name: String { switch self { case .any: "As it comes"; case .upper: "The upper part of a duet"; case .lower: "The lower part of a duet"; case .tune: "The tune" } }
    }
    static let whole = 1000, lengths = [0, 4, 8, 12, 16, 24, 32, 48, 64, whole]
    static func length(_ bars: Int) -> String { bars == 0 ? "As the step has it" : bars == whole ? "The whole piece" : "\(bars) bars" }
    /// Those that the automatic mode brings.
    var steps = Set(OthersStep.allCases)
    /// The automatic mode: always so many quarter notes a minute; 0: as it goes.
    var fixed = 0
    /// The app goes no slower by itself, in beats a minute, but for a piece that is slower; 0: no limit of its own.
    var slowest = 0
    /// Without the automatic mode.
    var step = OthersStep.strict, stage = 1, level = 2.0, share = 80
    /// How often the same music comes until it is good; per cent of the distance that a stage allows; per cent of the app's loudness.
    var tries = 3, close = 100, loud = 100
    /// The partner's staff, the sign for the breath, a bar that moves with the music, and the metronome.
    var voice = true, breath = true, cursor = false, clicks = false

    /// The public repository has no music with a partner.
    static let isThere = Bundle.main.url(forResource: nil, withExtension: "duets") != nil

    /// Without the stages for which there is no music of the chosen kind.
    var path: [String] { OthersStep.path.filter { OthersStep.split($0).map { steps.contains($0.step) && has($0.step, $0.stage) } ?? false } }
    func has(_ step: OthersStep, _ stage: Int) -> Bool { step == .band || partners.isEmpty && keys.isEmpty && pieces.isEmpty && part == .any && bars == 0 || Self.found(step, stage, self) }
    /// Looks into the music; the app sets it (Duets.swift).
    static var found: (OthersStep, Int, Others) -> Bool = { _, _, _ in true }
    func takes(_ sharps: Int?) -> Bool { keys.isEmpty || sharps.map(keys.contains) ?? true }
    /// The rhythms that the band can have by itself: one of each kind.
    static let styles = Style.Kind.allCases.compactMap { kind in Style.all.first { $0.kind == kind && !$0.drums.isEmpty } }
}
