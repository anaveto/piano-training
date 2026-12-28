// Check-ups with simulated players whose level is given, and a record of notes with gaps put into it, which must be found again.
//   swiftc -swift-version 5 -o check-skills check-skills.swift(as main.swift) no-passages.swift ../PianoTraining/{SkillMap,Placement,Course,Statistics,NoteLog,Rhythm,RhythmPieces,RhythmOrder,RhythmWriter,Technique,Leaps,FirstSteps,TechniqueForms,Harmony,OwnChords,Accompaniment,Voicing,Quiz,Theory,TheoryOrder,KeyOrder,Harmonising,Solo,Lead,Sheet,Engraver,Fingers,Fingering,FingerOrder,Wall…,EarRows,OwnVerdict,Styles,Swing,SoloSong,Ideas,SameTune,Song,Transposing,Engraver…,Scale…,Notices,Scale,Practice,Areas,Climbing,Ticks,Figures,FigureOrder,Finds,Stumbles,Recall,Shift,WorkTime,Pieces,Repertoire,Books,SheetEdit,SheetRepair,SheetSigns,Signs,SheetPlayed,SheetNotation,TechniqueNotation,Passage,Expression,Library,Fit,Music,Evenness,Push,Kept,Day,Shade,Bank,ChordTypes,ChordOrder,Finding,Slips,OwnPlaying,Examples,Learning,Together,SongOrder,Sparing,Others}.swift; check-skills EMPTY_FOLDER
import Foundation
import os

let log = Logger(OSLog.disabled)
var bad = 0
func expect(_ name: String, _ ok: Bool) { print(ok ? "ok  " : "BAD ", name); if !ok { bad += 1 } }
let root = URL(fileURLWithPath: CommandLine.arguments[1])

/// An answer to a question by ear, right or half a step off.
@MainActor func hear(_ course: Course, _ item: String, _ right: Bool, seconds: Double = 2) {
    guard course.subject == .notes, Quiz.kind(item) == nil else { return course.answer(heard: item, right: right, seconds: seconds) }
    let question = course.question(item, after: []).notes
    course.answer(question, right ? question : question.map { $0 + 1 }, seconds: seconds)
}

/// Left in the middle, the very first check-up goes on where it was.
@MainActor func leftCheckUps() {
    for subject in [Subject.chords, .notes, .byEar, .shift, .theory, .mistakes, .keys] {
        let folder = root.appending(path: "left-\(subject.rawValue)")
        var course = Course(subject, Settings(), folder), last: Placement?
        course.begin()
        for _ in 0..<3 {
            let item = course.next()
            switch subject {
            case .chords: course.answer(chord: item, right: true, seconds: 2)
            case .notes, .byEar, .shift, .theory, .mistakes: hear(course, item, true)
            default: course.played(item, "2-\(item)", share: 1, staves: [1, 1], alone: false, tempo: 60, goal: 60, automatic: true)
            }
        }
        last = course.placement
        course.flush()
        course = Course(subject, Settings(), folder)
        course.begin()
        expect("the check-up of \(subject.title) goes on after it was left", course.isPlacing && last != nil && course.placement == last)
        if course.placement != last { print("     \(subject.rawValue) before: \(last.map { "\($0)" } ?? "none")\n     after: \(course.placement.map { "\($0)" } ?? "none")") }
    }
}

