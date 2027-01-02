import Foundation
import Testing

/// Tunes that are made up: a bar for each letter, the same one for the same letter.
enum MadeTunes {
    /// Four quarters of each bar, as steps (35 is C5) and signs; "a" holds its second note for an eighth only.
    private static let bars: [Character: [[Int]]] = [
        "A": [[35, 0, 4], [36, 0, 4], [37, 0, 4], [35, 0, 4]], "B": [[39, 0, 4], [38, 0, 4], [37, 0, 4], [36, 0, 4]], "C": [[37, 0, 4], [37, 0, 4], [36, 0, 4], [36, 0, 4]], "D": [[34, 0, 4], [35, 0, 4], [36, 0, 4], [34, 0, 4]],
    ]
    /// In C major, in 4/4. `chords`: one for each bar, by its root, C, F or G; `notes`: bars that stand there in place of the letters' own.
    static func tune(_ form: String, chords: String? = nil, notes: [Character: [[Int]]] = [:]) throws -> Tune {
        let roots: [Character: [Any]] = ["C": [0, 0, ""], "F": [3, 5, ""], "G": [4, 7, "7"]], chords = chords ?? String(repeating: "C", count: form.count)
        let all = try zip(form, chords).map { letter, chord -> [String: Any] in
            let own = try #require(notes[letter] ?? bars[letter]), root = try #require(roots[chord])
            return ["n": own.map { [$0[0], $0[1], $0[2], $0.count > 3 ? $0[3] : 0, 1, 1, 0] }, "c": [[0] + root]]
        }
        let song: [String: Any] = ["time": [4, 4], "sharps": 0, "bars": all, "order": Array(all.indices), "phrases": all.indices.map { 1920 * $0 }], extract: [String: Any] = ["time": [4, 4], "sharps": 0, "bars": all, "level": 1]
        return try JSONDecoder().decode(Tune.self, from: JSONSerialization.data(withJSONObject: ["id": "made", "title": "Made up", "by": "Made for the tests", "styles": ["Folk"], "from": "", "minor": false, "extracts": [extract], "song": song] as [String: Any]))
    }
}

/// A whole tune that is learned by ear: what is asked on the way to it. Each bar of these tunes is a phrase.
@MainActor struct WholeTuneTests {
    init() { begin() }

    /// What is asked and of which phrases, from 1.
    private func steps(_ form: String, _ kind: Quiz.Kind, chords: String? = nil) throws -> [String] {
        try #require(WholeTune(try MadeTunes.tune(form, chords: chords), in: MusicKey(rawValue: 7))).walk(kind).map { "\($0.form) \($0.phrases.lowerBound + 1)-\($0.phrases.upperBound)" }
    }

    /// Each phrase that is new, two in a row, four, and at the end the whole. What sounds like something before is not asked again: neither a phrase nor two or four of them.
    @Test(arguments: [
        ("A", ["listen 1-1", "line 1-1", "free 1-1"]),
        ("AB", ["listen 1-2", "line 1-1", "line 2-2", "free 1-2"]),
        ("ABC", ["listen 1-3", "line 1-1", "line 2-2", "free 1-2", "line 3-3", "free 1-3"]),
        ("ABAB", ["listen 1-4", "line 1-1", "line 2-2", "free 1-2", "free 1-4"]),
        ("ABAC", ["listen 1-4", "line 1-1", "line 2-2", "free 1-2", "line 4-4", "free 3-4", "free 1-4"]),
        ("ABACABAC", ["listen 1-8", "line 1-1", "line 2-2", "free 1-2", "line 4-4", "free 3-4", "free 1-4", "free 1-8"]),
        ("ABACABAD", ["listen 1-8", "line 1-1", "line 2-2", "free 1-2", "line 4-4", "free 3-4", "free 1-4", "line 8-8", "free 7-8", "free 5-8", "free 1-8"]),
    ]) func whatCameBeforeIsNotAskedAgain(_ form: String, _ steps: [String]) throws { #expect(try self.steps(form, .whole) == steps) }

    /// With its bass or its chords the same tune over other chords is another one, and is asked again; the tune alone is the same.
    @Test(arguments: [(Quiz.Kind.roots, "bass"), (.backed, "chords")]) func overOtherChordsItIsNew(_ kind: Quiz.Kind, _ form: String) throws {
        let first = ["\(form) 1-1", "free 1-1", "\(form) 2-2", "free 2-2", "free 1-2"]
        #expect(try steps("ABAB", kind, chords: "CGCG") == first + ["free 1-4"])
        #expect(try steps("ABAB", kind, chords: "CGFG") == first + ["\(form) 3-3", "free 3-3", "free 3-4", "free 1-4"])
        #expect(try steps("ABAB", .whole, chords: "CGFG") == steps("ABAB", .whole))
    }
}
