// Checks the way to a score: the words of a search, the addresses, the answers of the Internet Archive, and pages on paper.
//   check-scores FOLDER     FOLDER: empty; pages that were tried are left there.
// Built with ScorePlaces, PagesOnPaper, Repertoire, Kept, Day and Books, and the papers of PrintedScore.
import AppKit
import PDFKit
import os

let log = Logger(subsystem: "check", category: "check")
var failed = 0
setvbuf(stdout, nil, _IOLBF, 0)
func check(_ right: Bool, _ what: String) {
    if !right { failed += 1 }
    print(right ? "ok  " : "BAD ", what)
}

func words() {
    for (title, composer, first, plain) in [("Rêverie pour piano", "Reynaldo Hahn", "Hahn Rêverie", "Rêverie"), ("Au matin, Op.83", "Benjamin Godard", "Godard Au matin Op.83", "Au matin"),
                                            ("Nocturne in C minor, Op. 48 No. 1", "Frédéric Chopin", "Chopin Nocturne in C minor Op. 48 No. 1", "Nocturne"), ("Sonata No. 14 in C-sharp minor, Op. 27 No. 2", "Ludwig van Beethoven", "Beethoven Sonata No. 14 in C-sharp minor Op. 27 No. 2", "Sonata"),
                                            ("Prelude and Fugue in C major, BWV 846", "Johann Sebastian Bach", "Bach Prelude and Fugue in C major BWV 846", "Prelude and Fugue"), ("An der schönen blauen Donau, Op.314", "Johann Strauss II", "Strauss An der schönen blauen Donau Op.314", "An der schönen blauen Donau"),
                                            ("Op. 28 No. 4", "Frédéric Chopin", "Chopin Op. 28 No. 4", "Op. 28 No. 4"), ("Autumn Leaves", "", "Autumn Leaves", "Autumn Leaves"), ("Für Elise, WoO 59", "Ludwig van Beethoven", "Beethoven Für Elise WoO 59", "Für Elise")] {
        let own = ScoreWords(title: title, composer: composer)
        check(own.ways.first == first && own.plain == plain, "\(composer): \(title) -> \(own.ways), plain “\(own.plain)”")
        // Fewer and fewer words, and an end.
        var tried = [own.ways[0]]
        while let next = own.next(after: tried.last!), tried.count < 9 { tried.append(next) }
        check(tried.count <= 3 && Set(tried).count == tried.count && tried.last == plain, "  after nothing was found: \(tried)")
    }
    check(ScoreWords(title: "Nocturnes, Op.48", composer: "").opus == "48" && ScoreWords(title: "Nocturne, op. 27, no. 2", composer: "").opus == "27" && ScoreWords(title: "Opal", composer: "").opus == nil, "the number of a work")
    for place in ScorePlace.allCases { check(place.search("Hahn Rêverie & Co")?.absoluteString.contains("%26") ?? false, "\(place.rawValue): \(place.search("Hahn Rêverie & Co")?.absoluteString ?? "none")") }
    check(ScorePlace.web.search("imslp.org/wiki/Main_Page")?.absoluteString == "https://imslp.org/wiki/Main_Page" && ScorePlace.web.search("https://a.de/b.pdf")?.absoluteString == "https://a.de/b.pdf", "an address as it is written")
}

