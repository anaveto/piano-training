import Foundation
import Testing

/// A moment by the clock on the wall.
func moment(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date { Calendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))! }

/// Where the clocks are put forward on 29 March 2026 and back on 25 October.
@MainActor func inLondon(_ body: () throws -> Void) rethrows {
    let own = NSTimeZone.default
    defer { NSTimeZone.default = own }
    NSTimeZone.default = TimeZone(identifier: "Europe/London")!
    try body()
}

/// Seconds of each training by the name of the day, and the answers of some of the days.
@MainActor func practised(_ days: [String: [Subject: Double]], _ answers: [String: [String: Tally]] = [:]) throws -> Statistics {
    let folder = scratch.appending(path: UUID().uuidString), own = folder.appending(path: "statistics")
    try FileManager.default.createDirectory(at: own, withIntermediateDirectories: true)
    try JSONEncoder().encode(days.mapValues { Dictionary(uniqueKeysWithValues: $0.map { ($0.rawValue, $1) }) }).write(to: folder.appending(path: "times.json"))
    for (day, all) in answers { try JSONEncoder().encode(all).write(to: own.appending(path: day + ".json")) }
    return Statistics(own)
}

/// By how many days ago.
@MainActor func practised(_ days: [Int: [Subject: Double]], _ answers: [Int: [String: Tally]] = [:]) throws -> Statistics {
    func name(_ back: Int) -> String { Statistics.name(Statistics.last(back + 1)[0]) }
    return try practised(Dictionary(uniqueKeysWithValues: days.map { (name($0), $1) }), Dictionary(uniqueKeysWithValues: answers.map { (name($0), $1) }))
}

/// The minutes: of the last seven days on the home screen, and of a week, a month, a year and all time on the page of all statistics.
@MainActor struct PracticeTimeTests {
    init() { begin() }

    private func week(_ subjects: [Subject], _ days: [Int: [Subject: Double]], targets: [String: Int] = ["notes": 0, "chords": 0, "keys": 0]) throws -> PracticeWeek {
        let statistics = try practised(days)
        statistics.targets = targets
        return PracticeWeek(statistics: statistics, subjects: subjects)
    }

    // MARK: The last seven days

    @Test func theLastDayIsTodayAndTheOthersHaveTheirNames() throws {
        let own = try week([.keys], [:]), days = Statistics.last(7, now: moment(2026, 3, 11))
        #expect(days.map { own.name($0, days) } == ["Thu", "Fri", "Sat", "Sun", "Mon", "Tue", "Today"])
    }

    @Test(arguments: [(0.0, "–"), (20, "< 1 min"), (2700, "45 min"), (3569, "59 min"), (3570, "1:00 h"), (3900, "1:05 h"), (36300, "10:05 h")])
    func theTimeOfADayHasRoomInItsColumn(_ seconds: Double, _ words: String) throws {
        #expect(try week([.keys], [0: [.keys: seconds]]).total(Statistics.last(1)[0]) == words)
    }

    @Test func aDayHasTheTimeOfAllTrainingsThatAreShown() throws {
        let own = try week([.keys, .rhythm], [0: [.keys: 600, .rhythm: 300, .technique: 6000], 1: [.keys: 60]])
        #expect(own.total(Statistics.last(1)[0]) == "15 min")
    }

    @Test(arguments: [(0.0, "0 of 5 min"), (299, "4 of 5 min"), (300, "5 of 5 min"), (415, "6 of 5 min")])
    func todayStandsBesideItsTargetInFullMinutes(_ seconds: Double, _ words: String) throws {
        #expect(try week([.rhythm], [0: [.rhythm: seconds], 1: [.rhythm: 6000]], targets: ["rhythm": 5]).today(.rhythm) == words)
    }

    @Test(arguments: [(0.0, nil), (20, "< 1 min"), (480, "8 min")])
    func withoutATargetOnlyWhatWasPractisedStandsThere(_ seconds: Double, _ words: String?) throws {
        #expect(try week([.rhythm], [0: [.rhythm: seconds]]).today(.rhythm) == words)
    }

