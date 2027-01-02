import Foundation
import os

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

/// What of these lies on few keys is known: it is looked for beside everything else.
@MainActor func known(_ subject: Subject, _ items: [String], on room: Room) async {
    let own = Lying.of(subject)!
    while !own.knows(items, on: room) { await withCheckedContinuation { told in own.measure(items, on: room) { told.resume() } } }
}

/// A question's answer is counted once its picture stands (`AfterPicture`).
@MainActor func counted() async { await go(AfterPicture.moment + 0.01) }

/// All that is looked for on the keys that are set.
@MainActor func known(_ settings: Settings) async {
    await known(.technique, settings.technique.items + Settings().technique.items, on: settings.room)
    await known(.harmony, settings.harmony.items(settings.chordSource), on: settings.room)
}

/// As at the first start of the app: nothing is kept, no check-up comes first, and what the test before left playing has stopped: with the time set back it held the thread for minutes. The same draws come in each run.
@MainActor func begin() {
    if let lacking { print("error: wrong start: \(lacking)"); exit(2) }
    Chance.begin()
    Today.held = nil
    Hand.stopAll()
    Store.shared.settings = Settings()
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
    PageDrawing.runs = { $0() }
    Library.given = nil
    noNotices()
}

/// Something beside the test has its part in it: waits until it is so, and no longer than it takes to see that it never comes. What counts is the time in which the others had their turn, and not the clock: on a full Mac one piece
/// of work on the main thread took all of the twenty seconds, and the test gave up before its own work had begun (2 January 2027).
@discardableResult func comes(within seconds: Double = 20, isolation: isolated (any Actor)? = #isolation, _ isSo: () -> Bool) async -> Bool {
    var left = seconds, last = ProcessInfo.processInfo.systemUptime
    while !isSo(), left > 0 {
        await Task.yield()
        let now = ProcessInfo.processInfo.systemUptime
        (left, last) = (left - min(0.001, now - last), now)
    }
    return isSo()
}

/// No message stands or waits of the test before, and none of its practice counts towards a break.
@MainActor func noNotices() {
    let all = Notices.shared
    repeat {
        all.dismiss()
        // The first place after one that held the work brings none.
        all.gap(breakAfter: 0, now: .distantFuture)
        all.gap(breakAfter: 0, now: .distantFuture)
    } while all.open != nil
    (all.settings, all.breakAfter, all.isAtWork) = (Settings(), 0, false)
}

/// Pages that are drawn beside the main thread wait here until the test lets them be drawn.
@MainActor final class HeldPages {
    private(set) var all: [@Sendable () -> Void] = [], count = 0
    init() { PageDrawing.runs = { [unowned self] in all.append($0); count += 1 } }
    func draw() { let own = all; all = []; own.forEach { $0() } }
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

/// What stands before the gate, and whether it is the test itself that goes on. No members of the gate: the hook takes a function that holds nothing.
private let held = OSAllocatedUnfairLock<[UnownedJob]>(initialState: [])
private nonisolated(unsafe) var isOwn = false

/// A gate before the work that is handed to other threads, for a test that looks while it is not done yet. `hold` lets one piece of it after another through until something is so; the rest waits for `open`.
/// All of it goes through the main thread here (`takeTurns`), and would be over before the test has looked. While the gate is closed the test waits with `turns` alone: what is woken goes where that work goes,
/// and a test that waited otherwise would stand before its own gate.
@MainActor enum Gate {
    private typealias Enqueue = @convention(thin) (UnownedJob, @convention(thin) (UnownedJob) -> Void) -> Void

    /// False: all of it is done, and it never was so.
    static func hold(until isSo: () -> Bool) async -> Bool {
        dlsym(dlopen(nil, 0), "swift_task_enqueueGlobal_hook")!.assumingMemoryBound(to: Enqueue?.self).pointee = { job, _ in
            if Thread.isMainThread, isOwn { MainActor.shared.enqueue(job) } else { held.withLock { $0.append(job) } }
        }
        await turns()
        while !isSo() {
            guard let next = held.withLock({ $0.isEmpty ? nil : $0.removeFirst() }) else { return false }
            MainActor.shared.enqueue(next)
            await turns()
        }
        return true
    }

    /// As `Waiting.others`, before a closed gate.
    static func turns() async {
        for _ in 0..<20 { await withCheckedContinuation { next in DispatchQueue.main.async { isOwn = true; next.resume(); isOwn = false } } }
    }

    static func open() {
        takeTurns()
        held.withLock { all in defer { all = [] }; return all }.forEach(MainActor.shared.enqueue)
    }
}
