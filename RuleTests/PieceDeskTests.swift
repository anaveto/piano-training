import Foundation
import Testing

/// The page of a piece: which bars are chosen, what is said of them, what can be done with them, and how they are played and listened to.
@MainActor struct PieceDeskTests {
    init() { begin(); Scores.none() }

    private let player = Player()
    private func open(_ piece: Work) throws -> PieceDesk { PieceDesk(piece.id, try Scores.course(), player) }
    private func open(_ voices: String...) throws -> PieceDesk { try open(Scores.piece(voices[0], voices.count > 1 ? voices[1] : "r:1")) }
    private func now(_ desk: PieceDesk) throws -> Work { try #require(desk.piece) }

    /// As the app has kept them: the fastest clean tempo of these bars, and that they were put away on this day.
    private func speeds(best: [String: Int] = [:], over: [String], day: Int = Date.days(since: 2026)) {
        Kept.set(Dictionary(uniqueKeysWithValues: over.map { ("\($0):0", Speeds.Last(tempo: 80, day: day, isOver: true)) }), "lastSpeeds")
        Kept.set(best.mapKeys { "\($0):0" }.mapValues { Speeds.Best(tempo: $0, at: Self.day) }, "speeds")
        Speeds.shared = Speeds()
    }
    private static let day = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 5))!

    // MARK: What is chosen

    @Test func withoutAChoiceAllBarsArePlayed() throws {
        let desk = try open(Scores.fourBars)
        #expect(desk.chosen == nil && desk.bars == 0..<4)
        desk.choose(1..<3)
        #expect(desk.chosen == 1..<3 && desk.bars == 1..<3)
        desk.chosen = nil
        #expect(desk.chosen == nil && desk.bars == 0..<4)
    }

    /// The notes were changed: of bars that are gone none is chosen.
    @Test(arguments: [(1..<4, 1..<2 as Range<Int>?), (2..<4, nil)]) func barsThatAreGoneAreNoLongerChosen(_ chosen: Range<Int>, _ left: Range<Int>?) throws {
        let desk = try open(Scores.fourBars)
        desk.choose(chosen)
        var piece = try now(desk)
        piece.sheet.bars.removeLast(2)
        Pieces.shared.save(piece)
        #expect(desk.chosen == left && desk.bars == left ?? 0..<2)
    }

    @Test func aDeletedPieceHasNoBars() throws {
        let desk = try open(Scores.fourBars)
        Pieces.shared.delete(desk.id)
        #expect(desk.piece == nil && desk.bars.isEmpty && desk.original == nil)
        desk.play(true)
        desk.pedal(true)
        #expect(desk.part == nil)
    }

    // MARK: Tempo and part

    @Test(arguments: [(100, 80), (50, 40), (150, 120), (5, 10)]) func theTempoIsAShareOfThatOfThePiece(_ share: Int, _ tempo: Int) throws {
        Store.shared.settings.playing.tempo = share
        try #expect(open(Scores.twoBars).tempo == tempo)
    }

    /// From the third bar on it goes faster.
    @Test func theTempoIsThatOfTheFirstBarThatIsPlayed() throws {
        let desk = try open(Scores.piece(Scores.fourBars) { $0.sheet.bars[2].signs = [.init(name: "metronome", number: 120, staff: 0, tick: 0, text: "quarter")] })
        #expect(desk.tempo == 80)
        desk.choose(2..<4); #expect(desk.tempo == 120)
        desk.choose(1..<4); #expect(desk.tempo == 80)
    }

    @Test func theTempoIsToldInTheBeatsOfTheBar() throws {
        try #expect(open(Scores.twoBars).shown(80) == "80 quarter notes a minute")
        let desk = try open(Scores.piece("C4:8 D4:8 E4:8 F4:8 G4:8 A4:8 | C4:4 D4:4 E4:4 F4:4") { ($0.sheet.bars[0].time, $0.sheet.bars[1].time) = (.init(beats: 6, unit: 8), .init(beats: 4, unit: 4)) })
        #expect(desk.shown(60) == "40 dotted quarter notes a minute")
        desk.choose(1..<2)
        #expect(desk.shown(60) == "60 quarter notes a minute")
    }

    @Test func thePartIsWhatWasChosen() throws {
        let desk = try open(Scores.fourBars)
        (Store.shared.settings.playing.asPrinted, Store.shared.settings.playing.repeats) = (false, true)
        #expect(desk.part(at: 70) == SightReader.Part(id: desk.id, bars: 0..<4, tempo: 70, repeats: true))
        desk.choose(1..<2)
        (desk.hand, desk.sharps) = (0, -3)
        (Store.shared.settings.playing.asPrinted, Store.shared.settings.playing.repeats) = (true, false)
        #expect(desk.part(at: 70) == SightReader.Part(id: desk.id, bars: 1..<2, tempo: 70, sharps: -3, hand: 0, asPrinted: true))
        (desk.hand, desk.sharps, Store.shared.settings.playing.isFree) = (1, 0, true)
        #expect(desk.part(at: 70) == SightReader.Part(id: desk.id, bars: 1..<2, tempo: 70, sharps: 0, hand: 1, isFree: true, asPrinted: true))
        (Store.shared.settings.playing.isFree, Store.shared.settings.playing.pushes) = (false, true)
        #expect(desk.part(at: 70).pushes && !desk.part(at: 70).isFree)
    }

    // MARK: Playing

    @Test func itPlaysWhatIsChosen() throws {
        let desk = try open(Scores.fourBars)
        desk.choose(2..<4)
        desk.play(true)
        #expect(desk.part?.bars == 2..<4 && desk.part?.tempo == 80 && desk.part?.anyway == false)
    }

    @Test func withoutAKeyboardItDoesNotPlay() throws {
        let desk = try open(Scores.fourBars), piece = try now(desk)
        #expect(desk.playWord(false) == "Keyboard disconnected" && !desk.canPlay(piece, false))
        #expect(desk.playWord(true) == "Play" && desk.canPlay(piece, true))
        desk.play(false)
        #expect(desk.part == nil)
    }

    enum Above: CaseIterable { case editor, options, settings, print, pages, scores }
    @Test func thePedalPlays() throws {
        let desk = try open(Scores.twoBars)
        desk.pedal(true)
        #expect(desk.part?.bars == 0..<2)
    }
    @Test(arguments: Above.allCases) func underAnotherPageThePedalDoesNothing(_ above: Above) throws {
        let desk = try open(Scores.twoBars)
        switch above {
        case .editor: desk.change(try now(desk))
        case .options: desk.showsOptions = true
        case .settings: desk.showsSettings = true
        case .print: desk.prints = true
        case .pages: desk.showsPages = true
        case .scores: desk.showsScores = true
        }
        desk.pedal(true)
        #expect(desk.part == nil)
    }

    // MARK: It rests

    @Test func whatWasPushedToItsLimitRestsUntilTomorrow() throws {
        Store.shared.settings.playing.times = .faster
        let desk = try open(Scores.fourBars)
        #expect(!desk.rests)
        speeds(over: ["\(desk.id)/0-4:own:2"])
        #expect(desk.rests && desk.playWord(true) == "Play it anyway" && desk.playWord(false) == "Keyboard disconnected")
        desk.play(true)
        #expect(desk.part?.anyway == true)
        // Other bars, and the right hand alone, had no turn.
        desk.choose(1..<3); #expect(!desk.rests)
        desk.chosen = nil; desk.hand = 0; #expect(!desk.rests)
    }

    @Test func onTheNextDayItRestsNoMore() throws {
        Store.shared.settings.playing.times = .faster
        let desk = try open(Scores.fourBars)
        speeds(over: ["\(desk.id)/0-4:own:2"], day: Date.days(since: 2026) - 1)
        #expect(!desk.rests)
    }

    /// Only what gets faster has a limit.
    @Test(arguments: [Playing.Times.once, .again]) func whatIsNotPushedDoesNotRest(_ times: Playing.Times) throws {
        Store.shared.settings.playing.times = times
        let desk = try open(Scores.fourBars)
        speeds(over: ["\(desk.id)/0-4:own:2"])
        #expect(!desk.rests)
        (Store.shared.settings.playing.times, Store.shared.settings.playing.isFree) = (.faster, true)
        #expect(!desk.rests)
    }

    /// Two movements, of which the second is in another tempo.
    private func sonatina() -> Work { Scores.piece(Scores.fourBars) { $0.sheet.bars[2].signs = [.init(name: "movement", staff: 0, tick: 0, text: "Rondo"), .init(name: "metronome", number: 120, staff: 0, tick: 0, text: "quarter")] } }

    @Test func aPieceRestsOnceEachMovementHadItsTurn() throws {
        Store.shared.settings.playing.times = .faster
        let desk = try open(sonatina())
        speeds(over: ["\(desk.id)/0-2:own:2"]); #expect(!desk.rests)
        speeds(over: ["\(desk.id)/0-2:own:2", "\(desk.id)/2-4:own:2"]); #expect(desk.rests)
    }

    // MARK: What is said

    @Test func theFastestCleanTempoIsTold() throws {
        let desk = try open(Scores.fourBars), date = Self.day.formatted(date: .abbreviated, time: .omitted)
        try #expect(desk.fastest(now(desk)) == nil)
        speeds(best: ["\(desk.id)/0-4:own:2": 92], over: [])
        try #expect(desk.fastest(now(desk)) == "Fastest clean: 92 quarter notes a minute, " + date)
        desk.choose(0..<1)
        try #expect(desk.fastest(now(desk)) == nil)
    }

    @Test func eachMovementHasItsFastestTempo() throws {
        let desk = try open(sonatina()), date = Self.day.formatted(date: .abbreviated, time: .omitted)
        speeds(best: ["\(desk.id)/0-2:own:2": 92, "\(desk.id)/2-4:own:2": 130], over: [])
        try #expect(desk.fastest(now(desk)) == "Fastest clean: movement 1 92 quarter notes a minute, \(date) · Rondo 130 quarter notes a minute, \(date)")
        speeds(best: ["\(desk.id)/2-4:own:2": 130], over: [])
        try #expect(desk.fastest(now(desk)) == "Fastest clean: Rondo 130 quarter notes a minute, \(date)")
    }

    @Test func barsThatAreNotDrawnAreNamed() {
        let piece = Scores.piece(Scores.fourBars), upbeat = Scores.piece("G4:4 | " + Scores.fourBars) { $0.sheet.bars[0].ticks = 480 }
        #expect(PieceDesk.missing([], of: piece) == nil)
        #expect(PieceDesk.missing([2], of: piece) == "Bar 3 is missing here. The app has noted why.")
        #expect(PieceDesk.missing([3, 0], of: piece) == "Bars 1, 4 are missing here. The app has noted why.")
        #expect(PieceDesk.missing([0], of: upbeat) == "Upbeat is missing here. The app has noted why.")
        #expect(PieceDesk.missing([2], of: upbeat) == "Bar 2 is missing here. The app has noted why.")
    }

    /// Green, yellow, red, by the last three times; nothing where it was not played.
    @Test(arguments: [([], nil), ([1], .right), ([0.95], .right), ([0.9], .off), ([0.75], .off), ([0.7], .wrong), ([0.2, 1, 1, 1], .right), ([0.89, 0.89, 1], .wrong), ([0.89, 1, 1], .right), ([0.85, 0.9, 0.9], .off)] as [([Double], Mark?)])
    func aBarHasTheColourOfItsLastPlays(_ shares: [Double], _ mark: Mark?) throws {
        let desk = try open(Scores.piece(Scores.twoBars) { $0.plays[1] = shares.map { .init(share: $0) } })
        try #expect(desk.went(1, now(desk)) == mark && desk.went(0, now(desk)) == nil)
    }

    /// All notes right, but much slower than the rest; again and again it is a weak bar.
    @Test func hesitationIsSeenInTheColour() throws {
        let desk = try open(Scores.piece(Scores.twoBars) { ($0.plays[0], $0.plays[1]) = ([.init(share: 1, isSlow: true), .init(share: 1)], [.init(share: 1, isSlow: true), .init(share: 1, isSlow: true)]) })
        try #expect(desk.went(0, now(desk)) == .off && desk.went(1, now(desk)) == .wrong)
    }

    // MARK: Keys

    @Test func aSmallKeyboardSaysHowManyKeysAreNeeded() throws {
        let desk = try open(Scores.piece("C5:4 E5:4 G5:4 E5:4 | C5:1", "C2:1 | C4:1")), piece = try now(desk)
        #expect(desk.lacks(piece) == nil)
        Store.shared.settings.keyCount = 25
        #expect(desk.lacks(piece) == 44 && !desk.canPlay(piece, true), "from C2 to G5")
        #expect(desk.lacksWords(piece) == "These bars need 44 keys, and the keyboard in use has 25.")
        desk.hand = 0; #expect(desk.lacks(piece) == nil && desk.canPlay(piece, true))
        desk.hand = 2; desk.choose(1..<2); #expect(desk.lacks(piece) == nil)
        Store.shared.settings.keyCount = 49
        desk.chosen = nil; #expect(desk.lacks(piece) == nil && desk.canPlay(piece, true))
    }

    @Test func soDoesAPianoOfWhichAPartIsSet() throws {
        let desk = try open(Scores.piece("C5:4 E5:4 G5:4 E5:4 | C5:1", "C2:1 | C4:1")), piece = try now(desk)
        #expect(desk.lacksWords(piece) == nil)
        Store.shared.settings.keyRange = 48...72
        #expect(desk.lacksWords(piece) == "These bars need 44 keys, and 25 are set for the keyboard in use.")
    }

    /// From C to C two octaves higher all lies on 25 keys, which begin with a C; from G to G it does not.
    @Test func inAnotherKeyItMayNeedMore() throws {
        Store.shared.settings.keyCount = 25
        let desk = try open("C4:2 C6:2"), piece = try now(desk)
        #expect(desk.lacks(piece) == nil)
        desk.sharps = 1; #expect(desk.lacks(piece) == 32)
        desk.sharps = 0; #expect(desk.lacks(piece) == nil)
    }

    // MARK: In every key

    @Test func chosenBarsArePractisedInEveryKey() throws {
        let desk = try open(Scores.fourBars)
        desk.choose(1..<3)
        try #expect(!desk.isPractised(now(desk)))
        desk.practise(try now(desk))
        try #expect(now(desk).excerpts.map(\.bars) == [1..<3] && desk.course.own == [desk.id + "/1"])
        try #expect(desk.isPractised(now(desk)) && !desk.isPractised(now(desk), 1))
        #expect(desk.message == "Bars 2 to 3: in every key from now on, under “Learn a piece” and in Automatic practice.")
        // Other bars: what was said is gone.
        desk.choose(0..<1)
        try #expect(desk.message == nil && !desk.isPractised(now(desk)))
    }

    @Test func theUpperLineInBothHandsIsAPassageOfItsOwn() throws {
        let desk = try open("E4:4 F4:4 G4:4 E4:4 | D4:1")
        try #expect(desk.canPractise(now(desk), 1) && desk.canPractise(now(desk), 2))
        desk.practise(try now(desk), 2)
        #expect(desk.message == "Bars 1 to 2, its upper line in both hands: in every key from now on, under “Learn a piece” and in Automatic practice.")
        try #expect(desk.canPractise(now(desk), 1) && !desk.canPractise(now(desk), 2) && !desk.isPractised(now(desk)))
    }

    /// One octave below it there is still a key, two octaves below there is none.
    @Test func anUpperLineThatLeavesTheKeyboardIsNotOffered() throws {
        let desk = try open("C2:1")
        try #expect(desk.canPractise(now(desk), 1) && !desk.canPractise(now(desk), 2))
    }

    /// It was switched off in the list: it can be practised again.
    @Test func aPassageThatIsOffCanBePractisedAgain() throws {
        let desk = try open(Scores.piece(Scores.twoBars) { $0.excerpts = [Excerpt(id: $0.id + "/1", bars: 0..<2, isOn: false)] })
        try #expect(!desk.isPractised(now(desk)))
        desk.practise(try now(desk))
        try #expect(desk.isPractised(now(desk)) && desk.course.own == [desk.id + "/1"])
    }

    /// Two exercises with the same material are two where anything else of their settings differs: the page goes from one to the other.
    @Test func exercisesWithOtherSettingsAreOthers() {
        var slower = Settings()
        slower.tempoStep += 1
        let one = PieceDesk.Exercise(settings: Settings())
        #expect(one == PieceDesk.Exercise(settings: Settings()) && one != PieceDesk.Exercise(settings: slower) && one != PieceDesk.Exercise(settings: Settings(), subject: .rhythm))
    }

    @Test func anExerciseIsPractisedInScalesAndExercises() throws {
        let desk = try open(Scores.piece(Scores.fourBars).exercise(0..<2).kept())
        desk.choose(0..<1)
        desk.practise(try now(desk))
        #expect(desk.message == "Bar 1: in every key from now on, under “Scales and exercises” and in Automatic practice.")
    }

    // MARK: What a passage trains

    @Test func anExerciseForItOpensInTechnique() throws {
        let desk = try open(Scores.twoBars), form = Drill.Form.allCases[1]
        Store.shared.settings.autoTechnique = true
        desk.listen(try now(desk))
        desk.train("major", form, 2)
        let own = try #require(desk.drill).settings
        #expect(desk.drill?.subject == .technique && !own.autoTechnique && own.technique.materials == ["major"] && own.technique.forms == [form] && own.technique.drill.repeats == 2)
        #expect(Store.shared.settings.autoTechnique && Store.shared.settings.technique == Settings().technique, "the player's own settings stay")
        #expect(desk.listening == nil)
    }

    /// The same pattern in bars of easier pieces.
    @Test func itCanBePractisedInEasierMusic() throws {
        let desk = try open(Scores.twoBars)
        desk.train("major", Drill.Form.allCases[1], 1, inPieces: true)
        #expect(desk.drill?.subject == .technique && desk.drill?.settings.technique.inPieces == true)
    }

    /// Three notes against two come from no exercise of Technique: both hands play them on broken chords, each with the part that it has in the piece.
    @Test(arguments: [Ratio(right: 3, left: 2), Ratio(right: 4, left: 3)]) func handsThatDivideTheBeatDifferentlyOpenInRhythm(_ ratio: Ratio) throws {
        let desk = try open(Scores.twoBars)
        Store.shared.settings.autoRhythm = true
        desk.listen(try now(desk))
        desk.train(ratio)
        let drill = try #require(desk.drill), own = drill.settings.rhythm
        #expect(drill.subject == .rhythm && !drill.settings.autoRhythm && drill != PieceDesk.Exercise(settings: drill.settings))
        #expect(own.kind == .against && own.ratio == ratio && own.pair == .both && own.on == .broken && !own.switches)
        #expect(Store.shared.settings.autoRhythm && Store.shared.settings.rhythm == Settings().rhythm, "the player's own settings stay")
        #expect(desk.listening == nil)
    }

    private let accompanied = "E5:1 | D5:1 | E5:1", broken = "C3:8 G3:8 C4:8 G3:8 C3:8 G3:8 C4:8 G3:8 | G2:1 | C3:8 G3:8 C4:8 G3:8 C3:8 G3:8 C4:8 G3:8"

    /// Of one bar with a pattern, once.
    @Test func aLeftHandGoesUnderOtherChords() throws {
        let desk = try open(accompanied, broken)
        #expect(desk.accompaniment == nil, "no bar is chosen")
        desk.choose(0..<2); #expect(desk.accompaniment == nil)
        desk.choose(1..<2); #expect(desk.accompaniment == nil, "one note is no pattern")
        desk.choose(2..<3)
        desk.use(try #require(desk.accompaniment))
        #expect(Store.shared.settings.harmony.own.map(\.id) == [desk.id + "/2"])
        #expect(desk.message == "The left hand of bar 3 now comes in Progressions and Lead sheets, with the notes of each chord.")
        #expect(desk.accompaniment == nil)
        desk.choose(0..<1); #expect(desk.accompaniment != nil)
    }

    @Test func aLeftHandInThreeGoesUnderTunesInThree() throws {
        let desk = try open(Scores.piece("E5:2.", "C3:8 G3:8 C4:8 G3:8 C4:8 G3:8") { $0.sheet.bars[0].time = .init(beats: 3, unit: 4) })
        desk.choose(0..<1)
        desk.use(try #require(desk.accompaniment))
        #expect(desk.message == "The left hand of bar 1 now comes in Lead sheets in the same metre, with the notes of each chord.")
    }

    @Test func swingIsKeptWithThePiece() throws {
        let desk = try open(Scores.twoBars)
        desk.turnSwing(try now(desk)); try #expect(now(desk).isSwung)
        desk.turnSwing(try now(desk)); try #expect(!now(desk).isSwung)
    }

    // MARK: What the app reads better by now

    /// A later version of the app has read these bars otherwise: they became so, or are only offered.
    private func reads(_ desk: PieceDesk, made: [Int], offered: [Int]) async throws {
        var kept = ScanKept(pages: [.init(text: "as it was written", height: 80)])
        let bars = try now(desk).sheet.bars, all = (made + offered).sorted()
        kept.changes = all.map { bar in .init(bar: bar, swap: made.contains(bar) ? .init(was: [bars[0]], now: [bars[bar]]) : .init(was: [bars[bar]], now: [bars[0]]), isMade: made.contains(bar), isOffer: !made.contains(bar)) }
        if all.isEmpty { kept.changes = nil }
        Pieces.shared.keep(kept, of: desk.id)
        await desk.look()
    }
    private func read() throws -> PieceDesk { try open(Scores.piece(Scores.fourBars, source: .picture)) }

    /// What was corrected is told apart from what is only read otherwise, with what can be done.
    @Test(arguments: [([1], [], ["The app reads this page better now. It corrected bar 2."], ["Look at it", "Take it back", "All right"]),
                      ([1, 3], [], ["The app reads this page better now. It corrected bars 2 and 4."], ["Look at them", "Take all back", "All right"]),
                      ([1, 2], [3], ["The app reads this page better now. It corrected bars 2 and 3.", "It also reads bar 4 otherwise. It stays as you have it, and you choose bar by bar."], ["Look at them", "Take all back", "All right"]),
                      ([], [1, 2], ["The app now reads bars 2 and 3 otherwise. They stay as you have them, and you choose bar by bar."], ["Look at them", nil, "Leave all as it is"])] as [([Int], [Int], [String], [String?])])
    func whatIsReadOtherwiseNowIsTold(_ made: [Int], _ offered: [Int], _ words: [String], _ buttons: [String?]) async throws {
        let desk = try read()
        try await reads(desk, made: made, offered: offered)
        try #expect(desk.later(now(desk)) == words)
        #expect([desk.lookWord, desk.backWord, desk.leaveWord] == buttons)
    }

    @Test func nothingIsToldWhereNothingIsReadOtherwise() async throws {
        let desk = try read()
        try await reads(desk, made: [], offered: [])
        try #expect(desk.changes.isEmpty && desk.later(now(desk)) == [])
        desk.look(at: try now(desk))
        #expect(desk.draft == nil)
    }

    /// Notes that the user wrote were read from nothing.
    @Test func ofAPieceWrittenByHandNothingIsTold() async throws {
        let desk = try open(Scores.fourBars)
        try await reads(desk, made: [1], offered: [])
        #expect(desk.changes.isEmpty)
    }

    @Test func theEditorOpensAtTheFirstOfThem() async throws {
        let desk = try read()
        try await reads(desk, made: [2], offered: [3])
        desk.look(at: try now(desk))
        #expect(desk.draft?.bars == 2..<3 && desk.draft?.isNew == false && desk.draft?.work == desk.piece)
    }

    /// Taken back or left: in both cases it is not told again.
    @Test(arguments: [true, false]) func correctionsAreTakenBackOrStay(_ takesBack: Bool) async throws {
        let desk = try read(), bars = try now(desk).sheet.alike.map(\.voices)
        try await reads(desk, made: [1], offered: [])
        await desk.settle(takesBack: takesBack)
        #expect(desk.changes.isEmpty)
        let second = try now(desk).sheet.alike[1].voices
        #expect(second == bars[takesBack ? 0 : 1])
    }

    /// A piece from before its reading was kept, with its photo.
    private func old() throws -> PieceDesk {
        let own = Scores.piece("r:1", source: .picture) { $0.sheet = try! Sheet(file: Data(Scores.written("C E G E | D F A B").utf8)).confirmed }
        Pieces.shared.save(picture: try #require(Scores.picture(300, 420).jpegData(compressionQuality: 1)), of: own.id)
        Pieces.shared.flush()
        return try open(own)
    }
    private func finds(_ bars: String) {
        PhotoReader.reader = { _, _, _, _ in (try Sheet(file: Data(Scores.written(bars).utf8)), ScanFixes(), [], "as it was written") }
    }

    /// Its photo is read anew: what is read otherwise is offered, and it is not asked a second time.
    @Test func anOldPhotoIsReadAnew() async throws {
        finds("C E G E | D F A F")
        let desk = try old()
        await desk.look()
        #expect(desk.isOld && desk.changes.isEmpty)
        await desk.readAgain()
        #expect(!desk.isOld && desk.changes.map(\.bar) == [1] && desk.message == nil && desk.progress == nil)
    }

    @Test(arguments: [("C E G E | D F A B", "The app reads it as you have it.", false), ("", "No notes were found in the photo this time. Your piece stays as it is.", true)])
    func whatCameOfIt(_ bars: String, _ words: String, _ isOld: Bool) async throws {
        if bars.isEmpty { PhotoReader.reader = { _, _, _, _ in throw Sheet.Unfit("nothing") } } else { finds(bars) }
        let desk = try old(), before = desk.piece?.sheet
        await desk.readAgain()
        #expect(desk.message == words && desk.isOld == isOld && desk.changes.isEmpty && desk.progress == nil && desk.piece?.sheet == before)
    }

    @Test func howFarItIsIsShown() async throws {
        PhotoReader.reader = { _, _, _, progress in
            let end = ContinuousClock.now + .seconds(20)
            while progress(0.25), ContinuousClock.now < end, !Task.isCancelled { await Task.yield() }
            throw CancellationError()
        }
        let desk = try old()
        #expect(desk.progress == nil)
        let reading = Task { await desk.readAgain() }
        await Scores.until { desk.progress == 0.25 }
        #expect(desk.progress == 0.25)
        reading.cancel()
        await reading.value
        #expect(desk.progress == nil)
    }

    // MARK: Its scores and its notes

    @Test func theEditorOpensAtTheChosenBars() throws {
        let desk = try open(Scores.fourBars)
        desk.choose(1..<3)
        desk.change(try now(desk))
        #expect(desk.draft?.work == desk.piece && desk.draft?.bars == 1..<3 && desk.draft?.isNew == false && desk.draft?.picture == nil && desk.picture == nil)
    }

    @Test func thePictureThatItWasReadFromIsBesideIt() throws {
        let desk = try open(Scores.piece(Scores.twoBars, source: .picture))
        #expect(desk.original == nil)
        Pieces.shared.save(picture: try #require(Scores.picture(60, 80).jpegData(compressionQuality: 1)), of: desk.id)
        Pieces.shared.flush()
        desk.change(try now(desk))
        #expect(desk.draft?.picture?.size == CGSize(width: 60, height: 80) && desk.picture != nil)
        #expect(desk.original?.id == "picture-" + desk.id)
    }

    @Test func thePagesThatItWasReadFromCanBePrinted() throws {
        let piece = Scores.piece(Scores.twoBars, source: .file), pages = try Originals.shared.take(pages: Scores.pages(2), "a.pdf", from: "Files", for: ScorePiece(title: "a", composer: ""))
        Originals.shared.read(piece, from: pages)
        try #expect(open(piece).original?.id == pages.id)
    }

    @Test func otherNotesOpenAndTheSameNotesDoNot() throws {
        let desk = try open(Scores.twoBars), other = Scores.piece(Scores.twoBars)
        (desk.showsPages, desk.showsScores) = (true, true)
        desk.show(try now(desk))
        #expect(!desk.showsPages && !desk.showsScores && desk.other == nil)
        (desk.showsPages, desk.showsScores) = (true, true)
        desk.show(other)
        #expect(!desk.showsPages && !desk.showsScores && desk.other == other.id)
    }

    // MARK: Listening

    private var heard: [(key: Int, at: Double)] { (player.performed.last?.notes ?? []).map { ($0.key, (100 * $0.on).rounded() / 100) }.sorted { ($0.1, $0.0) < ($1.1, $1.0) } }

    /// At 80 quarter notes a minute one comes each 0.75 s.
    @Test func theAppPlaysTheChosenBars() throws {
        let desk = try open(Scores.fourBars, "C3:1 | D3:1 | E3:1 | F3:1")
        desk.choose(1..<2)
        desk.listen(try now(desk))
        #expect(heard.map(\.key) == [50, 67, 65, 64, 62] && heard.map(\.at) == [0, 0, 0.75, 1.5, 2.25])
        #expect(desk.listening?.bars == 1..<2)
    }

    @Test func oneHandIsHeardAlone() throws {
        let desk = try open("C4:2 D4:2", "C3:1")
        desk.hand = 0; desk.listen(try now(desk)); #expect(heard.map(\.key) == [60, 62])
        desk.hand = 1; desk.listen(try now(desk)); #expect(heard.map(\.key) == [48])
    }

    @Test func itIsHeardInTheKeyAndTempoThatAreChosen() throws {
        let desk = try open("C4:2 D4:2")
        desk.sharps = 2
        Store.shared.settings.playing.tempo = 50
        desk.listen(try now(desk))
        #expect(heard.map(\.key) == [62, 64] && heard.map(\.at) == [0, 3])
    }

    /// From a bar on that goes faster.
    @Test func itIsHeardInTheTempoOfItsFirstBar() throws {
        let desk = try open(Scores.piece(Scores.fourBars) { $0.sheet.bars[2].signs = [.init(name: "metronome", number: 120, staff: 0, tick: 0, text: "quarter")] })
        desk.choose(2..<3)
        desk.listen(try now(desk))
        #expect(heard.map(\.at) == [0, 0.5, 1, 1.5])
    }

    /// One bar is over after three seconds; then the button says "Listen" again.
    @Test func listeningEndsWithTheMusic() async throws {
        let desk = try open("C4:4 D4:4 E4:4 F4:4")
        desk.listen(try now(desk))
        await go(2.9); #expect(desk.listening != nil)
        await go(0.3); #expect(desk.listening == nil && player.stops == 0)
    }

    @Test func listeningStops() async throws {
        let desk = try open("C4:4 D4:4 E4:4 F4:4")
        desk.hush(); #expect(player.stops == 0, "nothing sounds")
        desk.listen(try now(desk))
        await go(2)
        desk.hush()
        #expect(desk.listening == nil && player.stops == 1)
        // Begun anew, it is not ended by the end of the first time.
        desk.listen(try now(desk))
        await go(2); #expect(desk.listening != nil)
        await go(1.2); #expect(desk.listening == nil)
    }

    @Test func playingStopsWhatIsHeard() throws {
        let desk = try open(Scores.twoBars)
        desk.listen(try now(desk))
        desk.play(true)
        #expect(desk.listening == nil && player.stops == 1)
    }

    /// The mark goes along, in the ticks of the page, on which the first bar begins at 0 and each has 1920.
    @Test func theMarkGoesWithTheMusic() async throws {
        let desk = try open(Scores.fourBars), begins = [0, 1920, 3840, 5760, 7680]
        #expect(desk.position(begins) == nil)
        desk.choose(1..<3)
        desk.listen(try now(desk))
        #expect(desk.position(begins) == 1920)
        await go(1.5); try #expect(abs(#require(desk.position(begins)) - 2880) < 1)
        Clock.now += 4.4; try #expect(#require(desk.position(begins)) > 5690)
        Clock.now += 0.2; #expect(desk.position(begins) == nil)
    }
}

private extension Work { @MainActor func kept() -> Work { Pieces.shared.save(self); return Pieces.shared[id]! } }
private extension Dictionary { func mapKeys<New: Hashable>(_ change: (Key) -> New) -> [New: Value] { Dictionary<New, Value>(uniqueKeysWithValues: map { (change($0.key), $0.value) }) } }
