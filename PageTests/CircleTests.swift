import SwiftUI
import Testing
@testable import PianoTraining

/// The circle of fifths on the page of Theory: blank while something is asked, with the names afterwards, on the keys and under the finger.
@MainActor @Suite(.serialized, .shown) struct CircleTests {
    init() { Drawn.step("silent") }

    /// Windows from a narrow one to a whole iPad.
    nonisolated static let sizes = [Drawn.upright, CGSize(width: 585, height: 820), CGSize(width: 400, height: 1180)]

    /// From the first page to where this alone is asked, in this key.
    private func open(_ item: String, in key: Int, _ size: CGSize = Drawn.upright) async throws -> Visit {
        let app = try await Visit(#"{"waitForPedal":false,"autoTheory":false,"theory":{"isTheory":true,"kinds":["circle"],"chosen":["\#(item)"],"keys":[\#(key)],"spacing":6}}"#, size)
        // No touch arrives on a page held across.
        if size == Drawn.across { try app.activate(Subject.theory.title) } else { try await app.tap(Subject.theory.title) }
        return app
    }
    private func circle(_ app: Visit) -> (value: String, frame: CGRect)? { app.all.first { $0.label == "Circle of fifths" }.map { ($0.value ?? "", $0.frame) } }
    private func see(_ app: Visit, _ value: String) async throws { try await app.wait(20, "the circle with “\(value)”, but \(circle(app)?.value ?? "none")") { circle(app)?.value == value } }
    /// Letters and notes are dark, the lines and the ring are not.
    private func isBlank(_ app: Visit) throws -> Bool { app.drawn.picture.ink(in: try #require(circle(app)).frame) == nil }

    /// Nothing is written on the circle until the key is struck; then the name stands at its place and the signature in the middle.
    @Test(arguments: sizes) func aCircledPlace(_ size: CGSize) async throws {
        let app = try await open("circle:major:9", in: 4, size)
        try await app.see("A place is circled: play the tonic of its major key", within: 20)
        try await see(app, "Circled: major key, 3 steps counterclockwise. No names")
        try await app.drawn.settle()
        #expect(try isBlank(app))
        let asked = try #require(circle(app)).frame
        Attachment.record([UInt8](app.drawn.picture.pngData()!), named: "circle \(Int(size.width)) asked.png")
        Drawn.step("keys 63")
        try await see(app, "major key, 3 steps counterclockwise: E♭")
        try await app.see("E♭ major")
        try await app.see("Correct")
        #expect(try !isBlank(app))
        #expect(circle(app)?.frame == asked, "the answer moves the circle or makes it smaller")
        Attachment.record([UInt8](app.drawn.picture.pngData()!), named: "circle \(Int(size.width)) found.png")
        try await app.close()
    }

    /// A wrong key: what was asked for stands there, with what it means, and is played.
    @Test func aWrongKey() async throws {
        let app = try await open("circle:both:6", in: 13)
        try await see(app, "Circled: major key, at the bottom and minor key, at the bottom. No names")
        Drawn.step("keys 60")
        try await see(app, "major key, at the bottom: F♯ or G♭. minor key, at the bottom: D♯m or E♭m")
        try await app.see("Incorrect")
        #expect(app.says("The minor key stands inside the major key with the same signature"))
        try await app.drawn.settle()
        Attachment.record([UInt8](app.drawn.picture.pngData()!), named: "circle wrong.png")
        Drawn.step("keys 66 63")
        try await app.see("Correct")
        try await app.close()
    }

    /// A key is looked for on the circle: each of the twelve places is reached by the finger, a wrong one shows the right one, and that one ends it.
    @Test(arguments: sizes) func aPlaceIsTapped(_ size: CGSize) async throws {
        let app = try await open("circle:find", in: 4, size)
        try await app.see("Where does E♭ major stand?", within: 20)
        try await app.see("Tap its place: no key shows where it stands")
        let steps = (1...5).map { "\($0) step\($0 == 1 ? "" : "s")" }, places = ["at the top", "at the bottom"] + steps.map { $0 + " clockwise" } + steps.map { $0 + " counterclockwise" }
        try await app.drawn.settle()
        #expect(places.allSatisfy { app.one($0, .button)?.isHittable == true }, "\(places.filter { app.one($0, .button)?.isHittable != true })")
        Attachment.record([UInt8](app.drawn.picture.pngData()!), named: "circle \(Int(size.width)) find.png")
        try await app.tap("3 steps clockwise")
        try await app.see("Incorrect")
        try await app.tap("3 steps counterclockwise")
        try await app.see("Correct")
        try await see(app, "major key, 3 steps counterclockwise: E♭")
        try await app.close()
    }

    /// How many: five answers below the circle, by a tap.
    @Test(arguments: sizes) func howMany(_ size: CGSize) async throws {
        let app = try await open("circle:count", in: 4, size)
        try await app.see("How many sharps or flats has E♭ major?", within: 20)
        try await see(app, "No names")
        try await app.drawn.settle()
        Attachment.record([UInt8](app.drawn.picture.pngData()!), named: "circle \(Int(size.width)) count.png")
        try await app.tap("3♭", begins: true)
        try await app.see("Correct")
        try await app.see("E♭ major: 3 flats")
        try await app.close()
    }

    /// Across, and with the longest words: the whole circle, key after key.
    @Test func allTwelveAcross() async throws {
        let app = try await open("circle:back", in: 7, Drawn.across)
        try await see(app, "Circled: major key, at the top. major key, at the top: C")
        Drawn.step("keys 60 65 58")
        try await app.wait(20, "three keys, but \(circle(app)?.value ?? "none")") { circle(app)?.value.hasPrefix("Circled: major key, 3 steps counterclockwise. ") == true }
        try await app.drawn.settle()
        Attachment.record([UInt8](app.drawn.picture.pngData()!), named: "circle round.png")
        try await app.see("Play the 12 notes: 3 of 12")
        try await app.close()
    }
}
