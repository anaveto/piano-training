import Observation
import PDFKit
import UIKit

/// A piece whose scores are looked for and kept: of the list, of the user's own list, or one that is only in Learn a piece.
struct ScorePiece: Hashable {
    /// Its number on the page Repertoire, nothing where it has none.
    var id: String?
    var title: String, composer: String
    /// Its page at IMSLP, and the version at MuseScore that fits.
    var page: String?, museScore: String?
}

/// A score that came in: pages as they were published, a file with notes, or the notes that the app read from pages. None takes the place of another.
struct Taken: Codable, Identifiable, Hashable {
    enum Kind: String, Codable { case pages, file, reading }
    var id = String(UUID().uuidString.prefix(8)).lowercased()
    var kind: Kind
    var piece: String?, title: String, composer: String
    /// Where it is from, and what the file was called there.
    var place: String, name: String
    var added = Date()
    /// Of pages: how many there are, and those that are the piece; nothing as long as nobody chose.
    var count: Int?, chosen: [Int]?
    /// The piece in Pieces that has the notes.
    var work: String?
    /// The pages that the notes were read from.
    var from: String?
    /// The pages are a book of the user's own (Books.swift).
    var isBook: Bool?
}

/// All scores that came in, one file each beside a list of them.
@MainActor @Observable
final class Originals {
    /// The checks set another folder.
    static var shared = Originals()

    private(set) var all: [Taken] = []
    /// The notes that a piece is worked on with, by its number, where the user's own list does not say it.
    private var uses: [String: String] = [:]
    @ObservationIgnored private let folder: URL
    private var file: URL { folder.appending(path: "originals.json") }
    private struct Saved: Codable { var version = 1, all: [Taken], uses: [String: String] }

