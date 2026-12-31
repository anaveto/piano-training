// Finding mistakes: every made mistake can be heard, is the one that its name says and has one right answer; the music gets harder and the mistakes smaller; the course over
// weeks; one's own playing of the day; and an older version's settings and record stay as they are.
//   tools/session/build.sh OUT tools/check-find.swift -O
//   check-find SCRATCH [RECORD]    RECORD: a folder with the app's "Application Support" and settings.plist; it is only read
import Foundation
import os
let log = Logger(OSLog.disabled)

nonisolated(unsafe) var bad = 0
func expect(_ what: String, _ ok: Bool, _ more: String = "") { print("\(ok ? "ok  " : "BAD ") \(what)\(ok || more.isEmpty ? "" : ": \(more)")"); if !ok { bad += 1 } }
func middle(_ all: [Double]) -> Double { all.isEmpty ? -1 : all.sorted()[all.count / 2] }

/// What was changed, read from the strokes alone, without what the app says of it.
func found(_ own: Slipped) -> String {
    let right = own.right, played = own.played, tune = Set(right.map(\.staff)).count
    let gone = right.filter { one in !played.contains { $0.note == one.note && $0.key == one.key } }, came = played.filter { one in !right.contains { $0.key == one.key && $0.tick == one.tick } }
    if gone.count == 1, came.isEmpty, played.count == right.count - 1 { return "missed" }
    if gone.count == 1, came.count == 1, played.count == right.count, gone[0].note == came[0].note { return "wrong" }
    if gone.isEmpty, came.count == 1, played.count == right.count + 1 { return "extra" }
    guard gone.isEmpty, came.isEmpty else { return "?" }
    let pairs = right.map { one in (one, played.first { $0.note == one.note && $0.key == one.key }!) }, moved = pairs.filter { abs($0.0.on - $0.1.on) > 0.001 }.sorted { $0.0.tick < $1.0.tick }
    if let first = moved.first {
        let shifts = moved.map { $0.1.on - $0.0.on }
        if shifts.allSatisfy({ abs($0 - shifts[0]) < 0.001 }) {
            if Set(moved.map(\.0.tick)).count == 1, Set(moved.map(\.0.staff)).count == 1, abs(shifts[0]) >= 0.059, moved.count == right.filter({ $0.tick == first.0.tick && $0.staff == first.0.staff }).count { return "length" }
            if shifts[0] >= 0.39, shifts[0] <= 0.81, moved.count == right.filter({ $0.tick >= first.0.tick }).count { return "stop" }
        }
        return shifts.allSatisfy { $0 < 0 } && zip(shifts, shifts.dropFirst()).allSatisfy { $1 <= $0 + 0.02 } ? "tempo" : "?"
    }
    let louder = pairs.filter { $0.0.velocity != $0.1.velocity }
    if louder.count == 1, louder[0].1.velocity >= louder[0].0.velocity + 14 { return "loud" }
    if louder.count > 4, tune == 2, louder.allSatisfy({ ($0.1.velocity > $0.0.velocity) == ($0.0.staff == 1) }) { return "covered" }
    let held = pairs.filter { $0.1.off > $0.0.off + 0.05 }
    return louder.isEmpty && !held.isEmpty && held.count == pairs.filter({ abs($0.1.off - $0.0.off) > 0.001 }).count ? "pedal" : "?"
}

