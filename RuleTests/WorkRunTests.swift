import Foundation
import Testing

/// What starts, pauses, holds and ends the work of a training: "One press starts, the next one pauses. In free tempo it says that you are done with the round; by ear it plays you the same once more." (Settings, Pedals.)
/// Every training with its own engine, as its page has it; time goes by on the clock of the tests. A take of Performing is no work that is paused.
@MainActor struct WorkRunTests {
    nonisolated static let asked: [Subject] = [.notes, .byEar, .shift, .chords, .theory, .mistakes, .rapid], played = Subject.there.filter { !asked.contains($0) && $0 != .performing }
    /// Those that have a practice round: it is in free tempo, and the pedal says when it is done with.
    nonisolated static let free: [Subject] = [.technique, .rhythm, .harmony, .passages]
    /// Progressions have one only where they have a beat.
    private static let beat = #"{"harmony":{"isFree":false}}"#

    init() { begin() }

    // MARK: The pedal

    @Test(arguments: asked + played) func nothingBeginsBeforeThePedal(_ subject: Subject) async throws {
        let desk = try Bench(subject)
        await desk.go(5)
        #expect(!desk.run.running && desk.run.button(desk.around) == .begin && desk.sounds == 0)
        #expect(desk.sign == .start(sparesRight: Self.played.contains(subject), hearsAgain: subject == .byEar))
    }

    @Test(arguments: asked + played) func thePedalStarts(_ subject: Subject) async throws {
        let desk = try Bench(subject)
        desk.pedal()
        #expect(desk.run.running && desk.run.button(desk.around) == .pause && desk.sign == nil)
    }

    @Test(arguments: (asked + played).filter { $0 != .byEar }) func thePedalPausesAndGoesOn(_ subject: Subject) async throws {
        let desk = try Bench(subject)
        desk.pedal()
        await desk.go(1)
        desk.pedal()
        #expect(!desk.run.running && desk.run.button(desk.around) == .goOn && desk.sign != nil)
        let sounds = desk.sounds
        await desk.go(10)
        #expect(desk.sounds == sounds, "it goes on in the pause")
        desk.pedal()
        #expect(desk.run.running && desk.run.button(desk.around) == .pause)
    }

    /// 36.3: the pedal before the first key had counted the round as played, though not one note was.
    @Test(arguments: free) func beforeTheFirstKeyOfAFreeRoundThePedalPauses(_ subject: Subject) async throws {
        let desk = try Bench(subject, Self.beat), reader = try #require(desk.reader)
        desk.pedal()
        await desk.go(1)
        try #require(desk.passage().isFree)
        let round = reader.playing
        desk.pedal()
        #expect(!desk.run.running && desk.run.button(desk.around) == .goOn)
        #expect(!reader.passages[round].isDone && reader.playing == round)
        desk.pedal()
        await desk.go(1)
        #expect(desk.run.running && reader.playing == round && !reader.passages[round].isDone, "it goes on with another round")
    }

    @Test(arguments: free) func afterItsFirstKeyThePedalEndsAFreeRound(_ subject: Subject) async throws {
        let desk = try Bench(subject, Self.beat), reader = try #require(desk.reader)
        desk.pedal()
        await desk.go(1)
        let round = reader.playing, own = try desk.passage(), key = try #require(own.piece.notes.first { $0.key > 0 }).key + own.shift
        desk.press(key)
        desk.pedal()
        #expect(desk.run.running, "it pauses")
        #expect(reader.passages[round].isDone)
    }

