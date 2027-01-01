import PDFKit
import Testing

/// The pieces of a book that came as a PDF, with their pages. What Vision reads on the pages of a scan is given here.
@MainActor struct BookFileTests {
    init() { begin() }

    private typealias Line = BookFile.Line
    private func line(_ text: String, _ x: Double, _ y: Double, _ width: Double = 0.2) -> Line { Line(text: text, box: CGRect(x: x, y: y, width: width, height: 0.013)) }

    /// 24 empty pages, so a scan; the printed number of a page is one more than its number in the file counted from 1.
    private func scan(_ contents: [Line], heads: [Int: String] = [:]) throws -> BookFile {
        let document = PDFDocument()
        for page in 0..<24 { document.insert(PDFPage(), at: page) }
        var read = [0: [line("My songs", 0.3, 0.4)], 1: contents]
        for page in 2..<24 { read[page] = [line("\(page + 2)", 0.9, 0.03, 0.03), heads[page].map { line($0, 0.3, 0.06) }, line("E-7", 0.1, 0.12, 0.04)].compactMap(\.self) }
        return BookFile(document, read: read)
    }

    /// Two columns: titles on the left at 0.1 and 0.53, the numbers at their right ends.
    private var contents: [Line] {
        let left = [("BLUE LAMP", 4), ("COLD TEA", 6), ("DAY TRAIN", 7), ("EVEN SO", 9), ("FAR OUT", 10), ("GLANT WAVES", 12)], right = [("HOME AGAIN", 13), ("JUST A LINE", 15), ("KEEP IT", 16), ("MY OLD COAT", 21), ("ZEBRA PART II", 25)]
        var all = [line("H Cont.", 0.7, 0.1, 0.05)]
        for (row, one) in left.enumerated() { all += [line(one.0, 0.1, 0.2 + 0.02 * Double(row)), line("..\(one.1)", 0.43, 0.2 + 0.02 * Double(row), 0.04)] }
        for (row, one) in right.enumerated() { all += [line(one.0, 0.53, 0.2 + 0.02 * Double(row)), line("\(one.1)", 0.88, 0.2 + 0.02 * Double(row), 0.03)] }
        // A long title in two lines, with a speck beside it.
        return all + [line("LET US NOT TALK ABOUT", 0.53, 0.36), line("-", 0.96, 0.367, 0.01), line("THE WEATHER", 0.59, 0.376), line("18", 0.88, 0.376, 0.03)]
    }

    /// Every title has its page: in two columns, over two lines, and with a number beyond the count of pages.
    @Test func contentsOfAScan() throws {
        var file = try scan(contents)
        let parts = file.parts()
        #expect(parts.map(\.title) == ["Blue Lamp", "Cold Tea", "Day Train", "Even So", "Far Out", "Glant Waves", "Home Again", "Just A Line", "Keep It", "Let Us Not Talk About The Weather", "My Old Coat", "Zebra Part II"], "\(parts.map(\.title))")
        #expect(parts.map(\.page) == [2, 4, 5, 7, 8, 10, 11, 13, 14, 16, 19, 23], "\(parts.map(\.page))")
        #expect(parts.map(\.count) == [2, 1, 2, 1, 2, 1, 2, 1, 2, 3, 4, 1])
    }

    /// A title that was not read is taken from the page of the piece, and its number does not go to the title in the other column.
    @Test func titleFromItsPage() throws {
        var file = try scan(contents.filter { $0.text != "KEEP IT" }, heads: [14: "Keep it"])
        let parts = file.parts()
        #expect(parts.count == 12 && parts.first { $0.page == 14 }?.title.lowercased() == "keep it", "\(parts)")
        #expect(parts.first { $0.page == 5 }?.title == "Day Train")
    }

    /// Titles as the list of the app has them where it knows the book by most of them, also with a wrong letter; those of another book change nothing, nor do those of one that has only two of five.
    @Test func namesOfAKnownBook() {
        let read = ["GLANT WAVES", "DITHA", "WATER SONG", "BLUE LAMP", "NOT IN THE LIST"], book = ["Ann Example: Giant waves", "Ben Example: Litha", "Water song (Cancao)", "Blue lamp", "Something else"]
        #expect(BookFile.named(read + ["DAY TRAIN", "COLD TEA"], [["One", "Two", "Three", "Four", "Five"], book + ["Day train", "Cold tea"]]) == ["Giant waves", "Litha", "Water song (Cancao)", "Blue lamp", "Not In The List", "Day train", "Cold tea"])
        #expect(BookFile.named(read, [book]) == ["Glant Waves", "Ditha", "Water Song", "Blue Lamp", "Not In The List"])
        #expect(BookFile.named(read, []) == ["Glant Waves", "Ditha", "Water Song", "Blue Lamp", "Not In The List"])
        #expect(BookFile.named(["Sonata in C", "Rondo"], []) == ["Sonata in C", "Rondo"])
    }

