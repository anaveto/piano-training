import Foundation
import Testing

/// The page of the user's books: how a book is found and comes in, what stands beside it, and how it goes. The table and the answers of the catalogues are made here.
@MainActor struct BooksDeskTests {
    init() { begin(); Scores.none(); Self.books() }

    private static let list = made(composers: [["name": "Chopin", "given": "Frédéric"], ["name": "Beethoven", "given": "Ludwig van"]], works: [
        ["id": "chopin-op9-1", "c": 0, "t": "Nocturne in B-flat minor", "n": "Op. 9 No. 1", "of": "Nocturnes", "play": 7],
        ["id": "chopin-op9-2", "c": 0, "t": "Nocturne in E-flat major", "n": "Op. 9 No. 2", "of": "Nocturnes", "play": 6],
        ["id": "beethoven-woo59", "c": 1, "t": "Für Elise", "n": "WoO 59", "play": 4]
    ])
    private static let nocturnes = "9790201801858"
    /// A table of two books. `answer`: what the catalogues say, to whatever they are asked.
    private static func books(_ answer: @escaping @Sendable (URL) async throws -> Data = { _ in Data("<x/>".utf8) }) {
        let table = BookTable(packed(["publishers": ["Henle", "Kawai"], "books": [
            ["n": [nocturnes], "p": 0, "e": "HN 185", "c": "Frédéric Chopin", "t": "Nocturnes", "l": ["Nocturne op. 9 no. 1", "Nocturne op. 9 no. 2", "A tune that no list has"]],
            ["n": ["817387"], "p": 1, "c": "Beethoven", "t": "Little nocturnes", "l": ["Für Elise"]]
        ]]))
        Books.shared = Books(scratch.appending(path: UUID().uuidString), list, table, Catalogues(load: answer))
    }
    private var books: Books { .shared }
    /// The answer of a catalogue that has these books.
    nonisolated private static func answer(_ all: [(number: String, title: String)]) -> Data { try! JSONSerialization.data(withJSONObject: ["docs": all.map { ["title": $0.title, "isbn": [$0.number], "author_name": ["Frédéric Chopin"]] as [String: Any] }]) }

    /// As the page does it: at each change of the text, and with time for an answer.
    private func type(_ text: String, _ desk: BooksDesk) async {
        desk.text = text
        let search = Task { await desk.search() }
        await go(1)
        await search.value
    }

    // MARK: The list

