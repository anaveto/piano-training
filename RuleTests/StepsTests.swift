import Foundation
import Testing

/// "first try go by 20s. second try by 10s. third try by 5s." – "currently, it takes two clean runs at a tempo to finish a focus area after the failure point was found. this should be configurable and default
/// to one." – "configurable min tempo for everything. default 60 for rhythm exercises. default off for everything else."
@MainActor struct StepsTests {
    init() { begin(); Speeds.shared = Speeds(isKept: false) }

    /// The graded rounds of a day, beats a minute, each with whether it was clean: everything up to `limit` goes well.
    private func day(_ first: Climb, upTo limit: Int, _ push: Push = Push(), slips: [Int] = []) -> [String] {
        var climb = first, out: [String] = []
        while !climb.isOver, out.count < 50 {
            guard case .graded(let tempo) = climb.round else { _ = climb.count(.free, push); continue }
            let now = climb.say(tempo), isClean = now <= limit && !slips.contains(out.count)
            out.append("\(now)\(isClean ? "" : "x")")
            _ = climb.count(isClean ? .clean : .mistake, push)
        }
        return out
    }
    private func new(least: Int = 0, per: Double = 1, most: Int = 480, _ push: Push = Push()) -> Climb { Climb(day: 1, start: Int(60 * per), most: most, least: least, per: per, reads: false, push) }

