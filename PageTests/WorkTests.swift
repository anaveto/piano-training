import Testing
@testable import PianoTraining

/// A training at work while the menu of the settings lies over it.
@MainActor @Suite(.serialized) struct WorkTests {
    /// Opens the menu, stays so many seconds, and closes it.
    private func menu(_ app: Visit, _ title: String? = nil, _ seconds: Double = 0, _ place: SourceLocation = #_sourceLocation) async throws {
        try await app.tap("Settings", .button, place)
        try await app.wait(5, "the menu", place) { app.bar != nil && app.one("Home screen and daily targets") == nil && (title == nil || app.bar == title) }
        try await Task.sleep(for: .seconds(seconds))
        try await app.tap("Done", .button, place)
        try await app.wait(5, "the menu does not close", place) { app.drawn.window.rootViewController?.presentedViewController == nil }
    }

    /// What stands ready stays so, what is counted off is counted off again, what is played goes on by itself, and a pause stays one.
    @Test func staysAsItWas() async throws {
        Drawn.step("silent")
        let app = try await Visit()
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

    /// The card of Automatic practice, which goes by itself, stands still under the menu; and the training that comes after it goes on, too.
    @Test func theCardWaits() async throws {
        Drawn.step("silent")
        let app = try await Visit(#"{"practiceCard":3}"#)
        try await app.tap("Automatic practice")
        try await app.see("Begin now")
        try await menu(app, nil, 4)
        #expect(app.one("Begin now") != nil && app.one("Next training") == nil)
        try await app.see("Next training", within: 10)
        try await menu(app)
        try await app.see("Next training")
        try await app.close()
    }
}
