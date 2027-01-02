import Foundation
import Testing

/// "there should never any two consecutive notes that are the same. any group of three consecutive notes must also have three different notes. if i'm getting a note in particular wrong consistently, then obviously that note needs to come back frequently."
/// "the same thing applies for repeated groups of three or four or whatever notes."
@MainActor struct MixingTests {
    init() { begin() }

    /// Questions in the order in which they came.
    struct Order {
        var asked: [String] = [], right = 0, wrong: Set<String> = []

        /// Rows of three that are not three different ones.
        var poor: Int { asked.indices.dropLast(2).filter { Set(asked[$0..<$0 + 3]).count < 3 }.count }
        /// The share of questions at whose end so many in a row stand that came in the same order within so many questions before.
        func repeated(_ size: Int, within: Int) -> Double {
            var last: [[String]: Int] = [:], count = 0
            for end in asked.indices.dropFirst(size - 1) {
                let own = Array(asked[(end - size + 1)...end])
                if let before = last[own], end - before <= within { count += 1 }
                last[own] = end
            }
            return Double(count) / Double(asked.count)
        }
        /// Who remembers the last twenty and plays what came after the same two the time before is right so often.
        var guessed: Double {
            let hits = asked.indices.dropFirst(2).filter { now in
                (max(2, now - 20)..<now).reversed().first { asked[$0 - 1] == asked[now - 1] && asked[$0 - 2] == asked[now - 2] }.map { asked[$0] == asked[now] } ?? false
            }
            return Double(hits.count) / Double(asked.count)
        }
        /// From one time to the next of those that always go wrong, from the second time on: once missed it could be chance.
        var gaps: [Int] { wrong.sorted().flatMap { item in let all = asked.indices.filter { asked[$0] == item }.dropFirst(); return zip(all.dropFirst(), all).map { $0 - $1 } } }
        var share: Double { Double(right) / Double(asked.count) }
    }

    /// Somebody who knows a thing the better the more often it came; `wrong` of them never. `met`: so many of the first are at work already.
    private func order(_ subject: Subject, met: Int, wrong: Int, count: Int = 300) -> Order {
        let settings = Settings(), course = Course(subject, settings, scratch.appending(path: UUID().uuidString)), items = Array(course.path.prefix(met))
        for item in items {
            var state = Course.Item()
            (state.stage, state.shown, state.steps) = (.learning, true, Int.random(in: 0...4))
            course.set(item, state)
        }
        course.begin()
        course.steer(0.8...0.9)
        var out = Order(wrong: Set(items.dropFirst().prefix(wrong))), times: [String: Int] = [:]
        for _ in 0..<count {
            let item = course.next(), isRight = !out.wrong.contains(item) && Double.random(in: 0..<1) < 0.97 - 0.5 / Double(1 + times[item, default: 0])
            times[item, default: 0] += 1
            out.asked.append(item)
            out.right += isRight ? 1 : 0
            if subject == .notes, Quiz.kind(item) == nil {
                let row = course.question(item, after: [])
                course.answer(row, isRight ? row.notes : row.notes.map { $0 + 1 }, isRight: isRight, seconds: 0.5)
            } else { course.answer(heard: item, right: isRight, seconds: 0.5) }
        }
        let line = [2, 3, 4, 5].map { size in "\(size): \([10, 20].map { "\(Int((100 * out.repeated(size, within: $0)).rounded()))" }.joined(separator: "/"))" }.joined(separator: "  ")
        print("MIXED \(subject.rawValue) \(met) wrong \(wrong): three \(out.poor); again within 10/20 in % \(line); guessed \(Int((100 * out.guessed).rounded())); right \(Int((100 * out.share).rounded())); gap \(out.gaps.isEmpty ? "none" : "\((10 * out.gaps.reduce(0, +) / out.gaps.count)) tenths, most \(out.gaps.max()!)"); at work \(course.learning.count)")
        return out
    }

    nonisolated private static let levels = [5, 8, 13, 20, 36, 60]

    /// Every level of Rapid fire, from the five first notes to two, three and more at once, with none, one and three that never come right.
    @Test(arguments: levels, [0, 1, 3]) func neverTheSameThingsInARow(_ met: Int, _ wrong: Int) {
        let own = order(.rapid, met: met, wrong: wrong), isSmall = met < 8
        #expect(own.poor == 0)
        // Five notes have only twenty orders of two: there the next one is at least not known from the last two.
        #expect(own.repeated(2, within: 10) <= (isSmall ? 0.4 : 0))
        #expect(own.repeated(3, within: 10) <= (isSmall ? 0.08 : 0))
        #expect(own.repeated(4, within: 10) <= (isSmall ? 0.02 : 0) && own.repeated(5, within: 10) == 0)
        #expect(own.guessed <= (isSmall ? 0.2 : 0.01))
    }

    /// "that note needs to come back frequently": also where three of them go wrong, and never so that it is lost.
    @Test(arguments: levels, [1, 3]) func whatGoesWrongComesBackOften(_ met: Int, _ wrong: Int) {
        let own = order(.rapid, met: met, wrong: wrong), gaps = own.gaps.sorted()
        #expect(Set(own.asked).isSuperset(of: own.wrong))
        // Nine of ten times within 20 questions, among 60 notes, where many others are missed now and then, within 25. Before they had their places it was up to 86 among 36 and 100 among 60.
        #expect(Double(gaps.reduce(0, +)) / Double(gaps.count) < (wrong == 1 ? 13 : 18) && gaps[gaps.count * 9 / 10 - 1] <= (met < 60 ? 20 : 25) && gaps.last! <= (met < 60 ? 30 : 50) && gaps[0] >= 3, "\(gaps)")
    }

