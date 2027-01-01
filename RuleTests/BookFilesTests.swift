import Foundation
import Testing

/// Books of the user's own that are files: how they come in, what their page shows, what is opened, added and taken out of it, and how they go.
@MainActor struct BookFilesTests {
    init() { begin(); Scores.none() }

    private var books: Books { .shared }
    nonisolated private static let marks = [("Evening song", 1), ("Silent river", 3), ("The long road", 5)]
    /// Six pages with three pieces, as the file itself says.
    private func evening(_ name: String = "Songs_for the evening.pdf", title: String? = nil) throws -> URL { try Scores.file(Scores.pages(6, marks: Self.marks, title: title), name) }
    private func taken(title: String? = nil) async throws -> Book { try await books.add(pdf: evening(title: title)) }
    private func names(_ book: Book?) -> [String] { book?.parts?.map(\.title) ?? [] }

    // MARK: A file becomes a book

    @Test func aFileBecomesABookWithItsPieces() async throws {
        let file = try evening(), book = try await books.add(pdf: file)
        #expect(books.all == [book] && book.title == "Songs for the evening" && book.id.hasPrefix("own-"))
        #expect(book.parts == [.init(title: "Evening song", page: 0, count: 2), .init(title: "Silent river", page: 2, count: 2), .init(title: "The long road", page: 4, count: 2)])
        #expect(books.pages(of: book)?.count == 6 && books.asked.isEmpty)
        #expect(FileManager.default.fileExists(atPath: file.path), "a file of the user's stays where it is")
    }

    @Test func theSameFileAgainIsTheBookThatIsThere() async throws {
        let file = try evening(), first = try await books.add(pdf: file), again = try await books.add(pdf: file)
        #expect(again == first && books.all.count == 1 && Originals.shared.all.count == 1)
    }

    /// What the file says of itself is better than the name that somebody gave it.
    @Test func theTitleInTheFileIsTaken() async throws {
        #expect(try await taken(title: "Twelve evening songs").title == "Twelve evening songs")
    }

