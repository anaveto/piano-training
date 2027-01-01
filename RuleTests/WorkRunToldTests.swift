import Foundation
import Testing

/// What a training is told, and when: to stand ready, to begin, to hold, to go by other settings. A training that only writes it down stands for all of them; WorkRunTests has the real ones.
@MainActor struct WorkRunToldTests {
    init() { begin() }

    private let waiting = Settings()
    private var atOnce: Settings {
        var own = Settings()
        own.waitForPedal = false
        return own
    }

    // MARK: From the first look to the pause

    @Test func itStandsReadyUntilThePedalAndHoldsAtTheNext() {
        let table = Table(waiting)
        #expect(table.told == ["goes by the settings", "stands ready"])
        #expect(table.pedal() && table.told == ["goes by the settings", "begins"])
        #expect(table.pedal() && table.told == ["holds"])
        #expect(table.pedal() && table.told == ["goes by the settings", "begins"])
    }

    @Test func withoutWaitingItBeginsAtOnce() { #expect(Table(atOnce).told == ["goes by the settings", "begins"]) }

    @Test func thePageMadeAnewTellsItNothing() {
        let table = Table(atOnce)
        _ = table.told
        table.look()
        table.look()
        #expect(table.told.isEmpty)
    }

    enum Missing: CaseIterable { case keyboard, app, choice }
    private func miss(_ missing: Missing, _ isMissing: Bool) -> (inout WorkRun.Around) -> Void {
        { switch missing { case .keyboard: $0.hasKeyboard = !isMissing; case .app: $0.isActive = !isMissing; case .choice: $0.isEmpty = isMissing } }
    }

    @Test(arguments: Missing.allCases) func whatIsMissingAtFirstIsWaitedFor(_ missing: Missing) {
        let table = Table(atOnce) { around, _ in miss(missing, true)(&around) }
        #expect(table.told.isEmpty && !table.run.isReady && !table.run.running)
        table.change(miss(missing, false))
        #expect(table.told == ["goes by the settings", "begins"] && table.run.isReady && table.run.running)
    }

    @Test(arguments: [Missing.keyboard, .app]) func whatGoesAwayHoldsIt(_ missing: Missing) {
        let table = Table(atOnce)
        _ = table.told
        table.change(miss(missing, true))
        #expect(table.told == ["holds"] && !table.run.running)
    }

    /// The question that stood open is of what is no longer chosen: it goes, and nothing new comes.
    @Test func whenNothingIsChosenAnyMoreTheOpenQuestionGoes() {
        let table = Table(atOnce)
        _ = table.told
        table.change(miss(.choice, true))
        #expect(table.told == ["begins", "holds"] && !table.run.running)
    }

    /// The button tells where it stands.
    @Test func whatTheButtonSays() {
        let table = Table(waiting)
        #expect(table.button == .begin && table.button.rawValue == "Begin")
        table.toggle()
        #expect(table.button == .pause && table.button.rawValue == "Pause")
        table.toggle()
        #expect(table.button == .goOn && table.button.rawValue == "Continue")
    }

    // MARK: The pedal while it runs

    @Test func inFreeTempoItSaysThatTheRoundIsOver() {
        let table = Table(atOnce) { _, stand in stand.asksDone = true }
        _ = table.told
        #expect(table.pedal() && table.told == ["is done"] && table.run.running)
    }

    @Test func beforeTheFirstKeyOfTheRoundItPauses() {
        let table = Table(atOnce) { _, stand in (stand.asksDone, stand.awaitsKey) = (true, true) }
        _ = table.told
        #expect(table.pedal() && table.told == ["holds"] && !table.run.running)
    }

    @Test func byEarItAsksToHearItAgain() {
        let table = Table(atOnce) { _, stand in stand.asksAgain = true }
        _ = table.told
        #expect(table.pedal() && table.told == ["plays it again"] && table.run.running)
    }

    /// In a pause none of the two is meant.
    @Test func inAPauseItGoesOn() {
        let table = Table(atOnce) { _, stand in (stand.asksDone, stand.asksAgain) = (true, true) }
        table.toggle()
        _ = table.told
        #expect(table.pedal() && table.told == ["goes by the settings", "begins"])
    }

    @Test func theRightPedalIsTheMusicsWhileItIsPlayed() {
        let table = Table(waiting) { _, stand in stand.usesRightPedal = true }
        #expect(table.pedal(64) && table.run.running)
        #expect(table.pedal(64) && table.run.running)
        #expect(table.pedal(67) && !table.run.running)
    }

    @Test func theRightPedalPausesWhereTheMusicHasNoUseForIt() {
        let table = Table(atOnce)
        #expect(table.pedal(64) && !table.run.running)
    }

    @Test(arguments: [Act.left, .right]) func theOtherActsAreForThePageBelow(_ act: Act) {
        let table = Table(atOnce)
        #expect(!table.pedal(66, act) && table.run.running)
    }

    // MARK: The end, and between two parts

    @Test func atItsEndItWaits() {
        let table = Table(atOnce)
        table.stand.isAtEnd = true
        table.look()
        #expect(!table.run.running && !table.run.isOn && table.sign == nil && !table.run.canStart(table.around))
        _ = table.told
        #expect(table.pedal() && table.told.isEmpty && !table.run.running)
    }

    @Test func aPieceByItselfBeginsAgain() {
        let table = Table(atOnce) { around, _ in around.repeats = true }
        table.stand.isAtEnd = true
        table.look()
        #expect(table.button == .again && table.button.rawValue == "Again" && table.sign == .start(sparesRight: false, hearsAgain: false))
        _ = table.told
        table.toggle()
        #expect(table.told == ["goes by the settings", "begins"] && table.run.running)
    }

    /// "Between movements, there should be a pause."
    @Test func betweenTwoMovementsItWaitsForThePedal() {
        let table = Table(atOnce)
        table.stand.isBetween = true
        table.look()
        #expect(!table.run.running && table.button == .goOn && table.sign != nil)
        #expect(table.pedal() && table.run.running)
        table.look()
        #expect(table.run.running, "it pauses a second time at the same place")
    }

    // MARK: The keyboard

    @Test func withoutOneOnlyWhatIsTappedIsAskedFor() {
        let table = Table(atOnce) { _, stand in stand.answersByTap = true }
        #expect(!table.stand.isTapped)
        table.change { $0.hasKeyboard = false }
        #expect(table.stand.isTapped && table.run.running)
        table.change { $0.hasKeyboard = true }
        #expect(!table.stand.isTapped && table.run.running)
    }

    @Test func automaticPracticeWaitsForItAlsoWhereATapWouldDo() {
        let day = Rounds([.theory])
        day.practice.start()
        let table = Table(atOnce, day.practice) { _, stand in stand.answersByTap = true }
        table.change { $0.hasKeyboard = false }
        #expect(!table.run.running && !table.stand.isTapped)
    }

    @Test func aKeyArrivesWithItsTimeAndForce() {
        let table = Table(atOnce)
        _ = table.told
        table.run.key(60, true, at: 12.5, velocity: 71, table.around)
        table.run.key(60, false, at: 13, velocity: 0, table.around)
        #expect(table.told == ["60 down at 12.5 with 71", "60 up at 13.0 with 0"])
        #expect(table.statistics.notes.velocities([60]) == [71])
    }

    // MARK: The player's own verdict

    @Test func inAPauseTheVerdictStaysOpen() {
        let table = Table(atOnce)
        table.ask()
        _ = table.told
        #expect(table.sign == .verdict)
        table.toggle()
        #expect(table.told.isEmpty && !table.run.running && table.stand.verdict.isOpen && table.sign == .start(sparesRight: false, hearsAgain: false))
        table.toggle()
        #expect(table.told.isEmpty && table.run.running && table.stand.verdict.isOpen && table.sign == .verdict)
    }

    @Test func theSignForTheVerdictGoesWithTheKeyboard() {
        let table = Table(atOnce)
        table.ask()
        table.around.hasKeyboard = false
        #expect(table.sign == nil)
    }

    @Test func aKeyThatMarksAMistakeIsNoNoteOfTheMusic() {
        let table = Table(atOnce)
        table.ask()
        #expect(table.pedal(66, .left) && table.stand.verdict.stage == .marking)
        _ = table.told
        table.run.key(60, true, at: 1, velocity: 71, table.around)
        #expect(table.told.isEmpty && table.statistics.notes.velocities([60]) == [-1])
    }

    /// The setting for the own verdict was switched off in a pause: the next question waits until it goes on.
    @Test func aQuestionThatComesInAPauseWaits() {
        let table = Table(waiting)
        _ = table.pedal()
        table.ask()
        table.toggle()
        _ = table.told
        table.stand.dropsVerdict = true
        table.change { $0.settings.gap = 5 }
        #expect(table.told == ["goes by the settings", "holds"])
    }

    @Test func whileItRunsTheNextQuestionComesAtOnce() {
        let table = Table(atOnce)
        table.ask()
        _ = table.told
        table.stand.dropsVerdict = true
        table.change { $0.settings.gap = 5 }
        #expect(table.told == ["goes by the settings"])
    }

    // MARK: Settings, choices, messages

    @Test func aSettingHoldsAtOnceAndWhileItsMenuIsOpenOnlyAtItsEnd() {
        let table = Table(atOnce)
        _ = table.told
        table.change { $0.settings.gap = 5 }
        #expect(table.told == ["goes by the settings"])
        table.run.isSet = true
        table.look()
        #expect(table.told == ["holds"])
        table.change { $0.settings.gap = 6 }
        #expect(table.told.isEmpty && Notices.shared.settings.gap == 6)
        table.run.isSet = false
        table.look()
        #expect(table.told.contains("goes by the settings") && table.run.running)
    }

    /// Another exercise is chosen in a break.
    @Test func whatIsChosenBeginsUnlessThePedalIsWaitedFor() {
        let running = Table(atOnce)
        _ = running.told
        running.run.goOn(running.around)
        #expect(running.told == ["begins"] && running.run.running)
        let paused = Table(atOnce)
        paused.toggle()
        paused.run.goOn(paused.around)
        paused.look()
        #expect(paused.run.running)
        let waits = Table(waiting)
        waits.run.goOn(waits.around)
        waits.look()
        #expect(!waits.run.running)
    }

    /// In Automatic practice a break comes only between two areas; elsewhere after the minutes that are set.
    @Test func whenABreakIsSuggested() {
        var settings = atOnce
        settings.otherBreak = 25
        let table = Table(settings)
        table.run.tell(table.around)
        #expect(Notices.shared.breakAfter == 25 && Notices.shared.isAtWork)
        let day = Rounds([.theory])
        day.practice.start()
        let inPractice = Table(settings, day.practice)
        inPractice.run.tell(inPractice.around)
        #expect(Notices.shared.breakAfter == 0)
    }

    @Test func aMessageGoesWhenThePlayersVerdictIsAskedFor() {
        let table = Table(atOnce)
        Notices.shared.add(.init(id: "test", text: "Something is due"))
        Notices.shared.gap()
        #expect(Notices.shared.open != nil)
        table.ask()
        #expect(Notices.shared.open == nil)
    }

    // MARK: Which time counts

    @Test func onlyWhileItRuns() {
        let table = Table(waiting)
        #expect(!table.counts)
        table.toggle()
        #expect(table.counts)
        table.toggle()
        #expect(!table.counts)
        table.run.key(60, true, at: 1, velocity: 71, table.around)
        #expect(!table.counts, "a key in the pause counts")
    }

    @Test func notWhileThePlayerJudges() {
        let table = Table(atOnce)
        table.ask()
        #expect(!table.counts)
        table.run.second(table.around)
        #expect(!table.counts)
        table.run.key(60, true, at: 1, velocity: 71, table.around)
        #expect(!table.counts)
        table.stand.verdict.drop()
        table.look()
        #expect(table.counts)
    }

    /// The app counts off or plays, and no key is waited for.
    @Test(arguments: [true, false]) func withoutAKeyOnlyWhereNoneIsMissing(_ isAttended: Bool) {
        let table = Table(waiting)
        table.stand.isAttended = isAttended
        table.run.second(table.around)
        #expect(table.counts == isAttended)
    }

    @Test func inAutomaticPracticeItCountsForTheBlock() throws {
        let day = Rounds([.theory])
        day.practice.start()
        day.begin()
        let table = Table(atOnce, day.practice), before = try #require(day.practice.block).seconds
        Clock.now += 7
        table.run.key(60, true, at: 1, velocity: 71, table.around)
        #expect(day.practice.block?.seconds == before + 7)
        Clock.now += 5
        table.toggle()
        Clock.now += 100
        table.toggle()
        #expect(day.practice.block?.seconds == before + 12)
        #expect(!table.counts, "it counts for a training besides")
    }

    // MARK: Nothing to play, and leaving

    @Test func whatHasNothingToPlayIsPassedInAutomaticPractice() throws {
        let day = Rounds([.theory, .chords])
        day.practice.start()
        day.begin()
        let first = try #require(day.practice.block).subject, table = Table(atOnce, day.practice) { _, stand in stand.isAtEnd = true }
        #expect(day.practice.block?.subject != first)
        table.run.close(table.around)
    }

    @Test func whatHasSomethingToPlayIsNot() throws {
        let day = Rounds([.theory, .chords])
        day.practice.start()
        day.begin()
        let first = try #require(day.practice.block), table = Table(atOnce, day.practice)
        #expect(day.practice.block?.id == first.id && table.run.running)
    }

    @Test func whoLeavesThePageLeavesNothingOpen() {
        let table = Table(atOnce)
        table.ask()
        _ = table.told
        table.run.close(table.around)
        #expect(table.told == ["stops"] && !table.stand.verdict.isOpen && !table.counts && !Notices.shared.isAtWork)
    }
}

/// "Too easy" and "Too hard" in the panel for the player's verdict.
extension WorkRunToldTests {
    @Test(arguments: [(Level.easy, "Too easy"), (.hard, "Too hard")]) func whatWasTooEasyOrTooHardIsLeftFromThePanel(_ level: Level, _ told: String) {
        let table = Table(atOnce)
        table.ask()
        _ = table.told
        table.run.leave(level, table.around)
        #expect(table.told == [told])
    }
}

/// A training that only writes down what it is told.
@MainActor final class Stand: Engine {
    let course: Course, verdict = OwnVerdict()
    var isAttended = true, isAtEnd = false, usesRightPedal = false, isTapped = false, asksDone = false, awaitsKey = false, asksAgain = false, isBetween = false
    var answersByTap = false, dropsVerdict = false
    var told: [String] = []
    init(_ course: Course) { self.course = course }

