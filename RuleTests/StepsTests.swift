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
    /// A day after `fails` days with a mistake, from 60.
    private func later(_ fails: Int, upTo limit: Int, _ push: Push = Push()) -> [String] { day(Climb(day: 9, start: 60, before: 100, old: 100, fails: fails, reads: false, push), upTo: limit, push) }
    private func new(least: Int = 0, per: Double = 1, most: Int = 480, _ push: Push = Push()) -> Climb { Climb(day: 1, start: Int(60 * per), most: most, least: least, per: per, reads: false, push) }

    /// "this chord progression is literally just playing c four times": what goes well at once is through in four rounds, however many notes a beat has.
    @Test(arguments: [1.0, 1.5, 2, 4]) func neverAMistake(_ per: Double) { #expect(day(new(per: per), upTo: 500) == ["60", "80", "100", "120"]) }

    /// "after the failure point is reached in an exercise, you do four free tempo rounds, get one clean round at the pre-failure tempo, and then put it away for the day."
    @Test(arguments: [(75, ["60", "80x", "60"]), (110, ["60", "80", "100", "120x", "100"]), (62, ["60", "80x", "60"])]) func upToTheLimit(_ limit: Int, _ rounds: [String]) { #expect(day(new(), upTo: limit) == rounds) }

    /// "I failed 70, did the four free tempo rounds, dropped to 60, passed, and instead of ending the exercise it tried 65": a rhythm on the day after its first mistake, round by round.
    @Test func putAwayAfterTheFailure() {
        let push = Push()
        var climb = Climb(day: 2, start: 60, before: 60, old: 80, fails: 1, least: 60, reads: false, push), rounds: [Climb.Round] = []
        while !climb.isOver, rounds.count < 50 {
            rounds.append(climb.round)
            _ = climb.count(climb.round == .graded(70) ? .mistake : climb.round == .graded(60) ? .clean : climb.round == .graded(65) ? .mistake : .free, push)
        }
        #expect(rounds == [.graded(60), .graded(70), .free(1, of: 4), .free(2, of: 4), .free(3, of: 4), .free(4, of: 4), .graded(60)])
        #expect(climb.kept?.tempo == 60 && climb.kept?.limit == 70 && climb.kept?.isOver == true)
    }

    /// The tempo before the failure goes wrong as well: slower, by 5 after the second mistake of the day, and clean there it is put away.
    @Test func theTempoBeforeItToo() { #expect(day(new(), upTo: 110, slips: [3, 4]) == ["60", "80", "100", "120x", "100x", "95"]) }

    /// The last step goes to the goal and not beyond it.
    @Test func theLastStep() { #expect(day(new(most: 90), upTo: 500) == ["60", "80", "90"]) }

    /// The steps and the clean rounds at the end are what is set.
    @Test func asItIsSet() {
        var push = Push()
        (push.steps.first, push.steps.second, push.steps.third) = (30, 15, 3)
        #expect(day(new(push), upTo: 100, push) == ["60", "90", "120x", "90"])
        #expect(later(1, upTo: 100, push) == ["60", "75", "90", "105x", "90"] && later(2, upTo: 65, push) == ["60", "63", "66x", "63"])
        push = Push()
        push.again = 3
        #expect(day(new(push), upTo: 75, push) == ["60", "80x", "60", "60", "60"])
    }

    /// One that was never clean goes down in large steps, and is put away at the third failure; one that has a slowest tempo is tried there once more, and then put away.
    @Test(arguments: [(0, ["60x", "40x", "20x"]), (40, ["60x", "40x", "40x"]), (60, ["60x", "60x"])]) func neverClean(_ least: Int, _ rounds: [String]) { #expect(day(new(least: least), upTo: 0) == rounds) }

    /// "20, 4 free", away till tomorrow: where no slowest tempo is set, a mistake as slowly as the app plays ends the day at once, on each day. Only a slowest tempo that is set is tried once more.
    @Test(arguments: [(0, 20, ["20x"]), (60, 60, ["60x", "60x"])]) func neverCleanTheNextDay(_ least: Int, _ tried: Int, _ rounds: [String]) {
        #expect(day(Climb(day: 2, start: 60, tried: tried, least: least, reads: false, Push()), upTo: 0) == rounds)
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

    /// "first try go by 20s. second try by 10s. third try by 5s": a try is a day, and ends at its mistake. A day without one leaves the steps as they are.
    @Test func eachDayInSmallerSteps() throws {
        let speeds = Speeds.shared, push = Push()
        var days: [[String]] = []
        for (number, limit) in [75, 500, 75, 75].enumerated() {
            speeds.today = { number + 1 }
            var climb = try #require(speeds.climb("own", [0], start: 60, push)), rounds: [String] = []
            climb.beginBeat()
            while !climb.isOver, rounds.count < 50 {
                guard case .graded(let now) = climb.round else { _ = climb.count(.free, push); continue }
                rounds.append("\(now)\(now <= limit ? "" : "x")")
                _ = climb.count(now <= limit ? .clean : .mistake, push)
                _ = speeds.keep(climb, of: "own", clean: now <= limit ? now : nil)
            }
            days.append(rounds)
        }
        #expect(days[0] == ["60", "80x", "60"])
        // From 60 % of the limit, by 10 to the end; the next one from there by 10 as well, since nothing went wrong, and the last one by 5.
        #expect(days[1] == ["48", "58", "68", "78", "88", "98", "108", "118", "120"])
        #expect(days[2] == ["72", "82x", "72"])
        let last = days[3].compactMap { Int($0.replacing("x", with: "")) }
        #expect(last.count > 2 && last.count == days[3].count && last[1] - last[0] == 5 && days[3].last?.hasSuffix("x") == false, "\(days[3])")
    }

    /// Kept by version 39, which did not count the days: one whose last day ended at a mistake had one try, one that never failed had none. What was open there after a mistake ends with its clean round.
    @Test func fromVersion39() throws {
        func last(_ text: String) throws -> Int { try JSONDecoder().decode(Speeds.Last.self, from: Data(text.utf8)).failed }
        #expect(try last(#"{"tempo":70,"day":1,"isOver":true,"limit":80}"#) == 1)
        #expect(try last(#"{"tempo":0,"day":1,"isOver":true,"tried":40}"#) == 1)
        #expect(try last(#"{"tempo":120,"day":1,"isOver":true}"#) == 0)
        var open = new()
        for turn in [Climb.Turn.clean, .mistake, .free, .free, .free, .free] { _ = open.count(turn, Push()) }
        var old = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(open)) as? [String: Any])
        old["left"] = nil
        #expect(day(try JSONDecoder().decode(Climb.self, from: JSONSerialization.data(withJSONObject: old)), upTo: 500) == ["60"])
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

    /// Where the tempo follows what is right, it goes up by 20 until something was too fast, which gets slower, and no faster again on that day; on the days after it by 10, and after a second such day by 5 at the most.
    @Test func leadSheets() {
        let course = Course(.leads, Settings(), scratch.appending(path: UUID().uuidString)), item = course.path[0], name = Leads.group(item), pace = Leads.pace(name)
        func steps(on day: Int, _ shares: [Double]) -> [Double] {
            course.today = { day }
            return shares.map { let old = course.tempo(harmony: name); course.played(harmony: item, share: $0); return (course.tempo(harmony: name) - old) / pace }
        }
        let first = steps(on: 1, [1, 1, 0.3, 1, 1]), second = steps(on: 2, [1, 0.3, 1]), third = steps(on: 3, [1])
        #expect(abs(first[0] - 20) < 0.01 && abs(first[1] - 20) < 0.01 && first[2] < 0 && first[3] == 0 && first[4] == 0, "\(first)")
        #expect(abs(second[0] - 10) < 0.01 && second[1] < 0 && second[2] == 0, "\(second)")
        #expect(third[0] > 0 && third[0] < 5.01, "\(third)")
    }

    /// The bars of a rhythm in real pieces have no climb of their own: no faster again on the day on which one was too fast.
    @Test func rhythmsWithoutAClimb() throws {
        let course = Course(.rhythm, Settings(), scratch.appending(path: UUID().uuidString)), item = try #require(course.path.first { $0.hasSuffix(":\(Rhythm.piece)") || $0.hasSuffix(":3") })
        func tempos(on day: Int, _ shares: [Double]) -> [Double] { course.today = { day }; return shares.map { course.played(rhythm: item, share: $0, staves: [$0, $0], alone: false); return course.tempo(rhythm: item) } }
        let first = tempos(on: 1, [1, 0.3, 1]), next = tempos(on: 2, [1])
        #expect(first[1] < first[0] && first[2] == first[1] && next[0] > first[2], "\(first) \(next)")
    }
}
