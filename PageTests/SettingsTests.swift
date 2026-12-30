import Testing
@testable import PianoTraining

/// The one menu of the settings: how each page leads to it, and what it does with what is changed there.
@MainActor @Suite(.serialized) struct SettingsTests {
    /// From each training it opens at the page of that training, and leads up to the whole menu.
    @Test(arguments: Subject.there.filter { $0 != .passages }) func opensAtItsTraining(_ subject: Subject) async throws {
        let app = try await Visit()
        try await app.tap(subject.title)
        try await app.tap("Settings")
        #expect(app.bar == subject.title)
        try await app.back()
        #expect(app.bar == "Settings")
        try await app.tap("Done")
        try await app.back()
        try await app.see("Automatic practice")
        try await app.close()
    }

    /// The first page opens it at its top, with the pages that belong to no training.
    @Test func opensAtItsTop() async throws {
        let app = try await Visit()
        try await app.tap("Settings")
        #expect(app.bar == "Settings")
        for name in ["Automatic practice", "Home screen and daily targets", "Sound and keyboard"] { #expect(app.one(name, .button)?.isHittable == true, "\(name)") }
        try await app.close()
    }

    /// What is changed for another training, on the way through the menu, holds there.
    @Test func changesAnotherTraining() async throws {
        let app = try await Visit()
        try await app.tap("Rhythm")
        try await app.tap("Settings")
        try await app.back()
        try await app.scroll(to: "Sight reading", .button)
        try await app.tap("Sight reading")
        try await app.step("80% right, Target", up: true)
        #expect(Store.shared.settings.target == 81)
        try await app.tap("Done")
        try await app.back()
        try await app.tap("Sight reading")
        try await app.scroll(to: "81% right, Target")
        try await app.close()
    }
}
