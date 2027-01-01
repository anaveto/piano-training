import Foundation
import Testing

/// Keys, intervals, analysis: what is asked in words, on the staff and in passages of real pieces, and what is said once it is right.
@MainActor struct TheoryTests {
    let statistics = Statistics(scratch.appending(path: UUID().uuidString)), folder = scratch.appending(path: UUID().uuidString), player = Player()
    init() { begin() }

    private func trainer(_ item: String) throws -> (own: Asker, settings: Settings) {
        let settings = try Settings(saved: Data(#"{"autoTheory":false,"theory":{"isTheory":true,"kinds":["\#(item.prefix { $0 != ":" })"],"chosen":["\#(item)"],"spacing":2.5}}"#.utf8))
        return (Asker(player, statistics, Course(.theory, settings, folder)), settings)
    }
    private func fits(_ text: String?, _ pattern: String) throws -> Bool { try text?.wholeMatch(of: Regex("(?s)" + pattern)) != nil }

    /// Each is asked in its words, answered on the keys, and named at the end.
    @Test(arguments: [
        ("signature:tonic3", "Play the tonic of the major key", "A♭ major"),
        ("far:treble:17", "Play the note, treble clef", "A.?6"),
        ("far:bass:-11", "Play the note, bass clef", "C.?1"),
        ("clef:tenor:8", "Play the note, tenor clef", "E.?4"),
        ("staff:bass:2", "Play the note, bass clef", "B.?2"),
        ("name:F♯", "Play .*", "F♯"),
        ("cadence:minor:deceptive", "Play a deceptive cadence in .* minor", ".* – .*"),
        ("scale:dorian", "Play .* Dorian scale, up to the octave", "([A-G].? ?){8}"),
        ("figures:4–3", "Play the figured bass in .*", ".* – .*"),
        ("tune:3", "Find chords for the tune in .*", "“.*”(: .* – .*)?")])
    func askedAndAnswered(_ item: String, _ asks: String, _ says: String) async throws {
        guard !item.hasPrefix("tune") || LeadBook.isThere else { return }
        let (own, settings) = try trainer(item)
        own.enter(); own.start(settings)
        await go(20) { own.takesAnswer }
        #expect(own.question?.item == item)
        #expect(try fits(own.question?.asks, asks), "\(own.question?.asks ?? "nothing")")
        await own.answer(statistics)
        await go(1) { own.phase == .shown }
        #expect(own.phase == .shown && (own.score.right, own.score.answers) == (1, 1))
        #expect(try fits(own.question?.says, says), "\(own.question?.says ?? "nothing")")
        #expect(Quiz.kind(item)?.part == (item.hasPrefix("tune") ? .lead : .play))
        own.stop()
    }

    /// Wrong at first: it counts as wrong, the notes of the answer stand there from then on, and the right chord ends it.
    @Test func aChordWrongAtFirst() async throws {
        let (own, settings) = try trainer("numeral:major:V7/ii")
        own.enter(); own.start(settings)
        await go(20) { own.takesAnswer }
        #expect(try fits(own.question?.asks, "Play V7/ii in .* major") && !own.helps)
        await own.answer(statistics, right: false)
        #expect(own.incorrect && own.helps && (own.score.right, own.score.answers) == (0, 1))
        await own.answer(statistics)
        #expect(own.phase == .shown && (own.score.right, own.score.answers) == (0, 1))
        #expect(try fits(own.question?.says, "[A-G].?7"), "\(own.question?.says ?? "nothing")")
        #expect(statistics.session(.theory) == ["numeral:major:V7/ii": Tally(points: 0, count: 1)])
        own.stop()
    }

    /// Passages of real pieces: the music stands there, and is heard on "Play again"; what it was is said once it is right.
    @Test(.enabled(if: ExampleBook.isThere), arguments: [
        ("made:major:V7", "Which chord is coloured\\? The key is .* major", "V7 in .* major: .*7"),
        ("leads:major:V7/V", "Which chord comes next\\?", "V7/V leads to V in .* major: .*"),
        ("home:minor", "Which key is this in\\? Play its tonic", ".* minor"),
        ("ending:half", "How does it end where the notes are coloured\\?", "Half cadence in .*"),
        ("foreign:suspension", "The coloured note is not in its chord. What does it do\\?", "Suspension"),
        ("moved:major:V", "It begins in .* major. In which key does it end\\? Play the tonic", ".* major, the key of V")])
    func aPassageOfARealPiece(_ item: String, _ asks: String, _ says: String) async throws {
        let (own, settings) = try trainer(item)
        own.enter(); own.start(settings)
        await go(20) { own.takesAnswer }
        let question = try #require(own.question)
        #expect(question.item == item && question.example != nil)
        #expect(try fits(question.asks, asks), "\(question.asks ?? "nothing")")
        let heard = player.performed.count
        own.replay()
        #expect(player.performed.count == heard + 1 && own.takesAnswer && own.score.answers == 0)
        if item.hasPrefix("foreign") {
            // A choice is tapped.
            let right = try #require(question.choices.firstIndex { $0.hasPrefix("It is held over") })
            own.choose(right == 0 ? 1 : 0)
            #expect(own.incorrect && own.score.answers == 1)
            own.stop(); own.enter(); own.start(settings)
            await go(20) { own.takesAnswer }
            own.skip()
            await go(20) { own.takesAnswer }
            own.choose(try #require(own.question?.choices.firstIndex { $0.hasPrefix("It is held over") }))
        } else { await own.answer(statistics) }
        await go(1) { own.phase == .shown }
        #expect(own.phase == .shown && (own.score.right, own.score.answers) == (1, 1))
        #expect(try fits(own.question?.says, says), "\(own.question?.says ?? "nothing")")
        #expect(Quiz.kind(item)?.part == (item.hasPrefix("leads") ? .lead : .find))
        own.stop()
    }

    /// By itself a passage with something new is heard before it is answered, and only the first time; all other questions are read.
    @Test(.enabled(if: ExampleBook.isThere), arguments: [("leads:major:V7/V", 0, 1), ("leads:major:V7/V", 1, 0), ("numeral:major:V", 0, 0)]) func aNewPassageIsHeardFirst(_ item: String, _ steps: Int, _ heard: Int) async throws {
        let settings = try Settings(saved: Data(#"{"cursor":"Note by note","autoTheory":true,"theoryOrder":["\#(item)"],"theory":{"isTheory":true}}"#.utf8)), course = Course(.theory, settings, folder), own = Asker(player, statistics, course)
        for _ in 0..<steps { course.answer(heard: item, right: true, seconds: 1) }
        try #require(course.learning.contains(item) && course[item].steps == steps)
        own.enter(); own.ask(item, settings)
        await go(60) { own.takesAnswer }
        #expect(own.question?.item == item && player.performed.count == heard)
        own.stop()
    }
    /// A check-up asks what the player can do already: the passage is read, and the app plays nothing of it.
    @Test(.enabled(if: ExampleBook.isThere)) func inACheckUpAPassageIsRead() async throws {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        let item = "leads:major:V7/V", settings = try Settings(saved: Data(#"{"cursor":"Note by note","autoTheory":true,"theoryOrder":["\#(item)"],"theory":{"isTheory":true}}"#.utf8)), course = Course(.theory, settings, folder), own = Asker(player, statistics, course)
        own.enter()
        try #require(course.isPlacing)
        own.ask(item, settings)
        await go(60) { own.takesAnswer }
        #expect(own.question?.item == item && player.performed.isEmpty)
        own.stop()
    }
    /// By hand it is read, also where the automatic mode has only begun with it: it sounds on "Play again".
    @Test(.enabled(if: ExampleBook.isThere)) func byHandAPassageIsRead() async throws {
        let item = "leads:major:V7/V", settings = try Settings(saved: Data(#"{"cursor":"Note by note","autoTheory":false,"theoryOrder":["\#(item)"],"theory":{"isTheory":true,"kinds":["leads"],"chosen":["\#(item)"]}}"#.utf8))
        let course = Course(.theory, settings, folder), own = Asker(player, statistics, course)
        try #require(course.learning.contains(item))
        own.enter(); own.start(settings)
        await go(20) { own.takesAnswer }
        #expect(own.question?.item == item && own.question?.example != nil && player.performed.isEmpty)
        own.replay()
        #expect(player.performed.count == 1)
        own.stop()
    }

    /// A new chord by itself: its coloured notes are played first, which counts nowhere; then its name is asked for, and that counts.
    @Test(.enabled(if: ExampleBook.isThere)) func aNewChordIsMetFirst() async throws {
        let settings = try Settings(saved: Data(#"{"autoTheory":true,"theoryOrder":["made:major:V7"],"theory":{"isTheory":true,"spacing":3}}"#.utf8)), course = Course(.theory, settings, folder), own = Asker(player, statistics, course)
        let item = "made:major:V7"
        own.enter(); own.start(settings)
        #expect(course.learning.first == item)
        for _ in 0..<20 {
            await go(60) { own.takesAnswer }
            if own.question?.item == item { break }
            await own.answer(statistics)
        }
        #expect(own.isMet && own.question?.asks == "Play the coloured notes as one chord")
        let before = own.score, steps = course[item].steps
        await own.answer(statistics)
        await go(1) { own.phase == .shown }
        #expect(try own.phase == .shown && fits(own.question?.says, "V7 in .* major: .*7"))
        #expect(own.score.answers == before.answers && course[item].steps == steps && statistics.session(.theory)[item] == nil)
        for _ in 0..<20 {
            await go(60) { own.takesAnswer && (own.question?.item != item || !own.isMet) }
            if own.question?.item == item { break }
            await own.answer(statistics)
        }
        #expect(try !own.isMet && fits(own.question?.asks, "Which chord is coloured\\? The key is .* major"))
        let named = own.score
        await own.answer(statistics)
        await go(1) { own.phase == .shown }
        #expect(own.score.right == named.right + 1 && own.score.answers == named.answers + 1 && course[item].steps == steps + 1)
        own.stop()
    }

    /// By itself: what is new is asked without its answer, and what is right counts from the first question on.
    @Test func byItselfWithoutTheAnswer() async throws {
        let settings = Settings(), course = Course(.theory, settings, folder), own = Asker(player, statistics, course)
        own.enter(); own.start(settings)
        #expect(course.standing.hasPrefix("0 of "))
        await go(20) { own.takesAnswer }
        #expect(own.question?.asks == "Play D" && !own.isNamed && !own.helps)
        for number in 1...10 {
            await own.answer(statistics)
            await go(1) { own.phase == .shown }
            #expect((own.score.right, own.score.answers) == (number, number), "\(own.question?.asks ?? "nothing")")
        }
        #expect(course.standing.hasPrefix("0 of "))
        own.stop()
    }
}
