import Foundation
import Testing

/// What one run writes down, and the one that is kept of it.
@MainActor struct WholeRun {
    /// Names that are drawn anew each time, and what stands in their place.
    var hides: [String: String]
    private var lines: [String] = [], logged = 0

    init(hides: [String: String] = [:]) { self.hides = hides }

    mutating func say(_ text: String) {
        lines += Log.lines[logged...].map { "    log " + $0 }
        logged = Log.lines.count
        lines.append(String(format: "%.2f ", Clock.now - 1000) + text)
    }

    /// What was kept: the files of a folder and the settings, each value on a line of its own.
    mutating func files(_ folder: URL) {
        let all = (FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []).filter { !$0.hasDirectoryPath }.sorted { $0.path < $1.path }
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

    /// Names that are drawn, and the seconds that the Mac took.
    private func plain() -> [String] {
        lines.flatMap { $0.components(separatedBy: "\n") }.map { line in
            var line = line
            for (name, own) in hides { line = line.replacingOccurrences(of: name, with: own) }
            return line.replacing(#/[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}/#, with: "a drawn name").replacing(#/\/[^ ]*a drawn name/#, with: "the folder")
        }
    }

    func compare(_ name: String, _ place: SourceLocation = #_sourceLocation) throws {
        let own = plain(), tree = ProcessInfo.processInfo.environment["TREE"] ?? ".", file = URL(fileURLWithPath: tree).appending(path: "RuleTests/Runs/\(name).txt")
        if ProcessInfo.processInfo.environment["KEEP"] != nil {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            return try (own.joined(separator: "\n") + "\n").write(to: file, atomically: true, encoding: .utf8)
        }
        let kept = try String(contentsOf: file, encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: false).dropLast().map(String.init)
        guard let first = zip(own, kept).enumerated().first(where: { $0.element.0 != $0.element.1 })?.offset ?? (own.count == kept.count ? nil : min(own.count, kept.count)) else { return }
        func around(_ lines: [String]) -> String { lines[max(0, first - 3)..<min(lines.count, first + 4)].map { String($0.prefix(300)) }.joined(separator: "\n") }
        Issue.record("\(name), line \(first + 1) is different. Kept:\n\(around(kept))\nNow:\n\(around(own))", sourceLocation: place)
    }
}
