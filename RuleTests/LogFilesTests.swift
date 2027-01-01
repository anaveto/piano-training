import Foundation
import Testing

/// The log on the disk: a file for each day, what was kept beside it, and how the oldest go.
@MainActor struct LogFilesTests {
    init() { begin() }

    /// A clock that stands until it is set.
    private final class Time: @unchecked Sendable { var now: Date; init(_ now: Date) { self.now = now } }
    private static func date(_ day: Int, _ hour: Int = 12, _ minute: Int = 0, _ second: Double = 0) -> Date {
        Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))! + second
    }
    private let folder = scratch.appending(path: UUID().uuidString + "/Logs"), time = Time(date(26, 9, 5, 7.25))
    private func log(days: Int = 60, bytes: Int = 300_000_000, keptDays: Int = 30, keptBytes: Int = 100_000_000) -> LogFile {
        LogFile(folder, days: days, bytes: bytes, keptDays: keptDays, keptBytes: keptBytes) { [time] in time.now }
    }
    private func read(_ name: String) -> [String] { (try? String(contentsOf: folder.appending(path: name), encoding: .utf8))?.split(separator: "\n").map(String.init) ?? [] }
    private func names(_ inside: String = "") -> [String] { ((try? FileManager.default.contentsOfDirectory(atPath: folder.appending(path: inside).path)) ?? []).sorted() }
    private func put(_ name: String, _ bytes: Int = 1) throws {
        let file = folder.appending(path: name)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 65, count: bytes).write(to: file)
    }

    // MARK: The log of these tests

    /// Libraries that do not answer say so side by side, each in a thread of its own. Without a guard that ended the tests now and then.
    @Test func severalWriteAtTheSameTime() async {
        (Log.on, Log.lines) = (true, [])
        defer { (Log.on, Log.lines) = (false, []) }
        let all = Log()
        await withTaskGroup(of: Void.self) { group in for library in 0..<3 { group.addTask { for line in 0..<2000 { all.notice("library \(library), line \(line)") } } } }
        #expect(Log.lines.count == 6000)
    }

    // MARK: A file for each day

    @Test func aLineHasItsTimeAndStandsInTheFileOfItsDay() {
        let log = log()
        log.add("app begins")
        log.flush()
        #expect(names() == ["2026-12-26.log"])
        #expect(read("2026-12-26.log") == ["09:05:07.250 app begins"])
    }

    @Test func whatHasSeveralLinesStandsInOne() {
        let log = log()
        log.add("first\nsecond\nthird")
        log.flush()
        #expect(read("2026-12-26.log") == ["09:05:07.250 first / second / third"])
    }

    @Test func theNextDayHasAFileOfItsOwn() {
        let log = log()
        time.now = Self.date(26, 23, 59)
        log.add("late")
        time.now = Self.date(27, 0, 0)
        log.add("early")
        log.add("and more")
        log.flush()
        #expect(read("2026-12-26.log") == ["23:59:00.000 late"])
        #expect(read("2026-12-27.log") == ["00:00:00.000 early", "00:00:00.000 and more"])
    }

    /// What the app wrote before stays.
    @Test func afterANewStartTheFileOfTheDayGoesOn() {
        for text in ["one", "two"] {
            let log = log()
            log.add(text)
            log.flush()
        }
        #expect(read("2026-12-26.log") == ["09:05:07.250 one", "09:05:07.250 two"])
    }

    /// A file stands where the folder should be; once it is gone, the log says how many lines it lacks.
    @Test func linesThatWereNotTakenAreCounted() throws {
        try FileManager.default.createDirectory(at: folder.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: folder)
        let log = log()
        log.add("lost")
        log.add("lost too")
        log.flush()
        try FileManager.default.removeItem(at: folder)
        log.add("here")
        log.add("and here")
        log.flush()
        let lines = read("2026-12-26.log")
        try #require(lines.count == 3)
        #expect(lines[0].hasPrefix("09:05:07.250 ERROR the log did not take 2 lines: "))
        #expect(lines[0].count > "09:05:07.250 ERROR the log did not take 2 lines: ".count, "the reason stands there")
        #expect(Array(lines[1...]) == ["09:05:07.250 here", "09:05:07.250 and here"])
    }

    // MARK: The oldest go

    private func begun(_ log: LogFile) {
        log.add("x")
        log.flush()
    }

    @Test func noMoreThanSoManyDays() throws {
        for day in 21...25 { try put("2026-12-\(day).log") }
        begun(log(days: 3))
        #expect(names() == ["2026-12-24.log", "2026-12-25.log", "2026-12-26.log"])
    }

    /// 400 bytes fit in 1000 twice beside the new, empty file.
    @Test func noMoreThanSoManyBytes() throws {
        for day in 21...25 { try put("2026-12-\(day).log", 400) }
        begun(log(bytes: 1000))
        #expect(names() == ["2026-12-24.log", "2026-12-25.log", "2026-12-26.log"])
    }

    @Test func theFileOfTodayStaysHoweverLargeItIs() throws {
        try put("2026-12-25.log")
        try put("2026-12-26.log", 5000)
        begun(log(bytes: 1000))
        #expect(names() == ["2026-12-26.log"])
    }

    /// What the system said of a fault has files of its own; what is no log is not touched.
    @Test func ofTheFaultsToo() throws {
        for day in 21...25 { try put("fault-2026-12-\(day).json") }
        try put("state.txt")
        begun(log(days: 3))
        #expect(names() == ["2026-12-26.log", "fault-2026-12-23.json", "fault-2026-12-24.json", "fault-2026-12-25.json", "state.txt"])
    }

    // MARK: What is kept beside it

    @Test func whatIsKeptStandsInTheFolderOfItsDay() throws {
        let log = log(), name = log.keep(Data("music".utf8), "my score.xml")
        log.flush()
        #expect(name.hasPrefix("kept-2026-12-26-090507.250-") && name.hasSuffix("-my_score.xml"))
        #expect(names("kept") == ["2026-12-26"])
        #expect(names("kept/2026-12-26") == [name])
        #expect(read("kept/2026-12-26/" + name) == ["music"])
        #expect(read("2026-12-26.log") == ["09:05:07.250 kept \(name), 5 bytes"])
    }

    /// A photo that was read twice: what was written last, also on another day.
    @Test func theLastOneWithAnEndIsFound() {
        let own = log()
        _ = own.keep(Data("first".utf8), "photo7-page1.musicxml")
        time.now = Self.date(27)
        _ = own.keep(Data("second".utf8), "photo7-page1.musicxml")
        _ = own.keep(Data("another".utf8), "photo17-page1.musicxml")
        #expect(own.kept("-photo7-page1.musicxml") == Data("second".utf8))
        #expect(own.kept("-photo8-page1.musicxml") == nil)
    }

    /// The copies of all days lie in one folder: none has the name of another, kept at the same moment.
    @Test func thoseOfTheSameNameStandBesideEachOther() {
        let log = log(), all = Set((0..<5).map { _ in log.keep(Data([1]), "score.xml") })
        log.flush()
        #expect(all.count > 1)
        #expect(names("kept/2026-12-26") == all.sorted())
    }

    @Test(arguments: [("a/b:c*d", "a_b_c_d"), ("Prélude_2-1.xml", "Prélude_2-1.xml"), (String(repeating: "a", count: 30) + String(repeating: "b", count: 60), String(repeating: "b", count: 60))])
    func theNameHasOnlyWhatAFileMayHave(_ name: String, _ kept: String) {
        let log = log(), own = log.keep(Data(), name)
        log.flush()
        #expect(own.dropFirst("kept-2026-12-26-090507.250-1234-".count) == kept)
        #expect(names("kept/2026-12-26").count == 1)
    }

    @Test(arguments: [(100, true), (101, false)]) func whatIsTooLargeIsNotKept(_ bytes: Int, _ isKept: Bool) {
        let log = log(keptBytes: 100), name = log.keep(Data(repeating: 1, count: bytes), "large.bin")
        log.flush()
        #expect(names("kept/2026-12-26") == (isKept ? [name] : []))
        #expect(read("2026-12-26.log") == ["09:05:07.250 " + (isKept ? "kept \(name), 100 bytes" : "ERROR not kept: \(name), 101 bytes, more than 100")])
    }

    /// Also within a day, in which no new file is begun: of three the two newest fit.
    @Test func theOldestOfADayMakesRoom() {
        let log = log(keptBytes: 100)
        let names = (5...7).map { minute in
            time.now = Self.date(26, 9, minute)
            defer { log.flush() }
            return log.keep(Data(repeating: 1, count: 40), "\(minute)")
        }
        #expect(self.names("kept/2026-12-26") == Array(names[1...]))
    }

    @Test func whatCannotBeWrittenIsTold() throws {
        try put("kept")
        let log = log(), name = log.keep(Data([1]), "score.xml")
        log.flush()
        #expect(read("2026-12-26.log").first?.hasPrefix("09:05:07.250 ERROR not kept: \(name), 1 bytes: ") == true)
    }

    /// As much as fits, the newest first: also of one day.
    @Test func theOldestOfThemMakeRoom() throws {
        try put("kept/2026-12-24/kept-2026-12-24-100000.000-AAAA-a", 40)
        try put("kept/2026-12-25/kept-2026-12-25-100000.000-AAAA-b", 40)
        try put("kept/2026-12-25/kept-2026-12-25-110000.000-AAAA-c", 40)
        let log = log(keptBytes: 100), name = log.keep(Data(repeating: 1, count: 40), "d")
        log.flush()
        #expect(names("kept") == ["2026-12-25", "2026-12-26"], "no empty folder stays")
        #expect(names("kept/2026-12-25") == ["kept-2026-12-25-110000.000-AAAA-c"])
        #expect(names("kept/2026-12-26") == [name])
    }

    @Test func afterSoManyDaysTheyGo() throws {
        for day in [15, 16, 17] { try put("kept/2026-12-\(day)/one") }
        begun(log(keptDays: 10))
        #expect(names("kept") == ["2026-12-16", "2026-12-17"])
    }
}

