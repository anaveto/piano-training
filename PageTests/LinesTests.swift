import SwiftUI
import Testing
@testable import PianoTraining

/// What is chosen to read, and the exercises on lines whose caption, symbols or grey notes say how they are played: changing metres, tempo changes, lead sheets, songs for progressions, and music of which notes may be left out.
@MainActor @Suite(.serialized) struct LinesTests {
    init() { Drawn.step("silent") }

    /// Lead sheets by itself, with a progress of its own.
    private func leads(_ course: Course, _ settings: String, _ size: CGSize, for sequences: [Together.Sequence] = []) async throws -> Visit {
        let own = try Settings(saved: Data(settings.utf8))
        return try await Visit(on: NavigationStack { SightReadingView(Drawn.player, Drawn.statistics, course, own, waiting: false, for: sequences) }.environment(\.scenePhase, .active), size, settings)
    }
    /// The chord symbols that are seen, line by line.
    private func symbols(_ app: Visit) -> [[Substring]] { app.all.compactMap(\.label).filter { $0.hasPrefix("Chords ") }.map { $0.dropFirst("Chords ".count).split(separator: " ") } }
    private func exact(_ words: String) -> String { NSRegularExpression.escapedPattern(for: words) }

    // MARK: Sight reading

    /// The pieces of composers whom no list knows have a tick of their own, the reach of one hand goes for all trainings, and changing metres are one of the metres; the row before it names what is chosen.
    @Test(.enabled(if: Library.isThere, "this copy of the app has no pieces")) func whatToRead() async throws {
        let app = try await Visit(#"{"autoKeys":false}"#), others = "Other pieces"
        func isOn() -> Bool { app.all.contains { $0.label == others && $0.value == "on" } }
        try await app.tap(Subject.keys.title)
        try await app.scroll(to: "What to read", .button, begins: true)
        try await app.tap("What to read", begins: true)
        #expect(app.bar == "What to read")
        try await app.scroll(to: others, .button)
        #expect(!isOn())
        try await app.tap(others)
        #expect(isOn())
        try await app.scroll(to: Reading.changing, .button)
        try await app.tap(Reading.changing)
        #expect(Store.shared.settings.reading.metres == [Reading.changing])
        try await app.scroll(to: "Tenth", .button)
        #expect(app.one("Ninth", .selected) != nil)
        try await app.tap("Tenth")
        #expect(app.one("Tenth", .selected) != nil && Store.shared.settings.handReach == 16)
        try await app.back()
        try await app.see("What to read, Everything, other pieces, too with \(Reading.changing)")
        try await app.close()
    }

    /// All of the choice, of Sight reading and of Leaving notes out, which has no changing metres.
    @Test(.enabled(if: Library.isThere, "this copy of the app has no pieces"), arguments: [Subject.keys, .spare], [Drawn.upright, Drawn.across]) func allOfTheChoice(_ subject: Subject, _ size: CGSize) async throws {
        struct Page: View {
            let subject: Subject
            @State var settings = Settings()
            var body: some View { ReadingView(settings: $settings, course: Courses.shared[subject]) }
        }
        let page = try await Visit(on: NavigationStack { Page(subject: subject) }, size)
        var names: Set<String> = []
        try await page.drawn.through { _ in
            page.isClear()
            names.formUnion(page.all.compactMap(\.label))
        }
        #expect(names.isSuperset(of: ["12/8", "Twelfth", "Save this selection"]) && names.contains(Reading.changing) == (subject == .keys))
        try await page.close()
    }

    /// A piece whose metre changes stands there like any other.
    @Test(.enabled(if: Library.isThere, "this copy of the app has no pieces"), arguments: [Drawn.upright, Drawn.across]) func changingMetres(_ size: CGSize) async throws {
        let app = try await Visit.at(.keys, #"{"autoKeys":false,"levelHigh":100,"gap":4,"gapSame":4,"tempo":60,"waitForPedal":false,"reading":{"metres":["\#(Reading.changing)"]}}"#, size)
        try await app.wait(30, "no line") { app.one("Line 1, ", begins: true) != nil }
        app.isClear()
        try await app.close()
    }

    // MARK: Rhythm

    /// How slow and how fast a change of tempo ends, within a bar and over more of them; the first values come back with the others.
    @Test func tempoChanges() async throws {
        let app = try await Visit()
        try await app.tap(Subject.rhythm.title)
        try await app.tap("Settings")
        for (name, value, up, times) in [("A ritardando within a bar", 70, false, 4), ("A ritardando over two bars or more", 60, false, 2), ("An accelerando within a bar", 140, true, 1), ("An accelerando over two bars or more", 160, true, 1)] {
            try await app.step("to \(value)% of the tempo, \(name)", up: up, times)
            try await app.see("to \(value + (up ? 5 : -5) * times)% of the tempo, \(name)")
            app.isClear()
        }
        #expect(Settings.load().rhythm.bending == Bending(slowShort: 50, slowLong: 50, fastShort: 145, fastLong: 165))
        try await app.scroll(to: "Default values", .button)
        try await app.tap("Default values")
        try await app.tap("Reset")
        #expect(Store.shared.settings.rhythm.bending == Bending())
        try await app.close()
    }

    // MARK: Lead sheets and songs

    /// The shortest tune that has symbols enough for some of them to be hidden.
    private func tune() throws -> Tune { try #require(LeadBook.shared.songs.map { LeadBook.shared.tunes[$0.tune] }.filter { $0.song!.changes.count > 11 }.min { ($0.song!.count, $0.id) < ($1.song!.count, $1.id) }) }

    /// A whole tune with a left hand of one's own, then from memory: a part of its symbols is gone the first time, and all of them once it went well often enough.
    @Test(.enabled(if: LeadBook.isThere, "this copy of the app has no tunes"), arguments: [Drawn.upright, Drawn.across]) func aWholeTune(_ size: CGSize) async throws {
        let own = try tune(), course = Course(.leads, Settings(), emptyFolder())
        func open(_ way: LeadWay, _ more: String) async throws -> Visit {
            let app = try await leads(course, #"{"gap":8,"gapSame":8,"waitForPedal":false,"options":{},"autoLeads":false,"leads":{"ways":["\#(way.rawValue)"],"keys":[0],"tunes":["\#(own.id)"],"tempo":60}}"#, size)
            try await app.says("(?s)\(exact(own.title)).*\(exact(way.name.prefix(1).lowercased() + way.name.dropFirst())) · .*\(more)", within: 20)
            app.isClear()
            return app
        }
        let whole = try await open(.whole, ""), all = symbols(whole)
        #expect(!all.isEmpty && all.allSatisfy { !$0.isEmpty } && !whole.says("hidden"))
        try await whole.close()
        let first = try await open(.heart, "[0-9]+% hidden"), some = symbols(first)
        #expect(some.joined().count < all.joined().count && !some.joined().isEmpty, "\(some)")
        try await first.close()
        for _ in 0..<20 where course.hidden(tune: own.id, 0) < 1 { course.learn(own.id, "\(LeadWay.heart.rawValue):0", share: 1) }
        let last = try await open(.heart, "all of it hidden"), none = symbols(last)
        #expect(!none.isEmpty && none.joined().isEmpty, "\(none)")
        try await last.close()
    }

    /// The page of Progressions names the song's chords and key, by letters or by numbers, and a tap leads to a tune that has them.
    @Test(.enabled(if: LeadBook.isThere, "this copy of the app has no tunes"), arguments: [(false, "I V vi IV", Drawn.upright), (true, "1 5 6- 4", Drawn.across)]) func inASong(_ numbers: Bool, _ chords: String, _ size: CGSize) async throws {
        let app = try await Visit(#"{"gap":4,"gapSame":4,"waitForPedal":false,"autoHarmony":false,"harmony":{"numbers":\#(numbers),"progressions":["I-V-vi-IV"]}}"#, size), name = "In a song, \(exact(chords)) in [A-G][♭♯]?"
        try await app.press(Subject.harmony.title)
        for _ in 0..<10 where app.said(name) == nil && app.drawn.goOn() { try await app.drawn.settle() }
        let song = try await app.says(name, within: 10)
        app.isClear()
        #expect(app.one(song, .button)?.traits.contains(.notEnabled) == false)
        try await app.press(song)
        try await app.says("(?s).*\(exact(String(song.dropFirst("In a song, ".count)))) · .*", within: 20)
        #expect(!symbols(app).joined().isEmpty)
        app.isClear()
        if size == Drawn.upright {
            try await app.back()
            try await app.says(name, within: 10)
        }
        try await app.close()
    }

    /// Where no tune has the progression, nothing leads to one.
    @Test(.enabled(if: LeadBook.isThere, "this copy of the app has no tunes")) func inNoSong() async throws {
        let app = try await Visit(#"{"autoHarmony":false,"harmony":{"progressions":[]}}"#)
        try await app.tap(Subject.harmony.title)
        try await app.see("In a song, None of these is in a tune")
        #expect(app.one("In a song, None of these is in a tune", .button)?.traits.contains(.notEnabled) == true)
        try await app.close()
    }

    // MARK: Leaving notes out

    /// Each step says what has to be played and names itself over the page; what may be left out is grey, but for the last one, which is as it is printed.
    @Test(.enabled(if: Library.isThere, "this copy of the app has no pieces"), arguments: SpareStep.allCases.enumerated().map { ($1, $0 % 2 == 0 ? Drawn.upright : Drawn.across) }) func whatMayGo(_ step: SpareStep, _ size: CGSize) async throws {
        let app = try await Visit(#"{"autoSpare":false,"gap":8,"gapSame":8,"waitForPedal":true,"spare":{"step":"\#(step.rawValue)","levelLow":40,"levelHigh":70}}"#, size)
        try await app.press(Subject.spare.title)
        try await app.wait(5, "what has to be played") { app.says(step.task(sings: Settings().spare.options.sings)) }
        app.isClear()
        try await app.press("Start")
        try await app.says("(?s).*\n\(step.name) · .*", within: 60)
        app.isClear()
        let line = try #require(app.one("Line 1, ", begins: true)).frame
        let grey = app.drawn.picture.count(in: line) { r, g, b in zip([r, g, b], [0xBB, 0xB2, 0xA3]).allSatisfy { abs(Int($0) - $1) < 6 } }
        #expect((grey > 20) == (step != .stage), "\(grey) grey points")
        #expect((app.one("The tune is another line", .button) != nil) == (step.hasTune && step != .choir))
        try await app.close()
    }

    /// Where the rule took the wrong line for the tune, a tap on a note of the right one says so, and the app keeps it.
    @Test(.enabled(if: Library.isThere, "this copy of the app has no pieces")) func theTuneIsAnotherLine() async throws {
        let file = URL.applicationSupportDirectory.appending(path: "tunes.json"), before = (TuneLine.all, try? Data(contentsOf: file))
        defer {
            TuneLine.all = before.0
            if let old = before.1 { try? old.write(to: file) } else { try? FileManager.default.removeItem(at: file) }
        }
        TuneLine.all = [:]
        let app = try await Visit(#"{"autoSpare":false,"gap":8,"gapSame":8,"waitForPedal":true,"spare":{"step":"chord","levelLow":45,"levelHigh":55}}"#), asks = "Tap a note of the tune"
        try await app.tap(Subject.spare.title)
        try await app.tap("Start")
        try await app.tap("The tune is another line")
        try await app.see(asks)
        app.isClear()
        // Along the lower staff, until a note is hit.
        let line = try #require(app.one("Line 1, ", begins: true)).frame
        for place in 1..<24 where app.one(asks) != nil { try await app.touch(CGPoint(x: line.minX + (0.12 + 0.036 * Double(place)) * line.width, y: line.minY + 0.72 * line.height)) }
        try await app.gone(asks)
        #expect(app.one("The tune is another line") != nil && TuneLine.all.count == 1 && TuneLine.all.values.allSatisfy { $0.staff == 1 }, "\(TuneLine.all)")
        try await app.close()
    }
}