@MainActor func questions() {
    let library = Library.shared
    print("     \(library.extracts.count) extracts")
    var plains: [String: Double] = [:], levels: [String: Double] = [:]
    for item in Finding.all where item != Finding.own {
        let (step, kinds) = Finding.split(item)!, begin = Date()
        for done in [0, 4] {
            var odd: [String: Int] = [:], made: [Slipped] = [], seen: Set<String> = []
            func note(_ what: String) { odd[what, default: 0] += 1 }
            for _ in 0..<40 {
                guard let own = Slipped.new(item, level: 1...min(10, step.level + 0.5 * Double(done)), done: done, tempo: 90, seen: seen) else { note("none"); continue }
                if seen.contains("find " + own.id) { note("heard before") }
                seen.insert("find " + own.id); made.append(own)
                let near = Nearness.beat, marks = own.mistakes.map { Slipped.Mark(place: $0.places.first, kind: $0.kind) }, version = step.isPair ? own.wrong : own.mistakes.isEmpty ? 1 : 0
                if !own.isRight(version, marks, near) { note("the answer is not taken") }
                if own.isRight(1 - version, marks, near) { note("the other version is taken, too") }
                if own.mistakes.contains(where: { $0.plain < 1 }) { note("not to be heard") }
                if own.mistakes.contains(where: { !kinds.contains($0.kind) }) { note("another kind") }
                if own.right.contains(where: { $0.off - $0.on < 0.05 || $0.on < 0 }) || own.played.contains(where: { $0.off - $0.on < 0.02 || $0.on < 0 }) { note("a note without length") }
                if own.slips.hand != nil, own.played.contains(where: { $0.staff != own.slips.hand }) { note("the other hand sounds") }
                // The keys of a mistake find its place.
                for mistake in own.mistakes where mistake.kind.hasPlace {
                    let key = own.right.first { $0.note == mistake.note }!.key
                    if !own.places(key).contains(where: { $0.note == mistake.note }) { note("not found by its key") }
                }
                if step.isPair {
                    let what = found(own)
                    if what != own.mistakes[0].kind.rawValue { note("\(own.mistakes[0].kind.rawValue) is \(what)") }
                    if step.asksKind { for kind in Finding.Kind.allCases where kind != own.mistakes[0].kind { if own.isRight(version, [.init(place: marks[0].place, kind: kind)], near) { note("\(kind.rawValue) is taken, too") } } }
                    // A place two beats away is another one.
                    if step.asksPlace, own.mistakes[0].kind.hasPlace, ![.stop, .pedal].contains(own.mistakes[0].kind) {
                        let far = own.right.filter { abs($0.tick - own.mistakes[0].tick) >= 2 * own.piece.pulse }
                        if far.contains(where: { own.isRight(version, [.init(place: .init(note: $0.note, tick: $0.tick, staff: $0.staff), kind: marks[0].kind)], near) }) { note("a far place is taken, too") }
                    }
                } else if own.mistakes.count > 1 {
                    if own.isRight(version, Array(marks.dropLast()), near) { note("one of several is enough") }
                    if own.isRight(version, marks + [marks[0]], near) { note("one mark too many is taken") }
                }
            }
            for own in made where own.piece.ticks > own.piece.upbeat + step.bars * own.piece.bar { note("longer than \(step.bars) bars") }
            let plain = made.flatMap(\.mistakes).map(\.plain), level = made.map { own in library.extracts.indices.first { library.id($0) == own.id }.map { library.level($0, sharps: 0) } ?? 0 }
            (plains["\(item) \(done)"], levels["\(item) \(done)"]) = (middle(plain), middle(level))
            if middle(level) > min(10, step.level + 0.5 * Double(done)) { note("harder music than asked for") }
            let small = plain.filter { !Slipped.plain(step, done).contains($0) }.count
            if small > made.count / 10 { note("\(small) not as plain as asked for") }
            let seconds = made.map { own in own.versions.reduce(0) { $0 + ($1.map(\.off).max() ?? 0) } }
            expect("\(item), \(done) right: \(made.count) questions, \(Set(made.map(\.id)).count) passages, \(String(format: "%.1f dB from %.1f, level %.1f, %.0f s", middle(plain), plain.min() ?? 0, middle(level), middle(seconds)))"
                   + (step.isPair ? "" : ", \(made.filter(\.mistakes.isEmpty).count) without a mistake, \(made.filter { $0.mistakes.count > 1 }.count) with several"), odd.isEmpty && made.count == 40, "\(odd)")
            if step.isPair { let first = made.filter { $0.wrong == 0 }.count; if !(8...32 ~= first) { expect("\(item): either version is the wrong one", false, "\(first)") } }
        }
        print(String(format: "     %.0f ms each", Date().timeIntervalSince(begin) * 1000 / 80))
    }
    expect("what is hardly noticeable is smaller than what stands out", ["missed", "wrong"].allSatisfy { plains["hard:\($0) 0"]! < plains["place:\($0) 0"]! })
    expect("the music gets harder with the steps, and with what was right", levels["which:missed 0"]! < levels["hands:missed 0"]! && levels["hands:missed 0"]! < levels["hard:missed 0"]! && Finding.all.dropLast().filter { levels["\($0) 4"]! >= levels["\($0) 0"]! - 0.2 }.count >= 25)
    // By hand each step can be asked with each kind that it can have.
    var own = Finding(), few: [String: Int] = [:]
    own.kinds = Set(Finding.Kind.allCases.map(\.rawValue))
    for item in own.list {
        var seen: Set<String> = [], count = 0
        for _ in 0..<8 { if let one = Slipped.new(item, level: own.levels, done: 3, tempo: 90, seen: seen) { seen.insert("find " + one.id); count += 1; if !one.mistakes.allSatisfy({ item.hasSuffix(":" + $0.kind.rawValue) }) { count = -100 } } }
        if count < 8 { few[item] = count }
    }
    expect("\(own.list.count) questions of a step with a kind: each can be made 8 times", few.isEmpty, "\(few)")
    for (bars, keys) in [(1, Finding.everyKey), (2, [MusicKey(rawValue: 0)]), (4, [MusicKey(rawValue: 29)])] as [(Int, Set<MusicKey>)] {
        let begin = Date(), made = (0..<20).compactMap { _ in Slipped.new("hands:wrong", level: 0...10, done: 3, tempo: 90, seen: [], bars: bars, keys: keys) }
        expect(String(format: "\(counted(bars, "bar")) at most in \(keys.count == 1 ? keys.first!.name : "any key"): \(made.count) of 20, %.0f ms each", Date().timeIntervalSince(begin) * 50),
               made.count == 20 && made.allSatisfy { $0.piece.ticks <= $0.piece.upbeat + bars * $0.piece.bar && keys.contains($0.piece.key) })
    }
    // Two versions differ by the mistake alone: not by how evenly they are played.
    let same = (0..<30).compactMap { _ in Slipped.new("hands:missed", level: 1...4, done: 2, tempo: 90, seen: []) }.allSatisfy { own in own.played.allSatisfy { one in own.right.contains(one) } }
    expect("but for the mistake both versions are the same", same)
}