    /// "the current types of ear training are also good": Notes and chords by ear draws in the same way.
    @Test(arguments: [3, 8, 20], [0, 1]) func theUsualTraining(_ met: Int, _ wrong: Int) {
        let own = order(.notes, met: met, wrong: wrong)
        #expect(own.poor == 0 && own.repeated(2, within: 10) <= (met < 8 ? 0.4 : 0) && own.repeated(4, within: 10) <= 0.02)
    }

    /// The target stays what it was for who learns.
    @Test(arguments: levels) func theTargetStays(_ met: Int) {
        #expect((0.72...0.95).contains(order(.rapid, met: met, wrong: 0, count: 600).share))
    }

    /// Many that never come right: they do not take all the questions, and the others still come.
    @Test(arguments: [(20, 8), (36, 15)]) func manyThatGoWrong(_ met: Int, _ wrong: Int) {
        let own = order(.rapid, met: met, wrong: wrong)
        #expect(own.share > 0.5 && own.poor == 0 && own.repeated(2, within: 10) == 0 && Set(own.asked).isSuperset(of: own.wrong))
    }

    // MARK: Through the trainers

    /// From the page, over the end of a round and a pause: one note is always missed, with its second try and its shown answer, which are the same question.
    @Test func overTheEndOfARound() async {
        let player = Player(), statistics = Statistics(scratch.appending(path: UUID().uuidString)), settings = Settings(), course = Course(.rapid, settings, scratch.appending(path: UUID().uuidString))
        let trainer = RapidTrainer(player, statistics, course)
        trainer.adopt(settings)
        var own = Order()
        for _ in 0..<4 {
            trainer.enter()
            trainer.start(settings)
            await go(10) { trainer.phase == .asking }
            for count in 0..<30 {
                let keys = trainer.question.map(\.key), isMissed = keys == [64]
                // The one that stood open when it was stopped is asked once more.
                if count > 0 || own.asked.isEmpty { own.asked.append("\(keys)") }
                if isMissed { await go(10) { trainer.phase == .told } } else { await go(0.3) }
                for key in keys { trainer.key(key, true) }
                await go(0.1)
                for key in keys { trainer.key(key, false) }
                await go(5) { trainer.phase == .asking }
            }
            own.asked.append("\(trainer.question.map(\.key))")
            trainer.stop()
        }
        #expect(own.poor == 0 && own.asked.count == 121 && own.repeated(4, within: 10) < 0.02, "\(own.asked)")
    }

    /// Only some of them, out of the history.
    @Test func askedOutOfTheHistory() async {
        let statistics = Statistics(scratch.appending(path: UUID().uuidString)), settings = Settings(), course = Course(.rapid, settings, scratch.appending(path: UUID().uuidString))
        let trainer = RapidTrainer(Player(), statistics, course, only: ["60", "64", "67", "72", "61"])
        trainer.adopt(settings)
        trainer.enter()
        trainer.start(settings)
        var own = Order()
        for _ in 0..<60 {
            await go(5) { trainer.phase == .asking }
            own.asked.append("\(trainer.question[0].key)")
            await go(0.3)
            trainer.key(trainer.question[0].key, true)
            trainer.key(trainer.question[0].key, false)
            await go(0.1)
        }
        #expect(own.poor == 0 && Set(own.asked).count == 5 && own.repeated(4, within: 10) < 0.05, "\(own.asked)")
    }

    /// By hand, from what was chosen: notes, and intervals, which come all once before one comes again.
    @Test(arguments: [#""asksNotes":true,"low":60,"high":67,"keys":[0,2,4,5,7]"#, #""asksNotes":false,"heard":{"kinds":["interval"],"chosen":["interval:t7","interval:t12","interval:t4","interval:t3","interval:u5"]}"#]) func byHand(_ chosen: String) async throws {
        let settings = try Settings(saved: Data(#"{"autoNotes":false,\#(chosen)}"#.utf8)), (reader, player, statistics, _) = session(.notes, settings), trainer = EarTrainer(player, statistics, reader.course)
        trainer.enter()
        trainer.start(settings)
        var own = Order()
        for _ in 0..<60 {
            await go(10) { trainer.takesAnswer }
            own.asked.append(trainer.part == .notes ? "\(trainer.notes.question)" : try #require(trainer.short.question).item)
            await trainer.answer(statistics)
        }
        trainer.stop()
        #expect(own.poor == 0 && Set(own.asked).count >= 5 && own.repeated(4, within: 10) < 0.05, "\(own.asked)")
    }

    /// One or two alone: what there is comes all the same.
    @Test func withHardlyAnything() {
        var mixing = Mixing()
        #expect(mixing.fresh([]).isEmpty && mixing.fresh(["a"]) == ["a"])
        mixing.add("a")
        #expect(mixing.fresh(["a"]) == ["a"] && mixing.fresh(["a", "b"]) == ["b"])
        mixing.add("b")
        #expect(mixing.fresh(["a", "b"]) == ["a"] && mixing.fresh(["a", "b", "c"]) == ["c"])
    }

    /// With more than four, no two come in the order in which they came lately: after C came E, so now it is another one.
    @Test func noPairTwice() {
        var mixing = Mixing()
        for item in ["c", "e", "d", "f", "g", "a", "c"] { mixing.add(item) }
        #expect(!mixing.fresh(["c", "d", "e", "f", "g", "a", "b"]).contains { ["c", "a", "e"].contains($0) } && mixing.fresh(["c", "d", "e", "f", "g", "a", "b"]).contains("b"))
    }
}
