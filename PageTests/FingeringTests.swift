import Hammer
import SwiftUI
import Testing
@testable import PianoTraining

/// Fingering: a passage without numbers, one's own fingers told on five keys, another way beside them, both played, and the one that is kept. Which fingers the app finds is in tools/check-fingers.swift, when a passage counts as done in check-fingering.swift.
@MainActor @Suite(.serialized, .shown) struct FingeringTests {
    private let asks = "which fingers were they?", done = "That’s it"

    init() { for step in ["leave", "silent"] { Drawn.step(step) } }

    /// The passages of one stage; one clean round with each way decides.
    private func open(_ stage: String, _ size: CGSize = Drawn.upright, _ more: String = "") async throws -> Visit {
        Fingering.Shelf.shared = Fingering.Shelf(isKept: false)
        let app = try await Visit.at(.fingers, #"{"waitForPedal":false,"autoFingers":false,"fingering":{"stages":["\#(stage)"],"rounds":1,"ahead":1}\#(more)}"#, size)
        try await app.wait(20, "no passage") { app.says("Nothing counts yet.") && app.one("Passage") != nil }
        try await app.drawn.settle()
        return app
    }

    private func isDone(_ app: Visit) -> Bool { app.one(done, .button)?.traits.contains(.notEnabled) == false }

    /// As if nobody had thought about it: one finger after the other, 1, 3 and 5 for what sounds together. The app's log says how many notes there are.
    private func tell(_ log: Told, _ app: Visit) async throws {
        try await app.wait(5, "it does not ask for the fingers") { app.says(asks) }
        let line = try #require(log.lines.last { $0.contains("fingering tell hand=") }, "the log does not say it"), own = try #require(line.firstMatch(of: #/hand=([01]) counts=([0-9,]+)/#))
        let keys = own.1 == "0" ? [60, 62, 64, 65, 67] : [55, 53, 52, 50, 48]
        try await app.strike(own.2.split(separator: ",").enumerated().map { index, count in count == "1" ? [keys[index % 5]] : count == "2" ? [keys[0], keys[2]] : Array(count == "3" ? [keys[0], keys[2], keys[4]] : keys[0..<Int(count)!]) }, every: 0.15)
        try await app.wait(5, "the fingers are not taken") { isDone(app) }
    }

    /// On 25 keys: the passage lies there, its fingers are told, and it is clean at speed.
    @Test(.enabled(if: Fingering.isThere, "this copy of the app has no passages")) func onFewKeys() async throws {
        try await Drawn.onFewKeys {
            let log = Told(), app = try await open("five", Drawn.upright, #","keyCount":25"#)
            try await app.tap("Tell my fingers")
            try await tell(log, app)
            try await app.tap(done)
            try await app.wait(20, "no answer") { app.one("Play both ways") != nil || app.one("Play it at speed") != nil }
            app.isClear()
            Drawn.step("loud")
            try await app.tap(app.one("Play both ways") != nil ? "Play both ways" : "Play it at speed")
            try await app.wait(120, "none is kept") { app.says("kept") || app.says("Your fingers stay") }
            #expect(!app.says("not clean yet"), "\(app.all.compactMap(\.label))")
            app.isClear()
            Drawn.step("silent")
            try await app.close()
        }
    }

    /// Found, told, put beside another way, played both ways, and kept; the list has it then, and it comes without its numbers.
    @Test(.enabled(if: Fingering.isThere, "this copy of the app has no passages")) func fromFindingToKeeping() async throws {
        let log = Told(), app = try await open("five")
        app.isClear()
        try await app.tap("Tell my fingers")
        try await tell(log, app)
        app.isClear()
        // Not this one: another one comes, and nothing of it is told.
        try await app.tap("Another passage")
        try await app.wait(5, "it is not left") { app.says("Nothing counts yet.") && app.one(done) == nil }
        try await app.tap("Tell my fingers")
        try await tell(log, app)
        // A tap on a note takes its finger back, one of the drawn keys says another one.
        let page = try #require(app.one("Passage")).frame
        for place in stride(from: 0.3, to: 0.9, by: 0.04) where isDone(app) { try await app.touch(CGPoint(x: page.minX + place * page.width, y: page.midY)) }
        if isDone(app) { Attachment.record([UInt8](app.drawn.picture.pngData()!), named: "no note was hit in \(page).png") }
        #expect(!isDone(app), "no note was hit")
        try await app.tap("Finger 3 on E")
        #expect(isDone(app), "the finger is not taken")
        for _ in 0..<2 where isDone(app) { try await app.tap(done) }
        try await app.see("Play both ways")
        #expect(app.one("Yours") != nil && (app.one("Another way") != nil || app.one("In the printed score") != nil))
        app.isClear()
        Drawn.step("loud")
        try await app.tap("Play both ways")
        try await app.see("Now your fingers", within: 10)
        app.isClear()
        try await app.see("Now the other way", within: 60)
        try await app.wait(120, "none is kept") { app.says("The other way is kept") }
        #expect(app.says("without numbers"), "\(app.all.compactMap(\.label))")
        app.isClear()
        Drawn.step("silent")
        try await app.tap("Next passage")
        try await app.see("Tell my fingers", within: 10)
        try await app.back()
        // By hand: those that were found.
        try await app.scroll(to: "List of passages", .button)
        try await app.tap("List of passages")
        try await app.choose("All whose fingers you found", from: "Passages")
        func row() -> ElementSnapshot? { app.all.first { $0.traits.contains(.button) && $0.label!.contains("quarter notes a minute") && $0.label!.contains("hand") } }
        while !app.isReached(row(), edge: 40), app.drawn.goOn() { try await app.drawn.settle() }
        try await app.tap(#require(row()?.label, "it is not in the list"))
        try await app.wait(20, "it does not come from memory") { app.says("from memory") }
        #expect(app.one("Show my fingers") != nil && app.one("Other fingers") != nil && app.one("Another passage") != nil)
        app.isClear()
        try await app.close()
    }

    /// Held across, as far as the two ways beside each other.
    @Test(.enabled(if: Fingering.isThere, "this copy of the app has no passages"), arguments: ["five", "chords"]) func across(_ stage: String) async throws {
        let log = Told(), app = try await open(stage, Drawn.across)
        app.isClear()
        try await app.press("Tell my fingers")
        try await tell(log, app)
        app.isClear()
        try await app.press(done)
        // What may be too wide for the hand is asked first.
        for _ in 0..<4 { if let wide = app.one("Too wide for my ", .button, begins: true)?.label { app.isClear(); try await app.press(wide) } }
        try await app.wait(10, "no answer") { app.one("Play both ways") != nil || app.one("Play it at speed") != nil }
        app.isClear()
        try await app.close()
    }

    /// For both hands: a tap gives a note to the other hand, another one takes it back, and then the fingers of each hand are asked for.
    @Test(.enabled(if: Fingering.isThere, "this copy of the app has no passages")) func bothHands() async throws {
        let log = Told(), app = try await open("both"), page = try #require(app.one("Passage")).frame
        #expect(app.says("A tap on a note gives it to the other hand."))
        func isMoved() -> Bool { app.one("Passage")?.value?.contains("in the other hand") == true }
        #expect(!isMoved())
        var hit = CGPoint.zero
        search: for high in [0.3, 0.2, 0.4, 0.7] { for place in stride(from: 0.2, to: 0.95, by: 0.04) {
            hit = CGPoint(x: page.minX + place * page.width, y: page.minY + high * page.height)
            try await app.touch(hit)
            if isMoved() { break search }
        } }
        if !isMoved() { Attachment.record([UInt8](app.drawn.picture.pngData()!), named: "no note goes over in \(page).png") }
        #expect(isMoved(), "no note goes to the other hand")
        app.isClear()
        try await app.touch(hit)
        #expect(!isMoved(), "it is not taken back")
        try await app.touch(hit)
        #expect(isMoved())
        try await app.tap("Tell my fingers")
        for _ in 0..<2 {
            try await tell(log, app)
            app.isClear()
            try await app.tap(done)
        }
        for _ in 0..<4 { if let wide = app.one("Too wide for my ", .button, begins: true)?.label { try await app.tap(wide) } }
        try await app.wait(10, "no answer") { app.one("Play both ways") != nil || app.one("Play it at speed") != nil }
        app.isClear()
        try await app.close()
    }

    /// All passages behind a stage, for one hand, in one key and at a tempo that was set: a tap plays one.
    @Test(.enabled(if: Fingering.isThere, "this copy of the app has no passages")) func theList() async throws {
        let app = try await Visit(#"{"waitForPedal":false,"autoFingers":false,"fingering":{"stages":["five"],"hands":0,"keys":[]}}"#)
        try await app.tap(Subject.fingers.title)
        try await app.scroll(to: "List of passages", .button)
        try await app.tap("List of passages")
        try await app.wait(5, "the list") { app.bar == "Passages" }
        try await app.drawn.settle()
        app.isClear()
        func row() -> ElementSnapshot? { app.all.first { $0.traits.contains(.button) && $0.label!.contains("right hand · ") } }
        while !app.isReached(row(), edge: 40), app.drawn.goOn() { try await app.drawn.settle() }
        app.isClear()
        let own = try #require(row()?.label, "no passage in it")
        try await app.tap(own)
        try await app.wait(20, "it does not come") { app.says("Nothing counts yet.") && app.says("· right hand") }
        #expect(app.all.contains { $0.label.map { own.hasPrefix($0.components(separatedBy: " · ")[0]) } == true })
        try await app.close()
    }

    /// Whether the camera can see the fingers: nothing was looked at, and it says what it takes for likely.
    @Test func theCamera() async throws {
        let app = try await Visit()
        try await app.tap(Subject.fingers.title)
        try await app.scroll(to: "Look once", .button)
        #expect(app.says(String(Look.guess.prefix(40))))
        app.isClear()
        try await app.close()
    }

    /// The player's own verdict on a round: a note is marked by a tap, and then the app's stands beside it.
    @Test(.enabled(if: Fingering.isThere, "this copy of the app has no passages")) func ownVerdictFirst() async throws {
        let log = Told(), app = try await open("five", Drawn.upright, #","verdictIn":["fingers"]"#)
        try await app.tap("Tell my fingers")
        try await tell(log, app)
        for _ in 0..<2 where isDone(app) { try await app.tap(done) }
        try await app.see("Play both ways", within: 10)
        for step in ["perfect", "loud"] { Drawn.step(step) }
        try await app.tap("Play both ways")
        try await app.see("How did it go?", within: 60)
        #expect(!app.says("% right") && app.one("You: ", begins: true) == nil)
        app.isClear()
        Drawn.step("pedal left")
        try await app.see("Where was it? Tap the place, or play its key")
        let page = try #require(app.one("Passage")).frame
        for place in stride(from: 0.3, to: 0.9, by: 0.04) where app.one("1 place marked") == nil { try await app.touch(CGPoint(x: page.minX + place * page.width, y: page.midY)) }
        try await app.see("1 place marked")
        app.isClear()
        Drawn.step("pedal")
        try await app.wait(5, "the app's verdict") { app.one("You: incorrect. The app: ", begins: true) != nil }
        app.isClear()
        Drawn.step("pedal")
        try await app.wait(5, "it does not go on") { app.one("You: incorrect. The app: ", begins: true) == nil }
        try await app.close()
    }
}