    @Test(arguments: [(true, "Scan the barcode on the back of a book, one book after the other. Without a barcode, type the title or the number above."), (false, "Type the title of a book above, or the number under its barcode.")])
    func howTheFirstBookComesIn(_ hasCamera: Bool, _ text: String) { #expect(BooksDesk.help(hasCamera: hasCamera) == text) }

    @Test func aPrintedBookSaysHowManyPiecesAreInIt() throws {
        #expect(books.add(number: Self.nocturnes)?.state == "3 pieces")
        #expect(books.add(number: "817387")?.state == "1 piece")
    }

    @Test func aBookThatIsAFileSaysItsPiecesAndPages() async throws {
        let marks = [("Evening song", 1), ("Silent river", 3), ("The long road", 5)], own = try await books.add(pdf: Scores.file(Scores.pages(6, marks: marks), "Evening.pdf"))
        #expect(own.state == "3 pieces · 6 pages")
        books.change(own.id, parts: [])
        #expect(books[own.id]?.state == "6 pages")
        books.asked.insert(own.id)
        #expect(books[own.id]?.state == "Looking for its pieces…")
    }

    /// Nobody knows it: what was done about it, and what can be done.
    @Test func aBookThatIsNotKnownSaysWhy() {
        func state(_ book: Book) -> String { books.put(book); return book.state }
        #expect(state(Book(id: "817999")) == "Not known: type its title", "its publisher's own number, which no catalogue has")
        #expect(state(Book(id: "9790999999997")) == "Not looked up yet: no answer")
        #expect(state(Book(id: "9790999999997", asked: .now)) == "Not found in any catalogue")
        #expect(state(Book(id: "9790999999997", title: "Evenings", asked: .now)) == "Its pieces were not found")
        #expect(state(Book(id: "9790999999997", title: "Evenings", byHand: ["beethoven-woo59"])) == "1 piece")
        books.asked.insert("9790999999997")
        #expect(books["9790999999997"]?.state == "Looking it up…")
    }

    // MARK: The search

    /// The table answers with each letter, without a wait.
    @Test func aTitleIsFoundAtOnce() async {
        let desk = BooksDesk()
        desk.text = "chopin noc"
        let search = Task { await desk.search() }
        await go(0.01)
        #expect(desk.found.map(\.title) == ["Nocturnes"] && !desk.isAsking && desk.way == .further)
        await go(1)
        await search.value
        await type("", desk)
        #expect(desk.found.isEmpty)
    }

    /// What the table lacks the catalogues may have: they are asked once the typing has ended, and not for each letter.
    @Test func theCataloguesAreAskedOnceTheTypingHasEnded() async {
        let asked = Asked()
        Self.books { asked.add($0); return Data("<x/>".utf8) }
        let desk = BooksDesk()
        desk.text = "evenin"
        let first = Task { await desk.search() }
        await go(0.5)
        #expect(desk.isAsking && desk.way == .looks && asked.all.isEmpty)
        // The next letter.
        first.cancel()
        await first.value
        desk.text = "evening"
        let second = Task { await desk.search() }
        await go(0.6)
        #expect(asked.all.isEmpty)
        await go(0.2)
        await second.value
        #expect(!asked.all.isEmpty && asked.all.allSatisfy { $0.absoluteString.contains("evening") })
        #expect(!desk.isAsking && desk.found.isEmpty && desk.way == .title)
    }

    @Test func whatTheCataloguesHaveIsShown() async {
        Self.books { _ in Self.answer([("9790006457106", "Evenings")]) }
        let desk = BooksDesk()
        await type("evenings", desk)
        #expect(desk.found.map(\.title) == ["Evenings"] && !desk.isAsking)
    }

    /// Three letters are in the title of every book.
    @Test func aFewLettersAskNobody() async {
        let desk = BooksDesk()
        desk.text = "xyz"
        let search = Task { await desk.search() }
        await go(0.01)
        #expect(!desk.isAsking && desk.way == .title)
        await go(1)
        await search.value
    }

    /// The answer comes when something else stands in the field.
    @Test func anAnswerToWhatWasTypedBeforeIsNotShown() async {
        let asked = Asked()
        Self.books { asked.add($0); await asked.opened(); return Self.answer([("9790006457106", "Evenings")]) }
        let desk = BooksDesk()
        desk.text = "evening"
        let first = Task { await desk.search() }
        await go(0.8)
        await Scores.until { !asked.all.isEmpty }
        first.cancel()
        await type("chopin nocturnes", desk)
        asked.isOpen = true
        await first.value
        #expect(desk.found.map(\.title) == ["Nocturnes"] && !desk.isAsking)
    }

    @Test func aNumberThatNobodyHasCanBeAdded() async {
        let desk = BooksDesk()
        await type("979-0-9999-9999-7", desk)
        #expect(desk.way == .number("9790999999997"))
    }

    /// Of a number there is one book, and no other edition.
    @Test func aNumberHasNoOtherEditions() async {
        let desk = BooksDesk()
        await type(Self.nocturnes, desk)
        #expect(desk.found.map(\.title) == ["Nocturnes"] && desk.way == nil)
    }

    // MARK: A book comes in

    @Test func aBookIsAddedByATap() async throws {
        let desk = BooksDesk()
        desk.isTyping = true
        await type("chopin", desk)
        let found = try #require(desk.found.first)
        #expect(!desk.isMine(found))
        desk.put(found)
        #expect(desk.isMine(found) && books.all.map(\.id) == [Self.nocturnes])
        #expect(desk.text.isEmpty && !desk.isTyping, "the books are in sight again")
    }

    /// A tap on one that is there: what was put into it stays.
    @Test func aBookThatIsThereStaysAsItIs() async throws {
        var own = try #require(books.add(number: Self.nocturnes))
        own.byHand = ["beethoven-woo59"]
        books.put(own)
        let desk = BooksDesk()
        await type("chopin", desk)
        desk.put(try #require(desk.found.first))
        #expect(books.all == [own])
    }

    @Test func returnAddsTheNumberThatWasTyped() {
        let desk = BooksDesk()
        (desk.text, desk.isTyping) = ("979-0-2018-0185-8", true)
        desk.submit()
        #expect(books.all.map(\.title) == ["Nocturnes"] && desk.text.isEmpty && !desk.isTyping)
    }

    /// Of several the user says which one.
    @Test func returnAddsTheOnlyOneThatWasFound() async {
        let desk = BooksDesk()
        await type("nocturnes", desk)
        #expect(desk.found.count == 2)
        desk.submit()
        #expect(books.all.isEmpty && desk.text == "nocturnes")
        await type("chopin nocturnes", desk)
        desk.submit()
        #expect(books.all.map(\.title) == ["Nocturnes"])
    }

    @Test func aBookThatNobodyKnowsIsAddedByItsTitle() {
        let desk = BooksDesk()
        desk.text = "From my teacher"
        desk.addTitle()
        #expect(books.all.map(\.title) == ["From my teacher"] && books.all.first?.id.hasPrefix("own-") == true && desk.text.isEmpty)
    }

    /// A book that is not known yet is asked for as soon as one more comes in.
    @Test func whatIsNotKnownIsLookedUpWithTheNextBook() async {
        books.put(Book(id: "9790999999997"))
        let desk = BooksDesk()
        desk.put(Book(id: "own-1", title: "Evenings"))
        await Scores.until { books["9790999999997"]?.asked != nil }
        #expect(books["9790999999997"]?.asked != nil)
    }

    // MARK: Files

    /// One that cannot be opened is told by its name, and the others come in.
    @Test func severalFilesComeIn() async throws {
        let marks = [("Evening song", 1), ("Silent river", 2), ("The long road", 3)], desk = BooksDesk()
        let files = [try Scores.file(Scores.pages(3, marks: marks), "Evening.pdf"), try Scores.file(Data("no pages".utf8), "Broken.pdf"), try Scores.file(Scores.pages(4, marks: marks), "Morning.pdf")]
        let takes = desk.take(files)
        #expect(desk.isTaking)
        await takes.value
        #expect(books.all.map(\.title) == ["Morning", "Evening"] && !desk.isTaking)
        #expect(desk.problem == "Broken.pdf: the pages cannot be opened")
    }

    @Test func whatTheUserChoseInFilesIsTaken() async throws {
        let desk = BooksDesk()
        desk.take(.failure(CocoaError(.fileReadNoPermission)))
        #expect(desk.problem?.hasPrefix("The file was not opened: ") == true && !desk.isTaking)
        desk.problem = nil
        desk.take(.success([try Scores.file(Scores.pages(3, marks: [("One", 1), ("Two", 2), ("Three", 3)]), "Evening.pdf")]))
        await Scores.until { !desk.isTaking }
        #expect(books.all.map(\.title) == ["Evening"] && desk.problem == nil)
    }

    /// Books that were put on the iPad from the Mac, and those that no catalogue answered for the last time.
    @Test func whatWaitsIsTakenInAsThePageOpens() async throws {
        let file = URL.documentsDirectory.appending(path: "Evening.pdf")
        try Scores.pages(3, marks: [("One", 1), ("Two", 2), ("Three", 3)]).write(to: file)
        books.put(Book(id: "9790999999997"))
        await BooksDesk().appear()
        #expect(books.all.map(\.title) == ["Evening", ""] && books["9790999999997"]?.asked != nil)
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    // MARK: A book goes

    @Test func whatGoesWithABookIsSaidFirst() async throws {
        let desk = BooksDesk(), file = try await books.add(pdf: Scores.file(Scores.pages(3, marks: [("One", 1), ("Two", 2), ("Three", 3)]), "Evening.pdf"))
        #expect(desk.question(file) == ("Delete", "Its file goes with it. Notes that were read from it stay."))
        #expect(desk.question(Book(id: "1")) == ("Remove", "Nothing else goes with it."))
        #expect(desk.question(Book(id: "1", byHand: ["beethoven-woo59"])) == ("Remove", "The pieces that you added to it by hand go with it."))
        desk.remove(file)
        #expect(books.all.isEmpty && Originals.shared.all.isEmpty)
    }

    // MARK: Other editions

    /// They stand below what is there, each book once.
    @Test func otherEditionsStandBelow() async throws {
        Self.books { _ in Self.answer([("9790201801858", "Nocturnes"), ("9790006457106", "Nocturnes, new edition")]) }
        let desk = BooksDesk()
        await type("chopin nocturnes", desk)
        let asks = desk.more()
        #expect(desk.way == .looks && desk.found.count == 1)
        await asks.value
        #expect(desk.found.map(\.id) == [Self.nocturnes, "9790006457106"] && desk.way == nil)
    }

    /// Something else was typed before the answer came.
    @Test func otherEditionsOfWhatWasTypedBeforeAreNotShown() async throws {
        Self.books { _ in Self.answer([("9790006457106", "Nocturnes, new edition")]) }
        let desk = BooksDesk()
        await type("chopin nocturnes", desk)
        let asks = desk.more()
        await Task.yield()
        desk.text = "chopin"
        await asks.value
        #expect(desk.found.map(\.id) == [Self.nocturnes])
    }
}

/// What the catalogues were asked.
private final class Asked: @unchecked Sendable {
    private let lock = NSLock()
    private var own: [URL] = []
    var all: [URL] { lock.withLock { own } }
    func add(_ url: URL) { lock.withLock { own.append(url) } }
    /// The answer is on its way until then.
    private var opens = false
    var isOpen: Bool { get { lock.withLock { opens } } set { lock.withLock { opens = newValue } } }
    func opened() async { while !isOpen { await Task.yield() } }
}

/// The page of one printed book: what is not known of it, its pieces, and what is put in and taken out.
@MainActor struct BookDeskTests {
    init() {
        begin()
        Scores.none()
        let list = made(composers: [["name": "Chopin", "given": "Frédéric"], ["name": "Beethoven", "given": "Ludwig van"]], works: [
            ["id": "chopin-op9-1", "c": 0, "t": "Nocturne in B-flat minor", "n": "Op. 9 No. 1", "of": "Nocturnes", "play": 7],
            ["id": "beethoven-woo59", "c": 1, "t": "Für Elise", "n": "WoO 59", "play": 4]
        ]), folder = scratch.appending(path: UUID().uuidString)
        let table = BookTable(packed(["publishers": ["Henle", "Kawai"], "books": [
            ["n": [Self.number], "p": 0, "e": "HN 185", "c": "Chopin, Frédéric", "t": "Nocturnes", "l": ["Nocturne op. 9 no. 1", "A tune that no list has"]],
            ["n": ["817387"], "p": 1, "c": "Beethoven", "t": "Inventions", "l": ["Für Elise"], "g": "taken from the order of the numbers"],
            ["n": ["817388"], "p": 1, "c": "Beethoven", "t": "Sonatinas", "l": ["Für Elise"], "g": "taken from the order of the numbers"]
        ]]))
        Repertoire.shared = Repertoire(folder, list)
        Books.shared = Books(folder, list, table, Catalogues { _ in Data("<x/>".utf8) })
    }
    private static let number = "9790201801858"
    private var books: Books { .shared }
    private func book(_ number: String = BookDeskTests.number) throws -> Book { try #require(books.add(number: number)) }
    private func piece(_ id: String) throws -> ListedPiece { try #require(Repertoire.shared.list[id]) }

    @Test func whatStandsUnderItsName() throws {
        try #expect(BookDesk(Self.number).about(book()) == "Frédéric Chopin · Henle · HN 185 · ISMN 979-0-201801858")
        #expect(BookDesk("own-1").about(Book(id: "own-1", title: "Evenings", publisher: "Kawai")) == "Kawai", "a number of the app's own says nothing")
    }

    @Test func whatStandsUnderAPiece() throws {
        try #expect(BookDesk(Self.number).about(try piece("chopin-op9-1")).hasPrefix("Frédéric Chopin · Nocturnes · "))
        try #expect(BookDesk(Self.number).about(try piece("beethoven-woo59")).hasPrefix("Ludwig van Beethoven · "))
    }

    // MARK: What was not found

    /// For each reason the way on that helps.
    @Test(arguments: [
        (Book(id: "817999"), "Only its publisher knows this number. A picture of the contents pages is enough, or type the title of the book, or add its pieces above.", false),
        (Book(id: "9790999999997"), "Not every catalogue answered. Look again, or take a picture of the contents pages.", true),
        (Book(id: "9790999999997", asked: Date(timeIntervalSince1970: 0)), "No catalogue knows this number. A picture of the contents pages is enough, or type the title of the book, or add its pieces above.", true),
        (Book(id: "9790999999997", title: "Evenings"), "What is in this book was not found. A picture of its contents pages is enough, or add its pieces above, one tap each.", true)
    ]) func aBookThatIsNotKnownSaysWhatToDo(_ book: Book, _ text: String, _ looksAgain: Bool) {
        books.put(book)
        let desk = BookDesk(book.id)
        #expect(desk.isMissing(book) && desk.lacks(book) == text && desk.canLookAgain == looksAgain)
        #expect(desk.asksTitle(book) == book.title.isEmpty)
    }

    @Test func aBookThatIsKnownLacksNothing() throws {
        let desk = BookDesk(Self.number), own = try book()
        #expect(!desk.isMissing(own) && !desk.isAsked && desk.book == own)
        books.asked.insert(Self.number)
        #expect(desk.isMissing(own) && desk.isAsked, "it is being looked up")
    }

    /// The typed title is the book's own at once, and a book that has it gives its pieces.
    @Test func aTypedTitleOffersTheBooksThatHaveIt() async throws {
        let own = Book(id: "9790999999997", byHand: ["beethoven-woo59"]), desk = BookDesk(own.id)
        books.put(own)
        #expect(desk.name(own) == nil && books.all == [own], "nothing is typed")
        desk.title = "Nocturnes"
        let asks = desk.name(own)
        #expect(books[own.id]?.title == "Nocturnes")
        await asks?.value
        try #expect(desk.others.map(\.id) == [Self.number] && desk.asksTitle(try #require(desk.book)))
        desk.fill(try #require(desk.others.first))
        #expect(books.all.count == 1 && books[own.id]?.lines == ["Nocturne op. 9 no. 1", "A tune that no list has"] && books[own.id]?.byHand == ["beethoven-woo59"])
        try #expect(desk.others.isEmpty && !desk.asksTitle(try #require(desk.book)))
    }

    /// Two that are not certain: another one takes the place of the first, the second is the book.
    @Test func aBookThatIsNotCertainIsSettled() throws {
        let first = try book("817387"), second = try book("817388")
        #expect(first.unsure != nil && books.others(than: first).map(\.title) == ["Sonatinas"])
        BookDesk(first.id).fill(try #require(books.others(than: first).first))
        #expect(books["817387"]?.title == "Sonatinas" && books["817387"]?.unsure == nil)
        books.settle(second.id)
        #expect(books["817388"]?.unsure == nil && books["817388"]?.title == "Sonatinas")
    }

    // MARK: Pictures of the contents pages

    /// What the reader was given: the book, and the size of each page.
    @MainActor private final class Reader { var got: [(id: String, widths: [Int])] = [] }
    private func desk(_ new: Int) -> (BookDesk, Reader) {
        let reader = Reader()
        return (BookDesk(Self.number) { id, pages in reader.got.append((id, pages.map(\.width))); return new }, reader)
    }

    @Test func whatWasReadFromAPictureIsLookedThrough() async {
        let (desk, reader) = desk(2)
        desk.showsCamera = true
        let reads = desk.read([Scores.picture(60), Scores.picture(70)])
        #expect(!desk.showsCamera && desk.isReading)
        await reads.value
        #expect(reader.got.map(\.id) == [Self.number] && reader.got.first?.widths == [60, 70])
        #expect(desk.isNew && !desk.isReading && desk.problem == nil)
    }

    @Test func aPictureThatNamesNoPieceSaysWhatHelps() async {
        let (desk, _) = desk(0)
        await desk.read([Scores.picture()]).value
        #expect(desk.problem == "No piece was read from the picture. Hold the iPad straight above the page, in good light.")
        #expect(!desk.isNew && !desk.isReading)
    }

    /// In the order in which they were chosen; one that is not on the iPad, or is no picture, is left out.
    @Test func picturesOfThePhotoLibraryAreReadInOneGo() async throws {
        let (desk, reader) = desk(1), pictures = [Scores.picture(60), Scores.picture(70)].map { $0.jpegData(compressionQuality: 1) }
        let takes = desk.take(photos: [{ pictures[0] }, { nil }, { Data("no picture".utf8) }, { pictures[1] }])
        #expect(desk.isReading, "before the first one is loaded")
        await takes?.value
        #expect(reader.got.map(\.widths) == [[60, 70]] && desk.isNew)
        #expect(desk.take(photos: []) == nil && !desk.isReading, "as the choice is emptied")
    }

    // MARK: Its pieces

    /// The list is searched once the typing has ended.
    @Test func aPieceIsSearched() async {
        let desk = BookDesk(Self.number)
        desk.text = "eli"
        let first = Task { await desk.search() }
        await go(0.05)
        first.cancel()
        await first.value
        #expect(desk.found.isEmpty)
        desk.text = "elise"
        let second = Task { await desk.search() }
        await go(0.2)
        await second.value
        #expect(desk.found.map(\.id) == ["beethoven-woo59"])
    }

    /// A tap puts it in, the next one takes it out; what the book has by itself stays.
    @Test func aPieceIsPutIntoTheBook() throws {
        let desk = BookDesk(Self.number), elise = try piece("beethoven-woo59"), nocturne = try piece("chopin-op9-1")
        try #expect(!desk.isInside(elise, book()) && desk.isInside(nocturne, book()))
        desk.turn(elise, try book())
        try #expect(books[Self.number]?.byHand == ["beethoven-woo59"] && desk.isInside(elise, book()))
        desk.turn(elise, try book())
        #expect(books[Self.number]?.byHand == [])
        desk.turn(nocturne, try book())
        try #expect(books[Self.number]?.byHand == [] && desk.isInside(nocturne, book()))
    }

    /// A name before the colon is the composer's; of a long one, and without one, the book says who it is.
    @Test(arguments: [("Couperin: Le petit rien", "Le petit rien", "Couperin"), ("A tune that no list has", "A tune that no list has", "Frédéric Chopin"), ("Rondo: fast: and loud", "fast: and loud", "Rondo"),
                      ("The first of the songs that were sung there: again", "The first of the songs that were sung there: again", "Frédéric Chopin")])
    func whatTheListLacksGoesOnTheUsersOwn(_ line: String, _ title: String, _ composer: String) throws {
        let desk = BookDesk(Self.number), book = try book()
        #expect(desk.own(line, book) == nil)
        desk.add(line, book)
        let own = try #require(Repertoire.shared.all.first)
        #expect(own.title == title && own.composer == composer && own.book == "Nocturnes" && own.state == .want)
        #expect(desk.own(line, book) == own, "it is not offered again")
        #expect(desk.own(line, Book(id: "1", title: "Another book")) == nil)
    }
}

/// The camera for barcodes: each book once, the last one first.
@MainActor struct ScanDeskTests {
    init() {
        begin()
        Scores.none()
        let list = PieceList(nil), folder = scratch.appending(path: UUID().uuidString)
        let table = BookTable(packed(["publishers": ["Henle", "Kawai"], "books": [["n": ["9790201801858"], "p": 0, "c": "", "t": "Nocturnes", "l": ["One"]], ["n": ["817387"], "p": 1, "c": "", "t": "Inventions", "l": ["Two"]]]]))
        Books.shared = Books(folder, list, table, Catalogues { _ in Data("<x/>".utf8) })
    }
    private var books: Books { .shared }
    @MainActor private final class Sounds { var count = 0 }
    private let sounds = Sounds()
    private func desk() -> ScanDesk { ScanDesk { [sounds] in sounds.count += 1 } }
    private let start = Date(timeIntervalSince1970: 1_000_000)
    private func code(_ text: String) -> [(kind: String, text: String)] { [(kind: "EAN-13", text: text)] }

    /// It stays before the camera for some pictures, and is heard once.
    @Test func aBookIsScannedOnce() {
        let desk = desk()
        for picture in 0..<3 { desk.see(codes: code("9790201801858"), start + Double(picture) / 10) }
        #expect(desk.all.map(\.title) == ["Nocturnes"] && books.all.count == 1 && sounds.count == 1)
        desk.see(codes: [], start + 1)
        desk.see(print: ["Some words"], start + 1)
        #expect(desk.scanned.count == 1 && sounds.count == 1)
    }

    /// One that is held there again comes to the top.
    @Test func theLastOneStandsFirst() {
        let desk = desk()
        desk.see(codes: code("9790201801858"), start)
        desk.see(codes: code("817387"), start + 5)
        #expect(desk.all.map(\.title) == ["Inventions", "Nocturnes"])
        desk.see(codes: code("9790201801858"), start + 10)
        #expect(desk.all.map(\.title) == ["Nocturnes", "Inventions"] && sounds.count == 3 && books.all.count == 2)
    }

    /// A shop's barcode is no number of a book: the print beside it is read, and after a while the barcode is taken as it is.
    @Test func aBarcodeThatNobodyKnowsBecomesABook() {
        let desk = desk()
        for picture in 0..<5 {
            desk.see(codes: code("038081168920"), start + Double(picture) / 2)
            #expect(desk.isReading && desk.scanned.isEmpty)
            desk.see(print: ["Kawai"], start + Double(picture) / 2)
        }
        #expect(desk.scanned == ["038081168920"] && !desk.isReading && desk.all.first?.state == "Not known: type its title")
    }

    /// Books of Kawai and Alfred have a shop's barcode and their own number in print: when that one is read a moment later, it takes the place of the barcode.
    @Test func theNumberInPrintTakesThePlaceOfTheShopsBarcode() {
        let desk = desk()
        for picture in 0..<5 {
            desk.see(codes: code("038081168920"), start + Double(picture) / 2)
            desk.see(print: ["Kawai"], start + Double(picture) / 2)
        }
        #expect(desk.scanned == ["038081168920"])
        desk.see(codes: code("038081168920"), start + 2.2)
        desk.see(print: ["817387"], start + 2.3)
        #expect(desk.scanned == ["817387"] && books.all.map(\.title) == ["Inventions"])
    }

    /// Something was put into it by hand meanwhile.
    @Test func aBarcodeWithPiecesOfItsOwnStays() throws {
        let desk = desk()
        for picture in 0..<5 {
            desk.see(codes: code("038081168920"), start + Double(picture) / 2)
            desk.see(print: ["Kawai"], start + Double(picture) / 2)
        }
        var own = try #require(books["038081168920"])
        own.title = "From my teacher"
        books.put(own)
        desk.see(codes: code("038081168920"), start + 2.2)
        desk.see(print: ["817387"], start + 2.3)
        #expect(desk.scanned == ["817387", "038081168920"] && books.all.count == 2)
    }

    /// A book that was removed meanwhile is not shown.
    @Test func whatIsRemovedIsNotShown() {
        let desk = desk()
        desk.see(codes: code("9790201801858"), start)
        books.remove("9790201801858")
        #expect(desk.all.isEmpty)
    }
}
