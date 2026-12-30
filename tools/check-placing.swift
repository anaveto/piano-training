// The check-ups: how much they ask and how long they take, of a beginner, of one in the middle and of one who knows all; that they begin with the easiest and that the per cent
// tell the truth; and that one which an earlier version began goes on. The user, 30 December 2026: "it's also too long, i've been doing this for 9 minutes and it says i'm only 41% done".
//   tools/session/build.sh OUT tools/check-placing.swift; HOMEDIR=(an empty folder) OUT, beside it the .scores, .leads and a folder `data`, see Engraver.swift
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
UserDefaults.standard.register(defaults: ["checkUp": true])
nonisolated(unsafe) var failed = 0
func expect(_ name: String, _ ok: Bool) { if !ok { failed += 1 }; print(ok ? "ok  " : "BAD ", name) }
let part = CommandLine.arguments.dropFirst().first ?? "", only = CommandLine.arguments.dropFirst(2).first
@MainActor func home() -> URL { URL(fileURLWithPath: ProcessInfo.processInfo.environment["HOMEDIR"]!).appending(path: UUID().uuidString) }
func percent(_ share: Double) -> Int { Int((100 * share).rounded()) }

/// Answers for the training: right, wrong, or "I don't know".
@MainActor func answer(_ course: Course, _ item: String, _ isRight: Bool, passes: Bool = false) {
    if !isRight, passes { return course.pass(item) }
    switch course.subject {
    case .chords: course.answer(chord: item, right: isRight, seconds: 2)
    case .notes where Quiz.kind(item) == nil:
        let question = Int(item).map { [$0] } ?? course.question(item, after: []).notes
        course.answer(question, isRight ? question : question.dropLast() + [question.last! + 1], seconds: 0.5 * Double(question.count))
    case .notes, .byEar, .theory: course.answer(heard: item, right: isRight, seconds: 2)
    case .rhythm: course.played(rhythm: item, share: isRight ? 0.95 : 0.4, staves: [1, 1], alone: false)
    default: course.played(harmony: item, share: isRight ? 0.95 : 0.4)
    }
}

/// Seconds that a question took the user, by the iPad's logs of 26 to 30 December.
let took: [Subject: Double] = [.notes: 10.4, .chords: 7, .theory: 24, .byEar: 14]

/// Every training that asks by kinds: where a player's knowledge ends, it is found, in few steps.
@MainActor func kinds() {
    for subject in [Subject.notes, .chords, .byEar, .theory, .rhythm, .harmony, .leads, .solo] {
        var most = 0, back: [String] = [], first: Set<String> = [], begins: Set<String> = [], odd: [String] = [], lines: [String] = [], twice: Set<String> = []
        let count = { let course = Course(subject, Settings(), home()); course.startCheckUp(); return course.placement!.plan!.count }()
        for passes in [false, true] { for knows in 0...count {
            let course = Course(subject, Settings(), home())
            course.begin()
            guard let plan = course.placement?.plan else { odd.append("no plan"); continue }
            begins.insert(course.path.first { course.kind(of: $0) == plan[0] }!)
            var asked: [String] = [], shares = [0.0], last: String?
            while course.isPlacing, asked.count < 100 {
                let item = course.next(not: last)
                if item == last, course.path.filter({ course.kind(of: $0) == course.kind(of: item) }).count > 1 { twice.insert(item) }
                (last, asked) = (item, asked + [item])
                answer(course, item, plan.firstIndex(of: course.kind(of: item))! < knows, passes: passes)
                if let left = course.placingLeft?.share { shares.append(left) }
            }
            first.insert(asked[0]); most = max(most, asked.count)
            if zip(shares, shares.dropFirst()).contains(where: { $1 < $0 }) || shares.last! > 0.95 { back.append("\(knows): \(shares.map(percent))") }
            // What was taken as known: all of what is, but for two kinds at the end.
            let firm = Set(course.path.filter(course.isFirm).map(course.kind(of:))), wrong = firm.filter { plan.firstIndex(of: $0).map { $0 >= knows } ?? false }, missing = plan.prefix(max(0, knows - 2)).filter { !firm.contains($0) }
            if !wrong.isEmpty || !missing.isEmpty { odd.append("knows \(knows): \(wrong.sorted()) taken, \(missing) not found") }
            if !passes, [0, count / 2, count].contains(knows) { lines.append("\(asked.count)" + (took[subject].map { String(format: " in %.1f min", Double(asked.count) * $0 / 60) } ?? "")) }
        } }
        let limit = subject.isPlayed ? 8 : 18
        expect("\(subject.rawValue), \(count) kinds: beginner, middle, all: \(lines.joined(separator: ", ")); at most \(most) of \(limit)", most <= limit)
        expect("  begins with the easiest: \(first)", first == begins)
        expect("  finds where it ends\(odd.isEmpty ? "" : ": \(odd.count) \(odd.prefix(3))")", odd.isEmpty)
        expect("  the per cent only go up\(back.isEmpty ? "" : ": \(back.count) \(back.prefix(3))")", back.isEmpty)
        expect("  no question twice in a row, where a kind has more than one\(twice.isEmpty ? "" : ": \(twice.sorted())")", twice.isEmpty)
    }
}

