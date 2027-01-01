import Foundation

/// Who waits for which moment.
@MainActor final class Waiting {
    static let shared = Waiting()
    private var all: [(id: UUID, at: Double, go: CheckedContinuation<Void, any Error>)] = []
    var next: Double? { all.map(\.at).min() }

    func wait(_ seconds: Double) async throws {
        let id = UUID(), at = Clock.now + max(0, seconds)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (go: CheckedContinuation<Void, any Error>) in
                if Task.isCancelled { go.resume(throwing: CancellationError()) } else { all.append((id, at, go)) }
            }
        } onCancel: { Task { @MainActor in self.end { gone in gone == id } } }
    }

    /// The first of those whose time has come: one at a time, as they would in the app.
    func wake() {
        guard let first = all.indices.min(by: { all[$0].at < all[$1].at }), all[first].at <= Clock.now else { return }
        all.remove(at: first).go.resume()
    }

    func end(_ which: (UUID) -> Bool = { _ in true }) {
        let gone = all.filter { which($0.id) }
        all.removeAll { which($0.id) }
        gone.forEach { $0.go.resume(throwing: CancellationError()) }
    }

    /// The tasks that were woken or begun do what they have to do until they wait or are over.
    /// Each turn goes through the queue of the main thread, in which they stand: `Task.yield` did not wait for them, and in an optimised build the time ran on before the next question was asked.
    func others() async { for _ in 0..<20 { await withCheckedContinuation { next in DispatchQueue.main.async { next.resume() } } } }
}

/// Lets time go by in a program that has no turns of its own, up to `seconds` or until something is so, as `go` does in the rule tests: whoever waits goes on at its moment, and none of it takes any time.
/// Where nobody waits for a moment, the rest is at work on another thread or waits by the Mac's clock: then the time goes by as it does there; until something is so, on a Mac with much else to do, as many looks as it has time for otherwise.
@MainActor func wait(_ seconds: Double, until isDone: () -> Bool) { pass(seconds, looks: true, isDone) }
@MainActor func wait(_ seconds: Double) { pass(seconds, looks: false) { false } }
@MainActor private func pass(_ seconds: Double, looks: Bool, _ isDone: () -> Bool) {
    func others() { for _ in 0..<20 { RunLoop.main.run(mode: .default, before: .distantPast) } }
    let end = Clock.now + seconds
    others()
    while !isDone(), Clock.now < end {
        if let next = Waiting.shared.next, next <= end {
            Clock.now = max(Clock.now, next)
            Waiting.shared.wake()
        } else if Waiting.shared.next != nil || isDone() {
            Clock.now = end
        } else {
            let turn = Date.now
            RunLoop.main.run(mode: .default, before: .now + 0.001)
            Clock.now += looks ? min(0.001, -turn.timeIntervalSinceNow) : -turn.timeIntervalSinceNow
        }
        others()
    }
}

/// From here on the time stands still but for what `wait` and the program move it.
@MainActor func hold() {
    Clock.now = Clock.now
    Clock.wait = { try await Waiting.shared.wait($0) }
}
