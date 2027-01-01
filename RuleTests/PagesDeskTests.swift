import Foundation
import PDFKit
import Testing

/// The pages of a score as they lie open: which of them are the piece, what comes out of the printer, and how their notes become a piece.
@MainActor struct PagesDeskTests {
    init() { begin(); Scores.none() }

    private let piece = ScorePiece(id: "chopin-op9-2", title: "Nocturne", composer: "Chopin")
    private var originals: Originals { .shared }
    private func taken(_ data: Data, for piece: ScorePiece? = nil) throws -> Taken { try originals.take(pages: data, "Nocturnes.pdf", from: "Files", for: piece ?? self.piece) }
    private func open(_ data: Data, for piece: ScorePiece? = nil) throws -> PagesDesk {
        let desk = PagesDesk(try taken(data, for: piece))
        desk.open()
        return desk
    }
    private func kept(_ desk: PagesDesk) -> [Int]? { originals.all.first { $0.id == desk.taken.id }?.chosen }

    // MARK: Which pages are the piece

    /// All pages of a score lie open. Of a volume, which holds more than the piece, the pages are chosen first.
    @Test(arguments: [(1, false), (16, false), (17, true)]) func aVolumeBeginsWithTheChoice(_ count: Int, _ isVolume: Bool) throws {
        let desk = try open(Scores.pages(count))
        #expect(desk.isChoosing == isVolume && desk.chosen == (isVolume ? [] : Array(0..<count)) && desk.mustChoose == isVolume && desk.isWhole == !isVolume)
        #expect(desk.written == (isVolume ? "" : count == 1 ? "1" : "1-\(count)") && desk.canChoose == (count > 1))
    }

    /// The choice stays with the score; a page that the file does not have is left out.
    @Test func theChoiceIsThereAgain() throws {
        var own = try taken(Scores.pages(20))
        own.chosen = [4, 5, 25]
        let desk = PagesDesk(own)
        desk.open()
        #expect(desk.chosen == [4, 5] && desk.written == "5-6" && !desk.isChoosing && !desk.isWhole)
    }

    /// The page appears again when the corrected notes over it go.
    @Test func whatWasChosenStaysWhenThePageAppearsAgain() throws {
        let desk = try open(Scores.pages(3))
        desk.tap(1)
        desk.open()
        #expect(desk.chosen == [1])
    }

    @Test func pagesThatAreGoneAreSaid() {
        let desk = PagesDesk(Scores.taken(3))
        desk.open()
        #expect(desk.problem == "The pages cannot be opened." && desk.document == nil && desk.note(.a4) == " ")
    }

    @Test func thePagesAreChosenByTheirNumbers() throws {
        let desk = try open(Scores.pages(20))
        desk.written = "3-5, 9"
        desk.submit()
        #expect(desk.chosen == [2, 3, 4, 8] && desk.written == "3-5, 9" && kept(desk) == [2, 3, 4, 8] && !desk.mustChoose)
        desk.takeAll()
        #expect(desk.chosen.count == 20 && desk.written == "1-20" && desk.isWhole)
    }

    /// Words, or a page beyond the last one: the choice that was there stays and stands there again. While the pages are chosen it is taken back.
    @Test func numbersThatNoPageHasChangeNothing() throws {
        let desk = try open(Scores.pages(3))
        desk.tap(1)
        desk.written = "8"
        desk.submit()
        #expect(desk.chosen == [1] && desk.written == "2" && kept(desk) == [1])
        desk.isChoosing = true
        desk.written = ""
        desk.submit()
        #expect(desk.chosen.isEmpty && desk.written == "" && kept(desk) == [1], "nothing chosen is no choice that is kept")
    }

    /// The first tap begins, a later page ends; an earlier one, and a third tap, begin anew.
    @Test(arguments: [([2], [2]), ([2, 5], [2, 3, 4, 5]), ([5, 2], [2]), ([2, 2], [2]), ([2, 5, 7], [7])]) func thePagesAreTapped(_ taps: [Int], _ chosen: [Int]) throws {
        let desk = try open(Scores.pages(20))
        taps.forEach(desk.tap)
        #expect(desk.chosen == chosen && kept(desk) == chosen)
    }

