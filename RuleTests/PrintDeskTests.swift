import Foundation
import Testing

/// The pages of a score before they are printed: they follow the paper, the size and the user's own fingerings.
@MainActor struct PrintDeskTests {
    init() { begin(); Scores.none() }

    private func piece(_ bars: Int = 2) -> Work { Scores.piece(Array(repeating: "C4:4 D4:4 E4:4 F4:4", count: bars).joined(separator: " | "), title: "Waltz", composer: "Somebody") }
    private func make(_ desk: PrintDesk, _ paper: PrintedScore.Paper = .a4, _ size: Double = PrintedScore.size) async {
        let makes = Task { await desk.make(paper, size) }
        await go(0.3)
        await makes.value
    }
    /// A note on the first page.
    private func note(_ desk: PrintDesk) throws -> String {
        let score = try #require(desk.score), page = score.paper.page
        let spots = stride(from: 20.0, to: page.height / 2, by: 2).lazy.flatMap { y in stride(from: 15.0, to: page.width - 15, by: 2).lazy.map { CGPoint(x: $0, y: y) } }, spot = try #require(spots.first { score.note(at: $0, on: 0) != nil })
        return try #require(score.note(at: spot, on: 0)?.place)
    }

    // MARK: What is printed

    /// The first pages come at once, and the piece is named as the app has it.
    @Test func thePagesAreMade() async throws {
        let own = piece(), desk = PrintDesk(PrintJob(own))
        #expect(desk.note == " " && desk.missing == nil && desk.score == nil)
        await desk.make(.a4, 7)
        let score = try #require(desk.score)
        #expect(score.title == "Waltz" && score.right == ["Somebody"] && score.paper == .a4 && score.lines.reduce(0) { $0 + $1.bars.count } == 2)
        #expect(desk.problem == nil && !desk.isMaking && desk.note == "1 page" && desk.missing == nil && desk.job.id == own.id)
    }

    /// As long as no note was changed, what came in is printed: also what the app does not show of it.
    @Test func aPieceIsPrintedFromTheFileThatItCameFrom() throws {
        let file = Scores.notes(2, title: "Waltz"), own = try Originals.shared.take(notes: file, "waltz.musicxml", from: "Files", for: ScorePiece(title: "Waltz", composer: ""))
        #expect(try PrintJob(own).file() == file)
    }

    /// Not at each step of the size: the pages wait for the last one, and the old ones stay meanwhile.
    @Test func aNewSizeWaitsForTheLastStep() async throws {
        let desk = PrintDesk(PrintJob(piece(40)))
        await desk.make(.a4, 5)
        let few = try #require(desk.score?.pages.count), steps = Task { await desk.make(.a4, 7) }
        await go(0.2)
        #expect(desk.score?.pages.count == few && !desk.isMaking)
        steps.cancel()
        await steps.value
        #expect(desk.score?.pages.count == few && !desk.isMaking)
        await make(desk, .a4, 10)
        #expect(try #require(desk.score?.pages.count) > few && !desk.isMaking)
    }

    @Test func aScoreThatCannotBePrintedIsSaid() async throws {
        let desk = PrintDesk(try job { throw CocoaError(.fileReadCorruptFile) })
        await desk.make(.a4, 7)
        #expect(desk.score == nil && desk.problem == "This score cannot be printed." && !desk.isMaking)
    }
    /// A ready score whose text in the shelf is no music.
    private func job(_ file: () throws -> Data) throws -> PrintJob {
        let shelf = try Scores.shelf("List", "Scores", [.init(id: "a", title: "Waltz", text: Data("no music".utf8))])
        return PrintJob(shelf.entries[0], of: shelf)
    }

    /// The dialogue of the system is asked for the pages that are there, and what it says is shown.
    @Test func thePrinterIsAskedForThePages() async {
        let desk = PrintDesk(PrintJob(piece()))
        desk.printOut { _ in Issue.record("no pages are there yet"); return nil }
        await desk.make(.a4, 7)
        var asked = 0
        desk.printOut { _ in asked += 1; return nil }
        #expect(asked == 1 && desk.problem == nil)
        desk.printOut { _ in "This score cannot be printed." }
        #expect(desk.problem == "This score cannot be printed." && desk.score != nil)
    }

    // MARK: What comes out

