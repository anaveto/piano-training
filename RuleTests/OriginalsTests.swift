import Foundation
import PDFKit
import Testing

/// The scores that came in: each stays as it came, none takes the place of another, and what was made of them knows where it is from.
@MainActor struct OriginalsTests {
    private let folder = scratch.appending(path: UUID().uuidString)
    init() {
        begin()
        Scores.none()
        Originals.shared = Originals(folder)
    }

    private var originals: Originals { .shared }
    private let nocturne = ScorePiece(id: "chopin-op9-2", title: "Nocturne, Op. 9 No. 2", composer: "Chopin"), waltz = ScorePiece(title: "Waltz", composer: "Chopin")
    private func isThere(_ taken: Taken) -> Bool { FileManager.default.fileExists(atPath: folder.appending(path: taken.id + ".pdf").path) }

    // MARK: What comes in

    /// They are printed as they were published: not one byte is another.
    @Test func pagesStayAsTheyCame() throws {
        let data = Scores.pages(3), new = try originals.take(pages: data, "Nocturne.pdf", from: "IMSLP", for: nocturne)
        #expect(new.kind == .pages && new.count == 3 && new.chosen == nil && new.piece == "chopin-op9-2" && new.title == nocturne.title && new.composer == "Chopin" && new.place == "IMSLP" && new.name == "Nocturne.pdf")
        #expect(try Data(contentsOf: #require(originals.url(of: new))) == data)
    }

    @Test func allOfItIsThereAfterANewStart() throws {
        let pages = try originals.take(pages: Scores.pages(2), "a.pdf", from: "IMSLP", for: nocturne), notes = try originals.take(notes: Scores.notes(), "b.musicxml", from: "Files", for: nocturne), other = Scores.piece(Scores.twoBars)
        originals.choose([1], of: pages)
        originals.use(other.id, for: "chopin-op9-2")
        let again = Originals(folder)
        #expect(again.all == originals.all && again.all.map(\.kind) == [.file, .pages] && again.all.last?.chosen == [1])
        #expect(again.use(of: nocturne, nil) == other.id && other.id != notes.id)
    }

    /// Loaded twice it stands there once; another file, and the same one for another piece, stand for themselves.
    @Test func theSameFileAgainIsTheOneThatIsThere() throws {
        let data = Scores.pages(3), first = try originals.take(pages: data, "a.pdf", from: "IMSLP", for: nocturne)
        #expect(try originals.take(pages: data, "b.pdf", from: "Files", for: nocturne) == first && originals.all.count == 1)
        #expect(try originals.take(pages: Scores.pages(3, isYellow: true), "a.pdf", from: "IMSLP", for: nocturne).id != first.id)
        #expect(try originals.take(pages: data, "a.pdf", from: "IMSLP", for: waltz).id != first.id && originals.all.count == 3)
    }

    @Test(arguments: [Data(), Data("no pages".utf8)]) func whatHasNoPagesIsNotTaken(_ data: Data) {
        #expect(throws: Sheet.Unfit.self) { try originals.take(pages: data, "a.pdf", from: "Files", for: nocturne) }
        #expect(throws: (any Error).self) { try originals.take(notes: data, "a.musicxml", from: "Files", for: nocturne) }
        #expect(originals.all.isEmpty && Pieces.shared.all.isEmpty)
    }

    /// Each picture is a page, as high or as wide as A4, whatever its points.
    @Test func picturesBecomePages() throws {
        let new = try originals.take(pictures: [Scores.picture(60, 80), Scores.picture(1000, 500)], from: "Camera", for: nocturne), file = try #require(originals.url(of: new).flatMap(PDFDocument.init))
        #expect(new.name == "2 pictures" && new.place == "Camera" && new.count == 2)
        #expect((0..<2).compactMap { file.page(at: $0)?.bounds(for: .mediaBox).size } == [CGSize(width: 631.5, height: 842), CGSize(width: 842, height: 421)])
        #expect(throws: (any Error).self) { try originals.take(pictures: [], from: "Camera", for: nocturne) }
    }

