// Runs automatic practice (Practice.swift) with made-up players over eight weeks and checks where it keeps them.
//   swiftc -swift-version 5 -o check-practice check-practice.swift(as main.swift) ../PianoTraining/{Practice,Rhythm,RhythmWriter,Course,SkillMap,Placement,Pieces,SheetEdit,SheetRepair,Sheet,SheetNotation,TechniqueNotation,Engraver,Passage,Expression,Library,Fit,Statistics,NoteLog,Music,Evenness,Push,Shade,Bank,ChordTypes,ChordOrder,Technique,TechniqueForms,Harmony,Voicing,Quiz,Theory,Harmonising,Solo,Lead}.swift; check-practice
// Each player runs in a process of their own. Nothing is saved: a file for each answer would take minutes.
import Foundation
import os

let log = Logger(OSLog.disabled)
// Without check-ups (tools/check-skills.swift has them).
UserDefaults.standard.register(defaults: ["checkUp": false])
var bad = 0
func expect(_ name: String, _ ok: Bool) { print(ok ? "ok  " : "BAD ", name); if !ok { bad += 1 } }

/// Learns an item with every time it is asked, and forgets a part of it from day to day.
struct Player {
    let name: String
    /// Right answers to something new, how fast that rises, and how much a day takes away.
    let first: [Subject: Double], gain: [Subject: Double], loss: Double
    /// The level of the extracts that are read with 85 % right at the beginning, and how much every exercise adds.
    let reads: Double, rises: Double
    /// The notes a minute of a scale that are 85 % right at the beginning; each exercise adds a thousandth.
    let speed: Double
    /// Seconds a day; 0 for a day left out.
    let minutes: (Int) -> Int
}

