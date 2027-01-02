import Hammer
import SwiftUI
import Testing
@testable import PianoTraining

/// "it must be communicated clearly somehow": the page of a progression says from which note its first chord goes up, where that is not its root, and the info button has examples in C major. What is asked
/// for, and what is right, stands in RuleTests/ChordsFreeTests.swift and NearTests.swift.
@MainActor @Suite(.serialized, .shown) struct ChordPageTests {
    init() {
        for step in ["leave", "silent"] { Drawn.step(step) }
        // In a check-up each exercise begins on the root.
        UserDefaults.standard.register(defaults: ["checkUp": false])
    }

    private func picture(_ app: Visit, _ name: String) { if let data = app.drawn.picture.pngData() { Attachment.record([UInt8](data), named: "\(name).png") } }

    /// The user's own exercise, Em C D Em, as it comes back once it is known: in half of its draws from another note up.
    @Test func theBeginningAndTheExamples() async throws {
        defer { Drawn.step("loud") }
        var settings = Settings()
        (settings.harmony.chosen, settings.harmony.progressions, settings.harmony.voicings, settings.harmony.varied) = (true, ["i-♭VI-♭VII-i"], [.close], 0)
        Courses.shared.adopt(settings)
        let course = Courses.shared[.harmony]
        course.know(harmony: "i-♭VI-♭VII-i:close:23")
        course.today = { 400 }
        defer { course.today = { Date.days(since: 2026) } }
        var named: Visit?
        Chance.begin()
        for _ in 0..<20 where named == nil {
            let app = try await Visit(on: NavigationStack { SightReadingView(Drawn.player, Drawn.statistics, course, settings, waiting: false) }, kept: true)
            try await app.wait(20, "no chords on the page") { app.says("Chords ") }
            if app.says("right hand from") { named = app } else { try await app.close() }
        }
        let app = try #require(named)
        try await app.drawn.settle()
        picture(app, "the first chord is named")
        try await app.tap("What to do")
        try await app.scroll(to: "In C major", begins: true)
        #expect(app.says("C E G, B D G, C E A, C F A"))
        try await app.scroll(to: "From chord to chord", begins: true)
        #expect(app.says("the hand goes against the bass"))
        picture(app, "examples in C major")
        try await app.close()
    }
}