    /// A book is moved where the file was put here for the app alone, and otherwise copied.
    @Test(arguments: [true, false]) func aBookIsMovedOrCopied(_ moves: Bool) async throws {
        let file = try Scores.file(Scores.pages(4), "My_songs.pdf"), same = try Scores.file(Data(contentsOf: file), "again.pdf")
        let book = try await originals.take(book: file, moves: moves)
        #expect(book.isBook == true && book.title == "My songs" && book.name == "My_songs.pdf" && book.count == 4 && isThere(book))
        #expect(FileManager.default.fileExists(atPath: file.path) == !moves)
        #expect(try await originals.take(book: same, moves: moves) == book && originals.all.count == 1)
        #expect(FileManager.default.fileExists(atPath: same.path) == !moves, "the same one again is not left lying there")
    }

    /// The pages of a piece are no book, also where they are the same.
    @Test func aBookIsComparedWithBooks() async throws {
        let data = Scores.pages(4), pages = try originals.take(pages: data, "a.pdf", from: "Files", for: nocturne)
        #expect(try await originals.take(book: Scores.file(data, "a.pdf"), moves: false).id != pages.id)
    }

    /// The piece has its name from where it was looked for; else from the file, where that has one.
    @Test(arguments: [(ScorePiece(id: "chopin-op9-2", title: "Nocturne", composer: "Chopin"), "In the file", "Nocturne", "Chopin"), (ScorePiece(title: "a", composer: ""), "In the file", "In the file", "Somebody"), (ScorePiece(title: "a", composer: "Chopin"), "", "a", "Chopin")])
    func notesBecomeAPiece(_ piece: ScorePiece, _ inside: String, _ title: String, _ composer: String) throws {
        let data = Scores.notes(2, title: inside, composer: "Somebody"), work = try originals.take(notes: data, "a.musicxml", from: "MuseScore", for: piece)
        #expect(work.sheet.title == title && work.sheet.composer == composer && work.source == .file && work.sheet.bars.count == 2)
        #expect(Pieces.shared[work.id] != nil && Pieces.shared.kept(work.id, "musicxml") == data, "the file stays beside it")
        #expect(originals.all.map(\.work) == [work.id] && originals.all.first?.kind == .file && originals.all.first?.place == "MuseScore")
    }

    // MARK: Notes that were read from pages

    @Test func whatWasReadKnowsItsPages() throws {
        let pages = try originals.take(pages: Scores.pages(3), "a.pdf", from: "IMSLP", for: nocturne), work = Scores.piece(Scores.twoBars, source: .picture)
        originals.read(work, from: pages)
        let reading = try #require(originals.all.first)
        #expect(reading.kind == .reading && reading.work == work.id && reading.from == pages.id && reading.place == "IMSLP" && reading.piece == "chopin-op9-2")
        #expect(originals.pages(of: work)?.id == pages.id && originals.reading(of: pages, "a.pdf")?.id == work.id && originals.reading(of: pages, "b.pdf") == nil)
        // Read once more: it stands there once.
        originals.read(work, from: pages)
        #expect(originals.all.count == 2)
        Pieces.shared.delete(work.id)
        #expect(originals.reading(of: pages, "a.pdf") == nil)
    }

    /// Of a book those of the piece, under its name.
    @Test func aPieceOfABookOpensItsOwnPages() async throws {
        var book = try await originals.take(book: Scores.file(Scores.pages(9), "Songs.pdf"), moves: false)
        let work = Scores.piece(Scores.twoBars)
        (book.title, book.chosen) = ("Silent river", [3, 4])
        originals.read(work, from: book)
        #expect(originals.pages(of: work)?.chosen == [3, 4] && originals.pages(of: work)?.title == "Silent river" && originals.all.last?.chosen == nil)
        let whole = try originals.take(pages: Scores.pages(5), "a.pdf", from: "Files", for: nocturne), other = Scores.piece(Scores.twoBars)
        var some = whole
        some.chosen = [1]
        originals.read(other, from: some)
        #expect(originals.pages(of: other)?.chosen == nil, "pages of a piece have a choice of their own")
    }

    @Test func aPieceWithoutPagesHasNone() throws {
        #expect(originals.pages(of: Scores.piece(Scores.twoBars)) == nil)
        #expect(try originals.pages(of: originals.take(notes: Scores.notes(), "a.musicxml", from: "Files", for: nocturne)) == nil)
    }

