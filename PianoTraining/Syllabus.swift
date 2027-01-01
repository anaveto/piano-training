import Foundation

/// The technical tests of the piano syllabus of the Royal Conservatory of Music, edition of 2015: what is asked for on each level, in which tempo and note values (its pages 15 to 86), written out as on
/// pages 102 to 105. It names some keys on each level; here every line has all of its keys on all of its levels. What is played: SyllabusForms.swift.
enum Syllabus {
    enum Level: Int, CaseIterable, Comparable {
        case preparatoryA, preparatoryB, one, two, three, four, five, six, seven, eight, nine, ten
        var name: String { self == .preparatoryA ? "Preparatory A" : self == .preparatoryB ? "Preparatory B" : "Level \(rawValue - 1)" }
        static func < (one: Level, other: Level) -> Bool { one.rawValue < other.rawValue }
    }

    /// The 24 keys in the order in which the levels bring them.
    static let keys: [MusicKey] = {
        let named = Dictionary(uniqueKeysWithValues: MusicKey.major.union(MusicKey.minor).map { ($0.name, $0) })
        return "C G D Am A F Em Dm B♭ Gm Bm E♭ Cm E A♭ Fm B D♭ C♯m G♭ G♯m F♯m B♭m E♭m".split(separator: " ").map { named[String($0)]! }
    }()

    /// One kind of exercise from its first level to its last, by its name.
    enum Line: String, CaseIterable {
        case legato = "Scales", staccato = "Staccato, five notes and octaves", brokenTriads = "Broken chords", solidTriads = "Solid chords", contrary = "Contrary motion", chromatic = "Chromatic scales", arpeggio = "Arpeggios"
        case dominantBroken = "Dominant sevenths, broken", dominantSolid = "Dominant sevenths, solid", diminishedBroken = "Diminished sevenths, broken", diminishedSolid = "Diminished sevenths, solid"
        case dominantArpeggio = "Dominant seventh arpeggios", diminishedArpeggio = "Diminished seventh arpeggios", alternate = "Chords in alternate notes", brokenOctaves = "Broken octaves", third = "Scales a third apart", sixth = "Scales a sixth apart"

        func suits(_ key: MusicKey) -> Bool {
            switch self {
            case .dominantBroken, .dominantSolid, .dominantArpeggio, .third, .sixth: !key.isMinor
            case .diminishedBroken, .diminishedSolid, .diminishedArpeggio: key.isMinor
            case .legato, .staccato, .brokenTriads, .solidTriads, .contrary, .chromatic, .arpeggio, .alternate, .brokenOctaves: true
            }
        }
        /// What is asked for, the easiest first; nothing in a key that it does not suit.
        func targets(in key: MusicKey) -> [Target] { suits(key) ? (key.isMinor ? minor : major)[self]! : [] }
    }

    /// What is asked for on a level.
    struct Target: Hashable {
        let line: Line, level: Level, drill: Drill
        /// Beats a minute; the beat is a quarter in all of them.
        let tempo: Int
        /// Its name in `Speeds`, before the key. Two have the same one if their notes, hands and octaves are the same: what is kept is notes a minute, whatever the note value.
        var id: String { drill.group }
        /// Notes or chords a minute.
        var notes: Int { Int((Double(tempo) * drill.perBeat).rounded()) }
        /// The hands play one after the other.
        var isApart: Bool { drill.exam!.isApart }
        var octaves: Int { drill.octaves }
        var value: String { ["quarter", "eighth", "triplet eighth", "sixteenth"][drill.figure - 1] + (drill.exam!.rests ? " and quarter rest" : "") }
        /// Notes to a beat: 1, 2 or 4; triplets stand with the eighth notes.
        var length: Int { drill.figure == 3 ? 2 : drill.figure }
        /// The key for which its tempo is kept: a chromatic scale is the same in C major and in C minor.
        func key(_ key: MusicKey) -> MusicKey { drill.written(in: key) }
    }

    /// The exercise of each name, as the first level that has it writes it.
    static let drills = Dictionary([major, minor].flatMap(\.values).joined().map { ($0.id, $0.drill) }) { first, _ in first }

