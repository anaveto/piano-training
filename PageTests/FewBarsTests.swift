import SwiftUI
import Testing
@testable import PianoTraining

/// From a page, or from a piece that is there, to an exercise of a few bars (FewBarsView.swift). The music is made up; what a picture holds is read in `testWayFewBars`.
@MainActor @Suite(.serialized, .shown) struct FewBarsTests {
    /// The first page of a made-up piece, as the app prints it.
    private func picture() throws -> URL {
        let score = try PrintedScore(Made.sheet(16).written(over: nil), title: "Little tune", composer: ""), paper = score.paper.page, scale = 8.0, format = UIGraphicsImageRendererFormat()
        (format.scale, format.opaque) = (1, true)
        let image = UIGraphicsImageRenderer(size: CGSize(width: paper.width * scale, height: paper.height * scale), format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: paper.width * scale, height: paper.height * scale))
            context.cgContext.scaleBy(x: scale, y: scale)
            score.draw(0, in: context.cgContext)
        }
        let file = Made.folder.appendingPathExtension("png")
        try #require(image.pngData()).write(to: file)
        return file
    }

    /// All of a photo or some of its bars; these are chosen by taps, and by the knobs at both ends.
    @Test(.enabled(if: PhotoReader.isThere)) func barsInAPicture() async throws {
        Made.begin()
        let app = try await Visit()
        Inbox.shared.file = try picture()
        try await app.see("Only some bars", within: 90)
        #expect(app.one("The whole piece") != nil)
        try await app.tap("Only some bars")
        func frame(_ number: Int) throws -> CGRect { try #require(app.one("Bar \(number) in the picture")?.frame, "bar \(number)") }
        func middle(_ number: Int) throws -> CGPoint { let own = try frame(number); return CGPoint(x: own.midX, y: own.midY) }
        func chosen() -> [Int] { app.all.filter { $0.label!.hasSuffix(" in the picture") && $0.traits.contains(.selected) }.compactMap { Int($0.label!.split(separator: " ")[1]) }.sorted() }
        try await app.touch(middle(2)); #expect(chosen() == [2])
        try await app.touch(middle(7)); #expect(chosen() == [7])
        try await app.touch(middle(7)); #expect(chosen() == [])
        try await app.touch(middle(3))
        try await app.see("Read 1 bar")
        let last = try frame(3)
        try await app.draw([CGPoint(x: last.maxX, y: last.maxY + 7), middle(4)])
        try await app.see("Read 2 bars")
        let first = try frame(3)
        try await app.draw([CGPoint(x: first.minX, y: first.minY - 7), middle(1)])
        try await app.see("Read 4 bars")
        #expect(chosen() == [1, 2, 3, 4])
        // One bar alone is read and kept: an exercise, and no piece.
        try await app.touch(middle(6))
        try await app.tap("Read 1 bar")
        try await app.see("Done", within: 90)
        try await app.tap("Done")
        try await app.wait(10, "where it is") { app.all.contains { $0.label!.contains("is kept in Scales and exercises") } }
        #expect(Pieces.shared.exercises.map(\.sheet.bars.count) == [1] && Pieces.shared.listed.isEmpty)
        try await app.close()
    }

    /// Bars of a piece that is there; an exercise is opened to change its notes and left, and one is deleted once the question is answered.
    @Test func ofAPieceThatIsThere() async throws {
        Made.begin()
        let piece = Made.piece(12)
        Pieces.shared.save(piece.exercise(8..<10))
        let app = try await Visit()
        try await app.tap("Scales and exercises")
        try await app.tap("From one of your pieces")
        try await app.see("Tap a bar.", begins: true, within: 15)
        try await app.wait(15, "its bars") { app.one("Bar 4", .button) != nil }
        try await app.drawn.settle()
        func middle(_ number: Int) throws -> CGPoint { let own = try #require(app.one("Bar \(number)", .button)?.frame); return CGPoint(x: own.midX, y: own.midY) }
        try await app.draw([middle(2), middle(4)], rests: 0.6)
        try await app.see("Bars 2 to 4")
        try await app.tap("Done")
        let new = "Bars 2 to 4 of Little tune", old = "Bars 9 to 10 of Little tune"
        try await app.see("Start " + new)
        #expect(app.one("Start " + old) != nil)
        try await app.tap("More for " + new)
        try await app.tap("Change notes")
        try await app.wait(10, "its notes") { app.one("Line 1, ", begins: true) != nil }
        try await app.tap("Cancel")
        try await app.tap("More for " + new)
        try await app.tap("Delete")
        try await app.see("Delete “\(new)”?")
        try await app.tap("Delete")
        try await app.gone("Start " + new)
        #expect(app.one("Start " + old) != nil && Pieces.shared.exercises.map(\.title) == [old] && Pieces.shared[piece.id] == piece)
        try await app.close()
    }

    private func draft(_ title: String) { Draft.keep(Work(id: Pieces.newID(), sheet: Made.sheet(2, title: title, hasLeft: false), source: .picture, isExercise: true), isNew: true) }

    // The last one: the test piano ends a round in free tempo with its pedal some seconds later, which would start the work of a case behind it.
    /// What was read is kept with "Done" and begins with "Practise": it stands in Technique, its minutes count there, and Pieces has no new piece.
    @Test func keptOrBegun() async throws {
        Made.begin()
        Drawn.step("exact")
        draft("First bars")
        let app = try await Visit()
        try await app.tap("Scales and exercises")
        try await app.see("Practise")
        try await app.tap("Done")
        try await app.see("Make an exercise from your music")
        try await app.wait(5, "it is kept and can start") { app.one("Start First bars", .button)?.traits.contains(.notEnabled) == false }
        try await app.back()
        draft("Other bars")
        let before = (Drawn.statistics.today(.technique), Drawn.statistics.today(.passages))
        try await app.tap("Scales and exercises")
        try await app.tap("Practise")
        try await app.see("Begin", within: 10)
        try await app.tap("Begin")
        try await app.wait(30, "it is played") { Drawn.statistics.today(.technique) > before.0 + 5 }
        #expect(Drawn.statistics.today(.passages) == before.1, "not for Pieces")
        try await app.back()
        try await app.back()
        try await app.tap("Learn a piece")
        try await app.see("Write by hand")
        #expect(!app.all.contains { $0.label!.contains("First bars") || $0.label!.contains("Other bars") || $0.label!.hasSuffix(" bars") })
        #expect(Pieces.shared.exercises.count == 2 && Pieces.shared.listed.isEmpty)
        try await app.close()
    }
}