/// Someone who finds a mistake as often as `skill` says of its item.
@MainActor func weeks(_ root: URL, _ name: String, days: Int, each: Int, _ skill: @escaping (String, Int) -> Double) -> (course: Course, asked: [String], placing: Int, passed: Int) {
    var day = 100, asked: [String] = [], placing = 0, practice: [String: Int] = [:]
    let course = Course(.mistakes, Settings(), root.appending(path: name))
    course.today = { day }
    for _ in 0..<days {
        course.begin()
        for _ in 0..<each {
            let item = course.next()
            if course.isPlacing { placing += 1 } else if course.isNew(item) { course.shown(item); continue }
            let isRight = Double.random(in: 0..<1) < skill(item, practice[item, default: 0])
            practice[item, default: 0] += 1
            course.answer(heard: item, right: isRight, seconds: 8)
            asked.append(item)
        }
        day += 1
    }
    return (course, asked, placing, placing)
}

@MainActor func course(_ root: URL) {
    UserDefaults.standard.register(defaults: ["checkUp": true])
    let path = Course(.mistakes, Settings(), root.appending(path: "path"))
    expect("\(Finding.all.count) items in \(path.parts.count) areas, in the order of the steps", path.path == Finding.all && path.parts == Finding.Step.allCases.map(\.rawValue), "\(path.parts)")
    expect("each has a name of its own", Set(Finding.all.map(path.name)).count == Finding.all.count && Finding.all.allSatisfy { Finding.name($0) != nil }, Finding.all.map(path.name).joined(separator: " | "))
    expect("it begins with a check-up", path.awaitsPlacement)
    let master = weeks(root, "master", days: 1, each: 30) { _, _ in 1 }, firm = Finding.all.filter(master.course.isFirm)
    expect("who finds all of them: a check-up of \(master.placing) questions, \(firm.count) taken as learned, one's own playing is not", 6...12 ~= master.placing && firm.count == Finding.all.count - 1 && !firm.contains(Finding.own))
    expect("  it does not ask which one alone, nor for one's own playing", !master.asked.prefix(master.placing).contains { $0.hasPrefix("which") || $0.hasPrefix("own") })
    let novice = weeks(root, "novice", days: 1, each: 12) { _, _ in 0 }
    expect("who finds none: a check-up of \(novice.placing) questions, nothing is taken, and the first step comes", 3...8 ~= novice.placing && novice.asked.dropFirst(novice.placing).first?.hasPrefix("which") != false && !Finding.all.contains(where: novice.course.isFirm), "\(novice.asked)")
    for gap in ["place", "what", "hands", "played", "hard", "alone", "heart"] {
        let own = weeks(root, "gap-\(gap)", days: 1, each: 24) { item, _ in item.hasPrefix(gap + ":") ? 0 : 1 }.course, rest = Finding.all.dropLast().filter { !$0.hasPrefix(gap + ":") && !(gap == "place" && $0.hasPrefix("which:")) }
        let share = Double(rest.filter(own.isFirm).count) / Double(rest.count)
        expect("who misses only “\(Finding.Step(rawValue: gap)!.name)”: it is found, and \(Int(100 * share)) % of the rest", !Finding.all.contains { $0.hasPrefix(gap + ":") && own.isFirm($0) } && share >= 0.65)
    }
    // Someone who learns: at first as often as not, and with every ten answers of an item more surely.
    let learner = weeks(root, "learner", days: 60, each: 15) { item, done in min(0.95, 0.5 + 0.06 * Double(done)) }
    let known = Finding.all.filter { learner.course[$0].stage == .known }, order = Finding.all.dropLast().compactMap { item in learner.asked.firstIndex(of: item).map { (item, $0) } }
    expect("60 days with 15 questions: \(known.count) of \(Finding.all.count) known, \(order.count) asked", order.count >= 24 && known.count >= 15, "\(known)")
    // `asked` holds the check-up, too: from there on the steps come in their order.
    let after = weeks(root, "steps", days: 80, each: 12) { item, done in done < 2 ? 0 : 0.95 }, begun = after.asked.dropFirst(after.placing), firsts = Finding.Step.allCases.dropLast().compactMap { step in begun.firstIndex { $0.hasPrefix(step.rawValue + ":") } }
    expect("the steps come one after the other", firsts.count >= 7 && zip(firsts, firsts.dropFirst()).allSatisfy { $0 <= $1 + 3 }, "\(firsts)")
}

