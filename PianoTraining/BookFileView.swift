import PDFKit
import SwiftUI

/// A book of the user's own as a PDF: its pieces by their titles, each opens on its pages, to be read, played and printed.
struct BookFilePage: View {
    let player: Player
    let statistics: Statistics
    let course: Course
    let book: Book, pages: Taken
    let remove: () -> Void
    @State private var books = Books.shared
    @State private var text = ""
    /// The pages that lie open.
    @State private var open: Taken?
    /// The notes of a piece that were opened from its pages.
    @State private var work: String?
    @State private var title = ""
    /// Another piece, as it is typed.
    @State private var new = ""
    @State private var page = ""
    @State private var isLeaving = false

    private var parts: [Book.Part] { book.parts ?? [] }
    /// The typed page, if the file has it.
    private var number: Int? { Int(page).flatMap { $0 > 0 && $0 <= pages.count ?? 0 ? $0 : nil } }
    private var found: [Book.Part] { text.isEmpty ? parts : parts.filter { $0.title.localizedStandardContains(text) } }

    var body: some View {
        PaperList {
            if text.isEmpty {
                Section {
                    TextField("Title of the book", text: $title).font(.title2.bold()).onSubmit { books.change(book.id, title: title.trimmingCharacters(in: .whitespaces)) }
                    Button("Open the book, \(counted(pages.count ?? 0, "page"))", systemImage: "book") { show("", 0, pages.count ?? 0) }
                }
            }
            if books.asked.contains(book.id) { Section { HStack { Text("Looking for its pieces…"); Spacer(); ProgressView() }.foregroundStyle(.secondary) } }
            if !found.isEmpty {
                Section(counted(found.count, "piece")) {
                    ForEach(found, id: \.self) { part in row(part).swipeActions { Button("Take out") { books.change(book.id, parts: parts.filter { $0 != part }) }.tint(.badText) } }
                }
            } else if !text.isEmpty { Text("Nothing found.").foregroundStyle(.secondary) }
            if text.isEmpty {
                Section {
                    HStack(spacing: 12) {
                        TextField("Title", text: $new)
                        // With the number pad the first tap on a button only closes the keyboard.
                        TextField("Page", text: $page).keyboardType(.numbersAndPunctuation).frame(width: 80)
                        Button("Add", action: add).disabled(new.isEmpty || number == nil)
                    }
                } header: { Text("Another piece") } footer: { Text(about) }
                Section { Button("Remove this book", role: .destructive) { isLeaving = true }.foregroundStyle(.badText) }
            }
        }
        .font(.title3)
        .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: "Title of a piece")
        .autocorrectionDisabled()
        .onPaper()
        .navigationTitle(book.name)
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Remove “\(book.name)”?", isPresented: $isLeaving, titleVisibility: .visible) { Button("Remove", role: .destructive, action: remove) } message: { Text("Its file goes with it. Notes that were read from it stay.") }
        .fullScreenCover(item: $open) { own in
            NavigationStack {
                ScorePages(taken: own, player: player, close: { open = nil }) { read in
                    open = nil
                    // The pages above have to be gone first.
                    Task { try? await Task.sleep(for: .seconds(0.6)); work = read.id }
                }
            }
        }
        .navigationDestination(item: $work) { Same(PieceView(player: player, statistics: statistics, course: course, id: $0)) }
        .onChange(of: book.title, initial: true) { title = book.title }
        // A book that came with a file of everything, or before its pieces were looked for.
        .task { if book.parts == nil { await books.find(in: book.id) } }
    }

    private var about: String {
        (parts.isEmpty && !books.asked.contains(book.id) ? "The file does not say what is in it. Add its pieces by title and page. " : "") + "The page is counted from the first page of the file."
    }

    private func row(_ part: Book.Part) -> some View {
        let last = part.page + part.count, numbers = part.count > 1 ? "\(part.page + 1)–\(last)" : "\(last)"
        return Button { show(part.title, part.page, part.count) } label: {
            HStack {
                Text(part.title).foregroundStyle(.primary)
                Spacer()
                Text(numbers).foregroundStyle(.secondary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func show(_ name: String, _ first: Int, _ count: Int) {
        var own = pages
        (own.title, own.chosen) = (name.isEmpty ? book.name : name, Array(first..<max(first + 1, first + count)))
        log.notice("book \(book.id, privacy: .public) open at page \(first + 1), \(count)")
        open = own
    }

    private func add() {
        guard let number else { return }
        books.change(book.id, parts: parts + [Book.Part(title: new, page: number - 1, count: pages.count ?? 1)])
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