    func hasTapped(_ settings: Settings) -> Bool { answersByTap }
    func guide(_ settings: Settings) -> Guide? { nil }
    func done() { told.append("is done") }
    func replay() { told.append("plays it again") }
    func skip(_ level: Level?) { told.append(level?.rawValue ?? "Skip") }
    func hold() { told.append("holds") }
    func stop() { told.append("stops") }
    func adopt(_ settings: Settings) {
        told.append("goes by the settings")
        if dropsVerdict { verdict.drop() }
    }
    func key(_ note: Int, _ down: Bool, at time: Double, velocity: Int) { told.append("\(note) \(down ? "down" : "up") at \(time) with \(velocity)") }
}

/// The page around it. `told`: since it was asked for the last time.
@MainActor final class Table {
    let stand: Stand, run: WorkRun, statistics = Statistics(scratch.appending(path: UUID().uuidString))
    var around: WorkRun.Around

    init(_ settings: Settings, _ practice: Practice? = nil, _ first: (inout WorkRun.Around, Stand) -> Void = { _, _ in }) {
        // Nothing is left of the test before.
        repeat {
            Notices.shared.dismiss()
            Notices.shared.gap(breakAfter: 0)
            Notices.shared.gap(breakAfter: 0)
        } while Notices.shared.open != nil
        (Notices.shared.settings, Notices.shared.breakAfter, Notices.shared.isAtWork) = (settings, 0, false)
        let stand = Stand(Course(.technique, settings, scratch.appending(path: UUID().uuidString)))
        self.stand = stand
        run = WorkRun(waiting: settings.waitForPedal)
        around = .init(engine: stand, settings: settings, home: .technique, statistics: statistics, practice: practice) { stand.told.append($0 ? "stands ready" : "begins") }
        first(&around, stand)
        look()
    }

    var told: [String] {
        defer { stand.told = [] }
        return stand.told
    }
    var sign: WorkRun.Sign? { run.sign(around) }
    var button: WorkRun.Button { run.button(around) }
    /// The time that goes by now is practice of this training.
    var counts: Bool { statistics.waited(.technique, now: .now.addingTimeInterval(20)) > 19 }

    /// The page is made anew until nothing changes any more.
    func look() { while run.look(around) {} }
    func change(_ what: (inout WorkRun.Around) -> Void) { what(&around); look() }
    func toggle() { run.toggle(around); look() }
    func pedal(_ number: Int = 67, _ act: Act = .confirm) -> Bool {
        defer { look() }
        return run.act(act, pressed: number, around)
    }
    /// The player is asked for the own verdict.
    func ask() {
        stand.verdict.ask(.technique, around.settings, .init(places: { _ in [] }, judge: { .init(isCorrect: true, mistakes: []) }, goOn: {}))
        look()
    }
}