/// What the app writes down of an exercise in Sight reading.
@MainActor func take(_ library: Library, _ index: Int, at: Double, _ change: (inout [[Int]], inout [[Int]]) -> Void) -> String {
    let sharps = (try? library.music(index).sharps) ?? 0, key = MusicKey(rawValue: sharps + 7 + (library.extracts[index].isMinor ? 15 : 0)), piece = try! library.piece(index, in: key)
    var notes = piece.notes.filter { $0.key > 0 && $0.end > $0.start }.map { [$0.start, $0.key, $0.staff, 2, 10, 300, 64] }, wrong: [[Int]] = []
    change(&notes, &wrong)
    let all: [String: Any] = ["at": at, "kind": "reading", "exercise": library.id(index), "key": key.rawValue, "tempo": 60, "beat": piece.beat, "notes": notes, "wrong": wrong]
    return String(data: try! JSONSerialization.data(withJSONObject: all), encoding: .utf8)! + "\n"
}

@MainActor func own(_ root: URL, _ record: URL?) {
    let library = Library.shared, folder = root.appending(path: "notes"), file = folder.appending(path: "2026-12-28.jsonl")
    try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let some = library.extracts.indices.filter { library.extracts[$0].layout == .two && library.extracts[$0].swing == 0 && library.level($0, sharps: 0) < 3 }.shuffled().prefix(400).filter { index in
        guard let piece = try? library.piece(index, in: MusicKey(rawValue: ((try? library.music(index).sharps) ?? 0) + 7 + (library.extracts[index].isMinor ? 15 : 0))) else { return false }
        return Slips(piece, hand: nil, tempo: 60) != nil && piece.notes.filter { $0.key > 0 && $0.end > $0.start }.count > 12
    }
    func playing() -> OwnPlaying { let own = OwnPlaying(folder); own.today = { "2026-12-28" }; return own }
    expect("nothing was played: nothing comes", playing().next(Finding(), besides: []) == nil)
    let a = take(library, some[0], at: 1000) { notes, _ in notes[4][3] = 0; notes[4][4] = -9999 }
    let b = take(library, some[1], at: 2000) { notes, wrong in notes[5][3] = 0; notes[5][4] = -9999; wrong.append([notes[5][0], notes[5][1] + 1, notes[5][2]]); wrong.append([notes[9][0], 100, 0]) }
    let c = take(library, some[2], at: 3000) { notes, _ in notes[6][3] = 0; notes[6][4] = 180 }
    let clean = take(library, some[3], at: 4000) { _, _ in }, many = take(library, some[4], at: 5000) { notes, _ in for index in 0..<6 { notes[index][3] = 0; notes[index][4] = -9999 } }
    try! Data("{\"kind\":\"ear\",\"at\":1}\n\(a)\(b)\(c)\(clean)\(many){\"kind\":\"reading\",\"broken".utf8).write(to: file)
    let player = playing()
    var seen: Set<String> = [], kinds: [[String]] = []
    while let next = player.next(Finding(), besides: seen) { seen.insert(next.name); kinds.append(Slipped.own(next)?.mistakes.map(\.kind.rawValue) ?? ["-"]) }
    expect("the last one first, with what was wrong in it; neither a clean one nor one with six mistakes", kinds == [["length"], ["wrong", "extra"], ["missed"]] || kinds == [["length"], ["extra", "wrong"], ["missed"]], "\(kinds)")
    // Played once more since, and right.
    let handle = try! FileHandle(forWritingTo: file); try! handle.truncate(atOffset: UInt64(try! Data(contentsOf: file).count - "{\"kind\":\"reading\",\"broken".utf8.count)); try! handle.seekToEnd()
    try! handle.write(contentsOf: Data(take(library, some[2], at: 6000) { _, _ in }.utf8)); try! handle.close()
    expect("played again and right: it does not come", playing().next(Finding(), besides: [])?.at == 2000)
    // On the days after: c was played again and right, b and a are left.
    let days = [1, 2, 3].map { count -> [Double] in
        let own = OwnPlaying(folder); own.today = { "2026-12-30" }
        var limits = Finding(), seen: Set<String> = [], out: [Double] = []
        limits.days = count
        while let next = own.next(limits, besides: seen) { seen.insert(next.name); out.append(next.at) }
        return out
    }
    expect("two days later it comes where three days are chosen", days == [[], [], [2000, 1000]], "\(days)")
    var six = Finding(); six.most = 6
    expect("one with six mistakes comes where six are chosen", playing().next(six, besides: ["take 6000"])?.at == 5000)
    if let next = playing().next(Finding(), besides: []), let question = Slipped.own(next) {
        let marks = question.mistakes.map { Slipped.Mark(place: $0.places[0], kind: $0.kind) }
        expect("all of its mistakes are asked for", question.isRight(0, marks, .beat) && !question.isRight(0, [marks[0]], .beat) && !question.isRight(1, [], .beat))
    }
    UserDefaults.standard.register(defaults: ["checkUp": false])
    OwnPlaying.shared = playing()
    let course = Course(.mistakes, Settings(), root.appending(path: "own"))
    course.focus(on: "own")
    expect("the area has work while there is something of today", course.hasWork("own") && !course.isSpent && course.next() == Finding.own)
    for at in [1000, 2000] { course.see("take \(at)") }
    expect("and none after that", !course.hasWork("own") && course.isSpent)
    OwnPlaying.shared = OwnPlaying(root.appending(path: "nowhere"))
    guard let record else { return }
    let files = (try? FileManager.default.contentsOfDirectory(at: record.appending(path: "Application Support/notes"), includingPropertiesForKeys: nil))?.filter { $0.pathExtension == "jsonl" } ?? []
    var all = 0, made = 0, heard: [String: Int] = [:]
    for day in files {
        let own = OwnPlaying(day.deletingLastPathComponent()); own.today = { day.deletingPathExtension().lastPathComponent }
        var seen: Set<String> = []
        while let next = own.next(Finding(), besides: seen) { seen.insert(next.name); all += 1; if let question = Slipped.own(next) { made += 1; question.mistakes.forEach { heard[$0.kind.rawValue, default: 0] += 1 } } }
    }
    let own = OwnPlaying(record.appending(path: "Application Support/notes")), begin = Date()
    own.today = { files.map { $0.deletingPathExtension().lastPathComponent }.max() ?? "2026-12-28" }
    var limits = Finding(), back: Set<String> = []
    limits.days = 60
    while let next = own.next(limits, besides: back) { back.insert(next.name) }
    print(String(format: "     with 60 days: \(back.count) exercises, read in %.0f ms", Date().timeIntervalSince(begin) * 1000))
    print("     the record: \(all) exercises with one to three mistakes on \(days.count) days, \(made) can be asked, \(heard)")
}