/// One wrong answer of someone who knows all, and one lucky one of someone who knows nothing.
@MainActor func slips() {
    for subject in [Subject.notes, .chords, .byEar, .theory] {
        var least = 1.0, most = 0.0
        for number in 0..<8 { for knows in [true, false] {
            let course = Course(subject, Settings(), home())
            course.begin()
            var asked = 0, last: String?
            while course.isPlacing, asked < 100 {
                let item = course.next(not: last)
                answer(course, item, knows != (asked == number))
                (asked, last) = (asked + 1, item)
            }
            let share = Double(course.path.filter(course.isFirm).count) / Double(course.path.count)
            if knows { least = min(least, share) } else { most = max(most, share) }
        } }
        expect("\(subject.rawValue): with one slip at least \(percent(least)) % are found, with one guess at most \(percent(most)) %", least > 0.8 && most < 0.12)
    }
}

/// Lead sheets and Improvisation begin in keys with few signs, Improvisation with the check-up's own first question.
@MainActor func keys() {
    var signs: [[Int]] = []
    for _ in 0..<20 {
        let course = Course(.leads, Settings(), home())
        course.begin()
        var own: [Int] = []
        while course.isPlacing, own.count < 20 { let item = course.next(); own.append(abs(Leads.split(item)!.sharps)); answer(course, item, true) }
        signs.append(own)
    }
    let most = (0..<4).map { place in signs.compactMap { $0.indices.contains(place) ? $0[place] : nil }.max() ?? 0 }
    expect("Lead sheets, all right: at most \(most) signs in the first four", most[0] == 0 && most[1] <= 2 && most[2] <= 3 && most[3] <= 4)
    let (reader, player, statistics, _) = session(.solo, Settings()), trainer = Soloist(player, statistics, reader.course)
    trainer.start(Settings(), waiting: true)
    let own = trainer.exercise.map { "\($0.progression.id):\($0.way.rawValue):\($0.key.rawValue)" }, asked = reader.course.placement?.asked ?? []
    expect("Improvisation begins with what its check-up asks: \(own ?? "nothing"), \(asked)", reader.course.isPlacing && own == reader.course.path.first && asked == [own ?? ""])
    trainer.stop()
}

