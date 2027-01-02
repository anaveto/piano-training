import Foundation
import Testing

/// Single notes and rows of them by ear: what is asked, what stands there after an answer, and how new notes come in.
@MainActor struct NotesTests {
    let statistics = Statistics(scratch.appending(path: UUID().uuidString)), folder = scratch.appending(path: UUID().uuidString), player = Player()
    init() { begin() }

    private func byHand(_ change: (inout Settings) -> Void = { _ in }) -> (trainer: Trainer, settings: Settings) {
        var settings = Settings(); settings.autoNotes = false
        change(&settings)
        return (Trainer(player, statistics, Course(.notes, settings, folder)), settings)
    }

    /// By hand it is one note from C4 to B4 as long as nothing else is chosen, and never the same twice in a row.
    @Test func oneNoteOfTheFirstOctave() async {
        let (trainer, settings) = byHand()
        #expect(settings.notes == Array(60...71) && settings.count == 1)
        trainer.enter(); trainer.start(settings)
        var asked: [Int] = []
        for _ in 0..<40 {
            await go(10) { trainer.takesAnswer }
            #expect(trainer.question.count == 1)
            asked += trainer.question
            await trainer.answer(statistics)
        }
        #expect(Set(asked).isSubset(of: settings.notes) && Set(asked).count > 6)
        #expect(!zip(asked, asked.dropFirst()).contains { $0 == $1 })
        #expect((trainer.score.right, trainer.score.answers) == (40, 40))
        trainer.stop()
    }

    /// The right answer stands there and sounds once more; then the page is empty again for the next question.
    @Test func theAnswerStandsThereUntilTheNextQuestion() async throws {
        let (trainer, settings) = byHand { $0.repeatCorrect = true }
        trainer.enter(); trainer.start(settings)
        await trainer.answer(statistics, right: false)
        #expect(trainer.incorrect && trainer.phase == .answering)
        let question = trainer.question, sounds = Sounds()
        trainer.key(question[0], true); trainer.key(question[0], false)
        #expect(trainer.phase == .shown && trainer.question == question && !trainer.incorrect)
        await go(settings.spacing + settings.duration)
        #expect(trainer.phase == .shown && sounds.all == [question])
        await go(5) { trainer.takesAnswer }
        #expect(trainer.question != question && !trainer.incorrect && trainer.played.isEmpty)
        #expect(sounds.all == [question, trainer.question])
        trainer.stop()
    }

    /// Two notes at once, several times in a row: the first time the lowest one stands there, and the first two times they sound twice.
    @Test(arguments: [(0, true, true), (1, false, true), (2, false, false)]) func pairsAreHelpedAtFirst(_ right: Int, _ given: Bool, _ twice: Bool) {
        let course = Course(.notes, Settings(), folder)
        var state = Course.Item()
        (state.stage, state.steps) = (.learning, right)
        course.set("p:third:2", state)
        let row = course.question("p:third:2", after: [])
        #expect(row.isGiven == given && row.isTwice == twice)
    }

    /// Without silence after the notes and without a pause the answer does not stand there: the next question comes as the key goes up.
    @Test func withoutAPauseTheNextOneComesAtOnce() async throws {
        let (trainer, settings) = byHand { ($0.spacing, $0.repeatCorrect, $0.nextAfter) = (0, false, 0) }
        trainer.enter(); trainer.start(settings)
        await go(5) { trainer.takesAnswer }
        let question = trainer.question
        trainer.key(question[0], true); trainer.key(question[0], false)
        await go(0.01)
        #expect(trainer.question != question && trainer.phase != .shown)
        trainer.stop()
    }

    /// Heard again it is the same question, and that is no answer.
    @Test func playAgainIsNoAnswer() async {
        let (trainer, settings) = byHand()
        trainer.enter(); trainer.start(settings)
        await go(5) { trainer.takesAnswer }
        let question = trainer.question, sounds = Sounds()
        trainer.replay()
        #expect(sounds.all == [question] && trainer.question == question && trainer.takesAnswer)
        #expect(trainer.score.answers == 0)
        await trainer.answer(statistics)
        #expect((trainer.score.right, trainer.score.answers) == (1, 1))
        trainer.stop()
    }

    /// Another range keeps the count; entered again the training counts anew.
    @Test func theCountStaysUntilTheTrainingIsLeft() async {
        var (trainer, settings) = byHand()
        trainer.enter(); trainer.start(settings)
        await trainer.answer(statistics, right: false)
        settings.high = 72
        trainer.adopt(settings)
        #expect((trainer.score.right, trainer.score.answers) == (0, 1))
        #expect(statistics.session(.notes).values.map(\.count) == [1])
        trainer.stop(); trainer.enter(); trainer.start(settings)
        #expect(trainer.score.answers == 0 && statistics.session(.notes).isEmpty)
        #expect(statistics.allTime(.notes).values.map(\.errors) == [1])
        trainer.stop()
    }

    /// Two notes in place of one while a question stands open: the next one is a row of two, played back in time.
    @Test func twoNotesInPlaceOfOne() async throws {
        var settings = Settings(); settings.autoNotes = false
        let trainer = EarTrainer(player, statistics, Course(.notes, settings, folder))
        trainer.enter(); trainer.start(settings)
        await trainer.answer(statistics)
        #expect(trainer.part == .notes && trainer.score.right == 1)
        await go(5) { trainer.takesAnswer }
        settings.count = 2
        trainer.adopt(settings)
        await go(5) { trainer.takesAnswer }
        #expect(trainer.part == .rows)
        #expect(try #require(trainer.rows.passages.first).piece.notes.filter { $0.key > 0 }.count == 2)
        await trainer.answer(statistics)
        #expect((trainer.score.right, trainer.score.answers) == (2, 2))
        trainer.stop()
    }

