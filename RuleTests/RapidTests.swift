import Foundation
import Testing

/// "a short 5 minute rapid fire session where you just get quick questions at your level and your goal is to just answer instantly".
@MainActor struct RapidTests {
    init() { begin() }

    /// The page of the training with a player at the keys; the time goes by on the clock of the tests.
    @MainActor private final class Desk {
        let player = Player(), statistics = Statistics(scratch.appending(path: UUID().uuidString)), course: Course, trainer: RapidTrainer
        var settings: Settings

        init(_ change: (inout Settings) -> Void = { _ in }, in home: URL = scratch.appending(path: UUID().uuidString)) {
            var own = Settings()
            change(&own)
            (settings, course) = (own, Course(.rapid, own, home))
            trainer = RapidTrainer(player, statistics, course)
            trainer.adopt(own)
            trainer.enter()
        }

        var keys: [Int] { trainer.question.map(\.key) }
        var heard: [[Int]] { player.played }

        /// To the moment in which the first question sounds; `item`: which it is.
        func begin(_ item: String? = nil) async {
            if let item { course.wanted = item }
            trainer.start(settings)
            await go(10) { self.trainer.phase == .asking }
        }
        func next(_ item: String) { course.wanted = item }
        func down(_ keys: [Int]) { for key in keys { trainer.key(key, true) } }
        func up(_ keys: [Int]) { for key in keys { trainer.key(key, false) } }
        /// A key that is no answer to what is asked.
        var wrong: Int { (keys.min() ?? 60) + 1 }
        func strike(_ keys: [Int]) async {
            down(keys)
            await go(0.15)
            up(keys)
        }
        /// The keys are let go, and the pause before the next question is over.
        func lift(_ keys: [Int]) async {
            up(keys)
            await go(settings.rapid.nextAfter + 0.01)
        }
        /// The same of a whole answer, to the next question or the end of the round.
        func answer(_ keys: [Int]) async {
            await strike(keys)
            await go(5) { [.asking, .stopped].contains(self.trainer.phase) }
        }
        /// Missed twice, by time: the answer stands there.
        func missTwice() async { await go(10) { self.trainer.phase == .told } }
    }

    // MARK: What is asked

