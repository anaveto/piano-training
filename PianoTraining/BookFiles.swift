import PDFKit
import SwiftUI

/// What lies open on the page of a book that is a file, what is searched there, and a piece that is typed (BookFileView.swift).
@MainActor @Observable final class BookFileDesk {
    private var books: Books { .shared }
    var text = ""
    /// The pages that lie open.
    var open: Taken?
    /// The notes of a piece that were opened from its pages.
    var work: String?
    var title = ""
    /// Another piece, as it is typed.
    var new = ""
    var page = ""

    /// The typed page, if the file has it.
    private func number(_ pages: Taken) -> Int? { Int(page).flatMap { $0 > 0 && $0 <= pages.count ?? 0 ? $0 : nil } }
    func found(_ book: Book) -> [Book.Part] { text.isEmpty ? book.parts ?? [] : (book.parts ?? []).filter { $0.title.localizedStandardContains(text) } }

    func isLooking(_ book: Book) -> Bool { books.asked.contains(book.id) }
    func about(_ book: Book) -> String {
        ((book.parts ?? []).isEmpty && !isLooking(book) ? "The file does not say what is in it. Add its pieces by title and page. " : "") + "The page is counted from the first page of the file."
    }
    /// As the file counts them, from 1.
    static func numbers(_ part: Book.Part) -> String { part.count > 1 ? "\(part.page + 1)–\(part.page + part.count)" : "\(part.page + part.count)" }

    /// Without a name: the whole book.
    func show(_ name: String, _ first: Int, _ count: Int, of book: Book, _ pages: Taken) {
        var own = pages
        (own.title, own.chosen) = (name.isEmpty ? book.name : name, Array(first..<max(first + 1, first + count)))
        log.notice("book \(book.id, privacy: .public) open at page \(first + 1), \(count)")
        open = own
    }
    /// Notes that were read from the pages.
    func done(_ read: Work) {
        open = nil
        // The pages above have to be gone first.
        Task { try? await Clock.wait(0.6); work = read.id }
    }

    func rename(_ book: Book) { books.change(book.id, title: title.trimmingCharacters(in: .whitespaces)) }
    func takeOut(_ part: Book.Part, of book: Book) { books.change(book.id, parts: (book.parts ?? []).filter { $0 != part }) }
    func canAdd(_ pages: Taken) -> Bool { !new.isEmpty && number(pages) != nil }
    func add(to book: Book, _ pages: Taken) {
        guard let number = number(pages) else { return }
        books.change(book.id, parts: (book.parts ?? []) + [Book.Part(title: new, page: number - 1, count: pages.count ?? 1)])
        (new, page) = ("", "")
    }
}

/// Books of the user's own that are files.
extension Books {
    /// The pages of a book that came as a file; nothing where only its name is here, as after a restore from a file with everything.
    func pages(of book: Book) -> Taken? { book.file.flatMap { file in Originals.shared.all.first { $0.id == file } } }

    /// A PDF becomes a book of its own; the same file again is the book that is there. `moves`: the file was put here for the app alone.
    @discardableResult func add(pdf url: URL, moves: Bool = false) async throws -> Book {
        let pages = try await Originals.shared.take(book: url, moves: moves)
        if let own = all.first(where: { $0.file == pages.id }) { return own }
        put(Book(id: "own-" + Pieces.newID(), title: pages.title, file: pages.id))
        let new = all[0]
        await find(in: new.id)
        return self[new.id] ?? new
    }

    /// Looks for the title of the file and for its pieces.
    func find(in id: String) async {
        guard let book = self[id], let pages = pages(of: book), let url = Originals.shared.url(of: pages), !asked.contains(id) else { return }
        asked.insert(id)
        defer { asked.remove(id) }
        let began = Date()
        let (title, parts) = await Task.detached(priority: .userInitiated) { () -> (String?, [Book.Part]) in
            guard let document = PDFDocument(url: url) else { return (nil, []) }
            var file = BookFile(document)
            return (file.title(), file.parts(known: BookTable.shared.books.map(\.lines)))
        }.value
        guard var book = self[id] else { return }
        // A title that the user typed stays.
        if book.title == pages.title, let title { book.title = title }
        book.parts = parts
        put(book)
        log.notice("book \(id, privacy: .public), “\(book.title, privacy: .public)”: \(pages.count ?? 0) pages, \(parts.count) pieces found in \(Int(1000 * Date().timeIntervalSince(began))) ms")
    }

    /// Another title, or other pieces.
    func change(_ id: String, title: String? = nil, parts: [Book.Part]? = nil) {
        guard var book = self[id] else { return }
        if let title, !title.isEmpty { book.title = title }
        if let parts {
            // By their pages, and none goes on into the next one.
            let sorted = parts.enumerated().sorted { ($0.element.page, $0.offset) < ($1.element.page, $1.offset) }.map(\.element), end = pages(of: book)?.count ?? 0
            book.parts = sorted.map { part in
                var part = part
                part.count = max(1, min(part.count, (sorted.first { $0.page > part.page }?.page ?? end) - part.page))
                return part
            }
        }
        put(book)
    }

    /// Books that were put into the app's folder from the Mac.
    func takeIncoming(_ folder: URL = .documentsDirectory) async {
        // The start of the app and "My books" may both ask: one after the other, and to the end whatever page is gone.
        let before = incoming, own = Task {
            await before?.value
            let files = Self.incoming(in: folder)
            if !files.isEmpty { UserDefaults.standard.set(true, forKey: Self.halfway) }
            for url in files {
                do { try await add(pdf: url, moves: true) } catch { log.error("book \(url.lastPathComponent, privacy: .public) not taken in: \(error, privacy: .public)") }
            }
            // One of an earlier time, where the app was ended while it looked for the pieces.
            for book in all where book.file != nil && book.parts == nil { await find(in: book.id) }
            UserDefaults.standard.removeObject(forKey: Self.halfway)
        }
        incoming = own
        await own.value
    }
    /// As the app comes to the front: they are there before "My books" opens. Without one nothing is read: the list and the table take a second.
    static func takeIncoming(_ folder: URL = .documentsDirectory) async {
        // Taken away first: a book that ends the app is tried once more, and not at every start.
        let isHalfway = UserDefaults.standard.bool(forKey: halfway)
        UserDefaults.standard.removeObject(forKey: halfway)
        guard await Task.detached(priority: .utility, operation: {
            guard isHalfway || !incoming(in: folder).isEmpty else { return false }
            _ = (PieceList.shared, BookTable.shared)
            return true
        }).value else { return }
        await shared.takeIncoming(folder)
    }
    /// Set while books are taken in: what is broken off goes on at the next start.
    static let halfway = "takesBooksIn"
    nonisolated private static func incoming(in folder: URL) -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension.lowercased() == "pdf" }
    }

    func removeWithFile(_ id: String) {
        if let pages = self[id].flatMap(pages) { Originals.shared.delete(pages) }
        remove(id)
    }
}
