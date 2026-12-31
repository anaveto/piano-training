import Hammer
import SwiftUI
import Testing
@testable import PianoTraining

/// Performing: the cold start of the day, what is said of a take, and the steps on the way to a recital. The test piano plays a take as the app's log names its keys: with "stops" it waits once in the middle, with "exact" it does not.
@MainActor @Suite(.serialized) struct PerformingTests {
    private let cold = "Cold start: Little tune", change = "Little tune, change", begins = "The first key begins. From there on to the end, whatever happens."
    private let whole = "To the end, without a stop."

    init() {
        for step in ["leave", "silent"] { Drawn.step(step) }
        // As in App.swift.
        Drawn.midi.onStruck = { Takes.shared.struck() }
        Made.begin()
    }

    /// What the test piano does from now on; it writes down when it has read it.
    private func piano(_ steps: String...) async throws {
        for step in steps {
            let words = "step \(step)\n", before = Visit.told(words)
            Drawn.step(step)
            for _ in 0..<400 where Visit.told(words) == before { try await Task.sleep(for: .milliseconds(50)) }
            #expect(Visit.told(words) > before, "the test piano has not read \(step)")
        }
    }

    /// The piece was performed as a whole on an earlier day: it is finished.
    @discardableResult private func finished(_ title: String = "Little tune", bars: Int = 8, days: Int = 3, isCold: Bool = false) -> Work {
        let own = Made.piece(bars, title: title)
        var outcome = Outcome()
        (outcome.isReached, outcome.last, outcome.share, outcome.tempo, outcome.seconds) = (true, bars - 1, 1, 100, 20)
        Takes.shared.add(.init(day: Takes.shared.today() - days, isCold: isCold, step: Performing.Step.cold.rawValue, work: own.id, title: title, bars: 0..<bars, verdict: outcome, line: whole, more: "", isRight: true), [], pedal: [])
        return own
    }

