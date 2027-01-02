import Foundation
import Testing

/// What the page of a training that asks questions says: what to do now, how it went, how much was right, and what is being learned.
@MainActor struct QuestionWordsTests {
    let home = scratch.appending(path: UUID().uuidString), player = Player()
    init() { begin() }

    /// E above the middle C alone, asked by hand.
    private func byHand(_ change: (inout Settings) -> Void = { _ in }) -> Settings {
        var settings = Settings()
        (settings.autoNotes, settings.asksNotes, settings.low, settings.high, settings.keys, settings.count) = (false, true, 60, 71, [4], 1)
        change(&settings)
        return settings
    }
    private func trainer(_ settings: Settings) -> Trainer {
        let own = Trainer(player, Statistics(home.appending(path: "statistics")), Course(.notes, settings, home.appending(path: "course")))
        own.enter()
        return own
    }
    /// It has asked, and waits for the keys.
    private func asked(_ settings: Settings) async -> Trainer {
        let own = trainer(settings)
        own.start(settings)
        await go(20) { own.phase == .answering }
        return own
    }

    // MARK: Notes by ear

    @Test func beforeItBeginsNothingIsSaid() {
        let settings = byHand(), own = trainer(settings)
        #expect(own.prompt(settings) == " " && own.isRight == nil)
    }

    @Test func oneNoteIsAskedFor() async {
        let settings = byHand(), own = await asked(settings)
        #expect(own.prompt(settings) == "Play the note" && own.isRight == nil)
    }

    @Test func ofSeveralNotesItCountsThoseThatWerePlayed() async {
        let settings = byHand { $0.count = 3 }, own = await asked(settings)
        #expect(own.prompt(settings) == "Play the 3 notes: 0 of 3")
        own.key(64, true)
        #expect(own.prompt(settings) == "Play the 3 notes: 1 of 3")
    }

