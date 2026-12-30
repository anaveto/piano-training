import Foundation

private final class Here {}

/// The app's files lie in the bundle of the tests, not in that of the program that runs them.
enum Bundle { static let main = Foundation.Bundle(for: Here.self) }

/// What the app keeps lies apart from the Mac's user, and from the tests that run beside these (tools/rules.sh).
final class UserDefaults: Foundation.UserDefaults, @unchecked Sendable {
    static let name = "org.example.pianotraining.rules" + (ProcessInfo.processInfo.environment["PART"].map { "." + $0 } ?? "")
    private static let own = UserDefaults(suiteName: name)!
    override class var standard: UserDefaults { own }
}

/// Nothing of the Mac's user is read or written.
extension URL { static var applicationSupportDirectory: URL { scratch.appending(path: "Application Support") } }

/// As at the first start of the app: nothing is kept, and no check-up comes first.
@MainActor func begin() {
    UserDefaults.standard.removePersistentDomain(forName: UserDefaults.name)
    UserDefaults.standard.register(defaults: ["checkUp": false])
    settle()
    Waits.shared.end()
    Clock.now = 1000
    Clock.wait = { try await Waits.shared.wait($0) }
}

/// Lets time go by, up to `seconds` or until something is so: whoever waits goes on at the moment for which it waits. As TestClock in https://github.com/pointfreeco/swift-clocks.
@MainActor func go(_ seconds: Double, until isDone: () -> Bool = { false }) async {
    let end = Clock.now + seconds
    await Waits.shared.others()
    while !isDone() {
        guard let next = Waits.shared.next, next <= end else { Clock.now = end; return await Waits.shared.others() }
        Clock.now = max(Clock.now, next)
        Waits.shared.wake()
        await Waits.shared.others()
    }
}

/// Who waits for which moment.
@MainActor final class Waits {
    static let shared = Waits()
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
    func others() async { for _ in 0..<20 { await Task.yield() } }
}
