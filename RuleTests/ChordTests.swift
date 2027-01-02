import Foundation
import Testing

/// Chord notation: which chord is asked and how it is written, when it is right, what stands there after it, and how new chords come in.
@MainActor struct ChordTests {
    let home = scratch.appending(path: UUID().uuidString), player = Player()
    init() { begin() }

    private func trainer(_ settings: Settings, _ statistics: Statistics? = nil) -> (own: ChordTrainer, statistics: Statistics) {
        let statistics = statistics ?? Statistics(home.appending(path: "statistics"))
        return (ChordTrainer(player, statistics, Course(.chords, settings, home.appending(path: "course"))), statistics)
    }
    private func byHand(_ settings: String = "{}") throws -> Settings {
        var settings = try Settings(saved: Data(settings.utf8)); settings.autoChords = false
        return settings
    }
    /// The next chord that is asked, by its id.
    private func next(_ own: ChordTrainer) async throws -> String {
        await go(20) { own.takesAnswer }
        return try #require(own.chord).id
    }

    /// Every chord that is ticked comes, however rare it is, and nothing else; without that choice the most frequent ones.
    @Test(arguments: [([ChordType.allCases.last!], Array(0..<12)), ([ChordType(rawValue: "13♯11")!], [6]), (ChordType.allCases, Array(0..<12))]) func tickedChords(_ types: [ChordType], _ roots: [Int]) {
        var settings = Settings(); (settings.autoChords, settings.autoChosen, settings.autoFrequent, settings.chords, settings.roots) = (true, true, 5, Set(types), Set(roots))
        let path = Course(.chords, settings, scratch.appending(path: UUID().uuidString)).path, missing = types.flatMap { type in roots.map { Chord(root: $0, type: type).id } }.filter { !path.contains($0) }
        let others = path.filter { id in Chord(id: id).map { types.contains($0.type) && roots.contains($0.root) } != true }
        #expect(missing.isEmpty && others.isEmpty && Set(path).count == path.count, "missing \(missing.prefix(5)), others \(others.prefix(5))")
        settings.autoChosen = false
        #expect(Course(.chords, settings, scratch.appending(path: UUID().uuidString)).path.count == 5)
    }

    /// Usually the notes stand there after the right answer alone, and nothing sounds.
    @Test func onlyTheRightAnswerShowsTheNotes() async throws {
        let settings = try byHand(), (own, statistics) = trainer(settings), sounds = Sounds()
        #expect(!settings.chordShowAnswer && !settings.chordRepeat)
        own.enter(); own.start(settings)
        let chord = try await next(own)
        await own.answer(statistics, right: false)
        #expect(own.correct == false && own.answer.isEmpty && own.chord?.id == chord)
        #expect((own.score.right, own.score.answers) == (0, 1))
        await own.answer(statistics)
        #expect(own.correct == true && !own.answer.isEmpty)
        #expect((own.score.right, own.score.answers) == (0, 1))
        #expect(try await next(own) != chord)
        #expect(own.answer.isEmpty && sounds.all.isEmpty)
        own.stop()
    }

