import Foundation
import Testing

/// Questions by ear and in Theory: each key in its turn, and the right answer counts from the moment that it is played.
@MainActor struct AnswerTests {
    init() { begin() }

    private func asker(_ subject: Subject, _ settings: Settings) -> (own: Asker, course: Course, statistics: Statistics) {
        let (reader, player, statistics, _) = session(subject, settings), own = Asker(player, statistics, reader.course)
        own.enter(); own.start(settings)
        return (own, reader.course, statistics)
    }

    /// By hand these questions, in these keys; without any all keys come.
    private func settings(_ items: [String], keys: [Int] = []) throws -> (subject: Subject, settings: Settings) {
        let isTheory = try #require(Quiz.kind(items[0])).isTheory, kind = items[0].prefix { $0 != ":" }, all = items.map { "\"\($0)\"" }.joined(separator: ",")
        let quiz = #"{"kinds":["\#(kind)"],"chosen":[\#(all)],"keys":\#(keys)}"#
        return (isTheory ? .theory : .notes, try Settings(saved: Data((isTheory ? #"{"autoTheory":false,"theory":\#(quiz)}"# : #"{"autoNotes":false,"asksNotes":false,"heard":\#(quiz)}"#).utf8)))
    }

    // MARK: Each key in its turn

    /// "i first tried the g major scale and it reasked it": major and minor come in turns, and each of them goes through all its keys before one comes again; with two keys chosen, with three and with all fifteen.
    @Test(arguments: [["scale:major", "scale:harmonic"], ["cadence:major:perfect", "cadence:minor:perfect"], ["numeral:major:V", "numeral:minor:V"], ["degree:major4", "degree:minor3"], ["chord::0", "chord:m:0"]], [[7, 8], [6, 7, 8], Array(0..<15)])
    func noKeyAgainBeforeAllHadTheirTurn(_ items: [String], _ keys: [Int]) async throws {
        // It failed once on a full Mac (1 January 2027) and in none of 204 runs since: when it fails again, it says all that the app wrote down.
        (Log.on, Log.lines) = (true, [])
        defer { (Log.on, Log.lines) = (false, []) }
        let (subject, settings) = try settings(items, keys: keys), (own, _, statistics) = asker(subject, settings)
        var asked: [String: [MusicKey]] = [:]
        for _ in 0..<(2 * items.count * keys.count) {
            await go(20) { own.takesAnswer }
            let question = try #require(own.question)
            asked[question.item, default: []].append(question.key)
            await own.answer(statistics)
        }
        for item in items {
            let all = try #require(asked[item])
            #expect(all.count == 2 * keys.count)
            #expect(Set(all.prefix(keys.count)).count == keys.count, "\(item): \(all.map(\.name))\n\(Log.lines.joined(separator: "\n"))")
            #expect(Set(all.suffix(keys.count)).count == keys.count, "\(item), the second time: \(all.map(\.name))\n\(Log.lines.joined(separator: "\n"))")
        }
        own.stop()
    }

    /// The same in a check-up, where it was met: whatever is asked of one kind comes in another key each time. The signatures and the names of keys are left out, as each of them is a key itself.
    @Test func inACheckUpEachTimeAnotherKey() async throws {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        // Of one kind alone it asks more than two questions.
        let (own, course, statistics) = asker(.theory, try Settings(saved: Data(#"{"theory":{"isTheory":true,"kinds":["numeral"],"limited":true}}"#.utf8)))
        var asked: [String: [MusicKey]] = [:], count = 0
        await go(20) { own.takesAnswer }
        try #require(course.isPlacing)
        while course.isPlacing, count < 60 {
            await go(20) { own.takesAnswer }
            let question = try #require(own.question)
            asked[question.kind.rawValue, default: []].append(question.key)
            await own.answer(statistics)
            count += 1
        }
        let all = asked.filter { !["name", "signature"].contains($0.key) }
        #expect(all.values.contains { $0.count > 2 }, "\(all.mapValues(\.count))")
        for (kind, keys) in all { #expect(Set(keys).count == keys.count, "\(kind): \(keys.map(\.name))") }
        own.stop()
    }

    // MARK: What sounds after it

    /// "Play the answer": what was heard in one key and played in another sounds once more in the one in which it was played; switched off, as it is at first, nothing of it sounds.
    @Test(arguments: [true, false]) func aMovedAnswerSoundsWhereItWasPlayed(_ plays: Bool) async throws {
        let item = try #require(Settings().shifted.items(.row).first), settings = try Settings(saved: Data(#"{"autoShift":false,"shifted":{"kinds":["row"],"chosen":["\#(item)"],"repeats":\#(plays)}}"#.utf8))
        let (reader, player, statistics, _) = session(.shift, settings), own = Asker(player, statistics, reader.course)
        own.enter(); own.start(settings)
        await go(20) { own.takesAnswer }
        let question = try #require(own.question), before = player.performed.count, played = question.answer.joined().map(\.key)
        for moment in question.moments {
            moment.forEach { own.key($0, true) }
            await go(0.2)
            moment.forEach { own.key($0, false) }
        }
        #expect(own.phase == .shown && own.score.right == 1)
        await go(settings.shifted.spacing + 0.1)
        let after = player.performed.dropFirst(before).first?.notes.map(\.key) ?? []
        #expect(Set(played).isSubset(of: after) == plays, "played in \(question.key.name): \(after)")
        own.stop()
    }

    /// A whole tune chosen by hand, which Automatic practice has not reached yet: built up and played right once it comes from memory from then on. It was heard again each time.
    @Test(.enabled(if: LeadBook.isThere), arguments: [Subject.byEar, .shift]) func aTuneChosenByHandComesFromMemoryOnceItWasRight(_ subject: Subject) throws {
        let course = Course(subject, Settings(), scratch.appending(path: UUID().uuidString)), item = try #require(course.path.last { Quiz.isWhole($0) && course[$0].stage == .waiting })
        course.answer(whole: item, right: false, isAlone: true)
        #expect(!course.isBuilt(item))
        course.answer(whole: item, right: true, isAlone: true)
        #expect(course.isBuilt(item))
    }

    // MARK: Counted as it is played

    nonisolated private static let items = ["interval:u7", "chord:m:0", "degree:major4", "scale:major", "cadence:major:perfect", "numeral:major:V", "place:major4"]

    /// "it doesn't actually intake the correct answer unless you lift your fingers off for a couple seconds and wait": after a mistake the right answer counts at once, a moment later, and while the question sounds again.
    @Test(arguments: items, [0, 0.3, 1.1]) func rightAfterAMistake(_ item: String, _ wait: Double) async throws {
        let (subject, settings) = try settings([item]), (own, _, _) = asker(subject, settings)
        await go(20) { own.takesAnswer }
        let moments = try #require(own.question).moments, wrong = moments[0].dropLast() + [moments[0].last! + 1]
        wrong.forEach { own.key($0, true) }
        #expect(own.incorrect)
        wrong.forEach { own.key($0, false) }
        await go(wait)
        for moment in moments {
            moment.forEach { own.key($0, true) }
            await go(0.1)
            moment.forEach { own.key($0, false) }
        }
        #expect(own.phase == .shown && !own.incorrect)
        #expect((own.score.right, own.score.answers) == (0, 1))
        own.stop()
    }

    /// The finger that slipped need not come up first.
    @Test(arguments: items) func withTheWrongKeyStillDown(_ item: String) async throws {
        let (subject, settings) = try settings([item]), (own, _, _) = asker(subject, settings)
        await go(20) { own.takesAnswer }
        let moments = try #require(own.question).moments, slip = moments[0].last! + 1
        (moments[0].dropLast() + [slip]).forEach { own.key($0, true) }
        #expect(own.incorrect)
        own.key(moments[0].last!, true)
        own.key(slip, false)
        await go(0.4)
        moments[0].forEach { own.key($0, false) }
        for moment in moments.dropFirst() {
            moment.forEach { own.key($0, true) }
            await go(0.1)
            moment.forEach { own.key($0, false) }
        }
        #expect(own.phase == .shown && !own.incorrect)
        own.stop()
    }

    /// All of a tune in one's own way, and the third of its four phrases is missing: that one is asked for next, by itself. So with the app's verdict alone, and after the player's own.
    @Test(.enabled(if: LeadBook.isThere, "this copy of the app has no tunes"), arguments: [false, true]) func thePhraseThatWasLostComesNext(_ asks: Bool) async throws {
        let c = MusicKey(rawValue: 7), item = try #require(Settings().byEar.path.first { item in
            guard item.hasPrefix("whole:"), let tune = LeadBook.shared.named[Quiz.rest(item)], !tune.minor, let whole = WholeTune(tune, in: c) else { return false }
            return whole.walk(.whole).count { $0.phrases.count == 1 } == 4 && whole.walk(.whole).last?.phrases == 0..<4
        })
        var settings = try Settings(saved: Data(#"{"verdictEverywhere":\#(asks),"autoByEar":false,"byEar":{"chosen":["\#(item)"],"keys":[7],"begins":{"whole":"All of it"}}}"#.utf8))
        settings.byEar.kinds = [.whole]
        let (own, _, _) = asker(.byEar, settings)
        await go(120) { own.takesAnswer }
        let want = try #require(own.question?.want)
        try #require(want.phrases.count == 4 && own.question?.part?.phrases == 0..<4)
        for note in want.line where note.at < want.phrases[2] {
            own.key(note.key, true)
            await go(0.05)
            own.key(note.key, false)
            await go(0.2)
        }
        if asks {
            await go(30) { own.verdict.isOpen }
            own.verdict.act(.no)
            own.verdict.act(.goOn)
        }
        await go(60) { own.question?.part?.phrases != 0..<4 }
        #expect(own.question?.part?.phrases == 2..<3)
        own.stop()
    }

    /// The same for notes by themselves, one or several: the right ones count wherever they begin after the wrong one.
    @Test(arguments: [1, 2, 3], [0, 0.3, 1.1]) func rightNotesAfterAWrongOne(_ count: Int, _ wait: Double) async throws {
        let settings = try Settings(saved: Data(#"{"autoNotes":false,"asksNotes":true,"count":\#(count)}"#.utf8)), (reader, player, statistics, _) = session(.notes, settings), own = Trainer(player, statistics, reader.course)
        own.enter(); own.start(settings)
        await go(20) { own.takesAnswer }
        let asked = own.question
        try #require(asked.count == count)
        own.key(asked[0] + 1, true); own.key(asked[0] + 1, false)
        await go(wait)
        for key in asked { own.key(key, true); own.key(key, false) }
        #expect(own.phase == .shown && !own.incorrect && own.question == asked, "\(own.played)")
        #expect((own.score.right, own.score.answers) == (0, 1))
        own.stop()
    }

    /// The sign still says "Listen" while the last note rings: whoever knows it already answers, and it counts.
    @Test(arguments: [1, 2, 3]) func notesWhileTheLastOneRings(_ count: Int) async throws {
        let settings = try Settings(saved: Data(#"{"autoNotes":false,"asksNotes":true,"count":\#(count),"duration":2}"#.utf8)), (reader, player, statistics, _) = session(.notes, settings), own = Trainer(player, statistics, reader.course)
        own.enter(); own.start(settings)
        await go(20) { !player.played.isEmpty }
        await go(player.times(count, duration: 2, spacing: settings.spacing).lastStart + 0.2)
        #expect(own.turn == .listen)
        for key in own.question { own.key(key, true); own.key(key, false) }
        #expect(own.phase == .shown)
        // It is counted once the picture stands.
        await go(0.06)
        #expect((own.score.right, own.score.answers) == (1, 1))
        #expect(own.strays == 0)
        own.stop()
    }

    @Test(arguments: ["interval:u7", "chord:m:0", "degree:major4"]) func aQuestionWhileItsLastNoteRings(_ item: String) async throws {
        let (subject, settings) = try settings([item]), (own, _, _) = asker(subject, settings)
        await go(20) { own.question != nil && !own.takesAnswer && own.turn == .listen }
        let question = try #require(own.question)
        await go(question.last + 0.2)
        for moment in question.moments {
            moment.forEach { own.key($0, true) }
            await go(0.1)
            moment.forEach { own.key($0, false) }
        }
        #expect(own.phase == .shown)
        // It is counted once the picture stands.
        await go(0.06)
        #expect((own.score.right, own.score.answers) == (1, 1))
        #expect(own.strays == 0)
        own.stop()
    }
}
