import Foundation

private final class Here {}

/// The app's files lie in the bundle of the tests, not in that of the program that runs them; or in the folder that a suite has made before anything asked for one of them (MadeMusic.swift).
enum Bundle {
    nonisolated(unsafe) static var made: URL?, isRead = false
    static let main = { isRead = true; return made.flatMap(Foundation.Bundle.init(url:)) ?? Foundation.Bundle(for: Here.self) }()
}

/// What the app keeps lies in the folder of these tests, apart from the Mac's user and from other tests that run at the same time, of this tree or of another.
final class UserDefaults: Foundation.UserDefaults, @unchecked Sendable {
    static let name = {
        try! FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        return scratch.appending(path: "kept").path
    }()
    private static let own = UserDefaults(suiteName: name)!
    override class var standard: UserDefaults { own }
}

/// Nothing of the Mac's user is read or written.
extension URL {
    static var applicationSupportDirectory: URL { scratch.appending(path: "Application Support") }
    /// The app takes the books in it, and moves them.
    static let documentsDirectory = folder("Documents"), cachesDirectory = folder("Caches")
    private static func folder(_ name: String) -> URL {
        let own = scratch.appending(path: name)
        try! FileManager.default.createDirectory(at: own, withIntermediateDirectories: true)
        return own
    }
}

/// The day and hour, where a test sets it: what is kept with its date is the same in each run then.
enum Today { nonisolated(unsafe) static var held: Date? }
extension Date {
    static var now: Date { Today.held ?? Date(timeIntervalSinceReferenceDate: CFAbsoluteTimeGetCurrent()) }
    init() { self = .now }
}

/// As at the first start of the app: nothing is kept, no check-up comes first, and what the test before left playing has stopped: with the time set back it held the thread for minutes. The same draws come in each run.
@MainActor func begin() {
    if let lacking { print("error: wrong start: \(lacking)"); exit(2) }
    Chance.begin()
    Today.held = nil
    Hand.stopAll()
    UserDefaults.standard.removePersistentDomain(forName: UserDefaults.name)
    UserDefaults.standard.register(defaults: ["checkUp": false])
    settle()
    Waiting.shared.end()
    Clock.now = 1000
    Clock.wait = { try await Waiting.shared.wait($0) }
}

/// What the bundle of the tests lacks. Without it every sheet is empty, and the first test that takes its first row would end the program without a word (31 December 2026).
@MainActor private let lacking: String? = {
    let engraver = Bundle.main.url(forResource: "data", withExtension: nil).flatMap(Engraver.init)
    guard let engraver, (try? sheet([(0, "C4:1")]).engraved(engraver))?.piece.notes.contains(where: { $0.key == 60 }) == true else { return "the engraving library does not draw a note (Verovio/data in the bundle)" }
    return Library.isThere ? nil : "the app's music is not in the bundle (docs/music-files.md)"
}()

/// Lets time go by, up to `seconds` or until something is so: whoever waits goes on at the moment for which it waits. As TestClock in https://github.com/pointfreeco/swift-clocks.
@MainActor func go(_ seconds: Double, until isDone: () -> Bool = { false }) async {
    let end = Clock.now + seconds
    await Waiting.shared.others()
    while !isDone() {
        guard let next = Waiting.shared.next, next <= end else { Clock.now = end; return await Waiting.shared.others() }
        Clock.now = max(Clock.now, next)
        Waiting.shared.wake()
        await Waiting.shared.others()
    }
}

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