    /// A new note is heard without its name; only when it was found the name comes, and none of it counts.
    @Test func aNewNoteIsHeardBeforeItIsNamed() async throws {
        let settings = try Settings(saved: Data(#"{"heard":{"limited":true,"kinds":[]}}"#.utf8)), course = Course(.notes, settings, folder), trainer = EarTrainer(player, statistics, course)
        trainer.enter(); trainer.start(settings)
        #expect(course.learning.map(course.name).sorted() == ["C4", "E4", "G4"])
        // From C4 to C5.
        #expect(course.standing == "0 of 13 notes")
        await go(5) { trainer.takesAnswer }
        let note = try #require(trainer.notes.question.first), own = trainer.notes
        #expect(trainer.part == .notes && [60, 64, 67].contains(note))
        #expect(own.isNew && !own.isNamed)
        trainer.key(61, true); trainer.key(61, false)
        #expect(own.incorrect && !own.isNamed && own.question == [note])
        await go(2)
        trainer.key(note, true); trainer.key(note, false)
        #expect(own.phase == .shown && own.isNamed)
        #expect(trainer.score.answers == 0 && course["\(note)"].steps == 0)
        await go(5) { trainer.takesAnswer }
        #expect(own.question != [note])
        trainer.stop()
    }

    /// Found by ear it sounds once more with its name, to its end: the next question waits for that.
    @Test(arguments: [0.5, 2]) func aNewNoteSoundsToItsEndWithItsName(_ duration: Double) async throws {
        let settings = try Settings(saved: Data(#"{"heard":{"limited":true,"kinds":[]},"spacing":0.5,"nextAfter":0,"duration":\#(duration)}"#.utf8)), trainer = EarTrainer(player, statistics, Course(.notes, settings, folder)), own = trainer.notes
        trainer.enter(); trainer.start(settings)
        await go(10) { trainer.takesAnswer }
        let note = try #require(own.question.first), sounds = Sounds()
        try #require(own.isNew)
        trainer.key(note, true); trainer.key(note, false)
        await go(0.5 + duration)
        #expect(own.question == [note] && own.isNamed && sounds.all == [[note]])
        await go(10) { trainer.takesAnswer }
        #expect(own.question != [note])
        trainer.stop()
    }

    /// Two notes an octave apart sound together. On 25 keys they are right in every octave, whichever of the two comes first.
    @Test(arguments: [[0, 12], [12, 0]], [-12, 0, 12]) func anOctaveInAnotherOctaveOnFewKeys(_ order: [Int], _ by: Int) async throws {
        var settings = Settings(); (settings.keyCount, settings.mostKeys) = (25, 88)
        let trainer = Trainer(player, statistics, Course(.notes, settings, folder))
        trainer.enter(); trainer.ask("p:octave:1", settings)
        await go(20) { trainer.takesAnswer }
        let low = try #require(trainer.question.min()), keys = order.map { low + $0 + by }
        try #require(trainer.question.sorted() == [low, low + 12])
        keys.forEach { trainer.key($0, true) }
        keys.forEach { trainer.key($0, false) }
        #expect(trainer.phase == .shown && !trainer.incorrect, "\(trainer.question), played \(trainer.played)")
        trainer.stop()
    }

    /// However many answers are right, no note is known on the first day; new ones come in all the time. On the next day one more right answer is enough.
    @Test func knownOnlyOnAnotherDay() async throws {
        let settings = try Settings(saved: Data(#"{"heard":{"limited":true,"kinds":[]}}"#.utf8)), course = Course(.notes, settings, folder), trainer = EarTrainer(player, statistics, course)
        trainer.enter(); trainer.start(settings)
        let first = course.learning
        for _ in 0..<150 { await trainer.answer(statistics) }
        #expect(trainer.score.answers > 100 && trainer.score.right == trainer.score.answers)
        #expect(course.items(.known).isEmpty)
        #expect(course.learning != first && !course.items(.waiting).isEmpty)
        trainer.stop(); course.flush()
        // The app is opened again, on the same day and on the next one.
        for (day, isKnown) in [(0, false), (1, true)] {
            let course = Course(.notes, settings, folder), today = course.today()
            course.today = { today + day }
            let trainer = EarTrainer(player, statistics, course)
            trainer.enter(); trainer.start(settings)
            for _ in 0..<40 { await trainer.answer(statistics) }
            #expect(course.items(.known).isEmpty != isKnown, "\(day) days later: \(course.standing)")
            trainer.stop(); course.flush()
        }
    }
}

/// The notes that Notes and Chord notation let sound from now on.
@MainActor final class Sounds {
    init() { Log.on = true; Log.lines = [] }
    deinit { Log.on = false }
    var all: [[Int]] {
        Log.lines.compactMap { line in
            guard let from = line.range(of: "sound ["), let to = line.range(of: "]", range: from.upperBound..<line.endIndex) else { return nil }
            return line[from.upperBound..<to.lowerBound].split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        }
    }
}