    /// "this chord progression is literally just playing c four times": what goes well at once is through in four rounds, however many notes a beat has.
    @Test(arguments: [1.0, 1.5, 2, 4]) func neverAMistake(_ per: Double) { #expect(day(new(per: per), upTo: 500) == ["60", "80", "100", "120"]) }

    /// After the first mistake it goes on by 10 from what was clean, after the second one by 5; the fastest tempo below the last mistake ends the day, clean once.
    @Test(arguments: [
        (75, ["60", "80x", "60", "70"]), (110, ["60", "80", "100", "120x", "100", "110"]), (68, ["60", "80x", "60", "70x", "60", "65"]), (62, ["60", "80x", "60", "70x", "60", "65x", "60"])
    ]) func upToTheLimit(_ limit: Int, _ rounds: [String]) { #expect(day(new(), upTo: limit) == rounds) }

    /// The last step goes to the goal and not beyond it.
    @Test func theLastStep() { #expect(day(new(most: 90), upTo: 500) == ["60", "80", "90"]) }

    /// The steps and the clean rounds at the end are what is set.
    @Test func asItIsSet() {
        var push = Push()
        (push.steps.first, push.steps.second, push.steps.third) = (30, 15, 3)
        #expect(day(new(push), upTo: 100, push) == ["60", "90", "120x", "90", "105x", "90", "93", "96", "99", "102x", "99"])
        push = Push()
        push.again = 3
        #expect(day(new(push), upTo: 75, push) == ["60", "80x", "60", "70", "70", "70"])
    }

    /// One that was never clean goes down in large steps, and is put away at the third failure; one that has a slowest tempo is tried there once more, and then put away.
    @Test(arguments: [(0, ["60x", "40x", "20x"]), (40, ["60x", "40x", "40x"]), (60, ["60x", "60x"])]) func neverClean(_ least: Int, _ rounds: [String]) { #expect(day(new(least: least), upTo: 0) == rounds) }

    /// "20, 4 free", away till tomorrow: where no slowest tempo is set, a mistake as slowly as the app plays ends the day at once, on each day. Only a slowest tempo that is set is tried once more.
    @Test(arguments: [(0, 20, ["20x"]), (60, 60, ["60x", "60x"])]) func neverCleanTheNextDay(_ least: Int, _ tried: Int, _ rounds: [String]) {
        #expect(day(Climb(day: 2, start: 60, tried: tried, least: least, reads: false, Push()), upTo: 0) == rounds)
    }

    /// The next day it goes on one step below where it failed, and below the lowest third at the slowest tempo: begun at 90 beats it has the steps 90, 60 and 30, and then 20.
    @Test(arguments: [(90, 60), (60, 30), (30, 20), (20, 20)]) func oneStepBelowTheLastFailure(_ tried: Int, _ tempo: Int) {
        #expect(Climb(day: 2, start: 90, tried: tried, reads: false, Push()).tempo == tempo)
    }

    /// A bad day of one that was clean before: it goes back by 10 and by 5, and the third mistake in a row ends the day above the slowest tempo.
    @Test func threeInARow() { #expect(day(Climb(day: 2, start: 60, before: 80, old: 90, reads: false, Push()), upTo: 0) == ["54x", "44x", "39x"]) }

    /// A mistake when the exercise had its time for today: the rounds in free tempo come, nothing with the beat after them, and the page says so.
    @Test func itsTimeIsOver() {
        var climb = new()
        #expect(climb.count(.mistake, Push(), isLate: true) == "not clean at 60: 4 in free tempo, then it rests until tomorrow")
        #expect(climb.round == .free(1, of: 4) && day(climb, upTo: 0) == [])
    }

    /// After a mistake at 80 the day would end below that. Set by hand to 90, which goes well, it goes on from there.
    @Test func byHandAboveTheMistake() {
        var climb = new()
        for result in [Climb.Turn.clean, .mistake] { _ = climb.count(result, Push()) }
        #expect(climb.mistakes == 1 && !climb.isOver)
        climb.set(90)
        #expect(day(climb, upTo: 500) == ["90", "100", "110", "120"])
    }

    /// A slowest tempo that is set while an exercise stands below it holds for that exercise at once, and another one is as it was.
    @Test(arguments: [(0, 40), (30, 40), (50, 50)]) func setWhileItIsOpen(_ least: Int, _ tempo: Int) throws {
        var climb = new()
        while climb.tempo == 60 { _ = climb.count(climb.round == .graded(60) ? .mistake : .free, Push()) }
        #expect(climb.tempo == 40)
        let speeds = Speeds.shared
        speeds.today = { 1 }
        _ = speeds.keep(climb, of: "own", clean: nil)
        #expect(try #require(speeds.climb("own", [0], start: 60, least: least, Push())).tempo == tempo)
    }

    /// Below 60 the day would begin at 60 % of the limit of the day before; with a slowest tempo it begins there.
    @Test(arguments: [(0, 36), (60, 60), (40, 40)]) func theNextDay(_ least: Int, _ begins: Int) {
        #expect(Climb(day: 2, start: 60, before: 60, old: 60, least: least, reads: false, Push()).round == .graded(begins))
    }

    /// The count of the mistakes begins anew on the next day: again in steps of 20.
    @Test func eachDayAnew() {
        var climb = new()
        while !climb.isOver { _ = climb.count(climb.round == .graded(climb.tempo) ? climb.tempo <= 75 ? .clean : .mistake : .free, Push()) }
        let kept = climb.kept
        #expect(kept?.tempo == 70 && kept?.limit == 80)
        #expect(day(Climb(day: 2, start: 60, before: kept?.tempo, old: kept?.limit, reads: false, Push()), upTo: 500) == ["48", "68", "88", "108", "120"])
    }

    /// At first: 60 in Rhythm, off everywhere else; the steps, and one clean round.
    @Test func atFirst() {
        let own = Settings()
        #expect(Settings.paced.map { own[slowest: $0] } == Settings.paced.map { $0 == .rhythm ? 60 : 0 } && Settings.paced.count == 10)
        #expect(own.push.steps == .init(first: 20, second: 10, third: 5) && own.push.again == 1)
    }

    /// What stood there from the version before without a touch gets the new values; what was set by hand stays, or what comes nearest to it.
    @Test func fromTheVersionBefore() throws {
        let old = try Settings(saved: Data(#"{"slowest":20,"push":{"firstTempo":60,"freeRounds":4,"faster":8,"again":2,"begins":60}}"#.utf8))
        #expect(old.slowest == 0 && old.push.again == 1 && old.push.steps == .init(first: 20, second: 10, third: 5) && old.rhythm.slowest == 60)
        let set = try Settings(saved: Data(#"{"slowest":45,"push":{"firstTempo":60,"freeRounds":4,"faster":20,"again":4,"begins":60}}"#.utf8))
        #expect(set.slowest == 45 && set.push.again == 4 && set.push.steps.third == 12 && set.push.steps.first >= 20)
        var own = Settings()
        (own.push.again, own.push.steps.first, own.rhythm.slowest, own.slowest) = (2, 8, 0, 20)
        let kept = try Settings(saved: JSONEncoder().encode(own))
        #expect(kept.push.again == 2 && kept.push.steps.first == 8 && kept.rhythm.slowest == 0 && kept.slowest == 20)
    }

    /// No rhythm of Automatic practice comes below the slowest tempo that is set, however often it goes wrong, for days; with the setting off it does.
    @Test(arguments: [(60, 60), (45, 45), (0, 20)]) func rhythmsThatGoWrong(_ least: Int, _ slowest: Int) throws {
        var settings = Settings()
        settings.rhythm.slowest = least
        let course = Course(.rhythm, settings, scratch.appending(path: UUID().uuidString)), item = "eighths:3"
        var all: [Int] = []
        for day in 1...6 {
            (Speeds.shared.today, course.today) = ({ day }, { day })
            guard var climb = course.climb(rhythm: item) else { continue }
            while !climb.isOver {
                if case .graded(let tempo) = climb.round { all.append(tempo) }
                _ = climb.count(climb.round == .graded(climb.tempo) ? .mistake : .free, settings.push)
            }
            _ = Speeds.shared.keep(climb, of: Course.id(rhythm: item), clean: nil)
        }
        #expect(all.count >= 6 && all.min() == slowest, "\(all)")
    }

    /// Where the tempo follows what is right, the first times go up by 20, after the first one that was too fast by 10, after the second one by 5 at the most; what was too fast gets slower.
    @Test func leadSheets() {
        let course = Course(.leads, Settings(), scratch.appending(path: UUID().uuidString)), item = course.path[0], name = Leads.group(item)
        var all = [course.tempo(harmony: name)]
        for share in [1, 1, 0.3, 1, 0.3, 1] { course.played(harmony: item, share: share); all.append(course.tempo(harmony: name)) }
        let steps = zip(all, all.dropFirst()).map { $1 - $0 }, pace = Leads.pace(name)
        #expect(abs(steps[0] - 20 * pace) < 0.01 && abs(steps[1] - 20 * pace) < 0.01 && steps[2] < 0 && abs(steps[3] - 10 * pace) < 0.01 && steps[4] < 0 && steps[5] > 0 && steps[5] < 5 * pace + 0.01, "\(all)")
    }
}
