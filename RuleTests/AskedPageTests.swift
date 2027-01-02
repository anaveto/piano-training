import Foundation
import Testing

/// The page of a question by ear and in Theory: what it says before, while and after the answer, and what stands on its staves. And the page on which the questions are chosen.
@MainActor struct AskedPageTests {
    init() { begin() }

    /// These questions by hand, in C major and with nothing given but where `more` says so.
    private func settings(_ items: [String], _ more: String = "", besides: String = "") throws -> Settings {
        let isTheory = Quiz.kind(items[0])!.isTheory, chosen = items.map { "\"\($0)\"" }.joined(separator: ",")
        let quiz = #"{"kinds":["\#(items[0].prefix { $0 != ":" })"],"chosen":[\#(chosen)],"keys":[7],"spacing":1\#(isTheory ? #","isTheory":true"# : more.contains("first") ? "" : #","first":"Never""#)\#(more)}"#
        return try Settings(saved: Data((isTheory ? #"{"autoTheory":false,"theory":\#(quiz)\#(besides)}"# : #"{"autoNotes":false,"asksNotes":false,"heard":\#(quiz)\#(besides)}"#).utf8))
    }
    private func page(_ subject: Subject, _ settings: Settings) -> (page: AskedPage, own: Asker, statistics: Statistics) {
        let folder = scratch.appending(path: UUID().uuidString), statistics = Statistics(folder.appending(path: "statistics")), own = Asker(Player(), statistics, Course(subject, settings, folder.appending(path: "course")))
        own.enter()
        return (AskedPage(trainer: own, settings: settings), own, statistics)
    }
    /// The question stands open.
    private func asked(_ item: String, _ more: String = "", besides: String = "") async throws -> (page: AskedPage, own: Asker, statistics: Statistics) {
        let settings = try settings([item], more, besides: besides), all = page(Quiz.kind(item)!.isTheory ? .theory : .notes, settings)
        all.own.start(settings)
        await go(20) { all.own.takesAnswer }
        try #require(all.own.question?.item == item)
        return all
    }
    /// One that the automatic mode brings in. With `cursor`, that they are not taken for the settings of an early version, which said nothing of what is new.
    private func new(_ item: String) async throws -> (page: AskedPage, own: Asker, statistics: Statistics) {
        let isTheory = Quiz.kind(item)!.isTheory
        let settings = try Settings(saved: Data((isTheory ? #"{"cursor":"Note by note","autoTheory":true,"theoryOrder":["\#(item)"],"theory":{"isTheory":true,"showNew":true}}"# : #"{"autoNotes":true,"noteOrder":["\#(item)"]}"#).utf8)), all = page(isTheory ? .theory : .notes, settings)
        try #require(all.own.course.learning.contains(item))
        all.own.ask(item, settings)
        await go(20) { all.own.takesAnswer }
        try #require(all.own.isNew)
        return all
    }
    private func names(_ moments: [[Written]]) -> [String] { moments.map { $0.map { "\(Chord.name($0))\($0.step / 7)" }.joined(separator: " ") } }
    private func press(_ own: Asker, _ keys: Int...) async {
        keys.forEach { own.key($0, true) }
        await go(0.4)
        keys.forEach { own.key($0, false) }
    }

    // MARK: What is chosen

    @Test(arguments: [(true, true, false), (false, true, true), (false, false, false)]) func thereIsSomethingToAskUnlessNoneIsChosenByHand(_ isAutomatic: Bool, _ isEmpty: Bool, _ lacks: Bool) {
        for subject in [Subject.notes, .byEar, .theory] {
            var settings = Settings()
            settings[autoQuiz: subject] = isAutomatic
            if isEmpty { settings[quiz: subject].kinds = [] }
            #expect(settings.lacksQuestions(subject) == lacks)
        }
    }

    @Test func thePageSaysThatNothingIsChosen() throws {
        var settings = try settings(["numeral:major:V"])
        #expect(page(.theory, settings).page.prompt == " ")
        settings.theory.kinds = []
        #expect(page(.theory, settings).page.prompt == "Nothing is chosen")
        settings.autoTheory = true
        #expect(page(.theory, settings).page.prompt == " ")
    }

    @Test func beforeTheFirstQuestionThePageIsEmpty() throws {
        let own = page(.notes, try settings(["interval:u7"])).page
        #expect(own.title == " " && own.explained == nil && own.shown.isEmpty && own.before.isEmpty && own.names == " " && own.isRight == nil && own.choice == nil)
        #expect(own.room.steps == 28...38 && own.room.count == 1 && !own.room.chords)
    }

    // MARK: What is asked

    @Test(arguments: [("side:4", "Higher, lower or the same?"), ("interval:u7", "Interval"), ("chord:m:0", "Chord"), ("degree:major4", "Note in C"), ("numeral:major:V", "Play V in C major")])
    func theTitleTellsTheKindAndNotTheAnswer(_ item: String, _ title: String) async throws {
        let (page, own, _) = try await asked(item)
        #expect(page.title == title && page.explained == nil && page.isRight == nil)
        own.stop()
    }

    @Test(arguments: [("degree:major4", "Play the note"), ("interval:t7", "Play both notes"), ("chord:m:0", "Play the chord"), ("interval:u7", "Play the 2 notes: 0 of 2"), ("cadence:major:perfect", "Play the 2 chords: 0 of 2"),
                      ("scale:dorian", "Play the notes one after the other"), ("side:4", "Higher: any key to the right of it. Lower: any key to the left. The same: the same key")])
    func thePromptTellsWhatToPlay(_ item: String, _ prompt: String) async throws {
        let (page, own, _) = try await asked(item)
        #expect(page.prompt == prompt)
        own.stop()
    }

    /// How many there are is told only where it is no part of the answer.
    @Test(arguments: [("interval:u7", "Play the 2 notes: 1 of 2"), ("scale:dorian", "Play the notes one after the other: 1 so far")])
    func thePromptCountsWhatIsFound(_ item: String, _ prompt: String) async throws {
        let (page, own, _) = try await asked(item)
        await press(own, own.question!.answer[0][0].key)
        #expect(page.prompt == prompt)
        own.stop()
    }

    @Test func aCheckUpCountsItsQuestionsAndExplainsNothing() async throws {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        let settings = Settings(), (page, own, _) = page(.theory, settings)
        own.start(settings)
        await go(20) { own.takesAnswer }
        #expect(page.prompt.hasPrefix("Check-up, question 1: "))
        own.pass()
        #expect(own.phase == .shown && page.explained == nil && page.isRight == nil)
        own.stop()
    }

    // MARK: By ear

    /// Nothing but what was played stands there, each key with its colour; the name comes once it was found.
    @Test func byEarThePageShowsWhatWasPlayed() async throws {
        let (page, own, _) = try await asked("interval:u7")
        #expect(page.shown.isEmpty && page.colors.isEmpty && page.isHeard && page.before.isEmpty)
        await press(own, 60)
        await press(own, 66)
        #expect(names(page.shown) == ["C4", "F♯4"] && page.colors == [[true], [false]] && page.isRight == false && page.prompt == "Play the 2 notes: 0 of 2")
        await press(own, 60)
        await press(own, 67)
        #expect(names(page.shown) == ["C4", "G4"] && page.colors == [[true], [true]] && page.isRight == true && page.prompt == "Perfect fifth up: C – G")
        own.stop()
    }

    /// The name of a chord that was found would tell the next ones.
    @Test func byEarTheNamesComeWithTheWholeAnswer() async throws {
        let (page, own, _) = try await asked("progression:I-V-vi-IV"), question = try #require(own.question)
        question.answer[0].forEach { own.key($0.key, true) }
        await go(0.4)
        question.answer[0].forEach { own.key($0.key, false) }
        #expect(own.done == 1 && page.names == "·   ·   ·   ·")
        own.stop()
    }

    /// Broken off in the middle, and after a wrong answer: it is asked again with an empty page, and nothing of what was played before stands there.
    @Test(arguments: [[60], [60, 66]]) func begunAgainNothingOfBeforeStandsThere(_ keys: [Int]) async throws {
        let (page, own, _) = try await asked("interval:u7")
        for key in keys { await press(own, key) }
        try #require(page.shown.count == keys.count)
        own.stop()
        own.start(page.settings)
        #expect(page.shown.isEmpty && page.colors.isEmpty)
        await go(20) { own.takesAnswer }
        #expect(own.question?.item == "interval:u7" && page.shown.isEmpty)
        await press(own, 60)
        await press(own, 67)
        #expect(names(page.shown) == ["C4", "G4"] && page.isRight == true)
        own.stop()
    }

    /// It is black, and has its place beside the answer.
    @Test func theFirstNoteStandsThereWhereItIsGiven() async throws {
        let (page, own, _) = try await asked("interval:u7", #","first":"Always""#)
        #expect(names(page.shown) == ["C4"] && page.colors == [[nil]] && page.room.count == 3)
        await press(own, 60)
        #expect(names(page.shown) == ["C4", "C4"] && page.colors == [[nil], [true]])
        own.stop()
    }

    @Test func aChordByEarIsNamedOnceItIsFound() async throws {
        let (page, own, statistics) = try await asked("chord:m:0")
        #expect(page.hasNames(isTight: true) && page.names == " ")
        await own.answer(statistics, right: false)
        #expect(page.names == " " && page.isRight == false)
        await own.answer(statistics)
        #expect(page.names == "Am" && page.prompt == " " && page.isRight == true)
        own.stop()
    }

    /// The answer sounds, and is not written: by ear nothing tells it.
    @Test func byEarAnAnswerThatWasPassedIsNotTold() async throws {
        let (page, own, _) = try await asked("chord:m:0")
        own.pass()
        #expect(own.phase == .shown && page.isRight == nil && page.names == " " && page.prompt == " " && page.explained == nil && page.shown.isEmpty)
        own.stop()
    }

    @Test(arguments: [("interval:u7", "A new interval", "New: Perfect fifth up"), ("chord:m:0", "A new chord", "New: Minor chord")])
    func whatIsNewByEarIsNamedAndExplainedOnceItIsFound(_ item: String, _ before: String, _ after: String) async throws {
        let (page, own, statistics) = try await new(item)
        #expect(page.title == before && page.explained == nil)
        await own.answer(statistics)
        #expect(page.title == after && page.explained == Quiz.explained(item) && page.explained != nil)
        own.stop()
    }

    @Test func aNewDegreeIsCalledANote() async throws {
        let (page, own, _) = try await new("degree:major4"), key = try #require(own.question).key
        #expect(page.title == "A new note in \(key.name)")
        own.stop()
    }

    /// The first note stands before the answer, too, when that is shown for a verdict.
    @Test(arguments: [("side:4", 1), ("above:u7", 1), ("numeral:major:V", 0), ("interval:u7", 0)]) func theNoteToCountFromStandsBeforeTheAnswer(_ item: String, _ count: Int) async throws {
        let (page, own, _) = try await asked(item)
        #expect(page.before.count == count && names(page.before) == names(own.question!.given))
        own.stop()
    }

    // MARK: In Theory

    /// What it means is told after a mistake, with its notes.
    @Test func afterAMistakeTheAnswerIsWrittenAndExplained() async throws {
        let (page, own, statistics) = try await asked("numeral:major:V")
        #expect(page.shown.isEmpty && !page.isHeard && page.colors.isEmpty)
        await own.answer(statistics, right: false)
        #expect(names(page.shown) == ["G3 B3 D4"] && page.isRight == false && page.explained == Quiz.explained("numeral:major:V") && page.explained != nil && page.prompt == "Play the chord")
        await own.answer(statistics)
        #expect(names(page.shown) == ["G3 B3 D4"] && page.isRight == true && page.explained != nil && page.prompt == "G" && page.colors.isEmpty)
        own.stop()
    }

    @Test func whatWasRightAtOnceNeedsNoExplanation() async throws {
        let (page, own, statistics) = try await asked("numeral:major:V")
        await own.answer(statistics)
        #expect(names(page.shown) == ["G3 B3 D4"] && page.isRight == true && page.explained == nil)
        own.stop()
    }

    @Test func whatWasPassedIsWrittenAndExplained() async throws {
        let (page, own, _) = try await asked("numeral:major:V")
        own.pass()
        #expect(names(page.shown) == ["G3 B3 D4"] && page.isRight == nil && page.explained == Quiz.explained("numeral:major:V") && page.prompt == "G")
        own.stop()
    }

    @Test func whatIsNewInTheoryIsWrittenAtOnce() async throws {
        let (page, own, _) = try await new("numeral:major:V"), question = try #require(own.question)
        #expect(page.title == "New: Play V in \(question.key.full)" && names(page.shown) == names(question.answer) && page.explained == Quiz.explained("numeral:major:V"))
        own.stop()
    }

    /// A note that is given stays until the answer stands there; the notes of the answer come one by one.
    @Test func theAnswerGrowsOnTheStaff() async throws {
        let (above, own, statistics) = try await asked("above:u7")
        #expect(names(above.shown) == names(own.question!.given))
        await own.answer(statistics)
        #expect(names(above.shown) == names(own.question!.answer))
        own.stop()
        let (scale, other, _) = try await asked("scale:dorian")
        let line = other.question!.answer
        await press(other, line[0][0].key)
        await press(other, line[1][0].key)
        #expect(line.count == 8 && names(scale.shown) == names(Array(line.prefix(2))))
        other.stop()
    }

    @Test func theChordsOfACadenceAreNamedAsTheyAreFound() async throws {
        let (page, own, statistics) = try await asked("cadence:major:perfect"), question = try #require(own.question)
        #expect(page.names == "·   ·")
        await press(own, question.answer[0][0].key, question.answer[0][1].key, question.answer[0][2].key)
        #expect(page.names == question.names[0] + "   ·" && page.prompt == "Play the 2 chords: 1 of 2")
        await press(own, question.answer[1][0].key, question.answer[1][1].key, question.answer[1][2].key)
        #expect(page.names == question.names.joined(separator: "   ") && page.prompt == question.says && statistics.session(.theory).count == 1)
        own.stop()
    }

    /// Its name stands over the line already.
    @Test func aNoteThatIsReadIsNamedOnce() async throws {
        let (page, own, statistics) = try await asked("staff:bass:2")
        #expect(page.names == " ")
        await own.answer(statistics)
        #expect(page.names == "B2" && page.prompt == " ")
        own.stop()
    }

    /// Without names their line stays free where there is room for it.
    @Test func theLineOfTheNamesIsThereWhereItHasRoom() async throws {
        let (page, own, _) = try await asked("numeral:major:V")
        #expect(page.hasNames(isTight: false) && !page.hasNames(isTight: true))
        own.stop()
    }

    // MARK: The room

    /// A whole iPad, two thirds of one, a window hardly wider than high, a third; the height is what the bar leaves.
    @Test(arguments: [(1180.0, 740.0, true), (1133, 664, true), (960, 740, true), (820, 1100, false), (794, 754, false), (800, 740, false), (585, 740, false)])
    func theErrorsStandBesideTheQuestionWhereItKeepsItsWidth(_ width: Double, _ height: Double, _ isBeside: Bool) {
        #expect(AskedPage.isAcross(CGSize(width: width, height: height)) == isBeside)
    }

    @Test(arguments: [("circle:find", false, 2), ("circle:find", true, 2), ("above:u7", false, 1), ("above:u7", true, 2)])
    func onlyTheCircleGivesWayToASecondLine(_ item: String, _ isNarrow: Bool, _ count: Int) async throws {
        let (page, own, _) = try await asked(item)
        #expect(page.lines(isNarrow: isNarrow) == count)
        own.stop()
    }

    // MARK: The staves

    /// By steps, middle C is 28: both staves as far as their middle at least, a single one with two ledger lines on each side.
    @Test(arguments: [("numeral:major:V", 25...38, 1, true), ("scale:dorian", 28...38, 9, false), ("cadence:major:perfect", 25...38, 2, true), ("staff:bass:2", 14...30, 1, false), ("far:bass:-11", 7...30, 1, false), ("far:treble:17", 26...47, 1, false)])
    func theStavesHaveRoomForTheWholeAnswer(_ item: String, _ steps: ClosedRange<Int>, _ count: Int, _ hasChords: Bool) async throws {
        let (page, own, _) = try await asked(item), room = page.room
        #expect(room.steps.contains(steps.lowerBound) && room.steps.upperBound == steps.upperBound && room.count == count && room.chords == hasChords)
        #expect(own.question!.answer.joined().allSatisfy { room.steps.contains($0.step) })
        own.stop()
    }

    /// And by ear for what was played far from it.
    @Test func theStavesGrowWithAKeyFarAway() async throws {
        let (page, own, _) = try await asked("interval:u7")
        #expect(page.room.steps == 28...38 && page.room.count == 2)
        await press(own, 36)
        #expect(page.room.steps == 14...38)
        own.stop()
    }

    @Test func higherOrLowerHasRoomForBothNotes() async throws {
        let (page, own, _) = try await asked("side:4")
        #expect(page.room.count == 2)
        own.stop()
    }

    // MARK: The player's own verdict

    /// While it is asked for, nothing tells how it went, and the notes have the room of the loudspeaker.
    @Test func theOwnVerdictIsAskedForWithoutATell() async throws {
        let (page, own, _) = try await asked("chord:m:0", besides: #","verdictEverywhere":true"#)
        #expect(page.isHeard)
        await press(own, 60, 63, 68)
        #expect(own.verdict.isOpen && !page.isHeard && page.prompt == " " && page.isRight == nil && page.now == nil)
        own.verdict.act(.right)
        #expect(own.verdict.stage == .told && page.isRight == false)
        own.stop()
    }

    @Test func missingNotesAreToldOnceTheVerdictIsGiven() async throws {
        let (page, own, _) = try await asked("chord:7:0", besides: #","verdictEverywhere":true"#)
        // C7 without its third.
        await press(own, 60, 67, 70)
        #expect(own.verdict.isOpen && page.prompt == " ")
        own.verdict.act(.right)
        #expect(page.prompt == "Some notes were missing")
        own.stop()
    }

    // MARK: Whole tunes, and what is played in another key

    /// Asked for in the automatic mode, whatever is learned.
    private func heard(_ subject: Subject, _ kind: Quiz.Kind, _ more: String = "") async throws -> (page: AskedPage, own: Asker, item: String) {
        let settings = try Settings(saved: Data(#"{"heard":{},"verdictEverywhere":false\#(more)}"#.utf8)), all = page(subject, settings), item = try #require(settings[quiz: subject].items(kind).first)
        all.own.ask(item, settings)
        await go(400) { all.own.takesAnswer }
        try #require(all.own.question?.item == item)
        return (all.page, all.own, item)
    }

    @Test(.enabled(if: LeadBook.isThere), arguments: [(Quiz.Kind.whole, "", "notes"), (.roots, ": its bass notes", "notes"), (.backed, ": its chords", "chords")])
    func aWholeTuneIsHeardPhraseByPhrase(_ kind: Quiz.Kind, _ what: String, _ asked: String) async throws {
        let (page, own, _) = try await heard(.byEar, kind), part = try #require(own.question?.part), count = own.question!.answer.count
        #expect(page.title == part.title && page.name == nil && part.words == "Phrase 1 of \(part.count)\(what)")
        // The first phrase of some tunes has one bass note, or one chord.
        #expect(page.prompt == (count == 1 ? "Play the \(asked.dropLast())" : "Play the \(count) \(asked): 0 of \(count)"))
        own.stop()
    }
    /// The two keys stand above it, and under them which tune it is: a new one is called new.
    @Test(.enabled(if: LeadBook.isThere), arguments: [(Quiz.Kind.familiar, "New: "), (.memory, "")]) func inAnotherKeyBothKeysAreTold(_ kind: Quiz.Kind, _ new: String) async throws {
        let (page, own, item) = try await heard(.shift, kind), question = try #require(own.question), tune = try #require(Shift.tune(item))
        #expect(page.title == "Heard in \(try #require(question.heardIn).full). Play it in \(question.key.full).")
        #expect(page.name == "\(new)“\(tune.title)”")
        own.stop()
    }
    /// The beginning of a tune that is known is named, also where nothing is new; a progression only where it is new.
    @Test(.enabled(if: LeadBook.isThere)) func aKnownTuneIsNamedInTheOtherKey() async throws {
        let (page, own, item) = try await heard(.shift, .familiar, #","shifted":{"showNew":false}"#)
        #expect(page.name == "“\(try #require(Shift.tune(item)).title)”")
        own.stop()
    }
    @Test(arguments: [true, false]) func aProgressionInAnotherKeyIsNamedWhereItIsNew(_ isNew: Bool) async throws {
        let first = try #require(Settings().shifted.items(.row).first), (page, own, item) = try await heard(.shift, .row, #","cursor":"Note by note","shiftOrder":["\#(first)"],"shifted":{"showNew":\#(isNew)}"#)
        #expect(own.isNew == isNew && page.name == (isNew ? "New: " + own.course.name(item) : nil))
        own.stop()
    }

    /// A tune whose phrases are all asked for at once; `kind` by what goes under it. Of four phrases, in C major.
    private func whole(_ kind: Quiz.Kind, _ phrases: Range<Int>? = nil, fromMemory: Bool = false, way: String? = nil) throws -> Question {
        let tune = try #require(LeadBook.shared.tunes.first { $0.song.map { $0.parts.count >= 9 } == true }), made = try #require(WholeTune(tune, in: MusicKey(rawValue: tune.minor ? 22 : 7), swings: nil))
        var own = try #require(made.question("\(kind.rawValue):\(tune.id)", .init(form: .free, phrases: phrases ?? 0..<made.parts.count), tempo: 100, given: false, upper: 50, low: 60, fromMemory: fromMemory))
        own.way = way
        return own
    }
    @Test(.enabled(if: LeadBook.isThere), arguments: [(Quiz.Kind.whole, false, nil, "Play it, in your own way"), (.backed, false, nil, "Play it with both hands, in your own way"), (.whole, true, nil, "Play all of it from memory, in C"),
                                                      (.roots, true, nil, "Play all of it from memory with both hands, in C"), (.chorded, true, "a fourth up, and from phrase 3 on a tone up still", "Play all of it from memory with both hands, a fourth up")] as [(Quiz.Kind, Bool, String?, String)])
    func whatToDoWithAWholeTuneIsSaid(_ kind: Quiz.Kind, _ fromMemory: Bool, _ way: String?, _ words: String) throws { #expect(try whole(kind, fromMemory: fromMemory, way: way).task.replacing(" minor", with: "").replacing(" major", with: "") == words) }

    /// What a whole tune lacked, the phrases first. Which chords is not told.
    @Test(.enabled(if: LeadBook.isThere)) func whatAWholeTuneLackedIsSaid() throws {
        let own = try whole(.backed), part = try whole(.backed, 2..<6), bass = try whole(.roots), count = try #require(own.want).chords.count
        func lacks(_ share: Double = 1, lost: [Int] = [], off: Int = 0) -> Recall.Heard { Recall.Heard(share: share, lost: lost, off: Array(0..<off)) }
        #expect(own.told(lacks(lost: [1])) == "Not found: phrase 2" && own.told(lacks(lost: [0, 3])) == "Not found: phrases 1, 4" && part.told(lacks(lost: [1])) == "Not found: phrase 4")
        #expect(own.told(lacks(lost: [0, 1, 2, 3, 4, 5])) == "Not found: phrases 1, 2, 3, 4, 5, 6" && own.told(lacks(lost: [0, 1, 2, 3, 4, 5, 6])) == "Not found: phrases 1, 2, 3, 4, 5, 6 and more")
        #expect(own.told(lacks(off: count)) == "The tune is there. Chords without their bass note or third: \(count) of \(count)")
        #expect(bass.told(lacks(off: bass.want!.chords.count)) == "The tune is there. Chords without their bass note: \(bass.want!.chords.count) of \(bass.want!.chords.count)")
        #expect(own.told(lacks(0.3)).hasPrefix("30% of the tune was there, ") && own.told(lacks()) == "The upper line is there, the bass is not")
    }
    @Test(.enabled(if: LeadBook.isThere), arguments: [("", " "), ("A tune", "A tune")]) func ofAWholeTuneThatWasRightNothingIsMissing(_ says: String, _ words: String) throws {
        var own = try whole(.whole)
        own.says = says
        #expect(own.told(nil) == words)
    }

    /// All of it sounds first: who knows it need not wait.
    @Test(.enabled(if: LeadBook.isThere)) func theWholeTuneIsListenedToFirst() async throws {
        let settings = try Settings(saved: Data(#"{"heard":{},"verdictEverywhere":false}"#.utf8)), (page, own, _) = page(.byEar, settings), item = try #require(settings.byEar.items(.whole).first)
        own.ask(item, settings)
        await go(20) { own.phase == .playing && own.question != nil }
        try #require(own.question?.part?.form == .listen)
        #expect(page.prompt == "Listen to all of it, or play a key when that is enough")
        own.stop()
        #expect(page.prompt == " ")
    }

    @Test(.enabled(if: Library.isThere)) func ofBothHandsOnlyHowMuchWasThereIsTold() async throws {
        let (page, own, _) = try await heard(.byEar, .hands, #","byEar":{"help":1}"#)
        #expect(page.title == "Both hands in \(own.question!.key.name)" && page.prompt == "Play it with both hands, in your own way")
        await press(own, 21)
        #expect(page.prompt == "It counts when the hands rest")
        // A few keys are no try yet.
        for key in 22...41 { await press(own, key) }
        await go(60) { own.phase == .shown }
        #expect(page.prompt.wholeMatch(of: /\d+% of the tune was there, \d+% is enough/) != nil, "\(page.prompt)")
        own.stop()
    }

    @Test(arguments: [(WholeTune.Form.listen, 0..<4, false, "The whole tune"), (.line, 1..<2, false, "Phrase 2 of 4"), (.line, 1..<3, false, "Phrases 2 to 3 of 4"), (.bass, 0..<1, false, "Phrase 1 of 4: its bass notes"),
                      (.chords, 0..<2, false, "Phrases 1 to 2 of 4: its chords"), (.free, 0..<2, true, "Phrases 1 to 2 of 4 from memory"), (.free, 0..<4, true, "The whole tune from memory")])
    func whichPhrasesAreAskedForIsSaid(_ form: WholeTune.Form, _ phrases: Range<Int>, _ isFromMemory: Bool, _ words: String) {
        #expect(Question.Phrases(title: "", form: form, phrases: phrases, count: 4, isFromMemory: isFromMemory).words == words)
    }

    /// Melodies alone are played in time, line after line; more than these is asked for one by one.
    @Test(arguments: [(#""kinds":["melody"]"#, false), (#""kinds":["whole"]"#, true), (#""kinds":["melody","hands"]"#, true)]) func melodiesAloneHaveTheirOwnPage(_ kinds: String, _ asks: Bool) throws {
        #expect(try Settings(saved: Data(#"{"heard":{},"autoByEar":false,"byEar":{\#(kinds)}}"#.utf8)).asksTunes == asks)
    }

    /// A tune of one phrase has no other: it is not called the whole one.
    @Test func theOnlyPhraseIsPhraseOneOfOne() { #expect(Question.Phrases(title: "", form: .line, phrases: 0..<1, count: 1, isFromMemory: false).words == "Phrase 1 of 1") }

    /// Who wrote it, where that is known, and how long it is; in another key with all its repeats.
    @Test(.enabled(if: LeadBook.isThere), arguments: [(Quiz.Kind.whole, Subject.byEar), (.memory, .shift)]) func aTuneIsListedWithItsComposerAndItsBars(_ kind: Quiz.Kind, _ subject: Subject) throws {
        let all = Settings()[quiz: subject].tunes(kind, "")
        for own in all.prefix(40) {
            let tune = try #require(kind == .memory ? Shift.tune(own.item) : LeadBook.shared.named[Quiz.rest(own.item)]), bars = try #require(kind == .memory ? Shift.song(own.item) : tune.song).count
            #expect(own.words == (tune.by.isEmpty ? "\(bars) bars" : "\(tune.by), \(bars) bars"))
        }
        #expect(!all.isEmpty)
    }

    /// Hundreds of tunes are chosen in a list with a search.
    @Test(.enabled(if: LeadBook.isThere)) func wholeTunesAreFoundByTitleAndComposer() throws {
        var own = Settings().byEar
        let all = own.tunes(.whole, ""), one = try #require(all.first { $0.words.contains(",") }), composer = String(one.words.prefix { $0 != "," })
        #expect(all.count == own.items(.whole).count && own.chosenTunes(.whole) == "All")
        #expect(own.tunes(.whole, one.title).contains { $0.item == one.item } && own.tunes(.whole, composer).contains { $0.item == one.item } && own.tunes(.whole, "no such tune").isEmpty)
        own.turn(one.item)
        #expect(own.chosenTunes(.whole) == "1 chosen" && own.chosenTunes(.roots) == "All")
    }

    // MARK: A tune, and passages of real pieces

    @Test(.enabled(if: LeadBook.isThere)) func theChordsOfATuneAreNamedAsTheyAreFound() async throws {
        let (page, own, _) = try await asked("tune:3"), question = try #require(own.question), count = question.answer.count
        #expect(page.prompt == "Play any chord that fits: 0 of \(count)" && page.now == 0 && page.isHeard && page.names == Array(repeating: "·", count: count).joined(separator: "   "))
        question.moments[0].forEach { own.key($0, true) }
        await go(0.4)
        question.moments[0].forEach { own.key($0, false) }
        #expect(page.prompt == "Play any chord that fits: 1 of \(count)" && page.now == 1 && page.names == ([own.name(at: 0)!] + Array(repeating: "·", count: count - 1)).joined(separator: "   "))
        own.pass()
        #expect(page.now == nil && page.prompt == question.tune!.title && page.names == question.names.joined(separator: "   "))
        own.stop()
    }

    /// Each chord on its own line or on two; none beyond those that were played.
    @Test(.enabled(if: LeadBook.isThere)) func theChordsOfATuneAreMarkedWhereTheyStand() async throws {
        let (_, own, _) = try await asked("tune:3"), tune = try #require(own.question?.tune), count = tune.places.count, lines = try tune.sheet([]).engraved(theEngraver, tolerant: true).piece.lines
        let spans = lines.map { tune.spans(on: $0, count) }
        #expect(Set(spans.joined().map(\.index)) == Set(0..<count) && spans.joined().allSatisfy { $0.from < $0.to })
        #expect(spans.allSatisfy { line in zip(line, line.dropFirst()).allSatisfy { $0.to <= $1.from } })
        #expect(Set(lines.flatMap { tune.spans(on: $0, 1) }.map(\.index)) == [0])
        own.stop()
    }

    @Test(.enabled(if: ExampleBook.isThere)) func aPassageKeepsWhatWouldTellTheAnswer() async throws {
        let (page, own, statistics) = try await asked("leads:major:V7/V"), example = try #require(own.question?.example)
        #expect(!page.isOpen && !example.hidden.isEmpty && example.covered(false) == example.hidden && example.words(false) == " ")
        await own.answer(statistics)
        await go(1) { own.phase == .shown }
        #expect(page.isOpen && example.covered(true).isEmpty && example.words(true) == example.title && example.coloured(true) == example.chosen)
        own.stop()
    }

    @Test(.enabled(if: ExampleBook.isThere)) func answersInWordsAreTapped() async throws {
        let (page, own, _) = try await asked("foreign:suspension"), question = try #require(own.question)
        #expect(page.prompt == "Tap the answer, or play its key" && page.choice == nil && page.isHeard)
        own.isTapped = true
        #expect(page.prompt == "Tap the answer")
        own.choose(try #require(question.choices.firstIndex { $0.hasPrefix("It is held over") }))
        await go(1) { own.phase == .shown }
        #expect(page.choice == question.answer[0][0].key)
        own.stop()
    }

    // MARK: An answer to mark

    /// Two heads of a chord, ten points apart: the nearer one, and none from 44 points on.
    @Test(arguments: [(100.0, 103.0, 0), (100, 107, 1), (143, 100, 0), (144, 100, nil), (300, 300, nil)]) func aTapMeansTheNearestNote(_ x: Double, _ y: Double, _ index: Int?) {
        #expect(PlayedAnswer.Note.nearest(CGPoint(x: x, y: y), [CGRect(x: 95, y: 96, width: 10, height: 8), CGRect(x: 95, y: 106, width: 10, height: 8)]) == index)
    }
    @Test func aTapWithoutNotesMeansNothing() { #expect(PlayedAnswer.Note.nearest(.zero, []) == nil) }

    @Test(arguments: [(Bool?.none, "C♯4", "C♯ E"), (true, "C♯4, right", "C♯ E, right"), (false, "C♯4, wrong", "C♯ E, wrong")]) func aNoteAndAChordAreReadAloudWithTheirVerdict(_ isRight: Bool?, _ note: String, _ chord: String) {
        let own = PlayedAnswer.Note(written: Written(step: 28, alter: 1), isRight: isRight)
        #expect(own.said == note && PlayedAnswer.Note.said([own, .init(written: Written(step: 30, alter: 0))]) == chord)
    }

    // MARK: The choice

    @Test func aTapOnAKindOrAnItemChoosesItAndASecondOneNot() {
        var own = Quiz(.notes)
        own.kinds = [.chord]
        own.turn(.interval)
        #expect(own.kinds == [.chord, .interval])
        own.turn(.chord)
        #expect(own.kinds == [.interval])
        own.turn("interval:u7")
        #expect(own.chosen == ["interval:u7"] && own.hasChosen(.interval) && !own.hasChosen(.chord))
        own.turn("interval:u7")
        #expect(own.chosen.isEmpty && !own.hasChosen(.interval))
    }

    @Test func theChosenKindsStandInOneLineInTheirOrder() {
        var own = Quiz(.notes)
        own.kinds = [.chord, .side]
        #expect(own.titles == "Higher or lower, Chords")
    }

    @Test func aKindHasItsOwnItems() {
        #expect(Quiz(.notes).items(.side) == ["side:12", "side:7", "side:4", "side:2", "side:1"] && Quiz(.theory).items(.side).isEmpty)
    }

    @Test(arguments: [(Quiz.Kind.progression, 2), (.signature, 2), (.leads, 2), (.interval, 4), (.chord, 4)]) func longNamesStandInTwoColumns(_ kind: Quiz.Kind, _ count: Int) { #expect(Quiz.columns(kind) == count) }

    /// What the heading says already is left out.
    @Test(arguments: [("chord:m:0", Quiz.Kind.chord, "Minor chord"), ("melody:3", .melody, "About level 1.5 by ear"), ("nothing", .chord, "nothing")]) func anItemIsNamedUnderItsKind(_ item: String, _ kind: Quiz.Kind, _ title: String) {
        #expect(Quiz.title(item, kind) == title)
    }
    @Test func aBassLineIsNamedByItsChords() throws {
        let item = try #require(Quiz(.notes).items(.bass).first)
        #expect("Bass line of " + Quiz.title(item, .bass) == Quiz.name(item))
    }

    @Test(arguments: [(true, "Listen, then find the same notes on the piano."), (false, "Listen, then play the same in the same time.")]) func theStartPageSaysWhetherTheTimeCounts(_ isFree: Bool, _ words: String) {
        var settings = Settings()
        settings.byEar.isFree = isFree
        #expect(settings.byEarWords == words + " The page shows only what you played, and whether it was right.")
    }
}