    /// The right pedal belongs to the music where something is played: it starts, and says nothing after that.
    @Test(arguments: played) func theRightPedalOnlyStarts(_ subject: Subject) async throws {
        let desk = try Bench(subject, #"{"options":{},"pedal":64,"rightButton":66}"#)
        #expect(desk.settings[act: .start] == [64])
        desk.pedal()
        #expect(desk.run.running)
        await desk.go(1)
        desk.pedal()
        #expect(desk.run.running)
    }

    @Test(arguments: asked) func theRightPedalPausesWhereQuestionsAreAsked(_ subject: Subject) async throws {
        let desk = try Bench(subject, #"{"options":{},"pedal":64,"rightButton":66,"byEar":{"isFree":false}}"#)
        // Until one was right, of the easiest phrases only the notes count, in free tempo.
        desk.engine.course.phraseWasRight()
        desk.pedal()
        await desk.go(1)
        desk.pedal()
        #expect(!desk.run.running)
    }

    /// By ear the same comes once more, and the button pauses.
    @Test func byEarThePedalPlaysItAgain() async throws {
        let desk = try Bench(.byEar)
        desk.pedal()
        await desk.go(60) { desk.engine.asksAgain }
        try #require(desk.engine.asksAgain)
        await desk.go(20) { desk.player.performed.last.map { ($0.at ?? 0) + ($0.notes.map(\.off).max() ?? 0) < Clock.now } ?? false }
        let sounds = desk.sounds
        desk.pedal()
        await desk.go(5)
        #expect(desk.run.running && desk.sounds > sounds)
        desk.button()
        #expect(!desk.run.running && desk.run.button(desk.around) == .goOn)
    }

    /// Without "Free tempo" the easiest phrases are in free tempo all the same until one was right, and of progressions only some are heard first: what a pause says of the pedal is what it does then.
    @Test(arguments: [(Subject.byEar, easiest, false, true), (.byEar, easiest, true, false), (.harmony, #"{"listens":true}"#, false, true), (.harmony, "{}", false, false)])
    func aPauseSaysWhetherThePedalPlaysItAgain(_ subject: Subject, _ saved: String, _ wasRight: Bool, _ playsAgain: Bool) async throws {
        let desk = try Bench(subject, saved)
        if wasRight { desk.engine.course.phraseWasRight() }
        desk.pedal()
        await desk.go(1)
        desk.button()
        #expect(desk.sign == .start(sparesRight: subject == .harmony, hearsAgain: playsAgain))
        desk.button()
        await desk.go(1)
        desk.pedal()
        #expect(desk.run.running == playsAgain)
    }
    nonisolated static let easiest = #"{"options":{},"autoByEar":false,"heard":{},"byEar":{"isFree":false,"kinds":["melody"],"chosen":["melody:1"]}}"#

    /// A whole tune is heard again after a mistake, not when the pedal asks for it: there the pedal pauses, and the pause says so.
    @Test(.enabled(if: LeadBook.isThere, "this copy of the app has no tunes")) func inAWholeTuneByEarThePedalPauses() async throws {
        let tune = try #require(WholeTunes.all.first).id, desk = try Bench(.byEar, #"{"options":{},"autoByEar":false,"heard":{},"byEar":{"kinds":["whole"],"chosen":["whole:\#(tune)"]}}"#)
        desk.pedal()
        await desk.go(1)
        desk.button()
        #expect(desk.sign == .start(sparesRight: false, hearsAgain: false))
        desk.button()
        await desk.go(1)
        desk.pedal()
        #expect(!desk.run.running)
    }

    @Test(arguments: [[Act].left, .right], asked + played) func theOtherTwoPedalsDoNothingWithoutAVerdict(_ acts: [Act], _ subject: Subject) throws {
        let desk = try Bench(subject)
        #expect(!desk.run.act(acts, pressed: 66, desk.around))
        desk.pedal()
        #expect(!desk.run.act(acts, pressed: 66, desk.around) && desk.run.running)
    }

    /// Once the two passages sound, the outer pedals are the two answers there, and the work goes on.
    @Test(arguments: [(.left, 0), (.right, 1)] as [([Act], Int)]) func inFindingMistakesTheOuterPedalsAreTheAnswers(_ acts: [Act], _ version: Int) async throws {
        let desk = try Bench(.mistakes, #"{"autoFinding":false,"finding":{"chosen":["which"],"kinds":["missed"]}}"#), finder = try #require(desk.engine as? MistakeFinder)
        desk.pedal()
        await desk.go(30) { finder.question != nil }
        #expect(desk.run.act(acts, pressed: nil, desk.around))
        #expect(finder.version == version && desk.run.running)
    }

    @Test(arguments: asked + played) func withoutWaitingItBeginsByItself(_ subject: Subject) throws {
        #expect(try Bench(subject, #"{"waitForPedal":false}"#).run.running)
    }

    // MARK: What stands above it

    enum Above: CaseIterable { case page, explanations, settings }
    private func open(_ above: Above, _ isOpen: Bool, _ desk: Bench) {
        switch above {
        case .page: desk.around.isCovered = isOpen
        case .explanations: desk.run.isGuided = isOpen
        case .settings: desk.run.isSet = isOpen
        }
        desk.look()
    }

    @Test(arguments: Above.allCases, [Subject.notes, .chords, .theory, .technique, .keys, .solo]) func aPageAboveHoldsItAndItGoesOnByItself(_ above: Above, _ subject: Subject) async throws {
        let desk = try Bench(subject)
        desk.pedal()
        await desk.go(1)
        open(above, true, desk)
        #expect(!desk.run.running && desk.run.isOn)
        let sounds = desk.sounds
        await desk.go(10)
        #expect(desk.sounds == sounds)
        open(above, false, desk)
        #expect(desk.run.running)
    }

    @Test(arguments: Above.allCases) func underAnotherPageThePedalDoesNotStart(_ above: Above) throws {
        let desk = try Bench(.technique)
        open(above, true, desk)
        desk.pedal()
        open(above, false, desk)
        #expect(!desk.run.running)
    }

    /// In the menu a setting may be turned on and off again: only what it is at the end has its effect.
    @Test func settingsHaveTheirEffectWhenTheMenuCloses() async throws {
        let desk = try Bench(.technique, #"{"autoTechnique":false,"technique":{"materials":["major"],"tempo":60}}"#), reader = try #require(desk.reader)
        desk.pedal()
        await desk.go(1)
        let before = try desk.passage().id
        desk.run.isSet = true
        desk.look()
        desk.around.settings.technique.materials = ["harmonic"]
        desk.look()
        #expect(reader.passages[reader.playing].id == before)
        desk.run.isSet = false
        desk.look()
        await desk.go(1)
        #expect(reader.passages[reader.playing].id != before)
        #expect(reader.report?.hasPrefix("“") == true && reader.report?.hasSuffix("” is gone: the new settings ask for another exercise") == true, "\(reader.report ?? "-")")
    }
    /// The same scale in another length: it comes again, and the page says why.
    @Test func whatIsMadeAnewIsSaid() async throws {
        let desk = try Bench(.technique, #"{"autoTechnique":false,"technique":{"materials":["major"],"tempo":60,"keys":[0]}}"#), reader = try #require(desk.reader)
        desk.pedal()
        await desk.go(1)
        #expect(reader.report == nil)
        desk.around.settings.technique.drill.octaves = desk.settings.technique.drill.octaves == 1 ? 2 : 1
        desk.look()
        #expect(reader.report?.hasPrefix("“") == true && reader.report?.hasSuffix("” comes anew, by the new settings") == true, "\(reader.report ?? "-")")
    }

    @Test func aPopUpHoldsItUntilItIsTakenAway() async throws {
        let desk = try Bench(.chords, #"{"noticeHolds":true}"#)
        desk.pedal()
        Notices.shared.add(.init(id: "test", text: "Something is due"))
        Notices.shared.gap()
        try #require(Notices.shared.holds)
        desk.look()
        #expect(!desk.run.running && desk.run.isOn)
        Notices.shared.dismiss()
        desk.look()
        #expect(desk.run.running)
    }

    // MARK: The keyboard and the app go away

    enum Gone: CaseIterable { case keyboard, app }
    private func leave(_ gone: Gone, _ isGone: Bool, _ desk: Bench) {
        if gone == .keyboard { desk.around.hasKeyboard = !isGone } else { desk.around.isActive = !isGone }
        desk.look()
    }

    @Test(arguments: Gone.allCases, [Subject.notes, .byEar, .chords, .technique, .keys, .solo]) func whatComesBackWaitsForThePedal(_ gone: Gone, _ subject: Subject) async throws {
        let desk = try Bench(subject)
        desk.pedal()
        await desk.go(1)
        leave(gone, true, desk)
        #expect(!desk.run.running && !desk.run.canStart(desk.around) && desk.sign == nil)
        leave(gone, false, desk)
        await desk.go(5)
        #expect(!desk.run.running && desk.run.button(desk.around) == .goOn && desk.sign != nil)
        desk.pedal()
        #expect(desk.run.running)
    }

    @Test(arguments: Gone.allCases) func withoutWaitingItGoesOnWhenItIsBack(_ gone: Gone) async throws {
        let desk = try Bench(.chords, #"{"waitForPedal":false}"#)
        leave(gone, true, desk)
        #expect(!desk.run.running)
        leave(gone, false, desk)
        #expect(desk.run.running)
    }

    @Test(arguments: asked + played) func withoutAKeyboardOnlyWhatIsTappedBegins(_ subject: Subject) throws {
        let desk = try Bench(subject)
        leave(.keyboard, true, desk)
        desk.button()
        #expect(desk.run.running == (subject == .theory) && desk.run.lacksKeys(desk.around) == (subject != .theory))
    }

    // MARK: Nothing to play, the end, the verdict, the time

    @Test func whereNothingIsChosenItDoesNotBegin() throws {
        let desk = try Bench(.chords)
        desk.around.isEmpty = true
        desk.look()
        desk.pedal()
        #expect(!desk.run.running && desk.sign == nil && !desk.run.canStart(desk.around))
        desk.around.isEmpty = false
        desk.look()
        desk.pedal()
        #expect(desk.run.running)
    }

    /// While the player says how it went, pedals and keys belong to that, and no time counts.
    @Test func thePedalsBelongToTheOwnVerdict() async throws {
        let desk = try Bench(.technique), verdict = desk.engine.verdict
        desk.pedal()
        await desk.go(1)
        verdict.ask(.technique, desk.settings, .init(places: { _ in [] }, judge: { .init(isCorrect: true, mistakes: []) }, goOn: {}))
        desk.look()
        #expect(desk.sign == .verdict && desk.run.running)
        #expect(desk.run.act(.right, pressed: 64, desk.around))
        #expect(verdict.stage != .asked && desk.run.running)
    }

    @Test func aPauseDoesNotCountAsPractice() throws {
        let desk = try Bench(.chords), day = Date.now
        desk.pedal()
        desk.pedal()
        let time = desk.statistics.today(.chords, now: day)
        #expect(desk.statistics.today(.chords, now: day.addingTimeInterval(20)) == time)
    }
}

/// A training as its page has it: its engine, what stands around it, and what runs it.
@MainActor final class Bench {
    let engine: any Engine, run: WorkRun, player: Player, statistics: Statistics
    var around: WorkRun.Around
    private var hand: Hand?
    var reader: SightReader? { engine as? SightReader }
    var settings: Settings { around.settings }
    var sign: WorkRun.Sign? { run.sign(around) }
    /// The one that is played. Where none could be written that is a failure; an index would end the whole run.
    func passage() throws -> Passage { try #require(reader.flatMap { $0.passages.indices.contains($0.playing) ? $0.passages[$0.playing] : nil }) }
    /// Everything that was to be heard: music, questions and ticks.
    var sounds: Int { player.performed.count + player.played.count + player.clicks.count }

    init(_ subject: Subject, _ saved: String = "{}") throws {
        if subject == .passages {
            var work = Work(id: Pieces.newID(), sheet: sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:4 A4:4 B4:4 G4:4 | C5:1")]), source: .hand)
            work.excerpts = [Excerpt(id: work.id + "/1", bars: 0..<3)]
            Pieces.shared.save(work)
        }
        let settings = try Settings(saved: Data(saved.utf8)), (reader, player, statistics, hand) = session(subject, settings), course = reader.course
        (self.player, self.statistics) = (player, statistics)
        let start: (Bool, Settings) -> Void
        switch subject {
        case .notes, .byEar, .shift, .chords, .theory, .mistakes, .rapid:
            let own: any Asking = switch subject { case .mistakes: MistakeFinder(player, statistics, course); case .rapid: RapidTrainer(player, statistics, course); case .chords: ChordTrainer(player, statistics, course); case .theory, .shift: Asker(player, statistics, course); default: EarTrainer(player, statistics, course) }
            own.enter()
            (engine, start) = (own, { if !$0 { own.start($1) } })
        case .solo:
            let own = Soloist(player, statistics, course)
            own.enter()
            (engine, start) = (own, { own.start($1, waiting: $0) })
        case .others:
            let own = Duettist(player, statistics, course)
            own.enter()
            (engine, start) = (own, { own.start($1, waiting: $0) })
        case .fingers:
            Fingering.Shelf.shared = .init(isKept: false)
            let own = Fingerer(player, statistics, course)
            own.enter()
            (engine, start) = (own, { own.start($1, waiting: $0) })
        default:
            (engine, start) = (reader, { reader.phase == .stopped ? reader.start($1, waiting: $0) : reader.resume() })
            hand.due = .infinity
            self.hand = hand
        }
        run = WorkRun(waiting: settings.waitForPedal)
        // As the page does it: with the settings of that moment.
        let box = Box()
        around = .init(engine: engine, settings: settings, home: subject, statistics: statistics) { start($0, box.desk?.settings ?? settings) }
        box.desk = self
        run.tell(around)
        look()
    }
    private final class Box { weak var desk: Bench? }

    /// The page is made anew until nothing changes any more.
    func look() { while run.look(around) {} }

    /// The one that starts, as the settings have it.
    func pedal() {
        let number = settings[act: .start][0]
        _ = run.act(settings.acts[number]!, pressed: number, around)
        look()
    }
    func button() { run.toggle(around); look() }
    func press(_ key: Int) {
        run.key(key, true, at: Clock.now, velocity: 64, around)
        look()
    }

    /// Lets time go by, up to `seconds` or until something is so. Nobody plays.
    func go(_ seconds: Double, until isDone: () -> Bool = { false }) async {
        guard let hand else {
            let end = Clock.now + seconds
            while Clock.now < end, !isDone() { await RuleTests.go(0.05); look() }
            return
        }
        hand.go(Clock.now + seconds) { look(); return isDone() }
    }
}
