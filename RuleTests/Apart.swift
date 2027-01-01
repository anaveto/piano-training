import Foundation
import os

private final class Here {}

/// The app's files lie in the bundle of the tests, not in that of the program that runs them.
enum Bundle { static let main = Foundation.Bundle(for: Here.self) }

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

/// As at the first start of the app: nothing is kept, no check-up comes first, and what the test before left playing has stopped: with the time set back it held the thread for minutes. The same draws come in each run.
@MainActor func begin() {
    if let lacking { print("error: wrong start: \(lacking)"); exit(2) }
    Chance.begin()
    Hand.stopAll()
    UserDefaults.standard.removePersistentDomain(forName: UserDefaults.name)
    UserDefaults.standard.register(defaults: ["checkUp": false])
    settle()
    // The app's own list would bring a new piece into every session; a test about pieces sets its own.
    PieceTurns.shared.offers = { [] }
    Gate.open()
    Waiting.shared.end()
    Clock.now = 1000
    Clock.wait = { try await Waiting.shared.wait($0) }
    (EarMusic.shared, EarMusic.readsBeside) = (EarMusic(), false)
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

/// A gate before the work that is handed to other threads, for a test that looks while it is not done yet. `hold` lets one piece of it after another through until something is so; the rest waits for `open`.
/// All of it goes through the main thread here (`takeTurns`), and would be over before the test has looked. While the gate is closed the test may wait for the main thread alone, not with `Task.yield`.
@MainActor enum Gate {
    private typealias Enqueue = @convention(thin) (UnownedJob, @convention(thin) (UnownedJob) -> Void) -> Void
    private nonisolated static let held = OSAllocatedUnfairLock<[UnownedJob]>(initialState: [])

    /// False: all of it is done, and it never was so.
    static func hold(until isSo: () -> Bool) async -> Bool {
        dlsym(dlopen(nil, 0), "swift_task_enqueueGlobal_hook")!.assumingMemoryBound(to: Enqueue?.self).pointee = { job, _ in held.withLock { $0.append(job) } }
        await Waiting.shared.others()
        while !isSo() {
            guard let next = held.withLock({ $0.isEmpty ? nil : $0.removeFirst() }) else { return false }
            MainActor.shared.enqueue(next)
            await Waiting.shared.others()
        }
        return true
    }

    static func open() {
        takeTurns()
        held.withLock { all in defer { all = [] }; return all }.forEach(MainActor.shared.enqueue)
    }
}
