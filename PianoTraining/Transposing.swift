import Foundation

/// Transposition: the page stays in its key, and the keys to play are those of another one. The settings, and the steps of the training.
struct Transposing: Codable, Equatable {
    /// What stands on the page. A check-up goes from one to the next.
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case five, line, chords, lines, tunes, own, leads, hymns, songs, parts, all

        var id: String { rawValue }
        var name: String {
            ["five": "Five fingers", "line": "One line", "chords": "A tune with the main chords", "lines": "A line in each hand", "tunes": "A tune over chords", "own": "Your own chords under a tune", "leads": "A lead sheet", "hymns": "A hymn", "songs": "A song’s accompaniment", "parts": "A part for a wind instrument",
             "all": "Music of all kinds"][rawValue]!
        }
        var details: String {
            ["five": "Each finger has its key, and your hand moves to another place as a whole.", "line": "A tune for one hand.", "chords": "The left hand has the chords on I, ii, IV and V under the tune, all written out.", "lines": "One note at a time in each hand.", "tunes": "A tune with chords that are written out.",
             "own": "Four bars of a tune with the chords that you found for it in “Harmonising tunes”, a part of “Keys, intervals, analysis”.",
             "leads": "A tune with chord symbols above it. You move the symbols to the other key in your head, too.", "hymns": "Four voices.", "songs": "What the piano plays under a singer, for a voice that wants it higher or lower.",
             "parts": "For clarinet, trumpet, horn or saxophone. It sounds lower than it is written, and you play it as it sounds.", "all": "Every style, both hands."][rawValue]!
        }
    }
    enum Way: String, Codable, CaseIterable { case both = "Both", up = "Up", down = "Down" }
    enum Hands: String, Codable, CaseIterable { case both = "As written", right = "Right alone", left = "Left alone" }

    /// By hand, and in the automatic mode if `chosen`: the music, the distances in half steps, which way, the most sharps or flats of the written and of the other key, and these keys themselves.
    var music = Set(Kind.allCases), far = Set(1...9), way = Way.both, signs = 6
    var written = Transposing.allKeys, played = Transposing.allKeys
    static let allKeys = MusicKey.major.union(MusicKey.minor)
    var chosen = false
    /// By hand: how hard the music is to read in the key that is played, in tenths of the measure of the extracts.
    var levelLow = 0, levelHigh = 50
    /// By hand.
    var hands = Hands.both
    var tempo = 60
    /// The automatic mode: always so many quarter notes a minute; 0: as it goes.
    var fixed = 0
    /// The app plays each exercise first; and no beat, the music waits for the notes.
    var listens = false, isFree = false
    /// Exercises in a row that keep the key and the distance.
    var perKey = 2
    /// How the chords of a lead sheet are played.
    var chords = LeadWay.left
    /// The automatic mode: quarter notes a minute at the very start and at the most, and per cent by which that changes.
    var first = 60, most = 120, step = 5
    /// The app goes no slower by itself, in beats a minute; 0: no limit of its own.
    var slowest = 0

    /// What one exercise asks for.
    struct Step {
        let kind: Kind
        /// Half steps, down as negative numbers.
        let by: [Int]
        /// How far the written and the other key go in the order of `MusicKey.place(signs:)`.
        let keys: Int
        /// One hand, the right and the left one in turns.
        var isAlone = false
        /// D and D♭: the letters stay, only the signs change.
        var keepsLetters = false
        /// With accidentals in the music, without, or either.
        var hasAccidentals: Bool?
        var isMade = false
        /// A tune that was played right before, as it is written.
        var isKnown = false
        /// How the chords are played, where the step says it, and the degrees they stand on, in half steps above the key note.
        var way: LeadWay?, degrees: Set<Int> = []
        /// How hard the extracts are, as `Library.level` has it in the key without signs.
        var levels = 1.0...10
        /// The music and the distance.
        var name = ""

        /// One note at a time in each hand.
        var isLine: Bool { [.five, .line, .lines, .parts].contains(kind) }

        /// Whose part it is, where the distance tells.
        static func instrument(_ by: Int) -> String? { [-2: "clarinet or trumpet in B♭", -3: "clarinet in A", -7: "horn in F", -9: "saxophone in E♭"][by] }
    }

    /// From the easiest music to the hardest, and in each kind first the distance that is needed most: a whole step, thirds, a half step (the count of keys in KeyOrder.swift).
    /// The place of a step here is its name in what was learned: a new one stands at the end, and `order` says when it comes.
    static let steps: [Step] = {
        func both(_ far: Int...) -> [Int] { far.map { -$0 } + far }
        let position = both(2, 5, 7), half = both(1), whole = both(2), third = both(3, 4), near = both(1, 2)
        return [
            Step(kind: .five, by: position, keys: 2, isAlone: true, isMade: true, isKnown: true, levels: 1...4, name: "A tune that you know, moved a whole step, a fourth or a fifth"),
            Step(kind: .five, by: position, keys: 2, isAlone: true, isMade: true, name: "Five fingers by step, moved a whole step, a fourth or a fifth"),
            Step(kind: .five, by: position, keys: 3, isAlone: true, levels: 1...3, name: "Five fingers with skips, moved a whole step, a fourth or a fifth"),
            Step(kind: .five, by: position, keys: 4, levels: 1...4, name: "Five fingers of both hands, moved a whole step, a fourth or a fifth"),
            Step(kind: .line, by: whole, keys: 3, isAlone: true, hasAccidentals: false, levels: 1...3, name: "One line, a whole step up or down"),
            Step(kind: .line, by: third, keys: 4, isAlone: true, hasAccidentals: false, levels: 1...3.5, name: "One line, a third up or down"),
            Step(kind: .line, by: half, keys: 6, isAlone: true, keepsLetters: true, hasAccidentals: false, levels: 1...2.5, name: "One line, a half step up or down"),
            Step(kind: .line, by: near, keys: 4, isAlone: true, hasAccidentals: true, levels: 1...5, name: "One line with accidentals, a half or whole step up or down"),
            Step(kind: .chords, by: whole, keys: 3, way: .roots, degrees: [0, 7], levels: 1...4, name: "A tune over the notes I and V, a whole step up or down"),
            Step(kind: .chords, by: near, keys: 3, way: .left, degrees: [0, 2, 5, 7], levels: 1...5, name: "A tune over the chords I, ii, IV and V, a half or whole step up or down"),
            Step(kind: .lines, by: whole, keys: 3, hasAccidentals: false, levels: 1...3, name: "A line in each hand, a whole step up or down"),
            Step(kind: .lines, by: third, keys: 4, hasAccidentals: false, levels: 1...3.5, name: "A line in each hand, a third up or down"),
            Step(kind: .lines, by: half, keys: 6, keepsLetters: true, hasAccidentals: false, levels: 1...2.5, name: "A line in each hand, a half step up or down"),
            Step(kind: .tunes, by: whole, keys: 3, hasAccidentals: false, levels: 1...3.5, name: "A tune over chords, a whole step up or down"),
            Step(kind: .tunes, by: third, keys: 4, hasAccidentals: false, levels: 1...3.5, name: "A tune over chords, a third up or down"),
            Step(kind: .tunes, by: half, keys: 6, keepsLetters: true, hasAccidentals: false, levels: 1...3.5, name: "A tune over chords, a half step up or down"),
            Step(kind: .leads, by: whole, keys: 4, levels: 1...6, name: "A lead sheet, a whole step up or down"),
            Step(kind: .leads, by: third, keys: 4, levels: 1...6, name: "A lead sheet, a third up or down"),
            Step(kind: .leads, by: half, keys: 6, keepsLetters: true, levels: 1...6, name: "A lead sheet, a half step up or down"),
            Step(kind: .hymns, by: whole, keys: 3, hasAccidentals: false, name: "A hymn, a whole step up or down"),
            Step(kind: .hymns, by: third, keys: 4, hasAccidentals: false, name: "A hymn, a third up or down"),
            Step(kind: .hymns, by: half, keys: 6, keepsLetters: true, hasAccidentals: false, name: "A hymn, a half step up or down"),
            Step(kind: .hymns, by: near + third, keys: 4, hasAccidentals: true, name: "A hymn with accidentals, up to a third up or down"),
            Step(kind: .songs, by: whole, keys: 4, levels: 1...6, name: "A song’s accompaniment, a whole step up or down"),
            Step(kind: .songs, by: third, keys: 5, levels: 1...6, name: "A song’s accompaniment, a third up or down"),
            Step(kind: .songs, by: half, keys: 6, keepsLetters: true, levels: 1...6, name: "A song’s accompaniment, a half step up or down"),
            Step(kind: .parts, by: [-2, -3], keys: 4, isAlone: true, levels: 1...5, name: "A part for clarinet or trumpet, a whole step or a third down"),
            Step(kind: .parts, by: [-7, -9], keys: 4, isAlone: true, levels: 1...5, name: "A part for horn or saxophone, a fifth or a sixth down"),
            Step(kind: .all, by: both(1, 2, 3, 4, 5, 6, 7), keys: 6, levels: 1...5, name: "Music of all kinds, up to a fifth up or down"),
            Step(kind: .own, by: whole, keys: 3, name: "Your own chords under a tune, a whole step up or down"),
            Step(kind: .own, by: third, keys: 4, name: "Your own chords under a tune, a third up or down"),
            Step(kind: .own, by: half, keys: 6, keepsLetters: true, name: "Your own chords under a tune, a half step up or down"),
        ]
    }()
    /// The steps as they come, one kind after the other.
    static let order: [(item: String, step: Step)] = Kind.allCases.flatMap { kind in steps.enumerated().filter { $1.kind == kind }.map { ("\(kind.rawValue):\($0 + 1)", $1) } }

    /// An item is "line:5": the kind and the place among the steps, from 1 on; 0 is all that is chosen by hand.
    static func kind(_ item: String) -> Kind? { Kind(rawValue: String(item.prefix { $0 != ":" })) }
    static func name(_ item: String) -> String? { step(item)?.name ?? kind(item)?.name }
    private static func step(_ item: String) -> Step? { Int(item.drop { $0 != ":" }.dropFirst()).flatMap { steps.indices.contains($0 - 1) ? steps[$0 - 1] : nil } }

    /// With so many keys at least one extract in twenty fits, by 400 of them for each step (31 December 2026).
    static func least(_ item: String) -> Int {
        if let way = step(item)?.way { return way.least }
        return kind(item) == .hymns ? 29 : 25
    }

    /// What an item asks for; of music that is chosen by hand, what the settings say.
    func step(_ item: String) -> Step? {
        if let step = Self.step(item) { return step }
        guard let kind = Self.kind(item) else { return nil }
        let own = Self.steps.filter { $0.kind == kind }, last = own.last!
        return Step(kind: kind, by: kind == .parts ? own.flatMap(\.by) : far.sorted().flatMap { [-$0, $0] }, keys: 7, isAlone: own.allSatisfy(\.isAlone), way: last.way, degrees: last.degrees, levels: 0...10, name: kind.name)
    }

    /// One exercise is written with so many sharps, flats as negative numbers, and is played so many half steps away, with the sharps `there`.
    typealias Move = (sharps: Int, by: Int, there: Int)

    /// Whether these two may be major keys, and minor ones, by what is chosen.
    func modes(_ sharps: Int, _ there: Int) -> Set<Bool> {
        Set([false, true].filter { isMinor in written.contains(MusicKey(rawValue: sharps + (isMinor ? 22 : 7))) && played.contains(MusicKey(rawValue: there + (isMinor ? 22 : 7))) })
    }

    /// The written signatures and the distances that a step may have, `isLimited`: of those only what is chosen, for music in these modes. The key to play in has the signature that is
    /// usual, of those that are chosen any.
    func moves(_ step: Step, isLimited: Bool, in modes: Set<Bool> = [false, true]) -> [Move] {
        if isLimited, !music.contains(step.kind) { return [] }
        let open = step.by.filter { !isLimited || far.contains(abs($0)) && (way == .both || ($0 > 0) == (way == .up)) }
        // Where the keys themselves are chosen, the step does not say how far they go.
        func isIn(_ sharps: Int, _ keys: Set<MusicKey>) -> Bool { (isLimited && keys != Self.allKeys || MusicKey.place(signs: sharps) <= Double(step.keys)) && (!isLimited || abs(sharps) <= signs) }
        return open.flatMap { by in
            (isLimited ? -7...7 : -6...6).flatMap { sharps -> [Move] in
                let usual = MusicKey(rawValue: sharps + 7).moved(by: by).sharps, all = isLimited && by % 12 != 0 ? [usual, usual - 12, usual + 12].filter { abs($0) <= 7 } : [usual]
                return all.filter { isIn(sharps, written) && isIn($0, played) && (!step.keepsLetters || $0 - sharps == 7 * by) && (!isLimited || !self.modes(sharps, $0).isDisjoint(with: modes)) }.map { (sharps, by, $0) }
            }
        }
    }

    /// One of them: each distance as often as the others. `share`: of its keys only so many, those that come first.
    func move(_ step: Step, isLimited: Bool, in modes: Set<Bool> = [false, true], share: Double = 1) -> Move? {
        let all = moves(step, isLimited: isLimited, in: modes)
        guard let by = Set(all.map(\.by)).randomElement() else { return nil }
        func place(_ move: Move) -> Double { MusicKey.place(signs: move.sharps) + MusicKey.place(signs: move.there) }
        let own = all.filter { $0.by == by }.sorted { place($0) < place($1) }
        return own.prefix(max(1, Int((share * Double(own.count)).rounded(.up)))).randomElement()
    }
}
