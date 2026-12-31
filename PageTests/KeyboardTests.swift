import SwiftUI
import Testing
@testable import PianoTraining

/// Every keyboard on the first page: the new one, the paired ones, the one in use.
@MainActor @Suite(.serialized) struct KeyboardTests {
    init() { Drawn.step("silent") }

    /// Another keyboard is chosen in the settings while the one before is off: the first page names it.
    @Test func theOtherOneIsShown() async throws {
        let app = try await Visit()
        #expect(app.says("Piano-A"))
        Drawn.step("remove A")
        try await app.wait(10, "the keyboard stays") { Drawn.midi.connected == nil }
        Drawn.step("add B")
        try await app.wait(10, "no other keyboard") { Drawn.midi.keyboards.contains { $0.name == "Piano-B" && $0.online } }
        try await app.drawn.settle()
        if let picture = app.drawn.picture.pngData() { Attachment.record([UInt8](picture), named: "before.png") }
        print("FIRST PAGE BEFORE:", app.all.compactMap(\.label).prefix(8))
        try await app.tap("Settings")
        try await app.tap("Sound and keyboard")
        try await app.scroll(to: "Piano-B", begins: true)
        try await app.tap("Piano-B", begins: true)
        try await app.wait(10, "not connected") { Drawn.midi.connected?.name == "Piano-B" }
        try await app.tap("Done")
        try await app.wait(5, "the menu does not close") { app.drawn.window.rootViewController?.presentedViewController == nil }
        try await app.drawn.settle()
        if let picture = app.drawn.picture.pngData() { Attachment.record([UInt8](picture), named: "after.png") }
        print("FIRST PAGE AFTER:", app.all.compactMap(\.label).prefix(8))
        #expect(app.says("Piano-B"))
        Drawn.step("remove B")
        Drawn.step("add A")
        try await app.wait(10, "the first keyboard is away") { Drawn.midi.keyboards.contains { $0.name == "Piano-A" && $0.online } }
        Drawn.midi.select(Drawn.midi.keyboards.first { $0.name == "Piano-A" }!)
        try await app.close()
    }
}