@MainActor func checkUps() {
    var day = 100
    /// `skill`: the share of the path that this player knows.
    func run(_ subject: Subject, _ skill: Double, _ folder: String) -> (questions: Int, firm: Double, course: Course) {
        let course = Course(subject, Settings(), root.appending(path: folder)), known = Int(skill * Double(course.path.count))
        course.today = { day }
        course.begin()
        var questions = 0, previous: [Int] = []
        while course.isPlacing, questions < 200 {
            questions += 1
            if subject == .notes {
                let asked = course.next(not: previous.last.map { "\($0)" })
                guard Quiz.kind(asked) == nil else { hear(course, asked, Double.random(in: 0..<1) < (course.path.firstIndex(of: asked)! < known ? 0.96 : 0.25)); continue }
                let row = course.question(asked, after: previous), question = row.notes, knows = course.path.firstIndex(of: row.item)! < known
                let right = Double.random(in: 0..<1) < (knows ? 0.96 : 0.25)
                course.answer(row, right ? question : question.map { $0 + 1 }, isRight: right, seconds: 1)
                previous = question
                continue
            }
            let item = course.next(), knows = course.path.firstIndex(of: item)! < known
            switch subject {
            case .chords: course.answer(chord: item, right: Double.random(in: 0..<1) < (knows ? 0.95 : 0.05), seconds: 2)
            case .rhythm:
                let share = min(1, max(0, (knows ? 0.93 : 0.55) + .random(in: -0.1...0.1)))
                course.played(rhythm: item, share: share, staves: [share, share], alone: false)
            case .byEar: hear(course, item, Double.random(in: 0..<1) < (knows ? 0.96 : 0.02))
            default: break
            }
        }
        return (questions, Double(course.path.filter { course.isFirm($0) || course[$0].stage == .known }.count) / Double(course.path.count), course)
    }
    // Leaving notes out: a page of each step, from the first on.
    for skill in [0.0, 0.3, 1] {
        let all = (0..<40).map { number -> (asked: Int, firm: Int) in
            let course = Course(.spare, Settings(), root.appending(path: "spare-\(skill)-\(number)")), known = Int(skill * Double(course.path.count))
            course.today = { day }
            course.begin()
            var asked = 0
            while course.isPlacing, asked < 60 {
                asked += 1
                let item = course.next(), share = course.path.firstIndex(of: item)! < known ? Double.random(in: 0.88...1) : .random(in: 0.3...0.7)
                course.played(spare: item, ids: ["\(asked)"], .init(beats: (0..<8).map { _ in share > 0.8 }, points: 20 * share, count: 20, keys: 20), isLow: false)
            }
            return (asked, course.path.filter(course.isFirm).count)
        }
        let asked = all.map(\.asked).sorted(), firm = all.map(\.firm).sorted(), known = Int(skill * 13)
        expect("Leaving notes out, \(known) steps of 13 known: \(asked[0]) to \(asked[39]) pages, found \(firm[0]) to \(firm[39])", asked[39] <= 14 && firm[39] <= known && firm[0] >= known - 1)
    }
    for subject in [Subject.notes, .byEar, .chords, .rhythm] {
        for skill in [0.0, 0.1, 0.4, 0.8, 1] {
            let all = (0..<40).map { run(subject, skill, "\(subject)-\(skill)-\($0)") }
            let questions = all.map(\.questions).sorted(), firm = all.map(\.firm).sorted()
            print("    \(subject) knows \(Int(100 * skill)) %: \(questions[20]) questions (\(questions[0]) to \(questions[39])), found \(firm.map { Int(100 * $0) }[20]) % (\(Int(100 * firm[4])) to \(Int(100 * firm[35])))")
            let mean = firm.reduce(0, +) / 40
            expect("\(subject) \(skill): found, in few questions", mean <= skill + 0.18 && mean >= skill * 0.65 - 0.05 && questions[39] <= (subject.isPlayed ? 14 : 90))
            if skill == 0 { expect("\(subject): who begins is not asked much that is too hard", questions[35] <= (subject == .notes ? 28 : subject == .byEar ? 10 : 6)) }
        }
    }
    // Technique: how fast a scale, an arpeggio, chords and octaves go.
    for able in [60.0, 120, 240, 480] {
        let course = Course(.technique, Settings(), root.appending(path: "speed-\(able)"))
        var plays = 0
        course.begin()
        while course.isPlacing, plays < 60 {
            let (group, _) = Drill.split(course.next())!
            plays += 1
            course.placed(drill: group, course.placingSpeed(group) <= able * Course.ease(group) * .random(in: 0.95...1.05) ? 0.98 : 0.8)
        }
        let found = course.speed("major:run")
        expect("a player of \(Int(able)) notes a minute: \(Int(found)) found in \(plays) exercises", found >= 0.68 * able && found <= 1.06 * able && plays <= 30 && !course.awaitsPlacement)
    }
    // What was passed comes back on other days, a few at a time, and is known only when it was right on two of them.
    let course = run(.chords, 0.4, "after").course, firm = course.path.filter(course.isFirm)
    expect("nothing is known yet", course.items(.known).isEmpty && !firm.isEmpty)
    let first = firm.filter { course[$0].due == day + 1 }.count
    expect("at most 20 a day come back", first == min(20, firm.count))
    var known: [Int] = [], back = 0
    for _ in 0..<2 {
        day += 1
        for _ in 0..<200 {
            let item = course.next()
            if firm.contains(item) { back += 1 }
            course.answer(chord: item, right: true, seconds: 2)
        }
        known.append(firm.filter { course[$0].stage == .known }.count)
    }
    expect("one right answer is not enough, on the second day they are known: \(known) after 200 questions each, \(back) of them such", known[0] == 0 && known[1] >= 15)
    // Sight reading by level: ten per cent less right for each level above one's own.
    for own in [1.5, 3, 5, 8] {
        var found: [Double] = [], count: [Int] = [], begun: Set<Int> = [], jumps = 0, rose = 0
        for turn in 0..<40 {
            let course = Course(.keys, Settings(), root.appending(path: "keys-\(own)-\(turn)"))
            course.begin()
            var played = 0, most = 0, well: Set<String> = []
            while course.isPlacing, played < 50 {
                played += 1
                let item = course.next(), signs = abs(Course.key(item)!.key.sharps)
                if played == 1 { begun.insert(signs) }
                if signs > 2 * well.count { jumps += 1 }
                most = max(most, signs)
                let first = course.firstLevel, level = first ?? min(10, max(1, course.level("Classical") + .random(in: -0.5...0.5))), share = min(1, max(0.1, 0.85 - 0.1 * (level - own) + .random(in: -0.06...0.06)))
                if first != nil { course.played(first: level, item, share: share) } else { course.played(extract: "\(played)", style: "Classical", level: level, item, share: share, staves: [share, share], alone: false) }
                if share >= 0.8 { well.insert(item) }
            }
            found.append(course.level("Classical")); count.append(played); rose += most
        }
        found.sort(); count.sort()
        print("    reads level \(own): \(count[20]) exercises (\(count[0]) to \(count[39])), found \(found[4]) to \(found[35])")
        expect("begins without signs, two more after each that went well; \(Double(rose) / 40) signs at the most", begun == [0] && jumps == 0)
        expect("level \(own)", abs(found[20] - own) <= 0.5 && count[39] <= 10)
    }
}

