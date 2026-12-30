import CoreImage.CIFilterBuiltins
import PDFKit
import SwiftUI
import Testing
@testable import PianoTraining

/// From a photo or from pages to the editor: what the app says, asks and keeps on the way. Whole pages go through the reader in testWayPhoto, testWayPDF and testWayShare (UITests/Ways.swift).
@MainActor @Suite(.serialized) struct PhotoTests {
    private let folder = emptyFolder(), end = End()
    init() { (Pieces.shared, Originals.shared) = (Pieces(folder), Originals(emptyFolder())) }
    private final class End { var isLeft = false, work: Work? }

    /// A sheet of paper with words and no notes.
    private static let blank: UIImage = {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 600, height: 800), format: format).image { page in
            UIColor.white.setFill(); page.fill(CGRect(x: 0, y: 0, width: 600, height: 800))
            for line in 0..<6 { ("Milk, bread and eggs" as NSString).draw(at: CGPoint(x: 60, y: 80 + 60 * line), withAttributes: [.font: UIFont.systemFont(ofSize: 28)]) }
        }
    }()
    /// Two bars as the app prints them.
    private static func print(_ sheet: Sheet = Sheet("C5:4 D5:4 E5:4 F5:4 | G5:2 E5:2", "C3:1 | G3:1")) async throws -> Data { try await PrintedScore.pdf(of: sheet.file(), title: "Two bars", composer: "") }
    private static func picture(of pdf: Data) throws -> UIImage {
        let page = try #require(PDFDocument(data: pdf)?.page(at: 0)), box = page.bounds(for: .cropBox)
        return PhotoReader.upright(page.thumbnail(of: CGSize(width: 1600, height: 1600 * box.height / box.width), for: .cropBox), most: 2600)
    }
    private static func blurred(_ picture: UIImage, _ radius: Float) throws -> UIImage {
        let image = CIImage(cgImage: try #require(picture.cgImage)), filter = CIFilter.gaussianBlur()
        (filter.inputImage, filter.radius) = (image.clampedToExtent(), radius)
        let soft = try #require(filter.outputImage)
        return UIImage(cgImage: try #require(CIContext().createCGImage(soft, from: image.extent)))
    }

    private func editor(_ picture: UIImage, _ sheet: Sheet = Sheet(), names: [KnownPiece.Name] = []) async throws -> Visit {
        let end = end
        return try await Visit(on: SheetEditor(player: Drawn.player, draft: Draft(Work(id: "photo", sheet: sheet, source: .picture), picture: picture, names: names, isNew: true)) { work, _ in (end.isLeft, end.work) = (true, work) })
    }

    // MARK: Nothing to read

    /// The page says what to do, the log what was tried, and the picture is kept beside it.
    @Test func aPictureWithoutNotes() async throws {
        let told = Told(), app = try await editor(Self.blank)
        try await app.see("The picture was not read", within: 60)
        #expect(app.one(SheetEditor.nothingRead) != nil && SheetEditor.nothingRead.contains("Take each page by itself"))
        try await app.tap("Cancel")
        try await app.wait(5, "it is left") { end.isLeft }
        #expect(end.work == nil && Pieces.shared.all.isEmpty)
        let lines = told.lines
        #expect(lines.contains { $0.contains("page 1: 600 x 800") } && lines.contains { $0.contains("failed, ") })
        let name = try #require(lines.first { $0.contains("kept as ") }?.components(separatedBy: "kept as ").last), all = FileManager.default.enumerator(at: .libraryDirectory.appending(path: "Logs/kept"), includingPropertiesForKeys: nil)?.compactMap { ($0 as? URL)?.lastPathComponent }
        #expect(name.hasSuffix("page1.jpg") && all?.contains((name as NSString).lastPathComponent) == true, "\(name)")
        try await app.close()
    }

    /// Pages of a file: the same is said there, and the pages stay.
    @Test func pagesWithoutNotes() async throws {
        let pdf = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 420, height: 595)).pdfData { file in for _ in 0..<2 { file.beginPage(); Self.blank.draw(in: CGRect(x: 0, y: 0, width: 420, height: 560)) } }
        let taken = try Originals.shared.take(pages: pdf, "List.pdf", from: "Files", for: ScorePiece(title: "List", composer: ""))
        let app = try await Visit(on: NavigationStack { ScorePages(taken: taken, player: Drawn.player, close: {}, done: { _ in }) })
        try await app.tap("Read the notes")
        try await app.see("Reading the notes, page 1 of 2")
        try await app.see("No notes were found on these pages.", within: 60)
        #expect(Originals.shared.all.map(\.id) == [taken.id])
        try await app.close()
    }

    /// For an exercise from a few bars: it goes on by hand, back to the photo, and back to where it was taken.
    @Test func aFewBarsWithoutNotes() async throws {
        struct Host: View {
            @State private var isOpen = true
            var body: some View { Text(isOpen ? "" : "Technique").fullScreenCover(isPresented: $isOpen) { FewBars(player: Drawn.player, from: .picture(PhotoTests.blank)) { _, _ in } } }
        }
        let app = try await Visit(on: Host())
        try await app.see(SheetEditor.nothingRead, within: 60)
        #expect(app.one("The whole piece") == nil)
        try await app.tap("Write them by hand")
        try await app.see("Done")
        try await app.tap("Cancel")
        if app.one("Leave") != nil { try await app.tap("Leave", []) }
        try await app.see(SheetEditor.nothingRead)
        try await app.tap("Cancel")
        try await app.see("Technique")
        try await app.close()
    }

    // MARK: A page that is not sharp

    /// It is asked about before the reading: taken again, nothing is kept.
    @Test func aBlurredPageIsTakenAgain() async throws {
        let sharp = try Self.picture(of: await Self.print()), soft = try Self.blurred(sharp, 6)
        #expect(!ScanTurn.needed(sharp.cgImage!).look.isBlurred)
        let told = Told(), app = try await editor(soft)
        try await app.see("Page 1 is blurred", within: 20)
        #expect(app.drawn.faults.isEmpty)
        try await app.tap("Take it again")
        try await app.wait(5, "it is left") { end.isLeft }
        #expect(end.work == nil && told.lines.contains { $0.contains("page 1: asks, as it is blurred") })
        try await app.close()
    }

    /// Read as it is, it goes on to its notes; the log tells every step, up to the piece that it became.
    @Test func aBlurredPageIsReadAsItIs() async throws {
        let told = Told(), app = try await editor(try Self.blurred(Self.picture(of: await Self.print()), 4))
        try await app.see("Page 1 is blurred", within: 20)
        try await app.tap("Read it as it is")
        try await app.see("Reading the notes")
        #expect(app.one("Page 1 is blurred") == nil)
        try await app.wait(60, "the notes") { app.one("Confirm", .button)?.traits.contains(.notEnabled) == false && app.has(1, 1) }
        try await app.tap("Confirm")
        try await app.wait(5, "it is left") { end.isLeft }
        let lines = told.lines
        for step in ["asks, as it is blurred", "is read as it is", "done: ", "became the piece photo"] { #expect(lines.contains { $0.contains(step) }, "\(step)") }
        #expect(Pieces.shared["photo"]?.photo != nil && UIImage(contentsOfFile: Pieces.shared.picture("photo").path) != nil)
        try await app.close()
    }

    // MARK: Its name

    /// The name that was found stands over the picture; the others that it may have, and one of the user's own, are one tap away.
    @Test func theNameThatWasFound() async throws {
        var page = EditorTests.page
        (page.title, page.composer) = ("Evening song", "A. Nobody")
        let (sheet, picture) = page.read(), names = [KnownPiece.Name(title: "Evening song", composer: "A. Nobody"), .init(title: "Morning song", composer: "B. Nobody")]
        let app = try await editor(picture, sheet, names: names)
        #expect(app.bar == "Evening song")
        func open() async throws { try await app.hand.fingerTap(at: app.middle(of: "Name of the piece")); try await app.see("Another name") }
        try await open()
        try await app.tap("Morning song, B. Nobody", [])
        try await app.wait(5, "the other name") { app.bar == "Morning song" }
        try await open()
        try await app.tap("Another name", [])
        let field = try await app.field("Title")
        field.selectAll(nil)
        try await app.type("Night song")
        try await app.tap("Done")
        try await app.tap("Confirm")
        try await app.wait(5, "it is left") { end.isLeft }
        #expect(Pieces.shared["photo"]?.title == "Night song")
        try await app.close()
    }

    // MARK: Pages of a file

    /// Notes that the file holds need no reader. What is not certain is said, and the editor opens at the first such bar, with the page beside it.
    @Test func pagesThatHoldTheirNotes() async throws {
        let pdf = try await Self.print(EditorTests.page), taken = try Originals.shared.take(pages: pdf, "Own.pdf", from: "Files", for: ScorePiece(title: "Own", composer: ""))
        let end = end, app = try await Visit(on: NavigationStack { ScorePages(taken: taken, player: Drawn.player, close: {}, done: { (end.isLeft, end.work) = (true, $0) }) })
        try await app.see("The pages as they were published: 1 page")
        try await app.see("Play and practise", within: 20)
        #expect(app.one("compared with the page first") != nil || app.all.contains { $0.label!.contains("compared with the page first") })
        try await app.tap("Play and practise")
        try await app.wait(20, "the bar that is not certain") { app.state?.hasPrefix("Bar 5: ") == true && app.one("Picture") != nil }
        try await app.tap("Confirm")
        try await app.wait(5, "the piece") { end.isLeft }
        #expect(end.work?.sheet.bars.count == 10)
        try await app.close()
    }

    /// A volume of 200 heavy pages: the page answers while they are drawn and after it is closed, and the pages of a piece are chosen by their numbers.
    @Test func aVolumeOfManyPages() async throws {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let heavy = UIGraphicsImageRenderer(size: CGSize(width: 2480, height: 3508), format: format).image { page in for row in 0..<175 { for column in 0..<124 { UIColor(white: Double((row * 37 + column * 91) % 100) / 100, alpha: 1).setFill(); page.fill(CGRect(x: 20 * column, y: 20 * row, width: 20, height: 20)) } } }
        let data = try #require(heavy.jpegData(compressionQuality: 0.9)), picture = try #require(UIImage(data: data))
        let pdf = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595, height: 842)).pdfData { file in for _ in 0..<200 { file.beginPage(); picture.draw(in: file.pdfContextBounds) } }
        let taken = try Originals.shared.take(pages: pdf, "Volume.pdf", from: "Files", for: ScorePiece(title: "Volume", composer: ""))
        let beat = Beat(), app = try await Visit(on: NavigationStack { ScorePages(taken: taken, player: Drawn.player, close: {}, done: { _ in }) })
        try await app.see("Page 1")
        let field = try await app.field("Pages")
        field.selectAll(nil)
        try await app.type("197-199\n")
        try await app.tap("Look at them")
        try await app.see("The pages as they were published: 3 pages")
        try await app.close()
        try await Task.sleep(for: .seconds(1))
        #expect(beat.longest < 1, "the page stood still for \(beat.longest) s")
    }
}

