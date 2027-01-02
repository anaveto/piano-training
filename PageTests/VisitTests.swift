import SwiftUI
import Testing
@testable import PianoTraining

/// How the page tests wait: on a full Mac they fail only for what the app does.
@MainActor @Suite(.serialized, .shown) struct VisitTests {
    /// The look at the page takes longer than the limit; what the app did meanwhile is still seen.
    @Test func aSlowLook() async throws {
        let app = try await Visit(on: Text("A page"))
        var isDone = false
        try await app.wait(0.2, "what the app did during the look") {
            if !isDone { Thread.sleep(forTimeInterval: 0.3); /* fixed wait: it is the slow look */ DispatchQueue.main.async { isDone = true }; return false }
            return true
        }
        try await app.close()
    }

    /// The Mac stands still for longer than the limit, and only then the app has its turn.
    @Test func aStandstill() async throws {
        let app = try await Visit(on: Text("A page"))
        var isDone = false
        DispatchQueue.main.async { Thread.sleep(forTimeInterval: 1.5); /* fixed wait: it is the standstill */ DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { isDone = true } }
        try await app.wait(1, "what the app did after the standstill") { isDone }
        try await app.close()
    }

    /// The app itself computes for too long: that is its fault, and is told.
    @Test func theAppIsBusy() async throws {
        let app = try await Visit(on: Text("A page"))
        var isDone = false
        DispatchQueue.main.async { let end = Patience.now + 1.5; while Patience.now < end {}; DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { isDone = true } }
        await withKnownIssue { try await app.wait(1, "what the app did after its work") { isDone } }
        try await app.close()
    }

    /// Work for twice as many threads as there are processors: each has one for a tenth of a second, and so much goes by, however long the Mac takes for it.
    @Test func whatTheMacTakesLongerForCountsNoLonger() async throws {
        let all = DispatchGroup(), count = 2 * ProcessInfo.processInfo.activeProcessorCount, start = Patience.now
        for _ in 0..<count {
            let one = Thread {
                let own = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
                while clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - own < 100_000_000 {}
                all.leave()
            }
            all.enter(); one.qualityOfService = .utility; one.start()
        }
        await withCheckedContinuation { done in all.notify(queue: .main) { done.resume() } }
        let went = Patience.now - start
        #expect(went > 0.05 && went < 0.3, "\(went) s")
    }

    /// Asleep, the time goes by; with a processor of its own, too; of ten seconds ready with one for half a second, that half a second does; three threads that share one processor wait for it together.
    @Test(arguments: [(0.0, 0.0, 1.0), (10, 10, 1), (0.5, 10, 0.05), (10, 30, 1.0 / 3), (1, 2, 0.9)]) func whatCounts(_ got: Double, _ wanted: Double, _ share: Double) {
        #expect(abs(Patience.share(of: 10, got: got, wanted: wanted) - share) < 1e-9)
    }

    /// A limit by the clock of the Mac fails on a full one: none stands in these tests. What waits for a number of seconds says why.
    @Test func noLimitGoesByTheMacsClock() throws {
        let folder = URL(filePath: #filePath).deletingLastPathComponent()
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).filter { $0.pathExtension == "swift" && !["Patience.swift", "VisitTests.swift"].contains($0.lastPathComponent) }
        #expect(files.count > 40)
        for file in files {
            for (number, line) in try String(contentsOf: file, encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
                let isClock = ["ContinuousClock", "timeIntervalSinceNow", "Date.now <", "SuspendingClock"].contains { line.contains($0) }
                #expect(!isClock && (!line.contains("Task.sleep") || line.contains("fixed wait: ")), "\(file.lastPathComponent):\(number + 1): \(line.trimmingCharacters(in: .whitespaces))")
            }
        }
    }

    /// The main thread answers no more: that is told from another one.
    @Test func anAppThatNoLongerAnswers() async throws {
        let told = DispatchSemaphore(value: 0)
        let answers = Answers(most: 0.3, every: 0.02) { told.signal() }
        #expect(told.wait(timeout: .now() + 600) == .success)
        _ = answers
    }

    /// A page that comes stands there at once and nothing on it moves, but it is not through yet: until then a touch goes to the page that is left, and is lost. It is not at rest before.
    @Test func aPageThatStillComes() async throws {
        let drawn = Drawn(Text("The page before"), Drawn.upright), slow = Slow(), next = UIHostingController(rootView: Button("Next") {})
        (next.modalPresentationStyle, next.transitioningDelegate) = (.custom, slow)
        UIView.setAnimationsEnabled(true)
        defer { UIView.setAnimationsEnabled(false) }
        drawn.window.rootViewController!.present(next, animated: true)
        try await drawn.settle()
        #expect(slow.isThrough)
        #expect(drawn.controls.map(\.name) == ["Next"])
        drawn.close()
    }

    /// Puts the next page there at once, and says a second later that it has come.
    private final class Slow: NSObject, UIViewControllerTransitioningDelegate, UIViewControllerAnimatedTransitioning {
        private(set) var isThrough = false
        func animationController(forPresented presented: UIViewController, presenting: UIViewController, source: UIViewController) -> (any UIViewControllerAnimatedTransitioning)? { self }
        func transitionDuration(using context: (any UIViewControllerContextTransitioning)?) -> TimeInterval { 1 }
        func animateTransition(using context: any UIViewControllerContextTransitioning) {
            let page = context.view(forKey: .to)!
            page.frame = context.containerView.bounds
            context.containerView.addSubview(page)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {   // fixed wait: it is the slow change of page
                self.isThrough = true
                context.completeTransition(true)
            }
        }
    }
}
