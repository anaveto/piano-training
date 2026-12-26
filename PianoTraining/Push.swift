import Foundation
import Observation

/// A session that pushes the speed: faster after so many clean exercises in a row, slower after so many that were not.
struct Push: Codable, Equatable {
    var clean = 2
    var failed = 2
    /// Quarter notes a minute.
    var step = 4

    /// Where such a session stands.
    struct Pace: Equatable {
        var tempo: Int
        var clean = 0, failed = 0
        static let slowest = 20, fastest = 400

        /// Counts an exercise, and says how it goes on.
        mutating func count(_ isClean: Bool, _ push: Push) -> String {
            let now = tempo
            (clean, failed) = isClean ? (clean + 1, 0) : (0, failed + 1)
            if clean >= push.clean { (tempo, clean) = (min(Self.fastest, tempo + push.step), 0) } else if failed >= push.failed { (tempo, failed) = (max(Self.slowest, tempo - push.step), 0) }
            let first = isClean ? "clean at \(now)" : "not clean at \(now)"
            return tempo != now ? "\(first), now \(tempo)" : isClean ? "\(first), \(push.clean - clean) more for \(now + push.step)" : first
        }
    }
}

/// The fastest tempo at which each exercise and each passage was clean, in quarter notes a minute.
@MainActor @Observable
final class Speeds {
    struct Best: Codable, Equatable { let tempo: Int, at: Date }

    static let shared = Speeds()
    private(set) var best: [String: Best]

    init() { best = (UserDefaults.standard.data(forKey: "speeds").flatMap { try? JSONDecoder().decode([String: Best].self, from: $0) }) ?? [:] }

    /// Whether it was never clean as fast before.
    func clean(_ id: String, at tempo: Int) -> Bool {
        guard tempo > best[id]?.tempo ?? 0 else { return false }
        best[id] = Best(tempo: tempo, at: .now)
        UserDefaults.standard.set(try? JSONEncoder().encode(best), forKey: "speeds")
        return true
    }
}
