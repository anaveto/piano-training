import Foundation
import Testing

/// "it just skipped right over it when i unpaused": whenever a pause comes, what stood on the page is played after it, and nothing goes by unplayed.
@MainActor struct PauseTests {
    init() { begin() }

    /// When the pause comes, by the exercise that is played or has just been played.
    enum Moment: String, CaseIterable, CustomTestStringConvertible {
        case countedOff = "in its count-off", firstNote = "right before its first note", middle = "in the middle", over = "0.3 s after it", judged = "0.8 s after it", next = "1.5 s after it", later = "3 s after it"
        var testDescription: String { rawValue }
        @MainActor func time(_ own: Passage) -> Double {
            switch self {
            case .countedOff: own.start - 0.7
            case .firstNote: own.start - 0.05
            case .middle: (own.start + own.end) / 2
            case .over: own.end + 0.3
            case .judged: own.end + 0.8
            case .next: own.end + 1.5
            case .later: own.end + 3
            }
        }
    }

    /// Paused at the first exercise that is graded, gone on with a minute later, and played until all that stood there then is over.
    private func paused(_ subject: Subject, _ moment: Moment, isCheckUp: Bool) throws -> (open: [Passage], page: [Passage], reader: SightReader) {
        UserDefaults.standard.register(defaults: ["checkUp": isCheckUp])
        var settings = Settings()
        // In free tempo no time goes by in a pause.
        settings.harmony.isFree = false
        let (reader, _, _, hand) = session(subject, settings)
        reader.start(settings, waiting: false)
        try #require(reader.isCheckUp == isCheckUp)
        hand.go(Clock.now + 600) { reader.passages.contains { !$0.isPractice && $0.isScheduled } }
        let own = try #require(reader.passages.first { !$0.isPractice && $0.isScheduled })
        hand.go(moment.time(own))
        let open = reader.passages.filter { $0.end > Clock.now }
        reader.pause()
        try #require(reader.phase == .paused)
        let page = reader.passages
        Clock.now += 60
        reader.resume()
        hand.again()
        hand.go(Clock.now + 900) { reader.answered >= page.count || reader.phase == .stopped }
        reader.stop()
        return (open, page, reader)
    }

    nonisolated private static let trainings = [Subject.rhythm, .technique, .harmony, .leads, .transposing, .keys]

    /// A check-up shows one exercise, and its answer says which one comes next: a pause must not take silence for an answer.
    @Test(arguments: trainings, Moment.allCases) func nothingIsSkippedInACheckUp(_ subject: Subject, _ moment: Moment) throws {
        let (open, page, reader) = try paused(subject, moment, isCheckUp: true)
        #expect(open.allSatisfy { own in page.contains { $0 === own } }, "gone with the pause")
        #expect(page.indices.filter { !page[$0].isPlayed } == [], "of \(page.count) exercises these were not played")
        #expect(page.indices.allSatisfy { reader.passages[$0] === page[$0] }, "another one stands there")
    }

    @Test(arguments: trainings, [Moment.countedOff, .middle, .next]) func nothingIsSkippedInAutomaticPractice(_ subject: Subject, _ moment: Moment) throws {
        let (open, page, reader) = try paused(subject, moment, isCheckUp: false)
        #expect(open.allSatisfy { own in page.contains { $0 === own } }, "gone with the pause")
        #expect(page.indices.filter { !page[$0].isPlayed } == [], "of \(page.count) exercises these were not played")
        #expect(page.indices.allSatisfy { reader.passages[$0] === page[$0] }, "another one stands there")
    }

    /// The trainings that ask, in a check-up: paused, begun again and paused once more before the question has sounded. It is the same question that is asked then, and nothing was answered.
    @Test(arguments: [Subject.notes, .chords, .theory]) func theOpenQuestionStaysInACheckUp(_ subject: Subject) async throws {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        let settings = Settings(), (engine, _) = trainer(subject, settings)
        engine.enter(); engine.start(settings)
        try #require(engine.course.isPlacing)
        await go(20) { engine.takesAnswer }
        let asked = try #require(engine.stands)
        engine.hold()
        await go(5)
        engine.start(settings)
        await go(0.05)
        engine.hold()
        await go(5)
        engine.start(settings)
        await go(20) { engine.takesAnswer }
        #expect(engine.stands == asked)
        #expect(engine.score.answers == 0)
        engine.hold()
    }

    /// Begun and left in the same moment: nothing sounds after that, and nothing is asked. (A chord stands there at once, and stays for the pause.)
    @Test(arguments: [Subject.notes, .theory, .byEar]) func begunAndLeftAtOnceNothingIsHeard(_ subject: Subject) async {
        let settings = Settings(), (engine, player) = trainer(subject, settings)
        engine.enter(); engine.start(settings); engine.hold()
        await go(20)
        #expect(!engine.takesAnswer && player.played.isEmpty && player.performed.isEmpty)
    }

    private func trainer(_ subject: Subject, _ settings: Settings) -> (engine: any Asking, player: Player) {
        let (reader, player, statistics, _) = session(subject, settings), course = reader.course
        let engine: any Asking = switch subject {
        case .chords: ChordTrainer(player, statistics, course)
        case .theory, .byEar: Asker(player, statistics, course)
        default: EarTrainer(player, statistics, course)
        }
        return (engine, player)
    }
}
