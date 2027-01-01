import CoreImage
import Foundation
import Testing

/// Pictures of pages are read one after the other into one piece. The reader itself runs on an iPad alone: here it finds what each test says.
@MainActor struct PhotoReaderTests {
    init() { begin(); Scores.none(); (Log.on, Log.lines) = (false, []) }

    /// What was asked, from whatever thread.
    private final class Told: @unchecked Sendable {
        private let lock = NSLock()
        private var own: [String] = []
        var all: [String] { lock.withLock { own } }
        func say(_ text: String) { lock.withLock { own.append(text) } }
    }
    private let told = Told()

    /// On each page so many bars, or nothing. The first note of a page stands 10 points below its upper edge.
    private func finds(_ bars: [Int?]) {
        PhotoReader.reader = { [told] picture, page, _, progress in
            told.say("page \(page), \(Int(picture.size.height)) high")
            guard progress(0.5) else { throw CancellationError() }
            guard let count = bars[page - 1] else { throw Sheet.Unfit("nothing on page \(page)") }
            var sheet = try Sheet(file: Scores.notes(count))
            sheet.bars[0].voices[0].events[0].spot = CGPoint(x: 5, y: 10)
            return (sheet, ScanFixes(), [.init(bar: 0, voice: 0, event: 1)], "as it was written")
        }
    }
    private func read(_ heights: [Int?], keepsEmpty: Bool = false, knows: Bool = false, blurred: ((Int) async -> Bool)? = nil, stops: (Int, Double) = (-1, 0)) async throws -> PhotoReader.Reading {
        try await PhotoReader.read(heights.count, from: "a test", keepsEmpty: keepsEmpty, knows: knows, blurred: blurred, progress: { [told] page, share in
            told.say("\(page) at \(share)")
            return page != stops.0 || share < stops.1
        }, page: { place in heights[place].map { Scores.picture(60, $0) } })
    }

    // MARK: Several pages

    /// The bars of one page after those of the other, and each note where it stands in the joined picture.
    @Test func severalPagesAreOnePiece() async throws {
        finds([2, 1, 3])
        let out = try await read([80, 90, 100])
        #expect(out.sheet.bars.count == 6 && out.pages.map { Int($0.size.height) } == [80, 90, 100] && out.empty.isEmpty)
        #expect([0, 2, 3].map { out.sheet.bars[$0].voices[0].events[0].spot?.y } == [10, 90, 180])
        #expect(out.unclear.map(\.bar) == [0, 2, 3])
        #expect(told.all == ["0 at 0.0", "page 1, 80 high", "0 at 0.5", "1 at 0.0", "page 2, 90 high", "1 at 0.5", "2 at 0.0", "page 3, 100 high", "2 at 0.5"])
    }

    /// A page of text between two of music: it is named, and the picture goes on without it, or with it where the pages are shown as they came.
    @Test(arguments: [(false, [80, 100], 90.0), (true, [80, 90, 100], 180.0)]) func aPageWithoutNotesIsNamed(_ keepsEmpty: Bool, _ heights: [Int], _ down: Double) async throws {
        finds([2, nil, 1])
        let out = try await read([80, 90, 100], keepsEmpty: keepsEmpty)
        #expect(out.empty == [2] && out.sheet.bars.count == 3 && out.pages.map { Int($0.size.height) } == heights)
        #expect(out.sheet.bars[2].voices[0].events[0].spot.map { Double($0.y) } == down)
    }

    @Test func aPageThatCannotBeDrawnIsLeftOut() async throws {
        finds([nil, 2])
        let out = try await read([nil, 90])
        #expect(out.sheet.bars.count == 2 && out.pages.count == 1 && out.empty.isEmpty)
    }

    /// Why nothing was found is what the last page says.
    @Test func withoutANoteNothingComes() async {
        finds([nil, nil])
        func why(_ heights: [Int?]) async -> String? { do { _ = try await read(heights); return nil } catch { return (error as? Sheet.Unfit)?.description } }
        #expect(await why([80, 90]) == "nothing on page 2")
        #expect(await why([nil]) == "no notes")
        PhotoReader.reader = nil
        #expect(!PhotoReader.isThere)
        #expect(await why([80]) == "no reader of pictures")
    }

    /// Before a page, and while it is read: what was read before goes too.
    @Test(arguments: [(1, 0.0), (1, 0.5)]) func aReadingIsStopped(_ page: Int, _ share: Double) async {
        finds([2, 2, 2])
        await #expect(throws: CancellationError.self) { try await read([80, 90, 100], stops: (page, share)) }
        #expect(!told.all.contains("page 3, 100 high"))
    }

    // MARK: A page that is not sharp

