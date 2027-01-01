import Foundation
import Testing

/// What a player is led through over many days, and what the pages say of it, written down whole and compared with what stands in RuleTests/Runs/ (how: RunTests.swift): the days of automatic practice, one session with all that
/// may happen in it, the skills, the words of the guide, the questions of Theory, the first steps, the learning of a piece, the messages, the start pages, the settings and the record of the app.
@MainActor @Suite(.enabled("the order of sets is the same in each run only so") { ProcessInfo.processInfo.environment["SWIFT_DETERMINISTIC_HASHING"] != nil }) struct PlanRunTests {
    /// A Friday at noon.
    nonisolated static let noon = Date(timeIntervalSince1970: 1_793_966_400)

    init() {
        begin()
        Today.held = Self.noon
        (Log.on, Log.lines) = (false, [])
        Speeds.shared = Speeds(isKept: false)
        Returning.shared = Returning(isKept: false)
        Shades.shared = Shades(isKept: false)
        Notices.shared.dismiss()
    }

    /// Long words stand there once, and after that by their number.
    struct Texts {
        private var all: [String: Int] = [:]
        mutating func callAsFunction(_ text: String) -> String {
            if text.count < 24 { return text }
            if let number = all[text] { return "#\(number)" }
            all[text] = all.count + 1
            return "#\(all.count)= \(text)"
        }
    }

    // MARK: Many days

    struct Player: Sendable, CustomTestStringConvertible {
        let name: String, saved: String, subjects: [Subject]
        /// How much of each path is known at first, 0 to 1, and how many of a hundred answers are right of what is not.
        let knows: Double, learns: Int
        var days = 60, minutes = 20.0, hasCheckUps = true
        /// The days on which nothing is played, and what is changed on a day.
        var away: Set<Int> = [], changes: [Int: @Sendable (inout Settings) -> Void] = [:]
        /// Of so many blocks one is skipped, or left out for the day.
        var skips = 0, leaves = 0
        var testDescription: String { name }
    }

    nonisolated static let players: [Player] = [
        Player(name: "a beginner", saved: "{}", subjects: [.notes, .theory, .rhythm, .chords], knows: 0.02, learns: 62, away: [3, 4, 11, 20, 21, 22, 23, 24, 25, 26, 27, 28], skips: 9),
        Player(name: "a player in the middle", saved: #"{"harmony":{"isFree":false},"practiceOpen":3}"#, subjects: [.byEar, .chords, .harmony, .solo, .technique], knows: 0.3, learns: 75, minutes: 25, away: [6, 13, 20, 27, 34, 41, 48, 55],
               changes: [10: { $0.practiceWithoutAreas = ["technique.Scales", "chords"] }, 16: { $0.practiceWithoutAreas = [] }, 30: { $0.practiceNew = 2 }], skips: 13, leaves: 17),
        Player(name: "an advanced player", saved: #"{"practiceBlock":3,"practiceShort":1,"practiceStall":1}"#, subjects: [.keys, .transposing, .theory, .rhythm, .harmony, .byEar], knows: 0.85, learns: 88, minutes: 30, away: [30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40],
               changes: [8: { $0.practiceBack = 60 }, 20: { ($0.practiceBack, $0.practiceGap) = (0, 9) }], leaves: 11),
        Player(name: "without check-ups and with few keys", saved: #"{"keyCount":49,"mostKeys":49}"#, subjects: [.technique, .rhythm, .notes, .solo, .chords], knows: 0, learns: 80, days: 30, minutes: 15, hasCheckUps: false,
               changes: [9: { ($0.keyCount, $0.mostKeys) = (25, 25) }, 15: { ($0.keyCount, $0.mostKeys) = (88, 88) }], skips: 5)]

    /// A number that belongs to some words: the same in each run.
    private static func number(_ text: String) -> Int { text.unicodeScalars.reduce(7) { ($0 * 31 + Int($1.value)) % 1_000_003 } }

    /// Whether this player is right now.
    private static func isRight(_ player: Player, _ course: Course, _ item: String, _ turn: Int) -> Bool {
        let place = course.path.firstIndex(of: item) ?? 0, known = Double(place) < player.knows * Double(course.path.count)
        return (number(item) + 37 * turn) % 100 < (known ? 97 : course.isPlacing ? 12 : player.learns)
    }

    /// Goes through the climb of an exercise or a part of it, and gives the seconds that it took.
    private static func climb(_ climb: inout Climb, _ id: String, _ push: Push, fast: Int, seconds: inout Double) {
        var rounds = 0
        while !climb.isOver, rounds < 60 {
            var turn = Climb.Turn.free
            let tempo = climb.tempo
            if case .graded = climb.round { turn = tempo <= fast ? .clean : .mistake }
            climb.seconds += 12
            (seconds, rounds) = (seconds + 12, rounds + 1)
            _ = climb.count(turn, push, isLate: climb.seconds > 300)
            _ = Speeds.shared.keep(climb, of: id, clean: turn == .clean ? tempo : nil)
        }
    }

    /// One question, piece of music or exercise of a training, as its page has it. Gives how long it took, and whether it was right; nothing where there is none.
    private static func turn(_ player: Player, _ course: Course, _ log: NoteLog, _ number: Int, _ last: inout String?) -> (seconds: Double, isRight: Bool)? {
        let push = course.settings.push, fast = 60 + Int(player.knows * 60) + number % 23
        if course.subject == .technique, !course.isPlacing {
            guard let next = course.nextTurn(push) else { return nil }
            guard case .climb(let own, var climbing) = next else {
                let simple = course.simple()
                course.played(loudness: "\(simple.group):\(simple.key)", isRight: number % 3 != 0, seconds: 20)
                return (20, number % 3 != 0)
            }
            var seconds = 0.0
            climb(&climbing, own.id, push, fast: fast, seconds: &seconds)
            course.climbed(own, climbing)
            return (seconds, climbing.fastest != nil)
        }
        let isBeaten = [.rhythm, .harmony].contains(course.subject) && !course.isPlacing && !(course.subject == .harmony && course.settings.harmony.isFree)
        if isBeaten {
            let isRhythm = course.subject == .rhythm, item = course.next(not: last)
            last = item
            let name = course.begun ?? (isRhythm ? course.drawn(rhythm: item) : course.drawn(harmony: item)), id = isRhythm ? Course.id(rhythm: name) : Course.id(harmony: name)
            guard var climbing = isRhythm ? course.climb(rhythm: name) : course.climb(harmony: name) else { return (5, false) }
            var seconds = 0.0
            climb(&climbing, id, push, fast: fast, seconds: &seconds)
            let parts = name.split(separator: "~", maxSplits: 1).map(String.init), form = parts.count > 1 ? parts[1] : nil
            if isRhythm { course.played(rhythm: parts[0], form, share: 0, staves: [], alone: false, climb: climbing) } else { course.played(harmony: "\(parts[0]):\(climbing.key)", form, share: 0, climb: climbing) }
            return (seconds, climbing.fastest != nil)
        }
        let item = course.next(not: last), isGood = isRight(player, course, item, number), seconds = 14 + Double(number % 5) * 3
        last = item
        if course.isNew(item) { course.shown(item) }
        switch course.subject {
        case .notes where Quiz.kind(item) == nil:
            let question = Int(item).map { [$0] } ?? course.question(item, after: []).notes, played = isGood ? question : question.dropLast() + [question.last! + 1 + number % 2]
            course.answer(question, played, seconds: isGood ? 2 : 6)
            log.add(NoteLog.Answer(kind: "ear", notes: question, played: played, velocities: [], right: isGood, seconds: 2, automatic: true))
        case .chords:
            course.answer(chord: item, right: isGood, seconds: number % 11 == 0 ? nil : 3)
            log.add(NoteLog.Answer(kind: "chord", chord: item, played: [], velocities: [], right: isGood, seconds: 3, automatic: true))
        case .notes, .byEar, .theory:
            course.answer(heard: item, right: isGood, seconds: 4)
            log.add(NoteLog.Answer(kind: course.subject == .theory ? "theory" : "byear", chord: item, symbol: "\(7 + number % 5)", played: [], velocities: [], right: isGood, seconds: 4, automatic: true))
        case .rhythm: course.played(rhythm: item, share: isGood ? 0.96 : 0.5, staves: [1, isGood ? 1 : 0.4], alone: false)
        case .keys where course.focus == Area.free: course.played(free: "made/\(number)", level: course.freeLevel, marks: 0, sharps: number % 3, share: isGood ? 0.93 : 0.7)
        case .keys: course.played(extract: "made/\(number)", style: ["Dances", "Songs"][number % 2], level: course.level("Dances"), item, share: isGood ? 0.94 : 0.62, staves: [0.9, 0.7], alone: false)
        default: course.played(harmony: item, share: isGood ? 0.95 : 0.55)
        }
        return (seconds, isGood)
    }

    @Test(arguments: players) func daysOfPractice(_ player: Player) throws {
        UserDefaults.standard.register(defaults: ["checkUp": player.hasCheckUps])
        var settings = try Settings(saved: Data(player.saved.utf8)), run = WholeRun(), number = 0, blocks = 0
        let home = scratch.appending(path: UUID().uuidString), statistics = Statistics(home.appending(path: "statistics")), map = SkillMap(home)
        let courses: [Subject: Course] = Dictionary(uniqueKeysWithValues: player.subjects.map { ($0, Course($0, settings, home.appending(path: "course"))) })
        for day in 0..<player.days where !player.away.contains(day) {
            Today.held = Self.noon + Double(day) * 86400
            if let change = player.changes[day] {
                change(&settings)
                courses.values.forEach { $0.adopt(settings) }
            }
            let practice = Practice(courses, statistics, settings)
            practice.now = { Today.held! }
            practice.start()
            run.say("day \(day)")
            while practice.stage != .done, practice.total < player.minutes * 60, practice.blocks.count < 30 {
                guard let block = practice.block, let course = courses[block.subject] else { break }
                practice.begin(started: true)
                practice.practise()
                blocks += 1
                let isSkipped = player.skips > 0 && blocks % player.skips == 0, isLeft = player.leaves > 0 && blocks % player.leaves == 0
                var turns = 0, right = 0, last: String?
                while !practice.isOver(), turns < 60 {
                    if isSkipped && turns == 2 || isLeft && turns == 1 { break }
                    guard let own = Self.turn(player, course, statistics.notes, number, &last) else { break }
                    (number, turns, right) = (number + 1, turns + 1, right + (own.isRight ? 1 : 0))
                    var rest = own.seconds
                    while rest > 0 {
                        Today.held! += min(20, rest)
                        rest -= 20
                        practice.practise()
                    }
                }
                let text = "  \(block.title) · \(block.kind) · \(block.reason)"
                if isLeft { practice.leaveOut() }
                practice.finish(share: turns == 0 ? nil : Double(right) / Double(turns), isEmpty: turns == 0)
                let own = practice.line(practice.blocks[block.id])
                run.say("\(text) → \(turns) in \(Int(practice.blocks[block.id].seconds)) s, \(own.right ?? "nothing"), \(own.time)\(own.learned.map { ", " + $0 } ?? "")")
            }
            practice.end()
            practice.leave(settings)
            if day % 10 == 9 || day == player.days - 1 {
                run.say("  the weakest: " + Practice.weakest(courses, 8).map { "\($0.title) (\($0.reason))" }.joined(separator: " | "))
                run.say("  next: " + (Practice.needed(courses).map { "\($0.title), \($0.reason)" } ?? "nothing"))
                statistics.notes.flush()
                map.refreshNow()
                run.say("  skills: " + map.notices(statistics, Set(player.subjects)).map(\.text).joined(separator: " | "))
                for (_, course) in courses.sorted(by: { $0.key.rawValue < $1.key.rawValue }) { run.say("  \(course.subject.title): \(course.standing), \(String(format: "%.3f", course.strength))" + (course.newest.map { ", newest \($0)" } ?? "")) }
                let streak = statistics.streak()
                run.say("  \(streak.now) days in a row, \(streak.longest) at the most, \(statistics.practised.count) days, today \(player.subjects.map { spoken(statistics.today($0, now: Today.held!)) }.joined(separator: " "))")
            }
        }
        run.say("what it says at last: " + map.report.lines.map { "\($0.ability.name) \(SkillReport.percent($0.share)) of \($0.count), \($0.away) days ago" }.joined(separator: " | "))
        try run.compare("plan days of " + player.name)
    }

    // MARK: One session

    /// What the player does in one.
    enum Deed: Sendable { case begin, pedal, wait(Double), play(Int, Bool), rest, more, leaveOut, skip, end, set(@Sendable (inout Settings) -> Void), finish(Double?), empty, closed }
    struct Plan: Sendable, CustomTestStringConvertible {
        let name: String, saved: String, subjects: [Subject], deeds: [Deed]
        var hasCheckUps = false
        var testDescription: String { name }
    }

    nonisolated static let plans: [Plan] = [
        Plan(name: "one after the other", saved: #"{"practiceBlock":2,"practiceShort":1,"practiceStall":1,"practiceLength":9}"#, subjects: [.notes, .theory, .rhythm, .solo],
             deeds: [.begin, .play(12, true), .pedal, .play(12, false), .begin, .wait(20), .rest, .wait(90), .play(4, true), .finish(0.7), .begin, .play(30, true), .begin, .play(30, true), .begin, .play(30, true)]),
        Plan(name: "more of this and less of that", saved: #"{"practiceBlock":3,"practiceShort":1,"practiceStall":2}"#, subjects: [.chords, .byEar, .transposing, .theory],
             deeds: [.begin, .play(5, true), .more, .play(14, true), .more, .play(9, false), .skip, .begin, .play(1, true), .skip, .begin, .leaveOut, .skip, .begin, .play(3, true), .empty, .begin, .play(20, true), .begin, .play(30, false), .end]),
        Plan(name: "its settings are changed", saved: #"{"practiceBlock":4}"#, subjects: [.notes, .chords, .rhythm, .technique],
             deeds: [.set { $0.practiceWithout = ["notes"] }, .begin, .play(2, true), .set { $0.practiceWithout = ["notes", "chords"] }, .play(3, true), .begin, .set { ($0.practiceLow, $0.practiceHigh) = (50, 60) }, .play(4, true), .set { $0.practiceWithoutAreas = ["rhythm", "technique"] },
                     .set { $0.practiceWithoutAreas = [] }, .play(4, true), .skip, .set { $0.practiceWithout = Set(Subject.allCases.map(\.rawValue)) }, .begin, .play(3, true), .end]),
        Plan(name: "closed in the middle", saved: #"{"practiceBlock":5,"practiceShort":2}"#, subjects: [.theory, .harmony, .chords, .leads],
             deeds: [.begin, .play(6, true), .closed, .begin, .play(3, true), .rest, .closed, .begin, .play(20, true), .closed, .set { $0.practiceWithout = ["harmony"] }, .closed, .begin, .play(2, false), .end, .closed]),
        Plan(name: "with check-ups", saved: #"{"practiceCheckUp":2}"#, subjects: [.notes, .chords, .rhythm, .theory],
             deeds: [.begin, .play(40, true), .begin, .play(40, false), .begin, .play(3, true), .skip, .begin, .set { ($0.keyCount, $0.mostKeys) = (25, 25) }, .play(3, true), .leaveOut, .skip, .begin, .play(5, true), .end], hasCheckUps: true)]

    @Test(arguments: plans) func aSession(_ plan: Plan) throws {
        UserDefaults.standard.register(defaults: ["checkUp": plan.hasCheckUps])
        Log.on = true
        var settings = try Settings(saved: Data(plan.saved.utf8)), run = WholeRun(), number = 0, last: String?
        let home = scratch.appending(path: UUID().uuidString), statistics = Statistics(home.appending(path: "statistics")), player = Player(name: "", saved: "", subjects: [], knows: 0.4, learns: 50)
        let courses: [Subject: Course] = Dictionary(uniqueKeysWithValues: plan.subjects.filter { $0 != .leads }.map { ($0, Course($0, settings, home.appending(path: "course"))) })
        var practice = Practice(courses, statistics, settings)
        func open() {
            practice = Practice(courses, statistics, settings)
            practice.now = { Today.held! }
            practice.start()
        }
        func state() -> String {
            let card = practice.block.map { PracticeCard(practice: practice, block: $0) }, time = practice.time(statistics.today(practice.block?.home ?? .notes, now: Today.held!))
            let first = "\(practice.stage) \(practice.blocks.count), \(practice.block?.title ?? "none") \(practice.block.map { "\($0.kind)" } ?? "") after \(Int(practice.block?.seconds ?? 0)) of \(Int(practice.total)) s, \(practice.totalWords)"
            let second = "left \(practice.left.map { "\($0.share.map { String(format: "%.3f", $0) } ?? "-") \($0.text)" } ?? "-"), \(practice.doneWords) \(practice.leftWords ?? ""), \(time.map { "\($0.words)\($0.isEndless ? ", endless" : "")" } ?? "no time")"
            let third = "card \(card?.head ?? "-"): \(card?.reason ?? "-"), sign \(card?.sign.map { "\($0)" } ?? "none"), runs \(card?.runs == true), waits \(practice.waits), \(practice.skipWords), \(practice.moreWords), without \(practice.without.map(\.rawValue).sorted())"
            return first + "\n    " + second + "\n    " + third
        }
        open()
        run.say("first " + state())
        for deed in plan.deeds {
            switch deed {
            case .begin: practice.begin(started: true); practice.practise()
            case .pedal: practice.begin(); practice.practise()
            case .wait(let seconds): Today.held! += seconds; practice.practise()
            case .play(let most, let isRight):
                guard let block = practice.block, let course = courses[block.subject], practice.stage == .training else { break }
                var count = 0, right = 0
                while count < most, !practice.isOver() {
                    guard let own = Self.turn(isRight ? Player(name: "", saved: "", subjects: [], knows: 1, learns: 100) : player, course, statistics.notes, number, &last) else { break }
                    (number, count, right) = (number + 1, count + 1, right + (own.isRight ? 1 : 0))
                    var rest = own.seconds
                    while rest > 0 { Today.held! += min(20, rest); rest -= 20; practice.practise() }
                }
                run.say("played \(count), \(right) right")
                if count < most { run.say("over: " + state()); practice.finish(share: count == 0 ? nil : Double(right) / Double(count)) }
            case .rest: practice.rest()
            case .more: practice.addMore()
            case .leaveOut: practice.leaveOut()
            case .skip: practice.skip(statistics)
            case .end: practice.end()
            case .set(let change): change(&settings); practice.adopt(settings)
            case .finish(let share): practice.finish(share: share)
            case .empty: practice.finish(share: nil, isEmpty: true)
            case .closed: open()
            }
            var name = "\(deed)"
            if name.hasPrefix("set") { name = "set" }
            run.say("\(name): " + state())
        }
        practice.leave(settings)
        run.say("in the end " + state() + "\n" + practice.blocks.map { "  \(practice.line($0))" }.joined(separator: "\n") + "\n" + (practice.nothing ?? ""))
        statistics.flush()
        try run.compare("plan a session " + plan.name)
    }

    /// Courses for which anything may wait, in many states: what would come.
    @Test func whatIsNeededMost() throws {
        var run = WholeRun()
        let all: [Subject] = [.notes, .byEar, .chords, .theory, .rhythm, .technique, .harmony, .solo, .transposing, .keys]
        for (name, saved, known) in [("at first", "{}", 0.0), ("a little is known", "{}", 0.1), ("half is known", #"{"practiceNew":3,"practiceOpen":6}"#, 0.5), ("all is known", #"{"practiceNew":0}"#, 1), ("most is off", #"{"practiceWithout":["notes","chords","rhythm"],"practiceWithoutAreas":["theory.scale","solo"]}"#, 0.3)] {
            let settings = try Settings(saved: Data(saved.utf8)), home = scratch.appending(path: UUID().uuidString)
            var courses: [Subject: Course] = [:]
            for subject in all where !settings.practiceWithout.contains(subject.rawValue) {
                let course = Course(subject, settings, home)
                course.settled(Array(course.path.prefix(Int(known * Double(course.path.count)))))
                courses[subject] = course
            }
            for day in [0, 1, 2, 9, 40] {
                Today.held = Self.noon + Double(day) * 86400
                let needs = Practice.needs(courses)
                run.say("\(name), day \(day): " + needs.map { "\($0.title) \(String(format: "%.3f/%.3f", $0.strength, $0.rank)) \($0.reason)" }.joined(separator: " | "))
                run.say("  first \(Practice.needed(courses)?.title ?? "nothing"); waits for chords: \(all.filter { Practice.waits($0, courses) }.map(\.rawValue)); weakest " + Practice.weakest(courses, 30).map { "\($0.id) \($0.reason)" }.joined(separator: " | "))
                for need in needs.prefix(4) { courses[need.subject]?.train(need.part ?? "", seconds: 400 * Double(day + 1)) }
            }
            for (subject, course) in courses.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
                run.say("  \(subject.rawValue): \(course.standing); " + course.parts.map { part in
                    let area = Area(subject: subject, part: part)
                    return "\(part) “\(area.name)”, \(area.about ?? "-"), \(String(format: "%.3f", course.strength(part))) \(course.isAtWork(part) ? "at work " : "")\(course.hasWork(part) ? "has work " : "")\(course.hasOnlyBack(part) ? "only back " : "")\(course.waited(part, since: 0)) days, each \(String(format: "%.2f", course.gap(course.strength(part)) * course.turns(part)))"
                }.joined(separator: "; "))
            }
        }
        try run.compare("plan what is needed most")
    }
}
