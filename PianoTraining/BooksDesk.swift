import SwiftUI

extension Book {
    var loss: String { byHand.isEmpty ? "Nothing else goes with it." : "The pieces that you added to it by hand go with it." }

    /// How many pieces are in it, or what was not found.
    @MainActor var state: String {
        let books = Books.shared
        if let pages = books.pages(of: self) { return books.asked.contains(id) ? "Looking for its pieces…" : [parts?.isEmpty == false ? counted(parts!.count, "piece") : "", counted(pages.count ?? 0, "page")].filter { !$0.isEmpty }.joined(separator: " · ") }
        if books.asked.contains(id) { return "Looking it up…" }
        if books.isReading, books.contents(self).isEmpty { return "" }
        if books.isOpen(self), byHand.isEmpty { return title.isEmpty ? BookNumber.read(id) == nil ? "Not known: type its title" : asked == nil ? "Not looked up yet: no answer" : "Not found in any catalogue" : "Its pieces were not found" }
        return counted(books.pieces(in: self).count, "piece")
    }
}

/// The user's books as their page has them (BooksView.swift): what is typed, what the table and the catalogues answer, and the files that are taken in.
@MainActor @Observable final class BooksDesk {
    private var books: Books { .shared }
    var text = ""
    var isTyping = false
    private(set) var found: [Book] = []
    private(set) var isAsking = false
    /// The catalogues were asked for other editions too.
    private(set) var hasAll = false
    private(set) var isTaking = false
    var problem: String?
    var leaving: String?

    static func help(hasCamera: Bool) -> String { hasCamera ? "Scan the barcode on the back of a book, one book after the other. Without a barcode, type the title or the number above." : "Type the title of a book above, or the number under its barcode." }

    /// As the page opens.
    func appear() async {
        // The table is read before the first letter.
        await Task.detached { _ = BookTable.shared }.value
        await books.takeIncoming()
        await books.lookUp()
    }

    // MARK: The search

    /// At each change of the text; the next one cancels it.
    func search() async {
        found = text.isEmpty ? [] : books.table.search(text)
        hasAll = false
        guard found.isEmpty, text.count > 3 else { return isAsking = false }
        isAsking = true
        // The catalogues are asked once the typing has ended.
        try? await Clock.wait(0.7)
        guard !Task.isCancelled else { return }
        let found = await books.search(text)
        if !Task.isCancelled { (self.found, isAsking) = (found, false) }
    }

    /// What stands under the books that were found.
    enum Way: Equatable { case looks, number(String), title, further }
    var way: Way? {
        if isAsking { return .looks }
        let number = BookNumber.read(text)
        if found.isEmpty { return number.map { .number($0) } ?? .title }
        return hasAll || number != nil ? nil : .further
    }

    func isMine(_ book: Book) -> Bool { books[book.id] != nil }

    @discardableResult func more() -> Task<Void, Never> {
        (hasAll, isAsking) = (true, true)
        return Task {
            let asked = text, other = await books.search(asked, further: true)
            if asked == text { (found, isAsking) = (found + other.filter { one in !found.contains { $0.id == one.id } }, false) }
        }
    }

    // MARK: A book comes in

    func submit() { if BookNumber.read(text) != nil { add(text) } else if found.count == 1 { put(found[0]) } }

    func add(_ number: String) {
        books.add(number: number)
        (text, isTyping) = ("", false)
    }
    /// A book that nobody knows, by its typed title.
    func addTitle() { put(Book(id: "own-" + Pieces.newID(), title: text)) }

    func put(_ book: Book) {
        if books[book.id] == nil { books.put(book) }
        (text, isTyping) = ("", false)
        Task { await books.lookUp() }
    }

