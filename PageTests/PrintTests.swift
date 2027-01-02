import SwiftUI
import Testing
@testable import PianoTraining

/// The sheet of the print: papers, the height of the staff, and a fingering that is written with a tap on its note.
@MainActor @Suite(.serialized, .shown) struct PrintTests {
    @Test func papersSizesAndAFinger() async throws {
        Made.begin()
        let own = Made.piece(12), app = try await Visit()
        try await app.tap("Learn a piece")
        try await app.scroll(to: "Little tune", begins: true)
        try await app.tap("Little tune", [], begins: true)
        try await app.see("Bar 1", within: 15)
        try await app.tap("Print")
        try await app.see("Page 1", within: 30)
        func note(_ part: String) -> Bool { app.all.contains { $0.label!.contains(part) } }
        try await app.tap("A3 booklet"); try await app.wait(10, "a booklet") { note("of A3") }
        try await app.tap("Henle's size"); try await app.wait(10, "the size of Henle") { note("235 × 310 mm") }
        try await app.tap("A4"); try await app.wait(10, "A4") { !note("235 × 310 mm") && !note("of A3") }
        try await app.step("Staff", up: false, 5); try await app.see("Staff 5.0 mm", begins: true)
        try await app.step("Staff", up: true, 12); try await app.see("Staff 10.0 mm", begins: true)
        try await app.step("Staff", up: false, 7); try await app.see("Staff 6.5 mm", begins: true)
        try await app.wait(10, "it is made") { app.one("Print", .button)?.traits.contains(.notEnabled) == false }
        try await app.drawn.settle()

        try await app.turn("Write fingerings")
        try await app.see("Tap a note.")
        // Where a note lies on the paper is asked of the same pages, made here.
        let paper = try PrintedScore(own.sheet.written(over: nil), title: own.sheet.title, composer: "", paper: .a4, size: 6.5, fingers: [:], numbers: Store.shared.settings.playing.numbers), page = paper.paper.page
        let spots = stride(from: 20.0, to: page.height / 2, by: 1).lazy.flatMap { y in stride(from: 15.0, to: page.width - 15, by: 1).lazy.map { CGPoint(x: $0, y: y) } }
        let spot = try #require(spots.first { paper.note(at: $0, on: 0) != nil }), place = try #require(paper.note(at: spot, on: 0)?.place)
        let frame = try #require(app.one("Page 1")?.frame), scale = frame.width / page.width
        try await app.touch(CGPoint(x: frame.minX + scale * spot.x, y: frame.minY + scale * spot.y))
        try await app.see("Finger")
        try await app.tap("3")
        try await app.see("Tap a note.")
        let kept = try JSONDecoder().decode([String: String].self, from: #require(Pieces.shared.kept(own.id, "fingers")))
        #expect(kept == [place: "3"])
        try await app.tap("Close")
        try await app.gone("Page 1")
        try await app.close()
    }
}
