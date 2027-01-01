// Runs automatic practice (Practice.swift) with made-up players over half a year and checks what it gives them.
//   tools/session/build.sh OUT tools/check-practice.swift -O
//   check-practice
// Each player runs in a process of their own, all at the same time. The app keeps the open session in one place, which they share: it is not read here. Nothing is saved: a file for each answer would take minutes.
import Foundation

// Without check-ups (tools/check-skills.swift has them), unless one is asked for: `CHECKUPS=1`, and `FROM=folder` begins with the progress saved there (Application Support/course).
// `check-practice 4 56` runs one player for so many days; `MINUTES=60 SPEED=80` give the player so much time on every day and such fingers, `ENDS=hand` ends each day in the middle of what comes; `SHARES=1` prints each area's minutes, longest wait and strength; `BACK=15` sets how much of a day goes to what was learned.
let environment = ProcessInfo.processInfo.environment
UserDefaults.standard.register(defaults: ["checkUp": environment["CHECKUPS"] != nil])
UserDefaults.standard.setVolatileDomain(["openBlock": Data(), "notToday": [String: Any]()], forName: UserDefaults.argumentDomain)
/// How much of what one key gains goes to the others: none, unless it is said.
let transfer = environment["TRANSFER"].flatMap(Double.init) ?? 0
var bad = 0
func expect(_ name: String, _ ok: Bool) { print(ok ? "ok  " : "BAD ", name); if !ok { bad += 1 } }
func expectQuietly(_ ok: Bool, _ name: String) { if !ok { expect(name, false) } }

/// Learns an item with every time it is asked, and forgets a part of it from day to day, less of it with each day on which it was asked:
/// what is met again at growing distances stays (the spacing effect, on which the app's own distances rest).
struct Learner {
    let name: String
    /// Right answers to something new, how fast that rises, and how much a day takes away.
    let first: [Subject: Double], gain: [Subject: Double], loss: Double
    /// The level of the extracts that are read cleanly at the beginning, and how much every exercise adds.
    let reads: Double, rises: Double
    /// The notes a minute of a scale that are clean at the beginning; a day of work on an exercise adds two per cent in each key played.
    var speed: Double
    /// Minutes a day; 0 for a day left out.
    var minutes: (Int) -> Int
    /// What goes worse than all else, and by how much: an area, or a training.
    var worse: [String: Double] = [:]
    /// So many of the leaps are clean at the tempo of the check-up.
    var leaps = 1000
}

/// A field comes again although another one has something that had no turn in the two sessions before.
@MainActor func isClose(_ field: Field, after fields: [Field], _ rota: Rota) -> Bool {
    func waits(_ near: [Field]) -> Bool { near.contains(field) && Field.allCases.contains { !near.contains($0) && rota.settings.plan[$0] > 0 && rota.start($0, strict: 0) != nil } }
    return waits(fields.suffix(2)) || waits(fields.suffix(1))
}

/// Some minutes in one field, as the player has them: what came in it, and for how long.
struct Session { let field: Field; var things: [String] = [], seconds = 0.0, isCheckUp = false }

struct Report {
    /// Of each day: seconds that went to what was learned and came back, and all; at the end how many days each of those has waited that did not fit.
    var back: [(own: Double, all: Double)] = [], waiting: [Int] = []
    /// What was right, and of how many: while something new waited, and always.
    var clean: [Subject: (Double, Int)] = [:], right: [Subject: (Double, Int)] = [:], time: [Subject: Double] = [:], free = 0.0, checked = 0.0
    /// Days on which something was wrong: an area twice, an exercise more often than it should.
    var twice: [String] = [], often: [String] = []
    /// A field that came too soon after its last turn, something of yesterday before what waited in its field, something new after the time of the session.
    var close: [String] = [], daily: [String] = [], late: [String] = []
    /// Areas that began on each day.
    var news: [Int] = []
    /// What was begun in each training by the end of each day, single things, and progressions whatever their key and voicing; and whether more of it waits.
    var begun: [Subject: [(count: Int, isMore: Bool)]] = [:]
    /// The sessions of each day.
    var sessions: [[Session]] = []
    /// Areas trained and waiting on each day.
    var days: [(trained: Int, open: Int, free: Double)] = []
    /// The strength of each training at some days.
    var stages: [(day: Int, strengths: [Subject: Double])] = []
    /// Seconds that went to areas by where they stood that day among all at work: the weakest quarter first.
    var quarters = [0.0, 0, 0, 0]
    /// The seconds of each block of Technique and Pieces.
    var climbs: [Double] = []
    var firsts: [String] = [], blocks = 0
    /// The days on which each area had its turn, and its seconds on each of them.
    var areas: [String: [Int]] = [:], seconds: [String: [Double]] = [:]
    /// How firm each area was at the beginning and at the end.
    var firm: [(begin: [String: Double], end: [String: Double])] = []
    /// Of each area that is begun, not a quarter learned and has something to do: the days since its last turn, on each morning.
    var waits: [Int] = []
    /// Each exercise of Technique in each key: how fast it was clean after its first turn and after its last one, of what is wanted, and in how many turns it came. `reached`: how
    /// near to what the player can do each climb came.
    var keys: [String: (area: String, first: Double, last: Double, turns: Int)] = [:], reached: [Double] = [], finished = 0
    /// By the notes to a beat each exercise of Technique that came in them, with its first day.
    var values: [Int: [String: Int]] = [:]
    /// Each climb of Technique: what came, a new exercise, a new key of it or one that was met before, how many keys, tempos in all of them, times played there and by one key alone, seconds, and those of the count-offs.
    var turns: [(day: Int, group: String, kind: String, keys: Int, steps: Int, together: Int, alone: Int, seconds: Double, waits: Double)] = []
    /// Each exercise of Technique: the day on which it began, its first tempo, the day on which each key was clean there or faster, and those on which a further key came before the first
    /// one was clean there.
    struct Way { let begun: Int, tempo: Int, keys: Int; var went: [Int: Int] = [:], early = 0, turns: [Int: [Int]] = [:] }
    var ways: [String: Way] = [:]
    /// Seconds of the climbs of Technique, and those of keys that went without a mistake at tempos that they had already on days before.
    var spent = (all: 0.0, known: 0.0)
    /// Each step of a whole piece, in the order in which they came: its day, the piece and its cycle, and what of it.
    var pieces: [(day: Int, id: String, cycle: Int, step: String)] = []
    /// What the check-ups found: how strong each area is, and whether it was at work already.
    var found: [String: (strength: Double, isAtWork: Bool)] = [:]
}

/// 32 bars with a C in each: without a note there is nothing to train.
let notes = { var own = Sheet(), bar = Sheet.Bar(); bar.voices[0].events[0].pitches = [Sheet.Pitch(step: 35, alter: 0)]; own.bars = Array(repeating: bar, count: 32); return own }()
/// The date of a made-up day: what is added on it waits from then on.
func date(_ day: Int) -> Date { Calendar.current.date(byAdding: .day, value: day, to: Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: 12))!)! }

/// What a round of the ladder comes to: in free tempo it was played to its end.
func round(of climb: Climb, _ isClean: Bool) -> Climb.Turn { if case .free = climb.round { .free } else { isClean ? .clean : .mistake } }