/// What the log says of the settings: all of them once a day, then what changes.
struct LoggedSettingsTests {
    @Test func eachValueByItsPath() throws {
        let data = try JSONSerialization.data(withJSONObject: ["hand": "both", "tempo": ["from": 60]])
        let flat = LoggedSettings.flat(["volume": 3, "keyboard": ["name": "Own", "keys": ["first": 21]], "practice": data, "photo": Data([1, 2, 3]), "list": ["a", "b"]])
        #expect(flat == ["volume": "3", "keyboard.name": "Own", "keyboard.keys.first": "21", "practice.hand": "both", "practice.tempo.from": "60", "photo": "3 bytes", "list": "2: a b"])
    }

    @Test(arguments: ["speeds", "lastSpeeds", "climbs", "numbers", "bars", "hands", "records", "spots", "shades", "turns", "stops", "fingers"]) func whatGrowsIsNoSetting(_ name: String) {
        #expect(LoggedSettings.flat([name: 1, "tempo": 60]) == ["tempo": "60"])
    }

    @Test(arguments: [(600, String(repeating: "a", count: 600)), (601, String(repeating: "a", count: 600) + "…")]) func aLongValueIsCut(_ count: Int, _ text: String) {
        #expect(LoggedSettings.flat(["long": String(repeating: "a", count: count)]) == ["long": text])
    }

