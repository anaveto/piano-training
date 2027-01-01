import Foundation
import Testing

/// The lists of errors beside a training and on its page of progress, and the level that is read.
@MainActor struct ErrorRowsTests {
    init() { begin() }

    private func words(_ rows: [(name: String, tally: Tally)]) -> [String] { rows.map { "\($0.name): \($0.tally.wrong)" } }

    @Test func theSessionAndAllTimeHaveTheirOwnErrors() throws {
        let statistics = try practised([:], [1: ["notes 60": Tally(points: 1, count: 4)]])
        statistics.begin(.notes)
        statistics.add(.notes, [("62", false), ("64", true)])
        #expect(words(statistics.errors(.notes, all: false, told: nil, rows: 5)) == ["D: 1 of 1"])
        #expect(words(statistics.errors(.notes, all: true, told: nil, rows: 5)) == ["C: 3 of 4", "D: 1 of 1"])
        #expect(words(statistics.errors(.notes, all: true, told: nil, rows: 1)) == ["C: 3 of 4"])
    }

    /// While a question is open the list is that of before.
    @Test func anOpenQuestionChangesNothingInTheList() throws {
        let statistics = try practised([Int: [Subject: Double]](), [:]), told = ListsBefore(session: ["62": Tally(points: 0, count: 2)], all: ["64": Tally(points: 0, count: 3)], learning: [], steps: [:])
        statistics.begin(.notes)
        statistics.add(.notes, [("60", false)])
        #expect(words(statistics.errors(.notes, all: false, told: told, rows: 5)) == ["D: 2 of 2"])
        #expect(words(statistics.errors(.notes, all: true, told: told, rows: 5)) == ["E: 3 of 3"])
    }

    @Test func anEmptyListSaysWhenTheErrorsCome() throws {
        let statistics = try practised([Int: [Subject: Double]](), [:]), told = ListsBefore(session: [:], all: [:], learning: [], steps: [:])
        statistics.begin(.notes)
        #expect(statistics.noErrors(.notes, told: nil) == "No errors yet")
        #expect(statistics.noErrors(.notes, told: told) == "No errors yet")
        statistics.add(.notes, [("60", false)])
        #expect(statistics.noErrors(.notes, told: told) == "Shown in a pause: here they would tell the answer")
        #expect(statistics.noErrors(.notes, told: nil) == "No errors yet")
    }

    @Test(arguments: [(Tally(points: 0, count: 0), nil, "0 of 0"), (Tally(points: 1.5, count: 2), "75%", "0.5 of 2"), (Tally(points: 1, count: 4), "25%", "3 of 4"), (Tally(points: 3, count: 3), "100%", "0 of 3")])
    func answersAreToldAsRightAndAsWrong(_ tally: Tally, _ right: String?, _ wrong: String) {
        #expect(tally.right == right && tally.wrong == wrong)
    }

    @Test(arguments: [(Subject.notes, ["C", "F♯"], false), (.notes, ["C", "m7 chord"], true), (.chords, ["C♯m7♭5"], false), (.keys, ["C♯ minor"], false), (.technique, ["A"], true)])
    func namesThatAreLongHaveMoreRoom(_ subject: Subject, _ names: [String], _ isLong: Bool) {
        #expect(subject.hasLongNames(names) == isLong)
    }

    // MARK: The page of progress

    private func notes() throws -> Statistics {
        try practised([:], ["2026-03-01": ["notes 60": Tally(points: 1, count: 4), "notes 62": Tally(points: 3, count: 4)], "2026-03-03": ["notes 72": Tally(points: 1, count: 1)], "2026-03-04": ["notes 62": Tally(points: 1, count: 2)]])
    }

    @Test func allAnswersAreToldInOneLine() throws {
        let sums = AnswerSums(statistics: try notes(), subject: .notes)
        #expect(sums.total == "All time: 55% right of 11" && sums.heading == "Right by day")
        #expect(sums.points.map { "\(Statistics.name($0.day)) \($0.value)" } == ["2026-03-01 0.5", "2026-03-03 1.0", "2026-03-04 0.5"])
    }

    /// In whichever octave; a day without it has no point.
    @Test func aChosenRowIsToldByItself() throws {
        let sums = AnswerSums(statistics: try notes(), subject: .notes, chosen: "C")
        #expect(sums.total == "All time: 40% right of 5" && sums.heading == "Right by day: C")
        #expect(sums.points.map { "\(Statistics.name($0.day)) \($0.value)" } == ["2026-03-01 0.25", "2026-03-03 1.0"])
    }

    @Test func withoutAnswersThePageSaysSo() throws {
        let sums = AnswerSums(statistics: try practised([Int: [Subject: Double]](), [:]), subject: .notes)
        #expect(sums.total == "No answers yet" && sums.points.isEmpty && sums.parts.isEmpty)
    }

    @Test(arguments: [(String?.none, String?.some("C")), ("C", nil), ("D", "C")]) func aTapOnARowChoosesItAndASecondOneAll(_ chosen: String?, _ then: String?) throws {
        #expect(AnswerSums(statistics: try notes(), subject: .notes, chosen: chosen).tapped("C") == then)
    }

    private func theory() throws -> Statistics {
        try practised([:], ["2026-03-01": ["theory numeral:major:V7/ii": Tally(points: 1, count: 2), "theory signature:22": Tally(points: 2, count: 2)], "2026-03-02": ["theory home:22": Tally(points: 0, count: 1)]])
    }

