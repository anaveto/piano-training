import SwiftUI
import Testing
@testable import PianoTraining

/// A training at work while the menu of the settings lies over it.
@MainActor @Suite(.serialized, .shown) struct WorkTests {
    /// Opens the menu, stays so many seconds, and closes it.
    private func menu(_ app: Visit, _ title: String? = nil, _ seconds: Double = 0, _ place: SourceLocation = #_sourceLocation) async throws {
        try await app.tap("Settings", .button, place)
        try await app.wait(5, "the menu", place) { app.bar != nil && app.one("Home screen and daily targets") == nil && (title == nil || app.bar == title) }
        try await Task.sleep(for: .seconds(seconds))   // fixed wait: how long the menu stays open
        try await app.tap("Done", .button, place)
        try await app.wait(5, "the menu does not close", place) { app.drawn.window.rootViewController?.presentedViewController == nil }
    }

    /// What stands ready stays so, what is counted off is counted off again, what is played goes on by itself, and a pause stays one.
    @Test func staysAsItWas() async throws {
        Drawn.step("silent")
        // Before free tempo nothing is counted off otherwise.
        let app = try await Visit(#"{"countsFree":true}"#)
        try await app.tap("Rhythm")
        try await app.tap("Start")
        try await menu(app, "Rhythm")
        try await app.see("Begin")
        Drawn.step("pedal")
        try await app.see("Count 1", within: 15)
        try await menu(app, "Rhythm")
        try await app.see("Count 1", within: 15)
        // Nobody plays: the round in free tempo stays.
        try await app.wait(15, "Done") { app.one("Done", .button)?.isHittable == true }
        try await menu(app, "Rhythm")
        try await app.wait(15, "it does not go on by itself") { app.one("Done", .button)?.isHittable == true && app.one("Pause") != nil && app.one("Continue") == nil }
        try await app.tap("Pause")
        try await menu(app, "Rhythm")
        try await app.see("Continue")
        try await app.close()
    }

    /// What is changed in the menu reaches the exercise under it, which gives its place to another one and says so, and the page before it.
    @Test func aChangeReachesTheExercise() async throws {
        Drawn.step("silent")
        let app = try await Visit()
        try await app.tap("Rhythm")
        try await app.tap("Start")
        try await app.tap("Begin")
        try await app.wait(15, "Done") { app.one("Done", .button)?.isHittable == true }
        #expect(!app.says("the new settings"))
        try await app.tap("Settings")
        try await app.wait(5, "the menu") { app.bar == "Rhythm" }
        try await app.turn("Automatic")
        try await app.tap("Done")
        try await app.wait(5, "nothing is said of the exercise that went") { app.says("the new settings") && app.says("Free tempo, round 1") }
        try await app.back()
        try await app.see("Automatic")
        #expect(app.one("Automatic")?.value == "0")
        try await app.close()
    }

    private func isOff(_ app: Visit, _ button: String) -> Bool { app.one(button, .button)?.traits.contains(.notEnabled) == true }

    /// "the button should also be disabled until you've played it through": until then the pedal pauses a round in free tempo and goes on with it; after the last note it ends the round, and the beat follows.
    @Test func aFreeRoundEndsOnceItWasPlayed() async throws {
        Drawn.step("silent")
        Made.begin()
        var piece = Made.piece(2, hasLeft: false)
        piece.excerpts = [Excerpt(id: piece.id + "/1", bars: 0..<2)]
        Pieces.shared.save(piece)
        let keys = piece.sheet.bars.flatMap { $0.voices[0].events.flatMap(\.pitches).map(\.key) }
        try #require(keys.count == 8)
        let app = try await Visit()
        try await app.scroll(to: "Learn a piece", .button)
        try await app.tap("Learn a piece")
        try await app.tap("Start")
        try await app.see("Begin")
        Drawn.step("pedal")
        try await app.wait(15, "Done") { app.one("Done", .button)?.isHittable == true }
        #expect(isOff(app, "Done"))
        try await app.strike(keys.dropLast().map { [$0] })
        Drawn.step("pedal")
        try await app.see("Continue")
        Drawn.step("pedal")
        try await app.see("Pause")
        #expect(isOff(app, "Done"))
        try await app.strike([[keys[7]]])
        try await app.wait(5, "all was played") { app.one("Done", .button) != nil && !isOff(app, "Done") }
        app.isClear()
        Drawn.step("pedal")
        try await app.gone("Done")
        #expect(app.says("Free tempo: ") && app.one("Pause") != nil)
        try await app.close()
    }

    /// "there are skip buttons anyway": Skip brings another exercise where Done is still grey.
    @Test func skipBringsAnother() async throws {
        Drawn.step("silent")
        let app = try await Visit(#"{"waitForPedal":false}"#)
        func name() -> String? { app.all.compactMap(\.label).first { $0.contains("Free tempo, round 1") }?.components(separatedBy: "\n")[0] }
        try await app.tap("Scales and exercises")
        try await app.tap("Start")
        try await app.wait(15, "Done") { app.one("Done", .button)?.isHittable == true }
        let first = try #require(name())
        #expect(isOff(app, "Done"))
        try await app.tap("Skip")
        try await app.wait(15, "another exercise") { name().map { $0 != first } == true && app.one("Done", .button)?.isHittable == true }
        try await app.close()
    }

    /// The first time in a training it begins with a check-up: its question stands there again after the menu.
    @Test func aCheckUpWaits() async throws {
        Drawn.step("silent")
        UserDefaults.standard.set(true, forKey: "checkUp"); defer { UserDefaults.standard.removeObject(forKey: "checkUp") }
        let app = try await Visit()
        // Its number: "Listen" and "Play the note" behind it come and go.
        func question() -> String? { app.all.compactMap(\.label).first { $0.hasPrefix("Check-up, question") }?.components(separatedBy: ":")[0] }
        try await app.tap("Notes and chords by ear")
        try await app.tap("Begin")
        try await app.wait(10, "a question") { question() != nil }
        let asked = question()
        try await menu(app, "Notes and chords by ear")
        try await app.wait(5, "the check-up is gone") { question() != nil }
        #expect(question() == asked)
        try await app.close()
        // Else Automatic practice goes on with it.
        Courses.shared[.notes].leaveCheckUp()
    }

    /// The card of Automatic practice, which goes by itself, stands still under the menu; and the training that comes after it goes on, too.
    @Test func theCardWaits() async throws {
        Drawn.step("silent")
        let app = try await Visit(#"{"practiceCard":3}"#)
        try await app.tap("Automatic practice")
        try await app.see("Begin now")
        try await menu(app, nil, 4)
        #expect(app.one("Begin now") != nil && app.one("Next training") == nil)
        try await app.see("Next training", within: 10)
        // While the training still comes in, "End" can stand where "Settings" was.
        try await app.drawn.settle()
        try await menu(app)
        try await app.see("Next training")
        try await app.close()
    }
}
