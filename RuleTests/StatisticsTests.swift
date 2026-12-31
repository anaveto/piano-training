import Foundation
import Testing

/// The time that counts as practice, and what is kept of it.
@MainActor struct StatisticsTests {
    let folder = scratch.appending(path: UUID().uuidString)
    init() { begin() }

    /// From key to key it counts, for its training alone; a longer silence does not, and 45 seconds are told as one minute. The next start has it.
    @Test func timeOfPractice() {
        let statistics = Statistics(folder.appending(path: "statistics")), begin = Date.now
        for second in stride(from: 0.0, through: 40, by: 5) { statistics.practise(.notes, now: begin + second) }
        statistics.rest(now: begin + 45)
        statistics.practise(.notes, now: begin + 100)
        #expect(statistics.practise(.notes, now: begin + 100 + Double(statistics.idle) + 1) == 0)
        statistics.rest(now: begin + 101 + Double(statistics.idle))
        #expect(statistics.seconds(.notes, on: .practice) == 45 && statistics.seconds(.chords, on: .practice) == 0)
        #expect(spoken(45) == "1 min" && spoken(0) == "0 min" && spoken(20) == "< 1 min" && spoken(48 * 60) == "48 min")
        statistics.flush()
        #expect(Statistics(folder.appending(path: "statistics")).seconds(.notes, on: .practice) == 45)
    }

    @Test(arguments: [(0.0, "0 min"), (29, "< 1 min"), (30, "1 min"), (3569, "59 min"), (3570, "1 h"), (3900, "1 h 5 min"), (7200, "2 h")]) func timeIsToldInMinutesAndHours(_ seconds: Double, _ words: String) {
        #expect(spoken(seconds) == words)
    }

    /// While it is played, as the home screen shows it once the page is left.
    @Test func whatRunsNowCountsForToday() {
        let statistics = Statistics(folder.appending(path: "statistics")), begin = Date.now
        statistics.practise(.keys, now: begin)
        statistics.practise(.keys, now: begin + 4)
        #expect(statistics.today(.keys, now: begin + 7) == 7 && statistics.today(.notes, now: begin + 7) == 0)
        statistics.rest(now: begin + 7)
        #expect(statistics.today(.keys, now: begin + 20) == 7 && statistics.seconds(.keys, on: .practice) == 7)
    }

    // MARK: Targets

    @Test(arguments: [(Subject.notes, Double?.some(600)), (.chords, 600), (.keys, 600), (.rhythm, nil), (.technique, nil)]) func theFirstThreeTrainingsBeginWithTenMinutes(_ subject: Subject, _ seconds: Double?) {
        #expect(Statistics(folder.appending(path: "statistics")).target(subject) == seconds)
    }

    @Test func aTargetThatIsSetIsKeptAndNoneIsNone() {
        Statistics(folder.appending(path: "statistics")).targets = ["keys": 0, "rhythm": 5]
        let next = Statistics(folder.appending(path: "statistics"))
        #expect(next.target(.keys) == nil && next.target(.rhythm) == 300 && next.target(.notes) == 600)
    }

    @Test(arguments: [(599.0, 10, false), (600, 10, true), (6000, 0, false)]) func aTargetIsReachedWithItsLastSecond(_ seconds: Double, _ minutes: Int, _ isReached: Bool) throws {
        let statistics = try practised([0: [.keys: seconds]])
        statistics.targets = ["keys": minutes]
        #expect(statistics.isReached(.keys, on: .practice) == isReached)
    }

    // MARK: Days

    /// `back`: how many days ago there was practice.
    @Test(arguments: [([], 0, 0), ([0], 1, 1), ([1], 1, 1), ([2], 0, 1), ([0, 1, 2], 3, 3), ([1, 2], 2, 2), ([0, 2, 3, 4], 1, 3), ([3, 4, 5, 6, 40], 0, 4)])
    func daysInARowGoOnUntilADayIsLeftOut(_ back: [Int], _ now: Int, _ longest: Int) throws {
        #expect(try practised(Dictionary(uniqueKeysWithValues: back.map { ($0, [Subject.keys: 60.0]) })).streak() == (now, longest))
    }

    @Test func aDayWithAnswersAloneIsOneWithPractice() throws {
        let statistics = try practised(["2026-03-03": [.keys: 60], "2026-03-04": [.keys: 0]], ["2026-03-01": ["keys 22": Tally(points: 0, count: 1)], "2026-03-02": [:]])
        #expect(statistics.practised.map(Statistics.name) == ["2026-03-01", "2026-03-03"])
    }

