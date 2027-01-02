import Foundation
import Testing

/// "there should also just be buttons for "too easy" and "too hard" on everything which can be used to skip something that would be a waste of your time": in Finding mistakes, Fingering, Playing with others, Performing, and
/// at a place where a tempo stops.
@MainActor struct LevelRoundsTests {
    init() {
        begin()
        Speeds.shared = Speeds(isKept: false)
        Fingering.Shelf.shared = .init(isKept: false)
    }

    private func statistics() -> Statistics { Statistics(scratch.appending(path: UUID().uuidString)) }
    private func course(_ subject: Subject, _ settings: Settings, isPlaced: Bool = true) -> Course {
        let own = Course(subject, settings, scratch.appending(path: UUID().uuidString))
        if isPlaced { own.leaveCheckUp() }
        return own
    }
    private var told: String? { Notices.shared.open?.text }
    private func undo() { Notices.shared.open?.action() }

    // MARK: Finding mistakes

    private func finder(isPlaced: Bool = true, _ change: (inout Settings) -> Void = { _ in }) async throws -> MistakeFinder {
        var settings = Settings()
        change(&settings)
        let own = MistakeFinder(Player(), statistics(), course(.mistakes, settings, isPlaced: isPlaced))
        own.enter(); own.start(settings)
        await go(20) { own.question != nil }
        try #require(own.question != nil)
        return own
    }
    private func next(_ own: MistakeFinder, after id: String?) async -> Finding.Step? {
        await go(20) { own.question != nil && own.question?.id != id }
        return own.step
    }

    /// The whole step is known, and the next one is asked at once; with "Undo" it is asked again and nothing of it is known.
    @Test(.enabled(if: Finding.isThere, "this copy of the app has no extracts")) func aStepOfFindingMistakes() async throws {
        let own = try await finder(), first = own.question?.id, before = own.course["which:wrong"].stage
        #expect(own.step == .which && before != .known)
        own.skip(.easy)
        #expect(told == "“Which one is wrong” counts as known. Next: Where it is wrong")
        let second = await next(own, after: first), id = own.question?.id
        #expect(second == .place && own.course["which:missed"].stage == .known && own.course["which:wrong"].stage == .known)
        undo()
        let third = await next(own, after: id)
        #expect(third == .which && own.course["which:wrong"].stage == before)
        own.stop()
    }
    /// With one kind of mistake chosen by hand the next step asks for the same kind, and the one before brings the first step back.
    @Test(.enabled(if: Finding.isThere, "this copy of the app has no extracts")) func stepsOfFindingMistakesByHand() async throws {
        let own = try await finder { ($0.autoFinding, $0.finding.chosen, $0.finding.kinds) = (false, ["which"], ["loud"]) }
        own.skip(.easy)
        _ = await next(own, after: own.question?.id)
        for _ in 0..<5 {
            #expect(own.question?.item == "place:loud")
            own.skip()
            _ = await next(own, after: nil)
        }
        own.skip(.hard)
        _ = await next(own, after: nil)
        #expect(own.question?.item == "which:loud")
        own.stop()
    }
    /// In a check-up it counts as right.
    @Test(.enabled(if: Finding.isThere, "this copy of the app has no extracts")) func tooEasyInTheCheckUpOfFindingMistakes() async throws {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        let easy = try await finder(isPlaced: false), item = try #require(easy.question?.item)
        try #require(easy.isCheckUp)
        easy.skip(.easy)
        _ = await next(easy, after: nil)
        #expect(easy.course[item].isTaken == true || easy.course[item].stage == .known || easy.question.map { $0.step >= .what } == true, "\(item): \(easy.course[item])")
        easy.stop()
    }

    // MARK: Fingering

