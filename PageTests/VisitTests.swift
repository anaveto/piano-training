import SwiftUI
import Testing
@testable import PianoTraining

/// How the page tests wait: on a full Mac they fail only for what the app does.
@MainActor @Suite(.serialized) struct VisitTests {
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
        DispatchQueue.main.async { let end = Date.now + 1.5; while Date.now < end {}; DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { isDone = true } }
        await withKnownIssue { try await app.wait(1, "what the app did after its work") { isDone } }
        try await app.close()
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