    /// Read out it has its name, and says what the check mark shows.
    @Test(arguments: [(299.0, "Today Rhythm: 4 of 5 min"), (300, "Today Rhythm: 5 of 5 min, reached")]) func whatIsReadOutOfToday(_ seconds: Double, _ words: String) throws {
        let own = try week([.rhythm], [0: [.rhythm: seconds], 1: [.rhythm: 600]], targets: ["rhythm": 5, "keys": 0])
        #expect(own.spokenToday(.rhythm) == words && own.spokenToday(.keys) == nil)
        #expect(own.spokenWeek(.rhythm, Statistics.last(7)) == "7 days Rhythm: 15 min")
    }

    @Test(arguments: [(0.0, 0.0), (150, 0.5), (300, 1), (900, 1)])
    func theBarIsFullAtTheTargetAndGoesNoFurther(_ seconds: Double, _ share: Double) throws {
        #expect(try week([.rhythm], [0: [.rhythm: seconds]], targets: ["rhythm": 5]).way(.rhythm) == share)
    }

    @Test func withoutATargetThereIsNoBar() throws {
        #expect(try week([.rhythm], [0: [.rhythm: 300]]).way(.rhythm) == nil)
    }

    @Test func aCategoryHasTheTimeOfItsTrainingsInSevenDaysAndNoMore() throws {
        let own = try week([.keys, .leads, .rhythm], [0: [.keys: 600, .rhythm: 60], 6: [.keys: 600, .leads: 1200], 7: [.keys: 6000]])
        #expect(own.sum([.keys, .leads], Statistics.last(7)) == "40 min")
    }

    /// Those without practice keep their place beside the others.
    @Test func upToFourTrainingsStandSideBySide() throws {
        let days = Statistics.last(7), bars = try week([.keys, .notes, .chords, .rhythm, .technique], [0: [.keys: 600, .notes: 300], 2: [.chords: 900, .rhythm: 120]]).bars(days)
        #expect(!bars.isStacked && bars.most == 900 && bars.parts.count == 35)
        #expect(bars.parts.filter { $0.seconds > 0 }.map { "\($0.subject) \($0.seconds)" } == ["chords 900.0", "rhythm 120.0", "keys 600.0", "notes 300.0"])
        #expect(bars.parts.filter { $0.seconds > 0 }.map(\.start) == [days[4], days[4], days[6], days[6]])
    }

    /// Only those with practice, and the highest bar is that of a whole day.
    @Test func fiveTrainingsStandOnEachOther() throws {
        let bars = try week([.keys, .notes, .chords, .rhythm, .technique, .solo], [0: [.keys: 600, .notes: 300, .chords: 100], 2: [.rhythm: 700, .technique: 200]]).bars(Statistics.last(7))
        #expect(bars.isStacked && bars.most == 1000 && bars.parts.count == 35 && !bars.parts.contains { $0.subject == .solo })
    }

    @Test(arguments: [(299.0, 5, false), (300, 5, true), (299, 0, true)])
    func aBarIsPaleBelowTheTargetOfItsDay(_ seconds: Double, _ target: Int, _ isFull: Bool) throws {
        let bars = try week([.keys], [3: [.keys: seconds]], targets: ["keys": target]).bars(Statistics.last(7))
        #expect(bars.parts.filter { $0.seconds > 0 }.map(\.isFull) == [isFull])
    }

    @Test(arguments: [(0.0, nil), (29, "<1"), (30, "1"), (400, "7")])
    func besideEachOtherEveryBarHasItsMinutes(_ seconds: Double, _ words: String?) {
        #expect(PracticeWeek.Bars(isStacked: false, most: 3000, parts: []).number(.init(start: .now, subject: .keys, seconds: seconds)) == words)
    }

    /// `most`: of the highest day, though ten minutes are the least that the chart shows.
    @Test(arguments: [(180.0, 1200.0, nil), (181, 1200, "3"), (90, 100, nil), (91, 100, "2")])
    func onEachOtherOnlyAPartThatIsHighEnoughHasThem(_ seconds: Double, _ most: Double, _ words: String?) {
        #expect(PracticeWeek.Bars(isStacked: true, most: most, parts: []).number(.init(start: .now, subject: .keys, seconds: seconds)) == words)
    }

    @Test(arguments: [(0.0, 10.0), (300, 10), (3000, 56)]) func theChartHasRoomOverItsHighestBar(_ most: Double, _ top: Double) {
        #expect(abs(PracticeWeek.Bars(isStacked: false, most: most, parts: []).top - top) < 0.001)
    }

