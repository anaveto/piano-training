import Foundation
import Testing

/// "it plays the question note, you answer. if you get it correct, it plays the next question note once you release your answer. if you get it wrong, it replays the question note. then you replay a note. if correct, next question on release.
/// if wrong again, it replays the question note, showing the musical notation, and gives you two seconds to play it yourself. once you play and release, it goes on to the next question." And: "it should be half a second after you let go (adjustable. 0.5s default)".
@MainActor struct EarStepsTests {
    init() { begin() }

    /// Each kind of question that `Trainer` and `Asker` ask, by hand and by itself.
    nonisolated private static let kinds = [("60", false), ("60", true), ("interval:t7", false), ("interval:t7", true), ("interval:u4", false), ("chord::0", false), ("chord::0", true)]

    /// The page of the training with a player at the keys.
    @MainActor private final class Desk {
        let own: EarTrainer, player: Player

        init(_ kind: (item: String, isAutomatic: Bool), _ more: String = "") throws {
            let isNote = Int(kind.item) != nil
            let hand = isNote ? #""asksNotes":true"# : #""asksNotes":false,"heard":{"kinds":["\#(kind.item.hasPrefix("chord") ? "chord" : "interval")"],"chosen":["\#(kind.item)"]}"#
            let settings = try Settings(saved: Data(#"{"autoNotes":\#(kind.isAutomatic),"showNew":false,\#(kind.isAutomatic ? #""heard":{"showNew":false}"# : hand)\#(more)}"#.utf8))
            let (reader, player, statistics, _) = session(.notes, settings)
            self.player = player
            own = EarTrainer(player, statistics, reader.course)
            own.enter()
            if kind.isAutomatic { own.course.wanted = kind.item }
            own.start(settings)
        }

        var isShort: Bool { own.part == .short }
        /// The keys of the question, one moment after the other.
        var asked: [[Int]] { isShort ? own.short.question?.moments ?? [] : own.notes.row.moments.map { $0.map(\.key) } }
        var heard: [[Int]] { player.sounded }
        var isTold: Bool { isShort ? own.short.phase == .told : own.notes.phase == .told }
        /// What stands on the staff: the key, and whether it was right, nothing for one that is only to be played.
        var staff: [(key: Int, isRight: Bool?)] {
            isShort ? own.short.told.map { $0.flatMap { $0 }.map { ($0.note.key, $0.isRight) } } ?? own.short.tried.flatMap { $0 }.map { ($0.key, $0.isRight) } : own.notes.staff.flatMap { $0 }.map { ($0.note.key, $0.isRight) }
        }
        func opens() async { await go(20) { self.own.takesAnswer } }
        /// The answer, or one whose last key is one too high; the last moment stays down.
        func down(_ moments: [[Int]], right: Bool = true) async {
            for (at, moment) in moments.enumerated() {
                let isLast = at == moments.count - 1, keys = isLast && !right ? moment.dropLast() + [moment.last! + 1] : moment
                keys.forEach { own.key($0, true) }
                held = keys
                if !isLast { await go(0.2); up() }
            }
            await go(0.2)
        }
        private var held: [Int] = []
        func up() { held.forEach { own.key($0, false) }; held = [] }
        func play(_ moments: [[Int]], right: Bool = true) async { await down(moments, right: right); up() }
        func hears(_ count: Int) async { await go(10) { self.heard.count >= count } }
    }

    @Test(arguments: kinds) func rightAtOnce(_ kind: (String, Bool)) async throws {
        let desk = try Desk(kind)
        await desk.opens()
        let first = desk.asked
        #expect(desk.heard == [first.flatMap { $0 }])
        await desk.down(first)
        await go(4)
        #expect(desk.heard.count == 1, "it waits while the keys are held")
        desk.up()
        await go(0.48)
        #expect(desk.heard.count == 1)
        await go(0.04)
        #expect(desk.heard.count == 2 && desk.own.score.right == 1 && desk.own.score.answers == 1)
        desk.own.stop()
    }

    @Test(arguments: kinds) func rightAtTheSecondTry(_ kind: (String, Bool)) async throws {
        let desk = try Desk(kind)
        await desk.opens()
        let asked = desk.asked, keys = asked.flatMap { $0 }
        await desk.play(asked, right: false)
        #expect(desk.staff.last?.isRight == false && desk.heard.count == 1)
        await desk.hears(2)
        #expect(desk.heard == [keys, keys] && desk.asked == asked && !desk.isTold, "the same question once more")
        await desk.opens()
        await go(1)
        await desk.play(asked)
        await go(0.48)
        #expect(desk.heard.count == 2)
        await go(0.04)
        #expect(desk.heard.count == 3 && desk.own.score.right == 0 && desk.own.score.answers == 1, "only the first answer counts")
        desk.own.stop()
    }

    @Test(arguments: kinds) func afterTwoWrongOnesTheAnswerIsPlayed(_ kind: (String, Bool)) async throws {
        let desk = try Desk(kind)
        await desk.opens()
        let asked = desk.asked, keys = asked.flatMap { $0 }
        await desk.play(asked, right: false)
        await desk.hears(2)
        await desk.opens()
        await desk.play(asked, right: false)
        #expect(desk.staff.last?.isRight == false && desk.heard.count == 2, "the second wrong one is seen")
        await desk.hears(3)
        #expect(desk.isTold && desk.heard == [keys, keys, keys] && desk.staff.map(\.key) == keys && desk.staff.allSatisfy { $0.isRight == nil })
        // A wrong key is seen, and is no mistake any more.
        await go(1)
        await desk.play([[keys[0] + 1]])
        #expect(desk.isTold && desk.heard.count == 3)
        await go(1)
        await desk.down(asked)
        #expect(desk.staff.map(\.key) == keys && desk.staff.allSatisfy { $0.isRight == true })
        desk.up()
        await go(0.48)
        #expect(desk.heard.count == 3)
        await go(0.04)
        #expect(desk.heard.count == 4 && desk.own.score.right == 0 && desk.own.score.answers == 1)
        desk.own.stop()
    }

    /// "gives you two seconds to play it yourself": without a key the next question comes then.
    @Test(arguments: kinds) func twoSecondsForTheShownAnswer(_ kind: (String, Bool)) async throws {
        let desk = try Desk(kind)
        await desk.opens()
        let asked = desk.asked
        for count in 2...3 {
            await desk.play(asked, right: false)
            await desk.hears(count)
            if count == 2 { await desk.opens() }
        }
        #expect(desk.isTold)
        await go(1.95)
        #expect(desk.isTold && desk.heard.count == 3)
        // So long it sounded, and then the pause before each question.
        await desk.hears(4)
        #expect(desk.heard.count == 4 && !desk.isTold && desk.own.score.answers == 1)
        desk.own.stop()
    }

    /// It happened on 2 January 2027: the note that was heard again after a wrong one was played, and was taken as the answer to the next question.
    @Test(arguments: kinds, [true, false]) func aKeyIntoTheReplayBelongsToItsQuestion(_ kind: (String, Bool), _ right: Bool) async throws {
        let desk = try Desk(kind)
        await desk.opens()
        let asked = desk.asked
        await desk.play(asked, right: false)
        await desk.hears(2)
        await desk.play(asked, right: right)
        #expect(desk.own.score.answers == 1 && desk.asked == asked)
        await desk.hears(3)
        #expect(desk.isTold == !right && desk.own.score.answers == 1 && desk.own.score.right == 0)
        desk.own.stop()
    }

    /// The answer that stood there is played too late, just as the next question comes: nobody can answer that one so soon, and the key counts for nothing.
    @Test(arguments: [("60", false), ("60", true), ("interval:t7", false), ("chord::0", false)]) func aKeyTooLateForTheShownAnswer(_ kind: (String, Bool)) async throws {
        let desk = try Desk(kind)
        await desk.opens()
        let asked = desk.asked
        for count in 2...3 {
            await desk.play(asked, right: false)
            await desk.hears(count)
            if count == 2 { await desk.opens() }
        }
        await desk.hears(4)
        await desk.opens()
        let next = desk.asked
        await go(0.1)
        desk.own.key(36, true)
        await go(0.2)
        desk.own.key(36, false)
        await go(0.1)
        #expect(desk.own.takesAnswer && desk.asked == next && desk.staff.allSatisfy { $0.isRight != false } && desk.own.score.answers == 1)
        await desk.play(next)
        await desk.hears(5)
        #expect(desk.own.score.right == 1 && desk.own.score.answers == 2)
        desk.own.stop()
    }

    /// "adjustable".
    @Test(arguments: [("60", false), ("interval:t7", false)], [0, 0.2, 2]) func thePauseIsASetting(_ kind: (String, Bool), _ after: Double) async throws {
        let desk = try Desk(kind, #","nextAfter":\#(after)"#)
        await desk.opens()
        await desk.play(desk.asked)
        await go(after - 0.02)
        #expect(desk.heard.count == 1)
        await go(0.05)
        #expect(desk.heard.count == 2)
        desk.own.stop()
    }

    /// Each key of a chord stands there, right or wrong, as it goes down.
    @Test func eachKeyAtOnce() async throws {
        let desk = try Desk(("chord::0", false))
        await desk.opens()
        let keys = desk.asked[0]
        desk.own.key(keys[0], true)
        #expect(desk.staff.map(\.key) == [keys[0]] && desk.staff.map(\.isRight) == [true])
        desk.own.key(keys[1] + 1, true)
        #expect(desk.staff.map(\.key) == [keys[0], keys[1] + 1] && desk.staff.map(\.isRight) == [true, false])
        desk.own.stop()
    }

    /// "what you play should be shown instantly (red if wrong, green if correct)": the score and the lists, for which the page needs its time, come after it. A page that is left at once loses nothing of it.
    @Test(arguments: kinds, [true, false]) func theCountComesAfterThePicture(_ kind: (String, Bool), _ isLeft: Bool) async throws {
        let desk = try Desk(kind)
        await desk.opens()
        let asked = desk.asked
        for moment in asked.dropLast() { await desk.play([moment]) }
        asked.last!.forEach { desk.own.key($0 + 1, true) }
        #expect(desk.staff.last?.isRight == false && desk.own.score.answers == 0)
        if isLeft { desk.own.stop() } else { await go(0.06) }
        #expect(desk.own.score.answers == 1 && desk.own.score.right == 0)
        desk.own.stop()
    }

    /// Broken off after the first wrong answer: the question comes again, for its second try.
    @Test(arguments: [("60", false), ("60", true)]) func aPauseBetweenTheTries(_ kind: (String, Bool)) async throws {
        let desk = try Desk(kind), settings = desk.own.notes.course.settings
        await desk.opens()
        let asked = desk.asked
        await desk.play(asked, right: false)
        desk.own.stop()
        await go(60)
        desk.own.start(settings)
        await desk.opens()
        #expect(desk.asked == asked)
        await desk.play(asked, right: false)
        await go(5) { desk.isTold }
        #expect(desk.isTold && desk.own.score.answers == 1)
        desk.own.stop()
    }
}