    // MARK: Its title

    /// What is largest on the cover, in as many as four lines; capitals throughout are only how covers are printed. Numbers are no title, nor are three letters or a whole paragraph.
    @Test(arguments: [([("SONGS FOR", 0.05), ("THE EVENING", 0.05), ("for young players", 0.02)], "Songs For The Evening"), ([("Evening songs", 0.05), ("Ann Example", 0.03)], "Evening songs"), ([("Songs", 0.05), ("& dances", 0.042)], "Songs & dances"),
                      ([("12", 0.08), ("Evening songs", 0.05)], "Evening songs"), ([("Abc", 0.05)], nil), ([(String(repeating: "songs ", count: 20), 0.05)], nil), ([], nil)] as [([(String, Double)], String?)])
    func theLargestPrintOfTheCover(_ cover: [(String, Double)], _ title: String?) throws {
        let lines = cover.enumerated().map { place, one in Line(text: one.0, box: CGRect(x: 0.2, y: 0.2 + 0.1 * Double(place), width: 0.5, height: one.1)) }
        var file = BookFile(try #require(PDFDocument(data: Scores.pages(6))), read: [0: lines])
        #expect(file.title() == title)
    }

    /// The title in the file counts, but not where a program has written the name of a document there, or nothing that is a name: then it is what the cover has.
    @Test(arguments: [("Songs of the evening", "Songs of the evening"), ("Microsoft Word - songs.doc", nil), ("songs_final.indd", nil), ("Untitled", nil), ("12-345", nil), ("Op", nil)] as [(String, String?)])
    func theTitleInTheFile(_ own: String, _ title: String?) throws {
        let document = try #require(PDFDocument(data: Scores.pages(2)))
        document.documentAttributes = [PDFDocumentAttribute.titleAttribute: own]
        var file = BookFile(document, read: [0: [Line(text: "Evening songs", box: CGRect(x: 0.2, y: 0.2, width: 0.5, height: 0.08))]])
        #expect(file.title() == title ?? "Evening songs")
    }

    /// Much more than the title is read on the picture of a cover.
    @Test func aScanSaysNoTitle() throws {
        var file = try scan(contents)
        #expect(file.title() == nil)
    }

    // MARK: The marks in the file

    /// Six pages with these marks; `page`: counted from 0.
    private func marked(_ marks: [(name: String, page: Int?)], isAction: Bool = false) throws -> BookFile {
        let document = try #require(PDFDocument(data: Scores.pages(6))), root = PDFOutline()
        for (place, own) in marks.enumerated() { root.insertChild(mark(own.name, own.page, in: document, isAction: isAction), at: place) }
        document.outlineRoot = root
        return BookFile(document)
    }
    private func mark(_ name: String, _ page: Int?, in document: PDFDocument, isAction: Bool = false) -> PDFOutline {
        let own = PDFOutline(), place = page.flatMap(document.page(at:)).map { PDFDestination(page: $0, at: .zero) }
        own.label = name
        if isAction { own.action = place.map(PDFActionGoTo.init) } else { own.destination = place }
        return own
    }

    /// A mark without a name, or without a page, is no piece: the one before it goes on.
    @Test(arguments: [("  ", 2), ("", 2), ("A heading", nil)] as [(String, Int?)]) func aMarkWithoutNameOrPageIsNoPiece(_ name: String, _ page: Int?) throws {
        var file = try marked([("Evening song", 0), (name, page), ("Silent river", 3), ("The long road", 4)])
        #expect(file.parts() == [.init(title: "Evening song", page: 0, count: 3), .init(title: "Silent river", page: 3, count: 1), .init(title: "The long road", page: 4, count: 2)])
    }

    /// Programs write the place of a mark in one of two ways.
    @Test(arguments: [false, true]) func whereAMarkLeads(_ isAction: Bool) throws {
        var file = try marked([("Evening song", 0), ("Silent river", 2), ("The long road", 4)], isAction: isAction)
        #expect(file.parts().map(\.page) == [0, 2, 4])
    }

    /// Of a chapter with pieces under it only the pieces count.
    @Test func onlyTheInnermostMarksArePieces() throws {
        let document = try #require(PDFDocument(data: Scores.pages(6))), root = PDFOutline(), chapter = mark("Part one", 0, in: document)
        for (place, own) in [("Evening song", 1), ("Silent river", 2)].enumerated() { chapter.insertChild(mark(own.0, own.1, in: document), at: place) }
        root.insertChild(chapter, at: 0)
        root.insertChild(mark("The long road", 4, in: document), at: 1)
        document.outlineRoot = root
        var file = BookFile(document)
        #expect(file.parts().map(\.title) == ["Evening song", "Silent river", "The long road"])
    }

    // MARK: The numbers on the pages

    /// 14 pages with print, the second one the contents: six pieces of two pages each from the third page on, which has the number 1. `says`: what is printed on a page, counted from 0; `numbers`: the numbers at its top and at its foot.
    private func printed(_ says: (Int) -> String, numbers: (Int) -> [Int?]) throws -> BookFile {
        let data = NSMutableData(), context = try #require(CGDataConsumer(data: data).flatMap { CGContext(consumer: $0, mediaBox: nil, nil) })
        for page in 0..<14 {
            context.beginPDFPage(nil)
            context.textPosition = CGPoint(x: 70, y: 400)
            CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: says(page))), context)
            context.endPDFPage()
        }
        context.closePDF()
        var read = [0: [], 1: Self.pieces.enumerated().map { place, title in line("\(title) ..... \(2 * place + 1)", 0.1, 0.2 + 0.05 * Double(place), 0.5) }]
        for page in 2..<14 { read[page] = zip(numbers(page), [0.03, 0.95]).compactMap { number, y in number.map { line("\($0)", 0.9, y, 0.03) } } }
        return BookFile(try #require(PDFDocument(data: data as Data)), read: read)
    }
    private static let pieces = ["Blue lamp", "Cold tea", "Day train", "Even so", "Far out", "Giant waves"]
    private static func title(_ page: Int) -> String { page > 1 ? pieces[(page - 2) / 2] : "My songs" }

    /// At the foot of every page stands a number of something else, at the top of only five its own one: the titles tell which of the two the contents mean.
    @Test func theTitlesSayWhichNumbersCount() throws {
        var file = try printed(Self.title) { [$0 < 7 ? $0 - 1 : nil, $0 + 1] }
        #expect(file.parts() == Self.pieces.enumerated().map { .init(title: $1, page: 2 * $0 + 2, count: 2) })
    }

    /// Where no page has the title in print, the number that most pages have counts.
    @Test func elseTheNumberOfMostPagesCounts() throws {
        var file = try printed({ _ in "Words of a song" }) { [$0 - 1, $0 < 7 ? $0 + 1 : nil] }
        #expect(file.parts().map(\.page) == [2, 4, 6, 8, 10, 12])
    }

    /// Two pages with a number may be chance; three are enough.
    @Test(arguments: [(2, []), (3, [2, 4, 6, 8, 10, 12])]) func threePagesHaveToAgree(_ count: Int, _ pages: [Int]) throws {
        var file = try printed(Self.title) { [$0 < 2 + count ? $0 - 1 : nil, nil] }
        #expect(file.parts().map(\.page) == pages)
    }

    // MARK: A damaged file

    /// A damaged file has numbers that no page and no whole number holds: what stands there is left out, the rest is read, and the app stays open.
    @Test(arguments: ["99999999999999999999999", "-99999999999999999999999", "9223372036854775807"]) func numbersThatNoPageHas(_ far: String) throws {
        let commands = "\(far) Tr 0 Tr BT /F1 10 Tf 100 700 Td (A) Tj \(far) 0 Td (A) Tj ET 50 50 m \(far) 50 l S 10 10 m 90 10 l S"
        let file = """
        %PDF-1.4
        1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj
        2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj
        3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 600 800]/Contents 4 0 R/Resources<</Font<</F1 5 0 R>>>>>>endobj
        4 0 obj<</Length \(commands.utf8.count)>>stream
        \(commands)
        endstream endobj
        5 0 obj<</Type/Font/Subtype/Type1/BaseFont/Helvetica/FirstChar 65/Widths[\(far)]>>endobj
        trailer<</Root 1 0 R>>
        """
        let document = try #require(CGDataProvider(data: Data(file.utf8) as CFData).flatMap(CGPDFDocument.init)), ink = EngravedInk(try #require(document.page(at: 1)))
        #expect(ink.glyphs.count <= 1 && ink.strokes.count == 1, "\(ink.glyphs.count) signs, \(ink.strokes.count) lines")
        #expect(EngravedPiece.all(document, [0]).isEmpty)
    }
}
