import CoreGraphics
import Foundation
import Testing

/// From the picture of a page to an exercise from a few of its bars: they are found, chosen, read and kept. The reader runs on an iPad alone: here it finds what each test says.
@MainActor struct PageDeskTests {
    init() { begin(); Scores.none(); (Log.on, Log.lines) = (false, []) }

    /// What goes to the editor, and the picture that the reader was given.
    @MainActor private final class Came { var all: [Draft] = [], given: UIImage?, reads = 0 }
    private let came = Came()
    private func desk(_ picture: UIImage, hasWhole: Bool = false, bars: PictureBars? = nil) -> PageDesk {
        let seen = SeenPage()
        if let bars { (seen.sharp, seen.page, seen.bars) = (picture, picture, bars) }
        return PageDesk(picture, seen, hasWhole: hasWhole) { [came] in came.all.append($0) }
    }
    /// Where the bars of a page of 400 by 320 points are: two lines of four each. The first line is indented, as that of a piece that begins there.
    private static let lines = PictureBars(lines: [.init(frame: CGRect(x: 80, y: 40, width: 280, height: 60), bars: [80...150, 150...220, 220...290, 290...360], space: 5),
                                                   .init(frame: CGRect(x: 40, y: 200, width: 320, height: 60), bars: [40...120, 120...200, 200...280, 280...360], space: 5)])
    /// That page, with a black square in the middle of each bar. `times`: so much sharper than it is shown.
    private func page(_ times: CGFloat = 1, _ bars: PictureBars = lines, height: CGFloat = 320) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        (format.scale, format.opaque) = (1, true)
        return UIGraphicsImageRenderer(size: CGSize(width: 400 * times, height: height * times), format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 400 * times, height: height * times))
            UIColor.black.setFill()
            for line in bars.lines { for bar in line.bars { context.fill(CGRect(x: ((bar.lowerBound + bar.upperBound) / 2 - 10) * times, y: (line.frame.midY - 10) * times, width: 20 * times, height: 20 * times)) } }
        }
    }
    /// A few bars are chosen, and some time goes by.
    private func choose(_ desk: PageDesk, _ bars: Range<Int>, after seconds: Double = 0.7) async {
        desk.chosen = bars
        let prepares = Task { await desk.prepare() }
        await go(seconds)
        // Less than the choice has to stand: as the page does with the next one.
        prepares.cancel()
        await prepares.value
    }
    /// The reader finds one whole note in each bar of the line that it is given, C4 in the first one, and says where it stands; `places` are in the picture that it was given.
    private func finds(_ notes: String, at places: [CGPoint]) {
        let text = notes
        PhotoReader.reader = { [came] picture, _, _, progress in
            guard progress(0.5) else { throw CancellationError() }
            return try await MainActor.run {
                (came.given, came.reads) = (picture, came.reads + 1)
                var sheet = sheet([(0, text)])
                for bar in sheet.bars.indices { sheet.bars[bar].voices[0].events[0].spot = places[bar] }
                return (sheet, ScanFixes(), [], "as it was written")
            }
        }
    }
    /// The bars of the first line in the picture that the reader gets: its left upper corner is 15 points beside the staves and 35 above them.
    private let first = [115, 185, 255, 325].map { CGPoint(x: $0 - 65, y: 70 - 5) }
    private func keys(_ draft: Draft?) -> [Int] { draft?.work.sheet.bars.flatMap { $0.voices.flatMap { $0.events.flatMap { $0.pitches.map(\.key) } } } ?? [] }

    // MARK: The bars are looked for

    /// One line with four bars for both hands, as it is printed.
    private func music() throws -> UIImage {
        let own = Scores.piece(Array(repeating: "C4:4 E4:4 G4:4 E4:4", count: 4).joined(separator: " | "), Array(repeating: "C3:1", count: 4).joined(separator: " | ")), score = try PrintedScore(own.sheet.written(over: nil), title: "", composer: "")
        return UIGraphicsImageRenderer(size: CGSize(width: 840, height: 280), format: UIGraphicsImageRendererFormat()).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 840, height: 280))
            context.cgContext.scaleBy(x: 4, y: 4)
            score.draw(0, in: context.cgContext)
        }
    }

    /// A page as it is printed: its bars are found by its lines alone.
    @Test func theBarsOfAPrintedPageAreFound() async throws {
        PhotoReader.reader = { _, _, _, _ in Issue.record("the lines say it"); throw CancellationError() }
        PieceSearch.seen = [.init(text: "Waltz", x: 0.3, y: 0.05, height: 0.04)]
        let picture = try music()
        let desk = desk(picture, hasWhole: true)
        #expect(desk.row == .looks && desk.title == "The photo" && desk.page == nil)
        await desk.look()
        #expect(desk.bars?.count == 4 && desk.row == .whole && desk.empty == nil && desk.page?.size == picture.size && desk.progress == nil)
        await Scores.until { !desk.seen.words.isEmpty }
        #expect(desk.seen.words.map(\.text) == ["Waltz"])
    }

    /// Who comes back from the editor sees the page at once.
    @Test func whatWasFoundIsNotLookedForAgain() async {
        PhotoReader.reader = { _, _, _, _ in Issue.record("they are there"); throw CancellationError() }
        let desk = desk(page(), bars: Self.lines)
        await desk.look()
        #expect(desk.bars?.count == 8 && desk.row == .tap)
    }

    /// Where the drawing does not tell them, the notes do.
    @Test func theNotesTellTheBarsToo() async {
        finds("C4:1 | D4:1 | E4:1", at: [CGPoint(x: 10, y: 40), CGPoint(x: 30, y: 40), CGPoint(x: 50, y: 40)])
        let desk = desk(Scores.picture())
        await desk.look()
        #expect(desk.bars?.count == 3 && desk.row == .tap && desk.progress == nil)
    }

    /// Other ways are offered then: to write the bars by hand, or the whole piece.
    @Test func aPictureWithoutNotesSaysSo() async {
        PhotoReader.reader = { _, _, _, _ in throw Sheet.Unfit("nothing") }
        let desk = desk(Scores.picture(), hasWhole: true)
        await desk.look()
        #expect(desk.bars?.count == 0 && desk.row == .nothing && desk.progress == nil && desk.problem == nil)
        desk.writeByHand()
        #expect(came.all.count == 1 && came.all.first?.picture == nil && came.all.first?.work.isExercise == true)
    }

    /// The page is left while the notes are read: nobody waits for them.
    @Test func whoLeavesEndsTheSearch() async {
        let began = Questions()
        PhotoReader.reader = { _, _, _, progress in
            began.add(URL(string: "began:")!)
            let end = ContinuousClock.now + .seconds(20)
            while progress(0.5), ContinuousClock.now < end { await Task.yield() }
            throw CancellationError()
        }
        let desk = desk(Scores.picture()), looks = Task { await desk.look() }
        await Scores.until { !began.all.isEmpty && desk.progress == 0.5 }
        #expect(desk.progress == 0.5 && desk.row == .looks)
        desk.stop()
        #expect(desk.progress == 0.5, "no bar is chosen yet: the search goes on")
        looks.cancel()
        await looks.value
        #expect(desk.bars == nil && desk.progress == nil)
    }

    /// Left before the lines were looked at: the reader, which takes long, does not begin.
    @Test func whoLeavesAtOnceAsksNoReader() async {
        let began = Questions()
        PhotoReader.reader = { _, _, _, _ in began.add(URL(string: "began:")!); throw Sheet.Unfit("nothing") }
        let desk = desk(Scores.picture()), looks = Task { await desk.look() }
        looks.cancel()
        await looks.value
        #expect(began.all.isEmpty && desk.bars == nil && desk.progress == nil)
    }

    /// Two pages of one go, photographed on their side, the second one without music.
    @Test func severalPagesAreTurnedAndLookedAt() async throws {
        let printed = try music(), turned = try #require(printed.cgImage.flatMap { ScanTurn.turned($0, 1) }.map { UIImage(cgImage: $0) })
        let blank = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 100), format: UIGraphicsImageRendererFormat()).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 400, height: 100))
        }
        Log.on = true
        let desk = desk(PhotoReader.joined([turned, blank]))
        await desk.look()
        #expect(desk.bars?.count == 4 && desk.seen.empty == [2] && desk.seen.sharp?.size == CGSize(width: 840, height: 380))
        #expect(Log.lines.contains { $0.hasSuffix("page 1 is turned by 3 quarters") })
        Log.on = false
    }

    @Test(arguments: [([], nil), ([2], "No notes were found on page 2."), ([1, 3], "No notes were found on page 1, 3.")] as [([Int], String?)]) func pagesWithoutNotesAreNamed(_ empty: [Int], _ text: String?) {
        let desk = desk(page(), bars: Self.lines)
        desk.seen.empty = empty
        #expect(desk.empty == text)
    }

    // MARK: Some are chosen

    /// From the photo in Learn a piece the whole page can become a piece: that is asked first. A tap on a bar answers it, too.
    @Test func theWholePieceOrSomeBars() async {
        let desk = desk(page(), hasWhole: true, bars: Self.lines)
        #expect(desk.row == .whole && desk.title == "The photo")
        desk.isFew = true
        #expect(desk.row == .tap && desk.title == "Choose the bars")
        let other = self.desk(page(), hasWhole: true, bars: Self.lines)
        await choose(other, 2..<4, after: 0.1)
        #expect(other.row == .chosen(2) && other.title == "Choose the bars")
        other.chosen = nil
        #expect(other.row == .tap, "it is not asked again")
        #expect(self.desk(page(), bars: Self.lines).title == "Choose the bars", "an exercise has no whole piece")
    }

    /// They are read as soon as the choice stands, and shown when they are asked for.
    @Test func whatIsChosenIsReadAhead() async throws {
        finds("C4:1 | D4:1 | E4:1 | F4:1", at: first)
        let desk = desk(page(), bars: Self.lines)
        await choose(desk, 1..<3)
        await desk.reading?.task.value
        #expect(came.all.isEmpty && !desk.isAsked)
        desk.ask()
        let draft = try #require(came.all.first)
        #expect(came.all.count == 1 && keys(draft) == [62, 64] && draft.work.isExercise == true && draft.work.source == .picture && draft.isNew && draft.photo == 1 && !desk.isAsked)
        #expect(draft.work.sheet.title.hasPrefix("Photo of "))
        #expect(draft.kept?.few == 1..<3 && draft.kept?.pages.map(\.text) == ["as it was written"])
    }

    /// Asked for before they are read: they come as soon as they are there.
    @Test func whatIsAskedForComesWhenItIsRead() async {
        finds("C4:1 | D4:1 | E4:1 | F4:1", at: first)
        let desk = desk(page(), bars: Self.lines)
        desk.chosen = 0..<1
        desk.ask()
        #expect(came.all.isEmpty && desk.isAsked && desk.progress == 0)
        await desk.reading?.task.value
        #expect(keys(came.all.first) == [60] && !desk.isAsked)
    }

    /// A finger that still draws changes the choice from bar to bar: only the last one is read.
    @Test func onlyTheLastChoiceIsRead() async {
        let reads = Questions()
        PhotoReader.reader = { _, _, _, _ in reads.add(URL(string: "read:")!); throw Sheet.Unfit("nothing") }
        let desk = desk(page(), bars: Self.lines)
        desk.chosen = 0..<1
        let first = Task { await desk.prepare() }
        await go(0.4)
        #expect(desk.reading == nil)
        first.cancel()
        await first.value
        await choose(desk, 0..<2)
        await desk.reading?.task.value
        #expect(reads.all.count == 1)
    }

    /// Another choice, or none: what was read of the last one goes.
    @Test func anotherChoiceForgetsWhatWasRead() async {
        finds("C4:1 | D4:1 | E4:1 | F4:1", at: first)
        let desk = desk(page(), bars: Self.lines)
        await choose(desk, 1..<3)
        await desk.reading?.task.value
        desk.chosen = 3..<4
        let prepares = Task { await desk.prepare() }
        await go(0.1)
        desk.ask()
        await desk.reading?.task.value
        prepares.cancel()
        await prepares.value
        #expect(keys(came.all.first) == [65] && came.all.count == 1)
    }

    /// Asked for while the choice still settles, and once more: read at once, and not a second time.
    @Test func whatIsAskedForIsReadOnce() async {
        finds("C4:1 | D4:1 | E4:1 | F4:1", at: first)
        let desk = desk(page(), bars: Self.lines)
        desk.chosen = 1..<3
        let prepares = Task { await desk.prepare() }
        await go(0.3)
        desk.ask()
        let reading = desk.reading?.task
        desk.ask()
        await go(0.5)
        await prepares.value
        await reading?.value
        await desk.reading?.task.value
        #expect(came.reads == 1 && came.all.count == 1)
    }

    /// For as long as the page is open.
    @Test func howFarTheReadingIsIsShown() async {
        PhotoReader.reader = { _, _, _, progress in
            let end = ContinuousClock.now + .seconds(20)
            while progress(0.25), ContinuousClock.now < end { await Task.yield() }
            throw CancellationError()
        }
        let desk = desk(page(), bars: Self.lines)
        desk.chosen = 1..<3
        desk.ask()
        await Scores.until { desk.progress == 0.25 }
        let reading = desk.reading?.task
        #expect(desk.progress == 0.25 && desk.isAsked)
        desk.stop()
        await reading?.value
        #expect(desk.progress == nil && desk.problem == nil)
    }

    /// "Stop" takes back the question alone: what was read stays for the next one. Nobody is answered who did not ask.
    @Test func aQuestionCanBeTakenBack() async {
        finds("C4:1 | D4:1 | E4:1 | F4:1", at: first)
        let desk = desk(page(), bars: Self.lines)
        desk.chosen = 1..<2
        desk.ask()
        desk.isAsked = false
        await desk.reading?.task.value
        #expect(came.all.isEmpty && desk.problem == nil)
        desk.ask()
        #expect(came.all.count == 1)
    }

    /// Nothing was read: said to the one who asked, and otherwise tried once more when somebody asks.
    @Test func barsThatCannotBeReadAreSaidToWhoAsks() async {
        PhotoReader.reader = { _, _, _, _ in throw Sheet.Unfit("nothing") }
        let desk = desk(page(), bars: Self.lines)
        await choose(desk, 1..<2)
        await desk.reading?.task.value
        #expect(desk.problem == nil && desk.reading == nil)
        desk.ask()
        #expect(desk.reading != nil)
        await desk.reading?.task.value
        #expect(desk.problem == "No notes were found in it. Take each page by itself, from straight above and so close that it fills the picture, and wait until its lines are sharp." && !desk.isAsked && came.all.isEmpty)
    }

    /// Notes were found, and none in the chosen bars.
    @Test func notesOfOtherBarsDoNotCount() async {
        finds("C4:1", at: [first[0]])
        let desk = desk(page(), bars: Self.lines)
        desk.chosen = 3..<4
        desk.ask()
        await desk.reading?.task.value
        #expect(came.all.isEmpty && desk.problem != nil)
    }

    /// Found by the notes of a picture that the reader turned, bars can lie beside the page; and a page can be empty. There is nothing to read then.
    @Test(arguments: [CGSize(width: 400, height: 320), CGSize(width: 60, height: 80), .zero]) func barsBesideThePageAreNotRead(_ size: CGSize) async {
        finds("C4:1 | D4:1 | E4:1 | F4:1", at: first)
        let lines = PictureBars(lines: Self.lines.lines.map { .init(frame: $0.frame.offsetBy(dx: 400, dy: 0), bars: $0.bars.map { $0.lowerBound + 400...$0.upperBound + 400 }, space: $0.space) })
        let desk = desk(size == .zero ? UIImage() : Scores.picture(Int(size.width), Int(size.height)), bars: lines)
        desk.chosen = 4..<6
        desk.ask()
        await desk.reading?.task.value
        #expect(came.reads == 0 && came.all.isEmpty && desk.problem?.hasPrefix("No notes were found in it.") == true && !desk.isAsked && desk.progress == nil)
    }

    /// The line goes on beyond the edge of the photo: what is there of it is read.
    @Test func aLineThatIsCutOffIsReadAsFarAsItGoes() async {
        finds("C4:1 | D4:1 | E4:1 | F4:1", at: first)
        let desk = desk(Scores.picture(200, 90), bars: Self.lines)
        desk.chosen = 1..<2
        desk.ask()
        await desk.reading?.task.value
        #expect(came.given?.size == CGSize(width: 135, height: 85) && keys(came.all.first) == [62] && came.all.first?.picture?.size == CGSize(width: 135, height: 85))
    }

    /// The page is left while they are read.
    @Test func whoLeavesEndsTheReading() async {
        finds("C4:1 | D4:1 | E4:1 | F4:1", at: first)
        let desk = desk(page(), bars: Self.lines)
        desk.chosen = 1..<2
        desk.ask()
        let reading = desk.reading?.task
        desk.stop()
        await reading?.value
        #expect(came.all.isEmpty && desk.problem == nil && desk.progress == nil && !desk.isAsked)
    }

    // MARK: The picture beside the notes

    /// How light a place of a picture is, from 0 to 255.
    private func light(_ picture: UIImage?, _ x: Int, _ y: Int) -> Int? {
        guard let point = picture?.cgImage?.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)) else { return nil }
        var out: [UInt8] = [7]
        CGContext(data: &out, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 1, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)?.draw(point, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return Int(out[0])
    }

    /// Only the line on which they stand is there, and paper lies over the bars that were not chosen.
    @Test func otherBarsAreCovered() async throws {
        finds("C4:1 | D4:1 | E4:1 | F4:1", at: first)
        let desk = desk(page(), bars: Self.lines)
        desk.chosen = 1..<3
        desk.ask()
        await desk.reading?.task.value
        let picture = try #require(came.all.first?.picture)
        #expect(picture.size == CGSize(width: 310, height: 130))
        #expect(first.map { light(picture, Int($0.x), Int($0.y)) } == [255, 0, 0, 255])
        #expect(first.map { light(came.given, Int($0.x), Int($0.y)) } == [0, 0, 0, 0], "the reader sees the whole line, with its clef and its key")
    }

    /// Small notes are read from the photo itself, not from the smaller picture on the screen; wider than 2600 points the reader takes none.
    @Test(arguments: [(2, 572), (10, 2600)]) func theBarsAreReadAsSharpAsThePhotoIs(_ times: CGFloat, _ width: CGFloat) async throws {
        // A low line, so that little is drawn: with 3 points beside it, and 7 above it.
        let low = PictureBars(lines: [.init(frame: CGRect(x: 80, y: 20, width: 280, height: 20), bars: [80...150, 150...220, 220...290, 290...360], space: 1)]), scale = width / 286
        let places = [115, 185, 255, 325].map { CGPoint(x: CGFloat($0 - 77) * scale, y: 17 * scale) }
        finds("C4:1 | D4:1 | E4:1 | F4:1", at: places)
        let desk = desk(page(1, low, height: 60), bars: low)
        desk.seen.sharp = page(times, low, height: 60)
        desk.chosen = 2..<3
        desk.ask()
        await desk.reading?.task.value
        let picture = try #require(came.all.first?.picture)
        #expect(came.given?.size.width == width && picture.size.width == width && keys(came.all.first) == [64])
        #expect(places.map { light(picture, Int($0.x), Int($0.y)) } == [255, 255, 0, 255])
    }

    /// The metre stands at the beginning of the piece alone: that bar goes to the reader above the chosen line, and is covered afterwards.
    @Test func theFirstBarGoesAlongForItsMetre() async throws {
        // Above the line stand 130 points with the first bar of the page.
        finds("C4:1 | D4:1 | E4:1 | F4:1", at: [80, 160, 240, 320].map { CGPoint(x: $0 - 25, y: 130 + 230 - 165) })
        let desk = desk(page(), bars: Self.lines)
        desk.chosen = 5..<6
        desk.ask()
        await desk.reading?.task.value
        let draft = try #require(came.all.first), picture = try #require(draft.picture)
        #expect(keys(draft) == [62] && picture.size == CGSize(width: 350, height: 260))
        #expect([50, 120, 190].map { light(came.given, $0, 65) } == [0, 0, 255] && [50, 120, 190].map { light(picture, $0, 65) } == [255, 255, 255])
        #expect([55, 135, 215, 295].map { light(picture, $0, 195) } == [255, 0, 255, 255])
    }

    /// A title stands over the music, not in it.
    @Test func theNameStandsOverTheMusic() async {
        finds("C4:1 | D4:1 | E4:1 | F4:1", at: first)
        for (y, isName) in [(0.05, true), (0.3, false)] {
            let desk = desk(page(), bars: Self.lines)
            desk.seen.words = [.init(text: "Mondscheinsonate", x: 0.3, y: y, height: 0.04)]
            desk.chosen = 1..<2
            desk.ask()
            await desk.reading?.task.value
            #expect(came.all.last?.names.isEmpty == !isName && came.all.last?.work.sheet.title.hasPrefix("Photo of ") == !isName)
        }
    }
}

