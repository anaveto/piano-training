import CoreImage.CIFilterBuiltins
import PDFKit
import SwiftUI
import Testing
@testable import PianoTraining

/// From a photo or from pages to the editor: what the app says, asks and keeps on the way. Whole pages go through the reader in testWayPhoto, testWayPDF and testWayShare (UITests/Ways.swift).
@MainActor @Suite(.serialized, .enabled(if: PhotoReader.isThere, "this copy of the app has no reader")) struct PhotoTests {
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
    /// Four staves with heads, 14 points from line to line: they are still seen where the page is not sharp.
    private static let staves: UIImage = {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 600, height: 800), format: format).image { page in
            UIColor.white.setFill(); page.fill(CGRect(x: 0, y: 0, width: 600, height: 800)); UIColor.black.setFill()
            for staff in 0..<4 {
                let top = 80 + 150 * Double(staff)
                for line in 0..<5 { page.fill(CGRect(x: 60, y: top + 14 * Double(line), width: 480, height: 3)) }
                for note in 0..<9 { page.cgContext.fillEllipse(in: CGRect(x: 130 + 42 * Double(note), y: top + 7 * Double(note % 7), width: 17.5, height: 14)) }
            }
        }
    }()
    /// Twelve bars in the signs of a font for notes, four to a line, as a program for notes leaves them in its file. The sixth has three of its four quarters.
    private static func engraved() -> Data {
        UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595, height: 842)).pdfData { file in
            file.beginPage()
            let page = file.cgContext, font = CTFontCreateCopyWithAttributes(PrintFonts.music, 24, nil, nil)
            func sign(_ code: UInt32, _ x: Double, _ y: Double) {
                (page.textMatrix, page.textPosition) = (CGAffineTransform(scaleX: 1, y: -1), CGPoint(x: x, y: y))
                CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: String(UnicodeScalar(code)!), attributes: [.init(kCTFontAttributeName as String): font])), page)
            }
            func stroke(_ x: Double, _ y: Double, _ right: Double, _ bottom: Double, _ width: Double) { page.setLineWidth(width); page.strokeLineSegments(between: [CGPoint(x: x, y: y), CGPoint(x: right, y: bottom)]) }
            for system in 0..<3 {
                let tops = [100.0 + 200 * Double(system), 170 + 200 * Double(system)]
                for (staff, top) in tops.enumerated() {
                    for line in 0..<5 { stroke(40, top + 6 * Double(line), 555, top + 6 * Double(line), 0.8) }
                    sign(staff == 0 ? 0xE050 : 0xE062, 44, top + (staff == 0 ? 18 : 6))
                    if system == 0 { for row in [6.0, 18] { sign(0xE084, 68, top + row) } }
                }
                for bar in 0..<4 {
                    let left = 91 + 116 * Double(bar), isEnd = system == 2 && bar == 3
                    if bar == 0 { stroke(40, tops[0], 40, tops[1] + 24, 1) }
                    stroke(left + 116, tops[0], left + 116, tops[1] + 24, isEnd ? 3 : 1)
                    sign(0xE0A2, left + 10, tops[1] + 12)
                    for note in 0..<(system == 1 && bar == 1 ? 3 : 4) {
                        let x = left + 10 + 26 * Double(note), y = tops[0] + 15 - 3 * Double(note)
                        sign(0xE0A4, x, y)
                        stroke(x + 6.7, y, x + 6.7, y - 21, 0.7)
                    }
                }
            }
        }
    }
    private static func blurred(_ picture: UIImage, _ radius: Float) throws -> UIImage {
        let image = CIImage(cgImage: try #require(picture.cgImage)), filter = CIFilter.gaussianBlur()
        (filter.inputImage, filter.radius) = (image.clampedToExtent(), radius)
        let soft = try #require(filter.outputImage)
        return UIImage(cgImage: try #require(CIContext().createCGImage(soft, from: image.extent)))
    }

    private func editor(_ picture: UIImage, _ sheet: Sheet = Sheet(), names: [KnownPiece.Name] = []) async throws -> Visit {
        let end = end
        return try await Visit(on: SheetEditor(player: Drawn.player, draft: Draft(Work(id: "photo", sheet: sheet, source: .picture), picture: picture, names: names, photo: names.isEmpty ? nil : 7, isNew: true)) { work, _ in (end.isLeft, end.work) = (true, work) })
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
        let name = try #require(lines.first { $0.contains("kept as ") }?.components(separatedBy: "kept as ").last?.components(separatedBy: ", ").first), all = FileManager.default.enumerator(at: .libraryDirectory.appending(path: "Logs/kept"), includingPropertiesForKeys: nil)?.compactMap { ($0 as? URL)?.lastPathComponent }
        #expect(name.hasSuffix("page1.jpg") && all?.contains((name as NSString).lastPathComponent) == true, "\(name)")
        try await app.close()
    }

    /// Pages of a file: the same is said there, and the pages stay.
    @Test func pagesWithoutNotes() async throws {
        let pdf = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 420, height: 595)).pdfData { file in file.beginPage(); Self.blank.draw(in: CGRect(x: 0, y: 0, width: 420, height: 560)) }
        let taken = try Originals.shared.take(pages: pdf, "List.pdf", from: "Files", for: ScorePiece(title: "List", composer: ""))
        let app = try await Visit(on: NavigationStack { ScorePages(taken: taken, player: Drawn.player, close: {}, done: { _ in }) })
        try await app.see("Reading the notes, page 1 of 1")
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

    /// What the app says of a page before it is read. A page of words has no staves that could be blurred.
    @Test func whichPageIsBlurred() throws {
        let looks = try [Self.staves, Self.blurred(Self.staves, 3), Self.blurred(Self.blank, 3)].map { ScanTurn.needed($0.cgImage!).look }
        #expect(looks.map(\.staves) == [4, 4, 0] && looks.map(\.isBlurred) == [false, true, false], "\(looks)")
    }

    /// It is asked about before the reading: taken again, nothing is kept.
    @Test func aBlurredPageIsTakenAgain() async throws {
        let told = Told(), app = try await editor(try Self.blurred(Self.staves, 3))
        try await app.see("Page 1 is blurred", within: 20)
        #expect(app.drawn.faults.isEmpty)
        try await app.tap("Take it again")
        try await app.wait(5, "it is left") { end.isLeft }
        #expect(end.work == nil && told.lines.contains { $0.contains("page 1: asks, as it is blurred") })
        try await app.close()
    }

    /// Read as it is, the reading goes on, and the log says so.
    @Test func aBlurredPageIsReadAsItIs() async throws {
        let told = Told(), app = try await editor(try Self.blurred(Self.staves, 3))
        try await app.see("Page 1 is blurred", within: 20)
        try await app.tap("Read it as it is")
        try await app.see("Reading the notes")
        #expect(app.one("Page 1 is blurred") == nil && !end.isLeft)
        #expect(told.lines.contains { $0.contains("page 1: is read as it is") })
        try await app.close()
    }

    // MARK: Its name

    /// The name that was found stands over the picture; the others that it may have, and one of the user's own, are one tap away. The piece keeps its picture and the number of its photo, by which the log has it.
    @Test func theNameThatWasFound() async throws {
        var page = EditorTests.page
        (page.title, page.composer) = ("Evening song", "A. Nobody")
        let (sheet, picture) = page.read(), names = [KnownPiece.Name(title: "Evening song", composer: "A. Nobody"), .init(title: "Morning song", composer: "B. Nobody")]
        let told = Told(), app = try await editor(picture, sheet, names: names)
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
        #expect(Pieces.shared["photo"]?.title == "Night song" && Pieces.shared["photo"]?.photo == 7 && UIImage(contentsOfFile: Pieces.shared.picture("photo").path) != nil)
        #expect(told.lines.contains { $0.contains("photo 7: became the piece photo, 10 bars") })
        try await app.close()
    }

    // MARK: Pages of a file

    /// Notes that the file holds need no reader, where at most one bar of ten is not certain. Such a bar is said, and the editor opens at the first such bar, with the page beside it.
    @Test func pagesThatHoldTheirNotes() async throws {
        let taken = try Originals.shared.take(pages: Self.engraved(), "Own.pdf", from: "Files", for: ScorePiece(title: "Own", composer: ""))
        // Pages that came in earlier wait for a tap.
        let earlier = { var one = taken; one.added = Date.now - 120; return one }()
        let before = try await Visit(on: NavigationStack { ScorePages(taken: earlier, player: Drawn.player, close: {}, done: { _ in }) })
        try await before.see("The pages as they were published: 1 page")
        try await before.see("Play and practise", within: 20)
        #expect(before.all.contains { $0.label!.contains("Some bars are not certain: they are compared with the page first") })
        try await before.close()
        let end = end, app = try await Visit(on: NavigationStack { ScorePages(taken: taken, player: Drawn.player, close: {}, done: { (end.isLeft, end.work) = (true, $0) }) })
        try await app.wait(20, "the bar that is not certain") { app.state?.hasPrefix("Bar 6: ") == true && app.one("Picture") != nil }
        #expect(!end.isLeft && Pieces.shared.all.isEmpty)
        try await app.tap("Confirm")
        try await app.wait(5, "the piece") { end.isLeft }
        #expect(end.work?.sheet.bars.map { $0.voices[0].events.count { !$0.pitches.isEmpty } } == [4, 4, 4, 4, 4, 3, 4, 4, 4, 4, 4, 4])
        try await app.close()
    }

    /// A volume of 200 heavy pages: the page answers while they are drawn and after it is closed, and the pages of a piece are chosen by their numbers.
    @Test func aVolumeOfManyPages() async throws {
        // Each page is a scan of 8000 x 11,200 points, as in thick volumes.
        let (paper, line) = (Data(repeating: 250, count: 8000), Data((0..<8000).map { $0 % 170 > 30 ? 60 : 250 }))
        var points = Data(capacity: 8000 * 11_200)
        for row in 0..<11_200 { points.append(row % 200 < 70 ? line : paper) }
        let scan = try #require(CGImage(width: 8000, height: 11_200, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: 8000, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: [], provider: CGDataProvider(data: points as CFData)!, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
        let pdf = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595, height: 842)).pdfData { file in for _ in 0..<200 { file.beginPage(); file.cgContext.draw(scan, in: file.pdfContextBounds) } }
        let taken = try Originals.shared.take(pages: pdf, "Volume.pdf", from: "Files", for: ScorePiece(title: "Volume", composer: ""))
        let app = try await Visit(on: NavigationStack { ScorePages(taken: taken, player: Drawn.player, close: {}, done: { _ in }) })
        try await app.see("Page 1")
        // The next rows of small pages come, and nothing else is done meanwhile.
        #expect(app.drawn.goOn())
        let drawing = await Self.standstill(3)
        // 0.02 s, and 0.64 s where the main thread draws them.
        #expect(drawing < 0.3, "the page stood still for \(drawing) s while its small pages were drawn")
        let field = try await app.field("Pages")
        field.selectAll(nil)
        try await app.type("197-199\n")
        try await app.tap("Look at them")
        try await app.see("The pages as they were published: 3 pages")
        try await app.close()
        let closed = await Self.standstill(1.5)
        #expect(closed < 0.3, "the app stood still for \(closed) s after the page was closed")
    }

    /// How long the main thread did not answer at the most, within so many seconds.
    private static func standstill(_ seconds: Double) async -> Double {
        let start = ProcessInfo.processInfo.systemUptime
        var last = start, longest = 0.0
        while last < start + seconds {
            try? await Task.sleep(for: .milliseconds(20))
            let now = ProcessInfo.processInfo.systemUptime
            (longest, last) = (max(longest, now - last), now)
        }
        return longest
    }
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
