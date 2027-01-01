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

    /// All that is taught, by its place: tables as their values, texts as their words.
    static var all: [Entry] {
        func steps(_ all: [(step: Int, alter: Int)]) -> String { all.map { String(repeating: $0.alter < 0 ? "♭" : "♯", count: abs($0.alter)) + "\($0.step + 1)" }.joined(separator: " ") }
        var out = Material.all.map { Entry(place: "material \($0.id)", says: "\($0.name): \(steps($0.steps))" + ($0.down.map { ", down \(steps($0))" } ?? "") + ", \($0.fifths)") }
        out += ChordType.allCases.map { type in Entry(place: "chord \(type.rawValue)", says: type.intervals.map { "\($0.letters + 1)=\($0.semitones)" }.joined(separator: " ")) }
        out += Progression.all.map { Entry(place: "progression \($0.id)", says: $0.label) }
        out += Skill.all.map { skill in Entry(place: "rhythm \(skill.id)", says: "\(skill.name): \(skill.figures.map { "\($0)" }) \(skill.bars.map { "\($0)" }) \(skill.metres.map(\.name)) \(skill.about)") }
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
        out += Pattern.ready.map { Entry(place: "pattern \($0.id)", says: "\($0)") }
        out += NoteSign.all.map { Entry(place: "sign \($0.id)", says: "\($0.name): \($0.meaning)") }
        out += Guide.glossary.map { Entry(place: "word \($0.word)", says: $0.meaning) }
        return out
    }

    @Test func eachEntryAndTextHasItsSource() {
        let all = Self.all, lines = Dictionary(Sources.lines.map { ($0.place, $0) }) { first, _ in first }
        let missing = all.filter { lines[$0.place]?.mark != $0.mark }
        #expect(missing.isEmpty, "Look these up, then write their lines into RuleTests/Sources.swift:\n\(missing.map { "\($0.place) | \($0.mark) | SOURCE      says: \($0.says)" }.joined(separator: "\n"))")
        let places = Set(all.map(\.place)), old = Sources.lines.map(\.place).filter { !places.contains($0) }
        #expect(places.count == all.count && Sources.lines.count == lines.count && old.isEmpty, "twice or no longer there: \(old)")
    }
    /// A source is an address, by its name; or it says that none was found, and why.
    @Test func eachSourceIsKnown() {
        let odd = Sources.lines.filter { line in line.sources.isEmpty || !line.sources.allSatisfy { Sources.named[$0]?.hasPrefix("https://") == true || $0.hasPrefix("none: ") } }
        #expect(odd.isEmpty, "\(odd.map { "\($0.place): \($0.sources)" })")
    }
}
