import Foundation
import Testing

/// What a training brings in and in which order, when something counts as learned, and which exercise of Technique has the next turn.
@MainActor struct CourseTests {
    init() { begin() }

    private func course(_ subject: Subject, _ settings: Settings = Settings()) -> Course { Course(subject, settings, scratch.appending(path: UUID().uuidString)) }

    // MARK: What is being learned

    /// Those that have been at it longest come first, also where the order that the player set has the new one before them.
    @Test func whatCameInLaterStandsBehindTheOthers() throws {
        var settings = Settings()
        let course = course(.chords, settings), first = course.learning, last = try #require(course.path.last)
        try #require(first.count == 2)
        course.answer(chord: first[0], right: false, seconds: 1)
        (settings.chordRule.few, settings.chordOrder) = (3, [last])
        course.adopt(settings)
        #expect(course.path.first == last && course.learning == first + [last])
    }

    /// An answer whose time was not taken counts, and what is learned after it is there when the app was closed: a time without an end cannot be written, and nothing of that course would be any more.
    @Test func aRightAnswerWithoutItsTimeIsKept() throws {
        let folder = scratch.appending(path: UUID().uuidString), own = Course(.chords, Settings(), folder), items = own.learning
        try #require(items.count > 1)
        own.answer(chord: items[0], right: true, seconds: nil)
        own.answer(chord: items[1], right: true, seconds: 1)
        own.flush()
        let again = Course(.chords, Settings(), folder)
        #expect(items.prefix(2).allSatisfy { own[$0].steps > 0 && again[$0] == own[$0] })
    }

    /// A passage whose fingers were found is played up to its tempo: that is known when the app is opened again, and it does not come again the same day.
    @Test func aPassagePlayedAtItsTempoIsKept() throws {
        let folder = scratch.appending(path: UUID().uuidString), own = Course(.fingers, Settings(), folder), item = try #require(own.path.first)
        own.today = { 10 }
        own.found(item, tempo: 50, goal: 100)
        own.today = { 11 }
        own.flush()
        let before = own[item]
        var climb = Climb(day: 11, start: 60, reads: false, Push())
        for _ in 0..<100 where !climb.isOver { _ = climb.count(.clean, Push()) }
        try #require(climb.isOver)
        _ = Speeds.shared.keep(climb, of: Course.id(fingers: item), clean: climb.tempo)
        own.played(fingers: item, climb: climb, goal: 100)
        #expect(own[item] != before && own[item].due > 11)
        own.flush()
        #expect(Course(.fingers, Settings(), folder)[item] == own[item])
    }

    /// A passage whose fingers were found, played without its beat: nothing of it counts, and it comes tomorrow as it would have today, also when the app was closed.
    @Test func aPassageWithoutItsBeatComesTomorrow() throws {
        let folder = scratch.appending(path: UUID().uuidString), own = Course(.fingers, Settings(), folder), item = try #require(own.path.first)
        own.today = { 10 }
        own.found(item, tempo: 50, goal: 100)
        own.today = { 11 }
        let before = own[item]
        try #require(before.due == 11 && before.steps > 0)
        own.left(fingers: item)
        #expect(own[item].due == 12 && own[item].steps == before.steps && own[item].stage == before.stage)
        own.flush()
        #expect(Course(.fingers, Settings(), folder)[item] == own[item])
    }

    /// The first steps count at any tempo. The last two need about the tempo with which everything begins, and the very last one another day.
    @Test(arguments: [Subject.solo, .rhythm]) func slowlyItIsNotLearnedToTheEnd(_ subject: Subject) throws {
        var settings = Settings()
        // Of Rhythm the real pieces: all else goes up in tempo by itself until it is learned.
        let item = try #require(course(subject).path.first { subject == .solo || $0.hasSuffix(":4") })
        (settings.push.firstTempo, settings.solo.first, settings.rhythmOrder) = (60, 60, [item])
        let course = course(subject, settings)
        /// As much right as is aimed at: the tempo stays, and it is one step.
        func play() -> Int {
            subject == .solo ? course.played(harmony: item, share: 0.85) : course.played(rhythm: item, share: 0.85, staves: [0.85, 0.85], alone: false)
            return course[item].steps
        }
        try #require(course.learning.contains(item) && course.needed(item) == 4)
        course.today = { 1 }
        course.set(tempo: 20, for: item)
        let slow = (0..<4).map { _ in play() }
        #expect(slow == [1, 2, 2, 2])
        course.set(tempo: 60, for: item)
        let usual = (0..<2).map { _ in play() }
        #expect(usual == [3, 3])
        course.today = { 2 }
        let last = play()
        #expect(last == 4 && course[item].stage == .known)
    }

    // MARK: The next turn

    /// The C major scale is done and rests for long, and this was played of it, or of something else.
    private func next(after id: String, isDone: Bool = false) throws -> Course.Exercise {
        let course = course(.technique), speeds = Speeds.shared
        func settle(_ id: String, isDone: Bool) { speeds.settle(id, [7], goal: isDone ? 0 : 1000, days: isDone ? 0 : 3, gaps: (100, { days, _ in days }), stuck: (5, 1)) }
        (speeds.today, course.today) = ({ 0 }, { 0 })
        settle("major:run", isDone: true)
        settle(id, isDone: isDone)
        try #require(speeds.records["major:run"]?.isDone == true && speeds.records[id]?.isDone == isDone)
        (speeds.today, course.today) = ({ 5 }, { 5 })
        course.focus(on: Drill.Family.scales.rawValue)
        guard case .climb(let own, _) = try #require(course.nextTurn(Push())) else { throw CancellationError() }
        return own
    }
    /// Another way of playing it is an exercise of its own, with its keys and a lower goal.
    @Test func anotherWayOfAScaleGoesOnUntilItIsDone() throws {
        let own = try next(after: "major:run~staccato")
        #expect(own.id == "major:run~staccato" && own.group == "major:run" && own.variation == "staccato" && own.keys.contains(7))
    }
    /// One that an earlier version gave, one of another group, and one that is done and rests: something new comes.
    @Test(arguments: [("major:run~backwards", false), ("M:run~staccato", false), ("major:run~staccato", true)]) func whatIsNoneOfItDoesNotComeAgain(_ id: String, _ isDone: Bool) throws {
        let own = try next(after: id, isDone: isDone)
        #expect(own.variation == nil && own.group != "major:run")
    }
}
