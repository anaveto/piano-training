import SwiftUI
import Testing
@testable import PianoTraining

/// No keyboard is connected: every page opens and says so, what is answered by a tap runs, and the rest goes on when the keyboard is back.
@MainActor @Suite(.serialized) struct WithoutKeyboardTests {
    private let sign = "Press the play button in the top right (or the middle pedal) to start. Press it again to pause."

    init() { Drawn.step("silent") }

    /// Takes the keyboard away on the first page; whatever happens then, it is back for the next test.
    private func without(_ settings: String = "{}", _ work: @MainActor (Visit) async throws -> Void) async throws {
        let app = try await Visit(settings)
        Drawn.step("remove A")
        do {
            try await app.wait(10, "the keyboard stays") { Drawn.midi.connected == nil }
            try await work(app)
        } catch {
            if Drawn.midi.connected == nil { Drawn.step("add A") }
            throw error
        }
        if Drawn.midi.connected == nil { Drawn.step("add A") }
        try await app.wait(10, "the keyboard does not come back") { Drawn.midi.connected != nil }
        try await app.close()
    }

    /// The page of a training opens and says why it cannot begin; its settings can be changed.
    @Test(arguments: Subject.there) func thePageOpens(_ subject: Subject) async throws {
        try await without { app in
            try await app.scroll(to: subject.title, .button)
            try await app.tap(subject.title)
            // What is answered by a tap is among the questions of Theory.
            if subject != .theory {
                try await app.see("Keyboard disconnected")
                let start = try #require(app.one("Start", .button) ?? app.one("Begin", .button))
                #expect(start.traits.contains(.notEnabled))
                #expect(!app.says(" to start.") && app.one("No chord is chosen") == nil)
            }
            try await app.tap("Settings")
            try await app.wait(5, "the menu") { app.bar == subject.title && app.one("Done", .button)?.isHittable == true }
            try await app.tap("Done")
            try await app.wait(5, "the menu does not close") { app.drawn.window.rootViewController?.presentedViewController == nil }
            try await app.back()
            try await app.see("Automatic practice")
        }
    }

    /// Questions that are answered by a tap come one after the other; with the keyboard the training waits for the pedal again.
    @Test func answeredByATap() async throws {
        try await without(#"{"autoTheory":false,"theory":{"isTheory":true,"kinds":["ending","foreign","name"],"spacing":1}}"#) { app in
            try await app.tap("Keys, intervals, analysis")
            try await app.see("Press the play button in the top right to start. Press it again to pause.")
            #expect(app.one("Keyboard disconnected") == nil)
            try await app.tap("Begin")
            // Each answer ends with the key that stands for it.
            @MainActor func answers() -> [String] { app.says("Tap the answer") ? app.all.filter { $0.traits.contains(.button) && $0.isHittable && $0.label!.contains(/, [C-G]$/) }.compactMap(\.label) : [] }
            @MainActor func isSecond() -> Bool { app.one("Score ", begins: true)?.label?.contains(" of 2,") == true }
            // After a wrong answer the same question comes once more: they are tapped in turn until the next one was answered.
            for number in 0..<12 where !isSecond() {
                try await app.wait(20, "nothing is asked after \(number) answers") { !answers().isEmpty }
                let all = answers()
                try await app.tap(try #require(all.isEmpty ? nil : all[number % all.count]))
            }
            #expect(isSecond())
            try await app.tap("Pause")
            try await app.see("Continue")
            Drawn.step("add A")
            try await app.see(sign, within: 10)
        }
    }

    /// Automatic practice stands still at its card, and goes on by itself with the keyboard.
    @Test func theCardWaits() async throws {
        try await without(#"{"practiceCard":1}"#) { app in
            try await app.tap("Automatic practice")
            try await app.see("Keyboard disconnected")
            try await Task.sleep(for: .seconds(2))   // fixed wait: the card would be over after one second
            #expect(app.one("Begin now", .button)?.traits.contains(.notEnabled) == true && app.one("Next training") == nil)
            Drawn.step("add A")
            try await app.see("Next training", within: 15)
            #expect(app.one("Keyboard disconnected") == nil)
        }
    }
}
