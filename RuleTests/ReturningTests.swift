import Foundation
import Testing

/// What was learned comes back, after longer and longer times, and leaves room for what is new; and new keys come in the order in which music uses them.
@MainActor struct ReturningTests {
    let home = scratch.appending(path: UUID().uuidString)
    init() {
        begin()
        Returning.shared = Returning(isKept: false)
    }

    /// A training of which the first things are known since long ago; `due`: the day on which they come back.
    private func course(_ subject: Subject, _ settings: Settings, known count: Int, due: Int, gap: Int = 30) throws -> Course {
        let folder = home.appending(path: subject.rawValue), items = Course(subject, settings, folder).path.prefix(count)
        try #require(items.count == count)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let kept = items.map { "\"\($0)\":{\"stage\":\"known\",\"steps\":7,\"due\":\(due),\"gap\":\(gap)}" }.joined(separator: ",")
        try Data("{\"version\":3,\"items\":{\(kept)},\"asked\":400,\"times\":[],\"seen\":[]}".utf8).write(to: folder.appending(path: "\(subject.rawValue).json"))
        let own = Course(subject, settings, folder)
        own.today = { 400 }
        try #require(own.due.count == count)
        return own
    }

    /// Forty minutes in these trainings, five minutes in one and then in the next, five seconds for each question, all of it right: how many questions went to what was due, and how many of the last ones came although the share was used up, as nothing else had its turn.
    private func back(_ subjects: [Subject], _ settings: Settings) throws -> (all: Int, ahead: Int) {
        let statistics = Statistics(home.appending(path: "statistics")), courses = try subjects.map { try course($0, settings, known: 100, due: 390) }
        var now = Date(timeIntervalSince1970: 1_798_027_200), back = (all: 0, ahead: 0)
        for number in 0..<480 {
            let own = courses[number / 60 % courses.count]
            // Its page opens, and its time begins.
            if number % 60 == 0 { statistics.practise(own.subject, now: now) }
            let due = Set(own.due), isOpen = Returning.shared.isOpen, item = own.next()
            if isOpen { back.ahead = 0 }
            if due.contains(item) { back.all += 1; back.ahead += isOpen ? 0 : 1 }
            now += 5
            statistics.practise(own.subject, now: now)
            if own.subject == .chords { own.answer(chord: item, right: true, seconds: 1) } else { own.answer(heard: item, right: true, seconds: 1) }
        }
        return back
    }

    /// "Eventually all time will be spent on old pieces coming back": of a day at most the share that is set goes to them, in all trainings together, and they do come. The first one of a day comes at once.
    /// Where nothing else has its turn, what comes back is asked all the same, and the next ones wait for it: so the day may end one or two ahead. Of a smaller share than these Theory keeps no account, 55 of 480 questions here with a share of 0.
    @Test(arguments: [[Subject.chords], [.theory], [.chords, .theory]], [15, 30]) func whatComesBackKeepsToItsShare(_ subjects: [Subject], _ share: Int) throws {
        var settings = Settings(); settings.practiceBack = share
        let back = try back(subjects, settings), most = 480 * share / 100
        #expect(back.all - back.ahead <= most + 1 && back.ahead < 5 && back.all >= most / 2, "\(back) of 480 questions, \(most) at most")
    }

    @Test func usuallyItIsFifteenPerCent() throws {
        #expect(try 36...73 ~= back([.chords], Settings()).all)
    }

    /// Without a limit it goes on after its share: all of it comes.
    @Test func withoutALimitAllOfItComes() throws {
        var settings = Settings(); settings.practiceBack = 100
        #expect(try back([.chords], settings).all == 100)
    }

    /// Once what comes back has had its share of the day, Automatic practice takes a training that has something new before one that has only old things left.
    @Test(arguments: [(Subject.chords, Subject.theory), (.theory, .chords)]) func afterItsShareWhatIsNewGoesFirst(_ old: Subject, _ new: Subject) throws {
        let all = Course(old, Settings(), home.appending(path: "all")).path.count, fresh = Course(new, Settings(), home.appending(path: new.rawValue))
        fresh.today = { 400 }
        let courses = [old: try course(old, Settings(), known: all, due: 390), new: fresh]
        Returning.shared.practised(600, day: "a day")
        Returning.shared.count(isBack: true)
        #expect(Practice.needed(courses)?.subject == new)
    }

    /// After a month at most each thing came again, for ever, so that the days filled up with old ones. Each time that it is right the next time is further away.
    @Test(arguments: [Subject.chords, .theory]) func eachTimeItStaysAwayLonger(_ subject: Subject) throws {
        let own = try course(subject, Settings(), known: 1, due: 400, gap: 2), item = own.path[0]
        var today = 400, waits: [Int] = []
        own.today = { today }
        for _ in 0..<10 {
            if subject == .chords { own.answer(chord: item, right: true, seconds: 1) } else { own.answer(heard: item, right: true, seconds: 1) }
            waits.append(own[item].due - today)
            today = own[item].due
        }
        #expect(zip(waits, waits.dropFirst()).allSatisfy { $0 < $1 } && waits.last! > 1000, "\(waits)")
    }

    /// What is chosen by hand comes every day, and each time that it is right the next time is further away: after a thousand days the number still has room, and a day for it.
    @Test func everyDayForYears() {
        let rule = Settings().transposingRule
        var days = 1
        for _ in 0..<1000 { let next = rule.gap(after: days, late: 0); #expect(next >= days); days = next }
        #expect(days == 3650 && rule.gap(after: days, late: 5000) == 3650 && rule.gap(after: .max, late: .max) == 3650)
    }

    /// C, Am, G, F, D, E flat, B flat, Dm, Em, Gm, Cm, A: as often as the pieces of the app are written in them, major and minor in one row and not one row for each.
    nonisolated private static let keys = [7, 22, 8, 6, 9, 4, 5, 21, 23, 20, 19, 10]

    @Test func readingTakesTheKeysAsMusicUsesThem() {
        let path = Course(.keys, Settings(), home).path, grade = path[0].prefix { $0 != ":" } + ":"
        #expect(path.filter { $0.hasPrefix(grade) }.prefix(12).map { Int($0.dropFirst(grade.count)) } == Self.keys)
    }

    @Test func chordsAndScalesTakeTheKeysAsMusicUsesThem() {
        #expect(Technique().items.filter { $0.hasPrefix("M:run:") || $0.hasPrefix("m:run:") }.prefix(12).map { Int($0.dropFirst(6)) } == Self.keys)
    }

    /// Music that is taken by its signature alone: no signs, one sharp, one flat, two flats, three flats, and only then two sharps.
    @Test(arguments: LeadWay.allCases.filter { $0 != .chart }) func leadSheetsTakeTheSignaturesAsMusicUsesThem(_ way: LeadWay) {
        #expect(Leads().items.filter { $0.hasPrefix("\(way.rawValue):") }.prefix(8).map { Int($0.dropFirst(way.rawValue.count + 1)) } == [0, 1, -1, -2, -3, 2, 3, -4])
    }
    /// Numbers stand for no key: a chart is one thing to learn, and has another key each time.
    @Test func aNumberChartIsOneThing() { #expect(Leads().items.filter { $0.hasPrefix("chart:") } == ["chart:0"]) }
}