    private func fingerer(_ change: (inout Settings) -> Void = { _ in }) throws -> Fingerer {
        var settings = Settings()
        change(&settings)
        let own = Fingerer(Player(), statistics(), course(.fingers, settings))
        own.enter()
        own.start(settings, waiting: false)
        try #require(own.line != nil)
        return own
    }
    /// Printed fingers are rare. Every other passage has them, wherever there are such at its level.
    @Test(.enabled(if: Fingering.isThere, "this copy of the app has no passages"), arguments: Fingering.Stage.allCases) func everyOtherPassageHasPrintedFingers(_ stage: Fingering.Stage) throws {
        Fingering.Shelf.shared = .init(isKept: false)
        defer { Fingering.Shelf.shared = .init(isKept: false) }
        let own = Fingering(), rows = Fingering.book.all(stage.rawValue).filter { !$0.printed.isEmpty }
        for slot in [1, 3, 5, 7] {
            let level = Fingering.level(stage, slot, of: max(1, own.count)), near = rows.filter { abs($0.level - level) <= 1 }
            guard !near.isEmpty, near.allSatisfy({ Fingering.line($0, stage, nil) != nil }) else { continue }
            let line = try #require(own.line(stage, slot))
            #expect(near.contains { $0.id == line.source && $0.from == line.from }, "passage \(slot) has no printed fingers")
        }
    }

    @Test(.enabled(if: Fingering.isThere, "this copy of the app has no passages")) func aPassageOfFingering() throws {
        let own = try fingerer(), first = own.line?.source, before = own.course["five:2"].stage
        own.skip(.easy)
        // All passages of that stage: the next stage comes.
        let all = own.course.path.filter { $0.hasPrefix("five:") }, next = try #require(own.line?.stage)
        #expect(told?.hasPrefix("“Five keys, passage 1” counts as known, with all of its level: \(all.count - 1) more. Next: \(next.name)") == true && next.place == 1, "\(told ?? "")")
        #expect(all.allSatisfy { own.course[$0].stage == .known } && own.line?.source != first && own.phase == .find)
        undo()
        #expect(own.course["five:1"].stage != .known && own.course["five:2"].stage == before)
        own.stop()
    }
    /// A step that is chosen by hand gives its place to the next one, and that one to the step before.
    @Test(.enabled(if: Fingering.isThere, "this copy of the app has no passages")) func stepsOfFingeringByHand() throws {
        let own = try fingerer { ($0.autoFingers, $0.fingering.stages) = (false, [.turn]) }, music = own.line?.source
        own.skip(.easy)
        for _ in 0..<5 {
            #expect(own.line?.stage == .chords)
            own.skip()
        }
        own.skip(.hard)
        #expect(own.line?.stage == .turn)
        own.skip(.hard)
        #expect(own.line?.stage == .place)
        undo()
        #expect(own.line?.stage == .turn && music != nil)
        own.stop()
    }

    // MARK: Playing with others

    private func duettist(isPlaced: Bool = true, _ change: (inout Settings) -> Void = { _ in }) throws -> Duettist {
        var settings = Settings()
        change(&settings)
        let own = Duettist(Player(), statistics(), course(.others, settings, isPlaced: isPlaced))
        own.enter()
        own.start(settings, waiting: false)
        try #require(own.exercise != nil)
        return own
    }
    private func stage(_ own: Duettist) -> String { own.exercise.map { "\($0.step.rawValue):\($0.stage)" } ?? "nothing" }

    @Test(.enabled(if: Others.isThere, "this copy of the app has no music with a partner"), arguments: [true, false]) func aStageWithOthers(_ isAutomatic: Bool) throws {
        let own = try duettist { ($0.autoOthers, $0.others.step, $0.others.stage) = (isAutomatic, .strict, 1) }
        #expect(stage(own) == "strict:1")
        own.skip(.easy)
        #expect(stage(own) == "strict:2" && own.phase == .playing && told?.hasPrefix("“In strict time, stage 1” counts as known") == true && told?.hasSuffix(". Next: In strict time, stage 2") == true, "\(told ?? "nothing")")
        own.skip(.hard)
        #expect(stage(own) == "strict:1")
        undo()
        #expect(stage(own) == "strict:2")
        own.stop()
    }
    /// The last stage of all, chosen by hand: it stays, and its music gets harder. No easier stage comes, though none of them was played.
    @Test(.enabled(if: Others.isThere, "this copy of the app has no music with a partner")) func harderMusicAtTheLastStageByHand() throws {
        let own = try duettist { ($0.autoOthers, $0.others.step, $0.others.stage) = (false, .trouble, 3) }
        own.skip(.easy)
        #expect(stage(own) == "trouble:3" && told?.hasSuffix(": harder music comes") == true, "\(stage(own)), \(told ?? "")")
        own.stop()
    }
    /// Nothing is easier than the first stage: the next music is a level easier.
    @Test(.enabled(if: Others.isThere, "this copy of the app has no music with a partner")) func easierMusicWithOthers() throws {
        let own = try duettist(), level = own.course.duetLevel(.strict)
        own.skip(.hard)
        #expect(stage(own) == "strict:1" && abs(own.course.duetLevel(.strict) - max(1, level - 1)) < 0.01 && told == "“In strict time, stage 1”: easier music comes", "\(level), \(told ?? "")")
        own.stop()
    }

