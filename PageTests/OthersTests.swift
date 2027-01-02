import SwiftUI
import Testing
@testable import PianoTraining

/// Playing with others: the other part above one's own, what is covered or asked for, and what is said at the end. How the app follows and leads is in tools/check-others.swift and tools/check-together.swift.
@MainActor @Suite(.serialized, .shown) struct OthersTests {
    /// Two in time with each other; the test piano is.
    nonisolated static let near = "[0-9]{1,2} thousandths of a second apart.*"
    /// Each step, what is said of it, and how the iPad is held.
    nonisolated static let steps: [(step: OthersStep, stage: Int, says: String, size: CGSize)] = [
        (.strict, 1, near + "(9[0-9]|100)% of your notes in time.*", Drawn.upright), (.goesOn, 2, near + "back in after ([0-9]) of \\2 covered bars?.*", Drawn.across), (.entries, 2, near, Drawn.upright), (.changes, 2, near, Drawn.across),
        (.free, 2, near, Drawn.upright), (.balance, 1, near, Drawn.across), (.leads, 2, ".*you hardly slowed down where the page asks for it.*", Drawn.across), (.turns, 1, near, Drawn.upright), (.band, 2, near, Drawn.across),
        (.trouble, 1, near + "found each other again 1 of 1 time.*", Drawn.upright)]

    init() { for step in ["leave", "exact", "loud"] { Drawn.step(step) } }

    private func open(_ step: OthersStep, _ stage: Int, _ more: String = "", _ size: CGSize = Drawn.upright, _ settings: String = "") async throws -> Visit {
        try await Visit.at(.others, #"{"waitForPedal":false,"autoOthers":false,"gap":16,"others":{"step":"\#(step.rawValue)","stage":\#(stage),"level":2,"share":100,"tries":1\#(more)}\#(settings)}"#, size)
    }

    /// The music stands there with the other part, and at the end one line says how near both were.
    @Test(.enabled(if: Others.isThere, "this copy of the app has no music for two"), arguments: steps) func aStep(_ own: (step: OthersStep, stage: Int, says: String, size: CGSize)) async throws {
        let app = try await open(own.step, own.stage, "", own.size)
        try await app.wait(20, "no music") { app.one("Line 1, ", begins: true) != nil && app.says(own.step.name) }
        app.isClear()
        if own.step == .trouble { try await app.says("The .* (came in a bar late|left out a bar|went back [0-9] bars)", within: 90) }
        try await app.says(own.says, within: 90)
        app.isClear()
        if own.step == .strict { #expect(app.one("Well together") != nil) }
        try await app.close()
    }

    /// One song in one key, four bars of it: in the pause it comes once more, and the next one at once. Then its tune for the player.
    @Test(.enabled(if: Others.isThere, "this copy of the app has no music for two")) func aChosenSong() async throws {
        let piece = try #require(Duets.shared.pieces.first { $0.id == "lieder_6583477" }), title = NSRegularExpression.escapedPattern(for: piece.title)
        var app = try await open(.strict, 1, #","pieces":["\#(piece.id)"],"keys":[-4],"bars":4"#)
        try await app.says(".*\(title), bars [0-9]+ to .*", within: 20)
        try await app.says(Self.near, within: 90)
        for button in ["Once more", "Next"] {
            try await app.tap(button)
            try await app.wait(20, "\(button): it does not come") { app.said(".*\(title), bars [0-9]+ to .*") != nil && app.said(Self.near) == nil }
        }
        try await app.close()
        app = try await open(.strict, 1, #","pieces":["\#(piece.id)"],"part":"tune""#)
        try await app.says(".*\(title).*the tune.*", within: 20)
        app.isClear()
        try await app.says(Self.near, within: 90)
        try await app.close()
    }

    /// The piano part of this song goes farther than 25 keys: there the player has its tune, and is near the other one on the keys that there are.
    @Test(.enabled(if: Others.isThere, "this copy of the app has no music for two")) func onFewKeys() async throws {
        let piece = try #require(Duets.shared.pieces.first { $0.id == "lieder_6583477" }), title = NSRegularExpression.escapedPattern(for: piece.title)
        try await Drawn.onFewKeys {
            let app = try await open(.strict, 1, #","pieces":["\#(piece.id)"]"#, Drawn.upright, #","keyCount":25"#)
            try await app.says(".*\(title).*the tune.*", within: 20)
            app.isClear()
            try await app.says(Self.near + "(9[0-9]|100)% of your notes in time.*", within: 90)
            try await app.close()
        }
    }

    /// The page before it: which pieces and which tunes come, chosen in lists, and what fits none of the choices.
    @Test(.enabled(if: Others.isThere, "this copy of the app has no music for two")) func theChoice() async throws {
        Drawn.step("silent")
        let app = try await Visit(#"{"autoOthers":false,"others":{"step":"strict","stage":1,"level":2}}"#)
        try await app.tap(Subject.others.title)
        app.isClear()
        try await app.scroll(to: "Pieces", .button, begins: true)
        try await app.tap("Pieces", begins: true)
        try await app.wait(10, "the pieces") { app.bar == "Pieces" && app.said("[0-9,]+ to choose from") != nil }
        let row = try #require(app.all.first { $0.traits.contains(.button) && $0.label!.contains("from level") }?.label)
        try await app.tap(row)
        #expect(app.one(row, .selected) != nil && Store.shared.settings.others.pieces.count == 1)
        app.isClear()
        try await app.tap("Clear the choice: all come")
        #expect(app.one(row, .selected) == nil && Store.shared.settings.others.pieces.isEmpty)
        try await app.back()
        try await app.see("Playing with others")
        try await app.close()
    }

    /// The player's own verdict: nothing of how it went, then a bar is marked by a tap, and the app's stands beside it.
    @Test(.enabled(if: Others.isThere, "this copy of the app has no music for two")) func ownVerdictFirst() async throws {
        let app = try await open(.strict, 1, #","bars":4"#, Drawn.upright, #","verdictIn":["others"]"#)
        try await app.see("How did it go?", within: 90)
        #expect(app.said(Self.near) == nil && app.one("Well together") == nil)
        app.isClear()
        Drawn.step("pedal left")
        try await app.see("Where was it? Tap the place, or play its key")
        let line = try #require(app.one("Line 1, ", begins: true)).frame
        try await app.touch(CGPoint(x: line.midX, y: line.midY))
        try await app.see("1 place marked")
        Drawn.step("pedal")
        try await app.wait(5, "the app's verdict") { app.one("You: incorrect. The app: ", begins: true) != nil }
        app.isClear()
        try await app.close()
    }
}
