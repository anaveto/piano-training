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