    /// The name of the program or of its file, a number or a date, and what is too short to be one are no title: the name of the file is better.
    @Test(arguments: [("Microsoft Word - songs", nil), ("evening.docx", nil), ("evening.indd", nil), ("Evening.SIB", nil), ("evening.mscz", nil), ("scan.jpeg", nil), ("evening.pdf", nil), ("Untitled", nil), ("unknown", nil), ("2026-12-31", nil), ("___ 12", nil), ("abc", nil), ("   ", nil),
                      ("Songs, vol. 2", "Songs, vol. 2"), ("4 evening songs", "4 evening songs"), (" Evening songs ", "Evening songs")] as [(String, String?)])
    func aMadeUpTitleInTheFileIsNone(_ own: String, _ title: String?) async throws { #expect(try await taken(title: own).title == title ?? "Songs for the evening") }

    @Test func aTitleThatWasTypedStays() async throws {
        let pages = try await Originals.shared.take(book: evening(title: "Twelve evening songs"), moves: false)
        books.put(Book(id: "own-1", title: "From my teacher", file: pages.id))
        await books.find(in: "own-1")
        #expect(books["own-1"]?.title == "From my teacher" && names(books["own-1"]) == ["Evening song", "Silent river", "The long road"])
    }

    /// No pages are in it, or it is not there.
    @Test func whatIsNoPDFBecomesNoBook() async throws {
        let file = try Scores.file(Data("no pages".utf8), "Songs.pdf")
        await #expect(throws: (any Error).self) { try await books.add(pdf: file) }
        #expect(books.all.isEmpty && Originals.shared.all.isEmpty)
    }

    /// The page of the book and the start of the app may both ask for its pieces: it is looked through once.
    @Test func aBookIsLookedThroughOnce() async throws {
        let pages = try await Originals.shared.take(book: evening(), moves: false)
        books.put(Book(id: "own-1", title: "", file: pages.id))
        books.asked.insert("own-1")
        await books.find(in: "own-1")
        #expect(books["own-1"]?.parts == nil && books.asked == ["own-1"], "the one that asked first goes on")
    }

    @Test func aBookThatGoesWhileItIsLookedThroughStaysAway() async throws {
        let pages = try await Originals.shared.take(book: evening(), moves: false)
        books.put(Book(id: "own-1", title: "", file: pages.id))
        let looks = Task { await books.find(in: "own-1") }
        #expect(await Gate.hold { books.asked == ["own-1"] })
        books.remove("own-1")
        Gate.open()
        await looks.value
        #expect(books.all.isEmpty && books.asked.isEmpty)
    }

    /// After a restore only its name is here.
    @Test func aBookWithoutItsFileHasNoPages() async throws {
        let book = Book(id: "own-1", title: "Songs", file: "gone")
        books.put(book)
        await books.find(in: book.id)
        #expect(books.pages(of: book) == nil && books.pages(of: Book(id: "9790201801858", title: "Nocturnes")) == nil)
        #expect(books.all == [book] && books.asked.isEmpty)
    }

    // MARK: Books that were put on the iPad from the Mac

    private func folder(_ files: [String: Data]) throws -> URL {
        let own = scratch.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: own, withIntermediateDirectories: true)
        for (name, data) in files { try data.write(to: own.appending(path: name)) }
        return own
    }
    private func left(in folder: URL) throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() }

    /// One that cannot be opened does not hold up the others, and what is no PDF is not the app's to move.
    @Test func allBooksInTheFolderAreTakenIn() async throws {
        let folder = try folder(["Evening.pdf": Scores.pages(6, marks: Self.marks), "Broken.pdf": Data("no pages".utf8), "Morning.PDF": Scores.pages(5, marks: Self.marks), "words.txt": Data("hello".utf8)])
        await Books.takeIncoming(folder)
        #expect(books.all.map(\.title).sorted() == ["Evening", "Morning"] && books.all.allSatisfy { names($0) == ["Evening song", "Silent river", "The long road"] })
        #expect(try left(in: folder) == ["Broken.pdf", "words.txt"])
        #expect(!UserDefaults.standard.bool(forKey: Books.halfway))
    }

    /// The start of the app and "My books" ask at the same time.
    @Test func askedTwiceAtOnceEachBookComesOnce() async throws {
        let folder = try folder(["Evening.pdf": Scores.pages(6, marks: Self.marks), "Morning.pdf": Scores.pages(5, marks: Self.marks)])
        async let start: Void = Books.takeIncoming(folder)
        async let page: Void = books.takeIncoming(folder)
        _ = await (start, page)
        #expect(books.all.map(\.title).sorted() == ["Evening", "Morning"] && Originals.shared.all.count == 2)
    }

    /// The second one is not through, and does not say so, while the first one still looks for the pieces.
    @Test func whoAsksSecondWaitsForTheFirst() async throws {
        let folder = try folder(["Evening.pdf": Scores.pages(6, marks: Self.marks)])
        var ends: [String] = []
        let start = Task { await books.takeIncoming(folder); ends.append("start") }
        #expect(await Gate.hold { !books.asked.isEmpty })
        let page = Task { await books.takeIncoming(folder); ends.append("page") }
        await Waiting.shared.others()
        #expect(ends.isEmpty)
        Gate.open()
        await start.value
        await page.value
        #expect(ends == ["start", "page"])
    }

    /// The app may be ended at any moment while it takes them in.
    @Test func whileBooksComeInItIsNoted() async throws {
        let folder = try folder(["Evening.pdf": Scores.pages(6, marks: Self.marks)]), comes = Task { await books.takeIncoming(folder) }
        #expect(await Gate.hold { !books.asked.isEmpty })
        #expect(UserDefaults.standard.bool(forKey: Books.halfway))
        Gate.open()
        await comes.value
        #expect(!UserDefaults.standard.bool(forKey: Books.halfway))
    }

    /// The app was ended after the book had come in and before its pieces were found. A book that ends the app is tried once more, and not at every start.
    @Test func whatWasBrokenOffIsFinishedAtTheNextStart() async throws {
        let pages = try await Originals.shared.take(book: evening(), moves: false), folder = try folder([:])
        books.put(Book(id: "own-1", title: pages.title, file: pages.id))
        books.put(Book(id: "9790201801858", title: "Nocturnes"))
        UserDefaults.standard.set(true, forKey: Books.halfway)
        let start = Task { await Books.takeIncoming(folder) }
        #expect(await Gate.hold { !books.asked.isEmpty })
        #expect(books.asked == ["own-1"] && !UserDefaults.standard.bool(forKey: Books.halfway))
        Gate.open()
        await start.value
        #expect(names(books["own-1"]) == ["Evening song", "Silent river", "The long road"] && books["9790201801858"]?.parts == nil)
    }

    /// The list and the table take a second to read: a start without a new book does not wait for them.
    @Test func withoutANewBookTheStartDoesNothing() async throws {
        let folder = try folder(["words.txt": Data()])
        await Books.takeIncoming(folder)
        #expect(books.incoming == nil && books.all.isEmpty)
    }

    // MARK: Changes

    @Test func anotherTitle() async throws {
        let book = try await taken(), desk = BookFileDesk()
        desk.title = "  Songs of the evening "
        desk.rename(book)
        #expect(books.all.first?.title == "Songs of the evening" && books.all.first?.parts == book.parts)
        desk.title = "  "
        desk.rename(book)
        #expect(books.all.first?.title == "Songs of the evening", "a book without a title is not found again")
    }

    /// It stands by its page, ends where the next one begins, and the one before it ends where it begins.
    @Test func aPieceIsAddedByItsPage() async throws {
        let book = try await taken(), pages = try #require(books.pages(of: book)), desk = BookFileDesk()
        (desk.new, desk.page) = ("Words before the music", "4")
        desk.add(to: book, pages)
        #expect(books.all.first?.parts == [.init(title: "Evening song", page: 0, count: 2), .init(title: "Silent river", page: 2, count: 1), .init(title: "Words before the music", page: 3, count: 1), .init(title: "The long road", page: 4, count: 2)])
        #expect(desk.new.isEmpty && desk.page.isEmpty, "ready for the next one")
    }

    /// The last one goes on to the end of the book, and of two on one page each has that page.
    @Test func theLastPieceEndsWithTheBook() async throws {
        let book = try await taken(), pages = try #require(books.pages(of: book)), desk = BookFileDesk()
        for (name, page) in [("Last", "6"), ("On the same page", "5")] {
            (desk.new, desk.page) = (name, page)
            desk.add(to: try #require(books[book.id]), pages)
        }
        #expect(books.all.first?.parts?.suffix(3) == [.init(title: "The long road", page: 4, count: 1), .init(title: "On the same page", page: 4, count: 1), .init(title: "Last", page: 5, count: 1)])
    }

    @Test(arguments: [("", "3", false), ("Song", "", false), ("Song", "0", false), ("Song", "1", true), ("Song", "6", true), ("Song", "7", false), ("Song", "-1", false), ("Song", "three", false)])
    func aPieceNeedsATitleAndAPageOfTheBook(_ title: String, _ page: String, _ can: Bool) async throws {
        let book = try await taken(), pages = try #require(books.pages(of: book)), desk = BookFileDesk()
        (desk.new, desk.page) = (title, page)
        #expect(desk.canAdd(pages) == can)
        desk.add(to: book, pages)
        // The button is grey without a title; a page that the book lacks adds nothing in any case.
        #expect(names(books.all.first).count == (can || title.isEmpty ? 4 : 3))
    }

    @Test func aPieceIsTakenOut() async throws {
        let book = try await taken()
        BookFileDesk().takeOut(try #require(book.parts?[1]), of: book)
        #expect(books.all.first?.parts == [.init(title: "Evening song", page: 0, count: 2), .init(title: "The long road", page: 4, count: 2)])
    }

    /// The book goes with its file, and no other one.
    @Test func aBookGoesWithItsFile() async throws {
        let book = try await taken(), other = try await books.add(pdf: Scores.file(Scores.pages(5, marks: Self.marks), "Morning.pdf"))
        let file = try #require(books.pages(of: book).flatMap(Originals.shared.url)), stays = try #require(books.pages(of: other).flatMap(Originals.shared.url))
        books.removeWithFile(book.id)
        #expect(books.all == [other] && !FileManager.default.fileExists(atPath: file.path) && FileManager.default.fileExists(atPath: stays.path))
    }

    @Test func aPrintedBookGoesWithoutAFile() async throws {
        let book = try await taken()
        books.put(Book(id: "9790201801858", title: "Nocturnes"))
        books.removeWithFile("9790201801858")
        #expect(books.all == [book] && books.pages(of: book) != nil)
    }

    // MARK: The page of the book

    @Test func itsPiecesAreSearched() async throws {
        let book = try await taken(), desk = BookFileDesk()
        #expect(desk.found(book).count == 3)
        desk.text = "SILENT"
        #expect(desk.found(book).map(\.title) == ["Silent river"])
        desk.text = "waltz"
        #expect(desk.found(book).isEmpty)
        #expect(desk.found(Book(id: "own-2")).isEmpty)
    }

    /// As the file counts its pages, the first one 1.
    @Test(arguments: [(0, 1, "1"), (2, 1, "3"), (2, 2, "3–4"), (0, 128, "1–128")]) func thePagesOfAPiece(_ page: Int, _ count: Int, _ text: String) {
        #expect(BookFileDesk.numbers(.init(title: "", page: page, count: count)) == text)
    }

    @Test func aBookThatSaysNothingOfItsPiecesSaysWhatToDo() async throws {
        let desk = BookFileDesk(), counted = "The page is counted from the first page of the file.", book = Book(id: "own-1", title: "Songs")
        #expect(desk.about(book) == "The file does not say what is in it. Add its pieces by title and page. " + counted)
        #expect(desk.about(try await taken()) == counted)
        books.asked.insert("own-1")
        #expect(desk.isLooking(book) && desk.about(book) == counted, "it is not known yet")
        #expect(!desk.isLooking(Book(id: "own-2")))
    }

    /// Its name and its pages, to be looked at, printed and read.
    @Test func aPieceIsOpenedWithItsPages() async throws {
        let book = try await taken(), pages = try #require(books.pages(of: book)), desk = BookFileDesk()
        desk.show("Silent river", 2, 2, of: book, pages)
        #expect(desk.open?.title == "Silent river" && desk.open?.chosen == [2, 3] && desk.open?.id == pages.id)
        desk.show("", 0, 6, of: book, pages)
        #expect(desk.open?.title == "Songs for the evening" && desk.open?.chosen == [0, 1, 2, 3, 4, 5])
        desk.show("", 0, 0, of: book, pages)
        #expect(desk.open?.chosen == [0], "one page at least")
        #expect(books.pages(of: book)?.chosen == nil, "the book itself stays whole")
    }

    /// The pages go first: a page that opens under one that goes does not open.
    @Test func afterReadingThePieceOpens() async throws {
        let book = try await taken(), pages = try #require(books.pages(of: book)), desk = BookFileDesk(), work = Scores.piece(Scores.twoBars)
        desk.show("Silent river", 2, 2, of: book, pages)
        desk.done(work)
        #expect(desk.open == nil && desk.work == nil)
        await go(0.5)
        #expect(desk.work == nil)
        await go(0.2)
        #expect(desk.work == work.id)
    }
}