    /// A staff with soft lines, as a photo that moved.
    private func soft() -> UIImage {
        let own = CGContext(data: nil, width: 700, height: 300, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        own.setFillColor(gray: 1, alpha: 1)
        own.fill(CGRect(x: 0, y: 0, width: 700, height: 300))
        own.setFillColor(gray: 0, alpha: 1)
        for line in 0..<5 { own.fill(CGRect(x: 40, y: 100 + 20 * line, width: 620, height: 3)) }
        for note in 0..<4 { own.fillEllipse(in: CGRect(x: 100 + 110 * note, y: 100 + 10 * note, width: 25, height: 19)); own.fill(CGRect(x: 122 + 110 * note, y: 110 + 10 * note, width: 3, height: 62)) }
        let sharp = CIImage(cgImage: own.makeImage()!)
        return UIImage(cgImage: CIContext().createCGImage(sharp.clampedToExtent().applyingGaussianBlur(sigma: 4).cropped(to: sharp.extent), from: sharp.extent)!)
    }

    /// It is asked first: taking the photo again is quicker than correcting it.
    @Test(arguments: [true, false]) func aBlurredPageIsAskedAbout(_ goesOn: Bool) async throws {
        finds([2])
        var asked: [Int] = []
        let picture = soft()
        func read() async throws -> PhotoReader.Reading { try await PhotoReader.read(1, from: "a test", knows: false, blurred: { asked.append($0); return goesOn }, progress: { _, _ in true }, page: { _ in picture }) }
        if goesOn { #expect(try await read().sheet.bars.count == 2) } else { await #expect(throws: CancellationError.self) { try await read() } }
        #expect(asked == [1])
    }

    @Test func aSharpPageIsNotAskedAbout() async throws {
        finds([2])
        #expect(try await read([80], blurred: { _ in Issue.record("it is sharp"); return false }).sheet.bars.count == 2)
    }

    // MARK: Which piece it is

    /// It is looked for once, for all pages together.
    @Test func theWholePieceIsLookedFor() async throws {
        finds([2, 1])
        KnownPiece.knows = { [told] sheet, fixes, _, pages in
            told.say("known: \(sheet.bars.count) bars, \(pages.count) pages")
            var own = sheet
            own.title = "Found"
            return .init(sheet: own, fixes: fixes, names: [])
        }
        #expect(try await read([80, 90], knows: true).sheet.title == "Found")
        #expect(told.all.filter { $0.hasPrefix("known") } == ["known: 3 bars, 2 pages"])
        #expect(try await read([80, 90]).sheet.title.isEmpty, "a part of a page is no piece")
    }

    /// One picture alone.
    @Test func aPartOfAPageIsRead() async throws {
        finds([2])
        let out = try await PhotoReader.read(Scores.picture()) { [told] in told.say("share \($0)"); return true }
        #expect(out.sheet.bars.count == 2 && told.all.contains("share 0.5"))
    }

    // MARK: Afterwards it can be seen what happened

    /// Each reading has its number in the log, and its pictures are kept there: also of one that found nothing.
    @Test func eachReadingLeavesItsTraces() async throws {
        Log.on = true
        finds([2])
        #expect(try await read([80]).number == 1)
        finds([nil])
        await #expect(throws: Sheet.Unfit.self) { try await read([80]) }
        Log.on = false
        let all = Log.lines.map { $0.drop { $0 != " " }.dropFirst() }, second = all.filter { $0.hasPrefix("photo 2: ") }
        #expect(second.first?.contains("from a test, 1 page,") == true && second.contains { $0.contains("kept as photo2-page1.jpg") } && second.contains { $0.contains("ended") && $0.contains("nothing on page 1") } && second.last?.contains("failed") == true)
        #expect(all.contains { $0.hasPrefix("photo 1: done: 2 bars, 0 that did not add up, 0 pages without notes") })
    }

    // MARK: Pictures

    /// No larger than a page needs, and a small one as it is.
    @Test(arguments: [(60, 80, 3000.0, 60, 80), (1000, 500, 200.0, 200, 100), (500, 1000, 200.0, 100, 200)]) func aPictureIsNoLargerThanNeeded(_ width: Int, _ height: Int, _ most: Double, _ toWidth: Int, _ toHeight: Int) {
        let out = PhotoReader.upright(Scores.picture(width, height), most: most)
        #expect(Int(out.size.width) == toWidth && Int(out.size.height) == toHeight)
    }

    /// Many pages in one picture are each kept smaller: no screen shows one that is higher than 16,000 points.
    @Test(arguments: [(0, 3000.0), (1, 3000.0), (5, 3000.0), (8, 2000.0), (10, 1600.0), (40, 1600.0)]) func howHighAPageIsKept(_ count: Int, _ height: Double) { #expect(Double(PhotoReader.height(of: count)) == height) }

    /// One below the other, and each is found again.
    @Test func pagesAreJoinedAndParted() {
        let all = PhotoReader.joined([Scores.picture(60, 80), Scores.picture(40, 50), Scores.picture(60, 70)])
        #expect(all.size == CGSize(width: 60, height: 200))
        #expect(all.pageBoxes == [CGRect(x: 0, y: 0, width: 60, height: 80), CGRect(x: 0, y: 80, width: 40, height: 50), CGRect(x: 0, y: 130, width: 60, height: 70)])
        #expect(PhotoReader.pages(of: all).map(\.size) == [CGSize(width: 60, height: 80), CGSize(width: 40, height: 50), CGSize(width: 60, height: 70)])
        let one = Scores.picture()
        #expect(PhotoReader.joined([one]) === one && PhotoReader.pages(of: one).map(\.size) == [one.size])
    }
}
