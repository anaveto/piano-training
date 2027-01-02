import Foundation
import Testing

/// Questions by ear and by name: what is asked, what counts, and when the next one comes.
@MainActor struct QuestionTests {
    init() { begin() }

    /// A phrase can be written where each note begins and ends on a 64th note, or on a triplet of 32nds; 480 ticks are a quarter note.
    @Test(arguments: [(0, 480, true), (0, 30, true), (30, 60, true), (0, 160, true), (160, 160, true), (40, 40, true), (0, 96, false), (480, 96, false), (96, 480, false), (30, 40, false), (0, 0, false), (480, 0, false)])
    func whatCanBeWritten(_ start: Int, _ length: Int, _ isWritten: Bool) { #expect(Phrase.Note(letters: 0, semitones: 0, start: start, length: length).isWritten == isWritten) }

    /// Only the first answer counts; after a wrong one the question sounds again and stays, after the right one another follows.
    @Test func onlyTheFirstAnswerCounts() async throws {
        var settings = Settings(); settings.autoNotes = false; settings.keys = [0, 4]
        let player = Player(), statistics = Statistics(scratch.appending(path: UUID().uuidString)), trainer = Trainer(player, statistics, Course(.notes, settings, scratch.appending(path: UUID().uuidString)))
        trainer.enter(); trainer.start(settings)
        await go(10) { trainer.phase == .answering }
        let asked = try #require(trainer.question.first)
        trainer.key(asked + 1, true); trainer.key(asked + 1, false)
        #expect(trainer.incorrect)
        // It is counted once the picture stands.
        await go(0.06)
        #expect((trainer.score.right, trainer.score.answers) == (0, 1))
        await go(10) { trainer.phase == .answering }
        #expect(trainer.question == [asked])
        trainer.key(asked, true); trainer.key(asked, false)
        #expect(trainer.phase == .shown)
        #expect((trainer.score.right, trainer.score.answers) == (0, 1))
        await go(10) { trainer.phase == .answering }
        #expect(trainer.question.first != asked)
        trainer.key(trainer.question[0], true)
        await go(0.06)
        #expect((trainer.score.right, trainer.score.answers) == (1, 2))
        trainer.stop()
    }

    /// The player's own verdict can be left out: the app judges and counts once, as it says, and goes on; what is counted of the player's own stays as it was.
    @Test(arguments: [false, true]) func ownVerdictSkipped(isMarking: Bool) {
        let verdict = OwnVerdict(), before = OwnVerdict.tally(.solo).asked
        var judged = 0, counted: [Bool] = [], went = 0
        verdict.ask(.solo, Settings(), .init(places: { _ in [] }, judge: { judged += 1; return .init(isCorrect: false, mistakes: [], count: { counted.append($0 == nil) }) }, goOn: { #expect(counted == [true]); went += 1 }))
        if isMarking { verdict.act(.left) }
        verdict.skip()
        #expect(judged == 1 && counted == [true] && went == 1 && !verdict.isOpen && verdict.said == nil && OwnVerdict.tally(.solo).asked == before)
        verdict.skip()
        #expect(judged == 1 && counted.count == 1 && went == 1, "nothing is asked any more")
    }

    /// A note of the key that no list has, from settings of another version, is no question and ends nothing.
    @Test(arguments: ["major12", "minor-1", "major"]) func aDegreeThatThereIsNot(_ name: String) {
        #expect(Question("degree:" + name, in: MusicKey(rawValue: 7), tempo: 60, given: true)?.item == nil)
        #expect(Question("degree:major11", in: MusicKey(rawValue: 7), tempo: 60, given: true)?.item == "degree:major11")
    }
}
