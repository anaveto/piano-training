import Foundation
import Testing

/// The texts of RuleTests/Runs stand in a public repository: nothing of the app's own music may be in them. On 2 January 2027 nine of 357 named songs of the app, and one held the notes of four bars of a film theme.
@MainActor struct KeptTextsTests {
    init() { begin() }

    @Test(arguments: ["0.00 whole:ms-7345562: “A Song” · the answer", "  familiar:ewld-1787”", "0.00 backed:irb-Fever in F♯: none", "pdmx__E4uzUdH929oU:1-4", "extract beethoven_piano_sonatas__10-2:10-4", "lieder_6583477"]) func aLineThatNamesTheAppsMusicIsRefused(_ line: String) {
        #expect(WholeRun.refused(["0.00 ready", line], made: true)?.contains(line.trimmingCharacters(in: .whitespaces).prefix(20)) == true)
    }

    @Test func whatIsMadeUpIsKept() {
        #expect(WholeRun.refused(["0.00 whole:made-12: “Tune 12”", "ready in 12 ms-", "extract m38:1-4/3", "played 300 ms - later"], made: true) == nil)
    }

    /// Notes can stand in a text without a name: with the app's own music there nothing is kept at all.
    @Test func withTheAppsOwnMusicNothingIsKept() throws {
        #expect(WholeRun.refused(["0.00 ready"], made: false) != nil)
        try #require(Bundle.made == nil, "this suite runs with the app's own files")
        var run = WholeRun()
        run.say("something")
        withKnownIssue { try run.compare("a text that is never written") }
        #expect(!FileManager.default.fileExists(atPath: Self.folder.appending(path: "a text that is never written.txt").path))
    }

    private static let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["TREE"] ?? ".").appending(path: "RuleTests/Runs")

    /// The texts as they stand there, against every name that the app's files of tunes, extracts and whole songs have.
    @Test(.enabled("this copy has the app's music") { LeadBook.isThere && Library.isThere }) func noneOfThemNamesATuneOrAnExtractOfTheApp() throws {
        let tunes = LeadBook.shared.tunes, ids = Set(tunes.map(\.id) + Library.shared.works.map(\.id)), titles = Set(tunes.map { "“\($0.title)”" }.filter { $0.count > 13 })
        var found: [String] = []
        for file in try FileManager.default.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: nil) where file.pathExtension == "txt" {
            let text = try String(contentsOf: file, encoding: .utf8)
            if let why = WholeRun.refused(text.components(separatedBy: "\n"), made: true) { found.append("\(file.lastPathComponent): \(why)") }
            for word in Set(text.matches(of: #/[\w-]{6,}/#).map { String($0.output) }) where ids.contains(word) && word.contains(#/\d/#) { found.append("\(file.lastPathComponent): \(word)") }
            for title in Set(text.matches(of: #/“[^”\n]{12,80}”/#).map { String($0.output) }) where titles.contains(title) { found.append("\(file.lastPathComponent): \(title)") }
        }
        #expect(found.isEmpty, "\(found.count): \(found.prefix(8))")
    }
}