    /// "in the beginning, this is probably just C4D4E4F4G4 then as you master those you gradually add more white keys black keys more octaves eventually two note chords three note chords etc."
    @Test func theOrder() throws {
        let items = Rapid.items(on: .whole), notes = items.prefix(36).compactMap { Int($0) }
        #expect(Set(items.prefix(5)) == ["60", "62", "64", "65", "67"])
        #expect(Set(items[5..<8]) == ["69", "71", "72"])
        #expect(Set(items[8..<13]) == ["61", "63", "66", "68", "70"])
        #expect(notes.count == 36 && Set(notes) == Set(48...83))
        let chords = items.dropFirst(36).filter { Int($0) == nil }, counts = try chords.map { try #require(Rapid.notes($0, steps: 0, met: [], after: [], on: .whole)).count }
        #expect(items[36] == "interval:t12" && counts == counts.sorted() && Set(counts).isSuperset(of: [2, 3, 4, 5]), "\(counts)")
        // All 88 keys come once.
        #expect(Set(items.compactMap { Int($0) }) == Set(21...108) && Set(items).count == items.count)
    }

    @Test func itBeginsWithFiveNotes() async {
        let desk = Desk()
        await desk.begin()
        #expect(Set(desk.course.learning) == ["60", "62", "64", "65", "67"] && desk.trainer.phase == .asking)
    }

    /// Who knows what is asked gets new notes in the same round.
    @Test func whatIsMasteredMakesRoom() async {
        let desk = Desk()
        await desk.begin()
        for _ in 0..<60 {
            await go(0.4)
            await desk.answer(desk.keys)
        }
        let met = desk.course.path.filter { desk.course[$0].stage != .waiting }
        #expect(met.count > 8 && met == Array(desk.course.path.prefix(met.count)), "\(met)")
    }

    /// "target range is 80-90% correct by default as usual": somebody who knows a note the better the more often it came.
    @Test func itStaysInTheTarget() async {
        // Longer than the 400 questions.
        let desk = Desk { $0.rapid.minutes = 30 }
        var times: [Int: Int] = [:], right = 0, all = 0
        await desk.begin()
        for count in 0..<400 {
            let keys = desk.keys, met = keys.map { times[$0, default: 0] }.min() ?? 0
            for key in keys { times[key, default: 0] += 1 }
            let knows = Double.random(in: 0..<1) < 0.97 - 0.5 / Double(1 + met)
            if count >= 100 { (right, all) = (right + (knows ? 1 : 0), all + 1) }
            await go(0.4)
            if !knows {
                await desk.strike([desk.wrong])
                await go(0.5)
            }
            await desk.answer(keys)
        }
        let share = Double(right) / Double(all)
        #expect((0.78...0.93).contains(share), "\(share)")
    }

    /// A chord lies on white keys around C4 at first, later anywhere among the notes that were met; and it is written as it is read.
    @Test func whereAChordLies() throws {
        for _ in 0..<50 {
            let first = try #require(Rapid.notes("chord::0", steps: 0, met: Array(48...83), after: [60, 64, 67], on: .whole)).map(\.key)
            #expect(first == [65, 69, 72])
        }
        let later = try (0..<200).map { _ in try #require(Rapid.notes("chord::0", steps: 2, met: Array(48...83), after: [], on: .whole)) }
        #expect(Set(later.map { $0[0].key }).count > 20 && later.allSatisfy { $0[0].key >= 48 && $0[2].key <= 83 })
        // D♭, not C♯.
        #expect(later.filter { $0[0].key % 12 == 1 }.allSatisfy { $0.map(\.alter) == [-1, 0, -1] })
    }

    // MARK: How it goes

    /// "the duration of the question note should be short (default 0.1s) and the amount of time you have to answer should also be short (default 2s)".
    @Test func theDefaults() async {
        let desk = Desk()
        #expect((desk.settings.rapid.sound, desk.settings.rapid.answer, desk.settings.rapid.nextAfter, desk.settings.rapid.minutes) == (0.1, 2, 0.5, 5))
        await desk.begin()
        #expect(desk.player.lengths.last == 0.1)
    }

    /// "you just get quick questions": nothing else sounds or stands there before the first one.
    @Test func itBeginsWithAQuestion() async {
        let desk = Desk()
        desk.trainer.start(desk.settings)
        #expect(desk.trainer.staff.isEmpty && desk.trainer.prompt == " ")
        await go(desk.settings.firstWait + 0.01)
        #expect(desk.trainer.phase == .asking && desk.heard == [desk.keys] && desk.trainer.staff.isEmpty && desk.trainer.prompt == "Play the note")
    }

    /// "it should be half a second after you let go (adjustable. 0.5s default)".
    @Test(arguments: [0.5, 0, 0.1, 2]) func theNextOneComesSoLongAfterTheLifting(_ after: Double) async {
        let desk = Desk { $0.rapid.nextAfter = after }
        await desk.begin()
        let first = desk.keys
        await go(0.5)
        desk.down(first)
        #expect(desk.trainer.isCorrect == true && desk.heard.count == 1)
        await go(3)
        #expect(desk.heard.count == 1, "it waits while the key is held")
        desk.up(first)
        await go(max(0, after - 0.02))
        #expect(after == 0 || desk.heard.count == 1)
        await go(0.04)
        #expect(desk.heard.count == 2 && desk.keys != first && desk.trainer.phase == .asking && desk.trainer.staff.isEmpty)
        #expect(desk.trainer.score.right == 1 && desk.trainer.score.answers == 1)
    }

    /// The same after a second try and after the answer that was shown, for one note and for several.
    @Test(arguments: [("60", 1), ("60", 2), ("interval:t7", 1), ("interval:t7", 2), ("chord::0", 1), ("chord::0", 2)]) func halfASecondAfterEveryAnswer(_ item: String, _ misses: Int) async {
        let desk = Desk()
        await desk.begin(item)
        let asked = desk.keys
        await go(10) { desk.trainer.misses == misses && desk.trainer.phase != .missed }
        let count = desk.heard.count
        #expect(count == misses + 1 && desk.trainer.phase == (misses == 1 ? .asking : .told))
        await go(0.5)
        desk.down(asked)
        await go(0.3)
        desk.up(asked)
        await go(0.48)
        #expect(desk.heard.count == count && desk.trainer.phase == .resting && desk.trainer.staff.allSatisfy { $0.mark == .right })
        await go(0.03)
        #expect(desk.heard.count == count + 1 && desk.trainer.phase == .asking && desk.trainer.misses == 0)
    }

    /// A key that comes down in that pause is none of the next question: it is seen, and the question waits for it.
    @Test func aKeyInThePauseIsNoAnswer() async {
        let desk = Desk()
        await desk.begin()
        let asked = desk.keys, other = desk.wrong
        await go(0.5)
        await desk.strike(asked)
        await go(0.2)
        desk.down([other])
        #expect(desk.trainer.staff.map(\.mark) == [.right, .wrong])
        await go(1)
        #expect(desk.heard.count == 1)
        desk.up([other])
        await go(0.48)
        #expect(desk.heard.count == 1)
        await go(0.03)
        #expect(desk.heard.count == 2 && desk.trainer.misses == 0 && desk.trainer.score.right == 1 && desk.trainer.score.answers == 1)
    }

    /// "what you play should be shown instantly (red if wrong, green if correct)": with the key itself, in every try.
    @Test func whatIsPlayedStandsThereAtOnce() async {
        let desk = Desk()
        await desk.begin("chord::0")
        let asked = desk.keys, wrong = asked[1] + 1
        func marks() -> [Int: RapidTrainer.Mark] { Dictionary(uniqueKeysWithValues: desk.trainer.staff.map { ($0.note.key, $0.mark) }) }
        await go(0.5)
        desk.down([asked[0]])
        #expect(marks() == [asked[0]: .right])
        desk.down([wrong])
        #expect(marks() == [asked[0]: .right, wrong: .wrong])
        desk.up([asked[0], wrong])
        #expect(desk.heard.count == 2 && marks() == [asked[0]: .right, wrong: .wrong], "they stand there until the next key")
        await go(0.5)
        desk.down([asked[2]])
        #expect(marks() == [asked[2]: .right])
        // The second wrong one is seen before the answer takes its place.
        desk.down([wrong])
        #expect(marks() == [asked[2]: .right, wrong: .wrong])
        await go(0.28)
        #expect(desk.trainer.phase == .missed && marks() == [asked[2]: .right, wrong: .wrong])
        desk.up([asked[2], wrong])
        await go(0.04)
        #expect(desk.trainer.phase == .told && marks() == [asked[0]: .plain, asked[1]: .plain, asked[2]: .plain])
        desk.down([wrong])
        #expect(marks() == [asked[0]: .plain, asked[1]: .plain, asked[2]: .plain, wrong: .wrong])
        desk.down(asked)
        #expect(marks() == [asked[0]: .right, asked[1]: .right, asked[2]: .right])
    }

    /// "if you get the note wrong …, it gets replayed and you have another 2s to retry".
    @Test func aWrongNoteIsReplayed() async {
        let desk = Desk()
        await desk.begin()
        let asked = desk.keys
        await go(0.5)
        desk.down([desk.wrong])
        #expect(desk.trainer.isCorrect == false && desk.trainer.staff.map(\.mark) == [.wrong] && desk.trainer.canPass)
        await go(0.1)
        desk.up([desk.wrong])
        #expect(desk.heard == [asked, asked] && desk.trainer.prompt == "Once more" && desk.trainer.staff.map(\.mark) == [.wrong], "what was struck stands there until the next key")
        await go(2)
        #expect(desk.trainer.phase == .asking, "another two seconds after the sound")
        desk.down(asked)
        #expect(desk.trainer.isCorrect == true && desk.trainer.staff.map(\.note.key) == asked && desk.trainer.staff.map(\.mark) == [.right])
        await desk.lift(asked)
        #expect(desk.heard.count == 3 && desk.trainer.score.right == 0 && desk.trainer.score.answers == 1, "only the first answer counts")
    }

    /// The wrong key is held on: its sound is not waited for without an end.
    @Test func aWrongKeyThatIsHeld() async {
        let desk = Desk()
        await desk.begin()
        let asked = desk.keys, wrong = desk.wrong
        await go(0.5)
        desk.down([wrong])
        await go(0.31)
        #expect(desk.heard == [asked, asked])
        await go(0.5)
        desk.down(asked)
        await desk.lift(asked)
        #expect(desk.heard.count == 3 && desk.trainer.phase == .asking, "the key that is still down keeps nothing back")
    }

    /// "if … the time expires, it gets replayed"; "if it's wrong again, the answer is shown and played and then you play it yourself".
    @Test func theTimeExpiresTwice() async {
        let desk = Desk()
        await desk.begin()
        let asked = desk.keys
        await go(2.05)
        #expect(desk.heard.count == 1)
        await go(0.1)
        #expect(desk.heard == [asked, asked] && desk.trainer.phase == .asking)
        await go(2.1)
        #expect(desk.heard == [asked, asked, asked] && desk.trainer.phase == .told && desk.trainer.staff.map(\.note.key) == asked && desk.trainer.prompt == "Play this note")
        // A wrong key is none of its end.
        await go(1)
        await desk.strike([desk.wrong])
        #expect(desk.trainer.phase == .told && desk.trainer.staff.last?.mark == .wrong && desk.heard.count == 3)
        await go(1)
        desk.down(asked)
        #expect(desk.heard.count == 3)
        await desk.lift(asked)
        #expect(desk.heard.count == 4 && desk.trainer.phase == .asking && desk.trainer.score.right == 0 && desk.trainer.score.answers == 1)
    }

    /// "gives you two seconds to play it yourself": from the end of its sound, then the next one comes. The time is the one that is set for an answer.
    @Test(arguments: [2.0, 1.0]) func theShownAnswerHasItsTime(_ answer: Double) async {
        let desk = Desk { $0.rapid.answer = answer }
        await desk.begin()
        await desk.missTwice()
        let sound = desk.player.lengths.last!
        await go(sound + answer - 0.05)
        #expect(desk.trainer.phase == .told && desk.heard.count == 3)
        await go(0.1 + 0.5)
        #expect(desk.trainer.phase == .asking && desk.heard.count == 4 && desk.trainer.misses == 0)
        #expect(desk.trainer.score.answers == 1 && desk.trainer.score.right == 0)
    }

    /// Played too late, just as the next question comes: nobody can answer that one so soon, and the key counts for nothing.
    @Test func aKeyTooLateForTheShownAnswer() async {
        let desk = Desk()
        await desk.begin()
        await desk.missTwice()
        await go(10) { desk.trainer.phase == .asking }
        await go(0.15)
        await desk.strike([desk.wrong])
        #expect(desk.trainer.phase == .asking && desk.trainer.misses == 0 && desk.heard.count == 4)
        await desk.answer(desk.keys)
        #expect(desk.trainer.score.right == 1 && desk.trainer.score.answers == 2)
    }

    /// Nobody sits there: at the second question without a key the answer waits, and goes on with the next one.
    @Test func whereNobodySitsItWaits() async {
        let desk = Desk()
        await desk.begin()
        await go(600)
        #expect(desk.trainer.phase == .told && desk.heard.count == 6 && desk.trainer.score.answers == 1)
        await desk.answer(desk.keys)
        #expect(desk.trainer.phase == .asking && desk.heard.count == 7)
    }

    /// While a try is open the page tells nothing of what is still missing.
    @Test func nothingTellsTheAnswer() async {
        let desk = Desk()
        await desk.begin("chord::0")
        let asked = desk.keys
        #expect(desk.trainer.staff.isEmpty && !desk.trainer.isTold)
        await go(0.5)
        desk.down([asked[0], asked[1]])
        #expect(desk.trainer.staff.map(\.mark) == [.right, .right] && desk.trainer.isCorrect == nil)
        desk.down([asked[1] + 1])
        #expect(desk.trainer.staff.map(\.mark) == [.right, .right, .wrong] && !desk.trainer.isTold)
        desk.up([asked[0], asked[1], asked[1] + 1])
        desk.down([asked[2]])
        #expect(desk.trainer.staff.map(\.note.key) == [asked[2]] && desk.trainer.staff.map(\.mark) == [.right] && !desk.trainer.isTold)
    }

    /// The shortest and the longest times, and the longest sound.
    @Test(arguments: [(0.1, 0.5), (0.1, 10.0), (2.0, 0.5), (2.0, 10.0)]) func theTimesAreSettings(_ sound: Double, _ answer: Double) async {
        let desk = Desk { ($0.rapid.sound, $0.rapid.answer) = (sound, answer) }
        await desk.begin()
        #expect(desk.player.lengths.last == sound)
        await go(sound + answer - 0.02)
        #expect(desk.heard.count == 1)
        await go(0.04)
        #expect(desk.heard.count == 2)
        // It can be answered while it sounds.
        await go(0.2)
        desk.down(desk.keys)
        #expect(desk.trainer.isCorrect == true)
    }

    // MARK: Chords

    @Test func aChordOneKeyAfterTheOther() async {
        let desk = Desk()
        await desk.begin("chord::0")
        let asked = desk.keys
        #expect(asked.count == 3)
        await go(0.5)
        for key in asked {
            #expect(desk.trainer.phase == .asking)
            desk.down([key])
            await go(0.2)
        }
        #expect(desk.trainer.isCorrect == true)
        desk.up([asked[2]]); await go(0.3)
        desk.up([asked[0]]); await go(0.3)
        #expect(desk.heard.count == 1, "one of its keys is still down")
        await desk.lift([asked[1]])
        #expect(desk.heard.count == 2 && desk.trainer.score.right == 1)
    }

    /// Two of three notes, and let go: neither a wrong note nor the end of the time. The whole chord can still come.
    @Test func tooFewNotes() async {
        let desk = Desk()
        await desk.begin("chord::0")
        let asked = desk.keys
        await go(0.5)
        await desk.strike(Array(asked.prefix(2)))
        await go(1)
        #expect(desk.trainer.phase == .asking && desk.trainer.misses == 0 && desk.heard.count == 1)
        desk.down(asked)
        #expect(desk.trainer.isCorrect == true && desk.trainer.misses == 0)
    }

    /// Two of them are held, and the third does not come: at the end of the time that is a miss.
    @Test func aNoteThatDoesNotCome() async {
        let desk = Desk()
        await desk.begin("chord::0")
        await go(0.5)
        desk.down(Array(desk.keys.prefix(2)))
        await go(1.55)
        #expect(desk.trainer.misses == 0)
        await go(0.1)
        #expect(desk.trainer.misses == 1)
    }

    /// One more key in the same moment makes another chord of it; a second later it is no part of the answer.
    @Test(arguments: [(0.05, 0), (1.0, 1)]) func tooManyNotes(_ after: Double, _ right: Int) async {
        let desk = Desk()
        await desk.begin("chord::0")
        let asked = desk.keys, more = asked[2] + 1
        await go(0.5)
        desk.down(asked)
        await go(after)
        desk.down([more])
        #expect(desk.trainer.misses == 1 - right)
        await desk.lift(asked + [more])
        #expect(desk.heard.count == 2)
        desk.trainer.stop()
        #expect(desk.trainer.score.right == right && desk.trainer.score.answers == 1)
    }

    /// With the shown answer the keys that are right turn green one by one.
    @Test func theShownChordIsPlayed() async {
        let desk = Desk()
        await desk.begin("chord::0")
        let asked = desk.keys
        await desk.missTwice()
        #expect(desk.trainer.staff.map(\.mark) == [.plain, .plain, .plain] && desk.trainer.prompt == "Play these notes")
        desk.down([asked[1]])
        #expect(desk.trainer.staff.map(\.mark) == [.plain, .right, .plain])
        desk.down([asked[0], asked[2]])
        #expect(desk.trainer.staff.map(\.mark) == [.right, .right, .right])
        desk.up([asked[0], asked[1]])
        #expect(desk.heard.count == 3)
        await desk.lift([asked[2]])
        #expect(desk.heard.count == 4)
    }

    /// The largest chord there is, played with two hands.
    @Test func theLargestChord() async throws {
        let desk = Desk(), item = try #require(desk.course.path.last { Int($0) == nil })
        await desk.begin(item)
        #expect(desk.keys.count > 5)
        await go(0.8)
        await desk.answer(desk.keys)
        #expect(desk.trainer.score.right == 1 && desk.heard.count == 2)
    }

    // MARK: The keyboards

    /// Every size that can be paired: each question lies on its keys, and is right there. Up to 48 keys its buttons move it, and any octave is right.
    @Test(arguments: [25, 32, 37, 44, 49, 61, 73, 76, 88]) func everyKeyboard(_ count: Int) async throws {
        let desk = Desk { $0.keyCount = count }, room = desk.settings.room
        #expect(room.keys == count && Set(desk.course.path.prefix(5)) == ["60", "62", "64", "65", "67"])
        for item in desk.course.path {
            let keys = try #require(Rapid.notes(item, steps: 3, met: Array(room.range), after: [], on: room)).map(\.key)
            #expect(keys.allSatisfy(room.range.contains), "\(item): \(keys)")
        }
        await desk.begin("chord::0")
        await go(0.5)
        desk.down(desk.keys.map { $0 + 12 })
        #expect((desk.trainer.isCorrect == true) == (count < 49))
    }

    /// Two notes of a chord in two octaves are not that chord, on few keys either.
    @Test func allInTheSameOctave() async {
        let desk = Desk { $0.keyCount = 25 }
        await desk.begin("chord::0")
        await go(0.5)
        desk.down([desk.keys[0], desk.keys[1] + 12])
        #expect(desk.trainer.misses == 1)
    }

    // MARK: The round

    /// "a short 5 minute rapid fire session": then it is over, says what it was, and the button begins the next one.
    @Test func fiveMinutesByHand() async {
        let desk = Desk()
        await desk.begin()
        let start = Clock.now
        var count = 0
        while !desk.trainer.isAtEnd, count < 2000 {
            await go(0.5)
            await desk.answer(desk.keys)
            count += 1
        }
        #expect((298...301).contains(Clock.now - start) && count > 250, "\(count) questions in \(Clock.now - start) s")
        #expect(desk.trainer.phase == .stopped && desk.trainer.prompt == "\(count) questions in 5 minutes, 100% right at once")
        await desk.begin()
        #expect(!desk.trainer.isAtEnd && desk.trainer.score.answers == 0 && desk.trainer.phase == .asking)
    }

    /// A pause takes nothing from the round, and the open question comes again with the try it was at.
    @Test func aPause() async {
        let desk = Desk()
        await desk.begin()
        let asked = desk.keys
        await go(2.5)
        #expect(desk.trainer.misses == 1)
        desk.trainer.stop()
        #expect(desk.trainer.phase == .stopped && desk.trainer.staff.isEmpty)
        await go(600)
        await desk.begin()
        #expect(desk.keys == asked && desk.trainer.misses == 1 && !desk.trainer.isAtEnd && desk.trainer.score.answers == 1)
    }

    /// A key that is down when it begins is no answer.
    @Test func keysFromBefore() async {
        let desk = Desk()
        desk.down([40])
        await desk.begin()
        await go(0.5)
        #expect(desk.trainer.misses == 0)
        desk.down(desk.keys)
        #expect(desk.trainer.isCorrect == true)
    }

    @Test func iDoNotKnowShowsTheAnswer() async {
        let desk = Desk()
        await desk.begin()
        desk.trainer.pass()
        #expect(desk.trainer.phase == .told)
        await desk.answer(desk.keys)
        #expect(desk.trainer.phase == .asking && desk.trainer.misses == 0 && desk.trainer.score.answers == 1 && desk.trainer.score.right == 0)
    }

    /// "Too hard" brings something else at once and does not count.
    @Test(arguments: [nil, Level.hard, .easy]) func aQuestionIsLeft(_ level: Level?) async {
        let desk = Desk()
        await desk.begin()
        let first = desk.keys
        desk.trainer.skip(level)
        #expect(desk.trainer.phase == .asking && desk.keys != first && desk.trainer.score.answers == 0)
    }

    /// A smaller keyboard in the middle of a question: one that lies on its keys takes its place.
    @Test func anotherKeyboard() async {
        let desk = Desk()
        await desk.begin("83")
        #expect(desk.keys == [83])
        desk.settings.keyCount = 25
        desk.trainer.adopt(desk.settings)
        await go(10) { desk.trainer.phase == .asking }
        #expect(desk.settings.room.range.contains(desk.keys[0]) && desk.trainer.phase == .asking)
    }

    // MARK: Automatic practice

    /// It has its five minutes there, whatever the session is set to, and something else follows.
    @Test(arguments: [(5, 5, 300.0), (10, 5, 300), (5, 2, 120), (3, 5, 300)]) func itsMinutesInAutomaticPractice(_ session: Int, _ minutes: Int, _ seconds: Double) async throws {
        var settings = Settings()
        (settings.practiceBlock, settings.rapid.minutes, settings.waitForPedal) = (session, minutes, false)
        Turns.shared = Turns()
        let day = Rounds([.rapid, .notes], settings)
        // Single notes had their turn yesterday.
        Turns.shared.begin(.ear, "notes", "notes", isNew: true, day.courses[.notes]!.today() - 1)
        day.practice.start(); day.begin()
        #expect(day.practice.block?.subject == .rapid)
        let trainer = try #require(day.engine as? RapidTrainer)
        var count = 0
        while day.practice.stage == .training, day.practice.block?.subject == .rapid, count < 2000 {
            await go(5) { trainer.phase == .asking || trainer.phase == .stopped }
            await go(0.5)
            for key in trainer.question.map(\.key) { day.practice.practise(); trainer.key(key, true) }
            await go(0.1)
            for key in trainer.question.map(\.key) { day.practice.practise(); trainer.key(key, false) }
            count += 1
        }
        let block = try #require(day.practice.blocks.first { $0.subject == .rapid })
        #expect(abs(block.seconds - seconds) < 5 && count < 2000 && !trainer.isAtEnd, "\(block.seconds) s, \(count) questions")
    }

    /// It has no check-up: it begins with five white keys.
    @Test func noCheckUp() {
        UserDefaults.standard.set(true, forKey: "checkUp")
        let course = Course(.rapid, Settings(), scratch.appending(path: UUID().uuidString))
        course.begin()
        #expect(!course.awaitsPlacement && !course.isPlacing)
        course.startCheckUp()
        #expect(!course.isPlacing)
    }
}