/// The user, 2026-12-26 21:49: "there's no point in wasting time on learning basic chord notation if someone already knows how to read it and just
/// needs to work on their half-diminished sevenths or something". A player who knows all but one kind: how long the check-up takes, and what
/// of the rest it finds.
@MainActor func oneGap() {
    func kind(_ course: Course, _ item: String) -> String {
        switch course.subject {
        case .chords: String(item.drop { $0 != ":" })
        case .notes: Quiz.kind(item)?.rawValue ?? (Int(item) == nil ? "x" : ["1", "3", "6", "8", "10"].contains("\(Int(item)! % 12)") ? "black keys" : "white keys")
        case .transposing: course.kind(of: item)
        default: course.part(of: item)
        }
    }
    for subject in [Subject.notes, .chords, .theory, .harmony, .leads, .transposing, .rhythm, .solo] {
        let first = Course(subject, Settings(), root.appending(path: "gap-\(subject)")), counts = Dictionary(grouping: first.path) { kind(first, $0) }.mapValues(\.count)
        let kinds = subject == .chords ? [":m7♭5", ":dim", ":7♯9"].filter { counts[$0] != nil } : subject == .notes ? counts.keys.filter { $0 != "white keys" }.sorted() : counts.keys.sorted()
        var rows: [(kind: String, questions: Int, rest: Double, days: Int)] = []
        for gap in kinds {
            var all: [(Int, Double, Int)] = []
            for turn in 0..<9 {
                let course = Course(subject, Settings(), root.appending(path: "gap-\(subject)-\(gap)-\(turn)"))
                var day = 100, questions = 0, previous: [Int] = [], asked = 0, found = 0.0
                course.today = { day }
                course.begin()
                let own = course.path.filter { kind(course, $0) == gap }
                func isFound() -> Bool { Double(own.filter(course.isFirm).count) <= 0.1 * Double(own.count) }
                // The check-up, then so much of the training on each day until the gap is found.
                while course.isPlacing || !isFound() && day < 110 {
                    if course.isPlacing { questions += 1 } else {
                        if asked == 0 { found = Double(course.path.filter { kind(course, $0) != gap }.filter(course.isFirm).count) }
                        if asked % (subject.isPlayed ? 6 : 20) == 0 { day += 1 }
                        asked += 1
                    }
                    questions += 1
                    if subject == .notes {
                        let own = course.next(not: previous.last.map { "\($0)" })
                        guard Quiz.kind(own) == nil else { hear(course, own, kind(course, own) != gap); continue }
                        let row = course.question(own, after: previous), question = row.notes, knows = gap == "x" ? question.count == 1 : gap != "black keys" || question.allSatisfy { ![1, 3, 6, 8, 10].contains($0 % 12) }
                        course.answer(row, knows ? question : question.map { $0 + 1 }, isRight: knows, seconds: 1)
                        previous = question
                        continue
                    }
                    let item = course.next(), knows = kind(course, item) != gap
                    switch subject {
                    case .chords: course.answer(chord: item, right: knows, seconds: 2)
                    case .theory: hear(course, item, knows)
                    case .rhythm: course.played(rhythm: item, share: knows ? 0.95 : 0.5, staves: [1, 1], alone: false)
                    default: course.played(harmony: item, share: knows ? 0.95 : 0.4)
                    }
                }
                let rest = course.path.filter { kind(course, $0) != gap }
                if asked == 0 { found = Double(rest.filter(course.isFirm).count) }
                all.append((questions, found / Double(rest.count), day - 100))
            }
            rows.append((gap, all.map(\.0).sorted()[4], all.map(\.1).sorted()[4], all.map(\.2).sorted()[4]))
        }
        let asked = rows.map(\.questions).sorted(), rest = rows.map(\.rest).sorted(), days = rows.map(\.days).sorted()
        print("    \(subject), all but one kind: \(asked[asked.count / 2]) questions (at the most \(asked.last!)); of the rest \(Int(100 * rest[rest.count / 2])) % found (at the least \(Int(100 * rest[0])) %: \(rows.min { $0.rest < $1.rest }!.kind)); the gap found \(days.filter { $0 == 0 }.count) times of \(days.count) at once, else \(days.last!) days later at the latest")
        expect("\(subject): all but one kind is found in few questions", rest[0] >= 0.65 && rest[rest.count / 2] >= 0.95 && days.last! <= (subject == .rhythm ? 10 : 4))
    }
}