    /// Pages of a piece of a book are opened from its list: another choice is for now alone.
    @Test func theBookKeepsNoChoice() async throws {
        let desk = PagesDesk(try await originals.take(book: Scores.file(Scores.pages(5), "Songs.pdf"), moves: false))
        desk.open()
        desk.tap(1)
        #expect(desk.chosen == [1] && kept(desk) == nil && !desk.canDelete)
    }

    @Test func pagesThatCameInCanBeDeleted() throws {
        let desk = try open(Scores.pages(2))
        #expect(desk.canDelete)
        originals.delete(desk.taken)
        #expect(!desk.canDelete)
    }

    // MARK: What is printed

    @Test(arguments: [(1, .a4, "The pages as they were published: 1 page"), (3, .a4, "The pages as they were published: 3 pages"), (2, .booklet, "The pages as they were published: 2 pages on one side of A3"),
                      (4, .booklet, "The pages as they were published: 4 pages on 1 sheet of A3: print on both sides, turn on the short edge, fold in the middle"), (5, .booklet, "The pages as they were published: 5 pages on 2 sheets of A3: print on both sides, turn on the short edge, fold in the middle")] as [(Int, PrintedScore.Paper, String)])
    func whatComesOutIsSaid(_ count: Int, _ paper: PrintedScore.Paper, _ text: String) throws { #expect(try open(Scores.pages(count)).note(paper) == text) }

    @Test func whileThePagesAreChosenItSaysHow() throws {
        #expect(try open(Scores.pages(17)).note(.booklet) == "Tap the first and the last page of the piece, or write the numbers, such as 3-7, 9.")
    }

    /// The chosen pages alone, with the name of the piece and the sides that the printer needs to know.
    @Test func theChosenPagesArePrinted() async throws {
        let desk = try open(Scores.pages(6))
        desk.written = "2-4"
        desk.submit()
        var came: [(pages: Int?, title: String, sides: Int)] = []
        let prints = desk.printOut(.booklet, cleans: false) { came.append((PDFDocument(data: $0)?.pageCount, $1, $2)); return nil }
        #expect(desk.isMaking)
        await prints?.value
        #expect(came.map(\.title) == ["Nocturne"] && came.first?.pages == 2 && came.first?.sides == 2 && !desk.isMaking && desk.problem == nil)
    }

    @Test func whatWentWrongAtThePrinterIsSaid() async throws {
        let desk = try open(Scores.pages(2))
        await desk.printOut(.a4, cleans: false) { _, _, _ in "The printer is not there." }?.value
        #expect(desk.problem == "The printer is not there.")
        originals.delete(desk.taken)
        await desk.printOut(.a4, cleans: false) { _, _, _ in Issue.record("nothing can be printed"); return nil }?.value
        #expect(desk.problem == "These pages cannot be printed." && !desk.isMaking)
    }

    // MARK: Old paper

    private func prepare(_ desk: PagesDesk, cleans: Bool) async {
        let prepares = Task { await desk.prepare(cleans: cleans) }
        await go(0.3)
        await prepares.value
    }
    /// How yellow the paper of a page is: 0 is white.
    private func yellow(_ document: PDFDocument?) -> Double? {
        guard let page = document?.page(at: 0) else { return nil }
        return PagesOnPaper.look(at: page, PagesOnPaper.size(of: page)).paper.min().map { 1 - $0 }
    }

    /// The switch is there for a scan alone, and its pages are white once it is on.
    @Test func oldPaperBecomesWhite() async throws {
        let desk = try open(Scores.pages(3, isYellow: true))
        #expect(!desk.isStained)
        await prepare(desk, cleans: false)
        #expect(desk.isStained && desk.shown(cleans: false) == nil && desk.shown(cleans: true) == nil && desk.isCleaning(true) && !desk.isCleaning(false))
        await prepare(desk, cleans: true)
        #expect(desk.shown(cleans: true)?.pageCount == 3 && desk.shown(cleans: false) == nil && !desk.isCleaning(true))
        let before = try #require(yellow(desk.document)), after = try #require(yellow(desk.shown(cleans: true)))
        #expect(before > 0.2 && after < 0.05)
    }

    @Test func whitePaperStaysAsItIs() async throws {
        let desk = try open(Scores.pages(3))
        await prepare(desk, cleans: true)
        #expect(!desk.isStained && desk.shown(cleans: true) == nil && !desk.isCleaning(true))
    }

    /// The switch counts for a scan alone.
    @Test(arguments: [(true, true, true), (true, false, false)]) func thePrintIsAsClean(_ isYellow: Bool, _ cleans: Bool, _ isWhite: Bool) async throws {
        let desk = try open(Scores.pages(2, isYellow: isYellow))
        await prepare(desk, cleans: cleans)
        var came: PDFDocument?
        await desk.printOut(.a4, cleans: cleans) { data, _, _ in came = PDFDocument(data: data); return nil }?.value
        #expect(try (#require(yellow(came)) < 0.05) == isWhite)
    }

    /// Of a whole book the pages of a piece are chosen first: cleaning and looking for notes would take minutes.
    @Test func aWholeBookIsNotCleaned() async throws {
        let desk = try open(Scores.pages(41, isYellow: true))
        desk.takeAll()
        await prepare(desk, cleans: true)
        #expect(desk.isStained && desk.shown(cleans: true) == nil && !desk.isCleaning(true))
        desk.written = "1-40"
        desk.submit()
        #expect(desk.isCleaning(true))
    }

    /// Each tap while pages are chosen ends what the one before had begun.
    @Test func whileThePagesAreChosenNothingIsPrepared() async throws {
        let desk = try open(Scores.pages(2, isYellow: true)), prepares = Task { await desk.prepare(cleans: true) }
        await go(0.1)
        prepares.cancel()
        await prepares.value
        #expect(!desk.isStained && desk.clean == nil)
    }

    // MARK: Notes that the file holds

    /// Two bars on each page, a piece of its own.
    @Test func notesInTheFileBecomeAPiece() async throws {
        let desk = try open(Scores.engraved([[7, 5, 3, 1]]))
        await prepare(desk, cleans: false)
        #expect(desk.engraved.map(\.name) == ["Page 1"] && desk.hasNotes)
        #expect(desk.engravedNote == "The notes are in the file: notes, rests, ties, slurs and fingers come as they are printed. Loudness, words, chord symbols, endings and some ornaments are not read.")
        var came: [Work] = []
        for _ in 0..<2 { desk.use(try #require(desk.engraved.first)) { came.append($0) } }
        #expect(came.count == 2 && came[0].id == came[1].id && Pieces.shared.all.map(\.id) == [came[0].id], "the same one again")
        #expect(came[0].sheet.title == "Nocturne" && came[0].sheet.composer == "Chopin" && came[0].sheet.bars.count == 2 && came[0].source == .file)
        #expect(originals.pages(of: came[0])?.id == desk.taken.id, "it knows its pages")
    }

    /// Each one has its page in its name, and no page of the next one.
    @Test func ofSeveralPiecesOneIsTaken() async throws {
        let desk = try open(Scores.engraved([[7, 5, 3, 1], [1, 3, 5, 7], [2, 4, 3, 5]]))
        await prepare(desk, cleans: false)
        #expect(desk.engraved.map(\.name) == ["All 3", "Page 1", "Page 2", "Page 3"] && desk.engravedNote == "The notes are in the file: notes, rests, ties, slurs and fingers come as they are printed. Loudness, words, chord symbols, endings and some ornaments are not read. These pages hold 3 pieces.")
        var came: [Work] = []
        desk.use(desk.engraved[2]) { came.append($0) }
        desk.use(desk.engraved[3]) { came.append($0) }
        #expect(came.map(\.sheet.title) == ["Nocturne, page 2", "Nocturne, page 3"])
        #expect(originals.all.filter { $0.kind == .reading }.map(\.name) == ["page 3 of Nocturnes.pdf", "page 2 of Nocturnes.pdf"])
    }

    /// The movements of a sonata: all of them as one piece, with its own title and all its pages.
    @Test func severalAreTakenAsOne() async throws {
        let desk = try open(Scores.engraved([[7, 5, 3, 1], [1, 3, 5, 7], [2, 4, 3, 5]]))
        await prepare(desk, cleans: false)
        var came: [Work] = []
        desk.use(desk.engraved[0]) { came.append($0) }
        let own = try #require(came.first)
        #expect(own.sheet.title == "Nocturne" && own.sheet.bars.count == 6)
        #expect(own.sheet.movements == [0..<2, 2..<4, 4..<6])
        // No choice among the pages: all of them.
        let pages = try #require(originals.all.first { $0.kind == .reading })
        let file = try #require(originals.pages(of: own).flatMap(originals.url(of:)).flatMap(PDFDocument.init(url:)))
        #expect(pages.chosen == nil && file.pageCount == 3)
    }

    /// Pages of a book that are the piece: the last one goes to the end of the choice, the one before it ends where it begins.
    @Test func aPieceOfABookHasItsPages() async throws {
        let book = try await originals.take(book: Scores.file(Scores.engraved([[7, 5, 3, 1], [1, 3, 5, 7], [2, 4, 3, 5]]), "Songs.pdf"), moves: false), desk = PagesDesk(book)
        desk.open()
        await prepare(desk, cleans: false)
        desk.use(desk.engraved[2]) { _ in }
        desk.use(desk.engraved[3]) { _ in }
        #expect(originals.all.filter { $0.kind == .reading }.map(\.chosen) == [[2], [1]])
    }

    /// Five quarters in a bar of four: the notes are compared with the page before they are a piece.
    @Test func notesThatAreNotCertainAreComparedFirst() async throws {
        // Of a file in which more than a tenth is uncertain the notes are not offered.
        let desk = try open(Scores.engraved(Array(repeating: [7, 5, 3, 1], count: 9) + [[7, 5, 3, 1, 0]]))
        await prepare(desk, cleans: false)
        #expect(desk.engravedNote.hasSuffix(" Some bars are not certain: they are compared with the page first."))
        var came: [Work] = []
        let one = try #require(desk.engraved.last)
        await desk.use(one) { came.append($0) }?.value
        let draft = try #require(desk.draft), first = try #require(one.doubts.first)
        #expect(came.isEmpty && Pieces.shared.all.isEmpty && draft.isNew && draft.bars == first..<first + 1)
        // The notes lie on the picture of their own page, as large as a page is read.
        let picture = try #require(draft.picture), spots = draft.work.sheet.bars.flatMap { $0.voices.flatMap { $0.events.compactMap(\.spot) } }
        #expect(max(picture.size.width, picture.size.height) == 400)
        #expect(!spots.isEmpty && spots.allSatisfy { CGRect(origin: .zero, size: picture.size).contains($0) } && spots.contains { $0.x > picture.size.width / 2 })
        // Left without a word: nothing came of it. Confirmed: it is the piece.
        #expect(desk.confirm() == nil)
        Pieces.shared.save(draft.work)
        #expect(desk.confirm()?.id == draft.work.id)
        #expect(originals.all.first { $0.kind == .reading }?.name == "page 10 of Nocturnes.pdf")
    }

    // MARK: Notes that are read from the pages

    /// A reader of pictures that finds so many bars on each page.
    private func reads(_ bars: Int = 2, title: String = "", _ seen: @escaping @Sendable (Int) -> Void = { _ in }) {
        PhotoReader.reader = { _, page, _, progress in
            seen(page)
            guard progress(0.5) else { throw CancellationError() }
            return (try Sheet(file: Scores.notes(bars, title: title)), ScanFixes(), [], "as it was written")
        }
    }

    @Test func thePagesAreReadOneAfterTheOther() async throws {
        reads()
        let desk = try open(Scores.pages(4))
        #expect(desk.hasNotes)
        desk.written = "2-3"
        desk.submit()
        desk.start { false }
        #expect(desk.progress?.page == 0 && desk.progress?.of == 2)
        await Scores.until { desk.draft != nil || desk.problem != nil }
        let draft = try #require(desk.draft), picture = try #require(draft.picture)
        #expect(draft.work.sheet.bars.count == 4 && draft.work.source == .picture && draft.isNew && desk.progress == nil && PhotoReader.pages(of: picture).count == 2)
        // By these a later version finds the pages again in the file.
        #expect(draft.kept?.pages == [.init(text: "as it was written", height: 400, number: 1), .init(text: "as it was written", height: 400, number: 2)])
        Pieces.shared.save(draft.work)
        #expect(desk.confirm()?.id == draft.work.id && originals.pages(of: draft.work)?.id == desk.taken.id)
    }

    /// Of a piece that is known its name stands; of any other file what its pages say, and the name of the file where they say nothing.
    @Test(arguments: [(ScorePiece(id: "chopin-op9-2", title: "Nocturne", composer: "Chopin"), "Printed title", "Nocturne"), (ScorePiece(title: "scan_12", composer: "Chopin"), "Printed title", "scan_12"),
                      (ScorePiece(title: "scan_12", composer: ""), "Printed title", "Printed title"), (ScorePiece(title: "scan_12", composer: ""), "", "scan_12")])
    func theNameOfWhatWasRead(_ piece: ScorePiece, _ printed: String, _ title: String) async throws {
        reads(title: printed)
        let desk = try open(Scores.pages(1), for: piece)
        desk.start { false }
        await Scores.until { desk.draft != nil || desk.problem != nil }
        #expect(desk.draft?.work.sheet.title == title)
    }

    @Test func pagesWithoutNotesAreSaid() async throws {
        PhotoReader.reader = { _, _, _, _ in throw Sheet.Unfit("nothing") }
        let desk = try open(Scores.pages(2))
        desk.start { false }
        await Scores.until { desk.problem != nil }
        #expect(desk.problem == "No notes were found on these pages." && desk.progress == nil && desk.draft == nil)
    }

    /// The system's dialogue lies over the page: what was read comes when it has gone.
    @Test func whatWasReadWaitsForThePrintDialogue() async throws {
        reads()
        let desk = try open(Scores.pages(1))
        var isPrinting = true
        desk.start { isPrinting }
        await Scores.until { desk.progress == nil }
        await go(1)
        #expect(desk.draft == nil && desk.problem == nil)
        isPrinting = false
        await go(0.4)
        #expect(desk.draft != nil)
    }

    /// Stopped, or the page is left: nothing comes any more.
    @Test(arguments: [true, false]) func aReadingThatIsStoppedBringsNothing(_ stops: Bool) async throws {
        reads()
        let desk = try open(Scores.pages(2))
        desk.start { false }
        if stops { desk.stop() } else { desk.leave() }
        await desk.reading?.value
        #expect(desk.draft == nil && desk.problem == nil && (desk.progress == nil) == stops)
    }

    // MARK: Notes without a tap

    /// The page as it opens: its pages are looked at, then it begins by itself where it may. What came of it: the piece, if its notes were in the file.
    @discardableResult private func opens(_ desk: PagesDesk) async -> Work? {
        var came: Work?
        desk.open()
        await prepare(desk, cleans: false)
        desk.begin({ false }) { came = $0 }
        return came
    }

    /// Pages that were just downloaded for a piece without notes: they are read at once.
    @Test func newPagesAreReadWithoutATap() async throws {
        reads()
        let desk = try open(Scores.pages(2))
        #expect(await opens(desk) == nil && desk.progress?.of == 2)
        await Scores.until { desk.draft != nil || desk.problem != nil }
        #expect(desk.draft?.work.sheet.bars.count == 4)
    }

    /// Notes that are in the file need no reader.
    @Test func newNotesInTheFileComeWithoutATap() async throws {
        let desk = try open(Scores.engraved([[7, 5, 3, 1]])), came = await opens(desk)
        #expect(came?.sheet.bars.count == 2 && came?.source == .file && desk.progress == nil && Pieces.shared.all.map(\.id) == [came?.id])
        #expect(await opens(desk) == nil, "they are there already")
    }

    /// Bars that are not certain are compared with the page first, without a tap too. Left there, they do not come again.
    @Test func newNotesThatAreNotCertainAreShownOnce() async throws {
        let desk = try open(Scores.engraved(Array(repeating: [7, 5, 3, 1], count: 9) + [[7, 5, 3, 1, 0]], isOne: true))
        #expect(await opens(desk) == nil && desk.engraved.count == 1)
        await Scores.until { desk.draft != nil }
        #expect(desk.draft?.work.sheet.bars.count == 20 && Pieces.shared.all.isEmpty)
        desk.draft = nil
        #expect(!desk.begin({ false }) { _ in })
    }

    enum Before: CaseIterable { case old, ofABook, withNotes, withOtherNotes, withAReadyScore, aVolume, several, withoutItsPages }
    /// Pages that were there before, those of a book, and those of a piece that has its notes are for looking and printing; of a volume the pages are chosen first, of several pieces one. The file can have fewer pages than were chosen once.
    @Test(arguments: Before.allCases) func nothingBeginsByItself(_ before: Before) async throws {
        reads()
        var own = before == .ofABook ? try await originals.take(book: Scores.file(Scores.pages(2), "Songs.pdf"), moves: false)
            : try taken(before == .aVolume ? Scores.pages(17) : before == .several ? Scores.engraved([[7, 5, 3, 1], [1, 3, 5, 7]]) : Scores.pages(2))
        switch before {
        case .old: own.added = Date(timeIntervalSinceNow: -70)
        case .withoutItsPages: own.chosen = [24]
        case .withNotes: Repertoire.shared.put(OwnPiece(id: "chopin-op9-2", title: "Nocturne", composer: "Chopin", work: Scores.piece("C4:4 D4:4 E4:4 F4:4").id))
        case .withOtherNotes: originals.use(Scores.piece("C4:4 D4:4 E4:4 F4:4").id, for: "chopin-op9-2")
        case .withAReadyScore:
            Repertoire.shared = Repertoire(scratch.appending(path: UUID().uuidString), made(composers: [["name": "Chopin"]], works: [["id": "chopin-op9-2", "c": 0, "t": "Nocturne", "scores": [["typed", "x"]]]]))
            Pieces.shared.scores = try Scores.shelf("Repertoire", "Repertoire", [Scores.Ready(id: "chopin-op9-2", title: "Nocturne", composer: "Chopin")])
        case .ofABook, .aVolume, .several: break
        }
        let desk = PagesDesk(own), came = await opens(desk)
        #expect(came == nil && desk.reading == nil && desk.progress == nil && desk.document != nil)
    }

    /// The pages of a volume are chosen, then looked at.
    @Test func chosenPagesOfAVolumeAreRead() async throws {
        reads()
        let desk = try open(Scores.pages(17))
        desk.tap(3)
        await opens(desk)
        #expect(desk.reading == nil, "the choice can still change")
        desk.isChoosing = false
        desk.begin({ false }) { _ in }
        #expect(desk.progress?.of == 1)
        desk.stop()
    }

    /// Stopped by the user, whoever began it: it does not begin again, with other pages neither.
    @Test(arguments: [true, false]) func whatWasStoppedStaysSo(_ isByItself: Bool) async throws {
        reads()
        let desk = try open(Scores.pages(3))
        if isByItself { await opens(desk) } else { desk.start { false } }
        desk.stop()
        desk.tap(1)
        await opens(desk)
        #expect(desk.progress == nil && desk.draft == nil)
    }

    /// Other pages are wanted while it reads all: it begins anew with these, and nothing comes of the first reading.
    @Test func otherPagesAreReadInstead() async throws {
        reads()
        let desk = try open(Scores.pages(3))
        await opens(desk)
        let first = desk.reading
        desk.tap(1)
        #expect(desk.progress == nil && first?.isCancelled == true)
        await opens(desk)
        #expect(desk.progress?.of == 1)
        await Scores.until { desk.draft != nil || desk.problem != nil }
        #expect(desk.draft?.work.sheet.bars.count == 2)
    }

    /// A reading that the user asked for goes on, whatever is chosen meanwhile.
    @Test func aReadingThatWasAskedForGoesOn() async throws {
        reads()
        let desk = try open(Scores.pages(3))
        desk.start { false }
        desk.tap(1)
        #expect(desk.progress?.of == 3)
        await Scores.until { desk.draft != nil || desk.problem != nil }
        #expect(desk.draft?.work.sheet.bars.count == 6)
    }

    /// The pages are left while they are looked at.
    @Test func whatIsLeftDoesNotBegin() async throws {
        reads()
        let desk = try open(Scores.pages(2)), opens = Task { await self.opens(desk) }
        await go(0.1)
        opens.cancel()
        await opens.value
        #expect(desk.reading == nil && desk.progress == nil)
    }

    /// No reader on this iPad: the pages stay pages.
    @Test func withoutAReaderNothingBegins() async throws {
        let desk = try open(Scores.pages(2))
        #expect(await opens(desk) == nil && desk.reading == nil && desk.problem == nil)
    }

    /// Without a reader, and without notes in the file, there is nothing to be read.
    @Test func withoutAReaderNothingIsOffered() throws { #expect(try !open(Scores.pages(1)).hasNotes) }
}
