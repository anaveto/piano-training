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

    struct Free: Sendable, CustomTestStringConvertible {
        let subject: Subject, saved: String
        /// Any key counts for its rhythm: none is wrong.
        var isTapped = false
        var testDescription: String { "\(subject.rawValue) \(saved)" }
    }
    /// Music in free tempo from its first exercise on, and the rounds in free tempo before the same in time.
    nonisolated static let freely: [Free] = [
        .init(subject: .keys, saved: #"{"autoKeys":false,"readsFree":true}"#), .init(subject: .technique, saved: "{}"), .init(subject: .technique, saved: #"{"autoTechnique":false,"technique":{"isFree":true,"materials":["major"],"keys":[7]}}"#),
        .init(subject: .rhythm, saved: "{}", isTapped: true), .init(subject: .harmony, saved: #"{"harmony":{"isFree":false}}"#), .init(subject: .passages, saved: "{}"), .init(subject: .leads, saved: "{}"), .init(subject: .transposing, saved: "{}"),
        .init(subject: .spare, saved: #"{"spare":{"isFree":true,"listens":false}}"#)]
    /// It was begun, and a round in free tempo stands there: where the first one is in time, after the mistakes that bring it.
    private func opened(_ own: Free) async throws -> Bench {
        let desk = try Bench(own.subject, own.saved), reader = try #require(desk.reader)
        desk.pedal()
        await desk.fails { reader.asksDone }
        try #require(reader.asksDone)
        return desk
    }

    /// "i got a sight reading free tempo session, pressed the middle pedal to unpause out of habit, and it skipped the entire session": at first, after one note and before the last one it pauses and goes on. Wrong keys between do not count against it.
    /// Once all was played it ends the round.
    @Test(arguments: freely) func thePedalEndsAFreeRoundOnlyOnceAllWasPlayed(_ own: Free) async throws {
        let desk = try await opened(own), reader = try #require(desk.reader), round = reader.playing, count = try desk.moments, last = try #require(desk.needed.last)
        try #require(last > 0)
        for played in [0, 1, last] {
            await desk.plays(played, slips: !own.isTapped)
            #expect(reader.asksDone && reader.awaitsNotes, "after \(played) of \(count)")
            desk.pedal()
            #expect(!desk.run.running && desk.run.button(desk.around) == .goOn && reader.playing == round && !reader.passages[round].isDone, "after \(played) of \(count) it does not pause")
            desk.pedal()
            await desk.go(0.5)
            #expect(desk.run.running && reader.playing == round && !reader.passages[round].isDone, "after \(played) of \(count) it does not go on")
        }
        await desk.plays(count, slips: !own.isTapped)
        #expect(reader.asksDone && !reader.awaitsNotes && reader.playing == round)
        desk.pedal()
        #expect(desk.run.running && reader.passages[round].isDone)
    }

    /// "you haven't actually played all of the notes": one that was left out keeps it open, until it is played with all that come after it.
    @Test(arguments: freely.filter { !$0.isTapped }) func aNoteThatWasLeftOutKeepsItOpen(_ own: Free) async throws {
        let desk = try await opened(own), reader = try #require(desk.reader), round = reader.playing, count = try desk.moments, needed = try desk.needed
        await desk.plays(count, without: needed[needed.count / 2])
        #expect(reader.awaitsNotes)
        desk.pedal()
        #expect(!desk.run.running && !reader.passages[round].isDone)
        desk.pedal()
        desk.fromTheStart()
        await desk.plays(count)
        #expect(!reader.awaitsNotes && reader.playing == round)
    }

    /// "the point of waiting for the middle pedal with free tempo sections is so that you can play it through more than once": it stays until the pedal, however often it is played.
    @Test(arguments: freely) func itCanBePlayedMoreThanOnce(_ own: Free) async throws {
        let desk = try await opened(own), reader = try #require(desk.reader), round = reader.playing, count = try desk.moments
        for _ in 1...3 {
            desk.fromTheStart()
            await desk.plays(count)
            await desk.go(5)
            #expect(reader.playing == round && !reader.passages[round].isDone && reader.asksDone && !reader.awaitsNotes)
        }
        desk.pedal()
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

    /// How many moments the round that stands there has, one after the other.
    var moments: Int { get throws { starts(of: try passage()) { _ in true }.count } }
    /// Those of them that have a note that may not be left out, by their numbers.
    var needed: [Int] { get throws {
        let own = try passage(), all = starts(of: own) { _ in true }.sorted(), counted = starts(of: own) { own.spare?.counts($0) ?? true }
        return all.indices.filter { counted.contains(all[$0]) }
    } }
    private func starts(of own: Passage, _ isMeant: (Int) -> Bool) -> Set<Int> {
        let notes = own.piece.notes
        return Set(notes.indices.filter { own.isPlayed($0) && notes[$0].key > 0 && notes[$0].end > notes[$0].start && isMeant($0) }.map { notes[$0].start })
    }
    /// Plays what comes in time with every third moment left out, until something is so; in free tempo nothing.
    func fails(until isSo: () -> Bool) async {
        hand?.change = { [unowned self] number, tick, _, hit in
            let own = reader!.passages[number].piece.notes
            return Set(own.map(\.start)).sorted().firstIndex(of: tick).map { $0 % 3 == 1 } == true ? [] : [hit]
        }
        await go(900, until: isSo)
    }
    /// Goes on with the round in free tempo until so many of its moments were played, and does not say that it is done. `slips`: a wrong key before each; `without`: this one is left out.
    func plays(_ count: Int, slips: Bool = false, without: Int? = nil) async {
        guard let hand, let reader, count > 0 else { return }
        let round = reader.playing, own = reader.passages[round], notes = own.piece.notes
        (hand.due, hand.ends, hand.slips) = (Clock.now, false, true)
        hand.change = { _, tick, key, hit in
            if hand.free.next - 1 == without { return [] }
            // What may be left out is left out: a bass note counts in any octave, and one of those could stand for it.
            if let spare = own.spare, !notes.indices.contains(where: { notes[$0].start == tick && notes[$0].key + own.shift + own.lift == key && spare.counts($0) }) { return [] }
            return slips ? [Hit(key: hand.stranger(round), on: hit.on, off: hit.off), hit] : [hit]
        }
        await go(300) { hand.free.number == round && hand.free.next >= count }
        hand.due = .infinity
    }
    /// The hand begins with the round anew.
    func fromTheStart() { hand?.free = (-1, 0) }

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
