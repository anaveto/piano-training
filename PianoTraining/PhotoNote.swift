import Foundation

/// One reading of a photo from its start to its end, for the time when something in it was wrong: each step is a line in the log with the number of the reading,
/// and the pictures and what the reader wrote lie beside the log under the same number.
final class PhotoNote: Sendable {
    let number: Int
    private let began = Date()

    /// `source`: where the pictures come from.
    init(_ source: String) {
        number = UserDefaults.standard.integer(forKey: "photoNumber") + 1
        UserDefaults.standard.set(number, forKey: "photoNumber")
        say("from \(source)")
    }

    func say(_ text: String) { log.notice("photo \(self.number): \(text, privacy: .public), after \(String(format: "%.1f", -self.began.timeIntervalSinceNow), privacy: .public) s") }

    func keep(_ data: Data?, _ name: String) {
        guard let data else { return say("\(name) could not be written") }
        log.keep(data, "photo-\(number)-\(name)")
    }
}

/// To be exchanged for the one call of the whole app (branch log35).
extension Log {
    private static let folder = URL.libraryDirectory.appending(path: "Logs/kept"), most = 200_000_000

    /// A file beside the log, in the folder of its day. The oldest go when all are too large.
    func keep(_ data: Data, _ name: String) {
        let day = Self.folder.appending(path: Date.now.formatted(.iso8601.year().month().day())), files = FileManager.default
        do {
            try files.createDirectory(at: day, withIntermediateDirectories: true)
            try data.write(to: day.appending(path: name))
        } catch { return self.error("\(name) not kept: \(error)") }
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
        let all = (files.enumerator(at: Self.folder, includingPropertiesForKeys: Array(keys))?.allObjects as? [URL] ?? []).compactMap { url in (try? url.resourceValues(forKeys: keys)).flatMap { own in own.fileSize.map { (url, $0, own.contentModificationDate ?? .distantPast) } } }
        var size = 0
        for (url, own, _) in all.sorted(by: { $0.2 > $1.2 }) {
            size += own
            if size > Self.most { try? files.removeItem(at: url) }
        }
    }
}