    func take(_ files: Result<[URL], any Error>) {
        do { take(try files.get()) } catch { problem = "The file was not opened: \(error.localizedDescription)" }
    }
    /// One file after the other: a scan may have hundreds of megabytes.
    @discardableResult func take(_ files: [URL]) -> Task<Void, Never> {
        isTaking = true
        return Task {
            for url in files {
                let isSecured = url.startAccessingSecurityScopedResource()
                defer { if isSecured { url.stopAccessingSecurityScopedResource() } }
                do { try await books.add(pdf: url) } catch {
                    log.error("book \(url.lastPathComponent, privacy: .public) not taken in: \(error, privacy: .public)")
                    problem = "\(url.lastPathComponent): \((error as? Sheet.Unfit)?.description ?? error.localizedDescription)"
                }
            }
            isTaking = false
        }
    }

    // MARK: A book goes

    /// What is asked first. One that is a file takes its file with it.
    func question(_ book: Book) -> (word: String, about: String) { books.pages(of: book) != nil ? ("Delete", "Its file goes with it. Notes that were read from it stay.") : ("Remove", book.loss) }
    func remove(_ book: Book) { books.removeWithFile(book.id) }
}

/// One printed book as its page has it: what is in it, what is missing, and the pieces that are put in and taken out.
@MainActor @Observable final class BookDesk {
    let id: String
    private var books: Books { .shared }
    private var mine: Repertoire { .shared }
    var text = ""
    private(set) var found: [ListedPiece] = []
    var title = ""
    /// Books by the typed title.
    private(set) var others: [Book] = []
    var showsCamera = false
    private(set) var isReading = false
    /// What was read just now is looked through: a tap takes away what is wrong.
    var isNew = false
    var problem: String?
    /// Reads pictures of the contents pages of a book, and says how many pieces are new.
    @ObservationIgnored private let reads: (String, [CGImage]) async -> Int

    init(_ id: String, reads: @escaping (String, [CGImage]) async -> Int = { await Books.shared.read($0, $1) }) { (self.id, self.reads) = (id, reads) }

    var book: Book? { books[id] }
    func about(_ book: Book) -> String { [book.detail, id.hasPrefix("own-") ? "" : BookNumber.written(id)].filter { !$0.isEmpty }.joined(separator: " · ") }
    func about(_ work: ListedPiece) -> String { [mine.list.composer(work), work.of ?? "", work.levels].filter { !$0.isEmpty }.joined(separator: " · ") }

    // MARK: What was not found

    var isAsked: Bool { books.asked.contains(id) }
    func isMissing(_ book: Book) -> Bool { isAsked || books.isOpen(book) }
    func lacks(_ book: Book) -> String {
        book.title.isEmpty ? BookNumber.read(id) == nil ? "Only its publisher knows this number. A picture of the contents pages is enough, or type the title of the book, or add its pieces above." : book.asked == nil ? "Not every catalogue answered. Look again, or take a picture of the contents pages." : "No catalogue knows this number. A picture of the contents pages is enough, or type the title of the book, or add its pieces above."
            : "What is in this book was not found. A picture of its contents pages is enough, or add its pieces above, one tap each."
    }
    /// A number that the catalogues know books by.
    var canLookAgain: Bool { BookNumber.read(id) != nil }
    func asksTitle(_ book: Book) -> Bool { book.title.isEmpty || !others.isEmpty }
    /// The typed title is the book's, and those that have it are offered.
    @discardableResult func name(_ book: Book) -> Task<Void, Never>? {
        guard !title.isEmpty else { return nil }
        var named = book
        named.title = title
        books.put(named)
        return Task { others = Array(await books.search(title).prefix(8)) }
    }
    func fill(_ other: Book) { books.fill(id, other); others = [] }

    // MARK: Pictures of the contents pages

    /// Out of the photo library, in their order; one that cannot be opened is left out.
    @discardableResult func take(photos: [() async -> Data?]) -> Task<Void, Never>? {
        guard !photos.isEmpty else { return nil }
        isReading = true
        return Task {
            var pages: [UIImage] = []
            for one in photos { if let data = await one(), let page = UIImage(data: data) { pages.append(page) } }
            await read(pages).value
        }
    }
    @discardableResult func read(_ pages: [UIImage]) -> Task<Void, Never> {
        showsCamera = false
        isReading = true
        return Task {
            let new = await reads(id, pages.compactMap { PhotoReader.upright($0).cgImage })
            isReading = false
            if new > 0 { isNew = true } else { problem = "No piece was read from the picture. Hold the iPad straight above the page, in good light." }
        }
    }