    /// One of these days has 23 hours, one 25.
    @Test(arguments: [(3, 31, ["2026-03-27", "2026-03-28", "2026-03-29", "2026-03-30", "2026-03-31"]), (10, 27, ["2026-10-23", "2026-10-24", "2026-10-25", "2026-10-26", "2026-10-27"])])
    func noDayIsLostWhenTheClocksChange(_ month: Int, _ day: Int, _ names: [String]) throws {
        try inLondon {
            let now = moment(2026, month, day, 23), days = Statistics.last(5, now: now)
            #expect(days.map(Statistics.name) == names && days.allSatisfy { Calendar.current.component(.hour, from: $0) == 0 })
            let statistics = try practised(Dictionary(uniqueKeysWithValues: names.map { ($0, [Subject.keys: 60.0]) }))
            #expect(statistics.streak(now: now) == (5, 5) && statistics.seconds(.keys, days) == 300)
            #expect(PracticeSpan.all.days(statistics, now: now) == days)
        }
    }

    @Test(arguments: [(10, 23, 59, 10), (11, 0, 30, 10), (11, 3, 59, 10), (11, 4, 0, 11), (11, 12, 0, 11)]) func aDayOfPracticeEndsAtFourInTheNight(_ day: Int, _ hour: Int, _ minute: Int, _ own: Int) {
        #expect(Statistics.name(moment(2026, 3, day, hour, minute).ofPractice) == Statistics.name(moment(2026, 3, own)))
    }

    @Test(arguments: [(0, 0, 11), (6, 5, 10), (6, 6, 11)]) func orAtTheHourThatIsSet(_ begins: Int, _ hour: Int, _ own: Int) {
        UserDefaults.standard.set(begins, forKey: "dayBegins")
        #expect(Statistics.name(moment(2026, 3, 11, hour).ofPractice) == Statistics.name(moment(2026, 3, own)))
    }

    /// In March that night has an hour less, in October one more.
    @Test(arguments: [(3, 29, 3, 59, 28), (3, 29, 4, 0, 29), (10, 25, 3, 59, 24), (10, 25, 4, 0, 25)]) func theDayBeginsAtFourWhenTheClocksChange(_ month: Int, _ day: Int, _ hour: Int, _ minute: Int, _ own: Int) {
        inLondon { #expect(Statistics.name(moment(2026, month, day, hour, minute).ofPractice) == Statistics.name(moment(2026, month, own))) }
    }

    /// From five to four until ten past four, a key every twenty seconds.
    @Test func whoPlaysOnPastThatHourIsStillInTheDayBefore() {
        let statistics = Statistics(folder.appending(path: "statistics")), begin = moment(2026, 3, 11, 3, 55)
        for second in stride(from: 0.0, through: 900, by: 20) { statistics.practise(.keys, now: begin + second) }
        statistics.rest(now: begin + 900)
        #expect(statistics.times == ["2026-03-10": ["keys": 900]])
        #expect(Statistics.name(.practice(at: begin + 900 + 1799)) == "2026-03-10" && Statistics.name(.practice(at: begin + 900 + 1800)) == "2026-03-11")
    }

    /// The day turns between two answers: here by the hour at which it begins, since the clock cannot be set.
    @Test func answersOnBothSidesOfANewDayAreCountedOnTheirOwn() {
        UserDefaults.standard.set(24, forKey: "dayBegins")
        let statistics = Statistics(folder.appending(path: "statistics"))
        statistics.begin(.notes)
        statistics.add(.notes, [("60", false), ("62", true)])
        UserDefaults.standard.set(0, forKey: "dayBegins")
        statistics.add(.notes, [("60", true)])
        #expect(statistics.session(.notes) == ["60": Tally(points: 1, count: 2), "62": Tally(points: 1, count: 1)])
        #expect(statistics.history(.notes).map(\.tallies) == [["60": Tally(points: 0, count: 1), "62": Tally(points: 1, count: 1)], ["60": Tally(points: 1, count: 1)]])
        statistics.flush()
        #expect(Statistics(folder.appending(path: "statistics")).allTime(.notes) == statistics.session(.notes))
    }

    // MARK: Errors

    /// A note counts in whichever octave; what the app does not know any more is left out.
    @Test func theMostErrorsComeFirst() {
        let rows = Subject.notes.ranked(["60": Tally(points: 1, count: 2), "72": Tally(points: 0, count: 1), "62": Tally(points: 0, count: 2), "65": Tally(points: 3, count: 4), "64": Tally(points: 3, count: 4), "nothing": Tally(points: 0, count: 9)])
        #expect(rows.map { "\($0.name) \($0.tally.errors) of \($0.tally.count)" } == ["D 2.0 of 2", "C 2.0 of 3", "E 1.0 of 4", "F 1.0 of 4"])
    }
}
