import Foundation
import Testing

/// "the broken octaves ended once 120 was clean which is good but like with the RCM syllabus eventually these kinds of exercises should come back with eighth notes instead of quarter notes and eventually with sixteenth notes
/// instead of eighth notes. obviously this exercise that i got to 120 shouldn't immediately come back with eighth notes since breadth is the goal but eventually once everything else has also been brought up to this level then
/// they come back with eighth notes, then sixteenth"
@MainActor struct NoteValuesTests {
    init() { begin(); Speeds.shared = Speeds(isKept: false) }

    private func learner(_ forms: Set<Drill.Form>, materials: Set<String> = ["major"], together: Int = 80) -> Learner {
        var settings = Settings()
        (settings.technique.chosen, settings.technique.materials, settings.technique.forms, settings.plan.together) = (true, materials, forms, together)
        return Learner(settings, focus: nil)
    }
    /// Everything that a group has on a day, without a mistake: what came, in whichever order, with how many notes to a beat, and up to how many beats.
    private func day(_ learner: Learner, _ family: Drill.Family) -> Set<String> {
        learner.course.focus(on: family.rawValue)
        defer { learner.nextDay() }
        let all = learner.practise(upTo: 120).map { "\($0.id) \(Int($0.value)) \($0.clean)" }
        #expect(Set(all).count == all.count, "twice: \(all)")
        return Set(all)
    }
    private func know(_ learner: Learner, _ id: String, at tempo: Int) { Speeds.shared.know(id, [7], of: [], goal: tempo, days: 1, gap: 0, onAll: true, learner.settings.push) }

