import CryptoKit
import Foundation
import Testing

/// What one run writes down, and the one that is kept of it.
@MainActor struct WholeRun {
    /// Names that are drawn anew each time, and what stands in their place.
    var hides: [String: String]
    private var lines: [String] = [], logged = 0, guides: [Guide?] = [nil]

    init(hides: [String: String] = [:]) { self.hides = hides }

    mutating func say(_ text: String) {
        lines += Log.lines[logged...].map { "    log " + $0 }
        logged = Log.lines.count
        lines.append(String(format: "%.2f ", Clock.now - 1000) + text)
    }

    /// What "What to do" says, where it is another one than before: in full the first time, and by its number when it comes back.
    mutating func say(_ guide: Guide?) {
        guard guide != shown else { return }
        shown = guide
        if let old = guides.firstIndex(of: guide) { return say("what to do: \(old == 0 ? "nothing" : "number \(old)")") }
        guides.append(guide)
        say("what to do, number \(guides.count - 1): \(guide!.title) | \(guide!.task)" + guide!.rows.map { "\n  \($0.head): \($0.text)" }.joined())
    }
    private var shown: Guide?

    /// What was kept: the files of a folder, once all are written (`flush`), and the settings, each value on a line of its own.
    mutating func files(_ folder: URL) {
        let folder = folder.resolvingSymlinksInPath(), all = (FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []).map { $0.resolvingSymlinksInPath() }.filter { !$0.hasDirectoryPath }.sorted { $0.path < $1.path }
        for file in all { say("file \(file.path.dropFirst(folder.path.count))"); ((try? Data(contentsOf: file)).map(Self.text) ?? "?").split(separator: "\n").forEach { lines.append("  " + $0) } }
        for (key, value) in (UserDefaults.standard.persistentDomain(forName: UserDefaults.name) ?? [:]).sorted(by: { $0.key < $1.key }) {
            lines.append("kept \(key): " + ((value as? Data).map(Self.text) ?? "\(value)"))
        }
    }

    /// JSON with its names in order, whole or a line each; anything else as it is, or its length.
    private static func text(_ data: Data) -> String {
        func own(_ data: Data) -> String? { (try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)).flatMap { try? JSONSerialization.data(withJSONObject: $0, options: [.sortedKeys, .fragmentsAllowed]) }.map { String(decoding: $0, as: UTF8.self) } }
        if let whole = own(data) { return whole }
        guard let text = String(data: data, encoding: .utf8) else { return "\(data.count) bytes" }
        return text.split(separator: "\n").map { own(Data($0.utf8)) ?? String($0) }.joined(separator: "\n")
    }

    /// A list of thousands, whole in one line: how it begins, and a number that changes with any sign of the rest.
    private static func short(_ line: String) -> String {
        guard line.utf8.count > 4000 else { return line }
        return line.prefix(1000) + " … \(line.count) signs, all of them: " + SHA256.hash(data: Data(line.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    /// What is read or measured beside everything else says so whenever it is done: before or after a page's own lines, by chance.
    private static let beside = #/ log [\d.]+ (list of pieces: |how far \d+ extracts go: |phrases of \d+ tunes ready |\d+ tunes read in |\d+ extracts of \d+ pieces in |\d+ of \d+ .* lie on .*, found in |a new table of \d{4,} books: |a page of \d+ bars drawn in )/#

    /// Without what differs from run to run or from Mac to Mac: names that are drawn, the time that the Mac took, how much music the app has.
    private func plain() -> [String] {
        lines.flatMap { $0.components(separatedBy: "\n") }.filter { !$0.contains(Self.beside) }.map { line in
            var line = line
            for (name, own) in hides { line = line.replacingOccurrences(of: name, with: own) }
            return Self.short(line.replacing(#/[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}/#, with: "a drawn name")
                .replacing(#/ready in [0-9.]+ ms/#) { _ in "ready" }
                .replacing(#/(\d+\.\d{3})\d+/#) { String($0.output.1) })
        }
    }

    /// Why a text may not be kept: these texts stand in a public repository, and the app's own music is under copyright or gathered. With the made-up music in its place (MadeMusic.swift) none of it can come; the names of
    /// its sources are looked for all the same, as a test may open a file of its own.
    nonisolated static func refused(_ lines: [String], made: Bool) -> String? {
        if !made { return "the app's own music is there: the suite begins with MadeMusic.takesPlace()" }
        return lines.first { $0.contains(source) }.map { "it names a piece of the app's own music: " + $0.prefix(200) }
    }
    /// The simple kind of a word's beginning: the other one sees none after the colon of "whole:ms-12".
    nonisolated(unsafe) private static let source = #/\b(ewld|irb|ms|pdmx|lieder)[-_][\w-]*\d|\b(irb|pdmx)-\w|_piano_sonatas_|__BWV/#.wordBoundaryKind(.simple)

    func compare(_ name: String, _ place: SourceLocation = #_sourceLocation) throws {
        let own = plain()
        if let why = Self.refused(own, made: Bundle.made != nil) { Issue.record("\(name) is not kept, \(why)", sourceLocation: place); return }
        let tree = ProcessInfo.processInfo.environment["TREE"] ?? ".", file = URL(fileURLWithPath: tree).appending(path: "RuleTests/Runs/\(name).txt")
        if ProcessInfo.processInfo.environment["KEEP"] != nil {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            return try (own.joined(separator: "\n") + "\n").write(to: file, atomically: true, encoding: .utf8)
        }
        let kept = try Array(String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n").dropLast())
        guard let first = zip(own, kept).enumerated().first(where: { $0.element.0 != $0.element.1 })?.offset ?? (own.count == kept.count ? nil : min(own.count, kept.count)) else { return }
        func around(_ lines: [String]) -> String { lines[max(0, first - 3)..<min(lines.count, first + 4)].map { String($0.prefix(300)) }.joined(separator: "\n") }
        Issue.record("\(name), line \(first + 1) is different. Kept:\n\(around(kept))\nNow:\n\(around(own))", sourceLocation: place)
    }
}
