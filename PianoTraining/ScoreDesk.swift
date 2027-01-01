import PhotosUI
import SwiftUI

/// What lies open over the page of a piece for its scores, and what comes in there.
@MainActor @Observable
final class ScoreDesk {
    var finder: ScorePlace?
    var pages: Taken?
    var printed: PrintJob?
    var showsCamera = false
    var showsFiles = false
    var photos: [PhotosPickerItem] = []
    var problem: String?
    /// The score that is asked about before it goes.
    var leaving: String?
    let archive = ArchiveSearch()

    /// Out of the photo library, in their order; one that cannot be opened is left out.
    func take(photos: [() async -> Data?], for piece: ScorePiece) async {
        var pictures: [UIImage] = []
        for one in photos { if let data = await one(), let picture = UIImage(data: data) { pictures.append(picture) } }
        take(pictures, from: "Photos", for: piece)
    }

    /// The pages of a book, each picture as sharp as a print needs it.
    func take(_ pictures: [UIImage], from place: String, for piece: ScorePiece) {
        showsCamera = false
        do { pages = try Originals.shared.take(pictures: pictures.map { PhotoReader.upright($0, most: 3500) }, from: place, for: piece) } catch {
            log.error("\(pictures.count) pictures for \(piece.title) not taken in: \(error)")
            problem = "The pictures cannot be opened."
        }
    }

    /// `done`: notes came in, ready in Pieces.
    func take(_ file: Result<URL, any Error>, for piece: ScorePiece, done: (Work) -> Void) {
        switch file {
        case .success(let file): take(file, for: piece, done: done)
        case .failure(let error): problem = error.localizedDescription
        }
    }
    private func take(_ file: URL, for piece: ScorePiece, done: (Work) -> Void) {
        let secured = file.startAccessingSecurityScopedResource()
        defer { if secured { file.stopAccessingSecurityScopedResource() } }
        var data = Data()
        do {
            data = try Data(contentsOf: file)
            if let picture = UIImage(data: data) { return take([picture], from: "Files", for: piece) }
            if data.prefix(1024).range(of: Data("%PDF-".utf8)) != nil { return pages = try Originals.shared.take(pages: data, file.lastPathComponent, from: "Files", for: piece) }
            done(try Originals.shared.take(notes: data, file.lastPathComponent, from: "Files", for: piece))
        } catch {
            log.error("file for \(piece.title) not taken in: \(file.lastPathComponent), \(data.count) bytes\(data.isEmpty ? "" : ", kept as " + log.keep(data, file.lastPathComponent)): \(error)")
            problem = "\(file.lastPathComponent): \((error as? Sheet.Unfit)?.description ?? error.localizedDescription)"
        }
    }

    /// A ready score becomes a piece.
    func open(_ ready: (entry: Pieces.Shelf.Entry, shelf: Pieces.Shelf)) -> Work? {
        do { return try Pieces.shared.open(ready.entry, of: ready.shelf) } catch {
            log.error("\(ready.entry.title): \(error)")
            problem = "“\(ready.entry.title)” cannot be shown."
            return nil
        }
    }
}

/// The scores of a piece as its page lists them: what is there, which notes are in use, and what the app takes for the best.
@MainActor struct ScoreList {
    let desk: ScoreDesk
    let piece: ScorePiece
    /// The piece of the list, and whether the scores are with its parts.
    var listed: ListedPiece?
    var hasParts = false
    /// The notes that the user's own list names.
    let own: String?
    /// These notes are used from now on.
    let use: (String) -> Void
    private var pieces: Pieces { .shared }
    private var originals: Originals { .shared }

    init(desk: ScoreDesk, piece: ScorePiece, listed: ListedPiece? = nil, hasParts: Bool = false, own: String?, use: @escaping (String) -> Void) { (self.desk, self.piece, self.listed, self.hasParts, self.own, self.use) = (desk, piece, listed, hasParts, own, use) }

    var ready: (entry: Pieces.Shelf.Entry, shelf: Pieces.Shelf)? { listed.flatMap(pieces.score) }
    var readyID: String? { ready.map { $0.shelf.id.lowercased() + "-" + $0.entry.id } }
    var readyDetail: String { ready.map { $0.shelf.id == "Own" ? "“\($0.entry.title)” of your own scores" : $0.entry.source ?? "a free file" } ?? "" }
    /// The piece in Pieces that is in use; nothing where that is the ready score, which nobody opened yet.
    var used: String? { originals.use(of: piece, own) }
    var usesReady: Bool { used == nil || used == readyID }
    var all: [Taken] { originals.of(piece) + originals.earlier(piece, own) }

