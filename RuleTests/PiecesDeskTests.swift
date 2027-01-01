import Foundation
import PDFKit
import Testing

/// The page "Learn a piece": what stands there and in which state, what is done with a passage or a piece, and what comes in from Files, Photos, the camera and other apps.
@MainActor struct PiecesDeskTests {
    init() { begin(); Scores.none() }

    private func desk(known: [String] = [], clean: [String: Double] = [:]) throws -> PiecesDesk { PiecesDesk(try Scores.course(known: known, clean: clean)) }
    /// With a reader of pictures in this copy of the app.
    private func reads() { PhotoReader.reader = { _, _, _, _ in throw Sheet.Unfit("not asked") } }

    // MARK: What stands there

    @Test func withoutAPassageNothingCanBegin() throws {
        Scores.piece(Scores.twoBars)
        let desk = try desk()
        #expect(desk.isEmpty && !desk.hasCourse && !desk.hasPassages && desk.note == nil)
        #expect(desk.help == "Add a piece and mark the bars that go wrong: you practise them here, and in Automatic practice, in every key.")
    }

    @Test func aPassageCanBegin() throws {
        let piece = Scores.piece(Scores.twoBars)
        Pieces.shared.add(0..<1, of: piece.id)
        let desk = try desk()
        #expect(!desk.isEmpty && desk.hasCourse && desk.hasPassages && desk.note == nil)
    }

    /// Switched off, they stand there without the course: they can be switched on again.
    @Test func passagesThatAreOffStayInSight() throws {
        let piece = Scores.piece(Scores.twoBars), one = try #require(Pieces.shared.add(0..<1, of: piece.id)), desk = try desk()
        desk.turn(one, of: try #require(Pieces.shared[piece.id]), false)
        #expect(desk.isEmpty && !desk.hasCourse && desk.hasPassages && desk.note == nil)
        #expect(Pieces.shared[piece.id]?.excerpts.map(\.isOn) == [false])
        desk.turn(one, of: try #require(Pieces.shared[piece.id]), true)
        #expect(!desk.isEmpty && desk.hasCourse && Pieces.shared[piece.id]?.excerpts.map(\.isOn) == [true])
    }

    /// The other passages of the piece stay as they are.
    @Test func onlyThePassageThatIsTappedIsSwitchedOff() throws {
        let piece = Scores.piece(Scores.twoBars)
        Pieces.shared.add(0..<1, of: piece.id)
        let two = try #require(Pieces.shared.add(1..<2, of: piece.id)), desk = try desk()
        desk.turn(two, of: try #require(Pieces.shared[piece.id]), false)
        #expect(Pieces.shared[piece.id]?.excerpts.map(\.isOn) == [true, false])
        #expect(desk.course.own == [piece.id + "/1"])
    }

    /// An exercise made in Scales and exercises is practised there, and not here.
    @Test func exercisesOfTechniqueAreNoPassagesHere() throws {
        Pieces.shared.save(Scores.piece(Scores.twoBars).exercise(0..<1))
        let desk = try desk()
        #expect(desk.isEmpty && !desk.hasPassages)
    }

    @Test func whenAllHadTheirTurnItRestsUntilTomorrow() throws {
        let piece = Scores.piece(Scores.twoBars), own = try #require(Pieces.shared.add(0..<2, of: piece.id)), desk = try desk()
        for one in desk.course.exercises(in: own.id) { Speeds.shared.take(one.id, one.keys, tempo: one.goal, due: Date.days(since: 2026) + 3, Settings().push) }
        #expect(desk.isEmpty && desk.hasCourse)
        #expect(desk.note == "Everything rests until tomorrow.")
        // One more passage is there to be begun.
        Pieces.shared.add(0..<1, of: piece.id)
        desk.adopt()
        #expect(!desk.isEmpty && desk.note == nil)
    }

    @Test func aPassageSaysHowFarItIs() throws {
        let piece = Scores.piece(Scores.fourBars), own = try #require(Pieces.shared.add(1..<3, of: piece.id))
        #expect(try desk().about(own, of: piece) == "0 of 17 known · not clean yet")
        #expect(try desk(known: ["\(own.id):7", "\(own.id):8"], clean: [own.id: 0.834]).about(own, of: piece) == "2 of 17 known · clean at 83% of the tempo")
        #expect(try desk(clean: [own.id: 1]).about(own, of: piece) == "0 of 17 known · clean at 100% of the tempo")
    }

    /// Neither from memory nor within the piece, if the player does not want that.
    @Test func whatIsSwitchedOffIsNotCounted() throws {
        let piece = Scores.piece(Scores.fourBars), own = try #require(Pieces.shared.add(1..<3, of: piece.id))
        (Store.shared.settings.playing.heart, Store.shared.settings.playing.within) = (false, false)
        #expect(try desk(known: ["\(own.id):7", "\(own.id):heart"]).about(own, of: piece) == "1 of 15 known · not clean yet")
    }

    /// From the lowest to the highest key: any other key would leave the keyboard.
    @Test func aPassageSaysWhichKeysAreLeftOut() throws {
        let wide = Scores.piece("A0:2 C8:2"), all = try #require(Pieces.shared.add(0..<1, of: wide.id))
        #expect(try desk().about(all, of: wide) == "0 of 2 known · not clean yet · in 1 of 15 keys: the others would leave the keyboard")
        let low = Scores.piece("C0:1"), none = try #require(Pieces.shared.add(0..<1, of: low.id))
        #expect(try desk().about(none, of: low) == "0 of 0 known · not clean yet · off the keyboard")
    }

    @Test func aPieceSaysWhatItIs() throws {
        let desk = try desk()
        #expect(desk.about(Scores.piece("C4:1")) == "C · 1 bar")
        #expect(desk.about(Scores.piece(Scores.twoBars, composer: "Nobody") { $0.sheet.bars[0].sharps = 1 }) == "Nobody · G · 2 bars")
    }

    @Test func aPieceSaysHowManyBarsAreWeak() throws {
        let desk = try desk()
        #expect(desk.weak(Scores.piece(Scores.fourBars)) == nil)
        #expect(desk.weak(Scores.piece(Scores.fourBars) { for bar in [0, 1, 3] { $0.plays[bar] = [.init(share: 0.5), .init(share: 0.5)] } }) == "3 weak")
    }

    @Test func pagesSayWhereTheyAreFrom() throws {
        let day = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 5))), written = day.formatted(date: .abbreviated, time: .omitted), desk = try desk()
        #expect(desk.about(Scores.taken(12, added: day)) == "Files · 12 pages · " + written)
        #expect(desk.about(Scores.taken(1, added: day)) == "Files · 1 page · " + written)
        #expect(desk.about(Scores.taken(place: "", added: day)) == written)
    }