    private static let major = targets(isMinor: false), minor = targets(isMinor: true)

    /// Level, hands one after the other (hs) or together (ht), octaves, note value ("rest": a quarter and a quarter rest), tempo; then the chords at the end, or "inverted": the root position, then each inversion.
    private static let table: [(line: Line, shape: Drill.Exam.Shape, touch: Drill.Touch, rows: String)] = [
        (.legato, .pentascale, .legato, "A hs 1 quarter 100, B hs 1 eighth 60"),
        (.legato, .scale, .legato, "B hs 1 eighth 60, 1 hs 2 eighth 69, 2 hs 2 eighth 80, 3 ht 2 eighth 80, 4 ht 2 eighth 92, 5 ht 2 eighth 104, 6 ht 2 sixteenth 60, 7 ht 2 sixteenth 76, 8 ht 4 sixteenth 88, 9 ht 4 sixteenth 104, 10 ht 4 sixteenth 120"),
        (.staccato, .pentascale, .staccato, "A hs 1 quarter 100, B hs 1 eighth 60"),
        (.staccato, .octaves, .staccato, "9 ht 2 sixteenth 60, 10 ht 2 sixteenth 80"),
        (.brokenTriads, .brokenSteps, .plain, "A hs 1 triplet 60"),
        (.brokenTriads, .broken, .plain, "B hs 1 triplet 50, 1 hs 1 triplet 50, 2 hs 1 triplet 60, 3 hs 2 triplet 69, 4 ht 2 triplet 60, 5 ht 2 triplet 66 fifth, 6 ht 2 triplet 80 fifth"),
        (.brokenTriads, .brokenFull, .plain, "7 ht 2 sixteenth 60 fourth, 8 ht 2 sixteenth 80 cadential, 9 ht 2 sixteenth 104 long"),
        (.solidTriads, .steps, .plain, "A hs 1 rest 72"),
        (.solidTriads, .solid, .plain, "1 hs 1 rest 100, 2 hs 1 rest 112, 3 hs 2 rest 120, 4 ht 2 rest 120, 5 ht 2 quarter 66 fifth, 6 ht 2 quarter 80 fifth"),
        (.solidTriads, .solidFull, .plain, "9 ht 2 quarter 80 long, 10 ht 2 quarter 120 long"),
        (.contrary, .contrary, .legato, "B ht 1 eighth 60, 1 ht 2 eighth 69"),
        (.contrary, .formula, .legato, "2 ht 2 eighth 80, 3 ht 2 eighth 80, 4 ht 2 eighth 92, 5 ht 2 eighth 104, 6 ht 2 sixteenth 60, 7 ht 2 sixteenth 76, 8 ht 4 sixteenth 88, 9 ht 4 sixteenth 104"),
        (.chromatic, .scale, .legato, "1 hs 1 eighth 69, 2 hs 1 eighth 80, 3 hs 1 eighth 80, 4 hs 1 eighth 104, 5 ht 1 eighth 104, 6 ht 2 sixteenth 60, 7 ht 2 sixteenth 76, 8 ht 2 sixteenth 88, 9 ht 4 sixteenth 104"),
        (.chromatic, .octaves, .plain, "10 ht 2 sixteenth 80"),
        (.arpeggio, .arpeggio, .plain, "4 hs 2 eighth 72, 5 hs 2 eighth 80, 6 hs 2 eighth 92, 7 ht 2 sixteenth 60 inverted, 8 ht 4 sixteenth 69 inverted, 9 ht 4 sixteenth 84 inverted, 10 ht 4 sixteenth 92 inverted"),
        (.dominantBroken, .broken, .plain, "5 hs 1 eighth 72, 6 hs 2 eighth 88, 7 ht 2 sixteenth 60, 8 ht 2 sixteenth 80, 9 ht 2 sixteenth 104"),
        (.dominantBroken, .alternate, .plain, "10 ht 2 sixteenth 96"),
        (.dominantSolid, .solid, .plain, "5 hs 1 quarter 60, 6 hs 2 quarter 72, 7 ht 2 quarter 80, 8 ht 2 quarter 100, 9 ht 2 quarter 104, 10 ht 2 quarter 120"),
        (.diminishedBroken, .broken, .plain, "6 hs 2 eighth 88, 7 ht 2 sixteenth 60, 8 ht 2 sixteenth 80, 9 ht 2 sixteenth 104"),
        (.diminishedBroken, .alternate, .plain, "10 ht 2 sixteenth 96"),
        (.diminishedSolid, .solid, .plain, "6 hs 2 quarter 72, 7 ht 2 quarter 80, 8 ht 2 quarter 100, 9 ht 2 quarter 104, 10 ht 2 quarter 120"),
        (.dominantArpeggio, .arpeggio, .plain, "6 hs 2 eighth 92, 7 ht 2 sixteenth 60, 8 ht 4 sixteenth 69, 9 ht 4 sixteenth 84 inverted, 10 ht 4 sixteenth 92 inverted"),
        (.diminishedArpeggio, .arpeggio, .plain, "6 hs 2 eighth 92, 7 ht 2 sixteenth 60, 8 ht 4 sixteenth 69, 9 ht 4 sixteenth 84 inverted, 10 ht 4 sixteenth 92 inverted"),
        (.alternate, .alternateFull, .plain, "9 ht 2 sixteenth 80 long, 10 ht 2 sixteenth 96 long"),
        (.brokenOctaves, .brokenOctaves, .legato, "9 ht 2 sixteenth 72, 10 ht 2 sixteenth 92"),
        (.third, .third, .legato, "10 ht 4 sixteenth 104"),
        (.sixth, .sixth, .legato, "10 ht 4 sixteenth 104")]