/// How long the main thread did not answer at the most.
@MainActor private final class Beat {
    private(set) var longest = 0.0
    private var task: Task<Void, Never>?
    init() {
        task = Task { [weak self] in
            var last = ProcessInfo.processInfo.systemUptime
            while !Task.isCancelled, self != nil {
                try? await Task.sleep(for: .milliseconds(20))
                let now = ProcessInfo.processInfo.systemUptime
                self?.longest = max(self?.longest ?? 0, now - last)
                last = now
            }
        }
    }
    deinit { task?.cancel() }
}

extension Visit {
    func middle(of identifier: String, _ place: SourceLocation = #_sourceLocation) throws -> CGPoint {
        let own = try #require(all.first { $0.identifier == identifier }, "\(identifier) is not there", sourceLocation: place).frame
        return CGPoint(x: own.midX, y: own.midY)
    }
    /// Taps a field with this name, until it listens.
    func field(_ name: String, _ place: SourceLocation = #_sourceLocation) async throws -> UITextField {
        try await wait(5, "the field \(name)", place) { drawn.views(UITextField.self).contains { $0.placeholder == name || $0.accessibilityLabel == name } }
        let field = try #require(drawn.views(UITextField.self).last { $0.placeholder == name || $0.accessibilityLabel == name }, sourceLocation: place), frame = field.convert(field.bounds, to: drawn.window)
        try await hand.fingerTap(at: CGPoint(x: frame.midX, y: frame.midY))
        try await wait(5, "\(name) does not listen", place) { field.isFirstResponder }
        return field
    }
}