    init(_ folder: URL = .applicationSupportDirectory.appending(path: "originals")) {
        self.folder = folder
        guard let saved = Kept.read(Saved.self, folder.appending(path: "originals.json"), "the list of your scores") else { return }
        (all, uses) = (saved.all, saved.uses)
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Kept.write(JSONEncoder().encode(Saved(all: all, uses: uses)), to: file)
        } catch { log.error("list of scores not written: \(error)") }
    }

    // MARK: What comes in

    /// Pages stay as they came, to the byte.
    func take(pages data: Data, _ name: String, from place: String, for piece: ScorePiece) throws -> Taken {
        guard let own = PDFDocument(data: data), own.pageCount > 0, !own.isLocked else { throw Sheet.Unfit("the pages cannot be opened") }
        // The same file again is the one that is there.
        if let same = of(piece).first(where: { $0.kind == .pages && $0.count == own.pageCount && url(of: $0).flatMap { try? Data(contentsOf: $0) } == data }) { return same }
        let new = Taken(kind: .pages, piece: piece.id, title: piece.title, composer: piece.composer, place: place, name: name, count: own.pageCount)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: folder.appending(path: new.id + ".pdf"), options: .atomic)
        log.notice("score of \(piece.id ?? piece.title): \(own.pageCount) pages from \(place), \(name), \(data.count) bytes, kept as \(new.id)")
        all.insert(new, at: 0)
        save()
        return new
    }

    /// A whole book, however large: it is copied from file to file and never read as a whole. The same file again is the one that is there.
    func take(book url: URL, moves: Bool) async throws -> Taken {
        let (folder, books) = (folder, all.filter { $0.isBook == true }), id = String(UUID().uuidString.prefix(8)).lowercased(), place = folder.appending(path: id + ".pdf")
        let (same, count) = try await Task.detached(priority: .userInitiated) { () -> (Taken?, Int) in
            guard let own = PDFDocument(url: url), own.pageCount > 0, !own.isLocked else { throw Sheet.Unfit("the pages cannot be opened") }
            if let same = books.first(where: { $0.count == own.pageCount && FileManager.default.contentsEqual(atPath: folder.appending(path: $0.id + ".pdf").path, andPath: url.path) }) {
                if moves { try FileManager.default.removeItem(at: url) }
                return (same, own.pageCount)
            }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if moves { try FileManager.default.moveItem(at: url, to: place) } else { try FileManager.default.copyItem(at: url, to: place) }
            return (nil, own.pageCount)
        }.value
        if let same { return same }
        let title = url.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "_", with: " ")
        let new = Taken(id: id, kind: .pages, piece: nil, title: title, composer: "", place: "Files", name: url.lastPathComponent, count: count, isBook: true)
        log.notice("book \(url.lastPathComponent, privacy: .public): \(count) pages, kept as \(id)")
        all.insert(new, at: 0)
        save()
        return new
    }

    /// Pictures become pages, each as large as a sheet of paper.
    func take(pictures: [UIImage], from place: String, for piece: ScorePiece) throws -> Taken {
        guard let data = Self.pages(pictures).dataRepresentation() else { throw Sheet.Unfit("the pictures cannot be opened") }
        return try take(pages: data, counted(pictures.count, "picture"), from: place, for: piece)
    }

    /// A file with notes becomes a piece, and stays beside it.
    func take(notes data: Data, _ name: String, from place: String, for piece: ScorePiece) throws -> Work {
        var sheet = try Sheet(file: data)
        if piece.id != nil || sheet.title.isEmpty { (sheet.title, sheet.composer) = (piece.title, piece.composer) }
        let work = Work(id: Pieces.newID(), sheet: sheet, source: .file)
        Pieces.shared.save(work)
        Pieces.shared.keep(data, "musicxml", of: work.id)
        log.notice("score of \(piece.id ?? piece.title): notes from \(place), \(name), \(data.count) bytes, \(sheet.bars.count) bars, as \(work.id)")
        add(work, Taken(kind: .file, piece: piece.id, title: piece.title, composer: piece.composer, place: place, name: name, work: work.id))
        return work
    }

    /// The app read these notes from pages.
    func read(_ work: Work, from pages: Taken) {
        add(work, Taken(kind: .reading, piece: pages.piece, title: pages.title, composer: pages.composer, place: pages.place, name: pages.name, chosen: pages.isBook == true ? pages.chosen : nil, work: work.id, from: pages.id))
    }

    private func add(_ work: Work, _ new: Taken) {
        all.removeAll { $0.work == work.id }
        all.insert(new, at: 0)
        if let piece = new.piece { uses[piece] = work.id }
        save()
    }

    func choose(_ pages: [Int]?, of taken: Taken) {
        guard let place = all.firstIndex(where: { $0.id == taken.id }), all[place].chosen != pages else { return }
        all[place].chosen = pages
        save()
    }

    func delete(_ taken: Taken) {
        log.notice("score \(taken.id) of \(taken.piece ?? taken.title) deleted: \(taken.kind.rawValue) from \(taken.place)")
        all.removeAll { $0.id == taken.id }
        if taken.kind == .pages { try? FileManager.default.removeItem(at: folder.appending(path: taken.id + ".pdf")) }
        if let work = taken.work {
            uses = uses.filter { $0.value != work }
            Pieces.shared.delete(work)
        }
        save()
    }

    // MARK: What there is

    /// The scores of a piece, the newest first. One that was taken off the list and added again finds them by its name.
    func of(_ piece: ScorePiece) -> [Taken] {
        let name = Self.name(piece.title, piece.composer)
        return all.filter { one in
            one.isBook != true &&
            (one.piece != nil && one.piece == piece.id || !name.isEmpty && Self.name(one.title, one.composer) == name) && (one.kind == .pages || one.work.map { Pieces.shared[$0] != nil } ?? false)
        }
    }
    private static func name(_ title: String, _ composer: String) -> String { title.isEmpty ? "" : (PieceList.split(title) + ["/"] + PieceList.split(composer)).joined(separator: " ") }

    /// Notes from before scores were kept, by their name or as the user's own list has them, and the pictures of the pages that they were read from.
    func earlier(_ piece: ScorePiece, _ own: String?) -> [Taken] {
        let name = Self.name(piece.title, piece.composer)
        return Pieces.shared.listed.filter { work in work.source != .own && (work.id == own || !name.isEmpty && Self.name(work.sheet.title, work.sheet.composer) == name) && !all.contains { $0.work == work.id } }.flatMap { work -> [Taken] in
            let isRead = work.source == .picture, place = isRead ? "Pages" : work.source == .hand ? "Written by hand" : "File"
            return [Taken(id: "work-" + work.id, kind: isRead ? .reading : .file, piece: piece.id, title: piece.title, composer: piece.composer, place: place, name: "", added: work.added, work: work.id)] + [pictured(work)].compactMap { $0 }
        }
    }

    /// The pages that a piece was read from: the file as it came, or the picture that was kept of it.
    func pages(of work: Work) -> Taken? {
        guard let own = all.first(where: { $0.work == work.id }), var pages = all.first(where: { $0.id == own.from }) else { return pictured(work) }
        // Of a book those of the piece.
        if pages.isBook == true { (pages.title, pages.chosen) = (own.title, own.chosen) }
        return pages
    }
    /// The notes that were read before from these pages, by the name of the piece on them.
    func reading(of pages: Taken, _ name: String) -> Work? { all.first { $0.kind == .reading && $0.from == pages.id && $0.name == name }.flatMap(\.work).flatMap { Pieces.shared[$0] } }
    private func pictured(_ work: Work) -> Taken? {
        guard work.source == .picture, FileManager.default.fileExists(atPath: Pieces.shared.picture(work.id).path) else { return nil }
        return Taken(id: "picture-" + work.id, kind: .pages, piece: nil, title: work.sheet.title, composer: work.sheet.composer, place: "Pages", name: "as the app kept them", added: work.added, work: nil)
    }

    /// Pages that belong to no piece, and of which none was made.
    var loose: [Taken] { all.filter { one in one.kind == .pages && one.piece == nil && one.isBook != true && !all.contains { $0.from == one.id && $0.work.map { Pieces.shared[$0] != nil } ?? false } } }

    /// The notes in use: as the user's own list has it, as it was chosen here, or the newest.
    func use(of piece: ScorePiece, _ own: String?) -> String? {
        [own, piece.id.flatMap { uses[$0] }].compactMap { $0 }.first { Pieces.shared[$0] != nil } ?? (of(piece) + earlier(piece, nil)).lazy.compactMap(\.work).first
    }
    func use(_ work: String, for piece: String) { uses[piece] = work; save() }

    /// The pages as a file.
    func url(of taken: Taken) -> URL? {
        guard taken.kind == .pages else { return nil }
        guard taken.id.hasPrefix("picture-") else { return folder.appending(path: taken.id + ".pdf") }
        let made = URL.cachesDirectory.appending(path: taken.id + ".pdf")
        if FileManager.default.fileExists(atPath: made.path) { return made }
        guard let picture = UIImage(contentsOfFile: Pieces.shared.picture(String(taken.id.dropFirst(8))).path), let data = Self.pages(Self.parted(picture)).dataRepresentation() else { return nil }
        do { try data.write(to: made, options: .atomic) } catch { log.error("pages of \(taken.id) not made: \(error)"); return nil }
        return made
    }

    /// The pages of a picture that holds them one below the other, all of one height (PhotoReader.joined).
    static func parted(_ picture: UIImage) -> [UIImage] {
        guard let image = picture.cgImage else { return [picture] }
        let count = Int((Double(image.height) / Double(image.width) / 1.4).rounded())
        guard count > 1 else { return [picture] }
        return (0..<count).compactMap { image.cropping(to: CGRect(x: 0, y: image.height * $0 / count, width: image.width, height: image.height * ($0 + 1) / count - image.height * $0 / count)) }.map { UIImage(cgImage: $0) }
    }

    /// Each picture on a page as high or as wide as A4.
    static func pages(_ pictures: [UIImage]) -> PDFDocument {
        let out = PDFDocument()
        for picture in pictures {
            let scale = 842 / max(picture.size.width, picture.size.height, 1), box = CGRect(x: 0, y: 0, width: picture.size.width * scale, height: picture.size.height * scale)
            if let page = PDFPage(image: picture, options: [.mediaBox: box, .compressionQuality: 0.85]) { out.insert(page, at: out.pageCount) }
        }
        return out
    }
}
