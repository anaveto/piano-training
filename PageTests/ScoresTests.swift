import PDFKit
import SwiftUI
import Testing
import WebKit
@testable import PianoTraining

/// The scores of a piece: the ways to one, what came in, and its pages. The pages, notes and answers of the web are made here.
@MainActor @Suite(.serialized, .enabled(if: PieceList.isThere)) struct ScoresTests {
    private let piece = ScorePiece(id: "scan", title: "Rondo in C major", composer: "Beethoven, Ludwig van")
    private let list = PieceList(Made.packed(["composers": [["name": "Beethoven", "given": "Ludwig van"]], "works": [["id": "scan", "c": 0, "t": "Rondo in C major", "n": "Op. 51 No. 1", "play": 6]], "titles": []]))

    /// Pages with lines and a number on each; `old`: yellow paper and a dark edge.
    static func pages(_ count: Int, old: Bool = false) -> Data {
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        return UIGraphicsPDFRenderer(bounds: page).pdfData { context in
            for number in 1...count {
                context.beginPage()
                (old ? UIColor(white: 0.15, alpha: 1) : .white).setFill(); context.fill(page)
                (old ? UIColor(red: 0.87, green: 0.8, blue: 0.64, alpha: 1) : .white).setFill(); context.fill(page.insetBy(dx: old ? 30 : 0, dy: old ? 30 : 0))
                UIColor.black.setFill()
                for system in 0..<8 { for line in 0..<5 { context.fill(CGRect(x: 70, y: 110 + 80 * system + 6 * line, width: 455, height: 1)) } }
                "\(number)".draw(at: CGPoint(x: 290, y: 60), withAttributes: [.font: UIFont.systemFont(ofSize: 20)])
            }
        }
    }
    static let notes = Data("""
    <?xml version="1.0" encoding="UTF-8"?><score-partwise version="3.1"><part-list><score-part id="P1"><part-name>Piano</part-name></score-part></part-list><part id="P1">\((1...3).map { number in """
    <measure number="\(number)">\(number == 1 ? "<attributes><divisions>1</divisions><key><fifths>0</fifths></key><time><beats>4</beats><beat-type>4</beat-type></time><clef><sign>G</sign><line>2</line></clef></attributes>" : "")\(["C", "E", "G", "E"].map { "<note><pitch><step>\($0)</step><octave>4</octave></pitch><duration>1</duration><type>quarter</type></note>" }.joined())</measure>
    """ }.joined())</part></score-partwise>
    """.utf8)

    private func open(_ place: SourceLocation = #_sourceLocation) async throws -> Visit {
        let app = try await Visit()
        try await app.tap("Repertoire", .button, place)
        try await app.search("rondo in c", place)
        try await app.tap("Rondo in C major, Op. 51 No. 1", [], begins: true, place)
        try await app.see("Not on your list", place)
        return app
    }
    private func ways(_ app: Visit, _ place: SourceLocation = #_sourceLocation) async throws {
        for name in ["IMSLP", "MuseScore", "Internet Archive", "Other places", "Open a file", "Choose pictures of the pages"] { try await app.scroll(to: name, begins: true, place) }
    }
    private func top(_ app: Visit) { app.drawn.views(UIScrollView.self).first?.setContentOffset(.zero, animated: false) }

    /// Pages and notes stay side by side, with every way to another score; they are there again when the piece has left the list and comes back.
    @Test func sideBySide() async throws {
        Made.begin(list)
        let work = try #require(list["scan"])
        Repertoire.shared.add(work)
        _ = try Originals.shared.take(pages: Self.pages(3), "rondo.pdf", from: "Files", for: piece)
        let notes = try Originals.shared.take(notes: Self.notes, "rondo.musicxml", from: "Files", for: piece)
        var own = try #require(Repertoire.shared["scan"])
        own.work = notes.id
        Repertoire.shared.put(own)
        Repertoire.shared.remove("scan")
        Repertoire.shared.add(work)
        let app = try await Visit()
        try await app.tap("Repertoire")
        try await app.scroll(to: "Rondo in C major, Op. 51 No. 1", begins: true)
        try await app.tap("Rondo in C major, Op. 51 No. 1", [], begins: true)
        try await app.scroll(to: "Work on it")
        #expect(Repertoire.shared["scan"]?.work == notes.id)
        for name in ["Print the app's version", "Print the original pages"] { #expect(app.one(name) != nil, "\(name)") }
        try await app.scroll(to: "Notes from a file", begins: true)
        try await app.scroll(to: "Original pages", begins: true)
        try await ways(app)
        try await app.close()
    }

    /// An old scan stands as it came until the switch says otherwise; its pages 2 and 3 alone are chosen with two taps, and stay so.
    @Test func anOldScan() async throws {
        Made.begin(list)
        let taken = try Originals.shared.take(pages: Self.pages(4, old: true), "rondo.pdf", from: "Files", for: piece), app = try await open()
        try await app.scroll(to: "Original pages", begins: true)
        try await app.tap("Original pages", begins: true)
        func shown(_ name: String) -> CGRect? { app.all(identifier: name).first?.frame }
        try await app.wait(20, "the switch for old paper") { app.one("White paper, no dark edge", begins: true) != nil }
        try await app.wait(5, "as it came") { shown("Pages as they came") != nil }
        try #expect(#require(shown("Pages as they came")).maxY > 0.75 * app.drawn.size.height, "the pages fill the sheet")
        try await app.turn("White paper, no dark edge")
        try await app.wait(30, "white paper") { shown("Clean pages") != nil }
        try await app.turn("White paper, no dark edge")
        try await app.wait(10, "as it came again") { shown("Pages as they came") != nil }
        try await app.tap("Choose")
        try await app.tap("Page 2")
        try await app.tap("Page 3")
        #expect(Originals.shared.all.first { $0.id == taken.id }?.chosen == [1, 2])
        #expect(app.all.contains { $0.value == "2-3" } || app.drawn.views(UITextField.self).contains { $0.text == "2-3" })
        try await app.tap("Look at them")
        try await app.wait(5, "the two pages") { app.drawn.views(PDFView.self).first?.document?.pageCount == 2 }
        try await app.wait(5, "it can be printed") { app.one("Print", .button)?.traits.contains(.notEnabled) == false }
        try await app.tap("Done")
        try await app.see("Print the original pages")
        try await app.close()
    }

    /// The app asks the Internet Archive by itself and loads the file; the scan is there afterwards, and every way still is.
    @Test func fromTheArchive() async throws {
        Made.begin(list)
        Web.answers = [("advancedsearch", Data(#"{"response":{"docs":[{"identifier":"rondo-scan","title":"Rondo in C major","creator":"Beethoven, Ludwig van","year":"1901","imagecount":3}]}}"#.utf8)),
                       ("/metadata/", Data(#"{"result":[{"name":"rondo.pdf","size":"9000"},{"name":"rondo_text.pdf","size":"900"}]}"#.utf8)), ("/download/", Self.pages(3))]
        let app = try await open()
        try await ways(app)
        try await app.wait(5, "what the archive has") { app.all.contains { $0.label!.contains("1 scan from libraries, free") } }
        try await app.tap("Internet Archive", begins: true)
        try await app.tap("Rondo in C major", begins: true)
        try await app.see("Choose", within: 10)
        try await app.tap("Done")
        #expect(Originals.shared.all.map(\.place) == ["Internet Archive"])
        top(app)
        try await app.scroll(to: "Print the original pages")
        try await ways(app)
        try await app.close()
    }

    /// The page of a place on the web, or of an address that is written.
    private func finder(_ app: Visit, _ place: String) async throws {
        top(app)
        try await app.scroll(to: "Other places", begins: true)
        try await app.tap("Other places", begins: true)
        try await app.tap(place)
        try await app.wait(10, "the finder") { app.drawn.views(UITextField.self).contains { $0.placeholder == "Words" } }
    }
    private func address(_ app: Visit, _ url: String) async throws {
        if app.one("Empty the field") != nil { try await app.tap("Empty the field") }
        try await app.write(url + "\n", in: "Words")
    }

    /// A file behind a link on a page of the web.
    @Test func behindALink() async throws {
        Made.begin(list)
        let served = try Served(["/": ("text/html", Data(#"<html><head><meta name="viewport" content="width=device-width"></head><body><a href="/rondo.pdf" style="position:fixed;inset:0;background:#fff">A4 .pdf</a></body></html>"#.utf8)), "/rondo.pdf": ("application/pdf", Self.pages(3))])
        Web.page = try await served.address("/")
        let app = try await open()
        try await finder(app, "Mutopia")
        try await app.wait(10, "the page of the web") { app.drawn.views(WKWebView.self).first.map { $0.estimatedProgress == 1 && !$0.isLoading && $0.url == Web.page } ?? false }
        #expect(Web.asked.first?.host()?.contains("mutopia") == true)
        let page = try #require(app.drawn.views(WKWebView.self).first), frame = page.convert(page.bounds, to: app.drawn.window)
        // A second tap on a link stops what the first one loads.
        for _ in 0..<3 {
            try await app.touch(CGPoint(x: frame.midX, y: frame.midY))
            for _ in 0..<100 { if app.one("Choose") != nil { break }; try await Task.sleep(for: .milliseconds(50)) }
            if app.one("Choose") != nil { break }
        }
        try await app.see("Choose")
        try await app.tap("Done")
        #expect(Originals.shared.all.first?.kind == .pages && Originals.shared.all.first?.count == 3)
        top(app)
        try await app.scroll(to: "Print the original pages")
        try await app.close()
    }

    /// Notes from an address open as the piece; an address that nobody answers is told.
    @Test func fromAnAddress() async throws {
        Made.begin(list)
        let served = try Served(["/rondo.musicxml": ("application/vnd.recordare.musicxml+xml", Self.notes)]), app = try await open()
        try await finder(app, "The web")
        try await address(app, try await served.address("/rondo.musicxml").absoluteString)
        try await app.see("Line 1, ", begins: true, within: 20)
        #expect(Pieces.shared.all.first?.sheet.bars.count == 3 && Pieces.shared.all.first?.sheet.title == "Rondo in C major, Op. 51 No. 1")
        try await app.wait(5, "the finder closes") { app.drawn.window.rootViewController?.presentedViewController == nil }
        try await app.back()
        top(app)
        try await app.scroll(to: "Work on it")
        try await finder(app, "The web")
        // A server that is gone: a port below 1024 the browser refuses by itself.
        try await address(app, try await Served([:]).address("/score.pdf").absoluteString)
        try await app.see("Not taken", within: 10)
        try await app.close()
    }

    /// Pictures of a book belong to the piece: what is read from them keeps its name.
    @Test(.enabled(if: PhotoReader.isThere)) func readFromAPicture() async throws {
        Made.begin(list)
        let made = try PrintedScore(Made.sheet(4, title: "Another name").written(over: nil), title: "Another name", composer: "", paper: .a4, size: 7, fingers: [:], numbers: .lines)
        let page = try #require(PDFDocument(data: made.pdf())?.page(at: 0))
        _ = try Originals.shared.take(pictures: [PhotoReader.upright(page.thumbnail(of: CGSize(width: 1800, height: 2600), for: .cropBox), most: 2600)], from: "Photos", for: piece)
        let app = try await open()
        try await app.scroll(to: "Original pages", begins: true)
        #expect(app.one("Work on it") == nil, "no notes yet")
        try await app.tap("Original pages", begins: true)
        // They have just come in, and the piece has no notes: they are read without a tap.
        try await app.see("Title, key, metre", within: 60)
        try await app.tap("Done")
        try await app.wait(20, "a piece with the name") { Pieces.shared.all.first?.sheet.title == "Rondo in C major" }
        #expect(Pieces.shared.all.first?.sheet.bars.count == 4)
        try await app.see("Line 1, ", begins: true, within: 20)
        try await app.close()
    }
}

@MainActor @Observable private final class Shows { var scores = false; var practises = false }

/// What lies over the page of a piece is as high as the page, held across too: also where a field of it was written in before.
@MainActor @Suite(.serialized) struct SheetsTests {
    enum Kind: CaseIterable { case web, pages, print, scores, practise }

    @Test(arguments: Kind.allCases, [false, true]) func high(_ kind: Kind, _ wasTyping: Bool) async throws {
        Made.begin()
        Web.page = URL(string: "about:blank")
        let desk = ScoreDesk(), piece = ScorePiece(title: "Little tune", composer: "", page: "Little tune"), own = Made.piece(12), pages = try Originals.shared.take(pages: ScoresTests.pages(3), "a.pdf", from: "Files", for: piece)
        struct Under: View {
            @State var text = ""
            @Bindable var shows: Shows
            let desk: ScoreDesk, piece: ScorePiece, own: Work
            var body: some View {
                NavigationStack { List { Text("Under it") }.navigationDestination(isPresented: $shows.practises) { PieceView(player: Drawn.player, statistics: Drawn.statistics, course: Courses.shared.passages, id: own.id) }.searchable(text: $text).opensScores(desk, of: piece, player: Drawn.player) { _ in }.sheet(isPresented: $shows.scores) { ScoresSheet(piece: own, player: Drawn.player) { _ in } } }
            }
        }
        let shows = Shows(), drawn = Drawn(Under(shows: shows, desk: desk, piece: piece, own: own), Drawn.across); defer { drawn.close() }
        drawn.window.makeKey()
        try await drawn.settle()
        if wasTyping { #expect(try #require(drawn.views(UISearchTextField.self).first).becomeFirstResponder()) }
        switch kind {
        case .web: desk.finder = .imslp
        case .pages: desk.pages = pages
        case .print: desk.printed = PrintSheet(own)
        case .scores: shows.scores = true
        case .practise: shows.practises = true
        }
        func ends() -> CGFloat? {
            // Its buttons stand at the lower end.
            if kind == .practise { return drawn.controls.first { $0.name == "Listen" }.map { $0.frame.maxY / drawn.size.height } }
            let view: UIView? = switch kind {
            case .web: drawn.views(WKWebView.self).first
            case .pages: drawn.views(PDFView.self).first
            case .practise: nil
            case .print, .scores: drawn.window.rootViewController?.presentedViewController == nil ? nil : drawn.views(UIScrollView.self).max { $0.bounds.height < $1.bounds.height }
            }
            return view.map { $0.convert($0.bounds, to: drawn.window).maxY / drawn.size.height }
        }
        for _ in 0..<500 { if ends() != nil { break }; try await Task.sleep(for: .milliseconds(20)) }
        try await drawn.settle()
        #expect(try #require(ends()) > 0.8)
    }
}