    /// On from a wrong answer, and the page left in the same moment: no other chord is asked.
    @Test func leftAsItGoesOnNoChordIsAsked() async throws {
        let settings = try byHand(#"{"verdictEverywhere":true,"chordShowAnswer":true}"#), own = trainer(settings).own
        own.enter(); own.start(settings)
        let chord = try await next(own)
        for key in [60, 61, 62] { own.key(key, true) }
        for key in [60, 61, 62] { own.key(key, false) }
        own.verdict.act(.right)
        try #require(own.verdict.stage == .told && own.correct == false && !own.answer.isEmpty)
        own.verdict.act(.middle)
        own.stop()
        await go(20)
        #expect(!own.takesAnswer && (own.chord == nil || own.chord?.id == chord))
    }

    /// "Show answer when incorrect": the notes stand there and sound, and another chord comes without the right keys.
    @Test func aWrongAnswerCanShowTheRightOne() async throws {
        var settings = try byHand(); settings.chordShowAnswer = true
        let (own, statistics) = trainer(settings), sounds = Sounds()
        own.enter(); own.start(settings)
        let chord = try await next(own), notes = try #require(own.chord).notes.map(\.key)
        await own.answer(statistics, right: false)
        #expect(own.correct == false && own.answer.map(\.key) == notes)
        #expect(try await next(own) != chord)
        #expect(own.answer.isEmpty && own.correct == nil && sounds.all == [notes])
        own.stop()
    }

    /// It happened four times in 158 chords: the chord that stood there was played as the next one came, and was counted as a wrong answer to that one. It waits until the keys are up, and a key that comes too soon for an answer is none.
    @Test func theShownChordIsNoAnswerToTheNextOne() async throws {
        var settings = try byHand(); settings.chordShowAnswer = true
        let (own, statistics) = trainer(settings)
        own.enter(); own.start(settings)
        let chord = try await next(own), notes = try #require(own.chord).notes.map(\.key)
        await own.answer(statistics, right: false)
        for key in notes { own.key(key, true) }
        await go(20)
        #expect(own.chord?.id == chord && !own.takesAnswer, "the keys are still down")
        for key in notes { own.key(key, false) }
        #expect(try await next(own) != chord)
        await go(0.15)
        // No chord has these.
        for key in [60, 61, 62] { own.key(key, true) }
        await go(0.5)
        for key in [60, 61, 62] { own.key(key, false) }
        #expect(own.takesAnswer && own.correct == nil && own.score.answers == 1)
        await own.answer(statistics)
        #expect((own.score.right, own.score.answers) == (1, 2))
        own.stop()
    }

    /// "Play the answer": the right chord sounds as it was played, and only then the next one comes.
    @Test func theRightAnswerCanSound() async throws {
        var settings = try byHand(); settings.chordRepeat = true
        let (own, statistics) = trainer(settings), sounds = Sounds()
        own.enter(); own.start(settings)
        let chord = try await next(own), notes = try #require(own.chord).notes.map(\.key)
        await own.answer(statistics)
        await go(settings.chordSpacing + settings.chordDuration)
        #expect(own.correct == true && own.chord?.id == chord && sounds.all == [notes])
        #expect(try await next(own) != chord)
        own.stop()
        // As they were chosen, after the app was opened again.
        let kept = try Settings(saved: JSONEncoder().encode(settings))
        #expect(kept.chordRepeat && !kept.chordShowAnswer && !kept.autoChords)
    }

    /// Keys are judged only while a chord is asked: under another page nothing is counted.
    @Test func whileItIsHeldNoKeyCounts() async throws {
        let settings = try byHand(), (own, statistics) = trainer(settings)
        own.enter(); own.start(settings)
        await own.answer(statistics, right: false)
        own.stop()
        let before = statistics.session(.chords)
        for note in 60..<72 { own.key(note, true); own.key(note, false) }
        await go(4)
        #expect(own.score.answers == 1 && statistics.session(.chords) == before)
    }

    /// With the player's own verdict first: the right chord, which sounds for four seconds, is heard to its end.
    @Test func afterTheVerdictTheRightAnswerSoundsToItsEnd() async throws {
        let settings = try byHand(#"{"verdictEverywhere":true,"chordRepeat":true,"chordDuration":4}"#), own = trainer(settings).own, sounds = Sounds()
        own.enter(); own.start(settings)
        let chord = try await next(own), notes = try #require(own.chord).notes.map(\.key)
        for key in notes { own.key(key, true) }
        for key in notes { own.key(key, false) }
        own.verdict.act(.right)
        try #require(own.correct == true && sounds.all == [notes])
        await go(3.9)
        #expect(own.correct == true && own.chord?.id == chord)
        #expect(try await next(own) != chord)
        own.stop()
    }
    /// And after a wrong one the next chord comes as soon as the player goes on, though the right one still sounds.
    @Test func afterTheVerdictAWrongAnswerWaitsForThePlayerAlone() async throws {
        let settings = try byHand(#"{"verdictEverywhere":true,"chordShowAnswer":true,"chordDuration":4}"#), own = trainer(settings).own
        own.enter(); own.start(settings)
        let chord = try await next(own)
        for key in [60, 61, 62] { own.key(key, true) }
        for key in [60, 61, 62] { own.key(key, false) }
        own.verdict.act(.right)
        await go(1)
        #expect(own.verdict.stage == .told && own.correct == false && own.chord?.id == chord)
        own.verdict.act(.middle)
        await go(1) { own.takesAnswer }
        #expect(own.takesAnswer && own.chord?.id != chord)
        own.stop()
    }

    /// The errors of the session and of all time: the first answer to each chord, by its name; after a new start the session is empty, and all time is not.
    @Test func errorsOfTheSessionAndOfAllTime() async throws {
        let settings = try byHand(), (own, statistics) = trainer(settings)
        own.enter(); own.start(settings)
        var asked: [String: Int] = [:]
        for number in 0..<6 {
            asked[try await next(own), default: 0] += 1
            await own.answer(statistics, right: false)
            await own.answer(statistics)
            let session = statistics.session(.chords)
            #expect(session.mapValues(\.count) == asked && session.values.allSatisfy { $0.points == 0 })
            if number == 0 { #expect(Subject.chords.ranked(session).map { "\($0.name): \(Int($0.tally.errors)) of \($0.tally.count) wrong" } == ["\(Chord(id: asked.keys.first!)!.symbol): 1 of 1 wrong"]) }
        }
        #expect((own.score.right, own.score.answers) == (0, 6))
        own.stop(); statistics.flush(); own.course.flush()
        let (again, later) = trainer(settings, Statistics(home.appending(path: "statistics")))
        again.enter(); again.start(settings)
        #expect(later.session(.chords).isEmpty && again.score.answers == 0)
        #expect(later.allTime(.chords).mapValues(\.count) == asked)
        again.stop()
    }

    /// The most frequent chords, as many as are set, and none twice in a row.
    @Test(arguments: [(5, ["G", "C", "D", "F", "A"]), (6, ["G", "C", "D", "F", "A", "Am"])]) func theMostFrequentChords(_ count: Int, _ names: [String]) async throws {
        var settings = try byHand(); (settings.byFrequency, settings.frequentCount) = (true, count)
        let (own, statistics) = trainer(settings)
        #expect(settings.frequent.prefix(count).compactMap { Chord(id: $0.id)?.symbol } == names)
        own.enter(); own.start(settings)
        var asked: [String] = []
        for _ in 0..<60 {
            let id = try await next(own)
            asked.append(try #require(Chord(id: id)).symbol)
            await own.answer(statistics)
        }
        #expect(Set(asked) == Set(names))
        #expect(!zip(asked, asked.dropFirst()).contains { $0 == $1 })
        own.stop()
        let kept = try Settings(saved: JSONEncoder().encode(settings))
        #expect(kept.byFrequency && kept.frequentCount == count)
    }

    /// Only what is chosen is asked; where nothing is chosen, nothing is, until something is chosen again.
    @Test func onlyWhatIsChosen() async throws {
        var settings = try byHand(#"{"byFrequency":false,"inversions":false,"otherBass":false,"roots":[0],"chords":["m9"]}"#)
        let (own, statistics) = trainer(settings)
        own.enter(); own.start(settings)
        for _ in 0..<5 {
            let id = try await next(own)
            #expect(id == "0:m9")
            await own.answer(statistics)
        }
        #expect((own.score.right, own.score.answers) == (5, 5))
        _ = try await next(own)
        settings.chords = []
        own.adopt(settings)
        #expect(own.chord == nil && own.gone != nil)
        settings.chords = [try #require(ChordType(rawValue: ""))]
        own.stop(); own.adopt(settings); own.start(settings)
        #expect(try await next(own) == "0:")
        own.stop(); own.enter()
        #expect(own.score.answers == 0)
    }

    /// Another way of writing it: never the usual one where 100 of 100 are other ones, and the usual one belongs to the answer.
    @Test func anotherWayOfWriting() async throws {
        let settings = try byHand(#"{"byFrequency":false,"roots":[0],"chords":["maj7"],"otherWritings":100,"inversions":false,"otherBass":false}"#), (own, statistics) = trainer(settings)
        own.enter(); own.start(settings)
        var seen: Set<String> = []
        for _ in 0..<60 {
            _ = try await next(own)
            seen.insert(own.symbol)
            await own.answer(statistics)
            #expect(own.correct == true)
        }
        #expect(!seen.isDisjoint(with: ["CΔ", "CΔ7", "CM7", "Cma7"]))
        #expect(seen.allSatisfy { $0.hasPrefix("C") || $0.hasPrefix("B♯") }, "\(seen)")
        #expect(Chord(id: "0:maj7")?.symbol == "Cmaj7")
        own.stop()
    }

    /// C/E and Am/G with another note at the bottom: that is said, and it is no right answer; as written it is one.
    @Test func theLowestNoteBelongsToTheChord() async throws {
        let settings = try Settings(saved: Data(#"{"chordOrder":["0:|4","9:m|10"],"otherWritings":0,"chordHelp":false,"chordRule":{"few":4,"start":4,"most":4}}"#.utf8)), (own, statistics) = trainer(settings)
        own.enter(); own.start(settings)
        var seen: Set<String> = []
        for _ in 0..<30 where seen.count < 2 {
            let id = try await next(own), chord = try #require(own.chord)
            if let bass = chord.bass {
                seen.insert(own.symbol)
                // The same keys, the lowest one an octave higher.
                let keys = chord.notes.map(\.key).sorted(), low = keys[0] % 12, turned = keys.dropFirst().filter { $0 % 12 != low } + [keys.last! + (low - keys.last! % 12 + 12) % 12]
                #expect(low == (chord.root + bass) % 12)
                turned.forEach { own.key($0, true) }
                await go(0.4)
                #expect(own.isTurned && own.correct == false && own.chord?.id == id, "\(own.symbol)")
                turned.forEach { own.key($0, false) }
                let before = own.score
                await own.answer(statistics)
                #expect(own.correct == true && !own.isTurned && own.score.answers == before.answers && own.score.right == before.right)
            } else { await own.answer(statistics) }
        }
        #expect(seen == ["C/E", "Am/G"])
        own.stop()
    }

    /// Once a chord is firm, a way of writing that was never asked is said to be new: once.
    @Test func aNewWayOfWritingIsNewOnce() async throws {
        let settings = try Settings(saved: Data(#"{"autoFrequent":2,"otherWritings":100,"chordRule":{"firm":1}}"#.utf8)), (own, statistics) = trainer(settings)
        own.enter(); own.start(settings)
        var new: [String] = []
        for _ in 0..<80 {
            _ = try await next(own)
            if let writing = own.newWriting {
                new.append(writing)
                #expect(!own.isNew && own.help.isEmpty)
            }
            await own.answer(statistics)
        }
        #expect(!new.isEmpty && Set(new).count == new.count, "\(new)")
        own.stop()
    }

    /// Put before all that has not come in yet, B♭7♯9 is the next one.
    @Test func anOrderOfOnesOwn() async throws {
        var settings = Settings()
        let course = Course(.chords, settings, home.appending(path: "course"))
        course.begin()
        let item = try #require(course.path.first { course.name($0) == "B♭7♯9" })
        #expect(course.upcoming != item)
        var path = course.path.filter { $0 != item }
        path.insert(item, at: try #require(path.firstIndex { course[$0].stage == .waiting }))
        settings.chordOrder = path
        course.adopt(settings)
        #expect(course.upcoming == item)
        #expect(course.learning.map(course.name) == ["G", "C"])
    }

    /// A new chord asks first; its notes come after five seconds without an answer, and what is played from them does not count.
    @Test func aNewChordShowsItsNotesLater() async throws {
        let settings = Settings(), (own, statistics) = trainer(settings), course = own.course
        own.enter(); own.start(settings)
        #expect(course.standing == "0 of 2508" && course.learning.map(course.name) == ["G", "C"])
        let first = try await next(own)
        #expect(own.isNew && own.help.isEmpty)
        await go(4.9)
        #expect(own.help.isEmpty)
        await go(0.2)
        #expect(own.help.map(\.key) == own.chord?.notes.map(\.key))
        #expect(course.learning.allSatisfy { course[$0].steps == 0 } && own.score.answers == 0)
        await own.answer(statistics)
        #expect(own.correct == true && own.score.answers == 0 && course[first].steps == 0)
        own.stop(); own.enter(); own.start(settings)
        // The other one, answered wrong: its notes come at once, and that counts as wrong.
        #expect(try await next(own) != first)
        await own.answer(statistics, right: false)
        #expect(own.correct == false && !own.help.isEmpty)
        await own.answer(statistics)
        #expect(own.correct == true)
        #expect((own.score.right, own.score.answers) == (0, 1))
        own.stop()
    }

    /// Right answers bring more chords in, and none is known on the first day.
    @Test func moreChordsComeIn() async throws {
        let settings = Settings(), (own, statistics) = trainer(settings), course = own.course
        own.enter(); own.start(settings)
        for _ in 0..<60 { await own.answer(statistics) }
        #expect((own.score.right, own.score.answers) == (60, 60))
        #expect(course.standing == "0 of 2508")
        #expect(course.learning.map(course.name) != ["G", "C"] && course.path.filter { course[$0].stage != .waiting }.count > 2)
        own.stop()
    }

    /// By a rule of one's own, two right in a row and none of them on another day, chords are known on the first day.
    @Test func knownOnTheFirstDay() async throws {
        var settings = Settings(); (settings.chordRule.known, settings.chordRule.nextDay) = (2, false)
        let (own, statistics) = trainer(settings), course = own.course
        own.enter(); own.start(settings)
        for _ in 0..<60 { await own.answer(statistics) }
        #expect(course.path.filter { course[$0].stage == .known }.count > 1 && course.learning.allSatisfy { course.needed($0) == 2 })
        own.stop()
    }
}
