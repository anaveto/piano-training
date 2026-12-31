import PDFKit
import SwiftUI
import Testing
@testable import PianoTraining

/// A piece from a photo that a later version of the app reads better: what its page says, and what the user does about it. Whose bar it is, is in RuleTests/KeptReadingTests.swift.
@MainActor @Suite(.serialized) struct ReadAgainTests {
    init() { Made.begin() }

    /// Bar 5 is the user's. The newer version reads bars 3, 5 and 7 otherwise: one note a step lower.
    private func piece() async throws -> (first: Sheet, mine: Sheet, newer: Sheet) {
        let page = Made.sheet(8).read(), first = page.sheet
        var mine = first, newer = first
        mine.bars[4].voices[0].events[1].pitches[0].step += 3
        for bar in [2, 4, 6] { newer.bars[bar].voices[0].events[3].pitches[0].step -= 1 }
        Pieces.shared.save(Work(id: "page", sheet: mine, source: .picture))
        Pieces.shared.save(picture: try #require(page.picture.jpegData(compressionQuality: 0.8)), of: "page")
        var kept = ScanKept(pages: [.init(text: nil, height: page.picture.size.height)])
        (kept.bars, kept.again, kept.number) = (first.alike, first.alike, 0)
        Pieces.shared.keep(kept, of: "page")
        await Pieces.shared.correctAgain(corrects: true, found: { _ in nil }, read: { _, _ in newer })
        return (first, mine, newer)
    }
    private func open(_ size: CGSize = Drawn.upright) async throws -> Visit {
        try await Visit(on: NavigationStack { PieceView(player: Drawn.player, statistics: Drawn.statistics, course: Courses.shared.passages, id: "page") }, size)
    }
    private func keep(_ app: Visit, _ name: String) { Attachment.record([UInt8](app.drawn.picture.pngData()!), named: name + ".png") }
    private var bars: [Sheet.Bar] { Pieces.shared["page"]!.sheet.unslurred }
    private func change(_ app: Visit) -> String? { app.all(identifier: "Change").first?.label }

    /// It says which bars were corrected, and which are the user's and only read otherwise.
    @Test(arguments: [Drawn.upright, Drawn.across]) func whatThePageSays(_ size: CGSize) async throws {
        _ = try await piece()
        let app = try await open(size)
        try await app.see("The app reads this page better now. It corrected bars 3 and 7.")
        try await app.see("It also reads bar 5 otherwise. It stays as you have it, and you choose bar by bar.")
        for name in ["Look at them", "Take all back", "All right"] { #expect(app.isReached(app.one(name, .button)), "\(name)") }
        #expect(app.drawn.faults.isEmpty, "\(app.drawn.faults)")
        keep(app, "corrected-\(Int(size.width))")
        try await app.close()
    }

    /// Bar by bar in the editor, beside the picture: one is taken back, one of the user's is corrected, the third is left open and stays on the page.
    @Test func barByBar() async throws {
        let (_, mine, newer) = try await piece(), app = try await open()
        try await app.tap("Look at them")
        try await app.wait(10, "the first change") { change(app) == "Read better in bar 3: notes." && app.one("Picture") != nil }
        #expect(app.drawn.faults.isEmpty, "\(app.drawn.faults)")
        keep(app, "in-the-editor")
        try await app.tap("Take back")
        try await app.tap("Next change")
        try await app.wait(5, "the bar of the user") { change(app) == "The app now reads bar 5 otherwise: notes. Yours stays unless you correct it." }
        keep(app, "offered")
        try await app.tap("Correct it")
        try await app.tap("Confirm")
        try await app.see("The app reads this page better now. It corrected bar 7.")
        #expect(bars[2] == mine.unslurred[2] && bars[6] == newer.unslurred[6])
        // The user's note and the one that is read better now.
        #expect(bars[4].voices[0].events[1] == mine.bars[4].voices[0].events[1] && bars[4].voices[0].events[3] == newer.bars[4].voices[0].events[3])
        try await app.tap("All right")
        try await app.gone("The app reads this page better now. It corrected bar 7.")
        #expect(bars[6] == newer.unslurred[6] && Pieces.shared["page"]?.corrected == ScanKept.now)
        try await app.close()
    }

    @Test func allTakenBack() async throws {
        let (_, mine, _) = try await piece(), app = try await open()
        try await app.tap("Take all back")
        try await app.wait(5, "it is as it was") { bars == mine.unslurred && !app.says("The app reads this page better now") }
        try await app.close()
    }

    /// A photo that was read before its reading was kept is read again when the user wants it. Without notes in it the piece stays.
    @Test(.enabled(if: PhotoReader.isThere, "this copy of the app has no reader")) func anOldPhoto() async throws {
        let page = Made.sheet(8).read(), blank = UIGraphicsImageRenderer(size: page.picture.size).image { UIColor.white.setFill(); $0.fill(CGRect(origin: .zero, size: page.picture.size)) }
        Pieces.shared.save(Work(id: "page", sheet: page.sheet, source: .picture))
        Pieces.shared.save(picture: try #require(blank.jpegData(compressionQuality: 0.8)), of: "page")
        let app = try await open()
        try await app.see("The app reads photos better than on the day", begins: true)
        #expect(app.drawn.faults.isEmpty, "\(app.drawn.faults)")
        keep(app, "old-photo")
        try await app.tap("Read the photo again")
        try await app.see("No notes were found in the photo this time. Your piece stays as it is.", within: 60)
        #expect(bars == page.sheet.unslurred)
        keep(app, "old-photo-without-notes")
        try await app.close()
    }

    /// Two pieces from before their reading was kept, from the same printed page, with bar 3 changed by the user. Of one the log still has the reading: at the start the app finds out by itself which bar is
    /// the user's, and offers nothing. The other one is read again: bar 3 is offered, and nothing is changed.
    @Test(.enabled(if: PhotoReader.isThere, "this copy of the app has no reader")) func piecesFromBefore() async throws {
        let print = try PrintedScore(Made.sheet(8).written(over: nil), title: "Little tune", composer: "", paper: .a4, size: PrintedScore.size, fingers: [:], numbers: .lines)
        let page = try #require(PDFDocument(data: print.pdf())?.page(at: 0)), picture = try #require(await ScorePages.picture(of: page))
        let first = try await PhotoReader.read(1, from: "a printed page", progress: { _, _ in true }) { _ in picture }
        var mine = first.sheet.confirmed
        try #require(mine.bars.count == 8)
        mine.bars[2].voices[0].events[1].pitches[0].step += 3
        let photo = try #require(PhotoReader.joined(first.pages).jpegData(compressionQuality: 0.8))
        for (id, number) in [("page", nil), ("logged", first.number)] {
            var work = Work(id: id, sheet: mine, source: .picture)
            work.photo = number
            Pieces.shared.save(work)
            Pieces.shared.save(picture: photo, of: id)
        }
        await PhotoReader.correctAgain()
        let kept = try #require(await Pieces.shared.reading("logged"))
        #expect(kept.changes == nil && kept.bars?.count == 8 && Pieces.shared["logged"]?.sheet == mine && Pieces.shared["logged"]?.corrected == ScanKept.now)
        #expect(kept.bars.map { $0.indices.filter { bar in $0[bar] != mine.alike[bar] } } == [2], "by the page as it is kept, the user changed other bars")
        #expect(await Pieces.shared.reading("page") == nil)

        let app = try await open()
        try await app.tap("Read the photo again")
        try await app.wait(180, "what it reads otherwise") { app.says("The app now reads bar") }
        keep(app, "read-again")
        let changes = try #require(await Pieces.shared.reading("page")?.changes)
        #expect(changes.contains { $0.bar == 2 } && changes.allSatisfy { !$0.isMade && $0.isOffer } && Pieces.shared["page"]?.sheet == mine, "\(changes.map(\.bar))")
        try await app.tap("Leave all as it is")
        try await app.wait(5, "it is settled") { !app.says("The app now reads bar") && !app.says("The app reads photos better") }
        #expect(Pieces.shared["page"]?.sheet == mine)
        try await app.close()
    }
}