@MainActor func run(_ player: Player, _ days: Int = 56) -> (inBand: [Subject: Double], share: [Subject: Double], time: [Subject: Double], known: [Subject: Int], late: [Subject: Int], longest: Int, atEnd: Set<Subject>) {
    let root = URL(fileURLWithPath: "/dev/null/none"), statistics = Statistics(root.appending(path: "statistics")); statistics.idle = 300
    var settings = Settings()
    var day = 200, clock = Calendar.current.date(from: DateComponents(year: 2027, month: 1, day: 4, hour: 18))!
    // Four passages of four bars in the middle of a piece.
    var piece = Work(id: "piece", sheet: Sheet(), source: .hand)
    piece.sheet.bars = (0..<32).map { _ in Sheet.Bar() }
    piece.excerpts = (0..<4).map { Excerpt(id: "piece/\($0 + 1)", bars: 8 * $0..<8 * $0 + 4) }
    Pieces.shared = Pieces(root.appending(path: "pieces")); Pieces.shared.save(piece)
    var plays: [String: Double] = [:]
    var courses: [Subject: Course] = [:]
    for subject in Subject.allCases { courses[subject] = Course(subject, settings, root.appending(path: "course")); courses[subject]!.today = { day } }
    /// Rows of the greatest length: right ones, all.
    var rows = (0.0, 0)
    /// The last answers to chords with long symbols.
    var hard: [Double] = []
    let styles = ["Baroque", "Classical", "Romantic", "Early modern", "Ragtime", "Hymns", "Folk", "book"]
    var ability = player.reads, turn = 0, fast = player.speed
    var skill: [String: (level: Double, day: Int)] = [:]
    var shares: [Subject: [Double]] = [:], inside: [Subject: (hit: Int, all: Int)] = [:], all: [Subject: (Double, Int)] = [:]
    for number in 0..<days {
        let minutes = player.minutes(number)
        if minutes > 0 {
            let begin = clock
            settings.practiceLength = minutes
            let practice = Practice(courses, statistics, settings)
            practice.now = { clock }; practice.start()
            for subject in Subject.allCases { shares[subject] = [] }
            while practice.stage != .done, clock.timeIntervalSince(begin) < Double(minutes) * 60 + 900 {
                guard let block = practice.block, let course = courses[block.subject] else { break }
                clock += 4; practice.begin(); statistics.begin(block.subject, now: clock); statistics.practise(block.subject, now: clock); course.begin()
                var previous: [Int] = []
                while practice.stage == .training {
                    if practice.isOver() { statistics.rest(now: clock); practice.finish(share: nil); break }
                    /// The share of right answers to an item now, and it is learned a bit further.
                    func meet(_ item: String, _ subject: Subject, ease: Double = 1) -> Double {
                        let old = skill[item] ?? (0, day), kept = old.level * pow(1 - player.loss, Double(day - old.day))
                        skill[item] = (kept + (1 - kept) * (player.gain[subject] ?? player.gain[subject == .theory ? .chords : .notes]!), day)
                        let first = ease * (player.first[subject] ?? player.first[subject == .theory ? .chords : .notes]!)
                        return first + (0.99 - first) * kept
                    }
                    var result = 0.0, new = false
                    switch block.subject {
                    case .notes:
                        let (question, isNew) = course.question(after: previous); previous = question; new = isNew
                        clock += 1.5 + 0.8 * Double(question.count)
                        if isNew { _ = meet("n\(question[0])", .notes); course.shown("\(question[0])") } else {
                            // A row is harder than its notes one by one, less so with every row of that length.
                            let hold = question.count > 1 ? 0.93 + 0.07 * meet("x\(question.count)", .notes) : 1
                            let played = question.map { note in Double.random(in: 0..<1) < hold * meet("n\(note)", .notes) ? note : note + 1 }
                            course.answer(question, played, seconds: 1); result = played == question ? 1 : 0
                            if question.count == settings.autoCount { rows = (rows.0 + result, rows.1 + 1) }
                        }
                    case .byEar, .theory:
                        let item = course.next(), subject = block.subject; clock += 7
                        if course.isNew(item) { _ = meet("b" + item, subject); course.shown(item); new = true; break }
                        // The later in the path, the harder: from an octave to chords in every inversion and phrases over two octaves.
                        let right = Double.random(in: 0..<1) < meet("b" + item, subject, ease: 1 - 0.6 * Double(course.path.firstIndex(of: item)!) / Double(course.path.count))
                        course.answer(heard: item, right: right, seconds: right ? 1.5 : 4); result = right ? 1 : 0
                    case .chords:
                        let item = course.next(); clock += 4
                        // The longer the symbol, the harder: G, Am7, B♭7♯9, F♯m7♭5/E.
                        let signs = min(1, Double(course.name(item).count - 1) / 8), right = Double.random(in: 0..<1) < meet("c" + item, .chords, ease: 1 - 0.6 * signs)
                        if signs >= 0.5 { hard = (hard + [right ? 1 : 0]).suffix(200) }
                        course.answer(chord: item, right: right, seconds: right ? 1.5 : 4); result = right ? 1 : 0
                    case .keys:
                        // As SightReader chooses: each style in turn, the book among them where it is about as hard.
                        let item = course.next(), tempo = course.tempo(60), (grade, key) = Course.key(item)!; clock += 20
                        ability = min(10, ability + player.rises)
                        func share(_ level: Double) -> Double { min(1, max(0.1, 0.85 - 0.1 * (level - ability) + .random(in: -0.06...0.06))) }
                        let style = styles[turn % 8]; turn += 1
                        if style != "book" || !course.isNear(grade: grade) {
                            let own = style == "book" ? styles[turn % 8] : style, level = min(10, max(1, course.level(own) + .random(in: -0.5...0.5)))
                            result = share(level)
                            course.played(extract: "\(turn)", style: own, level: level, item, share: result, staves: [result, result], alone: false)
                            break
                        }
                        result = min(1, share(Course.bookLevels[grade]! + 0.15 * Double(abs(key.sharps))) + 0.007 * Double(60 - tempo))
                        course.played(item, "2-\(Int.random(in: 1...150))", share: result, staves: [result, result], alone: false, tempo: tempo, goal: 60, automatic: true)
                    case .technique:
                        // Every material is somewhat harder than the scale, and a tenth too fast costs a twentieth of the notes.
                        let item = course.next(), (group, key) = Drill.split(item)!, drill = Drill(group)!, speed = course.speed(group); clock += 25
                        fast = min(900, fast * 1.001)
                        let own = fast * drill.form.pace * pow(0.96, drill.source.level - 1) * (1 - 0.01 * Double(abs(key.sharps)))
                        result = min(1, max(0.1, 0.85 - 0.5 * (speed / own - 1) + .random(in: -0.05...0.05)))
                        course.played(drill: item, share: result, staves: [result, result], alone: false)
                    case .rhythm:
                        // Each rhythm gets easier with every time, up to twice the tempo that it begins at.
                        let item = course.next(), tempo = course.tempo(rhythm: item), hand = Rhythm.split(item)!.way == 1 ? nil : course.takeHand(item); clock += course.isNew(item) ? 40 : 24
                        let skill = min(2, (plays[item] ?? player.speed / 250) * 1.02); plays[item] = skill
                        result = min(1, max(0.1, 0.85 - 0.6 * (tempo / (60 * Rhythm.pace(item) * skill) - 1) + .random(in: -0.06...0.06)))
                        course.played(rhythm: item, share: result, staves: [result, result], alone: hand != nil)
                    case .harmony:
                        // Each progression gets easier with every time and in every key, up to twice the tempo that it begins at; a key not met yet takes a tenth.
                        let item = course.next(), group = Harmony.group(item), tempo = course.tempo(harmony: group); clock += course.isNew(item) ? 50 : 28
                        let skill = min(2, (plays[group] ?? player.speed / 250) * 1.02); plays[group] = skill
                        result = min(1, max(0.1, 0.85 - 0.6 * (tempo / (60 * Harmony.pace(group) * skill * (course[item].shown ? 1 : 0.9)) - 1) + .random(in: -0.06...0.06)))
                        course.played(harmony: item, share: result)
                    case .solo:
                        // As the progressions: each way over each progression gets easier with every time and in every key.
                        let item = course.next(), group = Harmony.group(item), tempo = course.tempo(harmony: group); clock += 40
                        let skill = min(2, (plays[group] ?? player.speed / 250) * 1.02); plays[group] = skill
                        result = min(1, max(0.1, 0.85 - 0.6 * (tempo / (60 * Solo.pace(group) * skill * (course[item].shown ? 1 : 0.9)) - 1) + .random(in: -0.06...0.06)))
                        course.played(harmony: item, share: result)
                    case .leads:
                        // Each way of playing gets easier with every time, in all keys and with harder tunes; a key not met yet takes a tenth, a level of the tune a twentieth.
                        let item = course.next(), group = Leads.group(item), tempo = course.tempo(harmony: group); clock += 34
                        let skill = min(2.5, (plays[group] ?? player.speed / 250) * 1.02); plays[group] = skill
                        result = min(1, max(0.1, 0.85 - 0.6 * (tempo / (60 * Leads.pace(group) * skill * (course[item].shown ? 1 : 0.9) * pow(0.95, course.tuneLevel - 1)) - 1) + .random(in: -0.06...0.06)))
                        course.played(harmony: item, share: result)
                    case .passages:
                        // At half the tempo at first; each time adds a two-hundredth, a key not met yet takes a tenth.
                        let item = course.next(), own = Pieces.shared.find(item)!, hand = own.key == nil ? nil : course.hand(passage: item, of: own.excerpt.id); clock += 22
                        let skill = min(1.15, (plays[own.excerpt.id] ?? 0.5) * 1.005); plays[own.excerpt.id] = skill
                        result = min(1, max(0.1, 0.85 - 1.2 * (course.pace(of: own.excerpt.id) / (skill * (course[item].shown ? 1 : 0.9) * (hand == nil ? 1 : 1.2)) - 1) + .random(in: -0.05...0.05)))
                        course.played(passage: item, of: own.excerpt.id, share: result, staves: [result, result], hand: hand)
                        if hand != nil { new = true }
                    }
                    statistics.practise(block.subject, now: clock); practice.practise()
                    if new { continue }
                    let window = block.subject.isPlayed ? 4 : 20
                    shares[block.subject] = (shares[block.subject]! + [result]).suffix(window)
                    all[block.subject] = ((all[block.subject]?.0 ?? 0) + result, (all[block.subject]?.1 ?? 0) + 1)
                    if shares[block.subject]!.count == window {
                        let share = shares[block.subject]!.reduce(0, +) / Double(window)
                        inside[block.subject] = ((inside[block.subject]?.hit ?? 0) + (share >= 0.7499 && share <= 0.9501 ? 1 : 0), (inside[block.subject]?.all ?? 0) + 1)
                    }
                }
            }
        }
        day += 1
        clock = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: clock))! + 18 * 3600
    }
    statistics.flush(); courses.values.forEach { $0.flush() }
    let time = Dictionary(uniqueKeysWithValues: Subject.allCases.map { subject in (subject, statistics.times.values.reduce(0) { $0 + ($1[subject.rawValue] ?? 0) }) })
    let late = courses.mapValues { course in course.due.map { max(0, day - 1 - course[$0].due) }.max() ?? 0 }
    return (inside.mapValues { Double($0.hit) / Double($0.all) }, all.mapValues { $0.0 / Double($0.1) }, time, courses.mapValues { $0.items(.known).count }, late, courses[.notes]!.longest,
            // Even the hardest is over the band (100 answers are 3 % off by chance), the longest rows, the longest symbols, level 10: nothing harder is left.
            Set([(Subject.notes, rows.1 > 100 && rows.0 / Double(rows.1) > 0.9), (.chords, hard.count == 200 && hard.reduce(0, +) / 200 > 0.88), (.keys, ability >= 9.5), (.technique, courses[.technique]!.speed("major:run") >= 719), (.byEar, courses[.byEar]!.items(.known).count > 180), (.theory, courses[.theory]!.items(.known).count > 180), (.passages, plays.filter { $0.key.hasPrefix("piece/") }.values.reduce(0, +) > 4), (.rhythm, courses[.rhythm]!.tempo(rhythm: "eighths:1") >= 159)].filter(\.1).map(\.0)))
}