@MainActor func run(_ player: Learner, _ days: Int) -> Report {
    var report = Report()
    var root = URL(fileURLWithPath: "/dev/null/none")
    if let from = environment["FROM"] {
        // A copy that cannot be written to.
        root = FileManager.default.temporaryDirectory.appending(path: "check-practice-\(ProcessInfo.processInfo.processIdentifier)")
        try! FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try! FileManager.default.copyItem(at: URL(fileURLWithPath: from), to: root.appending(path: "course"))
        try! FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: root.appending(path: "course").path)
    }
    let statistics = Statistics(root.appending(path: "statistics")); statistics.idle = 300
    var settings = Settings()
    if let own = environment["BACK"].flatMap(Int.init) { settings.practiceBack = own }
    var day = environment["FROM"] == nil ? Date.days(since: 2026) : 360, clock = Calendar.current.date(from: DateComponents(year: 2027, month: 1, day: 4, hour: 18))!
    anew()
    Speeds.shared.today = { day }; Shades.shared.today = { day }
    // Two passages of four bars in the middle of a piece.
    var piece = Work(id: "piece", sheet: notes, source: .hand, added: date(day))
    piece.excerpts = (0..<2).map { Excerpt(id: "piece/\($0 + 1)", bars: 8 * $0..<8 * $0 + 4) }
    // And one that the app made of bars that went wrong.
    let made = Work(id: "0a1b2c3d", sheet: notes, source: .own, added: date(day), excerpts: [Excerpt(id: "0a1b2c3d/1", bars: 20..<22)])
    Pieces.shared = Pieces(root.appending(path: "pieces")); if environment["FROM"] == nil { Pieces.shared.save(piece); Pieces.shared.save(made) }
    var plays: [String: Double] = [:], courses: [Subject: Course] = [:]
    for subject in Subject.allCases { courses[subject] = Course(subject, settings, root.appending(path: "course")); courses[subject]!.today = { day } }
    courses[.spare]!.reading = courses[.keys]
    // Whole pieces to choose from: of each half level some of 8 to 80 bars.
    var levels: [String: Double] = [:]
    let scores = stride(from: 1.0, through: 10, by: 0.5).flatMap { level in (0..<24).map { (id: "piece \(level) \($0)", level: level, bars: 8 + 24 * $0 % 73) } }
    for own in scores { levels[own.id] = own.level }
    func score(_ id: String, _ bars: Int) -> Work {
        var own = sheet([(0, Array(repeating: "C4:4 D4:4 E4:4", count: bars).joined(separator: " | ")), (1, Array(repeating: "C3:4 D3:4 E3:4", count: bars).joined(separator: " | "))], time: (3, 4), title: id)
        own.tempo = 100
        return Work(id: id, sheet: own, source: .hand)
    }
    PieceTurns.shared = PieceTurns(isKept: false)
    (PieceTurns.shared.today, PieceTurns.shared.rules) = ({ day }, { settings.pieces })
    PieceTurns.shared.offers = { scores.map { own in .init(id: own.id, isOwn: false, read: own.level, play: own.level, bars: own.bars, work: { Pieces.shared[own.id] ?? score(own.id, own.bars) }, open: { Pieces.shared.save(score(own.id, own.bars)) }) } }
    // The check-up of Technique has found the speed.
    if environment["CHECKUPS"] == nil { courses[.technique]!.reach("major:run", player.speed) }
    func worse(_ own: String) -> Double { player.worse[own] ?? player.worse[String(own.prefix { $0 != "." })] ?? 1 }
    let styles = ["Baroque", "Classical", "Romantic", "Early modern", "Ragtime", "Hymns", "Folk", "book"]
    var ability = player.reads, turn = 0, skill: [String: (level: Double, day: Int, hold: Double)] = [:]
    /// What is clean in each key, of what is wanted.
    var hands: [String: Double] = [:]
    /// So many notes long an exercise of Technique is, with the four beats before it.
    var known: [String: Double] = [:]
    func length(_ group: String, _ drill: Drill, _ key: Int) -> Double {
        let name = "\(group) \(drill.figure)"
        if let own = known[name] { return own }
        let ticks = drill.lengths(in: MusicKey(rawValue: key)).map { $0.reduce(0) { $0 + $1.ticks } }.max() ?? 0
        known[name] = (ticks / 480 + 4) * Double(drill.figure)
        return known[name]!
    }
    /// How firm each area is.
    func firm() -> [String: Double] { Dictionary(uniqueKeysWithValues: courses.flatMap { subject, course in course.parts.map { (Area(subject: subject, part: $0).id, course.strength($0)) } }) }
    /// Of all trainings in which there is something.
    func strengths() -> [Subject: Double] { courses.filter { !$0.value.parts.isEmpty }.mapValues(\.strength) }
    let begins = firm()
    /// A session has no length that is set: the player ends it when the time is over, in the middle of whatever comes.
    let isEnded = environment["ENDS"] == "hand"
    for number in 0..<days {
        if number % 28 == 0 { report.stages.append((number, strengths())) }
        let minutes = player.minutes(number)
        if minutes > 0 {
            let begin = clock
            settings.practiceLength = isEnded ? 0 : minutes
            // All these days are one for the app's own calendar: no block of yesterday goes on.
            UserDefaults.standard.removeObject(forKey: "openBlock")
            let practice = Practice(courses, statistics, settings)
            practice.now = { clock }; practice.start()
            let ahead = min(0, Returning.shared.left)
            var trained: Set<String> = [], played: Set<String> = [], tries: [String: Int] = [:], sessions: [Session] = [], free = 0.0
            func isLate() -> Bool { isEnded && clock.timeIntervalSince(begin) >= Double(minutes) * 60 }
            for (subject, course) in courses {
                for part in course.parts where course.trained[part] != nil && course.hasWork(part) && course.strength(part) < 0.25 { report.waits.append(day - (report.areas["\(subject.rawValue).\(part)"]?.last.map { $0 + day - number } ?? course.trained[part]!)) }
            }
            // Where each area stood in the morning.
            let ranks = Dictionary(Practice.needs(courses).filter { $0.kind == .area }.sorted { $0.strength < $1.strength }.enumerated().map { ("\($1.subject.rawValue).\($1.part!)", $0) }) { a, _ in a }
            while practice.stage != .done, clock.timeIntervalSince(begin) < Double(minutes) * 60 + 3600 {
                guard let block = practice.block, let course = courses[block.subject] else { break }
                let own = "\(block.subject.rawValue).\(block.part ?? "")"
                let area = Area(subject: block.subject, part: block.part ?? ""), choice = Rota(courses: courses, all: courses, turns: .shared, settings: practice.settings, without: practice.without)
                if !block.goesOn || sessions.last?.field != block.field {
                    if block.goesOn { report.close.append("day \(number) \(own) goes on after \(sessions.last?.field.name ?? "nothing")") }
                    if isClose(block.field, after: sessions.map(\.field), choice) { report.close.append("day \(number) \(block.field.name) after \(sessions.suffix(2).map(\.field.name))") }
                    sessions.append(Session(field: block.field, isCheckUp: block.kind == .checkUp))
                }
                sessions[sessions.count - 1].things.append(own)
                let isEndless = Rota.isEndless(block.subject, block.part ?? "")
                if let step = block.piece {
                    clock += 4; practice.begin(); statistics.begin(.passages, now: clock); practice.practise()
                    guard practice.stage == .training, let part = practice.part, let work = Pieces.shared[step.id] else { report.often.append("day \(number) \(step.name) does not open"); continue }
                    /// Somebody plays all the time.
                    func pass(_ seconds: Double) { for second in stride(from: 0, to: seconds, by: 20) { clock += min(20, seconds - second); practice.practise() } }
                    // What is harder than what is read has more mistakes, and each cycle has fewer. Free tempo is slower than the piece.
                    let over = max(0, (levels[step.id] ?? 0) - ability), known = Double(step.cycle), tempo = work.sheet.speed(at: 0), pace = min(0.95, 0.4 + 0.12 * known)
                    var right = min(1, 0.87 + 0.04 * known - 0.06 * over + .random(in: -0.02...0.02))
                    func beats(_ sheet: Sheet) -> Double { Double(sheet.bars.indices.reduce(0) { $0 + sheet.ticks(of: $1) }) / 480 }
                    if let most = part.most {
                        let able = Double(most) * (0.7 + 0.1 * known) * .random(in: 0.9...1.1), long = beats(work.sheet.excerpt(part.bars, from: part.from, to: part.to))
                        guard var climb = Speeds.shared.climb(part.speed, [0], start: part.tempo, most: most, limit: Climb.unlimited, least: min(settings.playing.slowest, part.tempo), settings.push) else { report.often.append("day \(number) \(step.name) again"); practice.finish(share: nil); continue }
                        while !climb.isOver, !isLate() {
                            let tempo = climb.tempo, turn = round(of: climb, Double(tempo) <= able && .random(in: 0..<1) >= 0.03)
                            pass(turn == .free ? long * 60 / (Double(most) * pace) : (long + 4) * 60 / Double(tempo))
                            _ = climb.count(turn, settings.push)
                            _ = Speeds.shared.keep(climb, of: part.speed, clean: turn == .clean ? tempo : nil)
                        }
                        right = 1
                    } else {
                        pass(part.isFree ? beats(work.sheet) * 60 / (tempo * pace) : (beats(work.sheet) + 4) * 60 / Double(part.tempo))
                        if part.isFree { Pieces.shared.freely = (step.id, 0, Array(repeating: tempo * pace, count: work.sheet.bars.count)) }
                        Pieces.shared.played(step.id, Dictionary(uniqueKeysWithValues: work.sheet.bars.indices.map { ($0, Work.Play(share: right, isWrong: .random(in: 0..<1) < 2 * (1 - right))) }))
                    }
                    let name = "\(step.id) \(step.kind.bars.map { "\($0)" } ?? "\(step.kind)")", last = report.pieces.last { $0.step == name }?.day ?? -9
                    if last == number || step.kind.bars != nil && last == number - 1 { report.twice.append("day \(number) \(name), last on day \(last)") }
                    if !PieceTurns.shared.turn(work).isBegun, report.pieces.last(where: { $0.id != step.id || $0.cycle != step.cycle })?.id == step.id { report.twice.append("day \(number) two cycles of \(step.id) in a row") }
                    report.pieces.append((number, step.id, step.cycle, name))
                    let seconds = practice.block!.seconds
                    sessions[sessions.count - 1].seconds += seconds
                    report.time[.passages, default: 0] += seconds
                    report.blocks += 1
                    if isLate() { practice.end() } else { practice.finish(share: right) }
                    continue
                }
                if block.kind == .area {
                    if !trained.insert(own).inserted, !isEndless { report.twice.append("day \(number) \(own)") }
                    let all = Practice.needs(courses)
                    // In its field something waited that had no turn yesterday.
                    if !isEndless, report.areas[own]?.last == number - 1, let other = all.first(where: { $0.kind == .area && Field($0.area) == block.field && !trained.contains("\($0.subject.rawValue).\($0.part!)") && report.areas["\($0.subject.rawValue).\($0.part!)"]?.last != number - 1 }) {
                        report.daily.append("day \(number) \(own) before \(other.id)")
                    }
                    report.areas[own, default: []].append(number)
                    if report.found.isEmpty, !all.contains(where: { $0.kind == .checkUp }) {
                        for (subject, course) in courses { for part in course.parts { report.found[Area(subject: subject, part: part).id] = (course.strength(part), course.isAtWork(part)) } }
                    }
                }
                if number < 3 { report.firsts.append("\(number + 1) \(block.goesOn ? "+ " : "")\(area.name)") }
                clock += 4; practice.begin(); statistics.begin(block.subject, now: clock); practice.practise(); course.begin()
                // Where nothing new is left, or all of it waits for another training (Together.swift), nearly all is right.
                func hasNew() -> Bool { course.path.contains { course[$0].stage == .waiting && !course.later.contains($0) } }
                var previous: [Int] = [], rounds = 0, goesOn: String?
                // Pages with sheet music bring the first one without asking whether the time is over.
                let asksFirst = [.notes, .chords, .theory, .solo].contains(block.subject)
                let inRow = Rota.isBrief(block.subject, settings) ? settings.plan.round : 1, before = sessions[sessions.count - 1].seconds
                func note(_ seconds: Double) {
                    sessions[sessions.count - 1].seconds += seconds
                    report.time[block.subject, default: 0] += seconds
                    if block.kind == .area { report.seconds[Area(subject: block.subject, part: block.part ?? "").id, default: Array(repeating: 0, count: days)][number] += seconds }
                }
                if block.subject == .performing {
                    // One take of two minutes; its end is asked for only when it was played.
                    let right = Double.random(in: 0..<1) < 0.85, old = report.clean[.performing] ?? (0, 0)
                    course.answer(step: course.next(), right: right); clock += 120; practice.practise()
                    report.clean[.performing] = (old.0 + (right ? 1 : 0), old.1 + 1)
                }
                while practice.stage == .training {
                    rounds += 1
                    if isLate() {
                        practice.practise()
                        note(practice.block!.seconds)
                        practice.end(); break
                    }
                    if rounds > 1 || asksFirst, practice.isOver() || rounds > 3000 {
                        if rounds > 3000 { report.often.append("day \(number) \(own) does not end") }
                        let seconds = practice.block!.seconds
                        note(seconds)
                        if block.kind == .free { free += seconds } else if let rank = ranks[own] { report.quarters[min(3, 4 * rank / max(1, ranks.count))] += seconds }
                        if course.climbs, block.part != Area.dynamics { report.climbs.append(seconds) }
                        report.blocks += 1
                        practice.finish(share: nil); break
                    }
                    if block.kind != .checkUp, (rounds - 1) % inRow == 0, rounds > 1 || block.goesOn, before + practice.block!.seconds >= Double(settings.practiceBlock) * 60 { report.late.append("day \(number) \(own) after \(Int(before + practice.block!.seconds)) s") }
                    /// The share of right answers to an item now, and it is learned a bit further.
                    func meet(_ item: String, _ subject: Subject, ease: Double = 1) -> Double {
                        let old = skill[item] ?? (0, day, 1), kept = old.level * pow(1 - player.loss, Double(day - old.day) / old.hold)
                        skill[item] = (kept + (1 - kept) * (player.gain[subject] ?? player.gain[subject == .theory ? .chords : .notes]!), day, old.hold * (day > old.day ? 1.7 : 1))
                        let first = ease * (player.first[subject] ?? player.first[subject == .theory ? .chords : .notes]!)
                        return first + (0.99 - first) * kept
                    }
                    /// An exercise at a tempo against what can be played: most mistakes come beyond that.
                    func attempt(_ tempo: Double, _ able: Double) -> Double { min(1, max(0.1, 1 - 0.5 * max(0, tempo / (able * .random(in: 0.92...1.08)) - 1) - (.random(in: 0..<1) < 0.06 ? 0.08 : 0))) }
                    func tried(_ item: String, _ share: Double) {
                        let item = "\(block.subject.rawValue) \(item)"
                        tries[item, default: 0] += 1
                        if tries[item]! > settings.tries { report.often.append("day \(number) \(item) \(tries[item]!) times") }
                    }
                    var result = 0.0, new = false
                    let asked = [.notes, .byEar, .shift, .theory, .mistakes, .rapid].contains(block.subject) ? course.next(not: previous.last.map { "\($0)" }) : ""
                    switch block.subject {
                    case .notes where Quiz.kind(asked) == nil:
                        let row = course.question(asked, after: previous), question = row.notes, isNew = row.isNew; previous = question; new = isNew
                        clock += 1.5 + 0.8 * Double(question.count)
                        if isNew { _ = meet("n\(question[0])", .notes); course.shown("\(question[0])") } else {
                            // A row is harder than its notes one by one, less so with every row of that length.
                            let hold = question.count > 1 ? 0.93 + 0.07 * meet(row.isLine ? "x\(question.count)" : row.item, .notes) : 1
                            let played = question.map { note in Double.random(in: 0..<1) < hold * meet("n\(note)", .notes) ? note : note + 1 }
                            course.answer(row, played, isRight: played == question, seconds: 1); result = played == question ? 1 : 0
                        }
                    case .notes, .byEar, .shift, .theory, .mistakes, .rapid:
                        // Two versions of a passage take longer than a chord.
                        let item = asked, subject = block.subject; clock += subject == .mistakes ? 30 : subject == .rapid ? 2 : 7
                        if let part = block.part, block.kind == .area, course.part(of: item) != part { report.often.append("day \(number) \(item) in \(part)") }
                        if course.isNew(item) { _ = meet("b" + item, subject); course.shown(item); new = true; break }
                        // The later in the path, the harder: from an octave to chords in every inversion and phrases over two octaves.
                        let right = Double.random(in: 0..<1) < meet("b" + item, subject, ease: 1 - 0.6 * Double(course.path.firstIndex(of: item)!) / Double(course.path.count))
                        if Quiz.isWhole(item) { course.answer(whole: item, right: right, isAlone: true) } else { course.answer(heard: item, right: right, seconds: right ? 1.5 : 4) }
                        result = right ? 1 : 0
                    case .chords:
                        let item = course.next(); clock += 4
                        // The longer the symbol, the harder: G, Am7, B♭7♯9, F♯m7♭5/E.
                        let signs = min(1, Double(course.name(item).count - 1) / 8), right = Double.random(in: 0..<1) < meet("c" + item, .chords, ease: 1 - 0.6 * signs)
                        course.answer(chord: item, right: right, seconds: right ? 1.5 : 4); result = right ? 1 : 0
                    case .keys:
                        // As SightReader chooses: each style in turn, the book among them where it is about as hard.
                        let item = course.next(), tempo = course.tempo(60), (grade, key) = Course.key(item)!; clock += 20
                        if let first = course.firstStep() { result = min(1, max(0.1, 1 - 0.2 * max(0, first - ability))); course.played(first: first, item, share: result); break }
                        ability = min(10, ability + player.rises)
                        func share(_ level: Double) -> Double { min(1, max(0.1, 1 - 0.2 * max(0, level - ability + .random(in: -0.7...0.7)))) }
                        let style = styles[turn % 8]; turn += 1
                        if style != "book" || !course.isNear(grade: grade) {
                            let own = style == "book" ? styles[turn % 8] : style, level = min(10, max(1, .random(in: course.range(own))))
                            result = share(level)
                            course.played(extract: "\(turn)", style: own, level: level, item, share: result, staves: [result, result], alone: false)
                            break
                        }
                        result = min(1, share(Course.bookLevels[grade]! + 0.15 * Double(abs(key.sharps))) + 0.007 * Double(60 - tempo))
                        course.played(item, "2-\(Int.random(in: 1...150))", share: result, staves: [result, result], alone: false, tempo: tempo, goal: 60, automatic: true)
                    case .technique, .passages:
                        if course.isPlacing {
                            let group = Drill.split(course.next())!.group, isLeap = Drill(group)!.form == .reach; clock += 25
                            let isClean = isLeap ? course.leaps.firstIndex(of: group)! < player.leaps : course.placingSpeed(group) <= player.speed * Course.ease(group) * worse("technique.\(Drill(group)!.family.rawValue)") * .random(in: 0.95...1.05)
                            course.placed(drill: group, isClean ? 0.98 : 0.8); result = isClean ? 1 : 0.8
                            break
                        }
                        guard let next = course.nextTurn(course.settings.push) else { report.often.append("day \(number) nothing in \(own), work \(course.hasWork(block.part ?? "")), \(Int(practice.block!.seconds)) s"); rounds = 3000; continue }
                        if case .piece(let group) = next { course.played(piece: group, share: .random(in: 0.7...0.98)); clock += 30; result = 0.85; break }
                        guard case .climb(let exercise, var climb) = next else {
                            // For the loudness: a chance that rises with each time.
                            let (group, key) = course.simple(), shade = Shades.shared.next { _ in true }!, right = Double.random(in: 0..<1) < 0.4 + 0.6 * meet("l" + shade.id, .notes)
                            Shades.shared.played(shade, right: right ? 8 : 6, of: 8); course.played(loudness: "\(group):\(key)", isRight: right, seconds: 14)
                            clock += 14; result = right ? 1 : 0.8
                            break
                        }
                        if !played.insert(exercise.id).inserted { report.often.append("day \(number) \(exercise.id) again") }
                        // Every pattern is somewhat harder than the scale, and one with many signs somewhat more; a passage begins at half its tempo.
                        // An exercise of Technique has another goal in other note values and on each level: there the hands are kept in notes a minute.
                        let goal = Double(exercise.goal), unit = block.subject == .technique ? 1 : goal
                        let most = exercise.drill == nil && block.subject == .technique ? Double(max(exercise.goal, course.peer(exercise.group)!.goal)) : goal
                        let drill = block.subject != .technique ? nil : exercise.drill ?? Drill(exercise.group, speed: 200, value: exercise.value, hand: nil, variation: exercise.variation)
                        func able(_ key: Int) -> Double {
                            let isWide = block.subject == .technique && Drill(exercise.group)?.form == .reach && course.leaps.firstIndex(of: exercise.group)! >= player.leaps
                            let ease = exercise.drill.map { player.speed * $0.pace * pow(0.97, $0.source.level - 1) / goal } ?? most / goal * (isWide ? 0.35 : block.subject == .passages ? 0.55 * (exercise.hand == nil ? 1 : 1.3) : player.speed / Double(settings.technique.most) * (exercise.variation == nil ? 1 : 1.05))
                            func begins(_ key: Int) -> Double { ease * (1 - 0.02 * Double(abs(MusicKey(rawValue: min(29, key)).sharps))) }
                            // What was gained in the key that went farthest helps the others: `TRANSFER=0.5`, half of it.
                            let gain = transfer == 0 ? 1 : exercise.keys.compactMap { other in hands["\(exercise.id):\(other)"].map { $0 * unit / goal / begins(other) } }.max() ?? 1
                            return goal * min(1.3 * most / goal, max((hands["\(exercise.id):\(key)"] ?? 0) * unit / goal, begins(key) * (1 + transfer * (gain - 1))))
                        }
                        let isKnown = Speeds.shared.knows(exercise.id), begins = climb.tempo
                        var plays: [(key: Int, tempo: Int, seconds: Double, isClean: Bool)] = []
                        var keys: Set<Int> = [], count = 0, steps: Set<Int> = [], alone = 0, waits = 0.0
                        let started = clock, isFirst = !isKnown, isNew = climb.isNew, beat = drill.map { Double($0.figure) } ?? 1
                        while !climb.isOver, !isLate() {
                            let key = climb.key, tempo = Double(climb.tempo)
                            if climb.left != nil { alone += 1 } else { steps.insert(climb.tempo) }
                            // Four beats before each time, and a moment.
                            waits += 60 * 4 * beat / tempo + 1
                            let off = tempo / (able(key) * .random(in: 0.98...1.02)), at = clock
                            // Its own length, or four bars, and the time to the next one: four beats and a moment.
                            let beats = drill.map { length(exercise.group, $0, key) } ?? 20, lasts = 60 * beats / tempo
                            clock += lasts + 1
                            practice.practise(); keys.insert(key); count += 1
                            let turn = round(of: climb, off <= 1 ? .random(in: 0..<1) >= 0.03 : off < 1.03 && Bool.random())
                            if turn != .free { plays.append((key, Int(tempo), clock.timeIntervalSince(at), turn == .clean)) }
                            climb.seconds += lasts
                            _ = climb.count(turn, settings.push)
                            _ = Speeds.shared.keep(climb, of: exercise.id, clean: turn == .clean ? Int(tempo) : nil)
                        }
                        if block.subject == .technique, exercise.variation == nil {
                            let isClean = plays.allSatisfy(\.isClean)
                            var way = report.ways[exercise.id] ?? Report.Way(begun: number, tempo: begins, keys: exercise.keys.count)
                            for key in Set(plays.map(\.key)) { way.turns[key, default: []].append(number) }
                            for play in plays {
                                report.spent.all += play.seconds
                                if isClean, play.tempo <= climb.before ?? 0 { report.spent.known += play.seconds }
                                if play.key != exercise.keys[0], way.went[exercise.keys[0]] == nil { way.early += 1 }
                                if play.isClean, play.tempo >= way.tempo, way.went[play.key] == nil { way.went[play.key] = number }
                            }
                            report.ways[exercise.id] = way
                        }
                        if ProcessInfo.processInfo.environment["CLIMBS"] != nil {
                            print("CLIMB \(number) \(exercise.id) keys \(1) \(climb.before == nil ? "first" : "later") s \(Int(clock.timeIntervalSince(started))) plays \(count) clean \(climb.fastest ?? 0) limit \(climb.missed ?? 0) alone \(climb.failures) goal \(exercise.goal) before \(climb.before ?? 0)")
                        }
                        if block.subject == .technique {
                            report.turns.append((number, own, isFirst ? "first" : isNew ? "new keys" : "all keys", 1, steps.count, count - alone, alone, clock.timeIntervalSince(started), waits))
                        }
                        if let drill, exercise.variation == nil, report.values[drill.figure]?[exercise.id] == nil { report.values[drill.figure, default: [:]][exercise.id] = number }
                        if block.subject == .technique, climb.isOver {
                            report.finished += 1
                            for key in [climb.key] {
                                guard let last = Speeds.shared.last["\(exercise.id):\(key)"] else { continue }
                                let share = min(1, Double(last.tempo) / most), id = "\(exercise.id):\(key)", old = report.keys[id]
                                report.keys[id] = (own, old?.first ?? share, share, (old?.turns ?? 0) + 1)
                            }
                            if let top = climb.fastest { report.reached.append(Double(top) / min(Double(exercise.goal), able(climb.key))) }
                        }
                        for key in keys { hands["\(exercise.id):\(key)"] = 1.02 * able(key) / unit }
                        new = true
                        if climb.isOver { course.climbed(exercise, climb) }
                    case .rhythm:
                        // Pushed until its first mistake, as an exercise of Technique; each day of work adds three per cent.
                        let item = course.next(), id = Course.id(rhythm: item), begins = player.speed / 250 * 60 * Rhythm.pace(item) * worse(own.hasSuffix(".") ? "rhythm.\(course.part(of: item))" : own)
                        if course.isPlacing {
                            clock += 30; result = attempt(course.tempo(rhythm: item), begins)
                            course.played(rhythm: item, share: result, staves: [result, result], alone: false, climb: nil)
                            break
                        }
                        guard var climb = course.climb(rhythm: item) else { report.often.append("day \(number) \(item) again"); rounds = 3000; continue }
                        let able = min(1.3 * Double(course.goal(rhythm: item)), plays[item] ?? begins)
                        if !played.insert(id).inserted { report.often.append("day \(number) \(id) again") }
                        while !climb.isOver, !isLate() {
                            let tempo = Double(climb.tempo), off = tempo / (able * .random(in: 0.98...1.02))
                            clock += 16 * 60 / tempo + 3; practice.practise()
                            let turn = round(of: climb, off <= 1 && .random(in: 0..<1) >= 0.03)
                            climb.seconds += 16 * 60 / tempo
                            _ = climb.count(turn, settings.push)
                            _ = Speeds.shared.keep(climb, of: id, clean: turn == .clean ? Int(tempo) : nil)
                            course.played(rhythm: item, share: turn == .clean ? 1 : 0.9, staves: [1, 1], alone: false, climb: climb)
                        }
                        plays[item] = 1.03 * able; new = true
                    case .fingers:
                        // A new passage is found, told and compared, which takes two minutes; one that comes back is pushed until its first mistake, and each day of work adds three per cent.
                        let item = course.next(), id = Course.id(fingers: item), goal = 80, begins = 0.7 * Double(goal) * player.speed / 250 * worse("fingers.\(course.part(of: item))")
                        if course.isPlacing { clock += 45; result = attempt(60, begins); course.placed(item, result); break }
                        if !played.insert(id).inserted { report.often.append("day \(number) \(id) again") }
                        guard let able = plays[id].map({ min(1.3 * Double(goal), $0) }) else {
                            clock += 120; practice.practise(); plays[id] = begins; new = true
                            course.found(item, tempo: max(Climb.slowest, Int(min(begins, Double(goal)))), goal: goal)
                            break
                        }
                        guard var climb = course.climb(fingers: item, tempo: Int(able), goal: goal) else { report.often.append("day \(number) \(item) again"); rounds = 3000; continue }
                        while !climb.isOver {
                            let tempo = Double(climb.tempo), off = tempo / (able * .random(in: 0.98...1.02))
                            clock += 12 * 60 / tempo + 3; practice.practise()
                            let turn: Climb.Turn = off <= 1 ? .random(in: 0..<1) < 0.03 ? .mistake : .clean : .mistake
                            _ = climb.count(turn, settings.push)
                            _ = Speeds.shared.keep(climb, of: id, clean: turn == .clean ? Int(tempo) : nil)
                            course.played(fingers: item, climb: climb, goal: goal)
                        }
                        plays[id] = 1.03 * able; new = true
                    case .harmony:
                        // Each progression gets easier with every time and in every key, up to somewhat more than what is wanted.
                        // The next key of the same one, as long as it has its turn (SightReader.chooseProgression).
                        let item = course.begun ?? (course.isPlacing || settings.harmony.isFree ? nil : goesOn.flatMap { course.climb(harmony: $0) == nil ? nil : $0 }) ?? course.next(), group = Harmony.group(item)
                        if settings.harmony.isFree(item) {
                            // In free tempo there is no tempo to reach: the chords are found the better, the more often the progression came, in whatever key.
                            let skill = min(1.3, (plays[group] ?? player.speed / 250 * worse("\(block.subject.rawValue).\(course.part(of: item))")) * 1.02); plays[group] = skill; clock += 25
                            result = attempt(60, 60 * skill * (course[item].shown ? 1 : 0.9))
                            course.played(harmony: item, share: result); tried(item, result)
                            break
                        }
                        goesOn = group
                        let most = 1.3 * Double(course.goal(harmony: group)) / 60 / Harmony.pace(group)
                        var skill = plays[group] ?? player.speed / 250 * worse("\(block.subject.rawValue).\(course.part(of: item))")
                        defer { plays[group] = skill }
                        if course.isPlacing {
                            skill = min(most, skill * 1.02); clock += 40; result = attempt(course.tempo(harmony: group), 54 * Harmony.pace(group) * skill)
                            course.played(harmony: item, share: result)
                            break
                        }
                        guard var climb = course.climb(harmony: group) else { report.often.append("day \(number) \(item) again"); rounds = 3000; continue }
                        let id = Course.id(harmony: group)
                        if !played.insert(id).inserted { report.often.append("day \(number) \(id) again") }
                        // Its bars once, and the chord on which it ends.
                        let beats = Double(4 * (Harmony.split(group)!.progression.bars + 1)), started = clock, isFirst = climb.isNew
                        var count = 0
                        while !climb.isOver, !isLate() {
                            skill = min(most, skill * 1.02); count += 1
                            let tempo = Double(climb.tempo), turn = round(of: climb, tempo <= 60 * Harmony.pace(group) * skill * .random(in: 0.95...1.05))
                            clock += beats * 60 / tempo + 3; practice.practise(); climb.seconds += beats * 60 / tempo
                            _ = climb.count(turn, settings.push)
                            _ = Speeds.shared.keep(climb, of: id, clean: turn == .clean ? Int(tempo) : nil)
                            course.played(harmony: "\(group):\(climb.key)", share: 1, climb: climb)
                        }
                        if environment["CLIMBS"] != nil { print("CLIMB \(number) \(group):\(climb.key) \(isFirst ? "first" : "later") s \(Int(clock.timeIntervalSince(started))) plays \(count) beats \(Int(beats)) clean \(climb.clean) missed \(climb.missed ?? 0) goal \(course.goal(harmony: group))") }
                        new = true
                    case .solo:
                        // As the progressions: each way over each progression gets easier with every time and in every key.
                        let item = course.next(), group = Harmony.group(item), tempo = course.tempo(harmony: group); clock += 40
                        if let part = block.part, course.part(of: item) != part { report.often.append("day \(number) \(item) in \(part)") }
                        let skill = min(2, (plays[group] ?? player.speed / 250 * worse("\(block.subject.rawValue).\(course.part(of: item))")) * 1.02); plays[group] = skill
                        result = attempt(tempo, 60 * Solo.pace(group) * skill * (course[item].shown ? 1 : 0.9))
                        course.played(harmony: item, share: result); tried(item, result)
                    case .leads:
                        // Each way of playing gets easier with every time, in all keys and with harder tunes; a key not met yet takes a tenth, a level of the tune a twentieth.
                        let item = course.next(), group = Leads.group(item), tempo = course.tempo(harmony: group); clock += 34
                        let skill = min(2.5, (plays[group] ?? player.speed / 250 * worse("\(block.subject.rawValue).\(course.part(of: item))")) * 1.02); plays[group] = skill
                        result = attempt(tempo, 60 * Leads.pace(group) * skill * (course[item].shown ? 1 : 0.9) * pow(0.95, course.tuneLevel(for: item) - 1))
                        course.played(harmony: item, share: result)
                    case .spare:
                        // Half of the notes of a page make it about two levels easier; each step gets easier with every page.
                        let item = course.next(), step = SpareStep(rawValue: item)!, isLow = step.hasTune && course.takeStop(), beats = 8; clock += 26
                        let skill = min(1.5, (plays["spare " + item] ?? 0) + 0.1); plays["spare " + item] = skill
                        result = min(1, max(0.1, 1 - 0.1 * max(0, course.pageLevel(step) - (isLow ? 4 : 1) - ability - skill + .random(in: -0.7...0.7))))
                        let held = (0..<beats).map { _ in Double.random(in: 0..<1) < result }
                        course.played(spare: item, ids: ["page \(turn)"], .init(beats: held, points: 16 * result, count: 16, keys: 20, wrong: result < 0.8 ? 2 : 0, more: 0), isLow: isLow); turn += 1
                    case .transposing:
                        // Each step gets easier with every time and with those before it, harder music goes a tenth slower a level.
                        let item = course.next(), place = course.path.firstIndex(of: item) ?? 0, tempo = course.tempo(harmony: item); clock += 34
                        let skill = min(2.5, (plays[item] ?? player.speed / 250 * worse(own) * pow(0.95, Double(place))) * 1.03); plays[item] = skill
                        result = attempt(tempo, 60 * skill * pow(0.9, max(0, course.tuneLevel - 1 - Double(place) / 4)))
                        course.played(harmony: item, share: result)
                    case .others:
                        // Each step gets easier with every time and with those before it; music that is harder than one can play is a mistake more often.
                        let item = course.next(), step = OthersStep.split(item)!.step, place = course.path.firstIndex(of: item) ?? 0, level = course.duetLevel(step); clock += 40
                        let skill = min(2.5, (plays[item] ?? worse(own) * pow(0.95, Double(place))) * 1.03); plays[item] = skill
                        result = min(1, max(0.1, 1 - 0.1 * max(0, level - ability - skill + .random(in: -0.7...0.7))))
                        course.played(others: item, mark: "duet \(turn)", level: level, isGood: result > 0.9, notes: result, together: result); turn += 1
                    case .performing: break
                    }
                    practice.practise()
                    if new { continue }
                    report.right[block.subject] = ((report.right[block.subject]?.0 ?? 0) + result, (report.right[block.subject]?.1 ?? 0) + 1)
                    if !hasNew() { continue }
                    // The notes that are right, in what is played; the right answers in what is asked.
                    report.clean[block.subject] = ((report.clean[block.subject]?.0 ?? 0) + result, (report.clean[block.subject]?.1 ?? 0) + 1)
                }
            }
            report.free += free
            report.sessions.append(sessions)
            report.news.append(courses.values.reduce(0) { $0 + $1.begunToday })
            for (subject, course) in courses where !course.climbs {
                let had = Set(course.path.filter { course[$0].stage != .waiting }), open = had.count < course.path.count
                report.begun[subject, default: []].append((subject == .harmony ? Set(had.compactMap { Harmony.split($0)?.progression.id }).count : had.count, open))
            }
            // The rest of the count of the day (Returning.swift): what it got, less what is left of it.
            report.back.append((practice.total * Double(settings.practiceBack) / 100 - Returning.shared.left + ahead, practice.total))
            report.days.append((trained.count, Practice.needs(courses).count, free))
        }
        day += 1
        clock = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: clock))! + 18 * 3600
    }
    report.stages.append((days, strengths()))
    report.waiting = courses.values.filter { !$0.climbs }.flatMap { course in course.items(.known).map { day - course[$0].due }.filter { $0 > 0 } }.sorted()
    report.firm = [(begins, firm())]
    let watch = ContinuousClock().measure { for _ in 0..<10 { _ = Practice.needs(courses) } }
    let whole = ContinuousClock().measure { for _ in 0..<10 { _ = Practice.needed(courses) } }
    print("   to find what is weakest: \((watch / 10).formatted(.units(allowed: [.milliseconds], fractionalPart: .show(length: 1)))), what comes next: \((whole / 10).formatted(.units(allowed: [.milliseconds], fractionalPart: .show(length: 1))))")
    return report
}