func archive() async throws {
    let answer = #"{"response":{"numFound":5,"docs":[{"identifier":"b1","title":"Nocturne, op. 27, no. 2","creator":"Chopin, Frédéric, 1810-1849","year":1887,"imagecount":"9"},{"identifier":"imslp-op48-chopin","title":"Nocturnes, Op.48","creator":["Chopin, Frédéric","X"],"year":"1842"},{"identifier":"n","title":["Nocturne"]},{"identifier":"album","title":"Album : Polonaisen, Walzer, Nocturnes, Mazurkas, Balladen und Scherzi"}]}}"#
    let files = #"{"result":[{"name":"PMLP02305-mendelssohn_op16no2.pdf","size":"558587"},{"name":"PMLP02305-mendelssohn_op16no2_text.pdf"},{"name":"a.djvu"}]}"#
    nonisolated(unsafe) var asked: [URL] = []
    let own = InternetArchive(load: { url in asked.append(url); return Data((url.path.contains("metadata") ? files : answer).utf8) })
    let found = try await own.scores(ScoreWords(title: "Nocturne in C minor, Op. 48 No. 1", composer: "Frédéric Chopin"))
    check(found.map(\.id) == ["imslp-op48-chopin", "n", "album", "b1"], "the right number first, another one last: \(found.map(\.id))")
    check(asked.count == 1 && asked[0].query(percentEncoded: false)!.contains("title:((nocturne OR nocturnes)) AND (creator:(chopin) OR title:(chopin)) AND mediatype:texts"), asked[0].query(percentEncoded: false)!)
    let pdf = try await own.files(of: found[0]), composers: Set<String> = ["mendelssohn", "chopin", "liszt"]
    check(pdf.map(\.name) == ["PMLP02305-mendelssohn_op16no2.pdf"] && pdf[0].size == 558587, "its files: \(pdf.map(\.name))")
    let words = ScoreWords(title: "Nocturnes, Op.27", composer: "Frédéric Chopin")
    check(InternetArchive.other(pdf[0], words, composers), "a file of another composer")
    for name in ["Chopin-Liszt_edition.pdf", "CSM_00711.pdf", "PMLP123-nocturnes.pdf"] { check(!InternetArchive.other(.init(name: name, size: nil), words, composers), "no other composer: \(name)") }
    let none = InternetArchive(load: { url in asked.append(url); return Data(#"{"response":{"docs":[]}}"#.utf8) })
    asked = []
    let nothing = try await none.scores(ScoreWords(title: "Rêverie pour piano", composer: "Reynaldo Hahn"))
    check(nothing.isEmpty && asked.count == 1, "nothing found for one word is asked once")
}

/// A page with black strokes in these places, on such a paper, with so much black around it.
func page(_ size: CGSize, ink: [CGRect], paper: CGColor = .white, dark: CGFloat = 0, turn: Int = 0) -> PDFDocument {
    let out = NSMutableData()
    var box = CGRect(origin: .zero, size: size)
    let context = CGContext(consumer: CGDataConsumer(data: out)!, mediaBox: &box, nil)!
    context.beginPDFPage(nil)
    context.setFillColor(.black); context.fill(box)
    context.setFillColor(paper); context.fill(box.insetBy(dx: dark, dy: dark))
    context.setFillColor(.black); ink.forEach { context.fill($0) }
    context.endPDFPage(); context.closePDF()
    let own = PDFDocument(data: out as Data)!
    own.page(at: 0)!.rotation = turn
    return own
}

func pages(_ folder: URL) throws {
    let a4 = CGSize(width: 595.28, height: 841.89), middle = CGRect(x: 100, y: 100, width: 390, height: 600)
    func printed(_ own: PDFDocument, _ name: String, _ paper: PrintedScore.Paper = .a4, cleans: Bool = false) throws -> (look: PagesOnPaper.Look, size: CGSize, count: Int) {
        let data = try PagesOnPaper.pdf(own, Array(0..<own.pageCount), paper, title: name, cleans: cleans)
        try data.write(to: folder.appending(path: name + ".pdf"))
        let back = PDFDocument(data: data)!, first = back.page(at: 0)!, size = PagesOnPaper.size(of: first)
        return (PagesOnPaper.look(at: first, size), size, back.pageCount)
    }
    func near(_ a: CGRect, _ b: CGRect, _ most: CGFloat = 5) -> Bool { abs(a.minX - b.minX) < most && abs(a.minY - b.minY) < most && abs(a.maxX - b.maxX) < most && abs(a.maxY - b.maxY) < most }
    let same = try printed(page(a4, ink: [middle]), "same size")
    check(near(same.look.ink, middle) && same.count == 1, "A4 on A4 stays where it is: \(same.look.ink.integral)")
    let edge = try printed(page(a4, ink: [CGRect(x: 4, y: 100, width: 580, height: 600)]), "ink at the edge")
    check(edge.look.ink.minX > 12 && edge.look.ink.maxX < 583, "ink at the edge comes within reach: \(edge.look.ink.integral)")
    let small = try printed(page(CGSize(width: 297.64, height: 420.95), ink: [CGRect(x: 50, y: 50, width: 195, height: 300)]), "A5")
    check(near(small.look.ink, middle), "A5 fills A4: \(small.look.ink.integral)")
    let lying = try printed(page(CGSize(width: 841.89, height: 595.28), ink: [CGRect(x: 100, y: 100, width: 600, height: 390)]), "lying")
    check(lying.size.height > lying.size.width && lying.look.ink.height > lying.look.ink.width * 1.4, "a wide page lies along the paper: \(lying.look.ink.integral)")
    for turn in [90, 180, 270] {
        let turned = try printed(page(turn == 180 ? a4 : CGSize(width: a4.height, height: a4.width), ink: [turn == 180 ? middle : CGRect(x: 100, y: 100, width: 600, height: 390)], turn: turn), "turned \(turn)")
        check(turned.look.ink.height > turned.look.ink.width * 1.4, "a page turned by \(turn): \(turned.look.ink.integral)")
    }
    let old = page(a4, ink: [middle], paper: CGColor(red: 0.75, green: 0.68, blue: 0.56, alpha: 1), dark: 60), asIs = try printed(old, "old paper"), clean = try printed(old, "old paper, clean", cleans: true)
    check(asIs.look.hasEdge && asIs.look.paper[2] < 0.7, "old paper as it is: \(asIs.look.paper)")
    check(!clean.look.isStained && clean.look.ink.width > asIs.look.ink.width * 1.15, "clean: paper \(clean.look.paper), ink \(asIs.look.ink.integral) -> \(clean.look.ink.integral)")
    let white = PagesOnPaper.look(at: page(a4, ink: [middle]).page(at: 0)!, a4)
    check(!white.isStained, "a white page is not stained")
    let empty = try printed(page(a4, ink: []), "empty")
    check(empty.look.ink.isEmpty, "an empty page")
    let several = PDFDocument()
    for number in 0..<5 { several.insert(page(a4, ink: [CGRect(x: 100, y: 100 + 100 * CGFloat(number), width: 390, height: 60)]).page(at: 0)!, at: number) }
    let booklet = try printed(several, "booklet", .booklet)
    check(booklet.count == 4 && booklet.size.width > booklet.size.height, "5 pages on 4 sides of A3")
    check(PrintedScore.Paper.booklet.sides(5) == [[nil, 0], [1, nil], [nil, 2], [3, 4]] || PrintedScore.Paper.booklet.sides(5).flatMap { $0 }.compactMap { $0 }.sorted() == [0, 1, 2, 3, 4], "\(PrintedScore.Paper.booklet.sides(5))")
    for count in 1...40 { for paper in PrintedScore.Paper.allCases { let all = paper.sides(count).flatMap { $0 }.compactMap { $0 }.sorted(); if all != Array(0..<count) { check(false, "\(count) pages, \(paper.rawValue): \(all)") } } }
    for (text, wanted) in [("3-7, 9", [2, 3, 4, 5, 6, 8]), ("1", [0]), ("4–2", [3, 2, 1]), ("0, 12, x", [11]), ("", []), ("1-3 5", [0, 1, 2, 4])] { check(PageNumbers.pages(text, of: 12) == wanted, "“\(text)” -> \(PageNumbers.pages(text, of: 12))") }
    check(PageNumbers.name([2, 3, 4, 5, 6, 8]) == "3-7, 9" && PageNumbers.name([0]) == "1" && PageNumbers.name([]) == "", "and back")
}

words()
try await archive()
try pages(URL(fileURLWithPath: CommandLine.arguments[1]))
print(failed == 0 ? "all right" : "\(failed) wrong")
exit(failed == 0 ? 0 : 1)
