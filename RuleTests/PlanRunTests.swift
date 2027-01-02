import Foundation
import SwiftUI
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
        Player(name: "a beginner", saved: "{}", subjects: [.notes, .theory, .rhythm, .chords], knows: 0.02, learns: 62, minutes: 15, away: [3, 4, 11, 20, 21, 22, 23, 24, 25, 26, 27, 28], skips: 9),
        Player(name: "a player in the middle", saved: #"{"harmony":{"isFree":false},"practiceOpen":3}"#, subjects: [.byEar, .chords, .harmony, .solo, .technique], knows: 0.3, learns: 75, minutes: 12, away: [6, 13, 20, 27, 34, 41, 48, 55],
               changes: [10: { $0.practiceWithoutAreas = ["technique.Scales", "chords"] }, 16: { $0.practiceWithoutAreas = [] }, 30: { $0.practiceNew = 2 }], skips: 13, leaves: 17),
        Player(name: "an advanced player", saved: #"{"practiceBlock":3,"practiceShort":1,"practiceStall":1}"#, subjects: [.keys, .transposing, .theory, .rhythm, .harmony, .byEar], knows: 0.85, learns: 88, minutes: 15, away: [30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40],
               changes: [8: { $0.practiceBack = 60 }, 20: { $0.practiceBack = 0 }], leaves: 11),
        Player(name: "without check-ups and with few keys", saved: #"{"keyCount":49,"mostKeys":49}"#, subjects: [.technique, .rhythm, .notes, .solo, .chords], knows: 0, learns: 80, days: 30, minutes: 12, hasCheckUps: false,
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

    @Test(arguments: players) func daysOfPractice(_ player: Player) async throws {
        UserDefaults.standard.register(defaults: ["checkUp": player.hasCheckUps])
        var settings = try Settings(saved: Data(player.saved.utf8)), run = WholeRun(), number = 0, blocks = 0
        let home = scratch.appending(path: UUID().uuidString), statistics = Statistics(home.appending(path: "statistics")), map = SkillMap(home)
        let courses: [Subject: Course] = Dictionary(uniqueKeysWithValues: player.subjects.map { ($0, Course($0, settings, home.appending(path: "course"))) })
        await known(settings)
        for day in 0..<player.days where !player.away.contains(day) {
            Today.held = Self.noon + Double(day) * 86400
            if let change = player.changes[day] {
                change(&settings)
                await known(settings)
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
                run.say("\(name), day \(day): " + needs.map { "\($0.title) \(String(format: "%.3f", $0.strength)), turn \($0.last)\($0.isNew ? ", new" : "") \($0.reason)" }.joined(separator: " | "))
                run.say("  first \(Practice.needed(courses)?.title ?? "nothing"); waits for chords: \(all.filter { Practice.waits($0, courses) }.map(\.rawValue)); weakest " + Practice.weakest(courses, 30).map { "\($0.id) \($0.reason)" }.joined(separator: " | "))
                for need in needs.prefix(4) { courses[need.subject]?.train(need.part ?? "") }
            }
            for (subject, course) in courses.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
                run.say("  \(subject.rawValue): \(course.standing); " + course.parts.map { part in
                    let area = Area(subject: subject, part: part)
                    return "\(part) “\(area.name)”, \(area.about ?? "-"), \(String(format: "%.3f", course.strength(part))) \(course.isAtWork(part) ? "at work " : "")\(course.hasWork(part) ? "has work " : "")\(course.hasOnlyBack(part) ? "only back " : "")waited \(course.waited(part)) days"
                }.joined(separator: "; "))
            }
        }
        try run.compare("plan what is needed most")
    }

    // MARK: The words of the guide

    /// The guide in lines: what it says above, and each of its rows.
    private static func lines(_ guide: Guide?, _ texts: inout Texts) -> [String] {
        guard let guide else { return ["no guide"] }
        return ["\(guide.title) | \(texts(guide.task))\(guide.isCheckUp ? " | in a check-up" : "")"] + guide.rows.map { "\($0.head): \(texts($0.text))" } + ["words " + guide.words.map(\.head).joined(separator: ", ")]
    }

    nonisolated static let facts: [(String, Guide.Facts)] = [
        ("waits", .init(waits: true)), ("pushes", .init(pushes: true)), ("a piece", .init(isPiece: true)), ("a piece that waits", .init(waits: true, isPiece: true, isEither: true)), ("a piece that is pushed", .init(pushes: true, isPiece: true, isSwung: true)),
        ("a practice round", .init(isPractice: true)), ("a practice round that waits", .init(waits: true, isPractice: true)), ("in a check-up", .init(isCheckUp: true)), ("in a check-up that waits", .init(waits: true, isCheckUp: true)),
        ("the answer is there", .init(isOpen: true)), ("asked in C", .init(asked: MusicKey(rawValue: 7))), ("asked in A minor", .init(asked: MusicKey(rawValue: 22))), ("with its keys", .init(hasKeys: true)), ("loud", .init(loudness: "soft, then loud")), ("loud, in free tempo", .init(waits: true, loudness: "soft")),
        ("in another key", .init(key: "E♭ major")), ("swung", .init(isSwung: true)), ("either", .init(isEither: true)), ("with numerals", .init(shown: .numerals)), ("with its notes", .init(shown: .notes)), ("with its notes, sought", .init(shown: .notes, waits: true)),
        ("in quarters", .init(pattern: .quarters)), ("as a Charleston", .init(pattern: .charleston)), ("broken", .init(pattern: .broken)), ("under a left hand", .init(under: "Made for the tests")), ("under a left hand that waits", .init(under: "Made for the tests", shown: .numerals, waits: true))]
    nonisolated static let choices: [(String, String)] = [
        ("everything by hand", #"{"autoHarmony":false,"autoLeads":false,"autoTransposing":false,"autoRhythm":false,"autoTechnique":false,"autoSolo":false,"autoNotes":false,"autoByEar":false,"autoTheory":false,"autoChords":false,"autoKeys":false}"#),
        ("each once", #"{"once":true}"#), ("bars are scored", #"{"scoresBars":true}"#), ("the octave counts", #"{"exact":true,"heard":{"exact":true},"byEar":{"exact":true},"theory":{"exact":true}}"#), ("no bass is played", #"{"playsBass":false}"#),
        ("numbers", #"{"harmony":{"numbers":true}}"#), ("a beat", #"{"harmony":{"isFree":false},"byEar":{"isFree":false},"heard":{"isFree":false},"technique":{"isFree":false}}"#), ("no beat", #"{"harmony":{"isFree":true},"byEar":{"isFree":true},"heard":{"isFree":true}}"#),
        ("an echo", #"{"autoRhythm":false,"rhythm":{"kind":"Echo","judgesEvenness":false},"divides":false}"#), ("the page is empty", #"{"autoTechnique":false,"technique":{"page":"Only what comes next"}}"#), ("one key a day", #"{"push":{"keys":1,"firstTempo":72},"technique":{"most":400}}"#),
        ("the tune is played by the player", #"{"leads":{"tune":false},"autoLeads":false}"#), ("a line alone", #"{"solo":{"listens":false,"matches":0,"frees":0,"along":true,"writes":true}}"#), ("only the copy", #"{"solo":{"frees":0,"matches":2,"along":false,"writes":false}}"#),
        ("other bars", #"{"replayMost":1,"replayDone":80,"practiceLow":60,"practiceHigh":75,"practiceShort":4}"#), ("another rule", #"{"transposingRule":{"known":3,"nextDay":true},"tries":4}"#)]

    /// Of each part of a training some items: the first one and one from its middle.
    private static func items(_ subject: Subject) -> [String] {
        switch subject {
        case .passages: return ["made/1:7", "made/1:in", "made/1:heart"]
        case .leads: return LeadWay.allCases.map { "\($0.rawValue):0" } + ["none:0"]
        case .chords: return [""]
        case .notes: return ["60", "x3", "interval:u4", "interval:d7", "chord:maj7:1", "chord:m:0", "degree:minor3", "side:2", "none:1"]
        default: break
        }
        let course = Course(subject, Settings(), scratch.appending(path: UUID().uuidString))
        var all: [String] = [], seen: [String: Int] = [:]
        for item in course.path {
            let kind = [.byEar, .theory].contains(subject) ? Quiz.kind(item)?.rawValue ?? item : subject == .rhythm ? String(item.suffix(2)) : subject == .transposing ? course.kind(of: item) : course.part(of: item)
            seen[kind, default: 0] += 1
            if [1, 7].contains(seen[kind]!) { all.append(item) }
        }
        return all + ["none"]
    }

    @Test(arguments: Subject.allCases) func theGuide(_ subject: Subject) throws {
        var run = WholeRun(), texts = Texts()
        let usual = Settings(), others = try Self.choices.map { ($0.0, try Settings(saved: Data($0.1.utf8))) }
        for (number, item) in Self.items(subject).enumerated() {
            let first = Self.lines(Guide.of(subject, item, usual), &texts)
            run.say("“\(item)”\n    " + first.joined(separator: "\n    "))
            func say(_ name: String, _ guide: Guide?) {
                let own = Self.lines(guide, &texts), new = own.filter { !first.contains($0) }, gone = first.filter { !own.contains($0) }.map { String($0.prefix { $0 != ":" }.prefix(30)) }
                if !(new.isEmpty && gone.isEmpty) { run.say("  \(name): " + (new + (gone.isEmpty ? [] : ["without " + gone.joined(separator: ", ")])).joined(separator: " ¦ ")) }
            }
            for (name, facts) in Self.facts where number < 2 || ["waits", "in a check-up", "the answer is there", "with its notes"].contains(name) { say(name, Guide.of(subject, item, usual, facts)) }
            for (name, settings) in others where number < 2 || name == "everything by hand" { say(name, Guide.of(subject, item, settings)) }
            if number < 2 { for (name, settings) in others { say("\(name), sought", Guide.of(subject, item, settings, .init(waits: true))) } }
        }
        run.say("about it\n    " + Self.lines(Guide.about(subject, usual), &texts).joined(separator: "\n    "))
        for (name, settings) in others { run.say("about it, \(name): " + Self.lines(Guide.about(subject, settings), &texts).joined(separator: " ¦ ")) }
        if subject == .notes { run.say("about all\n    " + Self.lines(Guide.about(nil, usual), &texts).joined(separator: "\n    ") + "\n" + Self.lines(Guide.about(nil, others[14].1), &texts).joined(separator: " ¦ ")) }
        try run.compare("plan guide of " + subject.rawValue)
    }

    // MARK: Theory

    nonisolated static let asked: [Quiz.Kind] = Quiz.Kind.theory.filter { !$0.isExample && $0 != .tune }

    @Test(arguments: asked) func questionsOfTheory(_ kind: Quiz.Kind) throws {
        var run = WholeRun()
        func note(_ own: Written) -> String { "\(Chord.name(own))\(own.step / 7)" }
        func notes(_ all: [[Written]]) -> String { all.map { $0.map(note).joined(separator: "+") }.joined(separator: " ") }
        let all = Quiz.theory.filter { Quiz.kind($0) == kind }
        for (number, item) in (all + ["\(kind.rawValue):none", "\(kind.rawValue):"]).enumerated() {
            let keys = Quiz.theoryKeys(item) ?? [MusicKey(rawValue: 7)]
            run.say("\(item): \(Quiz.name(item) ?? "no name"), \(keys.count) keys from \(keys.first?.name ?? "-") to \(keys.last?.name ?? "-")\n  \(Quiz.explained(item) ?? "not explained")")
            let open = keys.isEmpty ? [] : all.count > 60 ? [keys[number * 7 % keys.count]] : Set([0, number * 7 % keys.count, keys.count / 2, keys.count - 1]).sorted().map { keys[$0] }
            for key in open {
                guard let own = Question.theory(item, in: key, tempo: 90) else { run.say("  \(key.name): none"); continue }
                let first = "  \(key.name): \(own.asks) → \(own.says) | \(notes(own.answer)) | given \(notes(own.given)) | names \(own.names.joined(separator: " "))"
                let second = "lacks \(own.lacks.map { $0.sorted() }) may \(own.may.map { $0.sorted() }) others \(own.others.sorted { $0.key < $1.key }.map { "\($0.key): " + $0.value.map { "\($0.name) \(notes([$0.notes])) lacks \($0.lacks.sorted()) says \($0.says)" }.joined(separator: " / ") })"
                let third = "signature \(own.signature) \(own.figures ?? "") \(own.clef.map { "\($0)" } ?? "")\(own.turned ? " turned" : "")\(own.isLine ? " line" : "")\(own.hidesCount ? " hides its count" : "")"
                run.say("\(first) | \(second) | \(third)")
                if let text = Quiz.explained(item, besides: key), text != Quiz.explained(item) { run.say("    besides it: \(text)") }
            }
        }
        for text in ["V7/ii", "V6/5", "V6/5/ii", "V4/2", "viiø7", "vii°6", "I6/4", "♭II6", "iv6", "V4/3/V"] where kind == .numeral {
            let own = Quiz.parts(text), chord = Quiz.chord(text)
            run.say("\(text): \(own.chord), \(own.figure), \(own.goal ?? "-"), \(chord.letter) \(chord.semitones) \(chord.type.rawValue) over \(chord.bass ?? 1)")
        }
        try run.compare("plan theory " + kind.rawValue)
    }

    /// What is said of every question that is heard or taken from music, and which other chords stand beside one.
    @Test func whatIsSaidOfQuestions() throws {
        var run = WholeRun()
        let heard = [Subject.notes, .byEar].flatMap { Course($0, Settings(), scratch.appending(path: UUID().uuidString)).path }, real = ["made:major:V7", "made:minor:iv", "leads:major:V7", "leads:minor:vii°7", "leads:major:vii°", "leads:minor:V/V", "home:major", "home:minor:away", "ending:perfect", "ending:imperfect", "ending:half", "ending:deceptive", "ending:plagal", "ending:none", "foreign:passing", "foreign:neighbour", "foreign:suspension", "foreign:appoggiatura", "foreign:anticipation", "moved:major:V", "moved:minor:III", "tune:3", "made:none"]
        for item in heard.filter({ Int($0) == nil }) + real { run.say("\(item): \(Quiz.name(item) ?? "no name") · \(Quiz.isAnswer(item) ? "the answer · " : "")\(Quiz.explained(item) ?? "nothing") · \(Ability.heard(item).sorted().joined(separator: " "))") }
        for item in heard.filter({ Int($0) == nil }).enumerated().filter({ $0.offset % 4 == 0 }).map(\.element) { run.say("  in C and in C minor, \(item): \(Quiz.explained(item, besides: MusicKey(rawValue: 7)) ?? "-") / \(Quiz.explained(item, besides: MusicKey(rawValue: 19)) ?? "-")") }
        for name in ["I", "V7", "ii6", "vii°7", "V/V", "IV"] { for isMinor in [false, true] { for isExact in [false, true] { run.say("beside \(name)\(isMinor ? " in minor" : "")\(isExact ? ", all its notes" : ""): " + Quiz.lookalikes(name, isMinor: isMinor, isExact: isExact).joined(separator: " ")) } } }
        try run.compare("plan what is said of questions")
    }

    // MARK: The first steps

    @Test func theFirstSteps() throws {
        var run = WholeRun()
        func words(_ event: Sheet.Event) -> String { event.pitches.map { "\($0.step)" + ($0.alter == 0 ? "" : "(\($0.alter))") }.joined(separator: "+") + ":\(event.length.type)" + (event.length.dots > 0 ? "." : "") }
        func words(_ bar: Sheet.Bar) -> String {
            let time = bar.time.map { "\($0.beats)/\($0.unit) " } ?? "", signs = bar.sharps.map { "signs \($0) " } ?? ""
            return time + signs + bar.voices.map { $0.events.map { words($0) }.joined(separator: " ") }.joined(separator: " // ")
        }
        for (number, level) in [-0.1, 0, 0.19, 0.2, 0.39, 0.4, 0.59, 0.6, 0.79, 0.8, 0.99, 1, 1.4].enumerated() {
            for seed in 0..<4 {
                let key = MusicKey(rawValue: [7, 8, 6, 9, 5, 22, 23, 21, 10, 4][(number + 3 * seed) % 10]), own = FirstSteps(level: level, key: key, seed: seed + 10 * number), sheet = own.sheet
                run.say("\(level), \(own.id), \(own.stage.name), \(key.name)\(sheet.isMinor ? ", minor" : ""), “\(sheet.title)”: " + sheet.bars.map(words).joined(separator: " | "))
            }
        }
        run.say(["first:1:2", "made/1", "first"].map { "\($0) \(FirstSteps.isOne($0))" }.joined(separator: ", "))
        try run.compare("plan first steps")
    }

    // MARK: The skills

    /// Lines of the record as the trainings write them, and some that none can read.
    private static func record(_ day: Int) -> [String] {
        var out: [String] = []
        func notes(_ count: Int, _ mark: (Int) -> Int) -> String { "[" + (0..<count).map { "[\($0 * 240),\(55 + ($0 * 5 + day) % 24),\($0 % 2),\(mark($0))]" }.joined(separator: ",") + "]" }
        for turn in 0..<6 {
            let number = day * 7 + turn, low = 60 + number % 12, isGood = number % 5 != 0, right = isGood ? "true" : "false"
            out.append(#"{"kind":"ear","notes":[\#(low),\#(low + turn)],"played":[\#(low),\#(low + turn + (isGood ? 0 : 1))],"right":\#(right)}"#)
            out.append(#"{"kind":"byear","chord":"\#(["interval:u\(1 + turn)", "chord:m7:1", "mode:dorian", "melody:2", "bass:major:I V", "degree:minor3"][turn])","symbol":"\#(4 + turn)","played":[],"right":\#(day > 60 ? "true" : right)}"#)
            out.append(#"{"kind":"theory","chord":"\#(["above:u4", "numeral:major:V7", "scale:dorian", "cadence:major:perfect", "tones:7", "figures:6"][turn])","symbol":"\#(12 - turn)","played":[],"right":\#(number % 3 == 0 ? "false" : "true")}"#)
            out.append(#"{"kind":"chord","chord":"\#(["0:", "2:m7", "7:7", "9:m", "5:maj7", "11:m7b5"][turn])","symbol":"\#(["C", "D-7", "G7", "Am", "FΔ", "Bø"][turn])","played":[],"right":\#(turn == 5 && day < 70 ? "false" : right)}"#)
        }
        let more = day % 3 == 0 ? #","shade":"growing:2","shaded":0.\#(3 + day % 6),"even":0.\#(5 + day % 5),"figures":{"c.m7":[0.5,8],"":[0.9,30],"t.major:run":[0.\#(1 + day % 9),12],"h.3/2":[0.4]}"# : ""
        out.append(#"{"kind":"technique","exercise":"major:run:\#(4 + day % 8)","key":\#(4 + day % 8),"notes":\#(notes(16) { $0 % 7 == 0 ? 1 : 2 })\#(more)}"#)
        out.append(#"{"kind":"rhythm","exercise":"\#(["triplets:2", "3/2:0", "dotted:3"][day % 3])","key":7,"notes":\#(notes(14) { day < 40 && $0 % 2 == 0 ? 0 : 2 })}"#)
        out.append(#"{"kind":"progression","exercise":"I-V:close:\#(["symbols", "numerals", "notes"][day % 3])","key":\#(day % 15),"notes":\#(notes(12) { ($0 + day) % 4 == 0 ? 0 : 2 })}"#)
        out.append(#"{"kind":"solo","exercise":"I-V:\#(["tones", "guide", "motif", "scale"][day % 4]):symbols","key":\#(day % 15),"share":0.6,"notes":\#(notes(10) { $0 % 3 })}"#)
        out.append(#"{"kind":"lead","exercise":"shell:symbols:made","key":\#(day % 15),"notes":\#(notes(10) { $0 % 3 == 0 ? 0 : 2 })}"#)
        out.append(#"{"kind":"transposed","exercise":"five:\#(day % 4 - 1):made","key":\#(day % 15),"notes":\#(notes(10) { $0 % 2 + 1 })}"#)
        out.append(#"{"kind":"\#(["reading", "free", "passage", "piece"][day % 4])","exercise":"made/\#(day)","key":\#(3 + day % 9),"notes":\#(notes(24) { ($0 * 3 + day) % 5 == 0 ? 0 : 2 }),"again":\#(day % 9 == 0)}"#)
        if day % 20 == 0 { out += ["{", #"{"kind":"none","exercise":"a","key":7,"notes":[[0,60,0,2]]}"#, #"{"kind":"reading","exercise":"a","key":7,"notes":[[0,60,0]]}"#, #"{"kind":"progression","exercise":"a","key":7,"notes":[[0,60,0,2]]}"#, #"{"kind":"practice","event":"start"}"#] }
        return out
    }

    @Test func theSkills() throws {
        var run = WholeRun()
        Log.on = true
        for day in [0, 1, 2, 3, 20] {
            for line in Self.record(day) {
                var rows: SkillMap.Rows = [:]
                SkillMap.count(Data(line.utf8), in: &rows)
                run.say(String(line.prefix(70)) + " → " + rows.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value.points)/\($0.value.count)" }.joined(separator: "; "))
            }
        }
        let home = scratch.appending(path: UUID().uuidString), folder = home.appending(path: "notes"), statistics = Statistics(home.appending(path: "statistics"))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let map = SkillMap(home)
        for day in 0..<100 {
            Today.held = Self.noon + Double(day) * 86400
            if ![12, 13, 50, 51, 52, 53, 54, 55, 56, 57, 58].contains(day) {
                try Self.record(day).joined(separator: "\n").write(to: folder.appending(path: Statistics.name(.practice) + ".jsonl"), atomically: true, encoding: .utf8)
                for subject in [Subject.keys, .chords, .rhythm] where day < 80 || subject != .rhythm { statistics.practise(subject, now: Today.held!); statistics.practise(subject, now: Today.held! + 20); statistics.rest(now: Today.held! + 21) }
            }
            guard [0, 6, 13, 27, 44, 58, 83, 99].contains(day) else { continue }
            map.refreshNow()
            let report = map.report
            run.say("day \(day), gaps: " + report.gaps.map { "\($0.text) (\(String(format: "%.2f", $0.weight)), \($0.shares), \($0.counted))" }.joined(separator: " | "))
            run.say("  moved: " + report.moved.map { "\($0.ability.name) \($0.shares) of \($0.counted)\($0.isBetter ? ", better" : "")" }.joined(separator: " | ") + " stuck: " + report.stuck.map { "\($0.ability.name) \($0.shares) of \($0.counted)" }.joined(separator: " | "))
            run.say("  notices: " + map.notices(statistics, Set(Subject.allCases)).map(\.line).joined(separator: " | ") + " of Chord notation: " + map.notices(statistics, [.chords, .rhythm]).map(\.line).joined(separator: " | "))
            run.say("  to come: " + Subject.allCases.map { "\($0.rawValue) \(map.gaps($0).map(\.id))" }.joined(separator: " "))
            if [6, 99].contains(day) { run.say("  lines: " + report.lines.map { "\($0.ability.name) \($0.numbers ?? "-") \($0.when) ±\(String(format: "%.3f", $0.margin))" }.joined(separator: " | ")) }
            var rows = SkillRows(report: report)
            rows.open = [.keys]
            run.say("  on the page: " + SkillRows.subjects.map { "\($0.rawValue) \(rows.lines($0).count) \(rows.button($0) ?? "-")" }.joined(separator: ", "))
        }
        try run.compare("plan skills")
    }

    /// Each ability by its name, and the items that train it.
    @Test func theNamesOfTheSkills() throws {
        var run = WholeRun(), ids: Set<String> = []
        for day in 0..<30 { for line in Self.record(day) { var rows: SkillMap.Rows = [:]; SkillMap.count(Data(line.utf8), in: &rows); ids.formUnion(rows.keys.flatMap { $0.split(separator: " ").map(String.init) }) } }
        ids.formUnion(["r", "r.none", "r.score", "e.note.3", "e.row.4", "e.up.13", "e.down.12", "e.kind.chord", "e.keys.few", "e.turn.2", "b.kind.melody", "y.keys.many", "c.root.10", "c.kind.sus4", "c.bass", "c.written", "h.hand.0", "h.hand.1", "h.ratio.3/2", "h.ratio.none", "h.none", "l.way.walking", "l.way.none", "l.shown.notes", "l.hand.1",
                       "i.way.fours", "i.way.none", "m.kind.hymns", "m.kind.five", "m.by.2", "m.by.-3", "m.by.none", "p.voicing.rootless", "p.voicing.none", "p.shown.numerals", "p.hand.0", "p.keys.many", "t.loud.signs", "t.loud.growing", "t.loud.none", "t.even", "t.form.run", "t.form.none", "t.group.scales", "t.group.none", "t.hand.0", "t.keys.few", "f.c.m7", "f.t.major:run", "f.h.3/2", "f.h.none"])
        let paths = Dictionary(uniqueKeysWithValues: Subject.allCases.filter { ![.leads, .passages].contains($0) }.map { ($0, Course($0, Settings(), scratch.appending(path: UUID().uuidString)).path) })
        for id in ids.sorted() {
            let own = Ability(id: id), all = paths.sorted { $0.key.rawValue < $1.key.rawValue }.flatMap { subject, path in path.enumerated().filter { path.count < 300 || $0.offset % 5 == 0 }.map(\.element).filter(own.trains).map { "\(subject.rawValue) \($0)" } }
            run.say("\(id): \(own.name), \(own.subject.rawValue), \(own.least) \(own.unit); \(all.count) such as \(all.prefix(3).joined(separator: ", ")) … \(all.last ?? "-")")
        }
        for id in ["shell:2", "walking:-5", "block:0"] { run.say("\(id): " + ["l.way.shell", "l.way.walking", "l.keys.few", "l.keys.many"].filter { Ability(id: $0).trains(id) }.joined(separator: " ")) }
        try run.compare("plan names of skills")
    }

    /// What makes a line hard to read.
    @Test func whatIsHardToRead() throws {
        var run = WholeRun()
        typealias Line = [(tick: Int, key: Int, staff: Int)]
        let lines: [(String, Line)] = [
            ("nothing", []), ("steps", [(0, 60, 0), (480, 62, 0), (960, 64, 0), (1440, 65, 0)]), ("leaps and chords", [(0, 60, 0), (0, 64, 0), (480, 72, 0), (480, 76, 0), (480, 79, 0), (960, 60, 0), (1440, 67, 0), (1440, 68, 0)]),
            ("low and high", [(0, 57, 0), (240, 84, 0), (480, 88, 0), (960, 62, 1), (1440, 36, 1), (1920, 40, 1), (1920, 60, 1), (2400, 59, 0), (2400, 61, 1)]), ("off the beat", [(240, 60, 0), (480, 62, 0), (720, 64, 0), (1560, 65, 0), (1680, 67, 0), (2400, 67, 0), (2760, 64, 0)]),
            ("triplets", [(0, 60, 0), (160, 62, 0), (320, 64, 0), (480, 48, 1), (560, 50, 1), (640, 52, 1)]), ("sixteenths", [(0, 60, 0), (120, 62, 0), (240, 64, 0), (360, 65, 0)]), ("against each other", [(0, 60, 0), (160, 62, 0), (320, 64, 0), (0, 48, 1), (240, 50, 1), (480, 48, 1), (480, 64, 0), (720, 65, 0)])]
        for (name, line) in lines { for key in [0, 3, 6, 7, 8, 11, 14, 22, 25] {
            run.say("\(name) in \(MusicKey(rawValue: key).name): " + Ability.reading(line, in: MusicKey(rawValue: key)).map { $0.sorted().joined(separator: "+") }.joined(separator: " | "))
        } }
        for (name, line) in lines { run.say("\(name) in a score: " + Ability.reading(line, in: MusicKey(rawValue: 7), isScore: true).map { $0.sorted().joined(separator: "+") }.joined(separator: " | ")) }
        let drawn = (-4...4).map { Optional((staff: $0 % 2 == 0 ? 0 : 1, ledgers: $0)) } + [nil]
        for (name, line) in lines { run.say("\(name) as drawn: " + Ability.reading(line, in: MusicKey(rawValue: 7), drawn: drawn).map { $0.sorted().joined(separator: "+") }.joined(separator: " | ")) }
        try run.compare("plan what is hard to read")
    }

    // MARK: Time and answers

    @Test func timeAndAnswers() throws {
        var run = WholeRun()
        let home = scratch.appending(path: UUID().uuidString), statistics = Statistics(home.appending(path: "statistics")), subjects: [Subject] = [.keys, .chords, .theory, .rhythm, .solo]
        statistics.targets = ["theory": 2, "chords": 0, "rhythm": 30]
        func page(_ name: String) {
            let week = PracticeWeek(statistics: statistics, subjects: subjects), days = Statistics.last(7), bars = week.bars(days)
            run.say("\(name): week " + days.map { "\(Statistics.name($0)) \(week.total($0))" }.joined(separator: ", ") + "; \(bars.isStacked ? "stacked" : "side by side"), most \(Int(bars.most)), up to \(String(format: "%.1f", bars.top)), " + bars.parts.compactMap { part in bars.number(part).map { "\(part.subject.rawValue) \($0)\(part.isFull ? "" : " pale")" } }.joined(separator: " "))
            run.say("  today " + subjects.map { "\(week.today($0) ?? "-") \(week.spokenToday($0) ?? "-") \(week.way($0).map { String(format: "%.2f", $0) } ?? "-") \(week.spokenWeek($0, days))" }.joined(separator: " | ") + "; \(week.sum(subjects, days)) \(week.hasTargets)")
            let streak = statistics.streak()
            run.say("  \(streak.now) and \(streak.longest), practised " + statistics.practised.map(Statistics.name).joined(separator: " "))
            for span in PracticeSpan.allCases { let all = span.days(statistics); run.say("  \(span.rawValue): \(all.count) days from \(all.first.map(Statistics.name) ?? "-")\(span.byMonth ? " by month" : "")") }
        }
        page("at first")
        for day in 0..<45 where ![4, 5, 17].contains(day) {
            Today.held = Self.noon + Double(day) * 86400
            for (number, subject) in subjects.enumerated() where (day + number) % 3 != 0 || day == 44 {
                statistics.begin(subject)
                var now = Today.held!
                for step in 0..<(5 + (day * 3 + number * 7) % 60) { now += Double([8, 25, 29, 31, 12][(step + day) % 5]); statistics.practise(subject, now: now) }
                statistics.rest(now: now + Double(day % 40))
                let item = [Subject.keys: "\(5 + day % 5)", .chords: ["0:", "9:m7", "2:m"][day % 3], .theory: ["above:u4", "scale:dorian", "numeral:major:V7"][day % 3], .rhythm: "triplets:2", .solo: "I-V:tones:7"][subject]!
                if subject.isPlayed { statistics.set(subject, [item: Tally(points: Double(day % 9) + 0.5, count: 10)]) } else { statistics.add(subject, [(item, day % 4 != 0), (item, true), ("none:1", false)]) }
            }
            if [0, 1, 3, 6, 18, 44].contains(day) { page("day \(day)") }
        }
        for subject in subjects {
            run.say("\(subject.title): all " + subject.ranked(statistics.allTime(subject)).map { "\($0.name) \($0.tally.right ?? "-") \($0.tally.wrong)" }.joined(separator: ", ") + "; session " + subject.ranked(statistics.session(subject)).map(\.name).joined(separator: ", ") + "; \(statistics.noErrors(subject, told: nil))")
            for chosen in [nil, subject.ranked(statistics.allTime(subject)).first?.name] {
                let sums = AnswerSums(statistics: statistics, subject: subject, chosen: chosen)
                let parts = sums.parts.map { "\($0.name) \($0.tally.wrong)" }.joined(separator: ", "), points = sums.points.suffix(8).map { String(format: "%.2f", $0.value) }.joined(separator: " ")
                run.say("  \(sums.heading), \(sums.total), \(parts); \(points); tapped \(sums.tapped("m") ?? "none")")
                run.say("  numbered \(DayRange(points: sums.points).isNumbered), \(DayRange(points: sums.points).days.lowerBound == sums.points.first?.day)")
            }
        }
        statistics.flush(); statistics.notes.flush()
        // What an older version wrote, and what nobody can read.
        try Data(#"{"byEar chord:m:0":{"points":3,"count":4},"byEar melody:1":{"points":1,"count":2},"notes chord:m:0":{"points":1,"count":1}}"#.utf8).write(to: home.appending(path: "statistics/2026-01-05.json"))
        try Data("{".utf8).write(to: home.appending(path: "statistics/2026-01-06.json"))
        try Data("none".utf8).write(to: home.appending(path: "statistics/readme.txt"))
        let again = Statistics(home.appending(path: "statistics"))
        run.say("read again: " + Subject.allCases.map { "\($0.rawValue) \(again.allTime($0).values.reduce(Tally(), +).count) in \(again.history($0).count) days" }.joined(separator: ", ") + "; \(again.practised.count) days, targets " + Subject.allCases.map { "\(again.target($0).map { "\(Int($0))" } ?? "-")" }.joined(separator: " "))
        run.say("words " + [0, 1, 29, 30, 59, 3540, 3600, 3660, 7199, 7230, 90000].map { spoken($0) }.joined(separator: ", ") + "; days " + ["2026-02-30", "2026-1", "x-y-z", "2026-12-31"].map { Statistics.date($0).map(Statistics.name) ?? "none" }.joined(separator: ", "))
        run.files(home)
        try run.compare("plan time and answers")
    }

    /// What the page of all statistics says of a week, a month, a year and of all time.
    @Test func theStatistics() throws {
        var run = WholeRun()
        let home = scratch.appending(path: UUID().uuidString), statistics = Statistics(home.appending(path: "statistics")), subjects: [Subject] = [.keys, .chords, .theory, .technique], settings = Settings()
        let courses = subjects.map { Course($0, settings, home.appending(path: "course")) }
        statistics.targets = ["theory": 5, "chords": 1]
        func page(_ name: String) {
            run.say(name)
            for span in PracticeSpan.allCases {
                let days = span.days(statistics), parts = span.parts(days), shown = statistics.shown(parts), step = span.step(parts.count)
                run.say("  \(span.rawValue), \(days.count) days, \(parts.count) bars\(span.byMonth ? " by month" : ""), first “\(parts.first.map { span.name($0.start) } ?? "-")”, up to \(String(format: "%.1f", span.top(parts, statistics))), a line each \(step.count) \(step.unit): " + statistics.sums(days).map { "\($0.name) \($0.value)" }.joined(separator: " · "))
                run.say("    shown \(shown.count): " + shown.prefix(5).map { one in "\(span.name(one.start)): " + statistics.trained(one.days).map(\.words).joined(separator: ", ") }.joined(separator: " | "))
                for course in courses { run.say("    \(course.subject.title): " + statistics.facts(course.subject, days, course).map { "\($0.name) \($0.value)" }.joined(separator: " · ")) }
            }
        }
        page("at first")
        for day in [0, 1, 2, 9, 31, 33, 34, 35, 36, 80, 200, 399, 400] {
            Today.held = Self.noon + Double(day) * 86400
            for (number, subject) in subjects.enumerated() where (day + number) % 4 != 0 {
                statistics.begin(subject)
                var now = Today.held!
                for _ in 0..<(3 + (day * 5 + number * 11) % 40) { now += 20; statistics.practise(subject, now: now) }
                statistics.rest(now: now + 5)
                let item = [Subject.keys: "\(5 + day % 5)", .chords: "9:m7", .theory: "scale:dorian", .technique: "major:run"][subject]!
                if subject.isPlayed { statistics.set(subject, [item: Tally(points: Double(day % 9) + 0.5, count: 10)]) } else { statistics.add(subject, [(item, day % 4 != 0), (item, true)]) }
            }
            if [0, 2, 36, 400].contains(day) { page("day \(day)") }
        }
        run.say("a line each " + [0.0, 4, 5, 5.1, 26, 74, 76, 200, 1400, 1600, 2900, 3100, 5900, 6100, 90000].map { "\($0): \(Statistics.step(upTo: $0))" }.joined(separator: ", "))
        try run.compare("plan the statistics")
    }

    // MARK: Messages

    @Test func theMessages() async throws {
        var run = WholeRun()
        Log.on = true
        for (name, holds, seconds, length) in [("that wait", true, 8, 10), ("that go", false, 8, 10), ("that go soon", false, 2, 1)] {
            let notices = Notices()
            var done = 0, now = Self.noon
            (notices.settings.noticeHolds, notices.settings.noticeSeconds, notices.settings.breakLength) = (holds, seconds, length)
            func say(_ what: String) { run.say("\(name), \(what): \(notices.open.map { "\($0.id) “\($0.text)” \($0.icon) \($0.choices.map { "\($0.name) \($0.act)" })" } ?? "none")\(notices.holds ? ", holds" : ""), \(Int(notices.practised)) s, done \(done)") }
            func press(_ pedal: Int) -> String { let did = notices.act([Act].of(pedal)); return "\(Act.name(pedal)) \(did.isUsed ? "used" : "not used"), left for the page \(did.rest.map(\.rawValue))" }
            say("at first"); notices.gap(now: now); say("a gap")
            for (number, pedal) in Act.pedals.enumerated() {
                notices.isAtWork = number == 2
                notices.add(.init(id: "due", text: "Something is due", button: number == 1 ? nil : "Now", action: { done += 1 }))
                notices.add(.init(id: "due", text: "Something else is due", button: number == 1 ? nil : "Now", action: { done += 10 }))
                notices.add(.init(id: "more", text: "One more", icon: "star"))
                say("gap \(notices.gap(now: now))"); say("gap again \(notices.gap(now: now))")
                say(press(pedal)); say("gap after it \(notices.gap(now: now))"); say("and after that \(notices.gap(now: now))")
                notices.drawn(-10); say("drawn a little"); notices.drawn(-31); say("drawn away"); notices.played(); say("a key")
                notices.dismiss(); _ = notices.gap(now: now); notices.dismiss()
            }
            for minute in 0..<14 { now += 60; notices.practised(60, now: now); if minute % 4 == 0 { say("after \(minute) min, gap \(notices.gap(breakAfter: 5, now: now))"); notices.accept() } }
            now += Double(60 * length); notices.practised(5, now: now); say("after a rest"); notices.breakAfter = 1
            for _ in 0..<3 { now += 30; notices.practised(30, now: now) }
            say("gap \(notices.gap(now: now))"); await go(Double(seconds) - 0.5); say("nearly its time"); await go(1); say("its time")
            say("no message, " + press(67)); say("no message, " + press(64))
        }
        try run.compare("plan messages")
    }

    // MARK: The home screen and the start pages

    @Test func theHomeScreen() async throws {
        var run = WholeRun()
        for saved in ["{}", #"{"hidden":["keys","leads","transposing","freePlay"]}"#, #"{"practiceWithout":["notes","chords","keys","leads"]}"#, #"{"technique":{"chosen":true,"materials":["major"],"keys":[15]}}"#, #"{"keyCount":25,"mostKeys":25,"technique":{"chosen":true,"materials":["major"],"forms":["Scale or arpeggio"],"keys":[9]},"rhythm":{"chosen":true,"skills":[]}}"#] {
            let settings = try Settings(saved: Data(saved.utf8))
            await known(settings)
            let courses = Courses(settings, scratch.appending(path: UUID().uuidString)), offer = courses.offer(settings)
            run.say("\(saved): offer \(offer.isOpen) \(offer.words ?? "-"); notices \(courses.notices(settings, lost: ["lost: one"])); empty \(courses.empty(settings).map(\.rawValue)); shown \(settings.shown.map(\.rawValue))")
            for (hasTunes, hasMusic) in [(true, true), (false, true), (true, false)] { run.say("  tunes \(hasTunes) music \(hasMusic): \(courses.all(settings, hasTunes: hasTunes, hasMusic: hasMusic).keys.map(\.rawValue).sorted())") }
            for columns in 1...3 { let cards = Category.cards(settings, columns: columns); run.say("  \(columns) columns: " + (0..<columns).map { Category.column($0, of: columns, cards).map { "\($0.rawValue) (\($0.places(settings).map { "\($0.id) \($0.title)" }.joined(separator: ", ")))" }.joined(separator: " ") }.joined(separator: " / ")) }
        }
        run.say("widths " + [300.0, 359, 360, 699, 700, 799, 800, 1200].map { "\(Int($0)) \(Category.columns($0, isLarge: false))\(Category.columns($0, isLarge: true))" }.joined(separator: " "))
        for count in 1...3 { for wanted in [100.0, 400, 700] { for width in [320.0, 500, 768, 1024, 1194] { run.say("switch of \(count), \(Int(wanted)) in \(Int(width)): \(Switch(count, wanted: wanted, width: width, isCompact: false)) \(Switch(count, wanted: wanted, width: width, isCompact: true))") } } }
        let statistics = Statistics(scratch.appending(path: UUID().uuidString)), places: [Place] = [.training(.keys), .training(.leads), .freePlay, .repertoire]
        statistics.practise(.keys); statistics.practise(.keys, now: .now + 20)
        var opened = Opened(places[0]), settings = Settings()
        func say(_ what: String) { run.say("\(what): \(opened.place.title), open \(opened.open?.title ?? "none"), \(opened.before), number \(opened[among: places])") }
        say("opened"); opened.turn(statistics); say("turned"); opened[among: places] = 1; say("another"); opened.turn(statistics); say("turned"); opened.place = places[1]; say("the same"); opened.place = .freePlay; opened.turn(statistics); say("free play")
        for (card, isOpen) in [("a", true), ("b", true), ("a", false), ("c", false)] { settings.open(card, isOpen); run.say("\(card) \(isOpen): \(settings.homeOpen.sorted())") }
        try run.compare("plan home screen")
    }

    @Test func theStartPages() throws {
        var run = WholeRun()
        func state(_ own: StartState) -> String { "\(own.isEmpty ? "empty" : "open") \(own.note ?? "-")" }
        let hand = #""autoSolo":false,"autoHarmony":false,"autoRhythm":false,"autoTechnique":false"#
        let all = ["{}", "{\(hand)}", #"{\#(hand),"solo":{"ways":[]},"harmony":{"isFree":false},"rhythm":{"kind":"Echo"},"technique":{"materials":["major"],"forms":["Scale or arpeggio"],"keys":[7,8]}}"#, #"{\#(hand),"harmony":{"isFree":true},"rhythm":{"kind":"Polyrhythm"},"technique":{"isFree":true,"materials":["major"],"keys":[7]}}"#,
                   #"{\#(hand),"harmony":{"isFree":false,"voicings":[]},"rhythm":{"skills":[]},"technique":{"materials":[]}}"#, #"{\#(hand),"harmony":{"isFree":true,"progressions":[]},"rhythm":{"on":"Scales","keys":[]},"technique":{"isFree":true,"keys":[]}}"#, #"{"technique":{"chosen":true,"materials":["major"],"forms":["Scale or arpeggio"],"keys":[7]}}"#]
        for saved in all {
            let settings = try Settings(saved: Data(saved.utf8)), course = Course(.technique, settings, scratch.appending(path: UUID().uuidString))
            for day in 0..<3 {
                Today.held = Self.noon + Double(day) * 86400
                run.say("\(saved), \(day): improvisation \(state(settings.soloStart)), progressions \(state(settings.harmonyStart)), rhythm \(state(settings.rhythmStart)), technique \(state(settings.techniqueStart(course))), fastest \(settings.fastest ?? "-")")
                // Some of what is chosen has its turn today.
                let today = Date.days(since: 2026)
                var ids: [String: Int] = [:]
                for own in settings.technique.exercises.prefix(day + 1) { for key in own.keys { ids["\(own.id):\(key.rawValue)"] = 60 + 7 * key.rawValue } }
                for own in settings.harmony.works.prefix(day + 1) { for key in 4...10 { ids["\(own.id):\(key)"] = 66 } }
                for own in settings.rhythm.works.prefix(2 + day) { ids["\(own.id):0"] = 70 }
                Kept.set(ids.mapValues { (tempo: Int) -> Speeds.Last in Speeds.Last(tempo: tempo, day: today, isOver: true) }, "lastSpeeds")
                Kept.set(ids.mapValues { (tempo: Int) -> Speeds.Best in Speeds.Best(tempo: tempo, at: Self.noon) }, "speeds")
                Speeds.shared = Speeds()
                run.say("  after a turn: progressions \(state(settings.harmonyStart)), rhythm \(state(settings.rhythmStart)), technique \(state(settings.techniqueStart(course))), fastest \(settings.fastest ?? "-")")
            }
        }
        let statistics = Statistics(scratch.appending(path: UUID().uuidString))
        for saved in [#"{"keyCount":25,"mostKeys":25,"technique":{"chosen":true,"materials":["major"],"forms":["Scale or arpeggio"],"keys":[9]}}"#, "{}"] { for subject in [Subject.technique, .keys, .theory] {
            let settings = try Settings(saved: Data(saved.utf8)), course = Course(subject, settings, scratch.appending(path: UUID().uuidString))
            for isEmpty in [false, true] { let page = StartPage(course: course, settings: settings, statistics: statistics, isEmpty: isEmpty); run.say("\(saved) \(subject.rawValue): off \(page.isOff), lacks \(page.lacks ?? "-"), levels \(page.levels != nil), errors \(page.hasErrors)") }
            statistics.begin(.theory); statistics.add(.theory, [("above:u4", false)])
        } }
        var opens = StartOpens(), settings = Settings()
        for waits in [true, false] { for step in 0..<4 {
            settings.waitForPedal = waits
            if step == 1 { opens.start(byPedal: false) } else if step == 2 { opens.start(byPedal: true) } else if step == 3 { opens.playAnyway(); opens.showsSettings = waits }
            run.say("waits \(waits), step \(step): begun \(opens.isBegun), anyway \(opens.anyway), waits \(opens.waits(settings)), covered \(opens.isCovered(false)) \(opens.isCovered(true))")
        } }
        try run.compare("plan start pages")
    }

    // MARK: A piece that is learned

    private static func longPiece(_ kind: Int) -> Sheet {
        let bars = (0..<24).map { bar -> (String, String) in
            let isEnd = bar % 8 == 7, low = ["C3", "F3", "G3", "A3"][bar % 4]
            let upper = isEnd ? "C5:2 r:2" : bar % 4 == 3 ? "E5:2~ E5:2" : kind == 2 ? "C5:16 D5:16 E5:16 F5:16 G5:16 F5:16 E5:16 D5:16 C5:16 D5:16 E5:16 F5:16 G5:16 F5:16 E5:16 D5:16" : bar % 5 == 0 ? "C5:8 D5:8 E5:8 F5:8 G5:4 E5:4" : "C5:4 E5:4 G5:4 E5:4"
            return (upper, kind == 1 ? "\(low):1" : isEnd ? "\(low):2 r:2" : "\(low):4 \(low):4 \(low):2")
        }
        var own = sheet([(0, bars.map(\.0).joined(separator: " | ")), (1, bars.map(\.1).joined(separator: " | "))], title: "Made for the tests")
        own.bars[12].sharps = -2
        own.tempo = [100, 60, 12][kind]
        return own
    }

    /// In cycles (PieceTurns.swift): freely, the sections, with the metronome, put away and back, as the page names each step; one day left in the middle, other sections, a week away.
    @Test(arguments: 0..<3) func aPieceIsLearned(_ kind: Int) throws {
        var run = WholeRun(), texts = Texts(), learning = LearningTurn()
        let settings = Settings()
        Log.on = true
        PieceTurns.shared = PieceTurns(isKept: false); PieceTurns.shared.offers = { [] }
        var piece = Work(id: Pieces.newID(), sheet: Self.longPiece(kind), source: .hand)
        run.hides = [piece.id: "the piece"]
        Pieces.shared.save(piece)
        func rows(_ name: String, _ all: [LearningSteps.Row]) -> String { all.isEmpty ? "" : "\n  \(name): " + all.map { "\($0.title) — \($0.text) \($0.image)" }.joined(separator: " | ") }
        func tempos(_ steps: LearningSteps) -> String { steps.tempos.map { own in "\(Int(own.usual)): " + own.points.map { "\($0.bar) \(Int($0.tempo))" }.joined(separator: ", ") } ?? "none" }
        for day in 0..<26 where day < 14 || day > 20 {
            Today.held = Self.noon + Double(day) * 86400
            let today = Date.days(since: 2026)
            for number in 0..<5 {
                piece = Pieces.shared[piece.id]!
                let steps = LearningSteps(piece: piece)
                if number == 0 { run.say("day \(day), \(steps.standing)" + texts(rows("whole", steps.whole) + rows("sections", steps.sections) + rows("hard", steps.hard)) + "\n  tempos " + tempos(steps)) }
                // Put away it waits for its day.
                guard steps.turn.isBegun || steps.turn.due ?? today <= today, let next = steps.turn.left.first else { break }
                learning.begin(next, of: piece, settings)
                guard let part = learning.part else { break }
                run.say("  plays \(next): \(part)")
                if next.bars != nil, let most = part.most {
                    // A section gets faster from round to round, up to what the player manages on that day.
                    guard var climb = Speeds.shared.climb(part.speed, [0], start: part.tempo, most: most, limit: Climb.unlimited, least: min(settings.playing.slowest, part.tempo), settings.push) else { run.say("    had its turn today"); break }
                    let limit = most * min(100, 55 + 6 * day) / 100
                    var rounds: [String] = []
                    while !climb.isOver, rounds.count < 60 {
                        var turn = Climb.Turn.free
                        if case .graded(let tempo) = climb.round { turn = tempo <= limit ? .clean : .mistake; rounds.append("\(tempo)\(turn == .clean ? "" : " wrong")") } else { rounds.append("free") }
                        _ = climb.count(turn, settings.push)
                        _ = Speeds.shared.keep(climb, of: part.speed, clean: turn == .clean ? climb.clean.last : nil)
                    }
                    run.say("    " + rounds.joined(separator: ", "))
                } else {
                    for bar in part.bars where !(day == 2 && bar > 9) {
                        let hard = bar % 7 == 3 ? 5 : 1, isRight = (bar * 11 + day * 3 + number) % (day < 5 ? 4 : 9) >= hard - (day > 8 ? 4 : 0)
                        piece.plays[bar, default: []].append(.init(share: isRight ? 1 : 0.6 + Double(bar % 3) / 10, isSlow: bar % 11 == 4 && day < 6, day: today))
                    }
                    if next == .free { Pieces.shared.freely = (piece.id, 0, piece.sheet.bars.indices.map { $0 % 9 == 8 ? nil : 70 + Double(($0 * 13) % 90) }) }
                    Pieces.shared.save(piece)
                }
                // While its page is open nothing is counted.
                learning.finish(settings)
                #expect(Pieces.shared[piece.id]?.way == piece.way)
                learning.part = nil
                learning.finish(settings)
            }
            if day == 9 { Pieces.shared.setSections([0, 5, 12], of: piece.id) } else if day == 11 { Pieces.shared.setSections(nil, of: piece.id) } else { continue }
            let steps = LearningSteps(piece: Pieces.shared[piece.id]!)
            run.say("other sections: " + steps.sections.map(\.title).joined(separator: ", ") + ", as suggested \(steps.isAsSuggested)")
        }
        let steps = LearningSteps(piece: Pieces.shared[piece.id]!)
        run.say("bars " + steps.bars.map { "\($0.name) \($0.spoken)\($0.begins ? " begins" : "")\($0.isFirst ? " first" : "")" }.joined(separator: " | ") + "; turned \(steps.begins(turning: 4)) \(steps.begins(turning: 8)) \(steps.begins(turning: 0))")
        Pieces.shared.setSections([3], of: "none")
        run.say("way \(String(describing: steps.piece.way))")
        Pieces.shared.delete(piece.id)
        try run.compare("plan a piece is learned \(["as it is", "with long notes", "with many notes"][kind])")
    }

    // MARK: The record of the app

    private final class Time: @unchecked Sendable { var now = PlanRunTests.noon }

    @Test func theRecord() throws {
        var run = WholeRun()
        let home = scratch.appending(path: UUID().uuidString), folder = home.appending(path: "Logs"), time = Time()
        func all(_ folder: URL) -> String { ((try? FileManager.default.subpathsOfDirectory(atPath: folder.path)) ?? []).sorted().map { $0.replacing(#/-[0-9A-F]{4}-/#, with: "-x-") }.joined(separator: " ") }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for name in ["2026-01-01.log", "2026-09-09.log", "fault-2026-10-10", "fault-2026-10-11", "fault-2026-10-12", "fault-2026-10-13", "notes.txt"] { try Data(repeating: 65, count: 300).write(to: folder.appending(path: name)) }
        for (days, bytes, keptDays, keptBytes) in [(3, 2000, 2, 500), (2, 400, 1, 90), (60, 100_000, 30, 100_000)] {
            let log = LogFile(folder, days: days, bytes: bytes, keptDays: keptDays, keptBytes: keptBytes) { time.now }
            for day in 0..<5 {
                time.now += 86400 + 3661.25
                log.add("day \(day)\nand more"); log.add(String(repeating: "é", count: 40 * day))
                let name = log.keep(Data(repeating: 66, count: 40 + 30 * day), ["a b/c.xml", String(repeating: "long", count: 30) + ".json", "ü_-.pdf", "", "x"][day])
                log.flush()
                run.say("\(days) days, \(bytes) bytes, day \(day): \(name.replacing(#/-[0-9A-F]{4}-/#, with: "-x-")): \(all(folder))")
            }
            for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).filter({ $0.pathExtension == "log" }).sorted(by: { $0.path < $1.path }) { run.say("  \(file.lastPathComponent): " + (try String(contentsOf: file, encoding: .utf8)).replacing(#/-[0-9A-F]{4}-/#, with: "-x-").split(separator: "\n").joined(separator: " / ")) }
        }
        let kept: [String: Any] = ["volume": 3, "a": ["b": ["c": true], "list": [1, 2, 3]], "data": Data(#"{"x":{"y":2},"z":[1]}"#.utf8), "photo": Data([1, 2]), "long": String(repeating: "m", count: 700), "speeds": 3, "spots": [1]], flat = LoggedSettings.flat(kept)
        run.say("flat: " + flat.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: "; "))
        for (last, day) in [([String: String](), "2026-11-06"), (["day": "2026-11-06", "volume": "3", "gone": "1", "a.b.c": "0"], "2026-11-06"), (["day": "2026-11-05", "volume": "4"], "2026-11-06")] { let own = LoggedSettings.start(flat, last, day); run.say("start: \(own.lines.joined(separator: " / ")) next \(own.next.keys.sorted())") }
        run.say("changes: " + LoggedSettings.changes(["a": "1", "b": "2", "c": "3"], ["a": "1", "b": "5", "d": "4"]).joined(separator: " / "))
        var pulse = Pulse()
        for (number, step) in ["ask", "on", "ask", "ask", "quick", "ask", "slow", "ask", "off", "slow", "on", "ask", "off", "ask"].enumerated() {
            let now = Double(number)
            switch step { case "ask": run.say("asked \(pulse.ask(now))"); case "on": pulse.turn(active: true); case "off": pulse.turn(active: false); case "quick": run.say("answer \(pulse.answer(now - 0.4, now).map(String.init) ?? "-")"); default: run.say("answer \(pulse.answer(now - 1.25, now).map(String.init) ?? "-")") }
            run.say("  \(step): active \(pulse.isActive)")
        }
        struct Thing { let frame: CGRect, words: String?; var inside: [Thing] = [] }
        let page = Thing(frame: CGRect(x: 0, y: 0, width: 100, height: 100), words: "page", inside: [Thing(frame: CGRect(x: 10, y: 10, width: 30, height: 30), words: "", inside: [Thing(frame: CGRect(x: 12, y: 12, width: 5, height: 5), words: String(repeating: "w", count: 90))]), Thing(frame: CGRect(x: 10, y: 10, width: 20, height: 20), words: "button"), Thing(frame: CGRect(x: 10, y: 10, width: 20, height: 20), words: "the same")])
        for point in [CGPoint(x: 13, y: 13), CGPoint(x: 11, y: 11), CGPoint(x: 35, y: 35), CGPoint(x: 90, y: 90), CGPoint(x: 101, y: 3)] { run.say("at \(point.x) \(point.y): \(TouchedWords.label(at: point, in: page, frame: \.frame, words: \.words, inside: \.inside) ?? "nothing")") }
        try run.compare("plan the record")
    }

    // MARK: The bars of a page

    @Test func theBarsOfAPage() throws {
        var run = WholeRun()
        let places = BarPlaces(), names = (0..<3).map { _ in UUID() }
        for (line, name) in names.enumerated() { places.set(name, BarPlaces.placed(Dictionary(uniqueKeysWithValues: (0..<4).map { bar in (line * 4 + bar, CGRect(x: 0.25 * Double(bar), y: 0, width: 0.25, height: 0.1)) }), in: CGRect(x: 20, y: 50 + 150 * Double(line), width: 400, height: 40))) }
        places.set(names[2], [7: CGRect(x: 20, y: 350, width: 80, height: 40), 8: CGRect(x: 100, y: 350, width: 100, height: 40)])
        run.say("bars \(places.bars), 7 from \(places.frame(7).map { "\($0)" } ?? "-") to \(places.frame(7, isEnd: true).map { "\($0)" } ?? "-"), 20 \(places.frame(20).map { "\($0)" } ?? "-")")
        for (x, y) in [(25, 60), (130, 95), (419, 52), (421, 140), (0, 0), (300, 290), (150, 420), (600, 200), (210, 371)] { run.say("at \(x) \(y): \(places.bar(at: CGPoint(x: x, y: y)) ?? -1), near \(places.bar(at: CGPoint(x: x, y: y), reach: 30) ?? -1)") }
        for chosen in [nil, 3..<4, 2..<6] as [Range<Int>?] {
            let taps = [nil, 3, 5].map { (bar: Int?) -> String in Range<Int>.tapped(bar, chosen).map { "\($0)" } ?? "none" }.joined(separator: " ")
            let ends = chosen.map { own -> String in " up to " + [0, 3, 9].map { "\(own.upTo($0))" }.joined(separator: " ") + " ends \(own.bar(atEnd: false)) \(own.bar(atEnd: true))" } ?? ""
            run.say("\(chosen.map { "\($0)" } ?? "none"): tapped \(taps)\(ends)")
        }
        for isOther in [false, true] {
            var pull = BarPull(), chosen: Range<Int>? = 1..<3
            for (phase, x, y) in [(PullPhase.began, 30.0, 60.0), (.moved, 230, 60), (.moved, 232, 61), (.moved, 130, 210), (.ended, 130, 210), (.moved, 30, 60), (.began, 30, 900), (.moved, 130, 60), (.ended, 0, 0), (.began, 330, 260), (.moved, 30, 60), (.ended, 30, 60)] {
                let felt = pull.rest(CGPoint(x: x, y: y), phase, places, &chosen) { place, phase in isOther && place.x < 200 }
                run.say("finger \(phase) \(x) \(y)\(isOther ? " beside something else" : ""): \(felt.map { "\($0)" } ?? "-"), \(chosen.map { "\($0)" } ?? "none"), fixed \(pull.fixed ?? -1)")
            }
        }
        var edge = EdgeScroll(), offset = 100.0
        for (number, finger) in [300.0, 660, 690, 699, 699, 699, 699, 650, 699, 699, 40, 10, 2, 2, 2, 300, 2].enumerated() {
            let next = edge.step(finger, from: number > 9 ? 400 : 500, in: 0...700, offset, most: 0...130, at: Double(number) * 0.2)
            offset = next ?? offset
            run.say("edge \(finger): \(next.map { String(format: "%.2f", $0) } ?? "stays")")
        }
        try run.compare("plan bars of a page")
    }

    // MARK: The settings

    /// The first values with every switch turned and every number a little higher, as far as a setting takes it.
    private static func others() throws -> Settings {
        func turned(_ value: Any) -> Any {
            // One of three hands is none: no button sets that.
            if let all = value as? [String: Any] { return Dictionary(uniqueKeysWithValues: all.map { ($0, $0 == "hands" && $1 is NSNumber ? 1 : turned($1)) }) }
            guard let number = value as? NSNumber else { return value }
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return !number.boolValue }
            return number.doubleValue == number.doubleValue.rounded() ? number.intValue + 1 : number.doubleValue + 0.5
        }
        func known(_ own: [String: Any], _ place: [String]) -> [String: Any] {
            own.filter { key, value in (try? Settings(saved: JSONSerialization.data(withJSONObject: (place + [key]).reversed().reduce(value) { [$1: $0] }))) != nil }
        }
        let first = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(Settings())) as? [String: Any])
        var own = known(try #require(turned(first) as? [String: Any]), [])
        for (key, value) in first where own[key] == nil { if let group = turned(value) as? [String: Any] { own[key] = known(group, [key]) } }
        return try Settings(saved: JSONSerialization.data(withJSONObject: own))
    }

    @Test func theSettingsOfATrainingGoBack() throws {
        var run = WholeRun(), texts = Texts()
        let first = Settings(), others = try Self.others()
        run.say("all others: " + others.changes(since: first).joined(separator: " · "))
        for subject in Subject.allCases {
            var own = others
            own.reset(subject)
            run.say("\(subject.rawValue) as at first: " + texts(own.changes(since: others).joined(separator: " · ")) + "; also \(Settings.shared(subject))")
        }
        run.say("slowest " + Settings.paced.map { "\($0.rawValue) \(others[slowest: $0])" }.joined(separator: " ") + "; practice " + Subject.allCases.map { "\($0.rawValue) \(others[practice: $0])" }.joined(separator: " "))
        for (number, subject) in Settings.paced.enumerated() {
            var own = first
            (own[slowest: subject], own[practice: subject]) = (30 + number, .free)
            run.say("  \(subject.rawValue) set: " + own.changes(since: first).joined(separator: " · "))
        }
        try run.compare("plan settings go back")
    }

    @Test func settingsAreReadFromWhatWasKept() throws {
        var run = WholeRun()
        Log.on = true
        let first = Settings()
        for saved in [nil, "", "{", "[1]", "{}", #"{"bars":3}"#, #"{"autoKeys":false,"rhythm":{"kind":"Echo","tempo":77}}"#, #"{"autoKeys":"no","rhythm":{"kind":"none","tempo":77},"harmony":3}"#, #"{"rhythm":{"kind":"none","tempo":"fast"},"autoSolo":false,"what":{"is":1}}"#, #"{"push":{"steps":{"first":"x","second":7}},"technique":{"forms":["none"],"tempo":90}}"#] {
            if let saved { UserDefaults.standard.set(Data(saved.utf8), forKey: "settings") } else { UserDefaults.standard.removeObject(forKey: "settings") }
            let own = Settings.load()
            run.say("\(saved ?? "nothing"): " + own.changes(since: first).joined(separator: " · "))
        }
        Log.lines = Log.lines.map { $0.replacing(#/kept-[^ ]*-settings.json/#, with: "kept-settings.json") }
        try run.compare("plan settings are read")
    }

    /// Each page of the settings as it stands there: its rows, what they say, and the words between them.
    @Test(arguments: [0, 1, 2]) func thePagesOfTheSettings(_ kind: Int) throws {
        var run = WholeRun(), texts = Texts()
        let others = try Self.others()
        let menu = OpenMenu { own in
            if kind == 1 { own = others }
            if kind == 2 { (own.autoNotes, own.autoChords, own.autoKeys, own.autoHarmony, own.autoSolo, own.autoLeads, own.autoTransposing, own.autoRhythm, own.autoTechnique, own.autoByEar, own.autoTheory) = (false, false, false, false, false, false, false, false, false, false, false) }
        }
        /// Lists of many entries are counted: some of them are of the app's own music.
        func say(_ page: String) -> [String] {
            let lines = menu.lines(page), isList = lines.count > 60
            run.say("“\(page)”" + (isList ? ", a long list" : ""))
            if isList { return [] }
            var section = ""
            for line in lines {
                if line.section != section { section = line.section; run.say("  [\(section)]") }
                run.say("  \(line.name): \(line.says)\(line.isGrey ? " (grey)" : "") \(texts(line.about))")
            }
            run.say("  words " + menu.texts(page).map { texts($0) }.joined(separator: " ¦ "))
            return lines.filter { $0.row == nil }.map(\.name)
        }
        var pages = Array(say("").prefix(40))
        pages += Subject.allCases.map(\.title).filter { !pages.contains($0) }
        var seen: Set<String> = []
        for page in pages where seen.insert(page).inserted { for inner in say(page) where !["Order", "Tunes"].contains(inner) && !menu.lines("\(page) › \(inner)").isEmpty { _ = say("\(page) › \(inner)") } }
        if kind == 0 { for subject in Subject.allCases { run.say("“Default values” of \(subject.title): \((try? menu.loss("Default values", subject.title)) ?? "-")") } }
        try run.compare("plan pages of the settings \(["at first", "all others", "by hand"][kind])")
    }

    /// Settings that are made up: each way in which rows stand on a page, hide or lead to another page, and what a search finds of them.
    @Test func theRowsOfAPage() throws {
        var run = WholeRun()
        func row(_ name: String, _ about: String? = nil, _ also: [String] = []) -> Setting<Text> { Setting(Words(name, about), also: also) { Text(name) } }
        func say(_ name: String, _ part: some Part) {
            run.say("\(name): \(part.isSeen(atStart: true) ? "there" : "not there") at the start, \(part.isSeen(atStart: false) ? "there" : "not there") in the menu")
            for node in part.nodes {
                let own = node.findable
                run.say("  \(node.id) · \(node.words.about ?? "-") · key \(node.key) · at \(node.route) · told \(node.told) · also \(node.also) · \(node.needs.map { "\($0.told) at \($0.place)" } ?? "shown") · \(node.open == nil ? "a row" : "a page") · found as \(own.id), \(own.name), \(own.about ?? "-"), \(own.place), \(own.also)")
            }
            let routes = [["Tempo"], ["Look"], ["Look", "Notes"], ["Look", "Notes", "Heads"], ["Look", "Other"], ["Order"], []]
            run.say("  pages " + routes.map { "\($0) \(part.page(at: $0, under: []) != nil) \(part.page(at: ["Music"] + $0, under: ["Music"]) != nil)" }.joined(separator: ", "))
        }
        func notes(_ isOn: Bool) -> Page<Titled<When<Placed<Setting<Text>>>>> { Page("Notes", "How they look") { Titled("Heads") { When(isOn, "Colors") { row("Size", "In steps", ["small", "large"]) } } } }
        func look(_ isOn: Bool) -> some Part { Page("Look", nil, detail: "dark") { row("Dark page"); notes(isOn); Block("More") { row("Dark page", "Once more") } } }
        let isOn = [true, false]
        say("a row", Block { row("Tempo", "How fast", ["slow", "fast"]) })
        say("a row that is grey", row("Tempo").disabled(true)); say("a row with more room", row("Tempo", "How fast").padding(.top, 8)); say("a section with more room", Block("Beat") { row("Tempo") }.padding(.top, 8))
        say("none", Block("Beat") { })
        for own in isOn {
            say("a switch, \(own)", Block("Beat") { When(own, "Metronome", "at “each beat”") { row("Tempo", nil, ["slow"]); row("Volume") } })
            say("a switch in a switch, \(own)", When(own, "Metronome") { When(!own, "Sound") { row("Volume") } })
            say("only where it is, \(own)", Only(own) { row("Tempo"); look(true) })
            say("one or the other, \(own)", Block { if own { row("Tempo") } else { look(false) } })
            say("a page, \(own)", look(own)); say("a page behind a switch, \(own)", When(own, "Sound") { look(own) })
            say("with a name of its own, \(own)", Titled("Beat") { row("Tempo"); Only(own) { OnStart { Text("Listen") } }; look(own) })
        }
        say("several", Block { Each(["Tempo", "Volume", "Tempo"], id: \.self) { row($0) } }); say("several pages", Each(["Look", "Order"], id: \.self) { Page($0, nil) { row("Tempo") } }); say("of none", Each([String](), id: \.self) { row($0) })
        say("words between", Block { Aside { Text("Words") } }); say("only at the start", Block { OnStart { Text("Listen") } })
        say("a list", Page("Order", "What comes first", entries: { [Leaf("G"), Leaf("C", also: ["first"])] }) { Text("List") })
        say("with words above and below", Block { row("Tempo") } header: { Text("Above") } footer: { Text("Below") }); say("with words below", Block { row("Tempo") } footer: { Text("Below") }); say("with words above", Block { row("Tempo") } header: { Text("Above") })
        let all = [Leaf("A"), Leaf("B"), Leaf("A", also: ["second"]), Leaf("B").needing("C", "on")]; run.say("once: " + all.once.map { "\($0.id) \($0.also) \($0.needs == nil)" }.joined(separator: ", "))
        run.say("usual: \(Words("Tempo", "How fast").usual("80").about ?? "-") · \(Words("Tempo", nil).usual("80").about ?? "-") · \(Words("Tempo", "How fast").usual(nil).about ?? "-")")
        try run.compare("plan rows of a page")
    }

    /// The order in which new things come: found by a name, put first and moved.
    @Test func theOrderOfWhatIsNew() throws {
        var run = WholeRun()
        for subject in [Subject.chords, .theory, .notes] {
            let course = Course(subject, Settings(), scratch.appending(path: UUID().uuidString))
            var order: [String] = []
            let list = OrderView(course: course, order: .init { order } set: { order = $0 })
            for search in ["Bb7", "c#m", "B♭ 7", "key", "maj", "zz", "D"] { run.say("\(subject.rawValue) “\(search)”: " + list.found(search).prefix(6).map(course.name).joined(separator: ", ")) }
            let last = course.path.last!
            list.put(last); run.say("put: \(order.firstIndex(of: last) ?? -1) of \(order.count)")
            list.move(IndexSet([5, 6]), to: 1); run.say("moved: " + order.prefix(8).joined(separator: " "))
            run.say("all of them \(list.found("").count)")
        }
        try run.compare("plan order of what is new")
    }

    // MARK: Files and settings with progress

    private struct Own: Codable { var name: String, count: Int? }

    /// What is written and read over some days, when a file is damaged, when that of the day before is, too, and when one entry of a list is.
    @Test func whatIsKept() throws {
        var run = WholeRun(), lost = Kept.lost.count
        Log.on = true
        let folder = scratch.appending(path: UUID().uuidString), file = folder.appending(path: "own.json"), old = file.appendingPathExtension("before")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        func say(_ text: String) {
            Log.lines = Log.lines.map { $0.replacing(#/unread-\d+/#, with: "unread").replacing(folder.path, with: "the folder").replacing(#/(?s)Error Domain.*/#, with: "an error") }
            run.say(text + " · told: " + Kept.lost.dropFirst(lost).joined(separator: " | "))
            lost = Kept.lost.count
        }
        func there() throws -> String { try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted().map { try "\($0.replacing(#/unread-\d+/#, with: "unread")) “\(Self.sorted(Data(contentsOf: folder.appending(path: $0))))”" }.joined(separator: ", ") }
        func read(_ name: String) throws { Today.held! += 60; let own = Kept.read(Own.self, file, "my pieces"); try say("\(name): \(own.map { "\($0.name) \($0.count ?? -1)" } ?? "nothing"); there \(there())") }
        func write(_ name: String, day: Int, made: Double? = nil) throws {
            Today.held = Self.noon + Double(day) * 86400
            if let made { try FileManager.default.setAttributes([.modificationDate: Date.now + made], ofItemAtPath: old.path) }
            try Kept.write(JSONEncoder().encode(Own(name: name, count: day)), to: file)
            try say("day \(day) “\(name)” is written: there \(there())")
        }
        try read("nothing there")
        try write("first", day: 0); try write("second", day: 0, made: nil); try read("read")
        try write("third", day: 0, made: 60); try write("a day later", day: 1, made: -86400); try write("the same day", day: 1, made: 0); try write("another year", day: 365, made: -365 * 86400)
        for (name, text) in [("damaged", "{"), ("damaged again", #"{"count":3}"#), ("of another kind", "[1,2]"), ("with more in it", #"{"name":"x","more":[1],"count":null}"#)] { try Data(text.utf8).write(to: file); try read(name) }
        try Data("{".utf8).write(to: file); try Data("no".utf8).write(to: old); try read("both are damaged")
        try FileManager.default.removeItem(at: old); try Data("{".utf8).write(to: file); try read("nothing of the day before")

        func settings() -> String { (UserDefaults.standard.persistentDomain(forName: UserDefaults.name) ?? [:]).filter { $0.key.hasPrefix("own") }.sorted { $0.key < $1.key }.map { "\($0.key.replacing(#/unread-\d+/#, with: "unread")) \(Self.sorted($0.value as? Data))" }.joined(separator: ", ") }
        func set(_ key: String, _ text: String?) { if let text { UserDefaults.standard.set(Data(text.utf8), forKey: key) } else { UserDefaults.standard.removeObject(forKey: key) } }
        func clear() { for key in (UserDefaults.standard.persistentDomain(forName: UserDefaults.name) ?? [:]).keys where key.hasPrefix("own") { UserDefaults.standard.removeObject(forKey: key) } }
        for text in [nil, #"{"name":"a"}"#, "{", #"{"count":1}"#] {
            set("own", text)
            let value = Kept.defaults(Own.self, "own", "the choice")
            say("settings \(text ?? "none"): \(value?.name ?? "nothing"); there \(settings())"); clear()
        }
        for (now, aside) in [(nil, nil), (#"{"a":{"name":"A"},"b":{"name":"B","count":2}}"#, nil), (#"{"a":{"name":"A"},"b":{"count":2}}"#, nil), (#"{"a":{"name":3},"b":7,"old":"B 5"}"#, nil), ("{", nil), ("[1]", nil), (#"{"a":{"name":"A"}}"#, #"{"b":{"name":"B"},"c":{"count":1}}"#), (#"{"a":{"name":"new"}}"#, #"{"a":{"name":"aside"}}"#),
                             (#"{"a":{"count":9}}"#, #"{"a":{"name":"aside"}}"#), (nil, #"{"b":{"name":"B"}}"#), (nil, #"{"b":{"count":1},"old":"C 6"}"#), (#"{"a":{"name":"A"}}"#, "x"), ("x", #"{"b":{"name":"B"}}"#), ("x", "x"), (#"{}"#, nil)] as [(String?, String?)] {
            set("own", now); set("own.unread", aside)
            var taken: [String] = []
            for turn in ["", " once more"] {
                let all: [String: Own] = Kept.list("own", "tempos", older: { id, data in if let text = try? JSONDecoder().decode(String.self, from: data) { taken.append("\(id) \(text)"); return true }; return false })
                say("a list\(turn): \(now ?? "none"), aside \(aside ?? "none"): " + all.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value.name) \($0.value.count ?? -1)" }.joined(separator: ", ") + "; taken \(taken); there \(settings())")
            }
            clear()
        }
        Kept.set(["a": Own(name: "A", count: 1)], "own"); say("set: \(settings())")
        Kept.set(["a": Double.nan], "own"); say("no number: \(settings())")
        try run.compare("plan what is kept")
    }
    private static func sorted(_ data: Data?) -> String {
        guard let data else { return "-" }
        return (try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)).flatMap { try? JSONSerialization.data(withJSONObject: $0, options: [.sortedKeys, .fragmentsAllowed]) }.map { String(decoding: $0, as: UTF8.self) } ?? String(decoding: data, as: UTF8.self)
    }

    // MARK: The work of a training

    enum Press: Sendable { case pedal, button, wait(Double), key(Int), covers(Bool), guides(Bool), keyboard(Bool), active(Bool), set(String), empty(Bool), act(Int), second, repeats, close, holds(Bool) }
    struct Work1: Sendable, CustomTestStringConvertible {
        let subject: Subject, saved: String, name: String
        var testDescription: String { name }
    }
    nonisolated static let works: [Work1] = [
        Work1(subject: .notes, saved: "{}", name: "notes by ear"), Work1(subject: .byEar, saved: #"{"byEar":{"isFree":true}}"#, name: "melodies by ear in free tempo"), Work1(subject: .theory, saved: #"{"waitForPedal":false}"#, name: "theory without the pedal"), Work1(subject: .chords, saved: "{}", name: "chords"),
        Work1(subject: .technique, saved: "{}", name: "technique"), Work1(subject: .harmony, saved: #"{"harmony":{"isFree":false}}"#, name: "progressions"), Work1(subject: .harmony, saved: #"{"harmony":{"isFree":true},"waitForPedal":false}"#, name: "progressions in free tempo"),
        Work1(subject: .passages, saved: #"{"verdictEverywhere":true}"#, name: "a passage with the player's verdict"), Work1(subject: .solo, saved: "{}", name: "improvisation")]
    nonisolated static let presses: [Press] = [
        .second, .pedal, .wait(3), .key(60), .second, .wait(4), .key(62), .pedal, .wait(2), .button, .wait(2), .covers(true), .wait(1), .button, .covers(false), .wait(1), .guides(true), .set(#"{"exact":true,"otherBreak":5}"#), .guides(false), .wait(2), .keyboard(false), .wait(2), .pedal, .keyboard(true), .wait(1), .pedal, .wait(2),
        .active(false), .wait(1), .active(true), .pedal, .wait(3), .key(64), .act(67), .act(64), .act(66), .empty(true), .wait(1), .empty(false), .pedal, .wait(2), .holds(true), .wait(2), .holds(false), .wait(1), .repeats, .button, .wait(5), .act(66), .wait(30), .close]

    @Test(arguments: works) func theWorkOfATraining(_ own: Work1) async throws {
        var run = WholeRun(), last = ""
        Log.on = true
        let desk = try Bench(own.subject, own.saved)
        func say(_ what: String) {
            let engine = desk.engine, now = desk.around, work = desk.run
            // How much music the app has is no work of the training.
            Log.lines.removeAll { $0.contains(" extracts of ") }
            let state = "\(work.button(now).rawValue), sign \(work.sign(now).map { "\($0)" } ?? "none")\(work.isOn ? ", on" : "")\(work.running ? ", runs" : "")\(work.isReady ? ", ready" : "")\(work.began ? ", began" : "")\(work.canStart(now) ? ", can start" : "")\(work.isOver(now) ? ", over" : "")\(work.isAway(now) ? ", away" : "")\(work.isAbove(now) ? ", above" : "")"
            let more = "turn \(engine.turn.map { "\($0)" } ?? "-")\(engine.asksDone ? ", asks done" : "")\(engine.awaitsKey ? ", awaits a key" : "")\(engine.asksAgain ? ", asks again" : "")\(engine.isAtEnd ? ", at its end" : "")\(engine.isBetween ? ", between" : "")\(engine.verdict.isOpen ? ", verdict" : ""), sounds \(desk.sounds), \(Int(desk.statistics.today(own.subject, now: Date(timeIntervalSince1970: Clock.now)))) s, notices \(Notices.shared.isAtWork) \(Notices.shared.breakAfter)"
            run.say("\(what): " + (state + "; " + more == last ? "the same" : state + "; " + more))
            last = state + "; " + more
        }
        say("at first")
        for press in Self.presses {
            switch press {
            case .pedal: desk.pedal()
            case .button: desk.button()
            case .wait(let seconds): await desk.go(seconds)
            case .key(let key): desk.press(key)
            case .covers(let isCovered): desk.around.isCovered = isCovered
            case .guides(let isGuided): desk.run.isGuided = isGuided
            case .keyboard(let isThere): desk.around.hasKeyboard = isThere
            case .active(let isActive): desk.around.isActive = isActive
            case .set(let saved): desk.around.settings = try Settings(saved: Data(saved.utf8))
            case .empty(let isEmpty): desk.around.isEmpty = isEmpty
            case .act(let pedal): run.say("  taken \(desk.run.act([Act].of(pedal), pressed: pedal, desk.around))")
            case .second: desk.run.second(desk.around)
            case .repeats: desk.around.repeats = true; desk.run.goOn(desk.around)
            case .close: desk.run.close(desk.around)
            case .holds(let isOn): if isOn { Notices.shared.settings.noticeHolds = true; Notices.shared.add(.init(id: "due", text: "Something is due")); Notices.shared.gap() } else { Notices.shared.dismiss() }
            }
            desk.look()
            say("\(press)".components(separatedBy: "(\"")[0])
        }
        for (buttons, hasKeyboard) in [([64], true), ([64, 21], true), ([], false), ([21], true)] { for (spares, again) in [(false, false), (true, false), (false, true)] { for button in [nil, "Begin"] { run.say("sign: " + Act.sign(buttons, button: button, hasKeyboard: hasKeyboard, sparesRight: spares, hearsAgain: again)) } } }
        try run.compare("plan work on " + own.name)
    }

    // MARK: What is chosen before a training

    @Test func whatIsChosen() throws {
        var run = WholeRun()
        for group in Progression.Group.allCases { for source in ChordSource.allCases {
            let row = ProgressionRow(group, source), none: Set<String> = ["other"], some = none.union(row.all.prefix(1).map(\.id)), all = row.turned(some)
            run.say("\(group) \(source): \(row.all.count), " + row.all.prefix(4).map { "\($0.id) “\($0.chip)”" }.joined(separator: ", ") + "; \(row.button(none)) \(row.button(some)) \(row.button(all)), \(all.count) then \(row.turned(all).sorted())")
        } }
        run.say("keys " + (-7...7).map(Leads.chip).joined(separator: " "))
        var rhythm = Rhythm()
        for pair in Rhythm.pairs { rhythm.take(pair); run.say("\(pair.right)/\(pair.left): beats \(rhythm.ratio.beats), on \(Rhythm.pairs.filter(rhythm.isOn).map { "\($0.right)/\($0.left)" })") }
        for (names, hand) in [([String](), nil), (["one"], nil), (["one", "two"], 0), (["one", "two", "three"], 1)] as [([String], Int?)] { run.say("lacking: \(Rhythm.lacking(names, hand: hand) ?? "nothing")") }
        for hands in Rhythm.Hands.allCases { rhythm.hands = hands; run.say("hands \(hands): in a piece \(rhythm.handsInPiece)") }
        for metre in Metre.common.prefix(2) { rhythm.add(metre); run.say("metres \(rhythm.allMetres.map(\.name)), chosen \(rhythm.metres.map(\.name).sorted()), own \(rhythm.own.count); \(metre.draft) \(metre.isFull)") }
        rhythm.removeOwn(); run.say("without \(rhythm.own.count) \(rhythm.metres.count)")
        for saved in ["{}", #"{"autoRhythm":false}"#, #"{"rhythm":{"chosen":true}}"#, #"{"autoRhythm":false,"rhythm":{"kind":"Polyrhythm"}}"#, #"{"autoRhythm":false,"rhythm":{"kind":"Echo"}}"#] { let own = try Settings(saved: Data(saved.utf8)); for isAll in [false, true] { run.say("lists \(saved) \(isAll): \(own.rhythmLists(isAll: isAll))") } }
        for materials in [["major"], ["M"], ["chromatic"], ["cadence"], []] as [Set<String>] { var own = Technique(); own.materials = materials; run.say("ways of \(materials.sorted()): \(own.possible.map(\.rawValue).sorted())") }
        var own = Technique()
        for note in [3, 9, 1, 0, 9, 5] { own.take(note: note); run.say("four notes \(own.drill.four)") }
        run.say("patterns \(own.allPatterns.prefix(12).map(\.id)) of \(own.allPatterns.count)")
        for text in ["1 3 2 4", "1,3,2,4", "1324", "", "abc", "9", "1-5"] { run.say("typed “\(text)”: \(Pattern.typed(text).map(\.id) ?? "none")") }
        try run.compare("plan what is chosen")
    }
}