    /// The scale or chord in a minor key, and the scale that comes after it: natural minor first, then harmonic with it, then harmonic and melodic. The syllabus has contrary motion in C major alone; in minor it is natural on the
    /// first level and harmonic on the second, as the formula pattern after it.
    private static func minor(_ shape: Drill.Exam.Shape, _ level: Level) -> (String, String?) {
        switch shape {
        case .pentascale, .steps, .brokenSteps: ("minor", nil)
        case .scale where level < .two: ("minor", level == .one ? "harmonic" : nil)
        case .scale, .octaves, .brokenOctaves: ("harmonic", "melodic")
        case .contrary: (level == .preparatoryB ? "minor" : "harmonic", nil)
        case .formula, .third, .sixth: ("harmonic", nil)
        default: ("m", nil)
        }
    }

    private static func targets(isMinor: Bool) -> [Line: [Target]] {
        let all = table.flatMap { line, shape, touch, rows in
            rows.components(separatedBy: ", ").map { row -> Target in
                let words = row.components(separatedBy: " "), level = Level(rawValue: ["A": 0, "B": 1][words[0]] ?? Int(words[0])! + 1)!
                var exam = Drill.Exam(shape: shape), drill = Drill()
                (exam.isApart, exam.rests, exam.inverts, exam.close) = (words[1] == "hs", words[3] == "rest", words.last == "inverted", Drill.Exam.Close.allCases.first { "\($0)" == words.last })
                (drill.octaves, drill.figure, drill.touch) = (Int(words[2])!, ["eighth": 2, "triplet": 3, "sixteenth": 4][words[3]] ?? 1, touch)
                (drill.form, drill.motion) = (shape.form, [.contrary: .contrary, .third: .third, .sixth: .sixth][shape] ?? .octave)
                switch line {
                case .chromatic: drill.material = "chromatic"
                case .dominantBroken, .dominantSolid, .dominantArpeggio: drill.material = "V7"
                case .diminishedBroken, .diminishedSolid, .diminishedArpeggio: drill.material = "vii7"
                default: (drill.material, exam.next) = isMinor ? minor(shape, level) : (shape.isChord ? "M" : "major", nil)
                }
                drill.exam = exam
                return Target(line: line, level: level, drill: drill, tempo: Int(words[4])!)
            }
        }
        // In the table a line goes on from shape to shape, and from level to level in each.
        return Dictionary(grouping: all, by: \.line).mapValues { own in own.enumerated().sorted { ($0.element.level, $0.offset) < ($1.element.level, $1.offset) }.map(\.element) }
    }
}
