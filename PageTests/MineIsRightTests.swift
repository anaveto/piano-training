import SwiftUI
import Testing
@testable import PianoTraining

/// The player's own verdict before the app's, on a page of notes, of a question, of a symbol and of improvisation: what stands there while it is asked, and the two side by side.
/// Which mistakes count as found, and what counts at last, is in tools/check-verdict.swift, check-verdict-questions.swift and check-verdict-solo.swift.
@MainActor @Suite(.serialized, .shown) struct MineIsRightTests {
    private let told = "You: (correct|incorrect)\\. The app: (correct|incorrect)\\..*"

    /// The training, what the player says there, how the test piano plays, and settings with which an exercise is short.
    nonisolated static let trainings: [(subject: Subject, says: String, piano: [String], settings: String)] = [
        (.keys, "Correct", [], #""gap":1,"gapSame":1"#), (.notes, "Incorrect", ["perfect"], #""gap":1"#), (.chords, "Incorrect", ["perfect"], #""gap":1"#),
        (.solo, "Incorrect", ["perfect"], #""gap":1,"gapSame":1,"autoSolo":false,"solo":{"chosen":true,"goal":"copy","progressions":["I-V-vi-IV"],"ways":["tones"],"tempo":140,"first":140}"#)]

    /// What the player says is not what the app says; nothing tells that before. "Mine is right" and "Continue" stand beside it, and after the first of them the player's verdict counts and it goes on.
    @Test(arguments: trainings, [Drawn.upright, Drawn.across])
    func mineIsRight(_ own: (subject: Subject, says: String, piano: [String], settings: String), _ size: CGSize) async throws {
        for step in ["loud", "leave"] + own.piano { Drawn.step(step) }
        defer { Drawn.step("leave") }
        let app = try await Visit.at(own.subject, #"{"verdictEverywhere":true,"waitForPedal":false,"options":{},\#(own.settings)}"#, size)
        try await app.see("How did it go?", within: 150)
        app.isClear()
        #expect(app.said(told) == nil && app.all.allSatisfy { !["Correct", "Incorrect"].contains($0.label!) || $0.traits.contains(.button) }, "\(app.all.compactMap(\.label))")
        try await app.press(own.says)
        if app.one("Confirm", .button) != nil {
            app.isClear()
            #expect(app.one("Back", .button) != nil)
            try await app.press("Confirm")
        }
        let said = try await app.says(told, within: 5)
        #expect(said.hasPrefix(own.says == "Correct" ? "You: correct. The app: incorrect." : "You: incorrect. The app: correct."), "\(said)")
        app.isClear()
        #expect(app.one("Mine is right", .button) != nil && app.one("Continue", .button) != nil)
        if size == Drawn.upright { #expect(app.isReached(app.one("Mine is right", .button)) && app.isReached(app.one("Continue", .button))) }
        try await app.press("Mine is right")
        try await app.gone("Mine is right")
        // Where something is said below the music, it says that, too.
        if [.keys, .solo].contains(own.subject) { try await app.says("(?s).*Yours counts\\..*", within: 5) }
        app.isClear()
        try await app.close()
    }

    /// Where both say the same, there is nothing to choose.
    @Test func bothAgree() async throws {
        for step in ["loud", "leave", "perfect"] { Drawn.step(step) }
        defer { Drawn.step("leave") }
        let app = try await Visit.at(.notes, #"{"verdictEverywhere":true,"waitForPedal":false,"options":{}}"#)
        try await app.see("How did it go?", within: 60)
        try await app.tap("Correct")
        #expect(try await app.says(told, within: 5) == "You: correct. The app: correct.")
        #expect(app.one("Mine is right") == nil && app.one("Continue", .button) != nil)
        app.isClear()
        try await app.close()
    }
}