/// LOGGED=1: what the app writes to its log is printed.
let isLogged = ProcessInfo.processInfo.environment["LOGGED"] != nil
/// Whole check-ups on the page, with the count-offs and the rounds in free tempo, by the clock. `knows`: that share of the kinds, or of the speed and the level.
@MainActor func minutes() {
    var most = 0.0
    for subject in [Subject.rhythm, .technique, .harmony, .leads, .keys] where only == nil || only == subject.rawValue {
        var told: [String] = []
        for knows in [0.0, 0.5, 1] {
            var all: [Double] = [], count: [Int] = [], practice = 0.0, odd: [String] = []
            for _ in 0..<3 {
                Clock.now = 2000; settle()
                var settings = Settings(); settings.options.dynamics = .no
                let (reader, _, _, hand) = session(subject, settings), course = reader.course
                // In free tempo as the user took it: 3.5 seconds a chord, else about one note a half second.
                hand.ease = subject == .harmony ? 3.5 : 0.5
                func isRight(_ number: Int) -> Bool {
                    guard let item = course.subject == .keys ? reader.passages[number].item : reader.item(of: number) else { return true }
                    if subject == .keys { return (reader.passages[number].level ?? 0) <= 9 * knows }
                    if subject == .technique {
                        let group = Drill.split(item)!.group
                        return Drill(group)!.form == .reach ? Double(course.leaps.firstIndex(of: group)!) < knows * Double(course.leaps.count) : knows > 0 && (reader.questions[number]?.speed ?? 0) <= max(150, 480 * knows) * Course.ease(group)
                    }
                    let plan = course.placement?.plan ?? []
                    return plan.firstIndex(of: course.kind(of: item)).map { Double($0) < knows * Double(plan.count) } ?? true
                }
                var known: [Int: Bool] = [:], wrongs = 0
                hand.change = { number, tick, key, hit in
                    let right = known[number] ?? isRight(number); known[number] = right
                    let own = reader.passages[number], hit = isShort(own, key, tick) ? Hit(key: hit.key, on: hit.on, off: (hit.on + hit.off) / 2) : hit
                    // Every other note is left out, and the rest comes much too late.
                    wrongs += right ? 0 : 1
                    return right ? [hit] : wrongs % 2 == 0 ? [Hit(key: hit.key + 1, on: hit.on + 0.3, off: hit.off + 0.3)] : []
                }
                Log.on = isLogged
                reader.start(settings, waiting: false)
                hand.go(Clock.now + 1200) { practice += reader.passages.indices.contains(reader.playing) && reader.passages[reader.playing].isBefore ? hand.step / 180 : 0; return !course.isPlacing || reader.phase == .stopped }
                if course.isPlacing { odd.append("it does not end") }
                if isLogged { print(Log.lines.prefix(150).joined(separator: "\n")); Log.lines = [] }
                if all.isEmpty { print("     " + reader.passages.indices.prefix(reader.answered).map { "\(reader.item(of: $0) ?? "-")\(reader.passages[$0].isBefore ? " free" : "") \(known[$0] == false ? "wrong " : "")\(Int(reader.passages[$0].end - reader.passages[$0].start)) s" }.joined(separator: ", ")) }
                all.append((Clock.now - 2000) / 60)
                count.append(reader.passages.prefix(reader.answered).filter { !$0.isBefore }.count)
                reader.stop()
            }
            told.append("\(count.min()!) to \(count.max()!) in \(String(format: "%.1f", all.reduce(0, +) / 3)) min, \(String(format: "%.1f", practice)) of it in free tempo\(odd.isEmpty ? "" : " \(odd)")")
            most = max(most, all.max()!)
        }
        expect("\(subject.rawValue): beginner \(told[0]); middle \(told[1]); knows all \(told[2])", most <= 5)
    }
}

