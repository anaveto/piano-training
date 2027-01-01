import SwiftUI
import Testing
@testable import PianoTraining

/// Sight reading with whole pieces as it stands on the iPad: the two settings on its page, and the music in every size of window. What comes, and how it is judged, stands in RuleTests/WholePiecesTests.swift.
@MainActor @Suite(.serialized, .enabled(if: Library.hasWholes, "this copy of the app has no whole pieces")) struct WholePiecesPageTests {
    nonisolated static let sizes = [Drawn.upright, Drawn.across, CGSize(width: 744, height: 1133), CGSize(width: 1133, height: 744), CGSize(width: 1024, height: 1366), CGSize(width: 585, height: 820), CGSize(width: 400, height: 1180)]

    init() { Drawn.step("silent") }

    /// The app tells which music it took.
    private func begins(_ app: Visit, after told: Int) async throws { try await app.wait(30, "no whole piece") { Visit.told(":whole") > told && app.one("Line 1, ", begins: true) != nil } }

    /// Both are set by hand, without Automatic: pieces in place of extracts, and half a minute more; then one begins.
    @Test func theyAreChosenByHand() async throws {
        let app = try await Visit(#"{"autoKeys":false,"levelHigh":100,"waitForPedal":false}"#)
        try await app.tap(Subject.keys.title)
        try await app.scroll(to: "Whole pieces", .button)
        try await app.tap("Whole pieces")
        #expect(Store.shared.settings.readsWhole && Store.shared.settings.wholeMost == 180)
        try await app.scroll(to: "Longest whole piece", begins: true)
        #expect(app.says("3 minutes"))
        try await app.step("Longest whole piece", up: true)
        #expect(Store.shared.settings.wholeMost == 210 && app.says("3 minutes 30 seconds"))
        let told = Visit.told(":whole")
        try await app.tap("Start")
        try await begins(app, after: told)
        try await app.close()
    }

    /// No word is cut and nothing lies on anything else, in time and in free tempo.
    @Test(arguments: sizes, [false, true]) func inEverySize(_ size: CGSize, _ isFree: Bool) async throws {
        let told = Visit.told(":whole"), app = try await Visit.at(.keys, #"{"autoKeys":false,"readsWhole":true,"readsFree":\#(isFree),"levelHigh":100,"gap":4,"gapSame":4,"waitForPedal":false}"#, size)
        try await begins(app, after: told)
        app.isClear()
        try await app.close()
    }
}