    // MARK: Its pieces

    /// The search of Repertoire, once the typing has ended; the next letter cancels it.
    func search() async {
        try? await Clock.wait(0.12)
        guard !Task.isCancelled else { return }
        let list = mine.list, text = text, found = await Task.detached { list.search(text).works }.value
        if !Task.isCancelled { self.found = found }
    }
    func isInside(_ work: ListedPiece, _ book: Book) -> Bool { books.contents(book).contains { $0.works.contains { $0.id == work.id } } }
    /// A tap puts a piece into the book; of those in it, one that was put in by hand goes again.
    func turn(_ work: ListedPiece, _ book: Book) { if !isInside(work, book) || book.byHand.contains(work.id) { books.change(id, work) } }

    /// What the list does not have goes on the user's own, as it is written: "Couperin: Le petit rien", as a page or a catalogue has it.
    static func parts(_ line: String, _ book: Book) -> (title: String, composer: String) {
        let parts = line.split(separator: ": ", maxSplits: 1).map(String.init)
        return parts.count == 2 && parts[0].count < 40 ? (parts[1], parts[0]) : (line, book.by)
    }
    func own(_ line: String, _ book: Book) -> OwnPiece? { let title = Self.parts(line, book).title; return mine.all.first { $0.title == title && $0.book == book.name } }
    func add(_ line: String, _ book: Book) {
        let (title, composer) = Self.parts(line, book)
        mine.put(OwnPiece(id: "own-" + Pieces.newID(), title: title, composer: composer, book: book.name))
    }
}

/// The camera for barcodes, open for one book after the other: what it sees becomes books.
@MainActor @Observable final class ScanDesk {
    private var books: Books { .shared }
    /// The last one first.
    private(set) var scanned: [String] = []
    /// The number beside a barcode is being read.
    private(set) var isReading = false
    /// Not watched: it changes with every picture.
    @ObservationIgnored private var scan = BookScan { text in MainActor.assumeIsolated { Books.shared.table[text]?.id } }
    @ObservationIgnored private let sounds: () -> Void

    /// `sounds`: for each book that is new on the page.
    init(sounds: @escaping () -> Void) { self.sounds = sounds }

    var all: [Book] { scanned.compactMap { books[$0] } }

    /// The barcodes, and the print, of one picture.
    func see(codes: [(kind: String, text: String)], _ now: Date = .now) { take(scan.see(codes: codes.map(\.text), now), "\(codes)") }
    func see(print lines: [String], _ now: Date = .now) { take(scan.see(print: lines, now), "print \(lines)") }

    private func take(_ found: BookScan.Found?, _ seen: String) {
        if isReading != scan.isReading { isReading.toggle() }
        guard let found else { return }
        let book: Book?
        switch found {
        case .book(let number, let instead):
            book = books.add(number: number)
            // The shop's barcode went in as a book of its own a moment ago.
            if let instead, let other = books[BookNumber.plain(instead)], other.id != book?.id, other.title.isEmpty, other.byHand.isEmpty {
                books.remove(other.id)
                scanned.removeAll { $0 == other.id }
            }
        case .unknown(let number): book = books.add(number: number, isAny: true)
        }
        guard let book else { return log.notice("scan \(seen, privacy: .public): \(String(describing: found), privacy: .public), no book") }
        guard scanned.first != book.id else { return }
        log.notice("scan \(seen, privacy: .public): \(String(describing: found), privacy: .public), \(book.id) “\(book.title, privacy: .public)”, \(book.state, privacy: .public)")
        scanned.removeAll { $0 == book.id }
        scanned.insert(book.id, at: 0)
        sounds()
    }
}
