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

    // MARK: What is kept of a reading

    /// What the reader wrote of each page, and how high the page stands in the picture: by these a later version corrects it again.
    @Test func whatTheReaderWroteIsKept() async throws {
        finds([2, nil, 1])
        #expect(try await read([80, 90, 100], keepsEmpty: true).kept.pages == [.init(text: "as it was written", height: 80, number: 0), .init(text: nil, height: 90, number: 1), .init(text: "as it was written", height: 100, number: 2)])
        #expect(try await read([80, 90, 100]).kept.pages.map(\.number) == [0, 2])
    }

    private func again(_ texts: [String?], _ heights: [Int?]) async throws -> PhotoReader.Reading {
        try await PhotoReader.read(heights.count, from: "a test", texts: texts, keepsEmpty: true, knows: false, progress: { _, _ in true }, page: { place in heights[place].map { Scores.picture(300, $0) } })
    }
    private func steps(_ sheet: Sheet) -> [[Int]] { sheet.bars.map { $0.voices[0].events.flatMap { $0.pitches.map(\.key) } } }

    /// The reader takes some seconds a page: what it wrote is corrected without it.
    @Test func aKeptPageIsNotReadAgain() async throws {
        PhotoReader.reader = { _, _, _, _ in Issue.record("it was read again"); throw CancellationError() }
        let out = try await again([Scores.written("C E G E | D F A F"), nil, Scores.written("E E E E")], [80, 90, 100])
        #expect(steps(out.sheet) == [[60, 64, 67, 64], [62, 65, 69, 65], [64, 64, 64, 64]] && out.empty == [2] && out.pages.count == 3)
        #expect(out.sheet.bars[2].voices[0].events[0].spot == CGPoint(x: 20, y: 210))
        #expect(out.kept.pages.map(\.text) == [Scores.written("C E G E | D F A F"), nil, Scores.written("E E E E")])
    }

    /// Else its bars would be gone from the piece.
    @Test(arguments: [("a page is gone", 1), ("its notes are damaged", 0)]) func ofAKeptReadingAllPagesComeOrNone(_ why: String, _ page: Int) async {
        let texts = [page == 0 ? "no music" : Scores.written("C E G E"), Scores.written("E E E E")]
        await #expect(throws: (any Error).self) { try await again(texts, [80, page == 1 ? nil : 90]) }
    }

    // MARK: Pieces that were read before

    /// A piece that was read from a picture by the version before: its pages, what the reader wrote of each, and which notes that version made of them.
    private func piece(_ texts: [String], before: String, picture: Bool = true, number: Int = 0, change: (inout Work) -> Void = { _ in }) async throws -> Work {
        var old = try await again([Scores.written(before)], [100]).sheet.confirmed
        old.title = "From a photo"
        let own = Scores.piece("r:1", source: .picture) { $0.sheet = old; change(&$0) }
        if picture { Pieces.shared.save(picture: try #require(Scores.picture(300, 100 * texts.count).jpegData(compressionQuality: 1)), of: own.id) }
        var kept = ScanKept(pages: texts.map { .init(text: $0, height: 100) })
        (kept.bars, kept.again, kept.number) = (old.alike, old.alike, number)
        Pieces.shared.keep(kept, of: own.id)
        Pieces.shared.flush()
        return own
    }
    /// As after the start of the app.
    private func correct() async {
        let all = Task { await PhotoReader.correctAgain() }
        await go(11) { false }
        await all.value
    }

    /// The bars are read better, without the reader and without the user.
    @Test func aPieceIsCorrectedByWhatIsKept() async throws {
        let own = try await piece([Scores.written("C E G E | D F A F")], before: "C E G E | D F A B")
        await correct()
        let now = try #require(Pieces.shared[own.id])
        #expect(steps(now.sheet) == [[60, 64, 67, 64], [62, 65, 69, 65]] && now.corrected == ScanKept.now)
        #expect(await Pieces.shared.reading(own.id)?.changes?.map(\.isMade) == [true])
    }

    /// The user wants none of the app's corrections: what is read otherwise is only offered.
    @Test func withoutCorrectionsItIsOnlyOffered() async throws {
        Store.shared.settings.correctsScans = false
        let own = try await piece([Scores.written("C E G E | D F A F")], before: "C E G E | D F A B")
        await correct()
        #expect(Pieces.shared[own.id]?.sheet == own.sheet)
        #expect(await Pieces.shared.reading(own.id)?.changes?.map(\.isMade) == [false])
    }

    /// Of another picture, or of none, the kept notes say nothing.
    @Test(arguments: [0, 2]) func withoutItsPictureAPieceStays(_ pages: Int) async throws {
        let own = try await piece([Scores.written("C E G E | D F A F")], before: "C E G E | D F A B", picture: false)
        if pages > 0 { Pieces.shared.save(picture: try #require(Scores.picture(300, 100 * pages).jpegData(compressionQuality: 1)), of: own.id) }
        await correct()
        #expect(Pieces.shared[own.id]?.sheet == own.sheet && Pieces.shared[own.id]?.corrected == nil)
    }

    /// A long book has no picture: its pages are drawn again out of its file, those that were read.
    @Test func thePagesOfABookComeOutOfItsFile() async throws {
        let own = try await piece([Scores.written("C E G E | D F A F")], before: "C E G E | D F A B", picture: false)
        var kept = try #require(await Pieces.shared.reading(own.id))
        kept.pages = [.init(text: kept.pages[0].text, height: 400, number: 1)]
        Pieces.shared.keep(kept, of: own.id)
        Originals.shared.read(own, from: try Originals.shared.take(pages: Scores.pages(3), "a.pdf", from: "Files", for: ScorePiece(title: "a", composer: "")))
        await correct()
        #expect((Pieces.shared[own.id]?.sheet).map(steps) == [[60, 64, 67, 64], [62, 65, 69, 65]])
    }

    // MARK: Pieces from before a reading was kept

    private func old(_ bars: String, photo: Int? = nil) throws -> Work {
        let own = Scores.piece("r:1", source: .picture) { ($0.sheet, $0.photo) = (try! Sheet(file: Data(Scores.written(bars).utf8)).confirmed, photo) }
        Pieces.shared.save(picture: try #require(Scores.picture(300, 420).jpegData(compressionQuality: 1)), of: own.id)
        Pieces.shared.flush()
        return own
    }

    /// The log holds what the reader wrote for some weeks.
    @Test func whatTheLogStillHasIsFound() throws {
        (Log.on, Log.kept) = (true, [("photo7-page1.musicxml", Data(Scores.written("C E G E | D F A F").utf8)), ("photo17-page2.musicxml", Data(Scores.written("E E E E").utf8))])
        defer { (Log.on, Log.kept) = (false, []) }
        let kept = try [7, 8, nil].map { PhotoReader.logged(try old("C E G E | D F A B", photo: $0))?.pages }
        #expect(kept == [[.init(text: Scores.written("C E G E | D F A F"), height: 420)], nil, nil])
    }

    /// Only where the app could read it anew and knows nothing of its first reading.
    @Test(arguments: [("a photo", true), ("no reader", false), ("no picture", false), ("written by hand", false), ("its reading is kept", false), ("the log has it", false), ("it was corrected", false)])
    func itIsAskedWhetherAnOldPieceIsReadAnew(_ what: String, _ isOld: Bool) async throws {
        finds([1])
        defer { (Log.on, Log.kept) = (false, []) }
        var own = try old("C E G E | D F A B", photo: 7)
        switch what {
        case "no reader": PhotoReader.reader = nil
        case "no picture": try FileManager.default.removeItem(at: Pieces.shared.picture(own.id))
        case "written by hand": own.source = .hand
        case "its reading is kept": Pieces.shared.keep(ScanKept(pages: [.init(text: "C", height: 420)]), of: own.id)
        case "the log has it": (Log.on, Log.kept) = (true, [("photo7-page1.musicxml", Data(Scores.written("C E G E | D F A F").utf8))])
        case "it was corrected": own.corrected = 1
        default: break
        }
        #expect(await PhotoReader.isOld(own) == isOld)
    }

    /// Nobody knows which of its bars the user changed: all that is read otherwise is only offered.
    @Test(arguments: [(true, nil), (false, true)] as [(Bool, Bool?)]) func anOldPieceIsReadAnew(_ corrects: Bool, _ isPlain: Bool?) async throws {
        Store.shared.settings.correctsScans = corrects
        PhotoReader.reader = { _, _, _, progress in
            guard progress(0.5) else { throw CancellationError() }
            return (try Sheet(file: Data(Scores.written("C E G E | D F A F").utf8)), ScanFixes(), [], "as it was written")
        }
        let own = try old("C E G E | D F A B"), told = told
        try await PhotoReader.readAgain(own.id) { told.say("\($0)"); return true }
        let kept = try #require(await Pieces.shared.reading(own.id))
        #expect(Pieces.shared[own.id]?.sheet == own.sheet && kept.changes?.map(\.isMade) == [false] && kept.changes?.map(\.bar) == [1] && kept.isPlain == isPlain)
        #expect(told.all == ["0.0", "0.5"] && kept.pages == [.init(text: "as it was written", height: 420, number: 0)])
        let now = try #require(Pieces.shared[own.id])
        #expect(await !PhotoReader.isOld(now))
    }

    @Test func anOldPieceWithoutItsPictureIsNotRead() async throws {
        finds([1])
        let own = Scores.piece(Scores.twoBars, source: .picture)
        await #expect(throws: (any Error).self) { try await PhotoReader.readAgain(own.id) { _ in true } }
        #expect(told.all.isEmpty)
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
