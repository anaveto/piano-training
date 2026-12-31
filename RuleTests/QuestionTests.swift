import Foundation
import Testing

/// Questions by ear and by name: what is asked, what counts, and when the next one comes.
@MainActor struct QuestionTests {
    init() { begin() }

    /// Only the first answer counts; after a wrong one the question sounds again and stays, after the right one another follows.
    @Test func onlyTheFirstAnswerCounts() async throws {
        var settings = Settings(); settings.autoNotes = false; settings.keys = [0, 4]
        let player = Player(), statistics = Statistics(scratch.appending(path: UUID().uuidString)), trainer = Trainer(player, statistics, Course(.notes, settings, scratch.appending(path: UUID().uuidString)))
        trainer.enter(); trainer.start(settings)
        await go(10) { trainer.phase == .answering }
        let asked = try #require(trainer.question.first)
        trainer.key(asked + 1, true); trainer.key(asked + 1, false)
        #expect(trainer.incorrect)
        #expect((trainer.score.right, trainer.score.answers) == (0, 1))
        await go(10) { trainer.phase == .answering }
        #expect(trainer.question == [asked])
        trainer.key(asked, true); trainer.key(asked, false)
        #expect(trainer.phase == .shown)
        #expect((trainer.score.right, trainer.score.answers) == (0, 1))
        await go(10) { trainer.phase == .answering }
        #expect(trainer.question.first != asked)
        trainer.key(trainer.question[0], true)
        #expect((trainer.score.right, trainer.score.answers) == (1, 2))
        trainer.stop()
    }
}
