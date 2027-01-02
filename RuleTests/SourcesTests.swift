import Foundation
import Testing

/// Nothing is taught without a source outside the app: each entry of its tables and each text that explains has a line in Sources.swift, which names the place where it was looked up.
/// A new or changed entry makes this fail with the line that is missing. First it is looked up, then the line is written: a textbook, a syllabus or a published score, never the app itself.
@MainActor struct SourcesTests {
    init() { begin() }

    struct Entry { let place: String, says: String
        /// A short number of the words (FNV-1a), so that a changed text is looked up again.
        var mark: String { String(format: "%08x", says.utf8.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 }) }
    }

    /// A figure as Skill.all has it: "8. 16", "8t> 8t 8t". Swift's own words for it name the fields of the type, and with a new field every rhythm had another mark.
    static func written(_ figure: Figure) -> String {
        figure.signs.map { sign in
            "\(sign.length.type)" + String(repeating: ".", count: sign.length.dots) + ([3: "t", 5: "q", 6: "x", 7: "s", 2: "d", 4: "u"][sign.length.actual] ?? "") + (sign.isRest ? "r" : "") + (sign.isTied ? "~" : "") + (sign.isAccented ? ">" : "")
        }.joined(separator: " ")
    }
    static func written(_ pattern: Pattern) -> String {
        func row(_ numbers: [Int]) -> String { numbers.map(String.init).joined() }
        return "\(pattern.name): up \(row(pattern.up)), down \(row(pattern.down))" + (pattern.printed.isEmpty ? "" : ", fingers \(pattern.printed.map(row).joined(separator: " "))")
    }

    /// All that is taught, by its place: tables as their values, texts as their words.
    static var all: [Entry] {
        func steps(_ all: [(step: Int, alter: Int)]) -> String { all.map { String(repeating: $0.alter < 0 ? "♭" : "♯", count: abs($0.alter)) + "\($0.step + 1)" }.joined(separator: " ") }
        var out = Material.all.map { Entry(place: "material \($0.id)", says: "\($0.name): \(steps($0.steps))" + ($0.down.map { ", down \(steps($0))" } ?? "") + ", \($0.fifths)") }
        out += ChordType.allCases.map { type in Entry(place: "chord \(type.rawValue)", says: type.intervals.map { "\($0.letters + 1)=\($0.semitones)" }.joined(separator: " ")) }
        out += Progression.all.map { Entry(place: "progression \($0.id)", says: $0.label) }
        out += Skill.all.map { skill in Entry(place: "rhythm \(skill.id)", says: "\(skill.name): \(skill.figures.map(written)) \(skill.bars.map(written)) \(skill.metres.map(\.name)) \(skill.about)") }
        out += Metre.common.map { Entry(place: "metre \($0.name)", says: "\($0.lengths) \($0.strong.sorted())") }
        out += Voicing.allCases.map { Entry(place: "voicing \($0.rawValue)", says: "\($0.details) \($0.task)") }
        out += LeadWay.allCases.map { Entry(place: "lead \($0.rawValue)", says: "\($0.details) \($0.task)") }
        out += SoloWay.allCases.map { Entry(place: "solo \($0.rawValue)", says: "\($0.details) \($0.task)") }
        out += Quiz.Kind.allCases.map { Entry(place: "question \($0.rawValue)", says: "\($0.title): \($0.details) \($0.task) \($0.help)") }
        // What is said of each answer, in the key that the app takes for it.
        for (kind, items) in Dictionary(grouping: Quiz.items + Quiz.theory, by: { Quiz.kind($0)! }).sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
            out.append(Entry(place: "answers \(kind.rawValue)", says: items.sorted().map { "\($0) \(Quiz.explained($0) ?? "")" }.joined(separator: "\n")))
        }
        out += Drill.Form.allCases.map { Entry(place: "form \($0.rawValue)", says: $0.about) }
        out += Pattern.ready.map { Entry(place: "pattern \($0.id)", says: written($0)) }
        out += NoteSign.all.map { Entry(place: "sign \($0.id)", says: "\($0.name): \($0.meaning)") }
        out += Guide.glossary.map { Entry(place: "word \($0.word)", says: $0.meaning) }
        out += Style.all.map { own in Entry(place: "style \(own.id)", says: "\(own.name): \(own.details), \(own.kind.rawValue) \(own.metre), \(own.tempo)\(own.isSwung ? ", swung" : ""), right \(own.right), left \(own.left), bass \(own.bass), drums \(own.drums.map { "\($0.key) \($0.strokes)" }), \(own.progressions)") }
        out += Wall.Kind.allCases.map { Entry(place: "wall \($0.rawValue)", says: "\($0.change) \($0.steps) \($0.sign)") }
        out += Changes.named.sorted { $0.key < $1.key }.map { name, own in Entry(place: "changes \(name)", says: own.chords.map { "\(steps([$0.root])) (\(steps($0.tones)))" }.joined(separator: " ")) }
        out += (Guide.wall(Wall.Rule()).rows.map { ("wall guide", $0) } + [Subject.fingers, .others, .performing].flatMap { own in Guide.about(own, Settings()).rows.map { ("about \(own.rawValue)", $0) } })
            .filter { !aboutPages.contains($1.head) }.map { Entry(place: "\($0), \($1.head)", says: $1.text) }
        for (name, places) in [("major", FreeCharts.major), ("minor", FreeCharts.minor)] { out.append(Entry(place: "chart chords of \(name)", says: places.map { "\($0.triad.text) \($0.seventh.text)" }.joined(separator: ", ") + (name == "minor" ? ". " + FreeCharts.minorWords : ""))) }
        out.append(Entry(place: "chart intervals", says: FreeCharts.distances.map { "\($0.keys) \($0.name) \($0.other ?? "") \($0.letters)" }.joined(separator: ", ") + ". " + FreeCharts.distanceWords))
        out.append(Entry(place: "chart circle", says: FreeCharts.near(MusicKey(rawValue: 7)).flatMap(\.names).sorted().joined(separator: " ") + ". " + FreeCharts.circleWords))
        return out + guides
    }

    /// The rows of a guide that say how the page goes on and what of it counts (docs/how-it-judges.md). Every other row, a new one too, teaches.
    static let pages: Set = ["On the page", "What to play", "What the app plays", "What counts", "How it goes on", "What to do", "1. Listen", "2. Copy", "3. Your own", "Trading fours", "The metronome", "1. Find", "2. Tell", "The pedals", "After the answer"]

    /// The same of the page on which a training is set up.
    static let aboutPages: Set = ["How it goes", "When it gets no faster", "By hand", "The cold start", "While you play", "What is said afterwards", "The same music again", "Which music comes", "Where its fingers come from", "Small and large hands", "How fast",
                                  "1. Find the place", "3. Play both ways", "4. The days after", "If it does not help", "What the app knows"]

    /// What a guide can be asked for in each training.
    static var items: [Subject: [String]] {
        [
            .notes: [""], .rapid: [""], .chords: [""], .keys: [""], .passages: [""], .byEar: Quiz.Kind.allCases.compactMap { kind in Quiz.items.first { Quiz.kind($0) == kind } }, .theory: Quiz.Kind.allCases.compactMap { kind in Quiz.theory.first { Quiz.kind($0) == kind } },
            .harmony: Progression.all.map { "\($0.id):close" }, .leads: LeadWay.allCases.map(\.rawValue), .transposing: Transposing.steps.enumerated().map { "\($1.kind.rawValue):\($0 + 1)" },
            .rhythm: Skill.all.flatMap { ["\($0.id):1", "\($0.id):\(Rhythm.piece)"] } + Ratio.ready.map { "\($0.id):1" }, .technique: Material.all.flatMap { own in Drill.usual(own).flatMap { $0 == .reach ? Leap.ready.map { "\(own.id):\($0.id):7" } : $0 == .pattern ? [] : ["\(own.id):\($0.short):7"] } }, .solo: SoloWay.allCases.map { "\(Progression.all[0].id):\($0.rawValue)" },
            .fingers: Fingering.Stage.allCases.map { "\($0.rawValue):1" }, .mistakes: Finding.all, .others: OthersStep.allCases.flatMap { step in (1...3).map { "\(step.rawValue):\($0)" } }]
    }

    /// What the guides teach beside the tables, by training and head: the different texts of all items.
    static var guides: [Entry] {
        let items = Self.items
        // Each of them with all that can stand beside the music.
        let facts = Guide.Facts(key: "D major", isSwung: true, isEither: true)
        return Subject.allCases.flatMap { subject -> [Entry] in
            var heads: [String] = [], texts: [String: [String]] = [:]
            for item in items[subject] ?? [] {
                for row in Guide.of(subject, item, Settings(), facts)?.rows ?? [] where !pages.contains(row.head) {
                    // What is said of an answer, a form or a rhythm stands in its own line already; a progression's row has its name as the head.
                    guard row.text != Quiz.explained(item), !Drill.Form.allCases.contains(where: { $0.rawValue == row.head }), row.head != "What it is" || subject != .rhythm else { continue }
                    let head = subject == .harmony && Harmony.split(item)?.progression.title == row.head ? "the numerals" : row.head
                    if texts[head] == nil { heads.append(head) }
                    if texts[head]?.contains(row.text) != true { texts[head, default: []].append(row.text) }
                }
            }
            return heads.map { Entry(place: "guide \(subject.rawValue), \($0)", says: texts[$0]!.joined(separator: " / ")) }
        }
    }

    @Test func eachEntryAndTextHasItsSource() {
        let all = Self.all, lines = Dictionary(Sources.lines.map { ($0.place, $0) }) { first, _ in first }
        let missing = all.filter { lines[$0.place]?.mark != $0.mark }
        #expect(missing.isEmpty, "Look these up, then write their lines into PianoTraining/Sources.swift:\n\(missing.map { "\($0.place) | \($0.mark) | SOURCE      says: \($0.says)" }.joined(separator: "\n"))")
        let places = Set(all.map(\.place)), old = Sources.lines.map(\.place).filter { !places.contains($0) }
        #expect(places.count == all.count && Sources.lines.count == lines.count && old.isEmpty, "twice or no longer there: \(old)")
    }
    /// The mark is made from all that a rhythm is: read again, what is written of it is the same rhythm.
    @Test func aRhythmIsMarkedByItsWriting() {
        for text in ["8. 16", "4r 8t 8t 8t~", "16q> 16q 16q 16q> 16q", "16x 16s", "8d 8u>"] { #expect(Self.written(Figure(text)) == text) }
        let other = Skill.all.flatMap { $0.figures + $0.bars }.filter { Figure(Self.written($0)) != $0 }
        #expect(other.isEmpty, "\(other)")
    }
    /// A source is an address or a book, by its name; or it says that none was found, and why.
    @Test func eachSourceIsKnown() {
        let odd = Sources.lines.filter { line in line.sources.isEmpty || !line.sources.allSatisfy { ["https://", "book: "].contains(where: (Sources.named[$0] ?? "").hasPrefix) || $0.hasPrefix("none: ") } }
        #expect(odd.isEmpty, "\(odd.map { "\($0.place): \($0.sources)" })")
    }
}
