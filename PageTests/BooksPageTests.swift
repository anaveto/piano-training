import PDFKit
import SwiftUI
import Testing
@testable import PianoTraining

/// The page of the user's books, and the page of a book: printed ones from a table made here, and one that is a file.
@MainActor @Suite(.serialized, .enabled(if: PieceList.isThere)) struct BooksPageTests {
    private let list = PieceList(Made.packed(["composers": [["name": "Chopin", "given": "Frédéric"], ["name": "Beethoven", "given": "Ludwig van"]], "works": [
        ["id": "chopin-op9-1", "c": 0, "t": "Nocturne in B-flat minor", "n": "Op. 9 No. 1", "of": "Nocturnes", "play": 4, "read": 4, "era": 2], ["id": "chopin-op9-2", "c": 0, "t": "Nocturne in E-flat major", "n": "Op. 9 No. 2", "of": "Nocturnes", "play": 4, "read": 4, "era": 2],
        ["id": "beethoven-woo59", "c": 1, "t": "Für Elise", "n": "WoO 59", "play": 4, "read": 4, "era": 1], ["id": "beethoven-op33-1", "c": 1, "t": "Bagatelle in E-flat major", "n": "Op. 33 No. 1", "play": 4, "read": 4, "era": 1]
    ], "titles": []]))
    private func table(_ books: [[String: Any]], given: [String] = []) -> BookTable { BookTable(Made.packed(["publishers": ["Henle", "Kawai"], "books": books, "given": given])) }
    private let nocturnes: [String: Any] = ["n": ["9790201801858"], "p": 0, "e": "HN 185", "c": "Frédéric Chopin", "t": "Nocturnes", "l": ["Nocturne op. 9 no. 1", "Nocturne op. 9 no. 2", "A tune that no list has"]]
    private func has(_ app: Visit, _ part: String) -> Bool { app.all.contains { $0.label!.contains(part) } }
    private func open() async throws -> Visit {
        let app = try await Visit()
        try await app.tap("Repertoire")
        try await app.see("Next pieces", within: 10)
        try await app.scroll(to: "My books")
        try await app.tap("My books")
        try await app.see("Add a book as a PDF")
        return app
    }

    /// A book by its title with one tap, another one by its number, and one that no catalogue has; what a book has goes on the list, a piece goes into it, and what comes next is only from the books.
    @Test func printedBooks() async throws {
        Made.begin(list, table([nocturnes, ["n": ["9780739036877"], "p": 1, "c": "Beethoven", "t": "Little pieces", "l": ["Something else"]]]))
        let app = try await open()
        try await app.search("chopin nocturnes")
        try await app.tap("Nocturnes", begins: true)
        try await app.see("1 book")
        try await app.search("9780739036877\n")
        try await app.see("2 books")
        try await app.search("9790999999997\n")
        try await app.see("3 books")
        try await app.wait(10, "nobody has it") { has(app, "Not known: type its title") || has(app, "Not found in any catalogue") }
        try await app.tap("Nocturnes", begins: true)
        try await app.see("Also in the book, not in the list of pieces")
        #expect(has(app, "Nocturne in B-flat minor") && has(app, "Nocturne in E-flat major") && has(app, "A tune that no list has"))
        try await app.tap("Add")
        try await app.see("Want to play")
        #expect(Repertoire.shared.all.map(\.title) == ["A tune that no list has"] && Repertoire.shared.all.first?.book == "Nocturnes")
        try await app.search("elise")
        try await app.tap("Für Elise", begins: true)
        try await app.wait(5, "in the book") { has(app, "In the book") }
        #expect(Books.shared["9790201801858"]?.byHand == ["beethoven-woo59"])
        try await app.close()

        let again = try await Visit()
        try await again.tap("Repertoire")
        try await again.see("Next pieces", within: 10)
        try await again.wait(5, "what comes next") { has(again, "Bagatelle in E-flat major") }
        try await again.turn("Only from my books")
        again.drawn.views(UIScrollView.self).first?.setContentOffset(.zero, animated: false)
        try await again.wait(5, "only from the books") { !has(again, "Bagatelle in E-flat major") && has(again, "Für Elise") }
        #expect(again.all.contains { $0.label!.contains("Für Elise") && $0.label!.contains("Nocturnes") }, "the name of the book")
        try await again.close()
    }

    /// Two books that are not certain: another one takes the place of the first, the second is the book. One that is taken away is there again by its number.
    @Test func notCertain() async throws {
        func row(_ number: String, _ title: String) -> [String: Any] { ["n": [number], "p": 1, "c": "Beethoven", "t": title, "l": ["Für Elise"], "g": "taken from the order of the numbers"] }
        let given = table([row("817387", "Inventions"), row("817388", "Sonatinas")], given: ["817387", "817388"])
        Made.begin(list, given)
        Books.shared.renew(given)
        let app = try await open()
        try await app.see("2 books")
        #expect(has(app, "Not certain: taken from the order of the numbers"))
        try await app.tap("Sonatinas", begins: true)
        try await app.tap("This is the book")
        try await app.gone("This is the book")
        try await app.back()
        try await app.tap("Inventions", begins: true)
        try await app.tap("Another book", begins: true)
        try await app.tap("Sonatinas", begins: true)
        try await app.wait(5, "the other one") { Books.shared["817387"]?.title == "Sonatinas" && !has(app, "Not certain") }
        try await app.scroll(to: "Remove this book")
        try await app.tap("Remove this book")
        try await app.see("1 book")
        try await app.search("817387\n")
        try await app.see("2 books")
        try await app.close()
    }

    /// A PDF in the app's folder becomes a book with the pieces that it names; they are searched, opened, added to, and all of it goes after a question.
    @Test func aBookThatIsAFile() async throws {
        Made.begin(list, table([nocturnes]))
        let document = try #require(PDFDocument(data: ScoresTests.pages(9))), root = PDFOutline(), file = URL.documentsDirectory.appending(path: "Songs for the evening.pdf")
        for (number, name) in ["Evening song", "Silent river", "The long road"].enumerated() {
            let one = PDFOutline()
            (one.label, one.destination) = (name, PDFDestination(page: try #require(document.page(at: 3 * number)), at: CGPoint(x: 0, y: 842)))
            root.insertChild(one, at: number)
        }
        document.outlineRoot = root
        #expect(document.write(to: file))
        let app = try await open()
        try await app.wait(20, "its pieces and pages") { has(app, "3 pieces · 9 pages") }
        #expect(!FileManager.default.fileExists(atPath: file.path), "the app has moved it")
        let pages = try #require(Books.shared.all.first.flatMap(Books.shared.pages)), kept = try #require(Originals.shared.url(of: pages))
        try await app.tap("Songs for the evening", begins: true)
        try await app.see("3 pieces")
        try await app.search("silent")
        try await app.see("1 piece")
        try await app.tap("Silent river", begins: true)
        try await app.see("Print", within: 10)
        #expect(app.drawn.views(UITextField.self).contains { $0.text == "4-6" }, "the pages of the piece")
        try await app.tap("Done")
        try await app.see("1 piece")
        try await app.tap("Clear text")
        try await app.see("Open the book, 9 pages")
        for (field, text) in [("Title", "Words before the music"), ("Page", "3")] {
            try await app.scroll(to: "Remove this book")
            let own = try #require(app.drawn.views(UITextField.self).first { $0.placeholder == field }), frame = own.convert(own.bounds, to: app.drawn.window)
            try await app.touch(CGPoint(x: frame.midX, y: frame.midY))
            try await app.type(text)
        }
        try await app.tap("Add")
        #expect(Books.shared.all.first?.parts?.contains { $0.title == "Words before the music" && $0.page == 2 } == true)
        app.drawn.views(UIScrollView.self).first?.setContentOffset(.zero, animated: false)
        try await app.see("4 pieces")
        try await app.back()
        let row = try #require(app.one("Songs for the evening", begins: true)?.frame)
        try await app.draw([CGPoint(x: 640, y: row.midY), CGPoint(x: 460, y: row.midY)])
        try await app.tap("Delete")
        try await app.wait(5, "the question") { has(app, "Its file goes with it") }
        #expect(Books.shared.all.count == 1)
        try await app.tap("Delete")
        try await app.wait(5, "it goes with its file") { Books.shared.all.isEmpty && !FileManager.default.fileExists(atPath: kept.path) }
        try await app.close()
    }
}
