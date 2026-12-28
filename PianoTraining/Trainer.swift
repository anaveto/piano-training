import Foundation
import Observation

/// The answers since a training was entered, and how many of them were right.
struct Score {
    private(set) var right = 0
    private(set) var answers = 0
    mutating func add(_ correct: Bool) {
        answers += 1
        if correct { right += 1 }
    }
}

var now: Double { ProcessInfo.processInfo.systemUptime }

/// Without a tolerance it ends up to a twentieth later, and a key on the last note of a long row was lost. Where it is stopped in the moment in which it
/// ends, nothing comes after it either: a chord was asked after the page had stopped.
@MainActor func pause(_ seconds: Double) async throws {
    try await Task.sleep(for: .seconds(seconds), tolerance: .zero)
    try Task.checkCancellation()
}
