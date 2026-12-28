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
        say("\(name) is kept as \(log.keep(data, "photo-\(number)-\(name)"))")
    }
}
