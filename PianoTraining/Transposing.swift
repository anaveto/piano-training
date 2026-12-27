import Foundation

/// Transposition: the page stays in its key, and the keys to play are those of another one. The settings, and the steps of the training.
struct Transposing: Codable, Equatable {
    /// What stands on the page. A check-up goes from one to the next.
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case five, line, lines, tunes, leads, hymns, songs, parts, all

        var id: String { rawValue }
        var name: String {
            ["five": "Five fingers", "line": "One line", "lines": "A line in each hand", "tunes": "A tune over chords", "leads": "A lead sheet", "hymns": "A hymn", "songs": "A song’s accompaniment", "parts": "A part for a wind instrument",
             "all": "Music of all kinds"][rawValue]!
        }
        var details: String {
            ["five": "Each finger has its key, and the hand goes to another place as a whole.", "line": "A tune for one hand.", "lines": "One note at a time in each hand.", "tunes": "A tune with chords that are written out.",
             "leads": "A tune with chord symbols over it: the symbols are moved in the head as well.", "hymns": "Four voices.", "songs": "What the piano has under a singer, for a voice that wants it higher or lower.",
             "parts": "For clarinet, trumpet, horn or saxophone. It sounds lower than it is written, and is played as it sounds.", "all": "Every style, both hands."][rawValue]!
        }
        /// The public repository has no music but the tunes that the app makes.
        static let there = allCases.filter { $0 == .five || $0 == .leads && LeadBook.isThere || $0 != .leads && Library.isThere }
    }
    enum Way: String, Codable, CaseIterable { case both = "Both", up = "Up", down = "Down" }
    enum Hands: String, Codable, CaseIterable { case both = "As written", right = "Right alone", left = "Left alone" }

    /// By hand, and in the automatic mode if `chosen`: the music, the distances in half steps, which way, and the most sharps or flats of the written and of the other key.
    var music = Set(Kind.allCases), far = Set(1...9), way = Way.both, signs = 6
    var chosen = false
    /// By hand.
    var hands = Hands.both
    var tempo = 60
    /// Exercises in a row that keep the key and the distance.
    var perKey = 2
    /// How the chords of a lead sheet are played.
    var chords = LeadWay.left
    /// The automatic mode: quarter notes a minute at the very start and at the most, and per cent by which that changes.
    var first = 60, most = 120, step = 5

    /// What one exercise asks for.
    struct Step {
        let kind: Kind
        /// Half steps, down as negative numbers.
        let by: [Int]
        /// The most sharps or flats, in the written and in the other key.
        let signs: Int
        /// One hand, the right and the left one in turns.
        var isAlone = false
        /// D and D♭: the letters stay, only the signs change.
        var keepsLetters = false
        /// With accidentals in the music, without, or either.
        var hasAccidentals: Bool?
        var isMade = false
        /// How hard the extracts are, as `Library.level` has it in the key without signs.
        var levels = 1.0...10
        /// The music and the distance.
        var name = ""

        /// Whether an extract is of this kind; whether it lies under five fingers only its notes tell.
        func takes(_ index: Int, of library: Library) -> Bool {
            let extract = library.extracts[index]
            guard extract.layout == .two, levels.contains(library.level(index, sharps: 0)), hasAccidentals.map({ $0 == (extract.marks & Self.accidentals != 0) }) != false else { return false }
            let style = library.work(index).style, isHymn = style == "Hymns" || style == Library.fourParts, isSong = library.work(index).kind == "Accompaniment"
            switch kind {
            case .five, .all: return true
            case .line, .lines, .parts: return extract.marks & Self.chords == 0
            case .tunes: return extract.marks & Self.chords != 0 && !isHymn && !isSong
            case .hymns: return isHymn
            case .songs: return isSong
            case .leads: return false
            }
        }
        private static let accidentals = Library.bits(["accidentals"]), chords = Library.bits(["chords", "octaves", "two parts in one hand"])

        /// Whose part it is, where the distance tells.
        static func instrument(_ by: Int) -> String? { [-2: "clarinet or trumpet in B♭", -3: "clarinet in A", -7: "horn in F", -9: "saxophone in E♭"][by] }
    }

    /// From the easiest to the hardest: first the music, and in each kind the distance and the signs.
    static let steps: [Step] = {
        func both(_ far: Int...) -> [Int] { far.map { -$0 } + far }
        let position = both(2, 5, 7), half = both(1), whole = both(2), third = both(3, 4), near = both(1, 2)
        return [
            Step(kind: .five, by: position, signs: 2, isAlone: true, isMade: true, name: "Five fingers by step, moved a whole step, a fourth or a fifth"),
            Step(kind: .five, by: position, signs: 3, isAlone: true, levels: 1...3, name: "Five fingers with skips, moved a whole step, a fourth or a fifth"),
            Step(kind: .five, by: position, signs: 4, levels: 1...4, name: "Five fingers of both hands, moved a whole step, a fourth or a fifth"),
            Step(kind: .line, by: half, signs: 6, isAlone: true, keepsLetters: true, hasAccidentals: false, levels: 1...2.5, name: "One line, a half step up or down"),
            Step(kind: .line, by: whole, signs: 3, isAlone: true, hasAccidentals: false, levels: 1...3, name: "One line, a whole step up or down"),
            Step(kind: .line, by: third, signs: 4, isAlone: true, hasAccidentals: false, levels: 1...3.5, name: "One line, a third up or down"),
            Step(kind: .line, by: near, signs: 4, isAlone: true, hasAccidentals: true, levels: 1...5, name: "One line with accidentals, a half or whole step up or down"),
            Step(kind: .lines, by: half, signs: 6, keepsLetters: true, hasAccidentals: false, levels: 1...2.5, name: "A line in each hand, a half step up or down"),
            Step(kind: .lines, by: whole, signs: 3, hasAccidentals: false, levels: 1...3, name: "A line in each hand, a whole step up or down"),
            Step(kind: .lines, by: third, signs: 4, hasAccidentals: false, levels: 1...3.5, name: "A line in each hand, a third up or down"),
            Step(kind: .tunes, by: near, signs: 3, hasAccidentals: false, levels: 1...3.5, name: "A tune over chords, a half or whole step up or down"),
            Step(kind: .leads, by: near, signs: 4, levels: 1...6, name: "A lead sheet, a half or whole step up or down"),
            Step(kind: .hymns, by: half, signs: 6, keepsLetters: true, hasAccidentals: false, name: "A hymn, a half step up or down"),
            Step(kind: .hymns, by: whole, signs: 3, hasAccidentals: false, name: "A hymn, a whole step up or down"),
            Step(kind: .hymns, by: near + third, signs: 4, hasAccidentals: true, name: "A hymn with accidentals, up to a third up or down"),
            Step(kind: .songs, by: near, signs: 4, levels: 1...6, name: "A song’s accompaniment, a half or whole step up or down"),
            Step(kind: .songs, by: third, signs: 5, levels: 1...6, name: "A song’s accompaniment, a third up or down"),
            Step(kind: .parts, by: [-2, -3], signs: 4, isAlone: true, levels: 1...5, name: "A part for clarinet or trumpet, a whole step or a third down"),
            Step(kind: .parts, by: [-7, -9], signs: 4, isAlone: true, levels: 1...5, name: "A part for horn or saxophone, a fifth or a sixth down"),
            Step(kind: .all, by: both(1, 2, 3, 4, 5, 6, 7), signs: 6, levels: 1...5, name: "Music of all kinds, up to a fifth up or down"),
        ]
    }()

    /// "line:5": the kind and the place among the steps, from 1 on; 0 is all that is chosen by hand.
    var items: [String] { Self.steps.enumerated().filter { Kind.there.contains($1.kind) && !moves($1, isLimited: chosen).isEmpty }.map { "\($1.kind.rawValue):\($0 + 1)" } }

    static func kind(_ item: String) -> Kind? { Kind(rawValue: String(item.prefix { $0 != ":" })) }
    static func name(_ item: String) -> String? { step(item)?.name ?? kind(item)?.name }
    private static func step(_ item: String) -> Step? { Int(item.drop { $0 != ":" }.dropFirst()).flatMap { steps.indices.contains($0 - 1) ? steps[$0 - 1] : nil } }

    /// What an item asks for; of music that is chosen by hand, what the settings say.
    func step(_ item: String) -> Step? {
        if let step = Self.step(item) { return step }
        guard let kind = Self.kind(item) else { return nil }
        let own = Self.steps.filter { $0.kind == kind }
        return Step(kind: kind, by: kind == .parts ? own.flatMap(\.by) : far.sorted().flatMap { [-$0, $0] }, signs: signs, isAlone: own.allSatisfy(\.isAlone), levels: own.map(\.levels.lowerBound).min()!...own.map(\.levels.upperBound).max()!, name: kind.name)
    }

    /// The written signatures and the distances that a step may have, `isLimited`: of those only what is chosen.
    func moves(_ step: Step, isLimited: Bool) -> [(sharps: Int, by: Int)] {
        if isLimited, !music.contains(step.kind) { return [] }
        let most = isLimited ? min(signs, step.signs) : step.signs, open = step.by.filter { !isLimited || far.contains(abs($0)) && (way == .both || ($0 > 0) == (way == .up)) }
        return open.flatMap { by in
            (-most...most).filter { sharps in
                let there = MusicKey(rawValue: sharps + 7).moved(by: by).sharps
                return abs(there) <= most && (!step.keepsLetters || there - sharps == 7 * by)
            }.map { ($0, by) }
        }
    }

    /// One of them: each distance as often as the others.
    func move(_ step: Step, isLimited: Bool) -> (sharps: Int, by: Int)? {
        let all = moves(step, isLimited: isLimited)
        guard let by = Set(all.map(\.by)).randomElement() else { return nil }
        return all.filter { $0.by == by }.randomElement()
    }

    /// The music chosen by hand that has a key and a distance.
    var list: [String] { Kind.there.filter { kind in step("\(kind.rawValue):0").map { !moves($0, isLimited: true).isEmpty } == true }.map { "\($0.rawValue):0" } }
}
