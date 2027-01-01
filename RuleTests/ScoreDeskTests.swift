import Foundation
import PDFKit
import Testing

/// What the Internet Archive answers, made here: the scans that it has, the files of each, and what is in a file.
struct Archived: Sendable {
    var scans: [(id: String, title: String, composer: String)] = [], files: [String: [String]] = [:], data = Data()

    func library(_ seen: @escaping @Sendable (URL) async throws -> Void = { _ in }) -> InternetArchive {
        InternetArchive { url in
            try await seen(url)
            let parts = url.pathComponents
            if url.path.contains("advancedsearch") { return try JSONSerialization.data(withJSONObject: ["response": ["docs": scans.map { ["identifier": $0.id, "title": $0.title, "creator": $0.composer, "year": "1880", "imagecount": "12"] }]]) }
            if url.path.contains("/metadata/") { return try JSONSerialization.data(withJSONObject: ["result": (files[parts[2]] ?? []).map { ["name": $0, "size": "2000000"] }]) }
            return data
        }
    }
}

/// The scores of a piece: what comes in from the camera, the photos and Files, and what the page lists of it.
@MainActor struct ScoreDeskTests {
    init() {
        begin()
        Scores.none()
        Repertoire.shared = Repertoire(scratch.appending(path: UUID().uuidString), made(composers: [["name": "Chopin", "given": "Frédéric"]], works: [
            ["id": "chopin-op9-2", "c": 0, "t": "Nocturne in E-flat major", "n": "Op. 9 No. 2", "scores": [["typed"], ["imslp", "Nocturnes, Op.9 (Chopin, Frédéric)"], ["musescore", "https://musescore.com/user/1/scores/2"]]],
            ["id": "chopin-op9-3", "c": 0, "t": "Nocturne in B major", "n": "Op. 9 No. 3", "scores": [["own", "mine"]]],
            ["id": "chopin-op15-1", "c": 0, "t": "Nocturne in F major", "n": "Op. 15 No. 1"]
        ]))
    }

    private let piece = ScorePiece(id: "chopin-op9-2", title: "Nocturne in E-flat major, Op. 9 No. 2", composer: "Frédéric Chopin")
    private let desk = ScoreDesk()
    private func listed(_ id: String = "chopin-op9-2") -> ListedPiece? { Repertoire.shared.list[id] }

    // MARK: What comes in

    /// The pages lie open at once, to be printed or read, and stay with the piece.
    @Test func photographedPagesAreAScoreOfThePiece() {
        desk.showsCamera = true
        desk.take([Scores.picture(), Scores.picture()], from: "Camera", for: piece)
        #expect(!desk.showsCamera && desk.problem == nil)
        #expect(desk.pages?.count == 2 && desk.pages?.place == "Camera" && desk.pages?.title == piece.title)
        #expect(Originals.shared.of(piece).map(\.id) == [desk.pages?.id])
    }

    /// One that is not on the iPad is left out, and the others keep their order.
    @Test func picturesFromThePhotosAreTakenTogether() async throws {
        let high = Scores.picture(60, 80).jpegData(compressionQuality: 1), wide = Scores.picture(80, 60).jpegData(compressionQuality: 1)
        await desk.take(photos: [{ high }, { nil }, { Data("no picture".utf8) }, { wide }], for: piece)
        let pages = try #require(desk.pages), file = try #require(Originals.shared.url(of: pages).flatMap(PDFDocument.init))
        #expect(pages.place == "Photos" && file.pageCount == 2)
        #expect((0..<2).compactMap { file.page(at: $0)?.bounds(for: .mediaBox) }.map { $0.width > $0.height } == [false, true])
    }

    @Test func withoutAPictureThatOpensItIsSaid() async {
        await desk.take(photos: [{ nil }], for: piece)
        #expect(desk.pages == nil && desk.problem == "The pictures cannot be opened.")
    }