    /// Something with several notes at once, in the automatic mode.
    private func row(_ item: String) async throws -> (own: Trainer, settings: Settings) {
        let settings = try Settings(saved: Data(#"{"autoNotes":true,"heard":{}}"#.utf8)), own = trainer(settings)
        own.ask(item, settings)
        await go(20) { own.phase == .answering }
        try #require(own.row.item == item)
        return (own, settings)
    }
    @Test(arguments: [("x3", "Play the 3 notes: 0 of 3"), ("p:third:2", "Play the 2 pairs: 0 of 4 notes"), ("m:pair:3", "Play notes and pairs: 0 of N notes"), ("m:chord:3", "Play notes and chords: 0 of N notes"),
                      ("b:12:3", "Play with both hands: 0 of N notes"), ("r:1", "Play the bar with both hands: 0 of N notes"), ("r:4", "Play the 4 bars with both hands: 0 of N notes")])
    func ofSeveralAtOnceItSaysWhatTheyAre(_ item: String, _ words: String) async throws {
        let (own, settings) = try await row(item)
        #expect(own.prompt(settings) == words.replacingOccurrences(of: "N", with: "\(own.question.count)"))
        own.stop()
    }
    /// Each key goes up before the next one comes down.
    @Test func whatSoundsTogetherIsPlayedTogether() async throws {
        let (own, settings) = try await row("p:third:2")
        for key in own.question { own.key(key, true); own.key(key, false) }
        #expect(own.isRight == false && own.prompt(settings) == "The right notes, but not together")
        own.stop()
    }
    @Test func ofBarsOfAPieceMostIsEnough() async throws {
        let (own, settings) = try await row("r:1"), high = try #require(own.question.max()) + 1
        for key in own.question.indices { own.key(high + key % 2, true); own.key(high + key % 2, false) }
        #expect(own.isRight == false && own.prompt(settings) == "0% of the notes; 85% are enough")
        own.stop()
    }

    @Test func theRightNoteIsCorrect() async {
        let settings = byHand(), own = await asked(settings)
        own.key(64, true)
        #expect(own.isRight == true && own.prompt(settings) == " ")
    }

    @Test func afterAWrongNoteTheSameIsAskedFor() async {
        let settings = byHand(), own = await asked(settings)
        own.key(65, true)
        #expect(own.isRight == false && own.prompt(settings) == "Play the note")
    }

    @Test(arguments: [(1, "The right note, in another octave"), (2, "The right notes, in another octave")]) func anotherOctaveIsSaid(_ count: Int, _ words: String) async {
        let settings = byHand { $0.count = count }, own = await asked(settings)
        for _ in 0..<count { own.key(76, true); own.key(76, false) }
        #expect(own.isRight == false && own.prompt(settings) == words)
    }

    /// "I don't know": the answer stands there without a verdict.
    @Test func whatWasGivenUpIsNeitherRightNorWrong() async {
        let settings = byHand(), own = await asked(settings)
        own.pass()
        #expect(own.phase == .shown && own.isRight == nil && own.prompt(settings) == " ")
    }

    @Test func withoutANoteItSaysSo() {
        let settings = byHand { $0.keys = [] }, own = trainer(settings)
        own.start(settings)
        #expect(own.prompt(settings) == "No chosen note in this range")
    }

    /// The first notes of the automatic mode are C, E and G.
    @Test func aNewNoteHasItsNameOnceItWasFound() async throws {
        let settings = Settings(), own = await asked(settings), name = try #require([60: "C4", 64: "E4", 67: "G4"][own.question[0]])
        #expect(own.prompt(settings) == "A new note: play what you hear")
        own.key(own.question[0], true)
        #expect(own.prompt(settings) == "New note: \(name)")
    }

    @Test func aCheckUpSaysHowFarItIs() async {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        let settings = Settings(), own = trainer(settings)
        #expect(own.prompt(settings) == "Check-up, question 1")
        own.start(settings)
        await go(20) { own.phase == .answering }
        #expect(own.prompt(settings).hasPrefix("Check-up, question 1: Play the "))
    }

    /// Notes that are asked by hand are no check-up, though one is due.
    @Test func byHandThereIsNoCheckUp() async {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        let settings = byHand(), own = await asked(settings)
        #expect(own.prompt(settings) == "Play the note")
    }

    /// While the player says how it went, the page asks for nothing.
    @Test func whileTheOwnVerdictIsAskedNothingIsWanted() async {
        let settings = byHand { ($0.count, $0.verdictEverywhere) = (2, true) }, own = await asked(settings)
        own.key(64, true)
        own.key(64, true)
        #expect(own.verdict.isOpen && own.prompt(settings) == " ")
    }

    /// Who leaves while the verdict is asked for has answered all the same. Switched off meanwhile, the answer counts as the app judges it, and the next one is judged at once.
    @Test(arguments: [false, true]) func anAnswerWithoutAVerdictCounts(_ isSwitchedOff: Bool) async {
        var settings = byHand { $0.verdictEverywhere = true }
        let statistics = Statistics(home.appending(path: "statistics")), own = Trainer(player, statistics, Course(.notes, settings, home.appending(path: "course")))
        func answers() -> Int { statistics.session(.notes).values.reduce(0) { $0 + $1.count } }
        own.enter()
        own.start(settings)
        await go(20) { own.phase == .answering }
        own.key(64, true)
        own.key(64, false)
        #expect(own.verdict.isOpen && answers() == 0)
        guard isSwitchedOff else {
            own.stop()
            #expect(!own.verdict.isOpen && answers() == 1 && own.phase == .stopped)
            own.stop()
            return #expect(answers() == 1, "it counts once")
        }
        settings.askVerdict(false, in: .notes)
        own.adopt(settings)
        #expect(!own.verdict.isOpen && answers() == 1)
        await go(20) { own.phase == .answering }
        own.key(64, true)
        #expect(own.isRight == true && !own.verdict.isOpen)
        // It is counted once the picture stands.
        await go(0.06)
        #expect(answers() == 2)
        own.stop()
    }

    // MARK: The staff under it

    /// All that may be asked lies on it, from the lowest to the highest, for as many notes as there will be: nothing moves from one question to the next.
    @Test func theStaffHasRoomForEveryQuestion() async {
        let settings = byHand { ($0.high, $0.keys, $0.count) = (72, [0], 2) }, own = trainer(settings)
        #expect(own.room(settings).steps == 28...35 && own.room(settings).count == 2)
        own.start(settings)
        await go(20) { own.phase == .answering }
        #expect(own.room(settings).steps == 28...35 && own.room(settings).count == 2)
        // The C two octaves above the middle one, which was struck, has room, too.
        own.key(84, true)
        #expect(own.room(settings).steps == 28...42)
    }

    @Test func theAutomaticModeHasTheFirstOctave() async {
        // From C4 to C5.
        let settings = Settings(), own = trainer(settings)
        #expect(own.room(settings).steps == 28...35 && own.room(settings).count == 1)
    }

    @Test func withoutANoteTheStaffStands() {
        let settings = byHand { $0.keys = [] }
        #expect(trainer(settings).room(settings).steps == 28...34)
    }

    // MARK: Chords

    private func chords(_ kinds: [String] = [""], _ change: (inout Settings) -> Void = { _ in }) -> Settings {
        var settings = Settings()
        (settings.autoChords, settings.byFrequency, settings.roots, settings.chords, settings.otherWritings) = (false, false, [0], Set(kinds.map { ChordType(rawValue: $0)! }), 0)
        change(&settings)
        return settings
    }
    private func chordTrainer(_ settings: Settings) -> (own: ChordTrainer, statistics: Statistics) {
        let statistics = Statistics(home.appending(path: "statistics")), own = ChordTrainer(player, statistics, Course(.chords, settings, home.appending(path: "course")))
        own.enter()
        return (own, statistics)
    }
    private func askedChord(_ settings: Settings) async -> (own: ChordTrainer, statistics: Statistics) {
        let all = chordTrainer(settings)
        all.own.start(settings)
        await go(20) { all.own.takesAnswer }
        return all
    }

    @Test func aChordIsAskedForUntilItIsRight() async {
        let settings = chords(), before = chordTrainer(settings).own
        #expect(before.prompt(settings) == " ")
        let (own, statistics) = await askedChord(settings)
        #expect(own.prompt(settings) == "Play the chord")
        await own.answer(statistics, right: false)
        #expect(own.prompt(settings) == "Play the chord")
        await own.answer(statistics)
        #expect(own.prompt(settings) == " ")
    }

    @Test(arguments: [([], [""]), ([0], [])] as [([Int], [String])]) func withoutAChordItSaysSo(_ roots: [Int], _ kinds: [String]) {
        let settings = chords(kinds) { $0.roots = Set(roots) }, own = chordTrainer(settings).own
        own.start(settings)
        #expect(own.prompt(settings) == "No chord is chosen")
    }

    @Test func theWrongLowestNoteIsSaid() async {
        let settings = chords { $0.rootLowest = true }, own = await askedChord(settings).own
        for key in [64, 67, 72] { own.key(key, true) }
        await go(1)
        #expect(own.prompt(settings) == "The notes are right, the lowest one is not")
    }

    /// Its notes stand there after a wrong answer, and are to be played.
    @Test func aNewChordIsShown() async {
        let settings = Settings(), (own, statistics) = await askedChord(settings)
        #expect(own.prompt(settings) == "New chord")
        await own.answer(statistics, right: false)
        #expect(own.prompt(settings) == "Play these notes")
    }

    @Test func aCheckUpOfTheChordsSaysHowFarItIs() async {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        let settings = Settings()
        #expect(await askedChord(settings).own.prompt(settings) == "Check-up, question 1: Play the chord")
    }

    @Test func chordsByHandAreNoCheckUp() async {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        let settings = chords()
        #expect(await askedChord(settings).own.prompt(settings) == "Play the chord")
    }

    @Test func aNewWayOfWritingIsSaid() async throws {
        let settings = try Settings(saved: Data(#"{"autoFrequent":2,"otherWritings":100,"chordRule":{"firm":1}}"#.utf8)), (own, statistics) = await askedChord(settings)
        for _ in 0..<80 where own.newWriting == nil {
            await own.answer(statistics)
            await go(20) { own.takesAnswer }
        }
        try #require(own.newWriting != nil)
        #expect(own.prompt(settings) == "New way of writing")
    }

    /// C, E and B without a word about G would be whole; C, E and G lack the seventh, and nothing in them is wrong.
    @Test func whatWasMissingIsSaidAfterTheOwnVerdict() async {
        let settings = chords(["maj7"]) { $0.verdictEverywhere = true }, own = await askedChord(settings).own
        for key in [60, 64, 67] { own.key(key, true) }
        for key in [60, 64, 67] { own.key(key, false) }
        #expect(own.verdict.isOpen && own.prompt(settings) == " ")
        own.verdict.act(.right)
        #expect(own.prompt(settings) == "The chord was not complete")
    }

    /// Only with the answer: before it, it would tell.
    @Test func theUsualWayOfWritingStandsBesideAnotherOne() async {
        let settings = chords(["maj7"]) { $0.otherWritings = 100 }, (own, statistics) = await askedChord(settings)
        #expect(own.symbol != "Cmaj7" && own.usual == nil)
        await own.answer(statistics)
        #expect(own.usual == "= Cmaj7")
    }

    @Test func theUsualWayOfWritingIsNotSaidTwice() async {
        let settings = chords(["maj7"]), (own, statistics) = await askedChord(settings)
        await own.answer(statistics)
        #expect(own.correct == true && own.usual == nil)
    }

    // MARK: Nothing is chosen

    @Test(arguments: [(true, true, [], false), (false, true, [], true), (false, true, [4], false), (false, false, [], false), (false, false, [4], false)] as [(Bool, Bool, [Int], Bool)])
    func notesAreLackingOnlyWhereTheyAreAsked(_ isAutomatic: Bool, _ asksNotes: Bool, _ keys: [Int], _ isLacking: Bool) {
        #expect(byHand { ($0.autoNotes, $0.asksNotes, $0.keys) = (isAutomatic, asksNotes, Set(keys)) }.lacksNotes == isLacking)
    }

    @Test(arguments: [(true, false), (false, true)]) func kindsAreLackingWhereNotesAreNotAsked(_ asksNotes: Bool, _ isLacking: Bool) {
        #expect(byHand { ($0.asksNotes, $0.heard.kinds) = (asksNotes, []) }.lacksNotes == isLacking)
    }

    @Test(arguments: [(true, false), (false, true)]) func theMostFrequentChordsNeedNoChoice(_ byFrequency: Bool, _ isLacking: Bool) {
        let settings = chords([]) { $0.byFrequency = byFrequency }
        #expect(settings.lacksChords == isLacking)
        #expect(!chords([]) { $0.autoChords = true }.lacksChords)
    }

    // MARK: The lists beside a question by ear

    /// They would tell the answer: from the question on, they stay as they were, however many tries it takes. In a pause they say what is.
    @Test func theListsWaitForTheAnswer() async throws {
        let settings = byHand(), statistics = Statistics(home.appending(path: "statistics")), own = EarTrainer(player, statistics, Course(.notes, settings, home.appending(path: "course")))
        own.enter()
        #expect(ListsBefore.next(nil, own, statistics) == nil)
        own.start(settings)
        await go(20) { own.notes.phase == .answering }
        let before = try #require(ListsBefore.next(nil, own, statistics))
        #expect(before.session == [:] && before.all == [:] && before.learning == own.course.learning && Set(before.steps.keys) == Set(before.learning))
        own.notes.key(65, true)
        // It is counted once the picture stands.
        await go(0.06)
        #expect(statistics.session(.notes) == ["64": Tally(points: 0, count: 1)])
        #expect(ListsBefore.next(before, own, statistics) == before)
        await go(20) { own.notes.phase == .answering }
        own.notes.key(64, true)
        await go(20) { own.notes.phase == .answering }
        own.stop()
        #expect(ListsBefore.next(before, own, statistics) == nil)
        own.start(settings)
        await go(20) { own.notes.phase == .answering }
        let later = try #require(ListsBefore.next(nil, own, statistics))
        #expect(later.session == ["64": Tally(points: 0, count: 1)] && later.all == later.session)
    }

    // MARK: How much was right

    @Test(arguments: [(0, 1, "0/1   0%", "Score 0 of 1, 0%"), (2, 3, "2/3   67%", "Score 2 of 3, 67%"), (7, 7, "7/7   100%", "Score 7 of 7, 100%")]) func theScoreHasItsNumbers(_ right: Int, _ answers: Int, _ text: String, _ spoken: String) throws {
        var score = Score()
        for number in 0..<answers { score.add(number < right) }
        let words = try #require(score.words)
        #expect(words.text == text && words.spoken == spoken)
    }

    @Test func beforeTheFirstAnswerThereIsNoScore() {
        #expect(Score().words == nil && Score.Words(share: nil) == nil)
    }

    /// Of notes their number would say little.
    @Test func ofNotesOnlyTheShareIsSaid() throws {
        let words = try #require(Score.Words(share: 0.875))
        #expect(words.text == "88%" && words.spoken == "Accuracy 88%")
    }

    @Test(arguments: [(true, "Correct"), (false, "Incorrect"), (nil, " ")] as [(Bool?, String)]) func theVerdictIsSaid(_ isRight: Bool?, _ words: String) {
        #expect(Score.said(isRight) == words)
    }

    // MARK: What is being learned

    private func at(_ subject: Subject, _ saved: String = "{}") throws -> CourseAt { try .init(course: Course(subject, Settings(saved: Data(saved.utf8)), home.appending(path: "at"))) }

    /// Three stand there at most, and how many there are besides; in a narrow window fewer.
    @Test func atMostThreeStandThere() throws {
        let own = try at(.chords, #"{"chordRule":{"start":5}}"#)
        #expect(own.learning.count == 5 && own.most == 3)
        #expect(own.more(than: 3) == "and 2 more" && own.more(than: 1) == "and 4 more" && own.more(than: 5) == nil)
    }

    @Test func twoOfTwoStandThere() throws {
        let own = try at(.chords)
        #expect(own.learning.map(own.course.name) == ["G", "C"] && own.most == 2 && own.more(than: 2) == nil)
        #expect(own.steps(own.learning[0]) == 0)
    }

    /// While a question by ear is open: as it was before, and not what comes next.
    @Test func whileAQuestionIsOpenTheOldStands() throws {
        var own = try at(.chords)
        #expect(own.next != nil)
        own.told = .init(session: [:], all: [:], learning: [own.learning[1]], steps: [own.learning[1]: 2])
        #expect(own.learning.map(own.course.name) == ["C"] && own.steps(own.learning[0]) == 2 && own.most == 1 && own.next == nil)
    }

    @Test func withNothingToLearnItSaysSo() throws {
        var own = try at(.chords)
        own.told = .init(session: [:], all: [:], learning: [], steps: [:])
        #expect(own.most == 0 && own.more(than: 0) == "Nothing new")
    }

    @Test func aRightAnswerIsAStep() throws {
        let own = try at(.chords), item = own.learning[0]
        own.course.answer(chord: item, right: true, seconds: 1)
        #expect(own.steps(item) == 1)
    }

    /// The next chord by its name; of scales the next exercise.
    @Test func whatComesNextHasItsName() throws {
        let chords = try at(.chords), scales = try at(.technique)
        #expect(chords.next == chords.course.upcoming.map(chords.course.name) && chords.next != chords.course.upcoming)
        #expect(scales.next != nil && scales.next == scales.course.newest)
    }

    @Test func whatIsKnownAndDueIsCounted() throws {
        let theory = try at(.theory), chords = try at(.chords), notes = try at(.notes)
        #expect(theory.known.map(\.name) == ["Known", "Due today"] && theory.known.map(\.value) == ["0 of \(theory.course.path.count)", "0"])
        #expect(chords.known.map(\.name) == ["Known", "Reads the symbols of tunes", "Due today"] && chords.known[1].value.hasPrefix("up to level "))
        #expect(notes.known.map(\.name) == ["Known", "Chords of tunes known by ear", "Due today"] && notes.known[1].value == "0%")
    }

    @Test func aCheckUpIsAnnounced() throws {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        let own = try at(.theory)
        #expect(own.course.awaitsPlacement && own.checkUp == "Begins with a check-up")
        own.course.startCheckUp()
        #expect(own.checkUp == "Check-up, question 1")
    }

    @Test func noScaleIsAtWorkAtFirst() throws {
        let work = try at(.technique).climbing
        #expect(work.shown.isEmpty && work.more == "Nothing yet")
    }

    /// Of five that were begun three stand there, each with how far it is.
    @Test(arguments: [(1, 1, nil), (3, 3, nil), (5, 3, "and 2 more")] as [(Int, Int, String?)]) func ofTheExercisesAtWorkThreeStandThere(_ count: Int, _ shown: Int, _ more: String?) throws {
        let own = try at(.technique)
        for exercise in own.course.parts.flatMap(own.course.exercises).prefix(count) {
            var climb = try #require(Speeds.shared.climb(exercise.id, exercise.keys, start: 60, most: 100, Push()))
            // Read in free tempo first, then clean with the beat.
            for turn in [Climb.Turn.free, .clean] { _ = climb.count(turn, Push()) }
            _ = Speeds.shared.keep(climb, of: exercise.id, clean: 60)
        }
        let work = own.climbing
        #expect(work.shown.count == shown && work.more == more)
        #expect(work.shown.map(\.name) == own.course.atWork.prefix(3).map(\.name) && work.shown.allSatisfy { $0.value != "0%" && $0.value.hasSuffix("%") })
    }
}