    /// The page of a step, by its row on the page of the training.
    private func open(_ step: Performing.Step, _ settings: String = "{}", _ size: CGSize = Drawn.upright) async throws -> Visit {
        let app = try await Visit(settings, size), name = "\(Performing.Step.allCases.firstIndex(of: step)! + 1). \(step.name)"
        try await app.press(Subject.performing.title)
        while app.one(name, .button) == nil, app.drawn.goOn() { try await app.drawn.settle() }
        if size == Drawn.upright { try await app.scroll(to: name, .button) }
        try await app.press(name)
        try await app.wait(5, step.name) { app.bar == step.name }
        return app
    }
    /// A row that has these words in it, beside its sign.
    private func choose(_ words: String, _ app: Visit, _ place: SourceLocation = #_sourceLocation) async throws {
        func row() -> ElementSnapshot? { app.all.first { $0.traits.contains(.button) && $0.label!.contains(words) } }
        while !app.isReached(row(), edge: 40), app.drawn.goOn() { try await app.drawn.settle() }
        try await app.tap(#require(row()?.label, "no row with \(words)", sourceLocation: place), .button, place)
    }
    private func hasNotes(_ app: Visit) -> Bool { app.one("Line 1, ", begins: true) != nil }

    // MARK: The cold start

    /// On the first page as long as there is a piece and no key was struck that day. To open it is no take, and no pedal begins one; it can be played by heart. The first key begins it, one line says what came of it,
    /// and the bars of the slip can be practised. After that there is none until the next day.
    @Test func coldStart() async throws {
        var app = try await Visit()
        #expect(app.one(cold) == nil, "there is no piece yet")
        try await app.close()
        let piece = Made.piece(4)
        app = try await Visit()
        try await app.tap(cold)
        try await app.see(begins)
        try await app.wait(10, "no notes") { hasNotes(app) }
        try await piano("pedal")
        #expect(["Pause", "Start", "Begin", "Continue"].allSatisfy { app.one($0) == nil } && !app.says("%"))
        app.isClear()
        try await app.tap(change)
        try await app.tap("By heart: only the title", [])
        try await app.wait(5, "by heart the notes are still there") { !hasNotes(app) && app.one("Little tune") != nil }
        try await app.tap(change)
        try await app.tap("Show the notes", [])
        try await app.wait(10, "the notes do not come back") { hasNotes(app) }
        try await app.back()
        try await app.see(cold)
        try await piano("stops", "loud")
        try await app.tap(cold)
        try await app.says(#"To the end\. One stop in bar [0-9], [5-7] seconds, then on\."#, within: 40)
        try await piano("silent")
        app.isClear()
        #expect(app.one("Once more today") != nil && app.one("Once more") == nil, "one cold start a day")
        try await app.tap("Listen")
        try await app.tap("Stop")
        try await app.see("Listen")
        try await app.tap("Also in Automatic practice")
        try await app.see("In Automatic practice")
        #expect(Pieces.shared[piece.id]?.excerpts.contains(where: \.isOn) == true)
        try await app.tap("Practise bar", begins: true)
        try await app.wait(15, "the bars do not come") { app.one("Begin") != nil || app.one("Pause") != nil }
        try await app.back()
        try await app.says(#"To the end\. One stop .*"#, within: 5)
        try await app.back()
        try await app.see("Automatic practice")
        #expect(app.one(cold) == nil, "one cold start a day")
        try await app.close()
        Takes.shared.flush()
        let today = Takes.shared.today()
        Takes.shared.today = { today + 1 }
        app = try await Visit()
        #expect(app.one(cold) != nil, "the next day")
        try await app.close()
    }

    /// Held across: what stands there before the first key, and what is said at the end.
    @Test func across() async throws {
        Made.piece(4)
        let app = try await Visit("{}", Drawn.across)
        try await app.press(cold)
        try await app.see(begins)
        try await app.wait(10, "no notes") { hasNotes(app) }
        app.isClear()
        Drawn.step("keys 60")
        try await app.wait(5, "the first key does not begin it") { app.one("Done", .button)?.traits.contains(.notEnabled) == false }
        try app.activate("Done")
        try await app.see("Once more today", within: 10)
        app.isClear()
        try await app.close()
    }

    /// The page of the training later that day: it tells of the cold start, and what is played now is an ordinary take.
    @Test func laterThatDay() async throws {
        finished(bars: 4, days: 0, isCold: true)
        Takes.shared.struck()
        let app = try await Visit()
        #expect(app.one(cold) == nil)
        try await app.tap(Subject.performing.title)
        app.isClear()
        try await piano("exact", "loud")
        try await choose(whole, app)
        try await app.says(whole, within: 40)
        try await piano("silent")
        #expect(app.one("Later that day") != nil && app.one("Once more") != nil)
        app.isClear()
        try await app.tap("Done")
        try await app.scroll(to: "Your last takes")
        let takes = app.everything.compactMap(\.label).filter { $0.hasPrefix("Little tune · ") }
        #expect(takes.count == 2 && takes.count { $0.hasSuffix(" · cold") } == 1, "\(takes)")
        try await app.close()
    }

    // MARK: The way to a recital

    /// The page of each step, from its top to its end, with finished pieces: it can begin.
    @Test(arguments: Performing.Step.allCases, [Drawn.upright, Drawn.across]) func aStep(_ step: Performing.Step, _ size: CGSize) async throws {
        for title in ["Little tune", "Another one"] { finished(title) }
        let app = try await open(step, "{}", size)
        #expect(app.one("Start", .button)?.traits.contains(.notEnabled) == false)
        #expect(app.one(step.task) != nil && app.everything.contains { $0.label == step.right })
        try await app.drawn.through { screen in #expect(app.drawn.faults.isEmpty, "screen \(screen)") }
        try await app.close()
    }

    /// A programme of one's own: the app takes finished pieces alone, by hand each can be chosen, in the order of the taps.
    @Test func aProgramme() async throws {
        for title in ["Little tune", "Another one"] { Made.piece(4, title: title) }
        let app = try await open(.row)
        #expect(app.one("Start", .button)?.traits.contains(.notEnabled) == true, "no piece is finished")
        for title in ["Another one", "Little tune"] {
            try await choose(title, app)
        }
        #expect(Takes.shared.programme.compactMap { Pieces.shared[$0]?.title } == ["Another one", "Little tune"])
        #expect(app.one("Start", .button)?.traits.contains(.notEnabled) == false)
        try await piano("exact", "loud")
        try await app.tap("Start")
        try await app.see("1 of 2. The first key begins. Play on to the end, whatever happens.")
        try await app.see("2 of 2. The first key begins. Play on to the end, whatever happens.", within: 30)
        try await app.see("It went well", within: 30)
        #expect(app.all.count { $0.label == whole } == 2)
        app.isClear()
        try await piano("silent")
        try await app.tap("Done")
        try await app.scroll(to: "As suggested", .button)
        try await app.tap("As suggested")
        #expect(Takes.shared.programme.isEmpty)
        try await app.close()
    }

    /// The page goes dark in the middle, and it is said that the player went on. With nothing that happens it says what counts then.
    @Test func goingOn() async throws {
        finished()
        let nothing = "Nothing: then it goes well when you reach the end and play nothing twice."
        let app = try await open(.on, #"{"performing":{"coughs":false,"times":1,"dark":2}}"#)
        try await app.turn("The page goes dark")
        try await app.scroll(to: nothing)
        try await app.turn("The page goes dark")
        try await app.gone(nothing)
        try await piano("exact", "loud")
        try await app.tap("Start")
        try await app.see("Whatever happens, play on.")
        try await app.see("The page is dark", within: 20)
        app.isClear()
        try await app.gone("The page is dark")
        try await app.see(whole, within: 30)
        #expect(app.says("Dark in bar ") && app.says("you played on"))
        app.isClear()
        try await app.close()
    }

    /// The app names one place after the other. Which ones there are is chosen by their bars.
    @Test func startingAnywhere() async throws {
        let piece = finished()
        let app = try await open(.start, #"{"performing":{"starts":2,"bars":2}}"#)
        try await app.scroll(to: "Change the places", .button)
        try await app.tap("Change the places")
        try await app.wait(5, "the places") { app.bar == "You begin at the blue bars" }
        let before = Takes.shared.starts(piece, Store.shared.settings.performing), new = try #require((1..<6).first { !before.contains($0) })
        try await app.tap("Bar \(new + 1)")
        try await app.see("Bar \(new + 1), a place to begin")
        app.isClear()
        #expect(Pieces.shared[piece.id]?.way?.starts == (before + [new]).sorted())
        try await app.tap("Done")
        try await app.see("Bar \(new + 1)", begins: true)
        try await piano("exact", "loud")
        try await app.tap("Start")
        try await app.see("Hands off the keys")
        try await app.see("Begin in bar ", begins: true, within: 10)
        app.isClear()
        try await app.see("2 of 2 places went well.", within: 60)
        app.isClear()
        try await app.close()
    }

    /// Bars of one's own, chosen in the notes, and back to those that the app takes. Once a key was struck the cold start is an ordinary take.
    @Test func chosenBars() async throws {
        finished()
        Takes.shared.struck()
        let app = try await open(.cold)
        #expect(app.one(Performing.later) != nil)
        try await app.scroll(to: "Choose the bars", .button)
        try await app.tap("Choose the bars")
        try await app.wait(15, "the notes") { app.one("Bar 8") != nil }
        try await app.drawn.settle()
        func middle(_ bar: Int) throws -> CGPoint { let frame = try #require(app.one("Bar \(bar)")).frame; return CGPoint(x: frame.midX, y: frame.midY) }
        // The first tap takes another bar in place of all of them.
        try await app.touch(middle(5))
        try await app.draw([middle(5), middle(7)], rests: 0.6)
        try await app.see("Bars 5 to 7")
        app.isClear()
        try await app.tap("Done")
        try await app.wait(5, "the bars are not taken") { app.says("Bars 5 to 7") }
        try await piano("exact", "loud")
        try await app.tap("Start")
        try await app.see("Little tune, bars 5 to 7, change")
        try await app.see("To the end of bar 7, without a stop.", within: 30)
        try await piano("silent")
        try await app.tap("Done")
        try await app.scroll(to: "Choose the bars", .button)
        try await app.tap("Choose the bars")
        try await app.tap("As suggested")
        try await app.wait(5, "not the whole piece") { app.says("The whole piece") }
        try await app.close()
    }

    /// On 25 keys the app takes the piece that lies there; the other one says how many keys it needs, and cannot be begun. The take is played on the keys that there are.
    @Test func onFewKeys() async throws {
        Made.piece(4); Made.piece(8, title: "Longer one")
        try await Drawn.onFewKeys {
            let app = try await open(.cold, #"{"keyCount":25}"#)
            try await app.wait(5, "not the piece that lies there") { app.says("Little tune") }
            #expect(app.one("Start", .button)?.traits.contains(.notEnabled) == false)
            try await app.choose("Longer one · needs 27 keys", from: "Piece")
            try await app.see("These bars need 27 keys, and the keyboard in use has 25.")
            #expect(app.one("Start", .button)?.traits.contains(.notEnabled) == true)
            app.isClear()
            try await app.choose("Little tune", from: "Piece")
            try await app.gone("These bars need 27 keys, and the keyboard in use has 25.")
            try await piano("exact", "loud")
            try await app.tap("Start")
            try await app.see(whole, within: 40)
            try await piano("silent")
            app.isClear()
            try await app.close()
        }
    }

    /// A short piece from the app's collection, and after it another one.
    @Test(.enabled(if: Library.isThere, "this copy of the app has no pieces")) func aShortPiece() async throws {
        let app = try await open(.take, #"{"performing":{"shortest":4,"longest":8}}"#)
        #expect(app.one("From the app's collection") != nil || app.says("From the app's collection"))
        try await piano("exact", "loud")
        try await app.tap("Start")
        try await app.see(whole, within: 90)
        try await piano("silent")
        app.isClear()
        let title = app.bar
        try await app.tap("Another one")
        try await app.see("The first key begins. Play on to the end, whatever happens.")
        try await app.wait(10, "no notes") { hasNotes(app) }
        #expect(app.bar != nil && app.one(whole) == nil, "\(title ?? "")")
        try await app.close()
    }

    /// The steps in an order of one's own.
    @Test func order() async throws {
        finished()
        let app = try await Visit()
        try await app.tap(Subject.performing.title)
        try await app.tap("Settings")
        try await app.scroll(to: "Order", .button)
        try await app.tap("Order")
        try await app.tap("A recital next")
        try await app.back()
        try await app.tap("Done")
        try await app.wait(5, "the menu does not close") { app.drawn.window.rootViewController?.presentedViewController == nil }
        let row = try #require(app.everything.compactMap(\.label).first { $0.hasSuffix(". A recital") })
        #expect(row != "8. A recital")
        app.isClear()
        try await app.close()
    }

    /// In Automatic practice what came of it stands there for a while, and then the work goes on.
    @Test(.enabled(if: Library.isThere, "this copy of the app has no pieces")) func automaticPractice() async throws {
        let others = Subject.allCases.filter { $0 != .performing }.map { #""\#($0.rawValue)""# }.joined(separator: ",")
        let app = try await Visit(#"{"waitForPedal":false,"practiceWithout":[\#(others)],"performing":{"shortest":4,"longest":8,"shown":4}}"#)
        try await piano("exact", "loud")
        try await app.tap("Automatic practice")
        try await app.tap("Begin now")
        try await app.see("Go on", within: 90)
        try await piano("silent")
        #expect(app.one(whole) != nil)
        app.isClear()
        try await app.wait(15, "it does not go on by itself") { app.one("Go on") == nil }
        try await app.close()
    }
}