/// The way to an exercise from a few bars, and the exercises that are there.
@MainActor struct FewBarsDeskTests {
    init() { begin(); Scores.none(); (Log.on, Log.lines) = (false, []) }

    // MARK: The way

    /// The editor is left without saving: of a photo other bars can be chosen; the whole piece, and what was written by hand, is given up with it.
    @Test func whoLeavesTheEditorSeesTheBarsAgain() {
        let desk = FewBarsDesk(.picture(Scores.picture())), exercise = Scores.piece(Scores.twoBars).exercise(0..<1)
        #expect(desk.draft == nil)
        desk.draft = Draft(exercise, isNew: true)
        #expect(!desk.leaves(nil) && desk.draft == nil)
        desk.draft = Draft(exercise, isNew: true)
        #expect(desk.leaves(exercise))
        desk.takeWhole(Scores.picture())
        #expect(desk.draft?.isNew == true && desk.draft?.picture != nil && desk.draft?.work.isExercise != true && desk.leaves(nil))
    }

    /// An exercise that was not confirmed opens in the editor at once.
    @Test func aDraftOpensAtOnce() {
        let desk = FewBarsDesk(.draft(Draft(Scores.piece(Scores.twoBars).exercise(0..<1), isNew: true)))
        #expect(desk.draft != nil && desk.leaves(nil))
        #expect(FewBarsDesk(.pieces).draft == nil)
    }

