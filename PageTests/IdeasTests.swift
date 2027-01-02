import SwiftUI
import Testing
@testable import PianoTraining

/// Improvisation from copying to one's own, and over whole songs: what stands there while the app plays, while the player copies, and while something of one's own is asked for. Nobody plays:
/// the round goes on by its beat. What a copy or a change is worth is in tools/check-ideas.swift and tools/check-solo.swift.
@MainActor @Suite(.serialized, .shown) struct IdeasTests {
    init() { Drawn.step("silent") }

    private func open(_ solo: String, automatic: Bool = false, _ size: CGSize) async throws -> Visit {
        try await Visit.at(.solo, #"{"waitForPedal":false,"earMetronome":false,"autoSolo":\#(automatic),"gap":4,"gapSame":4,"solo":{"chosen":true,\#(solo)}}"#, size)
    }
    /// An idea over chords, as fast as the page may be read.
    private let idea = #""progressions":["I-V-vi-IV"],"ways":["tones"],"tempo":140,"first":140"#
    /// The keys that are marked as those that fit.
    private func marked(_ app: Visit) -> String { app.one("Keys that fit")?.value ?? "" }

    /// By itself: an idea is heard, played together with the app, then alone, and neither the staff nor the keys tell it.
    @Test(arguments: [Drawn.upright, Drawn.across]) func heardAndCopied(_ size: CGSize) async throws {
        let app = try await open(#""goal":"copy",\#(idea)"#, automatic: true, size)
        try await app.see("Listen", within: 20)
        // Over new chords.
        #expect(app.says("one note of each chord"))
        #expect(app.one("Line") == nil && marked(app).isEmpty)
        app.isClear()
        for words in ["Play it together with the app", "Now alone"] {
            try await app.see(words, within: 30)
            #expect(app.one("Line") == nil && marked(app).isEmpty, "\(words): \(marked(app))")
            app.isClear()
        }
        try await app.close()
    }

    /// Without listening first the line is read the first time, and then it is gone.
    @Test func readAndCopied() async throws {
        let app = try await open(#""goal":"copy","listens":false,"writes":true,\#(idea)"#, automatic: true, Drawn.upright)
        try await app.see("Play it together with the app", within: 30)
        #expect(app.one("Line") != nil && app.one("Listen") == nil)
        app.isClear()
        try await app.see("Now alone", within: 30)
        #expect(app.one("Line") == nil)
        try await app.close()
    }

    /// What is done with it after the copy: one thing is changed, one like it is played, or one's own; the idea stands nowhere.
    @Test(arguments: [("change", "Change its rhythm, and keep its notes|Keep it, but change its last bar|Take it through all the chords"), ("manner", "Now one like it: keep going"), ("own", "Your own line now: keep going")], [Drawn.upright, Drawn.across])
    func afterTheCopy(_ goal: (name: String, asks: String), _ size: CGSize) async throws {
        let app = try await open(#""goal":"\#(goal.name)",\#(idea)"#, size)
        try await app.see("Listen", within: 20)
        #expect(app.said(goal.asks) == nil)
        try await app.says(goal.asks, within: 60)
        #expect(app.one("Line") == nil)
        app.isClear()
        try await app.close()
    }

    /// What is done with an idea is chosen on the page: as it goes, or always the same.
    @Test func chosenOnThePage() async throws {
        let app = try await Visit()
        try await app.tap(Subject.solo.title)
        try await app.scroll(to: "What you do with each idea", .button, begins: true)
        #expect(app.one("What you do with each idea", .button, begins: true).map { "\($0.label ?? "") \($0.value ?? "")".contains("As it goes") } == true)
        try await app.choose(SoloStep.own.name, from: "What you do with each idea")
        #expect(Store.shared.settings.solo.always == .own && Settings.load().solo.always == .own)
        try await app.close()
    }

    // MARK: Over songs

    /// The shortest song whose beginning can be varied.
    private func song() throws -> Songs.Entry { try #require(Songs.all.filter(\.varies).min { ($0.bars, $0.id) < ($1.bars, $1.id) }) }

    /// The tune stands on the staff while the app plays it and is gone while it is played from memory; by itself the keys that fit are gone then, too. After that its second half or all of it is changed, or one plays over the song.
    @Test(.enabled(if: !Songs.all.isEmpty, "this copy of the app has no songs"), arguments: [
        ("half", ["The tune", "Play the tune as it is", "Change it from here on: keep going"], Drawn.upright), ("half", ["The tune", "Play the tune as it is", "Change it from here on: keep going"], Drawn.across),
        ("varied", ["The tune", "Play the tune as it is", "Now change all of it: keep going"], Drawn.upright), ("chorus", ["Its first bars", "Play its first bars back", "Improvise: bar 1 of [0-9]+"], Drawn.across)])
    func overASong(_ way: String, _ steps: [String], _ size: CGSize) async throws {
        let own = try song(), app = try await open(#""progressions":[],"ways":["\#(way)"],"songs":["\#(own.id)"],"tempo":240,"first":240,"writes":true"#, automatic: way == "half", size)
        // The first bars of a chorus go by in two seconds, and come again with each chorus: both are looked for at once.
        try await app.wait(90, "\(steps[0]), with the tune") { app.says(steps[0]) && app.one("Tune") != nil }
        #expect(app.says(own.title))
        app.isClear()
        try await app.says(steps[1], within: 90)
        #expect(app.one("Tune") == nil && (way != "half" || marked(app).isEmpty), "\(marked(app))")
        app.isClear()
        try await app.says(steps[2], within: 90)
        app.isClear()
        try await app.close()
    }

    /// Which songs come: all where none is chosen; one is ticked and searched for.
    @Test(.enabled(if: !Songs.all.isEmpty, "this copy of the app has no songs"), arguments: [Drawn.upright, Drawn.across]) func whichSongs(_ size: CGSize) async throws {
        struct Page: View {
            @State var chosen: Set<String> = []
            var body: some View { SongsPage(chosen: $chosen) }
        }
        let own = try song(), page = try await Visit(on: NavigationStack { Page() }, size)
        #expect(page.said("\(Songs.all.count.formatted()) songs") != nil && page.one("Choose none, so that all come") == nil)
        page.isClear()
        if size == Drawn.upright {
            try await page.search(own.title)
            try await page.tap(own.title, begins: true)
            #expect(page.one(own.title, .selected, begins: true) != nil)
            try await page.tap("Choose none, so that all come")
            #expect(page.one(own.title, .selected, begins: true) == nil && page.one("Choose none, so that all come") == nil)
        }
        try await page.close()
    }
}