    // MARK: Where a tempo stops

    private func waller(_ step: Wall.Step, _ kind: Wall.Kind = .direction) throws -> Waller {
        let settings = Settings()
        var wall = Wall(key: 7, tempo: 200, place: 4, hand: 0, day: 0)
        (wall.step, wall.answer, wall.at, wall.table) = (step, .place, 4, [.init(kind: kind), .init(kind: .joining)])
        let course = course(.technique, settings), own = Waller(Player(), statistics(), course, try #require(course.walled("major:run", wall)), wall, isAsked: false)
        own.start(settings, waiting: false)
        return own
    }
    @Test func aPlaceThatIsSolved() throws {
        let own = try waller(.groups)
        own.skip(.easy)
        #expect(own.isDone && Speeds.shared.stops["major:run"]?.step == .past)
        undo()
        #expect(Speeds.shared.stops["major:run"]?.step == .groups)
    }
    /// It comes tomorrow, from the same step and at the same tempo.
    @Test func aPlaceThatIsTooHard() throws {
        let own = try waller(.groups), before = own.wall
        own.skip(.hard)
        let after = try #require(Speeds.shared.stops["major:run"])
        #expect(own.isDone && after.step == .groups && after.tempo == before.tempo && after.due == own.course.today() + 1)
    }

    /// While both ways are tried a leap lies between two groups: one ends with the note before it, the next begins with the note it reaches.
    @Test func groupsAroundALeap() throws {
        let own = try waller(.ways, .leap), ticks = own.line.moments[0].map(\.tick)
        #expect(own.groups.count == 2 && own.groups.first?.upperBound == ticks[3] && own.groups.last?.lowerBound == ticks[4])
        own.stop()
    }

    // MARK: Performing

    private func performing(_ isThere: @escaping (Performing.Step) -> Bool = { _ in true }) throws -> (course: Course, piece: Work) {
        Pieces.shared = Pieces(scratch.appending(path: UUID().uuidString))
        let piece = Work(id: Pieces.newID(), sheet: sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:1")], title: "Little tune"), source: .hand)
        Pieces.shared.save(piece)
        let own = course(.performing, Settings())
        own.isThere = { step, _ in isThere(step) }
        try #require(own.path == Performing.Step.allCases.map(\.rawValue))
        return (own, piece)
    }
    /// Before the first key: the next step stands there, and with "Undo" the one that was left.
    @Test func aStepOfPerforming() throws {
        let (course, piece) = try performing(), own = Performer(.on, [.init(piece, isHeart: false)], Settings().performing, course, statistics(), Player())
        let before = course["take"].stage
        var steps: [Performing.Step] = []
        own.say(.easy) { steps.append($0) }
        #expect(steps == [.start] && course["on"].stage == .known && told == "“Going on” counts as known, with all of its level: 2 more. Next: Starting anywhere")
        undo()
        #expect(steps == [.start, .on] && course["on"].stage == .waiting && course["take"].stage == before && before != .known)
    }
    /// A key was struck already that day, and the cold start with it: the step before that comes.
    @Test func noColdStartLaterInTheDay() throws {
        let course = try performing { $0 != .cold }.course
        #expect(course.say(.hard, of: "on").next == "take" && course.isHeld("start") && !course.isHeld("take"))
    }
}
