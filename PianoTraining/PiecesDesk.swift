import PDFKit
import SwiftUI

/// What lies open over the page of the pieces, what comes in there, and what its rows say and do (PiecesView.swift).
@MainActor @Observable final class PiecesDesk {
    let course: Course
    private var pieces: Pieces { .shared }
    private var originals: Originals { .shared }
    private var settings: Settings { Store.shared.settings }

    /// How often a new exercise was begun at once.
    private(set) var calls = 0
    var showsFiles = false
    var shelf: Pieces.Shelf?
    var showsCamera = false
    var showsChords = false
    var draft: Draft?
    /// Pages from a file, to print or to read.
    var pages: Taken?
    /// A piece that opens by itself.
    var opened: String?
    var problem: String?
    var leaving: String?
    /// A picture of which all bars are wanted, or only some; and the exercise that was made of these.
    var page: BarSource?
    private(set) var made: String?

    init(_ course: Course) { self.course = course }

    // MARK: What stands there

    /// Every passage had its turn today.
    private var isDone: Bool { !course.own.isEmpty && !course.own.contains(where: course.hasWork) }
    var isEmpty: Bool { course.own.isEmpty || isDone }
    var note: String? { isDone ? "Everything rests until tomorrow." : nil }
    var isCovered: Bool { draft != nil || page != nil || pages != nil || shelf != nil || showsFiles || showsCamera || showsChords }

    var help: String { made.map { "“\($0)” is kept in Scales and exercises, under “Your exercises”." } ?? "Add a piece and mark the bars that go wrong: you practise them here, and in Automatic practice, in every key." }
    var hasCourse: Bool { !course.own.isEmpty }
    /// None of them comes in the training, but they can be switched on.
    var hasPassages: Bool { pieces.listed.contains { !$0.excerpts.isEmpty } }

    func about(_ piece: Work) -> String { [piece.sheet.composer, piece.sheet.key(at: 0).name, counted(piece.sheet.bars.count, "bar")].filter { !$0.isEmpty }.joined(separator: " · ") }
    func weak(_ piece: Work) -> String? { piece.weak.isEmpty ? nil : "\(piece.weak.reduce(0) { $0 + $1.count }) weak" }
    func about(_ one: Taken) -> String { [one.place, one.count.map { counted($0, "page") } ?? "", one.added.formatted(date: .abbreviated, time: .omitted)].filter { !$0.isEmpty }.joined(separator: " · ") }

    func about(_ excerpt: Excerpt, of piece: Work) -> String {
        let items = pieces.items(of: excerpt, piece).filter(settings.playing.takes), known = items.filter { course[$0].stage == .known }.count, clean = course.pace(of: excerpt.id)
        let keys = Set(pieces.items(of: excerpt, piece).compactMap { Int($0.split(separator: ":").last!) }).count
        return "\(known) of \(items.count) known · \(clean == 0 ? "not clean yet" : "clean at \(Int((clean * 100).rounded()))% of the tempo")" + (keys == 15 ? "" : keys == 0 ? " · off the keyboard" : " · in \(keys) of 15 keys: the others would leave the keyboard")
    }

    // MARK: What is done with it

    func turn(_ excerpt: Excerpt, of piece: Work, _ on: Bool) {
        var piece = piece
        if let index = piece.excerpts.firstIndex(where: { $0.id == excerpt.id }) { piece.excerpts[index].isOn = on }
        pieces.save(piece)
        course.adopt(settings)
    }

    func delete(_ excerpt: Excerpt, of piece: Work) {
        var piece = piece
        piece.excerpts.removeAll { $0.id == excerpt.id }
        pieces.save(piece)
        course.forget(passages: [excerpt.id + ":"])
        course.adopt(settings)
    }

    func delete(_ piece: Work) {
        pieces.delete(piece.id)
        Takes.shared.forget(piece.id)
        course.forget(passages: [piece.id + "/"])
        course.adopt(settings)
    }

    /// The page is there, again too.
    func appear() {
        course.adopt(settings)
        course.focus(on: nil)
        if draft == nil, page == nil, let left = Draft.kept, left.work.isExercise != true { draft = left }
        Inbox.shared.isOpen = true
    }
    /// What lay above it has gone: a piece may be new, or another one.
    func adopt() { course.adopt(settings) }

    func write() {
        var sheet = Sheet()
        sheet.bars = [Sheet.Bar(clefs: [.treble, .bass], time: Sheet.Time(), sharps: 0)]
        draft = Draft(Work(id: Pieces.newID(), sheet: sheet, source: .hand), isNew: true)
    }