    @Test func theoryIsAlsoToldByWhatIsAsked() throws {
        #expect(words(AnswerSums(statistics: try theory(), subject: .theory).parts) == ["Play what is named: 1 of 4", "Find it in real pieces: 1 of 1"])
        #expect(try AnswerSums(statistics: notes(), subject: .notes).parts.isEmpty)
    }

    @Test func aChosenPartOfTheoryHasAllOfItsQuestions() throws {
        let sums = AnswerSums(statistics: try theory(), subject: .theory, chosen: "Play what is named")
        #expect(sums.total == "All time: 75% right of 4" && sums.points.map(\.value) == [0.75])
    }

    // MARK: The level that is read

    /// With what the last file kept.
    private func reader(_ saved: String, _ settings: Settings = Settings()) throws -> Course {
        let folder = scratch.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(#"{"version":3,"asked":0,"isPlaced":true,"items":{},"seen":[],"times":[],\#(saved)}"#.utf8).write(to: folder.appending(path: "keys.json"))
        return Course(.keys, settings, folder)
    }
    private func curve(_ course: Course, _ style: String? = nil) -> [String] { course.points(style).map { "\(Statistics.name($0.day)) \($0.value.formatted(.number.precision(.fractionLength(2))))" } }

    /// The reader's own level; on days before there was one, the average of the styles; a day without any is left out.
    @Test func theLevelOfEachDayStandsOnItsDate() throws {
        let course = try reader(#""curve":[{"day":0,"levels":{"Bach":1.75,"Tunes":4.1}},{"day":31,"levels":{"Bach":1.75},"reader":3.15},{"day":32,"levels":{}}]"#)
        #expect(curve(course) == ["2026-01-01 2.72", "2026-02-01 3.00"])
        #expect(curve(course, "Tunes") == ["2026-01-01 4.00"])
    }

    @Test func eachStyleIsOfferedWithItsLevel() throws {
        #expect(try reader(#""levels":{"Tunes":3.15,"Bach":1.75,"~free":2}"#).styles.map(\.words) == ["Bach, 1.0", "Tunes, 3.0"])
    }

    /// Of 60 extracts 20 had ledger lines and were a level harder than they say, 20 had leaps and were as much easier.
    private func results(_ count: Int = 20, _ off: Double = 1, leaps: Double? = -1) -> String {
        let all = (0..<count).map { ($0, 1, off) } + (leaps.map { off in (100..<120).map { ($0, 2, off) } } ?? []) + (200..<220).map { ($0, 0, 0) }
        return #""results":["# + all.map { #"{"id":"\#($0)","marks":\#($1),"sharps":0,"off":\#($2)}"# }.joined(separator: ",") + "]"
    }

    /// Counted from the reader's level, and from the lowest one where there is none.
    @Test(arguments: [(#""levels":{"~reader":4.1},"#, "0.8 harder", "0.8 easier"), ("", "0.6 harder", "0.4 easier")])
    func whatIsHarderForTheReaderComesBeforeWhatIsEasier(_ level: String, _ harder: String, _ easier: String) throws {
        let course = try reader(level + results())
        #expect(course.differences.map { "\($0.name): \($0.words)" } == ["ledger lines: \(harder), 20 extracts", "leaps: \(easier), 20 extracts"])
    }

    @Test(arguments: [(9, 1.0, []), (10, 1, ["ledger lines"]), (20, 0.2, []), (20, 0.24, ["ledger lines"]), (20, -0.2, []), (20, -0.24, ["ledger lines"])])
    func onlyWhatMakesADifferenceAndWasMetOftenIsTold(_ count: Int, _ off: Double, _ names: [String]) throws {
        #expect(try reader(#""levels":{"~reader":4.1},"# + results(count, off, leaps: nil)).differences.map(\.name) == names)
    }

    @Test func withoutTheOwnResultsNothingIsHarder() throws {
        var settings = Settings()
        settings.fitsLevels = false
        #expect(try reader(#""levels":{"~reader":4.1},"# + results(), settings).differences.isEmpty)
    }

    // MARK: The days on a line

    private func day(_ text: String) throws -> Date { try #require(ISO8601DateFormatter().date(from: text + "T12:00:00Z")).addingTimeInterval(-Double(TimeZone.current.secondsFromGMT())) }
    private func start(_ text: String) throws -> Date { Calendar.current.startOfDay(for: try day(text)) }

    /// From six days ago to noon of today, where the last point stands; further back with what is older.
    @Test(arguments: [([], "2026-12-26"), (["2026-12-31"], "2026-12-26"), (["2026-12-01", "2026-12-31"], "2026-12-01")] as [([String], String)]) func theLineShowsAWeekAtLeast(_ days: [String], _ first: String) throws {
        let range = DayRange(points: try days.map { (try start($0), 0.5) }, now: try day("2027-01-01"))
        #expect(try range.days == start(first)...start("2027-01-01").addingTimeInterval(12 * 3600))
    }
    @Test(arguments: [(1, true), (10, true), (11, false)]) func onlyAFewDaysHaveTheirNumberBesideThem(_ count: Int, _ isNumbered: Bool) {
        #expect(DayRange(points: (0..<count).map { (Date(timeIntervalSince1970: 86400 * Double($0)), 1) }).isNumbered == isNumbered)
    }
}
