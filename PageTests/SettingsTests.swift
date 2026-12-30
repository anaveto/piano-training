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

    // MARK: The search

    /// A name, a part of one, another word and a mistyped one are found.
    @Test(arguments: [("Beat volume", "Beat volume"), ("staccato", "Staccato: held for at most"), ("beep", "iPad beat sound"), ("time signature", "Listen time signature"), ("metronme", "Metronome")])
    func isFound(_ text: String, _ name: String) async throws {
        let app = try await Visit()
        try await app.tap("Settings")
        try await app.search(text)
        try await app.see(name, begins: true)
        try await app.close()
    }

    @Test func nothingIsFound() async throws {
        let app = try await Visit()
        try await app.tap("Settings")
        try await app.search("xylophone")
        try await app.see("Nothing found for “xylophone”.")
        try await app.close()
    }

    /// What is found leads to its place, and is changed there alone.
    @Test func leadsToItsPlace() async throws {
        Drawn.player.beatLevel = 100
        let app = try await Visit(), before = Store.shared.settings
        try await app.tap("Settings")
        try await app.search("Beat volume")
        try await app.tap("Beat volume", begins: true)
        try await app.step("100%, Beat volume", up: false)
        try await app.see("95%, Beat volume")
        #expect(Drawn.player.beatLevel == 95 && Store.shared.settings.changes(since: before).isEmpty)
        // From a page below, over all settings.
        try await app.search("staccato")
        try await app.tap("Staccato: held for at most", begins: true)
        #expect(app.bar == "Strictness")
        try await app.see("Staccato: held for at most", begins: true)
        try await app.close()
    }

    /// Behind a switch that is off it leads to the switch, and stands there once that is on.
    @Test func behindASwitch() async throws {
        let app = try await Visit(#"{"divides":false}"#)
        try await app.tap("Settings")
        try await app.search("Ticks between beats below")
        try await app.tap("Ticks between beats below", begins: true)
        #expect(app.one("Ticks between beats below", begins: true) == nil)
        try await app.turn("Ticks between slow beats")
        try await app.see("Ticks between beats below", begins: true)
        try await app.close()
    }
}