/// One that version 35.11 began: chords close to one another are asked again, all else stays. In the file that KEPT names, one that was really begun.
@MainActor func kept() throws {
    func goOn(_ subject: Subject, _ kinds: String, good: [String], questions: Int) throws -> (course: Course, before: Placement) {
        let folder = home(), size = Course(subject, Settings(), home()).path.count, plan = { let own = Course(subject, Settings(), home()); own.startCheckUp(); return own.placement!.plan! }()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let list = { (all: [String]) in "[" + all.map { "\"\($0)\"" }.joined(separator: ",") + "]" }
        let text = #"{"version":2,"asked":1,"isPlaced":true,"items":{},"seen":[],"times":[],"levels":{},"placement":{"questions":\#(questions),"kinds":\#(kinds),"levels":[],"missed":[],"plan":\#(list(plan)),"asked":\#(list(good)),"low":0,"high":0,"size":\#(size),"good":\#(list(good))}}"#
        try Data(text.utf8).write(to: folder.appending(path: "\(subject.rawValue).json"))
        let course = Course(subject, Settings(), folder)
        guard let before = course.placement else { throw CocoaError(.coderReadCorrupt) }
        return (course, before)
    }
    /// What is asked until it is over, all right.
    func rest(_ course: Course) -> [String] {
        var out: [String] = []
        course.begin()
        while course.isPlacing, out.count < 30 { let item = course.next(); guard course.isPlacing else { break }; out.append(course.kind(of: item)); answer(course, item, true) }
        return out
    }
    let kinds = #"{"root":{"easy":1,"easyRight":1,"hard":1,"hardRight":1,"verdict":2},"position":{"easy":0,"easyRight":0,"hard":1,"hardRight":1,"verdict":2},"close":{"easy":0,"easyRight":0,"hard":1,"hardRight":1,"verdict":2},"left":{"easy":1,"easyRight":1,"hard":1,"hardRight":0,"verdict":1},"open":{"easy":1,"easyRight":1,"hard":1,"hardRight":0,"verdict":1},"shell":{"easy":0,"easyRight":0,"hard":1,"hardRight":0}}"#
    let (course, before) = try goOn(.harmony, kinds, good: ["I-IV-V7/7-I/3:close:7", "I*2-V*2:left:7", "IV-V-iii-vi:position:7", "I*2:root:7", "I*2:open:7"], questions: 9), asked = rest(course)
    let firm = Set(course.path.filter(course.isFirm).map(course.kind(of:)))
    expect("Progressions, begun with 35.11: \(before.questions) answered, then \(asked), known \(firm.sorted())", asked == ["close", "left"] && firm == ["root", "position", "close", "left", "open"])
    let leads = #"{"bass":{"easy":1,"easyRight":1,"hard":1,"hardRight":1,"verdict":2},"position":{"easy":1,"easyRight":0,"hard":1,"hardRight":0,"verdict":0},"roots":{"easy":1,"easyRight":1,"hard":1,"hardRight":0,"verdict":1},"left":{"easy":1,"easyRight":0,"hard":1,"hardRight":0,"verdict":0},"shell":{"easy":0,"easyRight":0,"hard":1,"hardRight":0}}"#
    let (tunes, _) = try goOn(.leads, leads, good: ["bass:0", "bass:6", "roots:0"], questions: 13), more = rest(tunes)
    expect("Lead sheets, begun with 35.11: \(more) asked, known \(Set(tunes.path.filter(tunes.isFirm).map(tunes.kind(of:))).sorted())", more.first == "block" && more.count <= 4 && Set(tunes.path.filter(tunes.isFirm).map(tunes.kind(of:))).isDisjoint(with: ["left", "position"]))
    if let file = ProcessInfo.processInfo.environment["KEPT"] {
        let folder = home()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for subject in [Subject.harmony, .leads, .solo] {
            try FileManager.default.copyItem(at: URL(fileURLWithPath: file).appending(path: "\(subject.rawValue).json"), to: folder.appending(path: "\(subject.rawValue).json"))
            let course = Course(subject, Settings(), folder), old = course.placement
            print("     \(subject.rawValue): \(old?.questions ?? 0) answered, then \(rest(course)), firm \(Set(course.path.filter(course.isFirm).map(course.kind(of:))).sorted())")
        }
    }
    let saved = try Settings(saved: Data(#"{"placeMinutes":15,"placeQuestions":90,"placeExercises":14}"#.utf8)), own = try Settings(saved: Data(#"{"placeMinutes":20,"placeQuestions":90}"#.utf8)), now = try Settings(saved: Data(#"{"placeMinutes":15}"#.utf8))
    expect("the time at most: \(saved.placeMinutes) where nobody chose it, \(own.placeMinutes) and \(now.placeMinutes) as chosen", (saved.placeMinutes, own.placeMinutes, now.placeMinutes) == (5, 20, 15))
}

try MainActor.assumeIsolated {
    settle()
    for (name, run) in [("kinds", kinds), ("slips", slips), ("keys", keys), ("minutes", minutes), ("kept", kept)] as [(String, @MainActor () throws -> Void)] where part.isEmpty || part == name { print(name); try run() }
}
print(failed == 0 ? "all right" : "\(failed) BAD")
exit(failed == 0 ? 0 : 1)
