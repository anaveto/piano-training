import Foundation
import os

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
    takeTurns()
}

/// Every task goes on in the main thread, in its turn, for the whole program and for good: where tests run side by side, one that took it back would do so for the others.
/// Left to the threads of the Mac, a task that is woken goes through another one first: 2,954 of 20,000 came later than the 20 turns of `others`, and the time ran on without them, so that a right chord did not count (`check-session questions`, 1 January 2027).
/// After pointfreeco/swift-concurrency-extras, MainSerialExecutor.swift (MIT).
@MainActor func takeTurns() {
    guard let place = dlsym(dlopen(nil, 0), "swift_task_enqueueGlobal_hook") else { fatalError("this Swift has no swift_task_enqueueGlobal_hook") }
    place.assumingMemoryBound(to: Enqueue?.self).pointee = { job, threads in if isOfTheSystem() { threads(job) } else { MainActor.shared.enqueue(job) } }
}
/// A task that one of the system's own frameworks begins, or one that goes on from there. It keeps its thread: the recognition of text (Vision) stands still until its tasks are over, and in the main thread, where a test asks for it,
/// they would wait for the test (1 January 2027: every test that reads a photo stood).
private func isOfTheSystem() -> Bool {
    if String(cString: __dispatch_queue_get_label(nil)).hasSuffix(".cooperative") { return true }
    var calls = [UnsafeMutableRawPointer?](repeating: nil, count: 8)
    let count = backtrace(&calls, 8), own = calls.prefix(Int(count)).map { Int(bitPattern: $0) }
    return places.withLock { places in
        own.contains { call in
            if let known = places[call] { return known }
            var place = Dl_info()
            let isOne = dladdr(UnsafeRawPointer(bitPattern: call), &place) != 0 && strstr(place.dli_fname, "/PrivateFrameworks/") != nil
            places[call] = isOne
            return isOne
        }
    }
}
/// Whether a place in the program lies in one of the system's own frameworks. Each is looked up once: `dladdr` goes through all names of the program, and for every step of every task that took nearly all of the time
/// (five minutes of practice: 29 s in place of 1, 1 January 2027).
private let places = OSAllocatedUnfairLock(initialState: [Int: Bool]())
private typealias Enqueue = @convention(thin) (UnownedJob, @convention(thin) (UnownedJob) -> Void) -> Void