@MainActor func gaps() throws {
    let folder = root.appending(path: "map"), notes = NoteLog(folder.appending(path: "notes")), now = Date.practice
    _ = now
    // Two exercises by hand: what makes each note hard.
    let c = MusicKey(rawValue: 7), e = MusicKey(rawValue: 7 + 4)
    let marks = Ability.reading([(0, 60, 0), (0, 36, 1), (240, 64, 0), (480, 84, 0), (600, 61, 0), (1120, 72, 0), (1120, 76, 0)], in: c)
    expect("middle C", marks[0] == ["r", "r.signs.0", "r.right"])
    expect("below the left staff", marks[1] == ["r", "r.signs.0", "r.left", "r.ledger.1.down"])
    expect("above the staff, a leap", marks[3].isSuperset(of: ["r.ledger.0.up", "r.leap"]))
    expect("sixteenth, accidental: \(marks[4].sorted())", marks[4].isSuperset(of: ["r.sixteenths", "r.accidentals", "r.leap"]))
    expect("triplet, two notes, off the beat", marks[5].isSuperset(of: ["r.triplets", "r.two", "r.offbeat"]) && marks[6].contains("r.two"))
    expect("four sharps", Ability.reading([(0, 61, 0)], in: e)[0] == ["r", "r.sharps.4", "r.right"])
    // As many hits as the share says, evenly, so that chance plays no part.
    var sums: [String: Double] = [:]
    func hit(_ name: String, _ share: Double) -> Bool {
        let sum = sums[name, default: 0.5] + share
        sums[name] = sum >= 1 ? sum - 1 : sum
        return sum >= 1
    }
    // Days of practice: the left hand below its staff is bad, tritones are, and minor seventh chords; hemiolas are not, nor is anything else.
    func write(_ day: Int, low: Double, tritone: Double, seventh: Double) throws {
        var lines: [Data] = []
        let encoder = JSONEncoder(), at = now.addingTimeInterval(Double(-day) * 86400)
        for number in 0..<12 {
            let key = MusicKey(rawValue: [7, 9, 4, 11, 22][number % 5]), scale = [0, 2, 4, 5, 7, 9, 11, 12, 14].map { ($0 + 0) }
            var out: [[Int]] = []
            for beat in 0..<16 {
                for staff in 0...1 {
                    let base = staff == 0 ? 60 + scale[beat % 7] : beat % 4 == 0 ? 36 : 48 + scale[beat % 5]
                    let share = staff == 1 && beat % 4 == 0 ? low : 0.9
                    out.append([beat * 480, base, staff, hit("\(share)", share) ? 2 : 0, 10, 400, 60])
                }
            }
            lines.append(try encoder.encode(NoteLog.Exercise(at: at.timeIntervalSince1970, kind: "reading", exercise: "2-\(number)", key: key.rawValue, tempo: 60, beat: 60, hand: nil, share: 0.9, notes: out, wrong: [], automatic: true)))
        }
        for number in 0..<60 {
            let first = 60 + number % 12, step = [1, 2, 3, 4, 5, 6, 7][number % 7], right = hit("\(step)", step == 6 ? tritone : 0.92)
            lines.append(try encoder.encode(NoteLog.Answer(at: at.timeIntervalSince1970, kind: "ear", notes: [first, first + step], played: [first, first + step + (right ? 0 : 1)], velocities: [], right: right, seconds: 1, automatic: true)))
            let type = [ChordType.major, .minor, ChordType(rawValue: "m7") ?? .minor, ChordType(rawValue: "7") ?? .major][(number + number / 12) % 4], own = hit("c\(type)", type.rawValue == "m7" ? seventh : 0.9)
            let chord = Chord(root: number % 12, type: type)
            lines.append(try encoder.encode(NoteLog.Answer(at: at.timeIntervalSince1970, kind: "chord", chord: chord.id, symbol: chord.symbol, played: [], velocities: [], right: own, seconds: 1, automatic: true)))
        }
        for number in 0..<10 {
            let hits = (0..<32).map { [$0 * 240, 60, $0 % 2, hit("h", 0.88) ? 2 : 0, 5, 100, 60] }
            lines.append(try encoder.encode(NoteLog.Exercise(at: at.timeIntervalSince1970, kind: "rhythm", exercise: number % 2 == 0 ? "3v2:0" : "eighths:1", key: 7, tempo: 60, beat: 60, hand: nil, share: 0.9, notes: hits, wrong: [], automatic: true)))
            lines.append(try encoder.encode(NoteLog.Exercise(at: at.timeIntervalSince1970, kind: "technique", exercise: number % 2 == 0 ? "major:run:2" : "major:octaves:2", key: 7 + number % 8, tempo: 60, beat: 60, hand: nil, share: 0.9, notes: hits, wrong: [], automatic: true)))
        }
        let file = folder.appending(path: "notes/\(Statistics.name(at)).jsonl")
        try FileManager.default.createDirectory(at: folder.appending(path: "notes"), withIntermediateDirectories: true)
        try Data(lines.joined(separator: Data("\n".utf8))).write(to: file)
    }
    for day in 1...10 { try write(day, low: 0.6, tritone: 0.55, seventh: 0.55) }
    let map = SkillMap(folder), began = Date.now
    map.refreshNow()
    print("    10 days read in \(Int(1000 * Date.now.timeIntervalSince(began))) ms")
    let found = map.report.gaps
    for gap in found { print("    \(gap.text)") }
    expect("the three gaps are found", Set(found.map(\.id)).isSuperset(of: ["r.ledger.1.down", "e.up.6", "c.kind.m7"]))
    // They are also leaps, left-hand notes, and on some roots: that is not named beside them.
    expect("and at most one other", found.count <= 4)
    expect("all have names", map.report.lines.allSatisfy { !$0.ability.name.contains(".") && !$0.ability.name.isEmpty })
    for line in map.report.lines.prefix(4) { print("    \(line.ability.name): \(SkillReport.percent(line.share)) ± \(Int(100 * line.margin)), \(line.count), \(line.away) days ago") }
    expect("lines: \(map.report.lines.count)", map.report.lines.count > 40 && map.report.lines.allSatisfy { $0.away == 1 })
    expect("items that train them", Ability(id: "c.kind.m7").trains("2:m7") && !Ability(id: "c.kind.m7").trains("2:7") && Ability(id: "h.ratio.3v2").trains("3v2:0") && Ability(id: "t.form.octaves").trains("major:octaves:7") && Ability(id: "r.sharps.4").trains("2:11"))
    // Older weeks were good, the last one is bad: it is said that it fell.
    for day in 11...27 { try write(day, low: 0.9, tritone: 0.55, seventh: 0.9) }
    map.refreshNow()
    let fallen = map.report.moved.map(\.ability.id)
    expect("what fell: \(fallen)", fallen.contains("r.ledger.1.down") && fallen.contains("c.kind.m7") && !fallen.contains("e.up.6"))
    for day in 28...41 { try write(day, low: 0.9, tritone: 0.55, seventh: 0.9) }
    map.refreshNow()
    expect("what is stuck: \(map.report.stuck.map(\.ability.id))", map.report.stuck.map(\.ability.id) == ["e.up.6"])
    let statistics = Statistics(folder.appending(path: "statistics"))
    for (subject, day) in [(Subject.keys, 1), (.notes, 2), (.technique, 9)] {
        statistics.begin(subject, now: now.addingTimeInterval(Double(-day) * 86400))
        for second in 0..<20 { statistics.practise(subject, now: now.addingTimeInterval(Double(-day) * 86400 + Double(second * 5))) }
        statistics.rest(now: now.addingTimeInterval(Double(-day) * 86400 + 100))
    }
    let notices = map.notices(statistics, Set(Subject.allCases))
    for notice in notices { print("    \(notice.subject.title): \(notice.text)") }
    expect("three notices", notices.count == 3)
    let quiet = SkillMap(root.appending(path: "nothing"))
    quiet.refreshNow()
    let away = quiet.notices(statistics, Set(Subject.allCases))
    expect("not played for long: \(away.map(\.text))", away.map(\.subject) == [.technique])
    expect("no record, no gaps", quiet.report.gaps.isEmpty && quiet.report.lines.isEmpty)
    // Read again only what grew.
    let again = SkillMap(folder), start = Date.now
    again.refreshNow()
    print("    read again in \(Int(1000 * Date.now.timeIntervalSince(start))) ms")
}
/// The user, 2026-12-26 18:57: "the point of the app is to identify the weakest areas". Which area of Technique begins first is what its check-up found to be the
/// weakest one; and a check-up that asked only a part of it comes once more for the rest.
@MainActor func weakestFirst() throws {
    let before = Speeds.shared, folder = root.appending(path: "weakest")
    /// Plays the check-up: how many of the leaps are clean, and how much slower chords are than all else.
    func play(_ course: Course, leaps: Int, chords: Double) -> [String] {
        var asked: [String] = []
        course.begin()
        while course.isPlacing, asked.count < 80 {
            let group = Drill.split(course.next())!.group, drill = Drill(group)!
            asked.append(group)
            let isClean = drill.form == .reach ? course.leaps.firstIndex(of: group)! < leaps : course.placingSpeed(group) <= 300 * Course.ease(group) * (drill.family == .chords ? chords : 1)
            course.placed(drill: group, isClean ? 0.98 : 0.8)
        }
        return asked
    }
    func new(_ course: Course) -> [String] { course.areas(new: 1, most: 2).filter(\.isNew).map(\.area.part) }
    for (name, leaps, chords, first) in [("no leap", 0, 1, "Leaps"), ("the first six leaps", 6, 1, "Leaps"), ("all leaps, slow chords", 1000, 0.4, "Chords"), ("no leap, slow chords", 0, 0.4, "Leaps")] {
        Speeds.shared = Speeds(isKept: false)
        let course = Course(.technique, Settings(), folder.appending(path: name))
        _ = play(course, leaps: leaps, chords: chords)
        let all = course.parts.filter { $0 != Area.dynamics }.map { "\($0) \(Int((100 * course.strength($0)).rounded())) %" }
        expect("\(name): \(first) first (\(all.joined(separator: ", ")))", new(course) == [Area.dynamics] || new(course) == [first])
        // The loudness is an area of its own, of which nothing is known.
        course.adopt({ var own = Settings(); own.practiceWithoutAreas = ["technique." + Area.dynamics]; return own }())
        expect("\(name), without the loudness: \(new(course))", new(course) == [first])
    }
    // Saved by older versions: what they asked, and what comes now.
    for (name, levels, ladder, speeds, leaps) in [("version 19", ["major:p1353": 111.0, "fifties:walking": 44], nil as Int?, true, true), ("version 25", ["major:run": 200, "M:run": 180, "M:solid": 60, "major:octaves": 90], nil, false, true),
                                                  ("version 19, then the leaps in 26", ["major:p1353": 111], 4, true, false), ("version 26", ["major:run": 200, "M:run": 180, "M:solid": 60, "major:octaves": 90], 4, false, false)] {
        Speeds.shared = Speeds(isKept: false)
        let own = folder.appending(path: name)
        try FileManager.default.createDirectory(at: own, withIntermediateDirectories: true)
        var saved: [String: Any] = ["items": [String: Any](), "asked": 1, "isPlaced": true, "version": 2, "times": [Double](), "seen": [String](), "levels": levels]
        saved["ladder"] = ladder
        try JSONSerialization.data(withJSONObject: saved).write(to: own.appending(path: "technique.json"))
        let course = Course(.technique, Settings(), own), awaits = course.awaitsPlacement, asked = awaits ? play(course, leaps: 3, chords: 1) : []
        let isLeap = asked.map { Drill($0)?.form == .reach }
        expect("\(name): asks \(isLeap.filter { !$0 }.count) for the speeds, \(isLeap.filter { $0 }.count) leaps", isLeap.contains(false) == speeds && isLeap.contains(true) == leaps && !course.awaitsPlacement)
        if speeds { expect("\(name): the speed is found, \(Int(course.speed("major:run")))", (200...310).contains(course.speed("major:run"))) }
    }
    Speeds.shared = before
}