    private let old = ["day": "2026-12-26", "a": "1", "b": "2", "gone": "3"], now = ["a": "1", "b": "5", "new": "4"]

    @Test func allOfThemAtTheFirstStartOfADay() {
        let (lines, next) = LoggedSettings.start(now, old, "2026-12-27")
        #expect(lines == ["settings, all 3:", "setting a = 1", "setting b = 5", "setting new = 4"])
        #expect(next == ["day": "2026-12-27", "a": "1", "b": "5", "new": "4"])
    }

    @Test func theChangedOnesAtTheNextStarts() {
        let (lines, next) = LoggedSettings.start(now, old, "2026-12-26")
        #expect(lines == ["settings, those that changed since the last start:", "setting b = 5", "setting gone = none", "setting new = 4"])
        #expect(next == ["day": "2026-12-26", "a": "1", "b": "5", "new": "4"])
    }

    @Test func allOfThemAtTheVeryFirstStart() { #expect(LoggedSettings.start(["a": "1"], [:], "2026-12-26").lines == ["settings, all 1:", "setting a = 1"]) }

    @Test func whileTheAppRunsWhatItWasAndWhatItIs() {
        #expect(LoggedSettings.changes(["a": "1", "b": "2", "gone": "3"], now) == ["setting b: 2 -> 5", "setting gone: 3 -> none", "setting new: none -> 4"])
        #expect(LoggedSettings.changes(now, now).isEmpty)
    }
}

/// The watch over standstills: the app is asked again and again whether it answers.
struct PulseTests {
    private func inFront() -> Pulse {
        var pulse = Pulse()
        pulse.turn(active: true)
        return pulse
    }

