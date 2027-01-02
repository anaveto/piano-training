import SwiftUI
import Testing
@testable import PianoTraining

/// The page of the user's books, and the page of a book: printed ones from a table made here, and one that is a file.
@MainActor @Suite(.serialized, .shown, .enabled(if: PieceList.isThere)) struct BooksPageTests {
    private let list = PieceList(Made.packed(["composers": [["name": "Chopin", "given": "Frédéric"], ["name": "Beethoven", "given": "Ludwig van"], ["name": "Field", "given": "John"]], "works": [
        ["id": "chopin-op9-1", "c": 0, "t": "Nocturne in B-flat minor", "n": "Op. 9 No. 1", "of": "Nocturnes", "play": 4, "read": 4, "era": 2, "bars": 24, "trains": ["dynamics": 90, "chords": 80]], ["id": "chopin-op9-2", "c": 0, "t": "Nocturne in E-flat major", "n": "Op. 9 No. 2", "of": "Nocturnes", "play": 4, "read": 4, "era": 2, "bars": 24, "trains": ["dynamics": 90, "chords": 80]],
        ["id": "beethoven-woo59", "c": 1, "t": "Für Elise", "n": "WoO 59", "play": 4, "read": 4, "era": 1, "bars": 24, "trains": ["leaps": 90, "octaves": 80]], ["id": "field-h24", "c": 2, "t": "Rondo in E-flat major", "n": "H 24", "play": 4, "read": 4, "era": 1, "bars": 24, "trains": ["voicing": 90]]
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

    /// A book by its title with one tap, another one by its number, and one that no catalogue has.
    @Test func byTitleAndByNumber() async throws {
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
        try await app.close()
    }

    /// What the list does not have of a book goes on the user's own, and another piece goes into the book.
    @Test func insideABook() async throws {
        Made.begin(list, table([nocturnes]))
        Books.shared.add(number: "9790201801858")
        let app = try await open()
        try await app.tap("Nocturnes", begins: true)
        try await app.see("Also in the book, not in the list of pieces")
        #expect(has(app, "Nocturne in B-flat minor") && has(app, "Nocturne in E-flat major") && has(app, "A tune that no list has"))
        try await app.tap("Add")
        try await app.wait(5, "it is on the list") { has(app, "Want to play") }
        #expect(Repertoire.shared.all.map(\.title) == ["A tune that no list has"] && Repertoire.shared.all.first?.book == "Nocturnes")
        try await app.search("elise")
        try await app.tap("Für Elise", begins: true)
        try await app.wait(5, "in the book") { has(app, "In the book") }
        #expect(Books.shared["9790201801858"]?.byHand == ["beethoven-woo59"])
        try await app.close()
    }

    /// What comes next, only from the books: each with the name of its book.
    @Test func onlyFromTheBooks() async throws {
        Made.begin(list, table([nocturnes]))
        Books.shared.change(try #require(Books.shared.add(number: "9790201801858")).id, try #require(list["beethoven-woo59"]))
        let app = try await Visit()
        try await app.tap("Repertoire")
        try await app.wait(10, "what comes next") { has(app, "Rondo in E-flat major") }
        try await app.turn("Only from my books")
        app.drawn.views(UIScrollView.self).first?.setContentOffset(.zero, animated: false)
        try await app.wait(5, "only from the books") { !has(app, "Rondo in E-flat major") && app.all.contains { $0.label!.contains("Für Elise") && $0.label!.contains("Nocturnes") } }
        try await app.close()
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
        try await app.see("Remove “Sonatinas”?")
        #expect(Books.shared.all.count == 2, "it is asked first")
        try await app.tap("Remove")
        try await app.see("1 book")
        try await app.search("817387\n")
        try await app.see("2 books")
        try await app.close()
    }

    /// Books that were put on the iPad from the Mac are there with their pieces before anybody opens "My books": the start of the app takes them in.
    @Test func booksAreTakenInAtTheStart() async throws {
        Made.begin(list, table([nocturnes]))
        let files = ["Songs for the evening", "Songs for the morning"].map { URL.documentsDirectory.appending(path: $0 + ".pdf") }
        for file in files { try Made.engraved([[7, 5, 3, 1], [1, 3, 5, 7], [2, 4, 3, 5]], marks: [("Little song", 1), ("Silent river", 2), ("The long road", 3)]).write(to: file) }
        let app = try await Visit()
        try await app.wait(20, "both books with their pieces") { Books.shared.all.count == 2 && Books.shared.all.allSatisfy { $0.parts?.count == 3 } }
        #expect(!files.contains { FileManager.default.fileExists(atPath: $0.path) }, "the app has moved them")
        try await app.tap("Repertoire")
        try await app.scroll(to: "My books")
        try await app.tap("My books")
        for title in ["evening", "morning"] { try await app.see("Songs for the " + title, begins: true) }
        #expect(Books.shared.all.count == 2, "each of them once")
        try await app.close()
    }

    /// The app was ended after a book had come in and before its pieces were found: the next start finds them.
    @Test func aBookBrokenOffHalfwayIsFinishedAtTheStart() async throws {
        Made.begin(list, table([nocturnes]))
        let file = URL.temporaryDirectory.appending(path: "Songs for the evening.pdf")
        try Made.engraved([[7, 5, 3, 1], [1, 3, 5, 7], [2, 4, 3, 5]], marks: [("Evening song", 1), ("Silent river", 2), ("The long road", 3)]).write(to: file)
        let pages = try await Originals.shared.take(book: file, moves: true)
        Books.shared.put(Book(id: "own-evening", title: pages.title, file: pages.id))
        UserDefaults.standard.set(true, forKey: Books.halfway)
        let app = try await Visit()
        try await app.wait(20, "its pieces") { Books.shared["own-evening"]?.parts?.map(\.title) == ["Evening song", "Silent river", "The long road"] }
        try await app.close()
    }

    /// A PDF in the app's folder becomes a book with the pieces that it names; they are searched, opened, added to, and all of it goes after a question.
    @Test func aBookThatIsAFile() async throws {
        Made.begin(list, table([nocturnes]))
        let file = URL.documentsDirectory.appending(path: "Songs for the evening.pdf")
        try Made.engraved([[7, 5, 3, 1], [1, 3, 5, 7], [2, 4, 3, 5], [6, 4, 5, 3], [0, 1, 2, 3], [3, 2, 1, 0]], marks: [("Evening song", 1), ("Silent river", 3), ("The long road", 5)]).write(to: file)
        let app = try await open()
        try await app.wait(20, "its pieces and pages") { has(app, "3 pieces · 6 pages") }
        #expect(!FileManager.default.fileExists(atPath: file.path), "the app has moved it")
        let pages = try #require(Books.shared.all.first.flatMap(Books.shared.pages)), kept = try #require(Originals.shared.url(of: pages))
        try await app.tap("Songs for the evening", begins: true)
        try await app.see("3 pieces")
        try await app.search("silent")
        try await app.see("1 piece")
        try await app.tap("Silent river", begins: true)
        try await app.see("Print", within: 10)
        #expect(app.drawn.views(UITextField.self).contains { $0.text == "3-4" }, "the pages of the piece")
        // Each of its two pages holds one with its notes: the second one becomes a piece.
        try await app.wait(10, "the notes in the file") { app.one("Play and practise") != nil }
        try await app.tap("Play and practise")
        #expect(app.one("Page 3: ", begins: true) != nil)
        try await app.tap("Page 4: ", begins: true)
        try await app.see("Line 1, ", begins: true, within: 20)
        let read = try #require(Pieces.shared.all.first)
        #expect(read.title == "Silent river, page 4" && read.sheet.bars.map { $0.voices.map { $0.events.flatMap(\.pitches).map(\.key) } } == Array(repeating: [[67, 71, 69, 72], [45, 48, 47, 50]], count: 2), "\(read.sheet.bars.map { $0.voices.map { $0.events.flatMap(\.pitches).map(\.key) } })")
        try await app.back()
        try await app.see("1 piece")
        // Both as one: the second is a movement, which waits for the pedal.
        try await app.tap("Silent river", begins: true)
        try await app.wait(20, "the notes in the file") { app.one("Play and practise") != nil }
        try await app.tap("Play and practise")
        try await app.tap("All 2 as one piece", begins: true)
        try await app.see("Line 1, ", begins: true, within: 20)
        let whole = try #require(Pieces.shared.all.first { $0.title == "Silent river" })
        #expect(whole.sheet.movements == [0..<2, 2..<4] && whole.sheet.bars[2].voices == read.sheet.bars[0].voices && whole.sheet.clef(1, at: 2).low == Sheet.Clef.bass.low, "\(whole.sheet.movements)")
        try await app.back()
        try await app.see("1 piece")
        try await app.tap("Clear text")
        try await app.see("Open the book, 6 pages")
        try await app.write("Words before the music", in: "Title")
        try await app.write("3", in: "Page")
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