/// What goes wrong in music, a figure, a ratio and a kind of chord, comes first in the training that helps.
@MainActor func stumbles() throws {
    let folder = root.appending(path: "stumbles"), before = SkillMap.shared
    func course(_ subject: Subject) -> Course {
        let own = Course(subject, Settings(), root.appending(path: "stumbles/course"))
        own.today = { 100 }
        own.leaveCheckUp()
        return own
    }
    func first(_ courses: [Course]) -> [String] { Practice.needs(Dictionary(uniqueKeysWithValues: courses.map { ($0.subject, $0) })).prefix(4).map { "\($0.title): \($0.reason)" } }
    SkillMap.shared = SkillMap(folder)
    print("    before: \(first([course(.technique), course(.rhythm), course(.chords)]))")
    try FileManager.default.createDirectory(at: folder.appending(path: "notes"), withIntermediateDirectories: true)
    for day in 1...4 {
        let at = Date.now.addingTimeInterval(Double(-day) * 86400).timeIntervalSince1970
        let lines = try (0..<10).flatMap { number -> [Data] in
            func line(_ kind: String, _ name: String, _ figures: [String: [Double]]) throws -> Data {
                try JSONEncoder().encode(NoteLog.Exercise(at: at, kind: kind, exercise: name, key: 7, tempo: 60, beat: 60, hand: nil, share: 0.9, notes: [[0, 60, 0, 2, 10, 400, 60]], wrong: [], figures: figures, automatic: true))
            }
            return [try line("reading", "x-\(number)", ["": [0.93, 60], "t.major:run": [0.9, 30], "t.major:octaves": [0.55, 14], "h.3v2": [0.5, 12]]), try line("lead", "left:notes:x-\(number)", ["c.m7": [0.92, 30], "c.m7♭5": [0.5, 12]])]
        }
        try Data(lines.joined(separator: Data("\n".utf8))).write(to: folder.appending(path: "notes/\(Statistics.name(Date(timeIntervalSince1970: at))).jsonl"))
    }
    SkillMap.shared.refreshNow()
    let found = SkillMap.shared.report.gaps
    for gap in found { print("    \(gap.text)") }
    expect("what goes wrong in music is found", Set(found.map(\.id)) == ["f.t.major:octaves", "f.h.3v2", "f.c.m7♭5"])
    let technique = course(.technique), rhythm = course(.rhythm), chords = course(.chords)
    let list = first([technique, rhythm, chords])
    print("    after: \(list)")
    expect("and named as the reason, before the others", list.filter { $0.contains("Goes wrong in music") }.count == 3)
    technique.focus(on: Drill("major:octaves")!.family.rawValue)
    if case .climb(let own, _)? = technique.nextTurn(Push()) { expect("the figure is what is played: \(own.group)", own.group == "major:octaves") } else { expect("the figure is what is played", false) }
    expect("the kind of chord is the next new one: \(chords.upcoming ?? "none")", chords.upcoming?.hasSuffix(":m7♭5") == true)
    SkillMap.shared = before
}