@MainActor func settings(_ record: URL?) {
    expect("the settings are saved and read again", try! Settings(saved: JSONEncoder().encode(Settings())) == Settings())
    guard let record else { return }
    let plist = try! PropertyListSerialization.propertyList(from: Data(contentsOf: record.appending(path: "settings.plist")), format: nil) as! [String: Any], data = plist["settings"] as! Data
    let old = try! JSONSerialization.jsonObject(with: data) as! [String: Any], new = try! Settings(saved: data), all = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(new)) as! [String: Any]
    let changed = old.filter { key, value in !NSDictionary(dictionary: ["a": value]).isEqual(to: ["a": all[key] ?? NSNull()]) }.keys
    expect("the record's settings: this training brings its own and changes none", old["finding"] == nil && new.finding == Finding() && new.autoFinding && !changed.contains { $0.lowercased().contains("find") }, "\(changed)")
    print("     other keys that this version writes in another form: \(changed.sorted())")
}

setvbuf(stdout, nil, _IOLBF, 0)
MainActor.assumeIsolated {
    let root = URL(fileURLWithPath: CommandLine.arguments[1]).appending(path: "find"), record = CommandLine.arguments.count > 2 ? URL(fileURLWithPath: CommandLine.arguments[2]) : nil
    try? FileManager.default.removeItem(at: root); try! FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    settings(record); course(root); own(root, record); questions()
}
print(bad == 0 ? "all ok" : "\(bad) BAD"); exit(bad == 0 ? 0 : 1)