    @Test(arguments: [(["notes": 0, "chords": 0, "keys": 0], false), (["notes": 0, "chords": 0, "keys": 5], true)])
    func paleBarsAreExplainedWhereThereIsATarget(_ targets: [String: Int], _ isThere: Bool) throws {
        #expect(try week([.keys], [:], targets: targets).hasTargets == isThere)
    }

    /// Sight reading has a target and is not on the home screen.
    @Test func aTargetOfATrainingThatIsNotShownExplainsNothing() throws {
        #expect(try !week([.rhythm], [0: [.rhythm: 60]], targets: ["notes": 0, "chords": 0, "keys": 10]).hasTargets)
    }

    // MARK: All statistics

    /// By the calendar: from the first day of the month eleven months before; all time from the first day with practice.
    @Test(arguments: [(PracticeSpan.week, "2026-03-09", 7), (.month, "2026-02-14", 30), (.year, "2025-04-01", 349), (.all, "2024-12-31", 440)])
    func eachSpanBeginsAtItsDayAndEndsToday(_ span: PracticeSpan, _ first: String, _ count: Int) throws {
        let days = span.days(try practised(["2024-12-31": [.keys: 60], "2026-01-10": [.keys: 60]]), now: moment(2026, 3, 15, 18))
        #expect(Statistics.name(days[0]) == first && days.count == count && Statistics.name(days.last!) == "2026-03-15")
    }

    /// Nothing yet, or only days ahead of today: the clock was wrong when they were played.
    @Test(arguments: [[:], ["2026-03-20": [Subject.keys: 60.0]]]) func allTimeHasTodayAtLeast(_ days: [String: [Subject: Double]]) throws {
        #expect(PracticeSpan.all.days(try practised(days), now: moment(2026, 3, 15)).map(Statistics.name) == ["2026-03-15"])
    }

    @Test func aYearIsShownByMonthsInTheirOrder() throws {
        let days = PracticeSpan.year.days(try practised([String: [Subject: Double]]()), now: moment(2026, 3, 15)), parts = PracticeSpan.year.parts(days)
        #expect(parts.map { Statistics.name($0.start) } == ["2025-04-01", "2025-05-01", "2025-06-01", "2025-07-01", "2025-08-01", "2025-09-01", "2025-10-01", "2025-11-01", "2025-12-01", "2026-01-01", "2026-02-01", "2026-03-01"])
        #expect(parts.map(\.days.count) == [30, 31, 30, 31, 31, 30, 31, 30, 31, 31, 28, 15])
    }

    @Test(arguments: [PracticeSpan.week, .month]) func aWeekAndAMonthAreShownByDays(_ span: PracticeSpan) {
        let days = Statistics.last(7, now: moment(2026, 3, 15)), parts = span.parts(days)
        #expect(parts.map(\.start) == days && parts.map(\.days) == days.map { [$0] })
    }

    @Test(arguments: [(PracticeSpan.week, "Sun, Mar 1"), (.month, "Sun, Mar 1"), (.year, "March 2026"), (.all, "March 2026")])
    func aLineIsNamedByItsDayOrItsMonth(_ span: PracticeSpan, _ words: String) {
        #expect(span.name(moment(2026, 3, 1)) == words)
    }

    /// `bars`: days or months.
    @Test(arguments: [(PracticeSpan.week, 7, Calendar.Component.day, 1), (.month, 30, .day, 5), (.year, 12, .month, 1), (.all, 1, .month, 1), (.all, 36, .month, 3)])
    func theDatesUnderTheChartHaveRoom(_ span: PracticeSpan, _ bars: Int, _ unit: Calendar.Component, _ count: Int) {
        #expect(span.step(bars) == (unit, count))
    }

    /// Thirty minutes on two of seven days, and one with an answer alone.
    @Test func theTimeIsToldInAllAndOnAverage() throws {
        let statistics = try practised([0: [.keys: 600], 2: [.keys: 300, .notes: 900], 7: [.keys: 6000]], [4: ["keys 22": Tally(points: 1, count: 1)]])
        #expect(statistics.sums(Statistics.last(7)).map { "\($0.name): \($0.value)" } == ["In all: 30 min", "Days with practice: 3 of 7", "On average, on a day with practice: 15 min", "The most in one day: 20 min", "Days in a row: 1 now, 1 at most"])
    }

    @Test func beforeTheFirstPracticeAllOfItIsNothing() throws {
        #expect(try practised([Int: [Subject: Double]]()).sums(Statistics.last(30)).map(\.value) == ["0 min", "0 of 30", "0 min", "0 min", "0 now, 0 at most"])
    }

