import SwiftUI
import Testing
@testable import PianoTraining

/// Accompanying in a style, on its pages: where the styles are chosen, and the page of numbers that stands there in place of notes. What is right in a style is in RuleTests/StyleTests.swift.
@MainActor @Suite(.serialized, .shown) struct StylePageTests {
    init() { for step in ["leave", "silent"] { Drawn.step(step) } }

    private func leads(_ way: String, _ keys: String) -> String { #"{"waitForPedal":false,"autoLeads":false,"leads":{"ways":["\#(way)"],"rhythms":["country","bossa","funk"],"keys":[\#(keys)],"tunes":["ewld-1110"],"tempo":180,"listens":false}}"# }

    /// Each style with its name on a page of its own, from the first one to the last.
    @Test func whereTheyAreChosen() async throws {
        let app = try await Visit(#"{"autoHarmony":false,"harmony":{"progressions":["I-IV-V-I"],"voicings":[],"rhythms":["country"],"keys":[7]}}"#)
        try await app.tap(Subject.harmony.title)
        try await app.scroll(to: "Styles", .button, begins: true)
        try await app.tap("Styles", begins: true)
        try await app.drawn.settle()
        #expect(app.one("Chords on 1 and 3", begins: true) != nil)
        try await app.drawn.through { screen in #expect(app.drawn.faults.isEmpty, "screen \(screen)") }
        try await app.scroll(to: "Salsa: montuno", begins: true)
        try await app.close()
    }

    /// The numbers with the name of the key, which the page itself does not say; and what they mean, where it is asked for.
    @Test(.enabled(if: LeadBook.isThere, "this copy of the app has no tunes"), arguments: [Drawn.upright, Drawn.across]) func aPageOfNumbers(_ size: CGSize) async throws {
        let app = try await Visit.at(.leads, leads("chart", "-3"), size)
        try await app.wait(20, "no numbers") { app.says("number chart") }
        try await app.drawn.settle()
        app.isClear()
        #expect(app.one("In E♭ major, ", begins: true) != nil)
        #expect(!app.all.contains { $0.label!.contains("Aloha") && $0.label!.contains("major") }, "the key stays on the page")
        if size == Drawn.upright {
            try await app.tap("What to do")
            try await app.wait(5, "it is not explained") { app.says("What a number chart is") }
        }
        try await app.close()
    }

    /// Three styles one after the other, with the drums of each before it.
    @Test(.enabled(if: LeadBook.isThere, "this copy of the app has no tunes"), arguments: [("named", "one song, three styles"), ("choice", "whole song in your own style")]) func aRhythmOfOnesOwn(_ way: String, _ name: String) async throws {
        let app = try await Visit.at(.leads, leads(way, "0"))
        try await app.wait(20, name) { app.says(name) }
        try await app.drawn.settle()
        app.isClear()
        try await app.close()
    }
}