/// What comes on a day, with nobody at the piano: each block is ended after some minutes.
@MainActor func turns() {
    let settings = Settings(), root = URL(fileURLWithPath: "/dev/null/none"), statistics = Statistics(root)
    statistics.idle = 300
    var day = 200, clock = Calendar.current.date(from: DateComponents(year: 2027, month: 1, day: 4, hour: 18))!, courses: [Subject: Course] = [:]
    func begin(own count: Int = 3) {
        anew()
        day = Date.days(since: 2026)
        Speeds.shared.today = { day }; Shades.shared.today = { day }
        Pieces.shared = Pieces(root.appending(path: "pieces"))
        // One by hand, one of a photo, and a passage that was marked in a piece of the app's shelves; then one that the app made.
        let all = [Work(id: "11111111", sheet: notes, source: .hand, added: date(day), excerpts: [Excerpt(id: "11111111/1", bars: 0..<4)], isExercise: true), Work(id: "22222222", sheet: notes, source: .picture, added: date(day), excerpts: [Excerpt(id: "22222222/1", bars: 4..<8)], isExercise: true),
                   Work(id: "studies-x", sheet: notes, source: .own, added: date(day), excerpts: [Excerpt(id: "studies-x/1", bars: 8..<12)])]
        for own in all.prefix(count) + [Work(id: "0a1b2c3d", sheet: notes, source: .own, added: date(day), excerpts: [Excerpt(id: "0a1b2c3d/1", bars: 20..<22)])] { Pieces.shared.save(own) }
        for subject in Subject.allCases { courses[subject] = Course(subject, settings, root); courses[subject]!.today = { day } }
    }
    func isOwn(_ block: Practice.Block) -> Bool { Area(subject: block.subject, part: block.part ?? "").isOwn }
    func session(_ settings: Settings = settings) -> Practice { let own = Practice(courses, statistics, settings); own.now = { clock }; own.start(); return own }
    /// What is at work is worked to its end, a round of questions with all of them: only what was finished has had its turn.
    func close(_ practice: Practice) {
        for _ in 0..<20 { if practice.isOver() { break } }
        practice.finish(share: nil)
    }
    /// So long at the piano; `then` ends it.
    func work(_ practice: Practice, _ minutes: Double, then: (@MainActor (Practice) -> Void)? = nil) {
        practice.begin(started: true); statistics.begin(practice.blocks.last!.subject, now: clock); practice.practise()
        for _ in 0..<Int(minutes * 4) { clock += 15; practice.practise() }
        (then ?? close)(practice)
    }
    func name(_ block: Practice.Block) -> String { (block.kind == .free ? "free " : isOwn(block) ? "own " : "") + block.subject.rawValue + (block.part.map { "." + $0 } ?? "") }
    /// What came nearer than it had to.
    var near: [String] = []
    func tomorrow() { (day, clock) = (day + 1, clock + 86400) }
    /// A day of so many minutes, five for each session. `isBroken`: the app is closed after each of them.
    func spend(_ minutes: Int, _ settings: Settings = settings, isBroken: Bool = false) -> [Practice.Block] {
        var practice = session(settings), all: [Practice.Block] = [], fields: [Field] = []
        for _ in 0..<minutes / 5 where practice.stage != .done {
            if let own = practice.block?.field {
                if isClose(own, after: fields, Rota(courses: courses, all: courses, turns: .shared, settings: practice.settings, without: practice.without)) { near.append("\(own.name) after \(fields.suffix(2).map(\.name))") }
                fields.append(own)
            }
            work(practice, 5)
            guard isBroken else { continue }
            all.append(practice.blocks[0]); practice.end(); practice = session(settings)
        }
        if !isBroken { all = practice.stage == .done ? practice.blocks : Array(practice.blocks.dropLast()) }
        practice.end(); tomorrow()
        return all
    }
    /// The fewest other sessions between two of one field.
    func gap(_ blocks: [Practice.Block]) -> Int {
        let fields = blocks.map(\.field)
        return Field.allCases.flatMap { field in let at = fields.indices.filter { fields[$0] == field }; return zip(at, at.dropFirst()).map { $1 - $0 - 1 } }.min() ?? 99
    }
    /// Something that is not other music each time.
    func counts(_ block: Practice.Block) -> Bool { block.kind == .area && !Rota.isEndless(block.subject, block.part ?? "") }

    for isBroken in [false, true] {
        begin()
        let long = spend(240, isBroken: isBroken), next = spend(240, isBroken: isBroken), text = isBroken ? "four hours, the app closed after each session" : "four hours"
        print("-- \(text): \(long.map(name).joined(separator: ", "))")
        expect("\(text): technique begins, all seven fields before one comes again", long.first?.field == .technique && Set(long.prefix(7).map(\.field)).count == 7)
        // Rhythms and pieces come to an end; at the end of such a day three fields are left that do not.
        let ended = long.prefix { block in block.kind != .free || block.subject != .solo }
        expect("two others between two sessions of one field: \(gap(Array(ended))), in all of it \(gap(long)), the next day \(gap(next))", gap(Array(ended)) >= 2 && gap(long) >= 1)
        let had = long.filter(counts).map(name)
        expect("no area twice, \(had.count) of them", Set(had).count == had.count)
        expect("the bars that were added come, each once a day at most", long.filter(isOwn).count == 3 && Set(long.filter(isOwn).compactMap(\.part)).count == 3)
        expect("without chord symbols Improvisation has two notes", long.contains { $0.subject == .solo } && long.filter { $0.subject == .solo }.allSatisfy { $0.part == SoloWay.few.rawValue })
        if let last = long.last, let first = next.first { expect("the next day begins with technique, not with the exercise of yesterday where there is another: \(name(last)), then \(name(first))", first.field == .technique) }
    }

    begin()
    let short = (0..<21).map { _ in spend(15) }
    for (number, blocks) in short.prefix(7).enumerated() { print("-- 15 minutes, day \(number + 1): \(blocks.map(name).joined(separator: ", "))") }
    let gaps = Field.allCases.map { field -> (field: Field, gap: Int) in
        let days = short.indices.filter { short[$0].contains { $0.field == field } }
        return (field, zip([-1] + days, days + [short.count]).map { $1 - $0 }.max()!)
    }
    // Technique opens each day, two sessions are left for the six others.
    expect("on short days each field comes, the longest wait \(gaps.max { $0.gap < $1.gap }!)", gaps.allSatisfy { $0.gap <= 4 })
    expect("three fields on each of them", short.allSatisfy { Set($0.map(\.field)).count == 3 })
    let firsts = short.compactMap(\.first).map(name)
    expect("technique has other exercises on two days that follow each other: \(firsts.prefix(4))", zip(firsts, firsts.dropFirst()).allSatisfy { $0 != $1 })

    // One, two or three fields switched on, each choice of them.
    for count in 1...3 {
        var worst = 99, least = 99
        near = []
        for mask in 1..<(1 << 7) where mask.nonzeroBitCount == count {
            begin()
            var some = settings
            for (at, field) in Field.allCases.enumerated() where mask & 1 << at == 0 { some.plan[field] = 0 }
            let on = Field.allCases.enumerated().filter { mask & 1 << $0.offset != 0 }.map(\.element)
            for _ in 0..<3 {
                let all = spend(60, some), own = gap(all)
                least = min(least, all.count)
                expectQuietly(all.allSatisfy { on.contains($0.field) }, "\(on) only")
                worst = min(worst, own)
            }
        }
        print("   \(count) fields on: \(worst) between at least, \(least) sessions in an hour at least")
        expect("\(count) fields on: something comes each day, none nearer than it has to \(near.count) \(near.prefix(2))", least > 0 && near.isEmpty)
    }

    begin()
    let practice = session()
    while let block = practice.block, isOwn(block) || block.home != .technique { work(practice, 5) }
    practice.begin(started: true); practice.leaveOut(); practice.finish(share: nil)
    var others: [Practice.Block] = []
    while others.count < 40, let block = practice.block { others.append(block); work(practice, 5) }
    expect("Scales and exercises not today: the bars that were added come all the same", others.contains(where: isOwn) && !others.contains { $0.home == .technique && !isOwn($0) } && practice.without == [.technique])
    practice.end(); tomorrow()

    begin()
    let own = session()
    while let block = own.block, !isOwn(block) { work(own, 5) }
    let left = own.block?.part
    own.begin(started: true); own.leaveOut(); own.finish(share: nil)
    var rest: [String] = []
    for _ in 0..<40 { guard let block = own.block else { break }; if isOwn(block) { rest.append(block.part!) }; work(own, 5) }
    expect("one of them not today: the two others come, \(rest)", rest.count == 2 && !rest.contains(left ?? "") && own.without.isEmpty)
    own.end(); tomorrow()

    begin()
    let first = session(), begun = first.block!
    work(first, 4) { $0.end() }
    let second = session(), brief = second.block!
    expect("ended after four minutes, a new start: \(name(begun)), then another field, \(name(brief))", brief.field != begun.field)
    work(second, 1) { $0.end() }
    let third = session()
    expect("ended after one minute, a new start: neither of the two, \(third.block.map(name) ?? "-")", third.block.map { ![begun.field, brief.field].contains($0.field) } == true)
    // A rhythm that is not worked to its end.
    while let block = third.block, block.subject != .rhythm { work(third, 5) }
    let part = third.block?.part ?? "", rhythm = courses[.rhythm]!
    third.begin(started: true)
    let item = rhythm.next()
    if var climb = rhythm.climb(rhythm: item) {
        _ = climb.count(round(of: climb, true), settings.push)
        _ = Speeds.shared.keep(climb, of: Course.id(rhythm: item), clean: nil)
    }
    third.end()
    let fourth = session()
    expect("ended in the middle of a rhythm, a new start: it goes on in the same session, \(fourth.block.map(name) ?? "-")", fourth.block?.subject == .rhythm && fourth.block?.part == part && fourth.block?.goesOn == true)
    let count = Turns.shared.sessions(day).count
    work(fourth, 1) { $0.end() }
    expect("that is no further session", Turns.shared.sessions(day).count == count)
    tomorrow()

    // The check-ups come first, each in its field, with others between.
    UserDefaults.standard.register(defaults: ["checkUp": true])
    begin()
    let checks = Practice.needs(courses).filter { $0.kind == .checkUp }
    expect("a check-up waits in each training but Pieces, Improvisation and what needs chord symbols: \(checks.count)", checks.count == 8)
    let looked = session()
    var kinds: [Practice.Block] = []
    for _ in 0..<16 { guard let block = looked.block else { break }; kinds.append(block); looked.begin(started: true); if block.kind == .checkUp { courses[block.subject]!.leaveCheckUp() }; clock += 60; looked.practise(); looked.finish(share: nil) }
    print("-- the check-ups: \(kinds.map { ($0.kind == .checkUp ? "check-up " : "") + name($0) }.joined(separator: ", "))")
    expect("each comes, two other fields between two of one", kinds.filter { $0.kind == .checkUp }.count >= 8 && gap(kinds) >= 2)
    looked.end(); tomorrow()
    let after = spend(240), solo = courses[.solo]!
    expect("Improvisation on two notes begins without its check-up, which still waits", after.contains { $0.subject == .solo && $0.kind == .free } && solo.placement == nil && solo.awaitsPlacement)
    solo.focus(on: SoloWay.few.rawValue); solo.begin()
    let two = (0..<20).map { _ in solo.next() }
    expect("what comes in it has two notes: \(two.prefix(2))", solo.placement == nil && two.allSatisfy { solo.part(of: $0) == SoloWay.few.rawValue })
    solo.focus(on: nil)
    UserDefaults.standard.register(defaults: ["checkUp": environment["CHECKUPS"] != nil])
}