    /// Octaves and broken octaves are at 120 in quarter notes, trills were not played: both rest, day after day. Once the trills are there as well they come back in eighth notes, and after the next round in sixteenth notes.
    @Test func theyComeBackOnceTheOthersAreThere() {
        let learner = learner([.octaves, .brokenOctaves, .trills])
        #expect(day(learner, .octaves) == ["major:octaves 1 120", "major:brokenOctaves 1 120"])
        for _ in 0..<30 { #expect(day(learner, .octaves) == []) }
        let trills = day(learner, .fingers)
        #expect(trills.contains("major:trills 1 120") && trills.allSatisfy { $0.hasSuffix(" 1 120") }, "\(trills)")
        #expect(day(learner, .octaves) == ["major:octaves 2 120", "major:brokenOctaves 2 120"])
        for _ in 0..<30 { #expect(day(learner, .octaves) == []) }
        #expect(day(learner, .fingers).contains("major:trills 2 120"))
        #expect(day(learner, .octaves) == ["major:octaves 4 80", "major:brokenOctaves 4 84"])
    }

    /// One of three that stays weak holds nobody back for ever, two do; where all of them are asked for one does.
    @Test(arguments: [(80, ["major:trills", "major:turns"], true), (80, ["major:turns"], true), (80, [], false), (100, ["major:turns"], false), (100, ["major:trills", "major:turns"], true)]) func howManyHaveToBeThere(_ together: Int, _ known: [String], _ returns: Bool) {
        let learner = learner([.octaves, .brokenOctaves, .trills, .turns], together: together)
        _ = day(learner, .octaves)
        for id in known { know(learner, id, at: 120) }
        #expect(day(learner, .octaves) == (returns ? ["major:octaves 2 120", "major:brokenOctaves 2 120"] : []))
    }

    /// Slower than 120 is not there yet: 110 in quarter notes, and then 200 in eighth notes.
    @Test func almostThere() {
        let learner = learner([.octaves, .brokenOctaves, .trills])
        _ = day(learner, .octaves)
        know(learner, "major:trills", at: 110)
        #expect(day(learner, .octaves) == [])
        know(learner, "major:trills", at: 200)
        #expect(day(learner, .octaves).count == 2)
        #expect(day(learner, .octaves) == [])
    }

    /// Much harder things are not waited for, and the same in another scale is.
    @Test func whoIsWaitedFor() {
        let harder = learner([.octaves, .heldOctaves])
        harder.course.focus(on: Drill.Family.octaves.rawValue)
        #expect(harder.work(upTo: 120)?.id == "major:octaves")
        harder.nextDay()
        #expect(harder.work(upTo: 120)?.value == 2)
        Speeds.shared = Speeds(isKept: false)
        let scales = learner([.run], materials: ["major", "harmonic"])
        scales.course.focus(on: Drill.Family.scales.rawValue)
        #expect(scales.work(upTo: 120)?.id == "major:run")
        scales.nextDay()
        let next = scales.work(upTo: 30)
        #expect(next?.id != "major:run" && next?.value == 1, "\(String(describing: next))")
    }

    /// Alone it has nothing to wait for: it goes on the next day.
    @Test func alone() {
        let learner = learner([.octaves])
        #expect((0..<3).map { _ in day(learner, .octaves) } == [["major:octaves 1 120"], ["major:octaves 2 120"], ["major:octaves 4 80"]])
    }

    /// In how many notes to a beat each can be written, and up to which beat the shortest ones go: octaves as fast as on the last level of the syllabus. Held notes, a waltz bass and the search for a key have one way.
    @Test(arguments: [("major:run", [1, 2, 4], 480), ("major:octaves", [1, 2, 4], 320), ("harmonic:octaves", [1, 2, 4], 320), ("major:brokenOctaves", [1, 2, 4], 336), ("major:thirds", [1, 2], 192), ("major:five", [1, 2], 240),
                      ("major:held", [2], 240), ("cadence:waltz", [1], 120), ("cadence:alberti", [2, 4], 425), ("major:leap.1-1.12.t", [1, 2], 160), ("major:leap.f1.0.a", [1], 106)]) func theNotesOfEach(_ group: String, _ values: [Int], _ goal: Int) throws {
        let course = learner([.run]).course, own = try #require(course.peer(group))
        #expect(own.values == values && own.goal == goal, "\(own)")
        #expect(own.values.allSatisfy { Drill(group, speed: 0, value: $0, hand: nil, variation: nil).figure == $0 })
    }

    /// A goal for scales that is set lower ends everything there, in the notes that it needs.
    @Test(arguments: [(480, [1, 2, 4]), (240, [1, 2]), (120, [1])]) func aLowerGoal(_ most: Int, _ values: [Int]) throws {
        var settings = Settings()
        settings.technique.most = most
        let own = try #require(Course(.technique, settings, scratch.appending(path: UUID().uuidString)).peer("major:run"))
        #expect(own.values == values && own.goal == most, "\(own)")
    }

    /// What the check-up found says in which notes an exercise begins that was not played yet: up to 120 in quarter notes, up to 240 in eighth notes, else in sixteenth notes.
    @Test(arguments: [(100.0, 1), (200, 2), (300, 4)]) func theCheckUpSaysWhereItBegins(_ speed: Double, _ value: Int) {
        let course = learner([.run]).course
        func begins() -> Int? { course.exercises(in: Drill.Family.scales.rawValue).first?.value }
        #expect(begins() == 1)
        course.reach("major:run", speed)
        #expect(begins() == value)
    }

    /// In the middle of the first day in eighth notes it goes on in them.
    @Test func inTheMiddleOfADay() {
        let learner = learner([.octaves])
        _ = day(learner, .octaves)
        #expect(learner.work(upTo: 120, rounds: 3)?.value == 2)
        let again = learner.work(upTo: 120)
        #expect(again?.value == 2 && again?.clean == 120, "\(String(describing: again))")
    }

    /// Of a group each kind comes once before a second one of the same kind: trills, then turns, not trills with other fingers.
    @Test func anotherKindFirst() {
        let learner = learner([.trills, .turns, .held])
        // "major:held5" is held notes, too, with another finger.
        #expect(Set(day(learner, .fingers).prefix(3).map { String($0.prefix { $0 != " " && !$0.isNumber }) }) == ["major:trills", "major:turns", "major:held"])
    }

    /// Real pieces with its pattern come where it ends in quarter notes, also before that share of its goal: a scale has them at 120.
    @Test(.enabled(if: hasFigures, "this copy of the app has no pieces for the exercises"), arguments: [(110, 100, []), (120, 120, ["major:run"])]) func realPiecesComeAtTheEndOfTheQuarters(_ able: Int, _ clean: Int, _ after: [String]) {
        let learner = learner([.run])
        learner.course.focus(on: Drill.Family.scales.rawValue)
        #expect(learner.work(upTo: able)?.clean == clean)
        #expect(learner.pieces == after)
    }

    /// A place that holds it up is worked in the notes in which it comes then.
    @Test func theNotesOfAPlaceThatHoldsItUp() {
        let learner = learner([.run])
        func notes(at tempo: Int) -> Double? { learner.course.walled("major:run", Wall(key: 7, tempo: tempo, place: 0, hand: 0, day: 1))?.per }
        #expect([110, 120, 130, 240, 300].map { notes(at: $0) } == [1, 1, 2, 2, 4])
        learner.course.focus(on: Drill.Family.scales.rawValue)
        #expect(learner.work(upTo: 120)?.clean == 120)
        learner.nextDay()
        #expect(notes(at: 110) == 1, "the scales with other fingers are not there yet")
        for other in learner.course.exercises(in: Drill.Family.scales.rawValue) where other.id != "major:run" { know(learner, other.id, at: 120) }
        #expect([110, 130, 300].map { notes(at: $0) } == [2, 2, 4])
    }

    // MARK: In the key of the day

    /// A key a day, all of the first level at its tempo: no scale comes in eighth notes before each key had its turn, and then C has it first. Where the other keys stay slower than that, C waits for them.
    @Test(arguments: [(100, 25), (90, nil as Int?)]) func scalesWaitForTheOtherKeys(_ others: Int, _ comes: Int?) {
        let learner = Learner()
        var first: Int?
        for day in 1...49 {
            if learner.practise(upTo: day == 1 ? 100 : others).contains(where: { Syllabus.lines[$0.id] == .legato && $0.value == 2 }) { first = first ?? day }
            learner.nextDay()
        }
        #expect(first == comes)
    }

    /// Too easy is the player's own word: the eighth notes come at once in this key.
    @Test func thePlayerAsksForThem() throws {
        let learner = Learner()
        guard case .climb(let own, let climb)? = learner.course.nextTurn(learner.settings.push) else { Issue.record("nothing comes"); return }
        _ = learner.course.say(.easy, of: own, climb.key)
        let next = try #require(learner.work(upTo: 50, rounds: 3))
        #expect(next.value == 2 && next.key == "C" && next.level == "Preparatory B")
        // Closed and opened again in the middle of it.
        #expect(learner.work(upTo: 50)?.value == 2)
    }
}