    @Test func thePiecesAreSearched() {
        Scores.piece(Scores.twoBars, title: "Waltz", composer: "Chopin")
        Scores.piece(Scores.twoBars, title: "Nocturne", composer: "Field")
        #expect(Set(FewBarsDesk.pieces("").map(\.title)) == ["Waltz", "Nocturne"] && FewBarsDesk.pieces("chopin").map(\.title) == ["Waltz"] && FewBarsDesk.pieces("noct").map(\.title) == ["Nocturne"] && FewBarsDesk.pieces("rondo").isEmpty)
        #expect(FewBarsDesk.pieces("waltz").map(FewBarsDesk.about) == ["Chopin · 2 bars"] && FewBarsDesk.about(Scores.piece("C4:1")) == "1 bar")
    }

    // MARK: The exercises that are there

    private let own = OwnExercises()
    private func exercise() throws -> (work: Work, excerpt: Excerpt) {
        let work = Scores.piece(Scores.twoBars, title: "Waltz").exercise(0..<2)
        Pieces.shared.save(work)
        return (work, try #require(work.excerpts.first))
    }

    /// How long it is, its key, and how far it is.
    @Test(arguments: [(0, "2 bars · C · not clean yet"), (0.745, "2 bars · C · clean at 75% of the tempo"), (1, "2 bars · C · clean at 100% of the tempo")]) func whatStandsUnderAnExercise(_ clean: Double, _ text: String) throws {
        let (work, excerpt) = try exercise()
        #expect(OwnExercises.about(excerpt, of: work, try Scores.course(clean: [excerpt.id: clean])) == text)
    }

    @Test func anExerciseThatHadItsTurnRests() throws {
        let (work, excerpt) = try exercise(), course = try Scores.course()
        for one in course.exercises(in: excerpt.id) { Speeds.shared.take(one.id, one.keys, tempo: one.goal, due: Date.days(since: 2026) + 3, Settings().push) }
        #expect(OwnExercises.about(excerpt, of: work, course) == "2 bars · C · rests until tomorrow")
    }

    /// It alone is practised; one that had its turn today is played anyway.
    @Test(arguments: [true, false]) func anExerciseBegins(_ anyway: Bool) throws {
        let (_, excerpt) = try exercise(), course = try Scores.course()
        own.begin(excerpt.id, course, anyway: anyway)
        #expect(own.plays && own.anyway == anyway && own.isCovered && course.focus == excerpt.id)
    }

    /// Its progress goes with it, and that of no other one.
    @Test func aDeletedExerciseTakesItsProgressWithIt() throws {
        let (work, excerpt) = try exercise(), (_, other) = try exercise(), course = try Scores.course(clean: [excerpt.id: 0.8, other.id: 0.8])
        own.delete(work, course, Settings())
        #expect(Pieces.shared[work.id] == nil && Pieces.shared.exercises.count == 1 && course.pace(of: excerpt.id) == 0 && course.pace(of: other.id) == 0.8 && course.parts == [other.id])
    }

    @Test func itsNotesAreChangedBesideTheirPicture() throws {
        let (work, _) = try exercise()
        own.change(work)
        #expect(own.changed?.work.id == work.id && own.changed?.isNew == false && own.changed?.picture == nil && own.isCovered)
        Pieces.shared.save(picture: try #require(Scores.picture().jpegData(compressionQuality: 0.9)), of: work.id)
        Pieces.shared.flush()
        own.change(work)
        #expect(own.changed?.picture != nil)
    }

    // MARK: A new one

    @Test func aPictureOfThePhotosIsTaken() async throws {
        let data = Scores.picture().jpegData(compressionQuality: 0.9)
        await own.take(photo: { data })
        guard case .picture = own.source else { Issue.record("\(String(describing: own.source))"); return }
        #expect(own.problem == nil)
        let other = OwnExercises()
        await other.take(photo: { nil })
        #expect(other.source == nil && other.problem?.hasPrefix("The picture was not opened: ") == true)
    }

    /// The system ended the app while it was corrected. A piece that was not confirmed comes back in Learn a piece, and not here.
    @Test func anExerciseThatWasNotConfirmedComesBack() throws {
        let course = try Scores.course(), (_, excerpt) = try exercise()
        own.appear(course, Settings())
        #expect(own.source == nil && course.parts == [excerpt.id], "those that are there are asked")
        Draft.keep(Scores.piece(Scores.twoBars), isNew: true)
        own.appear(course, Settings())
        #expect(own.source == nil)
        Draft.keep(Scores.piece(Scores.twoBars, title: "Waltz").exercise(0..<1), isNew: true)
        own.appear(course, Settings())
        guard case .draft(let draft) = own.source else { Issue.record("\(String(describing: own.source))"); return }
        #expect(draft.work.isExercise == true)
        own.source = .hand
        own.appear(course, Settings())
        guard case .draft(let other) = own.source else { return }
        #expect(other.work.id != draft.work.id, "what is open stays open")
    }

    /// Practised at once, when the page above it has gone; or only kept.
    @Test func aNewExerciseBeginsOrIsKept() async throws {
        let course = try Scores.course(), (work, excerpt) = try exercise()
        own.keep(work, false, course, Settings())
        await go(1)
        #expect(!own.plays && course.parts == [excerpt.id] && course.focus == nil, "it is among the passages")
        own.anyway = true
        own.keep(work, true, course, Settings())
        await go(0.5)
        #expect(!own.plays && course.focus == excerpt.id)
        await go(0.2)
        #expect(own.plays && !own.anyway)
    }
}