    /// The pedal starts nothing under another page.
    @Test func whateverLiesAboveCoversIt() throws {
        let desk = try desk()
        #expect(!desk.isCovered)
        desk.write(); #expect(desk.isCovered); desk.draft = nil
        desk.page = .pieces; #expect(desk.isCovered); desk.page = nil
        desk.pages = Scores.taken(); #expect(desk.isCovered); desk.pages = nil
        desk.shelf = try Scores.shelf("Own", "My scores", []); #expect(desk.isCovered); desk.shelf = nil
        desk.showsFiles = true; #expect(desk.isCovered); desk.showsFiles = false
        desk.showsCamera = true; #expect(desk.isCovered); desk.showsCamera = false
        desk.showsChords = true; #expect(desk.isCovered); desk.showsChords = false
        #expect(!desk.isCovered)
    }

    // MARK: Deleting

    /// Its progress goes with it: the same bars, chosen again, begin anew. The other passage keeps its own.
    @Test func aDeletedPassageBeginsAnew() throws {
        let piece = Scores.piece(Scores.twoBars), one = try #require(Pieces.shared.add(0..<1, of: piece.id)), two = try #require(Pieces.shared.add(1..<2, of: piece.id))
        let desk = try desk(known: ["\(one.id):7", "\(two.id):7"], clean: [one.id: 0.8, two.id: 0.9])
        desk.delete(one, of: try #require(Pieces.shared[piece.id]))
        #expect(Pieces.shared[piece.id]?.excerpts.map(\.id) == [two.id] && desk.course.own == [two.id])
        #expect(desk.course["\(one.id):7"].stage == .waiting && desk.course.pace(of: one.id) == 0)
        #expect(desk.course["\(two.id):7"].stage == .known && desk.course.pace(of: two.id) == 0.9)
    }

    /// Nor does what was played of it today come back when the app starts again: both hands in its own key are part of it. The other passage goes on where it stood.
    @Test func aDeletedPassageStaysGoneAtTheNextStart() throws {
        let piece = Scores.piece(Scores.twoBars), one = try #require(Pieces.shared.add(0..<1, of: piece.id)), two = try #require(Pieces.shared.add(1..<2, of: piece.id))
        func start() { Speeds.shared = Speeds(); Speeds.shared.today = { 5 } }
        func climb(_ id: String) throws -> Climb { try #require(Speeds.shared.climb(id, [7], start: 60, reads: false, Push())) }
        func play(_ id: String) throws {
            var climb = try climb(id)
            _ = climb.count(.clean, Push())
            _ = Speeds.shared.keep(climb, of: id, clean: 60)
        }
        start()
        try play(one.id); try play(one.id + "~own"); try play(two.id)
        try #require(try climb(one.id).tempo == 80)
        try desk().delete(one, of: try #require(Pieces.shared[piece.id]))
        start()
        #expect(try climb(one.id).tempo == 60 && climb(one.id + "~own").tempo == 60 && climb(two.id).tempo == 80)
        #expect(!Speeds.shared.knows(one.id) && Speeds.shared.climbs(today: one.id).isEmpty && Speeds.shared.knows(two.id))
    }

    @Test func aDeletedPieceTakesItsPassagesWithIt() throws {
        let piece = Scores.piece(Scores.twoBars), other = Scores.piece(Scores.twoBars), own = try #require(Pieces.shared.add(0..<1, of: piece.id)), stays = try #require(Pieces.shared.add(0..<1, of: other.id))
        let desk = try desk(known: ["\(own.id):7", "\(stays.id):7"], clean: [own.id: 0.8, stays.id: 0.9])
        desk.delete(piece)
        #expect(Pieces.shared.listed.map(\.id) == [other.id] && desk.course.own == [stays.id])
        #expect(desk.course["\(own.id):7"].stage == .waiting && desk.course.pace(of: own.id) == 0)
        #expect(desk.course["\(stays.id):7"].stage == .known && desk.course.pace(of: stays.id) == 0.9)
    }

    /// Its performances go with it, those of another piece stay.
    @Test func aDeletedPieceTakesItsPerformancesWithIt() throws {
        let piece = Scores.piece(Scores.twoBars), other = Scores.piece(Scores.twoBars), before = Takes.shared
        defer { Takes.shared = before }
        Takes.shared = Takes(scratch.appending(path: UUID().uuidString))
        for own in [piece, other] { Takes.shared.add(.init(day: 1, work: own.id, title: own.title, verdict: .init(), line: "", more: "", isRight: true), [], pedal: []) }
        try desk().delete(piece)
        #expect(Takes.shared.of(piece.id).isEmpty && Takes.shared.of(other.id).count == 1)
    }

    // MARK: The page opens

    @Test func whatWasNotConfirmedComesBack() throws {
        let left = Work(id: "left0001", sheet: sheet([(0, Scores.twoBars)]), source: .hand)
        Draft.keep(left, isNew: true)
        let desk = try desk()
        desk.appear()
        #expect(desk.draft?.work == left && desk.draft?.isNew == true)
        #expect(Inbox.shared.isOpen)
    }

    /// That one comes back in Scales and exercises.
    @Test func anExerciseThatWasNotConfirmedDoesNotComeBackHere() throws {
        Draft.keep(Work(id: "left0001", sheet: sheet([(0, Scores.twoBars)]), source: .hand, isExercise: true), isNew: true)
        let desk = try desk()
        desk.appear()
        #expect(desk.draft == nil && !desk.isCovered)
    }

    @Test func whatIsOpenIsNotReplacedByWhatWasLeft() throws {
        Draft.keep(Work(id: "left0001", sheet: sheet([(0, Scores.twoBars)]), source: .hand), isNew: true)
        let desk = try desk()
        desk.write()
        let open = desk.draft?.id
        desk.appear()
        #expect(open != nil && desk.draft?.id == open)
        (desk.draft, desk.page) = (nil, .pieces)
        desk.appear()
        #expect(desk.draft == nil)
    }

    /// A piece changed on its own page, and one passage was practised alone: the page has all of them again.
    @Test func thePageHasAllPassagesAgain() throws {
        let piece = Scores.piece(Scores.twoBars), one = try #require(Pieces.shared.add(0..<1, of: piece.id)), desk = try desk()
        desk.course.focus(on: one.id)
        Pieces.shared.add(1..<2, of: piece.id)
        desk.appear()
        #expect(desk.course.focus == nil && desk.course.own == [piece.id + "/1", piece.id + "/2"])
    }

    @Test func byHandAnEmptyBarOpens() throws {
        let desk = try desk()
        desk.write()
        let draft = try #require(desk.draft), bar = try #require(draft.work.sheet.bars.first)
        #expect(draft.isNew && draft.work.source == .hand && draft.work.sheet.bars.count == 1 && draft.work.isExercise != true)
        #expect(bar.clefs == [.treble, .bass] && bar.time == Sheet.Time() && bar.sharps == 0)
        #expect(Pieces.shared.all.isEmpty, "nothing is kept before it is confirmed")
    }

    // MARK: Ready scores

    @Test func aReadyScoreIsAPieceToBeMarked() throws {
        let shelf = try Scores.shelf("Studies", "Studies", [.init(id: "1", title: "First study", composer: "Nobody")]), desk = try desk()
        desk.open(shelf.entries[0], of: shelf)
        let piece = try #require(Pieces.shared.listed.first)
        #expect(piece.title == "First study" && piece.sheet.composer == "Nobody" && piece.sheet.bars.count == 3 && piece.excerpts.isEmpty)
        #expect(desk.problem == nil && desk.isEmpty)
    }

    /// The whole of it is one exercise.
    @Test func aStudyThatIsOneExerciseCanBeginAtOnce() throws {
        let shelf = try Scores.shelf("Studies", "Studies", [.init(id: "1", title: "First study", whole: true)]), desk = try desk()
        desk.open(shelf.entries[0], of: shelf)
        #expect(!desk.isEmpty && desk.course.own == ["studies-1/1"])
    }

    @Test func aScoreThatCannotBeShownSaysSo() throws {
        let shelf = try Scores.shelf("Own", "My scores", [.init(id: "1", title: "Broken", text: Data("no music".utf8))]), desk = try desk()
        desk.open(shelf.entries[0], of: shelf)
        #expect(desk.problem == "“Broken” cannot be shown." && Pieces.shared.all.isEmpty)
    }

    private func studies(_ id: String) throws -> Pieces.Shelf {
        try Scores.shelf(id, "Studies", [.init(id: "1", title: "Running", composer: "Berg, Anna"), .init(id: "2", title: "Leaping", composer: "Adler, Karl"), .init(id: "3", title: "Turning", composer: "Berg, Anna"), .init(id: "4", title: "Scales", composer: "Berg, Anna", group: "Warming up")])
    }

    /// Below their headings, as the file has them; the composer stands beside a title only where the heading is another one.
    @Test func aShelfStandsInItsParts() throws {
        let shelf = try studies("Studies"), all = shelf.parts("")
        #expect(all.map(\.heading) == ["Berg, Anna", "Adler, Karl", "Warming up"])
        #expect(all.map { $0.entries.map(\.title) } == [["Running", "Turning"], ["Leaping"], ["Scales"]])
        #expect(shelf.entries.map(shelf.beside) == ["", "", "", "Berg, Anna"])
    }

    @Test func theUsersOwnScoresAreOneList() throws {
        let shelf = try studies("Own"), all = shelf.parts("")
        #expect(all.map(\.heading) == [nil] && all[0].entries.map(\.title) == ["Running", "Leaping", "Turning", "Scales"])
        #expect(shelf.entries.map(shelf.beside) == ["Berg, Anna", "Adler, Karl", "Berg, Anna", "Berg, Anna"])
    }

    @Test(arguments: [("leap", ["Leaping"]), ("BERG", ["Running", "Turning", "Scales"]), ("warming", ["Scales"]), ("turning berg", ["Turning"]), ("zither", [])]) func aShelfIsSearched(_ words: String, _ titles: [String]) throws {
        let found = try studies("Studies").parts(words)
        #expect(found.flatMap(\.entries).map(\.title) == titles && found.allSatisfy { !$0.entries.isEmpty })
        #expect(try studies("Own").parts(words)[0].entries.map(\.title) == titles)
    }

    // MARK: Files

    @Test func aPictureAsksForItsBars() throws {
        reads()
        let desk = try desk()
        desk.take(.success(try Scores.file(try #require(Scores.picture().jpegData(compressionQuality: 1)), "page.jpg")))
        guard case .picture(let picture) = desk.page else { Issue.record("no picture opens"); return }
        #expect(picture.size == CGSize(width: 60, height: 80) && desk.problem == nil)
        #expect(Originals.shared.all.isEmpty && Pieces.shared.all.isEmpty)
    }

    @Test func aPDFOpensAsPages() throws {
        reads()
        let desk = try desk()
        desk.take(.success(try Scores.file(Scores.pages(2), "Two songs.pdf")))
        #expect(desk.pages?.title == "Two songs" && desk.pages?.count == 2 && desk.pages?.place == "Files" && desk.pages?.name == "Two songs.pdf")
        #expect(desk.page == nil && desk.problem == nil && Originals.shared.loose.map(\.id) == [desk.pages?.id])
    }

    @Test func aFileWithNotesIsAPieceAtOnce() throws {
        let desk = try desk()
        desk.take(.success(try Scores.file(Scores.notes(), "Evening.musicxml")))
        #expect(Pieces.shared.listed.map(\.title) == ["Evening"] && Pieces.shared.listed.first?.sheet.bars.count == 3)
        #expect(desk.problem == nil && !desk.isCovered)
    }

    /// The name in the file goes before that of the file.
    @Test func aFileWithNotesKeepsItsOwnTitle() throws {
        try desk().take(.success(Scores.file(Scores.notes(title: "Abendlied", composer: "Nobody"), "scan0001.musicxml")))
        #expect(Pieces.shared.listed.map(\.title) == ["Abendlied"] && Pieces.shared.listed.first?.sheet.composer == "Nobody")
    }

    /// Damaged, without a page or under a password: the words say that the pages cannot be opened, and nothing is taken.
    @Test(arguments: ["damaged", "empty", "locked"]) func aPDFThatDoesNotOpen(_ how: String) throws {
        let desk = try desk(), whole = Scores.pages(2)
        let data = try #require(["damaged": Data(whole.prefix(whole.count / 20)), "locked": PDFDocument(data: whole)?.dataRepresentation(options: [PDFDocumentWriteOption.userPasswordOption: "secret", PDFDocumentWriteOption.ownerPasswordOption: "secret"]),
                                 "empty": Data("%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj\n2 0 obj<</Type/Pages/Kids[]/Count 0>>endobj\ntrailer<</Root 1 0 R>>\n".utf8)][how] ?? nil)
        desk.take(.success(try Scores.file(data, "sonata.PDF")))
        #expect(desk.problem == "sonata.PDF: the pages cannot be opened" && desk.pages == nil && desk.page == nil)
        #expect(Pieces.shared.all.isEmpty && Originals.shared.all.isEmpty)
    }

    /// Whatever its name is.
    @Test func aPDFWithoutItsEndingIsTaken() throws {
        let desk = try desk()
        desk.take(.success(try Scores.file(Scores.pages(2), "sonata")))
        #expect(desk.problem == nil && desk.pages?.count == 2)
    }

    @Test func aFileThatIsNoScoreSaysSo() throws {
        let desk = try desk(), file = try Scores.file(Data("a letter".utf8), "letter.txt")
        desk.take(.success(file))
        #expect(desk.problem?.hasPrefix("letter.txt: ") == true && (desk.problem?.count ?? 0) > 14, "\(desk.problem ?? "nothing")")
        #expect(Pieces.shared.all.isEmpty && Originals.shared.all.isEmpty && !desk.isCovered)
        #expect(FileManager.default.fileExists(atPath: file.path), "the user's own file stays")
    }

    @Test func aFileThatIsGoneSaysSo() throws {
        let desk = try desk()
        desk.take(.success(scratch.appending(path: "gone.pdf")))
        #expect(desk.problem?.hasPrefix("gone.pdf: ") == true)
    }

    @Test func aFileThatFilesDoesNotGiveSaysSo() throws {
        let desk = try desk()
        desk.take(.failure(CocoaError(.fileReadNoPermission)))
        #expect(desk.problem?.hasPrefix("The file was not opened: ") == true && !desk.isCovered)
    }

    /// The system's copy goes, whether it could be read or not; it is taken in once.
    @Test(arguments: [("Song.pdf", true), ("Song.txt", false)]) func aFileOfAnotherAppIsTakenInOnce(_ name: String, _ isGood: Bool) throws {
        let desk = try desk(), file = try Scores.file(isGood ? Scores.pages(1) : Data("?".utf8), name, in: "Inbox")
        Inbox.shared.file = file
        desk.takeInbox()
        #expect((desk.pages != nil) == isGood && (desk.problem == nil) == isGood)
        #expect(Inbox.shared.file == nil && !FileManager.default.fileExists(atPath: file.path))
        (desk.pages, desk.problem) = (nil, nil)
        desk.takeInbox()
        #expect(desk.pages == nil && desk.problem == nil)
    }

    // MARK: Pictures

    @Test func thePageOfTheCameraOpensAndTheCameraCloses() throws {
        reads()
        let desk = try desk()
        desk.showsCamera = true
        desk.read(Scores.picture())
        #expect(desk.page != nil && !desk.showsCamera && desk.problem == nil)
    }

    @Test func withoutAReaderAPictureIsRefused() throws {
        let desk = try desk()
        desk.showsCamera = true
        desk.read(Scores.picture())
        #expect(desk.problem == "This copy of the app has no reader of pictures." && desk.page == nil && !desk.showsCamera)
    }

    @Test func aPhotoOpens() async throws {
        reads()
        let desk = try desk(), data = Scores.picture().jpegData(compressionQuality: 1)
        await desk.take(photo: { data })
        #expect(desk.page != nil && desk.problem == nil)
    }

    @Test(arguments: [nil, Data("no picture".utf8)]) func aPhotoThatCannotBeOpenedSaysSo(_ data: Data?) async throws {
        reads()
        let desk = try desk()
        await desk.take(photo: { data })
        #expect(desk.problem?.hasPrefix("The picture was not opened: ") == true && desk.page == nil)
    }

    // MARK: What was read or made

    /// The pages above have to be gone first.
    @Test func notesThatThePDFHeldOpenByThemselves() async throws {
        let desk = try desk(), piece = Scores.piece(Scores.twoBars, source: .file)
        desk.pages = Scores.taken()
        desk.done(piece)
        #expect(desk.pages == nil && desk.opened == nil)
        await go(0.5)
        #expect(desk.opened == nil)
        await go(0.2)
        #expect(desk.opened == piece.id)
    }

    /// They were looked through in the editor just now.
    @Test func notesThatWereReadFromAPictureStayInTheList() async throws {
        let desk = try desk()
        desk.pages = Scores.taken()
        desk.done(Scores.piece(Scores.twoBars, source: .picture))
        await go(5)
        #expect(desk.pages == nil && desk.opened == nil)
    }

    @Test func anExerciseOfAFewBarsBeginsAtOnce() async throws {
        let piece = Scores.piece(Scores.twoBars)
        Pieces.shared.add(0..<1, of: piece.id)
        let desk = try desk(), exercise = piece.exercise(0..<1)
        Pieces.shared.save(exercise)
        desk.keep(exercise, true)
        #expect(desk.help == "“Bar 1 of Little tune” is kept in Scales and exercises, under “Your exercises”.")
        #expect(desk.course.focus == exercise.excerpts[0].id && desk.calls == 0)
        await go(0.5)
        #expect(desk.calls == 0, "the page above has to be gone first")
        await go(0.2)
        #expect(desk.calls == 1)
    }

    @Test func anExerciseThatIsOnlyKeptDoesNotBegin() async throws {
        let desk = try desk(), exercise = Scores.piece(Scores.twoBars).exercise(0..<1)
        Pieces.shared.save(exercise)
        desk.keep(exercise, false)
        await go(5)
        #expect(desk.help.hasPrefix("“Bar 1 of Little tune” is kept") && desk.calls == 0 && desk.course.focus == nil)
    }

    @Test func aWholePieceIsNoExercise() async throws {
        let desk = try desk(), piece = Scores.piece(Scores.twoBars)
        Pieces.shared.add(0..<1, of: piece.id)
        desk.keep(try #require(Pieces.shared[piece.id]), true)
        await go(5)
        #expect(desk.help.hasPrefix("Add a piece") && desk.calls == 0 && desk.course.focus == nil)
        #expect(desk.course.own == [piece.id + "/1"], "its passages are there")
    }
}
