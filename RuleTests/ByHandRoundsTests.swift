import Foundation
import Testing

/// "it should also always be possible to manually increase or decrease the tempo" – "you should always have a button to just do something in a free tempo instead of with the metronome" – "configurable min tempo for
/// everything": in Fingering, where a tempo stops, and in Playing with others.
@MainActor struct ByHandRoundsTests {
    init() {
        begin()
        Speeds.shared = Speeds(isKept: false)
        Fingering.Shelf.shared = .init(isKept: false)
    }

    /// The music is drawn beside the main thread, and that takes its own time.
    private func drawn(_ isThere: () -> Bool) async throws { while !isThere() { try await Task.sleep(for: .milliseconds(5)) } }
    private func statistics() -> Statistics { Statistics(scratch.appending(path: UUID().uuidString)) }
    private func course(_ subject: Subject, _ settings: Settings) -> Course {
        let own = Course(subject, settings, scratch.appending(path: UUID().uuidString))
        own.leaveCheckUp()
        return own
    }

    // MARK: Fingering

    private let five = Fingering.Line(sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:1")]), .five, source: "own", title: "Five notes", level: 1, hand: 0)
    private var item: String { Fingering.Shelf.shared.item(of: five) }
    /// The passage, chosen by hand, with 100 as its goal; its fingers were found at this tempo.
    private func fingerer(found tempo: Int? = nil) async throws -> Fingerer {
        var settings = Settings()
        (settings.autoFingers, settings.fingering.beats) = (false, 100)
        if let tempo { Fingering.Shelf.shared[item] = .init(source: "own", from: 0, bars: 2, hand: 0, fingers: [[[1], [2], [3], [4], [5]], []], tempo: tempo, day: 1, ends: [60, 67]) }
        let own = Fingerer(Player(), statistics(), course(.fingers, settings), five)
        own.enter()
        own.start(settings, waiting: false)
        try await drawn { own.plate != nil }
        return own
    }
    private func isInTime(_ own: Fingerer) -> Bool { own.passage.map { $0.isScheduled && !$0.isFree } == true && !own.asksDone }

    /// The round in free tempo that leads to the beat goes on, and the beat comes at the tempo that was set.
    @Test func slowerBeforeTheBeat() async throws {
        let own = try await fingerer(found: 80)
        await go(20) { own.asksDone }
        #expect(own.timing == Timing(tempo: 60, isFree: false))
        own.set(tempo: 50)
        #expect(own.timing == Timing(tempo: 50, isFree: false) && own.asksDone)
        own.done()
        await go(20) { isInTime(own) }
        #expect(own.passage?.tempo == 50)
        own.stop()
    }

    /// In the middle of a round: it is counted off anew at the new tempo, and what was broken off is no mistake.
    @Test func fasterWhileItIsPlayed() async throws {
        let own = try await fingerer(found: 80)
        await go(20) { own.asksDone }
        own.done()
        await go(30) { own.beat ?? -1 >= 1 }
        own.set(tempo: 90)
        await go(20) { isInTime(own) && own.passage?.tempo == 90 }
        #expect(own.passage?.tempo == 90 && own.beat ?? 0 < 0 && own.timing == Timing(tempo: 90, isFree: false) && own.climb?.mistakes == nil && own.count == 0)
        own.stop()
    }

    /// Without the beat until the player is done with it: too few notes, and it comes again, three times in all; then it rests until tomorrow, and that is no mistake.
    @Test func aPassageInFreeTempo() async throws {
        let own = try await fingerer(found: 80)
        await go(20) { own.asksDone }
        own.set(free: true)
        #expect(own.timing == Timing(tempo: 60, isFree: true))
        for time in 1...3 {
            await go(20) { own.asksDone }
            #expect(own.phase == .play && own.asksDone, "time \(time)")
            own.done()
        }
        #expect(own.phase == .said && own.report == "Free tempo: 0% of the notes" && own.climb?.mistakes == nil && Speeds.shared.rests(Course.id(fingers: item), 0))
        own.stop()
    }
    @Test func withTheBeatAgain() async throws {
        let own = try await fingerer(found: 80)
        await go(20) { own.asksDone }
        own.set(free: true)
        own.set(free: false)
        await go(20) { isInTime(own) }
        #expect(own.timing == Timing(tempo: 60, isFree: false) && own.passage?.tempo == 60)
        own.stop()
    }

    /// The fingers were told, and are played at speed.
    private func compared() async throws -> Fingerer {
        let own = try await fingerer()
        own.tell()
        for finger in 1...5 { own.tell(finger: finger) }
        own.confirm()
        try await drawn { own.answer != nil }
        #expect(own.timing == nil)
        own.compare()
        return own
    }
    @Test func bothWaysSlower() async throws {
        let own = try await compared()
        #expect(own.timing == Timing(tempo: 50, isFree: false))
        own.set(tempo: 40)
        await go(20) { isInTime(own) }
        #expect(own.passage?.tempo == 40 && own.trial?.rounds.map(\.tempo).max() == 80)
        own.stop()
    }
    @Test func bothWaysInFreeTempo() async throws {
        let own = try await compared()
        own.set(free: true)
        for _ in 0..<6 where own.phase == .compare {
            await go(20) { own.asksDone }
            own.done()
        }
        #expect(own.phase == .said && Fingering.Shelf.shared[item]?.fingers == [[[1], [2], [3], [4], [5]], []])
        own.stop()
    }

    /// Two ways are compared at one tempo: where one of them had its round already, both come at the new one.
    @Test func bothWaysAtTheTempoThatIsSet() {
        var trial = Fingering.Trial([50, 75, 100])
        trial.count(true, 1)
        trial.set(60)
        #expect(trial.rounds.map(\.tempo) == [60, 60, 90, 90, 120, 120] && trial.number == 0)
    }
    @Test func oneWayAtTheTempoThatIsSet() {
        var trial = Fingering.Trial([50, 100], ways: 1)
        trial.count(true, 1)
        trial.set(80)
        #expect(trial.rounds.map(\.tempo) == [50, 80] && trial.next?.tempo == 80)
    }
    /// What was played without a beat decides nothing.
    @Test func withoutABeatNoWayIsBetter() {
        var trial = Fingering.Trial([50, 75, 100])
        trial.count(true, 1); trial.count(false, 0); trial.count(false, 0); trial.count(true, 1)
        trial.skip()
        #expect(trial.next?.way == 1)
        trial.skip()
        #expect(trial.next == nil && trial.winner == nil)
    }

    /// However often it goes wrong: not below the slowest tempo that is set, and as slowly as the app plays where none is.
    @Test(arguments: [(0, 30), (60, 60), (200, 100)]) func noSlowerThanThat(_ slowest: Int, _ first: Int) throws {
        var settings = Settings()
        settings.fingering.slowest = slowest
        var climb = try #require(course(.fingers, settings).climb(fingers: "five:1", tempo: 40, goal: 100)), all: [Int] = []
        while !climb.isOver {
            if case .graded(let tempo) = climb.round { all.append(tempo) }
            _ = climb.count(climb.round == .graded(climb.tempo) ? .mistake : .free, settings.push)
        }
        #expect(all.first == first && all.allSatisfy { $0 >= min(100, slowest) }, "\(all)")
    }
    /// The goal, and the tempos at which two ways are compared.
    @Test(arguments: [(0, [20, 30, 40]), (35, [35, 35, 40])]) func theWaysAreNoSlower(_ slowest: Int, _ tempos: [Int]) {
        var own = Fingering()
        (own.beats, own.slowest) = (40, slowest)
        #expect(own.tempos(five) == tempos)
    }
    @Test func theGoalIsNoSlower() {
        var own = Fingering()
        (own.most, own.slowest) = (50, 70)
        #expect(own.tempo(five) == 70)
    }

    // MARK: Where a tempo stops

    /// A scale that stopped at 100 quarters a minute, its place to be worked by itself, or in two ways.
    private func waller(_ step: Wall.Step, slowest: Int = 0) async throws -> Waller {
        var settings = Settings(), wall = Wall(key: 7, tempo: 200, place: 4, hand: 0, day: 0)
        settings.technique.slowest = slowest
        (wall.step, wall.answer, wall.at, wall.table) = (step, .place, 4, [.init(kind: .direction), .init(kind: .joining)])
        let course = course(.technique, settings), own = Waller(Player(), statistics(), course, try #require(course.walled("major:run", wall)), wall, isAsked: false)
        own.start(settings, waiting: false)
        try await drawn { own.plate != nil }
        return own
    }
    private func isInTime(_ own: Waller) -> Bool { own.passage.map { $0.isScheduled && !$0.isFree } == true && !own.asksDone }

    @Test func thePlaceAtTheTempoThatIsSet() async throws {
        let own = try await waller(.groups)
        await go(20) { isInTime(own) }
        let before = try #require(own.timing)
        own.set(tempo: before.tempo + 10)
        await go(20) { isInTime(own) && own.passage?.tempo != before.tempo }
        #expect(own.passage?.tempo == before.tempo + 10 && own.timing == Timing(tempo: before.tempo + 10, isFree: false))
        own.stop()
    }
    @Test func thePlaceInFreeTempo() async throws {
        let own = try await waller(.groups)
        own.set(free: true)
        for _ in 1...3 {
            await go(20) { own.asksDone }
            own.done()
        }
        #expect(own.phase == .said && own.wall.due == own.course.today() + 1 && own.wall.sure.isEmpty)
        own.stop()
    }
    @Test func bothWaysOfAPlace() async throws {
        let own = try await waller(.ways)
        own.compare()
        let before = try #require(own.timing)
        own.set(tempo: before.tempo + 5)
        #expect(own.timing == Timing(tempo: before.tempo + 5, isFree: false))
        own.set(free: true)
        for _ in 0..<6 where own.phase == .ways {
            await go(20) { own.asksDone }
            own.done()
        }
        #expect(own.phase == .said && own.report?.hasPrefix("Your way stays") == true)
        own.stop()
    }
    /// The limit is 100 beats a minute, in eighths, and the first tempo of both ways would be 60.
    @Test func thePlaceIsNoSlower() async throws {
        let own = try await waller(.ways, slowest: 80)
        own.compare()
        #expect(own.both?.rounds.map(\.tempo).min() == 160)
    }
    /// In the middle of a round: nothing of it stands there or is counted any more, and with the pedal it is counted off anew.
    @Test(arguments: ["pedal", "left", "other rules"]) func thePlaceIsBrokenOff(_ how: String) async throws {
        let own = try await waller(.groups)
        await go(20) { own.beat ?? -1 >= 0 }
        let before = try #require(own.passage)
        switch how {
        case "pedal": own.hold()
        case "left": own.stop()
        default:
            var rules = Settings()
            rules.timing += 20
            own.adopt(rules)
        }
        #expect(own.passage == nil && own.beat == nil)
        await go(20) { own.beat != nil }
        #expect((own.beat == nil) == (how != "other rules") && own.passage !== before)
        own.stop()
    }

    // MARK: Playing with others

    private func together(_ share: Double = 1, least: Int = 0) throws -> OthersExercise {
        let text = #"{"id": "x", "title": "Together", "composer": "", "kind": "song", "tempo": 90, "bars": 2, "changes": [], "cuts": [["strict", 0, 2, 20, 1]], "own": [0], "other": [1], "at": 0, "size": 0}"#
        let piece = try JSONDecoder().decode(DuetPiece.self, from: Data(text.utf8))
        let own = sheet([(0, "C5:4 D5:4 E5:4 G5:4 | C6:2 G5:2"), (1, "C4:1 | E4:1")]), other = sheet([(0, "G4:2 E4:2 | C4:2 D4:2")])
        return try #require(OthersExercise(.strict, 1, piece, piece.cuts[0], (own, other, []), curves: [], turn: 0, tempo: share, least: least))
    }

    /// Half as fast: all of it takes twice as long, and the stage is not learned by it. As fast as it was, it is.
    @Test func aDuetSlower() throws {
        let own = try together(), slow = own.at(45), back = slow.at(90)
        #expect(slow.beatsAMinute == 45 && slow.share == 0.5 && slow.isSlow && abs(slow.plan.time(960) - 2 * own.plan.time(960)) < 1e-9)
        #expect(back.share == 1 && !back.isSlow && abs(back.plan.time(960) - own.plan.time(960)) < 1e-9)
    }
    /// A piece that has 90 itself: at half of that, no slower than what is set, and no faster than itself.
    @Test(arguments: [(0, 45.0), (60, 60), (120, 90)]) func aDuetIsNoSlower(_ least: Int, _ tempo: Double) throws { #expect(try together(0.5, least: least).tempo == tempo) }

    /// Without a beat the partner begins with the player's first key, and stands at each note until it comes, however late.
    @Test func thePartnerWaits() throws {
        var own = try together()
        own.isLoose = true
        var run = OthersRun(own), now = 100.0, sounded: [Int] = []
        #expect(run.waitsForStart && own.follows > 0)
        for moment in own.moments {
            #expect(run.due(now, until: now + 0.1).isEmpty && !run.isOver(now) && (run.waitsForStart || run.place(now) == moment.tick), "at \(moment.tick)")
            for key in moment.keys.sorted() { run.press(key, 60, at: now) }
            sounded += run.due(now, until: now + 0.1).map(\.note.key)
            now += 20
        }
        sounded += run.due(now, until: now + 10).map(\.note.key)
        #expect(sounded == [67, 64, 60, 62] && run.isOver(now))
    }

    /// Three bars of one note after the other, in the first stage of a step.
    private func line(_ step: String) throws -> OthersExercise {
        let text = #"{"id": "x", "title": "Together", "composer": "", "kind": "song", "tempo": 90, "bars": 3, "changes": [], "cuts": [["\#(step)", 0, 3, 20, 1]], "own": [0], "other": [1], "at": 0, "size": 0}"#
        let piece = try JSONDecoder().decode(DuetPiece.self, from: Data(text.utf8))
        let own = sheet([(0, "C5:4 D5:4 E5:4 F5:4 | G5:4 A5:4 B5:4 C6:4 | D6:4 E6:4 F6:4")]), other = sheet([(0, "G4:1 | C4:1 | G4:1")])
        let way = try #require(OthersStep(rawValue: step))
        return try #require(OthersExercise(way, 1, piece, piece.cuts[0], (own, other, []), curves: [], turn: 0, tempo: 1))
    }
    /// Whoever falls behind or hurries, farther with each note, plays the right notes all the same: none is taken for a stray one, where the partner keeps its tempo and where it gives way.
    @Test(arguments: ["strict", "leads"], [0.84, 1, 1.16]) func eachKeyFindsItsNoteHoweverFarTheTwoAreApart(_ step: String, _ slower: Double) throws {
        let own = try line(step)
        var run = OthersRun(own)
        run.begin(at: 100)
        for moment in own.moments {
            let isRight = run.press(moment.keys.first!, 60, at: 100 + slower * own.plan.time(moment.tick))
            #expect(isRight, "at \(moment.tick)")
        }
        #expect(run.presses.map(\.moment) == own.moments.indices.map { $0 })
    }

    private func duettist(_ change: (inout Settings) -> Void) throws -> Duettist {
        var settings = Settings()
        change(&settings)
        let own = Duettist(Player(), statistics(), course(.others, settings))
        own.enter()
        own.start(settings, waiting: false)
        try #require(own.exercise != nil)
        return own
    }

    /// The same music from its beginning, and the setting of the training goes with it.
    @Test(.enabled(if: Others.isThere, "this copy of the app has no music with a partner")) func aChosenDuetAtTheTempoThatIsSet() async throws {
        let own = try duettist { ($0.autoOthers, $0.others.step, $0.others.share) = (false, .strict, 80) }, music = own.exercise?.mark, before = try #require(own.timing)
        var kept = Settings()
        own.onSetting = { $0(&kept) }
        await go(60) { own.countdown == nil && own.isAttended }
        own.set(tempo: before.tempo / 2)
        #expect(own.timing == Timing(tempo: before.tempo / 2, isFree: false) && own.exercise?.mark == music && own.phase == .playing && own.countdown == nil && abs(kept.others.share - 40) <= 1)
        own.stop()
    }
    /// Nobody plays, and it is still there; with every note it is over, nothing counts, and the next music has its beat.
    @Test(.enabled(if: Others.isThere, "this copy of the app has no music with a partner")) func aDuetInFreeTempo() async throws {
        let own = try duettist { _ in }
        own.set(free: true)
        let music = try #require(own.exercise)
        await go(120)
        #expect(own.phase == .playing && own.timing?.isFree == true && !own.isAttended)
        for moment in music.moments {
            for key in moment.keys.sorted() { own.key(key, true, at: Clock.now); own.key(key, false, at: Clock.now + 0.1) }
            await go(2)
        }
        await go(60) { own.phase == .said }
        #expect(own.phase == .said && own.report == "Free tempo" && own.count == 0 && own.timing?.isFree == false)
        own.stop()
    }
    /// In Automatic practice the next music of the same stage is as much slower, and that of another stage is not.
    @Test(.enabled(if: Others.isThere, "this copy of the app has no music with a partner")) func theNextDuetIsAsSlow() throws {
        let own = try duettist { $0.others.steps = [.strict] }, before = try #require(own.timing)
        own.set(tempo: before.tempo - 5)
        let first = try #require(own.exercise)
        own.next()
        #expect(own.exercise?.stage != first.stage && own.exercise?.share == 1)
        for _ in 0..<12 where own.exercise?.stage != first.stage { own.next() }
        #expect(try own.exercise?.stage == first.stage && abs(#require(own.exercise).share - first.share) < 1e-9 && first.share < 1)
        own.stop()
    }
}