    /// `reached`: with a target of ten minutes.
    @Test(arguments: [([0: 599.0], "0 days"), ([0: 600], "1 day"), ([0: 600, 1: 700, 2: 60, 7: 700], "2 days")])
    func aTrainingTellsOnHowManyOfTheseDaysItsTargetWasReached(_ days: [Int: Double], _ reached: String) throws {
        let statistics = try practised(days.mapValues { [.keys: $0] })
        #expect(statistics.facts(.keys, Statistics.last(7), Course(.keys, Settings(), scratch.appending(path: UUID().uuidString)))[1] == ("Target reached", reached))
    }

    @Test func aTrainingTellsItsTimeAndItsAnswersOfTheseDays() throws {
        let statistics = try practised([0: [.keys: 600], 1: [.keys: 300], 8: [.keys: 6000]], [0: ["keys 22": Tally(points: 1.5, count: 2), "notes 60": Tally(points: 1, count: 1)], 1: ["keys 9": Tally(points: 1.5, count: 2)], 8: ["keys 22": Tally(points: 0, count: 90)]])
        let course = Course(.keys, Settings(), scratch.appending(path: UUID().uuidString)), facts = statistics.facts(.keys, Statistics.last(7), course)
        #expect(facts.map { "\($0.name): \($0.value)" } == ["Time: 15 min", "Target reached: 1 day", "Notes: 4", "Right: 75%", "Known now: \(course.standing)"])
    }

    @Test func aTrainingWithoutTargetAndAnswersSaysSo() throws {
        let facts = try practised([Int: [Subject: Double]]()).facts(.rhythm, Statistics.last(7), Course(.rhythm, Settings(), scratch.appending(path: UUID().uuidString)))
        #expect(facts.prefix(4).map(\.value) == ["0 min", "–", "0", "–"])
    }

    @Test(arguments: [(Subject.notes, "Answers"), (.chords, "Answers"), (.byEar, "Answers"), (.shift, "Answers"), (.theory, "Answers"), (.mistakes, "Answers"), (.rapid, "Answers"), (.performing, "Takes"), (.keys, "Notes"), (.rhythm, "Notes"), (.passages, "Notes"), (.fingers, "Notes"), (.others, "Notes")])
    func whatIsPlayedIsCountedInNotes(_ subject: Subject, _ word: String) throws {
        #expect(try practised([Int: [Subject: Double]]()).facts(subject, [], Course(subject, Settings(), scratch.appending(path: UUID().uuidString)))[2].name == word)
    }

    @Test func theDaysWithPracticeStandThereTheLastOneFirst() throws {
        let statistics = try practised([0: [.keys: 600], 2: [.notes: 60, .keys: 0], 3: [.keys: 0]]), days = Statistics.last(7)
        #expect(statistics.shown(PracticeSpan.week.parts(days)).map(\.start) == [days[6], days[4]])
    }

    @Test func aDayNamesWhatWasPractisedInTheOrderOfTheHomeScreen() throws {
        let statistics = try practised([0: [.technique: 600, .keys: 3900, .notes: 0]]), days = Statistics.last(1)
        #expect(statistics.trained(days).map(\.words) == ["Sight reading 1 h 5 min", "Scales and exercises 10 min"])
        #expect(statistics.seconds(days) == 4500)
    }

    @Test(arguments: [(5.0, 1.0), (6, 5), (25, 5), (26, 10), (75, 15), (76, 30), (300, 60), (6000, 1200), (6001, 3000)])
    func theChartOfMinutesHasFiveLinesAtMost(_ most: Double, _ step: Double) {
        #expect(Statistics.step(upTo: most) == step)
    }

    /// The highest day reaches the top; with hardly any practice the chart still goes to five minutes.
    @Test(arguments: [([:], 5.0), ([0: [.keys: 120]], 5), ([0: [.keys: 600, .rhythm: 300], 1: [.keys: 300]], 15)] as [([Int: [Subject: Double]], Double)]) func howFarTheChartGoes(_ days: [Int: [Subject: Double]], _ top: Double) throws {
        let statistics = try practised(days)
        #expect(PracticeSpan.week.top(PracticeSpan.week.parts(PracticeSpan.week.days(statistics)), statistics) == top)
    }
}
