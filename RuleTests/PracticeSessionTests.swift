import Foundation
import Testing

/// The page of Automatic practice: the card that names what comes next, the line over an area while it runs, and the list at the end.
@MainActor struct PracticeSessionTests {
    let home = scratch.appending(path: UUID().uuidString)
    init() { begin() }

    /// A session of Theory alone, at its first card.
    private func session(_ change: (inout Settings) -> Void = { _ in }) -> (practice: Practice, statistics: Statistics) {
        var settings = Settings()
        settings.practiceWithout = Set(Subject.allCases.filter { $0 != .theory }.map(\.rawValue))
        change(&settings)
        let statistics = Statistics(home.appending(path: "statistics")), practice = Practice.opened(Courses(settings, home), statistics, settings)
        practice.now = { Date(timeIntervalSince1970: Clock.now) }
        return (practice, statistics)
    }
    private func card(_ practice: Practice) throws -> PracticeCard { try .init(practice: practice, block: #require(practice.block), notices: Notices()) }

    // MARK: The card

    @Test func aSessionStandsAtItsFirstCard() throws {
        let practice = session().practice
        #expect(practice.stage == .card && practice.block?.subject == .theory && practice.blocks.count == 1)
        #expect(try card(practice).head == "First")
    }

    @Test func theOnesAfterItAreNext() throws {
        let (practice, statistics) = session { $0.practiceWithout.remove("notes") }
        practice.begin()
        practice.skip(statistics)
        #expect(practice.stage == .card)
        #expect(try card(practice).head == "Next")
    }

    @Test func itSaysWhyOrThatTheKeyboardIsGone() throws {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        var own = try card(session().practice)
        #expect(own.reason == "Check-up: finds where to begin")
        own.hasKeyboard = false
        #expect(own.reason == "Keyboard disconnected")
    }

    /// The card and the start page of a training say of the pedal what it does once the training runs: by ear it plays the same once more, and where the right one is played with, it does not pause.
    @Test(arguments: WorkRunTests.asked + WorkRunTests.played, [true, false]) func itSaysOfThePedalWhatThePedalDoes(_ subject: Subject, _ isFree: Bool) throws {
        let desk = try Bench(subject, #"{"options":{},"pedal":64,"rightButton":66,"byEar":{"isFree":\#(isFree)}}"#)
        #expect(WorkRun.Sign.before(subject, desk.settings) == desk.sign)
    }

    @Test(arguments: [(Subject.theory, false), (.rhythm, true)]) func theCardSaysHowToStart(_ subject: Subject, _ sparesRight: Bool) throws {
        let alone = Set(Subject.allCases.filter { $0 != subject }.map(\.rawValue))
        var own = try card(session { $0.practiceWithout = alone }.practice)
        #expect(own.sign == .start(sparesRight: sparesRight, hearsAgain: false))
        own.hasKeyboard = false
        #expect(own.sign == nil)
        #expect(try card(session { ($0.practiceWithout, $0.waitForPedal) = (alone, false) }.practice).sign == nil)
    }

    /// What follows in the same session comes as the next exercise of a training does: nothing asks for the pedal. Each new session waits for it again, and its card says so.
    @Test func onlyANewSessionWaitsForThePedal() throws {
        let practice = Rounds([.chords, .theory, .byEar]).practice
        practice.start()
        var signs: [Bool: Set<Bool>] = [:]
        while practice.blocks.count < 12, practice.stage == .card, let block = practice.block {
            signs[block.goesOn, default: []].insert(try card(practice).sign != nil)
            practice.begin()
            signs[block.goesOn, default: []].insert(practice.waits)
            while !practice.isOver() { Clock.now += 5; practice.practise() }
            practice.finish(share: 1)
        }
        #expect(signs == [false: [true], true: [false]])
    }

    /// "every session starts paused and you press the middle pedal to start a session": the pedal on the card opens it, and it waits for the next one; where nothing is to wait for the pedal it runs.
    @Test(arguments: [true, false]) func thePedalOpensItPaused(_ waits: Bool) throws {
        let practice = session { $0.waitForPedal = waits }.practice
        try card(practice).pedal()
        #expect(practice.stage == .training && practice.waits == waits)
    }

    enum Over: CaseIterable { case keyboard, settings, background }
    private func under(_ over: Over, _ practice: Practice) throws -> PracticeCard {
        var own = try card(practice)
        switch over {
        case .keyboard: own.hasKeyboard = false
        case .settings: own.isSet = true
        case .background: own.isActive = false
        }
        return own
    }

    @Test(arguments: [Over.keyboard, .settings]) func whereNobodyCanPlayThePedalStartsNothing(_ over: Over) throws {
        let practice = session().practice
        try under(over, practice).pedal()
        #expect(practice.stage == .card)
    }

    /// The training stands there when the card's time is over, and waits for the pedal.
    @Test func itGoesByItself() async throws {
        let practice = session { $0.practiceCard = 4 }.practice, own = try card(practice), task = Task { await own.wait() }
        await go(3.9)
        #expect(practice.stage == .card)
        await go(0.2)
        #expect(practice.stage == .training && practice.waits)
        await task.value
    }

    /// Nor while the settings or a message stand above it, nor behind another app.
    @Test(arguments: Over.allCases) func itsTimeDoesNotRunWhereNobodyCanPlay(_ over: Over) async throws {
        let practice = session().practice, own = try under(over, practice)
        #expect(!own.runs)
        await own.wait()
        #expect(practice.stage == .card)
    }

    @Test func itsTimeEndsWhenItIsLeft() async throws {
        let practice = session { $0.practiceCard = 4 }.practice, own = try card(practice), task = Task { await own.wait() }
        await go(2)
        task.cancel()
        await go(10)
        #expect(practice.stage == .card)
    }

    /// Nothing of it can be asked any more: it ends. Where something was answered it was practised, and comes again; else it does not come again today.
    @Test(arguments: [(nil, true), (0.5, false)] as [(Double?, Bool)]) func aTrainingWithNothingLeftToAskEnds(_ share: Double?, _ isGone: Bool) async {
        let practice = session().practice
        practice.begin()
        #expect(practice.stage == .training)
        practice.leaves { share }
        await go(1) { practice.stage != .training }
        #expect(practice.stage != .training && practice.blocks[0].share == share && practice.without.contains(.theory) == isGone)
    }

    // MARK: Messages come between two areas

    /// A pop-up holds the card until it is taken away.
    @Test func aBreakIsSuggestedOnTheCard() throws {
        let own = try card(session { ($0.practiceBreak, $0.noticeHolds) = (25, true) }.practice)
        own.notices.practised(26 * 60, now: .now)
        #expect(own.runs)
        own.opened()
        #expect(own.notices.open?.text == "26 min of practice: time for a short break" && !own.runs)
        own.notices.dismiss()
        #expect(own.runs)
    }

    @Test func withoutBreaksNoneIsSuggested() throws {
        let own = try card(session { $0.practiceBreak = 0 }.practice)
        own.notices.practised(200 * 60, now: .now)
        own.opened()
        #expect(own.notices.open == nil)
    }

    /// The settings may change while the card stands there: the next message goes by the new ones.
    @Test(arguments: [true, false]) func messagesGoByTheSettingsOfTheSession(_ holds: Bool) throws {
        let own = try card(session { $0.noticeHolds = holds }.practice)
        own.notices.settings.noticeHolds = !holds
        own.told()
        own.notices.add(.init(id: "due", text: "Something is due"))
        own.notices.gap()
        #expect(own.notices.open?.id == "due" && own.runs == !holds)
    }

    // MARK: Another keyboard, another choice

    @Test(arguments: [0, 1, 2, 3, 4, 5]) func aSessionHearsOfAnotherKeyboardAndOfWhatIsLeftOut(_ change: Int) {
        let before = Settings()
        var now = before
        switch change {
        case 0: now.keyCount = 61
        case 1: now.mostKeys = 61
        case 2: now.practiceWithout = ["solo"]
        case 3: now.practiceWithoutAreas = ["rhythm.straight"]
        case 5: now.keyRange = 48...72
        default: now.practiceCard = 9
        }
        #expect((now.fitted == before.fitted) == (change == 4))
    }

    // MARK: The line over an area

    @Test(arguments: [(true, "Skip the check-up"), (false, "Next training")]) func theButtonSaysWhatIsLeft(_ isCheckUp: Bool, _ words: String) {
        UserDefaults.standard.register(defaults: ["checkUp": isCheckUp])
        #expect(session().practice.skipWords == words)
    }

    @Test func moreOfThisSaysHowMuch() {
        let practice = session { $0.practiceBlock = 5 }.practice
        practice.begin()
        #expect(practice.moreWords == "More of this")
        practice.addMore()
        #expect(practice.moreWords == "+ 5 min")
        practice.addMore()
        #expect(practice.moreWords == "+ 10 min")
    }

    /// One of its five minutes was played.
    @Test func theBarSaysHowMuchIsDone() {
        let practice = session { $0.practiceBlock = 5 }.practice
        #expect(practice.done == 0 && practice.doneWords == "" && practice.leftWords == nil)
        practice.begin()
        for _ in 0...4 { practice.practise(); Clock.now += 15 }
        #expect(practice.done == 0.2 && practice.doneWords == "20%" && practice.leftWords == nil)
    }

    @Test func aCheckUpSaysHowMuchIsLeft() throws {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        var settings = Settings()
        settings.practiceWithout = Set(Subject.allCases.filter { $0 != .theory }.map(\.rawValue))
        let courses = Courses(settings, home), practice = Practice.opened(courses, Statistics(home.appending(path: "statistics")), settings)
        practice.begin()
        courses.theory.begin()
        let words = try #require(practice.leftWords)
        #expect(words.hasPrefix("about ") && words.hasSuffix("questions left"))
    }

    // MARK: On to the next one

    /// One of two answers was right.
    @Test func whatWasAnsweredCountsWhenItIsSkipped() {
        let (practice, statistics) = session()
        practice.begin()
        statistics.begin(.theory)
        statistics.add(.theory, [("a", true), ("b", false)])
        practice.skip(statistics)
        #expect(practice.blocks[0].share == 0.5 && practice.stage != .training)
    }

    @Test func withoutAnAnswerThereIsNoShare() {
        let (practice, statistics) = session()
        practice.begin()
        statistics.begin(.theory)
        practice.skip(statistics)
        #expect(practice.blocks[0].share == nil)
    }

    /// An answer whose own verdict is still asked for counts, too.
    @Test func theAnswerThatStandsOpenCountsFirst() {
        let (practice, statistics) = session()
        practice.begin()
        statistics.begin(.theory)
        practice.settle = { statistics.add(.theory, [("a", true)]) }
        practice.skip(statistics)
        #expect(practice.blocks[0].share == 1)
    }

    @Test func whatIsLeftOutForTodayDoesNotComeAgain() throws {
        let (practice, statistics) = session { $0.practiceWithout.remove("rhythm") }
        practice.begin()
        let left = try #require(practice.block?.subject)
        practice.notToday(statistics)
        #expect(practice.without == [left] && practice.block?.subject != left && practice.block != nil)
    }

    /// Asked before each question: a round that was begun goes on to its end, also past the time; then the page changes with what was right.
    @Test func itEndsWithTheShareOfWhatWasRight() async {
        let practice = session { ($0.practiceBlock, $0.plan.round) = (1, 3) }.practice
        practice.begin()
        #expect(!practice.closes { 0.75 })
        await go(1)
        #expect(practice.stage == .training)
        for _ in 0..<9 { practice.practise(); Clock.now += 15 }
        #expect(!practice.closes { 0.75 } && !practice.closes { 0.75 }, "the second and the third question")
        #expect(practice.closes { 0.75 })
        await go(1)
        #expect(practice.stage != .training && practice.blocks[0].share == 0.75)
    }

    // MARK: At the end

    @Test func theListSaysWhatWasDone() {
        let practice = session().practice
        var block = Practice.Block(id: 0, subject: .theory, reason: "")
        #expect(practice.line(block) == .init(title: "Keys, intervals, analysis", right: nil, time: "0 min", learned: nil))
        (block.seconds, block.share, block.learned) = (320, 0.834, ["C major", "G major"])
        #expect(practice.line(block) == .init(title: "Keys, intervals, analysis", right: "83% right", time: "5 min", learned: "Learned: C major, G major"))
    }

    /// A check-up may bring in hundreds.
    @Test func ofWhatWasLearnedTwelveAreNamed() {
        var block = Practice.Block(id: 0, subject: .theory, reason: "")
        block.learned = (1...13).map { "\($0)" }
        #expect(session().practice.line(block).learned == "Learned: 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12")
    }

    @Test func itSaysHowLongItTook() {
        let practice = session().practice
        practice.begin()
        for _ in 0...8 { practice.practise(); Clock.now += 15 }
        practice.end()
        #expect(practice.totalWords == "This session: 2 min" && practice.nothing == nil)
    }

    @Test func aSessionWithoutATrainingSaysSo() {
        let practice = session { $0.practiceWithout = Set(Subject.allCases.map(\.rawValue)) }.practice
        #expect(practice.stage == .done && practice.nothing == "Nothing left for today: every training was left out." && practice.totalWords == "This session: 0 min")
    }
}
