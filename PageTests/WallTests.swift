import SwiftUI
import Testing
@testable import PianoTraining

/// "Where does it stop?" on the page of an exercise: the groups by themselves, the place, what to change there, both ways, and back to the exercises. The test piano goes wrong in the second group and with the old way.
/// When an exercise counts as stopped, and what is tried next, is in tools/check-wall.swift.
@MainActor @Suite(.serialized, .shown) struct WallTests {
    private let ask = "Where does it stop?"

    init() { for step in ["leave", "loud"] { Drawn.step(step) } }

    /// Both ways at one tempo, one clean round each.
    private func open(_ subject: Subject, _ size: CGSize, _ more: String = "") async throws -> Visit {
        Speeds.shared = Speeds(isKept: false)
        let app = try await Visit.at(subject, #"{"waitForPedal":false,"gap":4,"gapSame":4,"wall":{"again":1,"slow":100}\#(more)}"#, size)
        try await app.see(ask, within: 30)
        try await app.press(ask)
        return app
    }

    /// The trial, up to the page that says what to change.
    private func change(_ app: Visit, _ each: String) async throws {
        try await app.wait(15, each) { app.says(each) && app.says("Group 1 of ") }
        app.isClear()
        try await app.wait(180, "no place is found") { app.one("What to change") != nil }
        #expect(app.says("It stops"), "\(app.all.compactMap(\.label))")
        app.isClear()
        try await app.press("What to change")
        try await app.wait(5, "no change") { app.says("If it hurts, stop and rest.") }
        app.isClear()
    }

    /// The whole way, with another change than the first one, and then the exercises again.
    @Test func atAScale() async throws {
        let app = try await open(.technique, Drawn.upright)
        try await change(app, "Each group by itself")
        try await app.tap("Something else")
        try await app.tap("each group goes to the next beat", [])
        try await app.wait(5, "it stays the first one") { app.says("The groups do not begin on the beat") }
        app.isClear()
        try await app.tap("Play both ways")
        try await app.wait(10, "not the old way") { app.says("Now your way") }
        try await app.wait(60, "not the new way") { app.says("Now the new way") }
        app.isClear()
        try await app.wait(180, "neither is kept") { app.says("The new way stays") }
        app.isClear()
        try await app.tap("Go on")
        try await app.see(ask, within: 30)
        try await app.close()
    }

    /// At a progression the groups are the changes from one chord to the next.
    @Test func atAProgression() async throws {
        let app = try await open(.harmony, Drawn.across, #","harmony":{"isFree":false}"#)
        try await change(app, "Each change of chords by itself")
        try await app.close()
    }

    /// Leaps are others each time: one distance stops them.
    @Test func atLeaps() async throws {
        let app = try await open(.technique, Drawn.upright, #","technique":{"chosen":true,"materials":["major"],"forms":["Leaps, without a look at the keys"],"leaps":["1-1"],"reaches":[12]}"#)
        try await change(app, "Each leap by itself")
        try await app.close()
    }

    /// It can be left at any time, and the exercises go on.
    @Test func notNow() async throws {
        Drawn.step("silent")
        let app = try await open(.technique, Drawn.upright)
        try await app.wait(15, "no trial") { app.says("Group 1 of ") }
        try await app.tap("Not now")
        try await app.see(ask, within: 30)
        try await app.close()
    }
}