    /// 0.4 s is no standstill yet.
    @Test(arguments: [(10.0, nil), (10.375, nil), (10.5, 500), (13.25, 3250)] as [(Double, Int?)]) func aLateAnswerIsToldInMilliseconds(_ now: Double, _ late: Int?) {
        var pulse = inFront()
        #expect(pulse.ask(10) == true)
        #expect(pulse.answer(10, now) == late)
    }

    @Test func oneQuestionAtATime() {
        var pulse = inFront()
        #expect(pulse.ask(10) == true)
        #expect(pulse.ask(10.5) == false)
        _ = pulse.answer(10, 11)
        #expect(pulse.ask(11) == true)
    }

    @Test func nothingIsAskedWhileTheAppIsNotInFront() {
        var pulse = Pulse()
        #expect(pulse.ask(10) == false)
        pulse.turn(active: true)
        pulse.turn(active: false)
        #expect(pulse.ask(11) == false)
    }

    /// In the background it does not answer: that is no standstill.
    @Test func anAnswerAfterTheAppWasLeftSaysNothing() {
        var pulse = inFront()
        #expect(pulse.ask(10) == true)
        pulse.turn(active: false)
        #expect(pulse.answer(10, 500) == nil)
    }

    @Test func backInFrontItIsAskedAnew() {
        var pulse = inFront()
        #expect(pulse.ask(10) == true)
        pulse.turn(active: false)
        pulse.turn(active: true)
        #expect(pulse.ask(500) == true)
    }
}

/// What the log says of a touch: the words of the smallest thing under the finger.
struct TouchedWordsTests {
    private final class Thing {
        let frame: CGRect, words: String?
        var inside: [Thing]
        init(_ x: Double, _ width: Double, _ words: String?, _ inside: [Thing] = []) { (frame, self.words, self.inside) = (CGRect(x: x, y: 0, width: width, height: 10), words, inside) }
    }
    private func label(_ x: Double, _ thing: Thing) -> String? { TouchedWords.label(at: CGPoint(x: x, y: 5), in: thing, frame: \.frame, words: \.words, inside: \.inside) }

    /// A page of 100 points with a row, in which a button stands with a picture without words.
    @Test(arguments: [(15.0, "Play"), (35, "Row"), (80, "Page"), (150, nil)] as [(Double, String?)]) func theSmallestThingThatHasWords(_ x: Double, _ words: String?) {
        let page = Thing(0, 100, "Page", [Thing(0, 50, "Row", [Thing(10, 20, "Play", [Thing(12, 8, nil), Thing(12, 8, "")])])])
        #expect(label(x, page) == words)
    }

    /// Whatever lies above the other.
    @Test func aLargerThingThatComesLaterDoesNotHideIt() { #expect(label(15, Thing(0, 100, "Page", [Thing(10, 20, "Play"), Thing(0, 60, "Help")])) == "Play") }

    @Test func whereNothingHasWordsNothingIsSaid() { #expect(label(5, Thing(0, 100, nil, [Thing(0, 10, "")])) == nil) }

    @Test func aLongTextIsCut() { #expect(label(5, Thing(0, 100, String(repeating: "a", count: 90))) == String(repeating: "a", count: 80)) }

    /// A thing that stands in itself is no end of looking.
    @Test func itComesToAnEnd() {
        let page = Thing(0, 100, "Page")
        page.inside = [page]
        #expect(label(5, page) == "Page")
    }
}