    @Test(arguments: [(.a4, "1 page"), (.henle, "1 page, 235 × 310 mm"), (.booklet, "1 page on one side of A3")] as [(PrintedScore.Paper, String)]) func whatComesOutIsSaid(_ paper: PrintedScore.Paper, _ text: String) async {
        let desk = PrintDesk(PrintJob(piece()))
        await desk.make(paper, PrintedScore.size)
        #expect(desk.note == text)
    }

    /// Four pages go on a sheet.
    @Test func aBookletSaysHowItIsFolded() async throws {
        let desk = PrintDesk(PrintJob(piece(150)))
        await desk.make(.booklet, 8)
        let pages = try #require(desk.score?.pages.count), sheets = (pages + 3) / 4
        #expect(pages > 2 && desk.note == "\(pages) pages on \(sheets) sheet\(sheets == 1 ? "" : "s") of A3: print on both sides, turn on the short edge, fold in the middle")
    }

    @Test(arguments: [([], nil), ([0], "Not all notes could be drawn in bar 1."), ([2, 11], "Not all notes could be drawn in bars 3, 12.")] as [([Int], String?)]) func barsThatAreNotWholeAreSaid(_ bars: [Int], _ text: String?) { #expect(PrintDesk.missing(bars) == text) }

    /// One side needs no turning; a booklet lies across and turns on its short edge. A printer names every paper upright.
    @Test(arguments: [(.a4, 1, false, .none), (.a4, 2, false, .long), (.booklet, 1, true, .none), (.booklet, 2, true, .short), (.henle, 3, false, .long)] as [(PrintedScore.Paper, Int, Bool, PrintSetup.Turn)])
    func thePrinterIsToldOfThePaper(_ paper: PrintedScore.Paper, _ sides: Int, _ isAcross: Bool, _ turn: PrintSetup.Turn) {
        let setup = PrintSetup(paper, sides: sides)
        #expect(setup.isAcross == isAcross && setup.turn == turn)
    }
    @Test func thePaperIsNamedUpright() {
        func millimetres(_ size: CGSize) -> [Int] { [size.width, size.height].map { Int(($0 * 25.4 / 72).rounded()) } }
        #expect(millimetres(PrintSetup(.a4, sides: 1).page) == [210, 297] && millimetres(PrintSetup(.booklet, sides: 1).page) == [297, 420] && millimetres(PrintSetup(.booklet, sides: 1).paper) == [420, 297] && millimetres(PrintSetup(.henle, sides: 1).page) == [235, 310])
    }

    // MARK: Fingerings

    /// It is on the paper, and there again when the piece is printed the next time.
    @Test func aFingerStaysWithThePiece() async throws {
        let own = piece(), desk = PrintDesk(PrintJob(own))
        await desk.make(.a4, 7)
        let place = try note(desk), bare = try #require(desk.score?.pdf().count)
        desk.writes = true
        desk.chosen = place
        desk.write("3")
        #expect(desk.fingers == [place: "3"] && desk.chosen == nil, "ready for the next note")
        await make(desk, .a4, 7)
        #expect(try #require(desk.score?.pdf().count) > bare)
        #expect(PrintDesk(PrintJob(own)).fingers == [place: "3"])
        #expect(PrintDesk(PrintJob(piece())).fingers.isEmpty, "another piece has its own")
    }

    /// "None" takes away the one that the file has: that is kept too.
    @Test func noFingerIsKeptToo() async throws {
        let own = piece(), desk = PrintDesk(PrintJob(own))
        desk.chosen = "a note"
        desk.write("")
        #expect(PrintDesk(PrintJob(own)).fingers == ["a note": ""])
    }

    @Test func withoutANoteNothingIsWritten() {
        let desk = PrintDesk(PrintJob(piece()))
        desk.write("3")
        #expect(desk.fingers.isEmpty)
    }

    /// The marked note is let go when the writing begins and ends.
    @Test func theMarkGoesWithTheWriting() {
        let desk = PrintDesk(PrintJob(piece()))
        desk.writes = true
        desk.chosen = "a note"
        desk.writes = false
        #expect(desk.chosen == nil)
    }

    /// A damaged file of fingerings costs them, and not the print.
    @Test func damagedFingeringsDoNotHoldUpThePrint() async {
        let own = piece()
        Pieces.shared.keep(Data("{".utf8), "fingers", of: own.id)
        let desk = PrintDesk(PrintJob(own))
        await desk.make(.a4, 7)
        #expect(desk.fingers.isEmpty && desk.score != nil)
    }
}