    // MARK: What goes

    /// The notes that were read from them stay.
    @Test func pagesGoWithTheirFile() throws {
        let pages = try originals.take(pages: Scores.pages(3), "a.pdf", from: "IMSLP", for: nocturne), other = try originals.take(pages: Scores.pages(2), "b.pdf", from: "IMSLP", for: nocturne), work = Scores.piece(Scores.twoBars)
        originals.read(work, from: pages)
        originals.delete(pages)
        #expect(!isThere(pages) && isThere(other) && originals.all.map(\.kind) == [.reading, .pages] && Pieces.shared[work.id] != nil && originals.pages(of: work) == nil)
        #expect(Originals(folder).all == originals.all)
    }

    /// The piece goes with them, and the newest of the others is in use.
    @Test func notesGoWithTheirPiece() throws {
        let first = try originals.take(notes: Scores.notes(2), "a.musicxml", from: "Files", for: nocturne), last = try originals.take(notes: Scores.notes(3), "b.musicxml", from: "Files", for: nocturne)
        #expect(originals.use(of: nocturne, nil) == last.id)
        originals.delete(try #require(originals.all.first))
        #expect(Pieces.shared[last.id] == nil && Pieces.shared[first.id] != nil && originals.use(of: nocturne, nil) == first.id)
    }

    // MARK: What there is

    /// By its number, or by its name however it is written: a piece that was taken off the list and added again finds its scores.
    @Test func theScoresOfAPiece() throws {
        let first = try originals.take(pages: Scores.pages(1), "a.pdf", from: "IMSLP", for: nocturne), last = try originals.take(pages: Scores.pages(2), "b.pdf", from: "IMSLP", for: nocturne)
        _ = try originals.take(pages: Scores.pages(3), "c.pdf", from: "IMSLP", for: waltz)
        #expect(originals.of(nocturne).map(\.id) == [last.id, first.id])
        #expect(originals.of(ScorePiece(id: "chopin-op9-2", title: "Another title", composer: "")).count == 2)
        #expect(originals.of(ScorePiece(title: "nocturne op. 9, no. 2", composer: "chopin")).count == 2)
        #expect(originals.of(ScorePiece(title: "Nocturne, Op. 9 No. 2", composer: "Field")).isEmpty)
    }

    /// Two files without a name are not one piece, and a book is no score of a piece.
    @Test func whatHasNoNameBelongsToNoPiece() async throws {
        let bare = ScorePiece(title: "", composer: "")
        _ = try originals.take(pages: Scores.pages(1), "a.pdf", from: "Files", for: bare)
        _ = try await originals.take(book: Scores.file(Scores.pages(2), "Waltz.pdf"), moves: false)
        #expect(originals.of(bare).isEmpty && originals.of(ScorePiece(title: "Waltz", composer: "")).isEmpty)
    }

    /// Their piece was deleted in Learn a piece.
    @Test func notesWhosePieceIsGoneAreNotListed() throws {
        let work = try originals.take(notes: Scores.notes(), "a.musicxml", from: "Files", for: nocturne)
        #expect(originals.of(nocturne).count == 1)
        Pieces.shared.delete(work.id)
        #expect(originals.of(nocturne).isEmpty && originals.use(of: nocturne, nil) == nil)
    }

    /// From before scores were kept: notes by their name, or as the user's own list has them, and where they are from.
    @Test func notesFromBeforeScoresWereKept() throws {
        let read = Scores.piece(Scores.twoBars, title: waltz.title, composer: "Chopin", source: .picture), hand = Scores.piece(Scores.twoBars, title: waltz.title, composer: "Chopin"), other = Scores.piece(Scores.twoBars, title: "Another", source: .file)
        _ = Scores.piece(Scores.twoBars, title: waltz.title, composer: "Chopin", source: .own)
        func places(_ own: String?) -> [String: String] { Dictionary(uniqueKeysWithValues: originals.earlier(waltz, own).map { ($0.work ?? "pages", $0.place) }) }
        #expect(places(nil) == [read.id: "Pages", hand.id: "Written by hand"])
        #expect(places(other.id) == [read.id: "Pages", hand.id: "Written by hand", other.id: "File"])
        #expect(originals.earlier(waltz, nil).first { $0.work == read.id }?.kind == .reading && originals.earlier(waltz, nil).first { $0.work == hand.id }?.kind == .file)
        #expect(originals.earlier(ScorePiece(title: "", composer: ""), nil).isEmpty)
        // One that came in since stands among the others.
        originals.read(read, from: try originals.take(pages: Scores.pages(1), "a.pdf", from: "Files", for: waltz))
        #expect(places(nil) == [hand.id: "Written by hand"])
    }

    /// The picture that the app kept is opened as pages: one for each that stands in it.
    @Test func theKeptPictureOfAPieceIsItsPages() throws {
        let work = Scores.piece(Scores.twoBars, title: waltz.title, composer: "Chopin", source: .picture)
        Pieces.shared.save(picture: try #require(Scores.picture(100, 280).jpegData(compressionQuality: 0.9)), of: work.id)
        Pieces.shared.flush()
        let pages = try #require(originals.pages(of: work))
        #expect(pages.kind == .pages && pages.place == "Pages" && originals.earlier(waltz, nil).contains { $0.id == pages.id })
        let url = try #require(originals.url(of: pages))
        #expect(PDFDocument(url: url)?.pageCount == 2 && originals.url(of: pages) == url)
        Pieces.shared.save(picture: Data("no picture".utf8), of: "x")
        Pieces.shared.flush()
        #expect(originals.url(of: Taken(id: "picture-x", kind: .pages, piece: nil, title: "", composer: "", place: "", name: "")) == nil)
    }

    @Test func onlyPagesHaveAFile() throws {
        _ = try originals.take(notes: Scores.notes(), "a.musicxml", from: "Files", for: nocturne)
        #expect(originals.url(of: try #require(originals.all.first)) == nil)
    }

    /// Pages that came in and of which nothing was made stand in Learn a piece.
    @Test func pagesWithoutAPieceAreLoose() async throws {
        let loose = try originals.take(pages: Scores.pages(1), "a.pdf", from: "Files", for: waltz)
        _ = try originals.take(pages: Scores.pages(2), "b.pdf", from: "Files", for: nocturne)
        _ = try await originals.take(book: Scores.file(Scores.pages(3), "c.pdf"), moves: false)
        #expect(originals.loose.map(\.id) == [loose.id])
        let work = Scores.piece(Scores.twoBars)
        originals.read(work, from: loose)
        #expect(originals.loose.isEmpty)
        Pieces.shared.delete(work.id)
        #expect(originals.loose.map(\.id) == [loose.id], "its notes are gone: it stands there again")
    }

    /// As the user's own list has it, as it was chosen here, or the newest.
    @Test func theNotesInUse() throws {
        #expect(originals.use(of: nocturne, nil) == nil)
        let first = try originals.take(notes: Scores.notes(), "a.musicxml", from: "Files", for: nocturne), last = try originals.take(notes: Scores.notes(), "b.musicxml", from: "Files", for: nocturne), listed = Scores.piece(Scores.twoBars)
        #expect(originals.use(of: nocturne, nil) == last.id)
        originals.use(first.id, for: "chopin-op9-2")
        #expect(originals.use(of: nocturne, nil) == first.id && originals.use(of: nocturne, listed.id) == listed.id && originals.use(of: nocturne, "gone") == first.id)
        #expect(originals.use(of: ScorePiece(title: nocturne.title, composer: "Chopin"), nil) == last.id, "without a number nobody has chosen")
    }

    // MARK: Pictures

    /// Pages that were read in one go stand one below the other in one picture.
    @Test(arguments: [(100, 60, [60]), (100, 140, [140]), (100, 280, [140, 140]), (100, 421, [140, 140, 141])]) func aPictureOfSeveralPagesIsParted(_ width: Int, _ height: Int, _ heights: [Int]) {
        let parts = Originals.parted(Scores.picture(width, height))
        #expect(parts.map { Int($0.size.height) } == heights && parts.allSatisfy { Int($0.size.width) == width })
    }
}