/// A check-up asked for again: what the one before took as learned and this one finds unknown is to be learned, and what is known stays.
@MainActor func again() {
    for ends in [true, false] {
        let course = Course(.notes, Settings(), root.appending(path: "again-\(ends)"))
        course.begin()
        while course.isPlacing { hear(course, course.next(), true, seconds: 1) }
        let before = course.path.filter(course.isFirm).count
        course.startCheckUp()
        for _ in 0..<(ends ? 50 : 1) where course.isPlacing { hear(course, course.next(), false, seconds: 3) }
        if course.isPlacing { course.leaveCheckUp() }
        let after = course.path.filter(course.isFirm).count
        expect("a check-up again, \(ends ? "nothing right" : "left at once"): \(before) taken as learned before, \(after) after", before > 200 && (ends ? after == 0 : after == before))
    }
}

MainActor.assumeIsolated {
    if CommandLine.arguments.count < 3 { again() }
 if CommandLine.arguments.count > 2 { oneGap() } else { leftCheckUps(); checkUps(); oneGap(); try! weakestFirst() }; if CommandLine.arguments.count > 2 { exit(0) }; try! gaps(); try! stumbles() }
print(bad == 0 ? "all checks passed" : "\(bad) checks failed")
exit(bad == 0 ? 0 : 1)
