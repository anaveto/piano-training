import SwiftUI
import Testing
@testable import PianoTraining

/// What the app says without being asked, over the pages, and the pedals and keys that take it away, start and pause. When a message comes stands in tools/check-verdict.swift.
@MainActor @Suite(.serialized) struct MessageTests {
    private let text = "1 min of practice: time for a short break"

    init() { for step in ["leave", "silent"] { Drawn.step(step) } }

    /// Sight reading begins by itself, after more practice than the user wants without a break.
    private func reading(_ settings: String, _ size: CGSize = Drawn.upright) async throws -> Visit {
        let app = try await Visit(#"{"otherBreak":1,"waitForPedal":false,"noticeSeconds":30,\#(settings)}"#, size)
        Notices.shared.practised(61 - Notices.shared.practised, now: .now)
        try app.activate(Subject.keys.title)
        try await app.wait(5, "its page") { app.one("Automatic practice") == nil }
        try await app.drawn.settle()
        if app.one("Start", .button) != nil { try app.activate("Start") }
        return app
    }
    private func counts(_ app: Visit) -> Bool { app.one("Count ", begins: true) != nil }

    /// It stands during the count-off and stops nothing; the first key takes it away.
    @Test func goesWithTheFirstKey() async throws {
        let app = try await reading(#""countdown":8"#)
        try await app.wait(15, "no message during the count-off") { app.one(text) != nil && counts(app) }
        #expect(app.one("Pause") != nil && app.drawn.faults.filter { $0.contains(text) }.isEmpty)
        Drawn.step("keys 60")
        try await app.gone(text)
        #expect(app.one("Pause") != nil)
        try await app.close()
    }

    /// The middle pedal takes it away and does not pause; the next press does.
    @Test func goesWithThePedal() async throws {
        let app = try await reading(#""countdown":8"#)
        try await app.see(text, within: 15)
        Drawn.step("pedal")
        try await app.gone(text)
        #expect(app.one("Pause") != nil && app.one("Continue") == nil)
        Drawn.step("pedal")
        try await app.see("Continue")
        try await app.see("Press the middle pedal to start. Press it again to pause.")
        try await app.close()
    }

    /// As a pop-up it holds the music, held upright and across; that is counted off once the pop-up is gone.
    @Test(arguments: [Drawn.upright, Drawn.across]) func popUp(_ size: CGSize) async throws {
        let app = try await reading(#""noticeHolds":true"#, size)
        try await app.see("Go on", within: 15)
        try await Task.sleep(for: .seconds(2))
        #expect(app.one("Go on", .button) != nil && app.says(text) && !counts(app))
        #expect(app.drawn.faults.filter { $0.contains("Go on") && $0.contains("edge") }.isEmpty)
        Drawn.step("pedal")
        try await app.gone("Go on")
        try await app.wait(6, "it is not counted off after it") { counts(app) }
        try await app.close()
    }

    /// In Automatic practice it comes between two areas, not between two questions, and the next area begins by itself.
    @Test func betweenTwoAreas() async throws {
        let app = try await Visit(#"{"practiceBreak":1,"waitForPedal":false,"noticeSeconds":30,"practiceCard":4,"practiceWithout":["keys","rhythm","technique","harmony","leads","transposing","passages","solo"]}"#)
        try await app.tap("Automatic practice")
        try await app.tap("Begin now")
        try await app.wait(15, "a question") { app.one("Skip", .button)?.isHittable == true }
        Notices.shared.practised(61 - Notices.shared.practised, now: .now)
        try await app.tap("Skip")
        try await app.wait(15, "another question") { app.one("Skip", .button)?.isHittable == true }
        #expect(Notices.shared.open == nil)
        try await app.tap("Next training")
        try await app.wait(5, "no message on the card") { app.one("Next") != nil && app.all.contains { $0.label!.hasSuffix(" of practice: time for a short break") } }
        try await app.see("Pause", within: 10)
        try await app.close()
    }

    // MARK: Pedals and keys

    /// The settings let each pedal stand once and take the next key that is pressed; then the pedal and the key both start and pause, and the sign names both.
    @Test func aKeyIsLearnt() async throws {
        let app = try await Visit(), row = "Starts, pauses and confirms"
        try await app.tap(Subject.notes.title)
        try await app.tap("Settings")
        try await app.scroll(to: "Pedals", .button)
        try await app.tap("Pedals")
        try await app.see(row)
        func acts() -> [[Int]] { Act.allCases.map { Store.shared.settings[act: $0] } }
        #expect(acts() == [[66], [67], [64]])
        // The right one changes places with the middle one, and back.
        try await app.choose("Right pedal", from: row)
        try await app.wait(5, "they do not change places") { acts() == [[64], [67], [66]] }
        try await app.choose("Middle pedal", from: row)
        try await app.wait(5, "they do not change back") { acts() == [[66], [67], [64]] }
        try await app.choose("A key of the piano…", from: row)
        try await app.wait(5, "it does not wait for a key") { app.says("Press it on the piano now") }
        Drawn.step("keys 60")
        try await app.wait(5, "the key is not taken") { app.says("Middle pedal or key C4") }
        #expect(Settings.load().acts == [66: .confirm, 1060: .confirm, 67: .left, 64: .right])
        try await app.tap("Done")
        let sign = "Press the middle pedal or the key C4 to start. Press it again to pause."
        try await app.see(sign)
        for step in ["keys 60", "pedal"] {
            Drawn.step(step)
            try await app.wait(5, "\(step) does not start") { app.one("Pause") != nil && app.one(sign) == nil }
            Drawn.step(step)
            try await app.see(sign)
        }
        try await app.close()
    }
}