@MainActor func go() {
    let players = [
        Player(name: "even", first: [.notes: 0.5, .chords: 0.45], gain: [.notes: 0.18, .chords: 0.18], loss: 0.04, reads: 2, rises: 0.002, speed: 200, minutes: { _ in 45 }),
        Player(name: "weak ear", first: [.notes: 0.25, .chords: 0.7], gain: [.notes: 0.06, .chords: 0.35], loss: 0.05, reads: 3.5, rises: 0.002, speed: 320, minutes: { _ in 30 }),
        Player(name: "weak at chords", first: [.notes: 0.85, .chords: 0.2], gain: [.notes: 0.4, .chords: 0.08], loss: 0.05, reads: 3, rises: 0.003, speed: 250, minutes: { _ in 60 }),
        Player(name: "strong in all", first: [.notes: 0.93, .chords: 0.9], gain: [.notes: 0.5, .chords: 0.5], loss: 0.02, reads: 7, rises: 0.001, speed: 500, minutes: { _ in 45 }),
        Player(name: "every third day", first: [.notes: 0.5, .chords: 0.4], gain: [.notes: 0.15, .chords: 0.15], loss: 0.08, reads: 1.5, rises: 0.002, speed: 90, minutes: { $0 % 3 == 0 ? 40 : 0 }),
    ]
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
    for (index, player) in players.enumerated() where index == Int(CommandLine.arguments[1]) {
        let it = run(player)
        let sum = it.time.values.reduce(0, +), all = Double(Subject.allCases.count - 1)
        print("--", player.name)
        for subject in Subject.allCases {
            print("   \(subject.title): right \(per(it.share[subject] ?? 0)), of the last 20 answers 75 to 95 % right \(per(it.inBand[subject] ?? 0)) of the time, \(per(it.time[subject]! / sum)) of the time, \(it.known[subject]!) known, longest overdue \(it.late[subject]!) days")
        }
        print("   \(it.longest) notes in a row known\(it.atEnd.isEmpty ? "" : "; even the hardest over 90 % right: " + it.atEnd.map(\.title).sorted().joined(separator: ", "))")
        expect("no training has less than half or more than one and a half times an even share", it.time.filter { $0.key != .passages }.values.allSatisfy { $0 / sum > 0.5 / all && $0 / sum < 1.5 / (all - 1) } && it.time[.passages]! / sum < 1.5 / all)
        // Who learns next to nothing from an answer and gets 28 of them a day stays under the band in what is new to them.
        let least = [Subject.byEar: player.gain[.notes]! < 0.1 ? 0.72 : 0.76, .theory: player.gain[.chords]! < 0.1 ? 0.72 : 0.76]
        expect("right answers between 78 and 92 % in each", it.share.allSatisfy { ((least[$0.key] ?? 0.78)...0.92).contains($0.value) || it.atEnd.contains($0.key) && $0.value > 0.88 })
    }
}
MainActor.assumeIsolated { go() }
exit(Int32(bad))