    func open(_ entry: Pieces.Shelf.Entry, of shelf: Pieces.Shelf) {
        do { _ = try pieces.open(entry, of: shelf) } catch {
            log.error("\(entry.title, privacy: .public): \(error, privacy: .public)")
            problem = "“\(entry.title)” cannot be shown."
        }
        // An exercise that is practised in every key at once is there to be started.
        if entry.whole == true { course.adopt(settings) }
    }

    // MARK: What comes in

    func take(_ result: Result<URL, any Error>) {
        do { take(try result.get()) } catch {
            log.error("file not opened: \(error)")
            problem = "The file was not opened: \(error.localizedDescription)"
        }
    }

    /// From another app.
    func takeInbox() {
        guard let file = Inbox.shared.file else { return }
        Inbox.shared.file = nil
        take(file)
    }

    /// From the photo library.
    func take(photo: () async throws -> Data?) async {
        do {
            guard let data = try await photo(), let picture = UIImage(data: data) else { throw CocoaError(.fileReadCorruptFile) }
            read(picture)
        } catch { problem = "The picture was not opened: \(error.localizedDescription)" }
    }

    /// A file from Files or from another app: a score or a picture.
    private func take(_ url: URL) {
        let secured = url.startAccessingSecurityScopedResource()
        defer {
            if secured { url.stopAccessingSecurityScopedResource() }
            // The system's copy of a file that another app handed over.
            if url.deletingLastPathComponent().lastPathComponent == "Inbox" { try? FileManager.default.removeItem(at: url) }
        }
        var data = Data()
        do {
            data = try Data(contentsOf: url)
            if let picture = UIImage(data: data) {
                log.notice("file taken in: \(url.lastPathComponent), \(data.count) bytes, a picture of \(Int(picture.size.width)) x \(Int(picture.size.height))")
                return read(picture)
            }
            // One that is damaged does not open: the words say so, and not that it is no music.
            let pdf = PDFDocument(data: data)
            if pdf != nil || url.pathExtension.lowercased() == "pdf" {
                log.notice("file taken in: \(url.lastPathComponent), \(data.count) bytes, a PDF of \(pdf?.pageCount ?? 0) pages")
                return pages = try originals.take(pages: data, url.lastPathComponent, from: "Files", for: ScorePiece(title: url.deletingPathExtension().lastPathComponent, composer: ""))
            }
            _ = try originals.take(notes: data, url.lastPathComponent, from: "Files", for: ScorePiece(title: url.deletingPathExtension().lastPathComponent, composer: ""))
        } catch {
            log.error("file not taken in: \(url.lastPathComponent), \(data.count) bytes\(data.isEmpty ? "" : ", kept as " + log.keep(data, url.lastPathComponent)): \(error)")
            problem = "\(url.lastPathComponent): \((error as? Sheet.Unfit)?.description ?? error.localizedDescription)"
        }
    }

    /// The picture, with the choice of all of it or only some of its bars.
    func read(_ picture: UIImage) {
        showsCamera = false
        guard PhotoReader.isThere else { return problem = "This copy of the app has no reader of pictures." }
        page = .picture(picture)
    }

    /// The notes that were read from the pages.
    func done(_ read: Work) {
        pages = nil
        // Notes that came out of the file are there to be played; the pages above have to be gone first.
        if read.source == .file { Task { try? await Clock.wait(0.6); opened = read.id } }
    }

    func keep(_ work: Work, _ starts: Bool) {
        course.adopt(settings)
        guard work.isExercise == true else { return }
        made = work.title
        guard starts, let own = work.excerpts.first else { return }
        course.focus(on: own.id)
        // The page above has to be gone first.
        Task {
            try? await Clock.wait(0.6)
            calls += 1
        }
    }
}

/// A file that another app handed over.
@MainActor @Observable
final class Inbox {
    static let shared = Inbox()
    var file: URL?
    /// The list of pieces is there and takes it.
    @ObservationIgnored var isOpen = false
}

extension Pieces.Shelf {
    struct Part: Identifiable { let heading: String?, entries: [Entry]; var id: String? { heading } }

    /// What a search leaves of it, in the order of the file: the user's own scores in one list, the others below their headings.
    func parts(_ search: String) -> [Part] {
        let found = search.isEmpty ? entries : entries.filter { ($0.title + " " + $0.composer + " " + $0.heading).localizedStandardContains(search) }
        return id == "Own" ? [Part(heading: nil, entries: found)] : headings.filter { name in found.contains { $0.heading == name } }.map { name in Part(heading: name, entries: found.filter { $0.heading == name }) }
    }
    /// The composer beside the title, where the heading above does not say it.
    func beside(_ entry: Entry) -> String { id == "Own" || entry.group != nil ? entry.composer : "" }
}