    var archived: String {
        switch desk.archive.state {
        case .asking: "Scans from libraries, free. Searching"
        case .found: desk.archive.count == 0 ? "Scans from libraries, free. Nothing with this title; other words can be tried" : "\(counted(desk.archive.count ?? 0, "scan")) from libraries, free"
        case .failed: "Scans from libraries, free. It did not answer"
        }
    }

    func detail(_ one: Taken) -> String {
        [one.place, one.name, one.count.map { counted($0, "page") } ?? "", one.work.flatMap { pieces[$0] }.map { counted($0.sheet.bars.count, "bar") } ?? "", one.added.formatted(date: .abbreviated, time: .shortened)].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// What the app takes for the best, and what each kind of file is good for.
    var advice: String {
        let best = ready != nil ? "The app's pick is the score that is in the app: it needs no download, plays and prints."
            : hasParts ? "The app's pick: the scores that are with its parts above."
            : piece.page != nil ? "The app's pick is IMSLP, an urtext edition there: it aims to print what the composer wrote, without additions by an editor, and old complete editions are free."
            : !(piece.museScore ?? "").isEmpty ? "The app's pick is MuseScore: a version there was found to fit."
            : "The app knows no score of it for certain; the searches look by its name."
        return best + " All others can be taken as well.\n\nPDF is for printing: the pages come out as they were published. MusicXML is for playing, practising and correcting in the app: it holds the notes themselves. The app can also read the notes from a PDF or a picture, with mistakes that you correct."
    }

    /// The pages of the notes in use, else those that came last.
    var original: Taken? { used.flatMap { pieces[$0] }.flatMap(originals.pages) ?? all.first { $0.kind == .pages } }

    func printOut() {
        if let there = used.flatMap({ pieces[$0] }) { return desk.printed = PrintJob(there) }
        guard let (entry, shelf) = ready else { return desk.problem = "The score is not in this copy of the app." }
        log.notice("print \(entry.id, privacy: .public) of \(shelf.id, privacy: .public)")
        desk.printed = PrintJob(entry, of: shelf)
    }

    /// The ready score is used.
    func chooseReady() { if let ready, let work = desk.open(ready) { choose(work.id) } }
    /// These notes are used: by the list of the user's own, and wherever the piece is asked for by its number.
    func choose(_ work: String) {
        use(work)
        if let id = piece.id { originals.use(work, for: id) }
    }
}

/// The piece whose scores are shown over the page of its notes.
@MainActor struct ScoreOwner {
    let piece: Work

    /// The piece on the page Repertoire that these notes belong to.
    var belongs: String? {
        Repertoire.shared.all.first { $0.work == piece.id }?.id ?? Originals.shared.all.first { $0.work == piece.id }?.piece
            ?? (piece.id.hasPrefix("repertoire-") ? String(piece.id.dropFirst(11)) : nil)
    }
    var listed: ListedPiece? { belongs.flatMap { Repertoire.shared.list[$0] } }
    /// As the list has its name, else as the notes have it.
    var asked: ScorePiece {
        let list = Repertoire.shared.list, listed = listed, title = listed?.title ?? piece.sheet.title, composer = listed.map(list.composer) ?? piece.sheet.composer
        return ScorePiece(id: belongs, title: title, composer: composer, page: listed?.page ?? list.page(title: title, composer: composer), museScore: listed?.museScore)
    }
    /// The notes that are in use.
    var own: String { belongs.flatMap { Repertoire.shared[$0]?.work } ?? piece.id }

    /// The notes that were tapped, or the ready score of the list; nothing, and a word on the page, where there is none.
    func open(_ id: String?, on desk: ScoreDesk) -> Work? {
        if let there = id.flatMap({ Pieces.shared[$0] }) { return there }
        guard let ready = listed.flatMap(Pieces.shared.score) else { desk.problem = "The score is not in this copy of the app."; return nil }
        return desk.open(ready)
    }

    func use(_ work: String) {
        guard let id = belongs, var own = Repertoire.shared[id] else { return }
        own.work = work
        Repertoire.shared.put(own)
    }
}
