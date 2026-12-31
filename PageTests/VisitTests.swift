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
}