@MainActor func go() {
    if CommandLine.arguments.count < 2 || CommandLine.arguments[1] == "turns" { turns(); if CommandLine.arguments.count > 1 { return print(bad == 0 ? "all checks passed" : "\(bad) BAD") } }
    let ear: [Subject: Double] = [.notes: 0.5, .chords: 0.45], slow: [Subject: Double] = [.notes: 0.18, .chords: 0.18]
    let players = [
        Learner(name: "even, 30 minutes a day", first: ear, gain: slow, loss: 0.04, reads: 2, rises: 0.002, speed: 200, minutes: { _ in 30 }),
        Learner(name: "even, 60 minutes a day", first: ear, gain: slow, loss: 0.04, reads: 2, rises: 0.002, speed: 200, minutes: { _ in 60 }),
        Learner(name: "even, 120 minutes a day", first: ear, gain: slow, loss: 0.04, reads: 2, rises: 0.002, speed: 200, minutes: { _ in 120 }),
        Learner(name: "weak ear, 30 minutes a day", first: [.notes: 0.25, .chords: 0.7], gain: [.notes: 0.06, .chords: 0.35], loss: 0.05, reads: 3.5, rises: 0.002, speed: 320, minutes: { _ in 30 }),
        Learner(name: "strong in all, 45 minutes a day", first: [.notes: 0.93, .chords: 0.9], gain: [.notes: 0.5, .chords: 0.5], loss: 0.02, reads: 7, rises: 0.001, speed: 400, minutes: { _ in 45 }),
        Learner(name: "weak ear, theory and chords, plays well, 30 minutes", first: [.notes: 0.3, .chords: 0.35], gain: [.notes: 0.12, .chords: 0.15], loss: 0.04, reads: 5, rises: 0.001, speed: 450, minutes: { _ in 30 }),
        Learner(name: "the same, 120 minutes", first: [.notes: 0.3, .chords: 0.35], gain: [.notes: 0.12, .chords: 0.15], loss: 0.04, reads: 5, rises: 0.001, speed: 450, minutes: { _ in 120 }),
        // As the user's first two days: thirds and fifths by ear 45 % right, theory 60 %, chord symbols of three notes 85 %, progressions by symbols 5 to 20 %, 2 against 3 59 %.
        user(30), user(60), user(120),
        Learner(name: "every third day, 40 minutes", first: [.notes: 0.5, .chords: 0.4], gain: [.notes: 0.15, .chords: 0.15], loss: 0.08, reads: 1.5, rises: 0.002, speed: 90, minutes: { $0 % 3 == 0 ? 40 : 0 }),
    ]
    func user(_ minutes: Int) -> Learner {
        Learner(name: "as the user's first days, \(minutes) minutes", first: [.notes: 0.55, .chords: 0.7, .byEar: 0.45, .theory: 0.6], gain: [.notes: 0.15, .chords: 0.2], loss: 0.04, reads: 4, rises: 0.001, speed: 450, minutes: { _ in minutes },
               worse: ["harmony": 0.3, "rhythm.2v3": 0.4, "rhythm.3v2": 0.4, "rhythm.3v4": 0.3, "rhythm.4v3": 0.3], leaps: environment["LEAPS"].flatMap(Int.init) ?? 1000)
    }
    func per(_ value: Double) -> String { "\(Int((100 * value).rounded())) %" }
    guard CommandLine.arguments.count > 1 else {
        let runs = players.indices.map { index in
            let process = Process(), pipe = Pipe()
            process.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
            (process.arguments, process.standardOutput) = (["\(index)"], pipe)
            try! process.run()
            return (process, pipe)
        }
        for (process, pipe) in runs {
            print(String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self), terminator: "")
            process.waitUntilExit()
            bad += Int(process.terminationStatus)
        }
        return print(bad == 0 ? "all checks passed" : "\(bad) BAD")
    }
    for (index, own) in players.enumerated() where index == Int(CommandLine.arguments[1]) {
        var player = own
        if let minutes = environment["MINUTES"].flatMap(Int.init) { player.minutes = { _ in minutes } }
        if let speed = environment["SPEED"].flatMap(Double.init) { player.speed = speed }
        let days = CommandLine.arguments.count > 2 ? CommandLine.count(2) : 168, it = run(player, days), sum = it.time.values.reduce(0, +), last = it.days.suffix(28)
        func mean(_ values: some Collection<Double>) -> Double { values.reduce(0, +) / Double(max(1, values.count)) }
        print("--", player.name)
        for subject in Subject.allCases {
            print("   \(subject.title): \(per(it.time[subject, default: 0] / sum)) of the time, right \(it.clean[subject].map { per($0.0 / Double($0.1)) } ?? "-"), firm by four weeks each: \(it.stages.map { per($0.strengths[subject] ?? 0) }.joined(separator: " "))")
        }
        print("   areas trained a day \(mean(last.map { Double($0.trained) }).formatted(.number.precision(.fractionLength(1)))), left over \(mean(last.map { Double($0.open) }).formatted(.number.precision(.fractionLength(1)))); time without end \(per(it.free / sum)); by quarters of the areas, weakest first: \(it.quarters.map { per($0 / sum) }.joined(separator: " "))")
        func share(_ days: ArraySlice<(own: Double, all: Double)>) -> Double { days.reduce(0) { $0 + $1.own } / max(1, days.reduce(0) { $0 + $1.all }) }
        print("   what was learned and came back: \(per(share(it.back[...]))) of the time, \(per(share(it.back.suffix(28)))) in the last days, on one day at most \(per(it.back.map { $0.own / max(1, $0.all) }.max() ?? 0)); at the end \(it.waiting.count) wait, for \(it.waiting.isEmpty ? 0 : it.waiting[it.waiting.count / 2]) days in the middle, at most \(it.waiting.last ?? 0)")
        print("   a block of Technique or Pieces: \(Int(mean(it.climbs))) s, at most \(Int(it.climbs.max() ?? 0)); blocks \(it.blocks)")
        if environment["SHARES"] != nil {
            let weeks = Double(days) / 7
            func fixed(_ value: Double, _ digits: Int = 1) -> String { value.formatted(.number.precision(.fractionLength(digits)).grouping(.never)) }
            for (id, end) in it.firm[0].end.sorted(by: { $0.key < $1.key }) {
                let turns = it.areas[id] ?? it.areas[id + "."] ?? [], own = it.seconds[id] ?? []
                // The longest wait, also before the first turn and after the last one.
                let gap = zip([-1] + turns, turns + [days]).map { $1 - $0 }.max() ?? days
                print("SHARE \(id) | minutes a week \(fixed(own.reduce(0, +) / 60 / weeks)) | turns \(turns.count) | first \(turns.first.map { "\($0 + 1)" } ?? "-") | longest gap \(turns.isEmpty ? "-" : "\(gap)") | firm \(fixed(100 * (it.firm[0].begin[id] ?? 0))) to \(fixed(100 * end))")
            }
            let waits = it.waits.sorted(), ends = it.firm[0].end.filter { !$0.key.hasPrefix("passages") }.map(\.value)
            func at(_ share: Double) -> String { waits.isEmpty ? "-" : "\(waits[Int(share * Double(waits.count - 1))])" }
            print("WAITS weak areas at work, a day \(fixed(Double(waits.count) / Double(max(1, it.days.count)))) | days since the last turn: middle \(at(0.5)), nine of ten \(at(0.9)), most \(at(1)) | all areas: mean firmness \(fixed(100 * it.firm[0].begin.filter { !$0.key.hasPrefix("passages") }.map(\.value).reduce(0, +) / Double(ends.count))) to \(fixed(100 * ends.reduce(0, +) / Double(ends.count))), a quarter learned \(ends.filter { $0 >= 0.25 }.count) of \(ends.count)")
            let again = it.keys.values.filter { $0.turns > 1 }
            print("FINISHED \(it.finished) of \(it.turns.count) climbs of Technique; the others were broken off when the day ended")
            print("KEYS of Technique with a turn \(it.keys.count), with two and more \(again.count): clean at \(per(mean(again.map(\.first)))) of the goal after the first, \(per(mean(again.map(\.last)))) after the last | a climb comes up to \(per(mean(it.reached))) of what the player can do | \(Dictionary(grouping: it.keys.values, by: \.area).sorted { $0.key < $1.key }.map { "\($0.dropFirst(10)) \($1.count) keys \(per(mean($1.map(\.first)))) to \(per(mean($1.map(\.last))))" }.joined(separator: ", "))")
            let ways = it.ways.values, there = ways.filter { $0.went.count == $0.keys }.map { Double($0.went.values.max()! - $0.begun + 1) }.sorted()
            print("WAYS exercises begun \(ways.count), all keys go at the first tempo in \(there.count), after \(there.isEmpty ? "-" : "\(Int(there[there.count / 2])) days in the middle, \(Int(there.last!)) at most"); keys that go \(ways.map(\.went.count).reduce(0, +)) of \(ways.map(\.keys).reduce(0, +)); a further key came before the first one went in \(ways.filter { $0.early > 0 }.count) of them | time on keys that went without a mistake where they had been before: \(per(it.spent.known / max(1, it.spent.all)))")
            // Of the exercises whose keys all go: how long each key waited for its next turn.
            let next = ways.filter { $0.went.count == $0.keys }.flatMap { way in way.turns.values.flatMap { turns in zip(turns.filter { $0 >= way.went.values.max()! }, turns.filter { $0 >= way.went.values.max()! }.dropFirst()).map { $1 - $0 } } }.sorted()
            print("AGAIN once all keys go, each has its next turn after \(next.isEmpty ? "-" : "\(next[next.count / 2])") days in the middle, \(next.isEmpty ? "-" : "\(next[Int(0.9 * Double(next.count - 1))])") in nine of ten, \(next.last ?? 0) at most")
            for kind in ["first", "new keys", "all keys"] {
                let own = it.turns.filter { $0.kind == kind }
                func middle(_ value: (Int) -> Double) -> String { own.isEmpty ? "-" : fixed(own.indices.map(value).reduce(0, +) / Double(own.count)) }
                let long = own.map { $0.seconds / 60 }.sorted()
                print("LONG \(kind) | \(long.count) turns | middle \(long.isEmpty ? "-" : fixed(long[long.count / 2])) min, nine of ten \(long.isEmpty ? "-" : fixed(long[Int(0.9 * Double(long.count - 1))])), longest \(fixed(long.last ?? 0))")
                print("TURN \(kind) | \(own.count) climbs | minutes \(middle { own[$0].seconds / 60 }), at most \(fixed((own.map(\.seconds).max() ?? 0) / 60)) | keys \(middle { Double(own[$0].keys) }) | tempos \(middle { Double(own[$0].steps) }) | times in all keys \(middle { Double(own[$0].together) }), one key alone \(middle { Double(own[$0].alone) }) | count-offs \(per(own.map(\.waits).reduce(0, +) / max(1, own.map(\.seconds).reduce(0, +)))) of the time")
            }
        }
        print("   notes to a beat: \(it.values.sorted { $0.key < $1.key }.map { "\($0.key) in \($0.value.count) exercises, the first on day \($0.value.values.min()! + 1)" }.joined(separator: "; "))")
        let begun = Dictionary(grouping: it.pieces, by: \.id), first = begun.values.map { $0[0].day }.sorted(), away = begun.keys.filter { PieceTurns.shared.turns[$0]?.returns ?? 0 > 0 }.count, back = begun.keys.filter { PieceTurns.shared.turns[$0]?.isBack == true }.count
        print("   whole pieces: \(begun.count) begun, \(away) put away for the time being, \(back) put back as too hard; \(Set(it.pieces.map { "\($0.id) \($0.cycle)" }).count) cycles in \(it.pieces.count) steps; the longest time without a new one \(zip([0] + first, first + [days]).map { $1 - $0 }.max() ?? days) days; bars \(begun.keys.compactMap { Pieces.shared[$0]?.sheet.bars.count }.sorted().map(String.init).joined(separator: " "))")
        let leaps = it.areas["technique.Leaps"] ?? []
        print("   leaps had a turn on \(leaps.count) of \(days) days, the first on day \(leaps.first.map { "\($0 + 1)" } ?? "-"); each group of Technique: \(([Area.keys] + Drill.Family.allCases.map(\.rawValue)).map { "\($0) \(it.areas["technique.\($0)"]?.count ?? 0)" }.joined(separator: ", "))")
        if environment["CHECKUPS"] != nil {
            // The first day of each area that was not at work after the check-ups, by how weak they found it.
            let open = it.found.filter { !$0.value.isAtWork }.sorted { ($0.value.strength, $0.key) < ($1.value.strength, $1.key) }
            for group in ([Area.keys] + Drill.Family.allCases.map(\.rawValue)).map({ "technique.\($0)" }) { print("   \(group): found \(per(it.found[group]?.strength ?? -1)), first on day \(it.areas[group]?.first.map { "\($0 + 1)" } ?? "-"), \(it.areas[group]?.count ?? 0) turns") }
            print("   not at work after the check-ups \(open.count), with a turn since \(open.filter { it.areas[$0.key] != nil }.count): \(open.map { "\($0.key) \(per($0.value.strength)) day \(it.areas[$0.key]?.first.map { "\($0 + 1)" } ?? "-")" }.joined(separator: ", "))")
        }
        print("   the first days: \(it.firsts.joined(separator: ", "))")
        let all = it.sessions.joined().filter { !$0.isCheckUp }, whole = it.sessions.flatMap { $0.dropLast() }.filter { !$0.isCheckUp }, lengths = whole.map { $0.seconds / 60 }.sorted()
        func fixed(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(1)).grouping(.never)) }
        func at(_ share: Double) -> Double { lengths.isEmpty ? 0 : lengths[Int(share * Double(lengths.count - 1))] }
        let time = all.reduce(0) { $0 + $1.seconds }, there = Set(all.map(\.field))
        /// The most days on which there was practice, but none of the field.
        func wait(_ field: Field) -> Int {
            let had = it.sessions.indices.filter { day in it.sessions[day].contains { $0.field == field } }
            return zip([-1] + had, had + [it.sessions.count]).map { $1 - $0 - 1 }.max()!
        }
        print("   sessions a day \(fixed(Double(all.count) / Double(max(1, it.sessions.count)))), minutes in each: one in ten under \(fixed(at(0.1))), middle \(fixed(at(0.5))), one in ten over \(fixed(at(0.9))), longest \(fixed(at(1))); things in each \(fixed(Double(all.reduce(0) { $0 + $1.things.count }) / Double(max(1, all.count))))")
        print("   of the time: \(Field.allCases.map { field in "\(field.name) \(per(all.filter { $0.field == field }.reduce(0) { $0 + $1.seconds } / max(1, time)))" }.joined(separator: ", ")); longest wait in days of practice: \(Field.allCases.map { "\($0.name) \(wait($0))" }.joined(separator: ", "))")
        print("   the longest: \(it.sessions.enumerated().flatMap { day, own in own.map { (day, $0) } }.filter { !$0.1.isCheckUp }.sorted { $0.1.seconds > $1.1.seconds }.prefix(5).map { "\(fixed($1.seconds / 60)) on day \($0) \($1.things.joined(separator: " + "))" }.joined(separator: ", "))")
        let without = zip([-1] + it.news.indices.filter { it.news[$0] > 0 }, it.news.indices.filter { it.news[$0] > 0 } + [it.news.count]).map { $1 - $0 - 1 }.max()!
        print("   areas that began: \(it.news.reduce(0, +)), on \(it.news.count { $0 > 0 }) of \(it.news.count) days, the longest time without a new one \(without) days")
        for subject in Subject.allCases {
            guard let own = it.begun[subject] else { continue }
            let first = own.indices.filter { $0 == 0 || own[$0].count > own[$0 - 1].count }, still = zip(first, first.dropFirst() + [own.count]).map { (from: $0, days: $1 - $0 - 1) }.filter { own[$0.from].isMore }.max { $0.days < $1.days }
            print("   \(subject.title), begun by two weeks each: \(stride(from: 13, to: own.count, by: 14).map { "\(own[$0].count)" }.joined(separator: " ")); the longest time without a new one \(still.map { "\($0.days) days, from day \($0.from)" } ?? "-")")
        }
        for field in Field.allCases { print("   \(field.name), minutes in each: \(fixed(mean(whole.filter { $0.field == field }.map { $0.seconds / 60 }))), \(whole.count { $0.field == field && $0.seconds < 150 }) of \(whole.count { $0.field == field }) under two and a half") }
        expect("no area has two turns on a day \(it.twice.count) \(it.twice.prefix(3))", it.twice.isEmpty)
        expect("whole pieces come, some are put away, and new ones go on coming: the last one begun on day \(first.last ?? -1) of \(days)", away > 0 && first.last ?? 0 > days * 3 / 4)
        expect("two other fields between two sessions of one, as far as there are \(it.close.count) \(it.close.prefix(3))", it.close.isEmpty)
        expect("nothing of yesterday while something else of its field waits \(it.daily.count) \(it.daily.prefix(3))", it.daily.isEmpty)
        expect("nothing new begins after the time of a session \(it.late.count) \(it.late.prefix(3))", it.late.isEmpty)
        expect("most sessions take about five minutes", at(0.5) > 3.5 && at(0.5) < 6.5)
        expect("each field comes again within a week", there.allSatisfy { wait($0) < 7 })
        expect("no field takes half of the time", there.allSatisfy { field in all.filter { $0.field == field }.reduce(0) { $0 + $1.seconds } < 0.5 * time })
        expect("nothing is played more often on a day than it should \(it.often.count) \(it.often.prefix(3))", it.often.isEmpty)
        // Of a hundred answers four in a hundred are chance.
        func outside(_ all: [Subject: (Double, Int)], _ limits: ClosedRange<Double>) -> [String] {
            all.filter { ![.technique, .passages, .rhythm, .fingers].contains($0.key) && $0.value.1 > 100 && abs($0.value.0 / Double($0.value.1) - limits.lowerBound / 2 - limits.upperBound / 2) > (limits.upperBound - limits.lowerBound) / 2 + 0.4 / Double($0.value.1).squareRoot() }.map { "\($0.key.title) \(per($0.value.0 / Double($0.value.1)))" }
        }
        // Progressions in free tempo have no tempo that grows with the player: whoever finds their chords has all of them right, and gets the next one at once.
        let easy = outside(it.clean.filter { $0.key != .harmony || !Settings().harmony.isFree }, 0...0.95), hard = outside(it.right, 0.72...1)
        expect("right at least 72 % in each, and at most 95 % while there is something new \(easy + hard)", easy.isEmpty && hard.isEmpty)
        // Weak ones catch up: at the end the trainings lie nearer to each other than what they gained.
        let end = it.stages.last!.strengths, start = it.stages.first!.strengths
        // One per cent in half a year of daily practice, less for whoever does not come every day.
        let gained = end.values.min()! - start.values.min()!, came = Double((0..<days).count { player.minutes($0) > 0 }) / 168
        expect("the weakest training gained \((1000 * gained).rounded() / 10) %", gained > 0.01 * came)
    }
}
MainActor.assumeIsolated { go() }
exit(Int32(bad))