    /// Of a file with notes a piece is made; pages and pictures are looked at first.
    @Test func eachKindOfFileIsTaken() throws {
        var came: [Work] = []
        desk.take(.success(try Scores.file(Scores.pages(3), "Nocturne.pdf")), for: piece) { came.append($0) }
        #expect(desk.pages?.count == 3 && desk.pages?.name == "Nocturne.pdf" && desk.pages?.place == "Files" && came.isEmpty)
        desk.take(.success(try Scores.file(#require(Scores.picture().jpegData(compressionQuality: 1)), "page.jpg")), for: piece) { came.append($0) }
        #expect(desk.pages?.count == 1 && came.isEmpty)
        desk.pages = nil
        desk.take(.success(try Scores.file(Scores.notes(2), "Nocturne.musicxml")), for: piece) { came.append($0) }
        #expect(came.map(\.sheet.title) == [piece.title] && came.first?.sheet.bars.count == 2 && desk.pages == nil && desk.problem == nil)
        #expect(Originals.shared.of(piece).count == 3)
    }

    @Test func aFileThatIsNoScoreIsSaidByItsName() throws {
        desk.take(.success(try Scores.file(Data("hello".utf8), "words.txt")), for: piece) { _ in Issue.record("no notes are in it") }
        #expect(desk.problem?.hasPrefix("words.txt: ") == true && desk.pages == nil && Originals.shared.all.isEmpty)
        desk.take(.failure(CocoaError(.fileReadNoPermission)), for: piece) { _ in }
        #expect(desk.problem == CocoaError(.fileReadNoPermission).localizedDescription)
    }

    // MARK: What is there

    private func list(_ piece: ScorePiece? = nil, listed: ListedPiece? = nil, hasParts: Bool = false, own: String? = nil, use: @escaping (String) -> Void = { _ in }) -> ScoreList {
        ScoreList(desk: desk, piece: piece ?? self.piece, listed: listed, hasParts: hasParts, own: own, use: use)
    }
    /// The app's own score of the piece.
    private func ready(source: String? = "Mutopia") throws { Pieces.shared.scores = try Scores.shelf("Repertoire", "Scores", [.init(id: "chopin-op9-2", title: "Nocturne", composer: "Chopin", source: source)]) }

    @Test func withoutAScoreNothingCanBePrinted() {
        let list = list(listed: listed())
        #expect(list.ready == nil && list.readyID == nil && list.used == nil && list.all.isEmpty && list.original == nil)
        list.printOut()
        #expect(desk.printed == nil && desk.problem == "The score is not in this copy of the app.")
    }

    @Test func theReadyScoreIsInUseUntilAnotherOneIsChosen() throws {
        try ready()
        let notes = Scores.piece(Scores.twoBars), list = list(listed: listed())
        #expect(list.readyID == "repertoire-chopin-op9-2" && list.used == nil && list.usesReady && list.readyDetail == "Mutopia")
        list.choose(notes.id)
        #expect(list.used == notes.id && !list.usesReady)
    }

    /// It becomes a piece, which the user's list has from now on.
    @Test func theReadyScoreIsChosenAgain() throws {
        try ready()
        var used: [String] = []
        let notes = Scores.piece(Scores.twoBars), list = list(listed: listed()) { used.append($0) }
        list.choose(notes.id)
        list.chooseReady()
        #expect(used == [notes.id, "repertoire-chopin-op9-2"] && list.used == "repertoire-chopin-op9-2" && list.usesReady)
        #expect(Pieces.shared["repertoire-chopin-op9-2"]?.sheet.bars.count == 3)
    }

    /// Only Learn a piece has it: nobody asks for it by a number.
    @Test func aPieceOutsideTheListIsChosenByItsListAlone() {
        var used: [String] = []
        let notes = Scores.piece(Scores.twoBars, title: "Waltz")
        list(ScorePiece(title: "Waltz", composer: "")) { used.append($0) }.choose(notes.id)
        #expect(used == [notes.id])
    }

    @Test func aReadyScoreThatCannotBeShownIsSaid() throws {
        Pieces.shared.scores = try Scores.shelf("Repertoire", "Scores", [.init(id: "chopin-op9-2", title: "Nocturne", text: Data("no music".utf8))])
        list(listed: listed()) { _ in Issue.record("nothing can be used") }.chooseReady()
        #expect(desk.problem == "“Nocturne” cannot be shown." && Pieces.shared.all.isEmpty)
    }

    /// From where the ready score is: of the list, or of the user's own shelf.
    @Test func whereTheReadyScoreIsFrom() throws {
        try ready(source: nil)
        #expect(list(listed: listed()).readyDetail == "a free file")
        Pieces.shared.shelves = [try Scores.shelf("Own", "My scores", [.init(id: "mine", title: "Nocturne in B", source: "a friend")])]
        #expect(list(listed: listed("chopin-op9-3")).readyDetail == "“Nocturne in B” of your own scores")
        #expect(list(listed: listed("chopin-op9-3")).readyID == "own-mine")
        #expect(list(listed: listed("chopin-op15-1")).readyDetail.isEmpty)
    }

    /// Where it is from, its name there, and how long it is.
    @Test func whatStandsUnderAScore() throws {
        let pages = try Originals.shared.take(pages: Scores.pages(3), "Nocturne.pdf", from: "IMSLP", for: piece), notes = try Originals.shared.take(notes: Scores.notes(2), "Nocturne.musicxml", from: "MuseScore", for: piece), list = list()
        func day(_ one: Taken) -> String { one.added.formatted(date: .abbreviated, time: .shortened) }
        #expect(list.all.map(\.kind) == [.file, .pages], "the newest first")
        #expect(list.detail(pages) == "IMSLP · Nocturne.pdf · 3 pages · " + day(pages))
        #expect(list.detail(list.all[0]) == "MuseScore · Nocturne.musicxml · 2 bars · " + day(list.all[0]))
        #expect(list.used == notes.id)
    }

    /// Notes from before scores were kept stand below.
    @Test func earlierNotesOfThePieceAreThereToo() {
        let notes = Scores.piece(Scores.twoBars, title: piece.title, composer: piece.composer, source: .file)
        #expect(list().all.map(\.work) == [notes.id])
    }

    /// The pages that the notes in use were read from; else those that came last.
    @Test func theOriginalPages() throws {
        let first = try Originals.shared.take(pages: Scores.pages(3), "a.pdf", from: "IMSLP", for: piece), last = try Originals.shared.take(pages: Scores.pages(2), "b.pdf", from: "IMSLP", for: piece)
        #expect(list().original?.id == last.id)
        let read = Scores.piece(Scores.twoBars, title: piece.title, source: .picture)
        Originals.shared.read(read, from: first)
        #expect(list().used == read.id && list().original?.id == first.id)
    }

    /// The notes in use, else the ready score.
    @Test func whatIsPrinted() throws {
        try ready()
        let list = list(listed: listed())
        list.printOut()
        #expect(desk.printed?.id == "repertoire-chopin-op9-2" && desk.printed?.title == "Nocturne" && desk.printed?.composer == "Chopin")
        #expect(try Sheet(file: #require(desk.printed).file()).bars.count == 3)
        let notes = Scores.piece(Scores.twoBars, title: "Mine", composer: "Me")
        list.choose(notes.id)
        list.printOut()
        #expect(desk.printed?.id == notes.id && desk.printed?.title == "Mine" && desk.printed?.composer == "Me" && desk.problem == nil)
        #expect(try Sheet(file: #require(desk.printed).file()).bars.count == 2)
    }

    /// The way that the app would take, the best one first.
    @Test(arguments: [("The app's pick is the score that is in the app", true, true, "a", "b"), ("The app's pick: the scores that are with its parts above.", false, true, "a", "b"), ("The app's pick is IMSLP", false, false, "a", "b"),
                      ("The app's pick is MuseScore", false, false, nil, "b"), ("The app knows no score of it for certain", false, false, nil, ""), ("The app knows no score of it for certain", false, false, nil, nil)] as [(String, Bool, Bool, String?, String?)])
    func whatTheAppTakesForTheBest(_ start: String, _ isReady: Bool, _ hasParts: Bool, _ page: String?, _ museScore: String?) throws {
        if isReady { try ready() }
        let advice = list(ScorePiece(title: "Nocturne", composer: "", page: page, museScore: museScore), listed: listed(), hasParts: hasParts).advice
        #expect(advice.hasPrefix(start) && advice.contains("All others can be taken as well."))
    }

    /// "op 34/2": the number within the opus goes with it, and no "/2" is looked for. A metre is no number of a work.
    @Test(arguments: [("Waltz in A minor op 34/2", "Waltz"), ("Nocturne, Op. 9/2", "Nocturne"), ("Sonata op. 2 no. 3", "Sonata"), ("Tune in 3/4", "Tune in 3/4")]) func theNumberWithinAnOpusGoesWithIt(_ title: String, _ plain: String) {
        let words = ScoreWords(title: title, composer: "Anna Corvin")
        #expect(words.plain == plain && words.ways.contains("Corvin \(plain)"), "\(words.ways)")
    }

    @Test(arguments: [(0, "Scans from libraries, free. Nothing with this title; other words can be tried"), (1, "1 scan from libraries, free"), (3, "3 scans from libraries, free")])
    func howManyScansTheArchiveHas(_ count: Int, _ text: String) async {
        desk.archive.library = Archived(scans: (0..<count).map { ("scan\($0)", "Nocturne", "Chopin") }).library()
        #expect(list().archived == "Scans from libraries, free. Searching")
        desk.archive.look(ScoreWords(title: "Nocturne", composer: "Chopin"))
        await Scores.until { desk.archive.count != nil }
        #expect(list().archived == text)
    }

    @Test func anArchiveThatDoesNotAnswerIsSaid() async {
        desk.archive.library = Archived().library { _ in throw URLError(.timedOut) }
        desk.archive.look(ScoreWords(title: "Nocturne", composer: "Chopin"))
        await Scores.until { if case .failed = desk.archive.state { true } else { false } }
        #expect(list().archived == "Scans from libraries, free. It did not answer")
    }

    // MARK: The piece that open notes belong to

    /// By the user's own list, by what came in for it, or as the score of the app itself.
    @Test func theNotesFindTheirPiece() throws {
        let plain = Scores.piece(Scores.twoBars, title: "Waltz"), listed = Scores.piece(Scores.twoBars), came = try Originals.shared.take(notes: Scores.notes(), "a.musicxml", from: "Files", for: piece)
        try ready()
        Repertoire.shared.put(OwnPiece(id: "chopin-op9-3", title: "", composer: "", work: listed.id))
        let app = try Pieces.shared.open(#require(Pieces.shared.scores?.entries.first), of: #require(Pieces.shared.scores))
        #expect(ScoreOwner(piece: plain).belongs == nil && ScoreOwner(piece: listed).belongs == "chopin-op9-3" && ScoreOwner(piece: came).belongs == "chopin-op9-2" && ScoreOwner(piece: app).belongs == "chopin-op9-2")
        #expect(ScoreOwner(piece: plain).asked == ScorePiece(title: "Waltz", composer: ""))
        #expect(ScoreOwner(piece: came).asked == ScorePiece(id: "chopin-op9-2", title: "Nocturne in E-flat major, Op. 9 No. 2", composer: "Frédéric Chopin", page: "Nocturnes, Op.9 (Chopin, Frédéric)", museScore: "https://musescore.com/user/1/scores/2"))
    }

    /// Nobody has put it on a list, but its name has a page at IMSLP.
    @Test func thePageOfAPieceIsFoundByItsName() {
        let notes = Scores.piece(Scores.twoBars, title: "Nocturne in E-flat major, Op. 9 No. 2", composer: "Frédéric Chopin")
        #expect(ScoreOwner(piece: notes).asked.page == "Nocturnes, Op.9 (Chopin, Frédéric)" && ScoreOwner(piece: notes).asked.id == nil)
    }

    @Test func otherNotesAreUsedForThePiece() throws {
        let first = Scores.piece(Scores.twoBars), second = Scores.piece(Scores.fourBars)
        Repertoire.shared.put(OwnPiece(id: "chopin-op9-2", title: "", composer: "", work: first.id))
        let owner = ScoreOwner(piece: first)
        #expect(owner.own == first.id)
        owner.use(second.id)
        #expect(Repertoire.shared["chopin-op9-2"]?.work == second.id && Repertoire.shared.all.count == 1)
        ScoreOwner(piece: Scores.piece(Scores.twoBars, title: "Waltz")).use(first.id)
        #expect(Repertoire.shared.all.count == 1, "what is on no list stays off it")
    }

    /// The circle of the notes in use is that of the user's list, also when other notes are open.
    @Test func theListSaysWhichNotesAreInUse() throws {
        let used = Scores.piece(Scores.twoBars), open = try Originals.shared.take(notes: Scores.notes(), "a.musicxml", from: "Files", for: piece)
        Repertoire.shared.put(OwnPiece(id: "chopin-op9-2", title: "", composer: "", work: used.id))
        #expect(ScoreOwner(piece: open).own == used.id)
        #expect(ScoreOwner(piece: Scores.piece(Scores.twoBars, title: "Waltz")).own != used.id)
    }

    @Test func aScoreOpensInPlaceOfTheNotes() throws {
        let there = Scores.piece(Scores.twoBars), owner = ScoreOwner(piece: try Originals.shared.take(notes: Scores.notes(), "a.musicxml", from: "Files", for: piece))
        #expect(owner.open(there.id, on: desk)?.id == there.id && desk.problem == nil)
        #expect(owner.open(nil, on: desk) == nil && desk.problem == "The score is not in this copy of the app.")
        desk.problem = nil
        try ready()
        #expect(owner.open("repertoire-chopin-op9-2", on: desk)?.id == "repertoire-chopin-op9-2" && desk.problem == nil)
    }
}
