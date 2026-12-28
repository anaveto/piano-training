// Runs the automatic mode (Course.swift) with made-up answers and checks its rules; no app needed.
//   swiftc -swift-version 5 -o check-course check-course.swift(as main.swift) ../PianoTraining/{Rhythm,RhythmWriter,Course,SkillMap,Placement,Pieces,Repertoire,Books,ContentsPage,Taste,LevelGuess,OwnLevels,PieceLookup,SheetEdit,SheetRepair,Sheet,SheetSigns,Signs,SheetPlayed,SheetNotation,TechniqueNotation,Engraver,Passage,Swing,Expression,Library,Fit,Statistics,Notices,NoteLog,OwnVerdict,Music,Evenness,Push,Kept,Day,Shade,Bank,ChordTypes,ChordOrder,Technique,Leaps,FirstSteps,TechniqueForms,Harmony,OwnChords,Accompaniment,Voicing,Quiz,Theory,TheoryOrder,KeyOrder,Examples,Harmonising,Solo,Lead,Transposing,RhythmPieces,RhythmOrder,Areas,Practice,Ticks,Scale,Together,WorkTime,Returning,EarRows,SongExamples,SignExamples,Learning,SongOrder,Song,Sparing,SoloSong,Ideas,SameTune,Shift,Recall,PieceExamples,Performing,Finding,Slips,OwnPlaying,Figures,Styles,Others,Climbing,FigureOrder,Finds,Stumbles,Fingers,Fingering,FingerOrder,Wall,FingerPassages}.swift; check-course EMPTY_FOLDER
import Foundation
import os

let log = Logger(OSLog.disabled)
// Without check-ups (tools/check-skills.swift has them).
UserDefaults.standard.register(defaults: ["checkUp": false])
var bad = 0
func expect(_ name: String, _ ok: Bool) { print(ok ? "ok  " : "BAD ", name); if !ok { bad += 1 } }
@MainActor func go() {
    Returning.shared = Returning(isKept: false)
    let root = URL(fileURLWithPath: CommandLine.arguments[1])
    var day = 100, number = 0
    func course(_ subject: Subject, _ settings: Settings = Settings()) -> Course {
        number += 1
        let course = Course(subject, settings, root.appending(path: "\(number)"))
        course.today = { day }
        return course
    }
    // The paths.
    let notes = course(.notes), chords = course(.chords), keys = course(.keys)
    let ofNotes = notes.path.filter { Quiz.kind($0) == nil }
    expect("notes begin with C and E, between them higher or lower, all of a path once", notes.learning == ["60", "side:12", "64"] && Array(ofNotes.prefix(3)) == ["60", "64", "67"] && [notes, chords, keys].allSatisfy { Set($0.path).count == $0.path.count })
    expect("ear: C4 to G4 on the white keys, rows of two and three, the octave, its black keys, then those around it by use, pairs after half of them", ofNotes.filter { !$0.hasPrefix("r:") }.count == 76 && ofNotes.prefix(16) == ["60", "64", "67", "65", "62", "x2", "x3", "69", "72", "71", "x4", "70", "66", "68", "63", "61"]
           && ofNotes.compactMap { Int($0) }.dropFirst(13).elementsEqual([55, 57, 74, 58, 59, 50, 53, 52, 48, 76, 56, 51, 54, 73, 79, 77, 75, 81, 78, 49, 80, 83, 82])
           && ofNotes.firstIndex(of: "54")! < ofNotes.firstIndex(of: "p:third:2")! && ofNotes.firstIndex(of: "p:mixed:4")! < ofNotes.firstIndex(of: "73")! && ofNotes.firstIndex(of: "x8") == 75)
    expect("\(FrequentChord.all.count) chords from G and C on", chords.path.count == FrequentChord.all.count && chords.path.contains("0:|4") && chords.learning.map(chords.name) == ["G", "C"])
    expect("150 keys and grades", keys.path.count == 150)
    print("      ", keys.path.prefix(22).map(keys.name).joined(separator: " | "))
    let level = { (item: String) in Course.key(item)!.key.place + 3 * Double(Course.grades.firstIndex(of: Course.key(item)!.grade)!) }
    expect("frequent keys and easy grades first, major and minor in one order, C, Am, G, F, D, E♭: \(keys.path.prefix(6))", Array(keys.path.prefix(6)) == ["2:7", "2:22", "2:8", "2:6", "2:9", "2:4"] && zip(keys.path, keys.path.dropFirst()).allSatisfy { level($0) <= level($1) })

    // One item through its stages. `others`: so many questions to other chords.
    let one = course(.chords), g = "7:", c = "0:"
    func others(_ count: Int) { for _ in 0..<count { one.answer(chord: "none", right: true, seconds: 1) } }
    one.answer(chord: g, right: true, seconds: 1)
    expect("one right answer: one step of seven, not known", one[g].stage == .learning && one[g].steps == 1 && one.needed == 7)
    one.answer(chord: g, right: true, seconds: 1)
    expect("again at once: no step", one[g].steps == 1)
    var away: [Int] = []
    while one[g].steps < 6 {
        let before = one[g].steps; var count = 0
        while one[g].steps == before { others(1); count += 1; if count >= 2 { one.answer(chord: g, right: true, seconds: 1); if one[g].steps == before { count += 1 } } }
        away.append(count)
    }
    expect("the next ones each farther away: \(away)", away.count == 5 && zip(away, away.dropFirst()).allSatisfy { $0 < $1 } && away[4] >= 32)
    others(200); one.answer(chord: g, right: true, seconds: 1)
    expect("the last one not on the same day", one[g].stage == .learning && one[g].steps == 6 && one[g].due == 101)
    day += 1; one.answer(chord: g, right: true, seconds: 1)
    expect("on the next day: known", one[g].stage == .known && one[g].due == day + 2)
    one.answer(chord: g, right: true, seconds: 1)
    expect("answered again on the same day: due as before", one[g].due == day + 2 && one[g].gap == 2)
    var gaps: [Int] = []
    for _ in 0..<6 { day = one[g].due; one.answer(chord: g, right: true, seconds: 1); gaps.append(one[g].due - day) }
    expect("comes back after 4, 8, 16, 32, 64 days, without end: \(gaps)", gaps == [4, 8, 16, 32, 64, 128])
    day = one[g].due + 32; one.answer(chord: g, right: true, seconds: 1)
    expect("right 32 days late after 128: half of the 32 counts, twice 144 days", one[g].due - day == 288)
    day = one[g].due; one.answer(chord: g, right: true, seconds: 100)
    expect("slow: again the next day, still known", one[g].due == day + 1 && one[g].stage == .known)
    one.answer(chord: g, right: false, seconds: 1)
    expect("one miss: learned again from the start", one[g].stage == .learning && one[g].steps == 0)
    for _ in 0..<3 { others(20); one.answer(chord: c, right: true, seconds: 1) }
    let steps = one[c].steps; one.answer(chord: c, right: false, seconds: 1)
    expect("a miss on the way: from the start, too", steps == 3 && one[c].steps == 0 && one[c].stage == .learning)
    others(20); one.answer(chord: c, right: true, seconds: 1); others(20); one.answer(chord: c, right: true, seconds: 100)
    expect("slow on the way: no step, no miss", one[c].steps == 1)
    let missed = course(.chords); var waits: [Int] = []
    for _ in 0..<60 {
        for _ in 0..<20 { missed.answer(chord: missed.next(), right: true, seconds: 1) }
        let wrong = missed.next(); missed.answer(chord: wrong, right: false, seconds: 1)
        var until = 0
        while case let item = missed.next(), item != wrong, until < 30 { until += 1; missed.answer(chord: item, right: true, seconds: 1) }
        missed.answer(chord: wrong, right: true, seconds: 1); waits.append(until)
    }
    waits.sort()
    expect("a missed one is back after \(waits[0]) to \(waits[59]) others, mostly \(waits[30])", waits[0] >= 1 && waits[30] <= 4 && waits[53] <= 7 && waits[59] <= 14)
    one.flush()
    let restarted = Course(.chords, Settings(), root.appending(path: "4")); restarted.today = { day }
    expect("the same after a restart", restarted[g] == one[g] && restarted[c] == one[c] && restarted.learning == one.learning)

    // A file of the version before, where one right answer was enough.
    let old = root.appending(path: "old"); try! FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
    try! Data(#"{"items":{"7:":{"stage":"known","streak":1,"missed":false,"slip":false,"gap":1,"due":101,"since":0,"shown":true}},"asked":3,"times":[1],"seen":[]}"#.utf8).write(to: old.appending(path: "chords.json"))
    let former = Course(.chords, Settings(), old)
    expect("what one answer made known is not known any more", former[g].stage == .learning && former[g].steps == 0)

    // A file of the twelfth version, which had `slip` and no `misses`: everything stays.
    try! Data(#"{"version":2,"items":{"7:":{"stage":"learning","steps":4,"when":9,"slip":false,"gap":0,"due":0,"since":1,"shown":true},"0:":{"stage":"known","steps":7,"when":0,"slip":true,"gap":4,"due":104,"since":0,"shown":true}},"asked":30,"times":[1,2],"seen":["2-7"]}"#.utf8).write(to: old.appending(path: "chords.json"))
    let twelfth = Course(.chords, Settings(), old)
    expect("the twelfth version's file is read as it stands", twelfth[g].steps == 4 && twelfth[g].when == 9 && twelfth[g].shown && twelfth[c].stage == .known && twelfth[c].gap == 4 && twelfth[c].due == 104 && twelfth.isSeen("2-7"))

    // The last step waits for the next day and for nothing else.
    let soon = course(.chords)
    while soon[g].steps < 6 { soon.answer(chord: "none", right: true, seconds: 1); soon.answer(chord: g, right: true, seconds: 1) }
    soon.answer(chord: "none", right: true, seconds: 1); soon.answer(chord: g, right: true, seconds: 1)
    let sameDay = soon[g].stage
    day += 1; soon.answer(chord: "none", right: true, seconds: 1); soon.answer(chord: g, right: true, seconds: 1)
    expect("known with the first right answer of the next day", sameDay == .learning && soon[g].stage == .known)

    // The user's own rule, each number of it.
    let settings = Settings()
    func set(_ change: (inout Settings) -> Void) -> Settings { var settings = Settings(); change(&settings); return settings }
    /// Right answers, each at its time, until it is known; the other questions between them.
    func climb(_ course: Course) -> [Int] {
        var between: [Int] = []
        course.answer(chord: g, right: true, seconds: 1)
        while course[g].stage != .known, between.count < 30 {
            let before = course[g].steps; var count = 0
            while course[g].steps == before, course[g].stage != .known, count < 2000 {
                course.answer(chord: g, right: true, seconds: 1)
                if course[g].steps == before, course[g].stage != .known { course.answer(chord: "none", right: true, seconds: 1); count += 2 }
            }
            between.append(count)
        }
        return between
    }
    let three = climb(course(.chords, set { $0.chordRule.known = 3; $0.chordRule.nextDay = false; $0.chordRule.distance = 5; $0.chordRule.growth = 3 }))
    expect("3 in a row, 5 between, then 3 times as many, all on one day: \(three)", three.count == 2 && three[0] >= 2 && three[1] > three[0])
    let single = course(.chords, set { $0.chordRule.known = 1 })
    single.answer(chord: g, right: true, seconds: 1)
    let atOnce = single[g].stage
    single.answer(chord: g, right: false, seconds: 1); for _ in 0..<4 { single.answer(chord: "none", right: true, seconds: 1) }; single.answer(chord: g, right: true, seconds: 1)
    expect("1: known at once, and again after a miss", atOnce == .known && single[g].stage == .known)
    let back = course(.chords, set { $0.chordRule.loss = 1; $0.chordRule.distance = 0; $0.chordRule.nextDay = false; $0.chordRule.slips = 2; $0.chordRule.days = 5; $0.chordRule.dayGrowth = 3 })
    for _ in 0..<4 { back.answer(chord: g, right: true, seconds: 1) }
    back.answer(chord: g, right: false, seconds: 1)
    expect("a miss takes back one step", back[g].steps == 3)
    for _ in 0..<4 { back.answer(chord: g, right: true, seconds: 1) }
    let since = day, due = back[g].due
    expect("known: back after 5 days", back[g].stage == .known && due == since + 5)
    day = due; back.answer(chord: g, right: true, seconds: 1)
    let second = back[g].due - day; day = back[g].due; back.answer(chord: g, right: true, seconds: 1)
    expect("then after 15 and 45: \(second), \(back[g].due - day)", second == 15 && back[g].due == day + 45)
    back.answer(chord: g, right: false, seconds: 1)
    let still = back[g].stage; back.answer(chord: g, right: false, seconds: 1)
    expect("two misses in a row until it is learned again", still == .known && back[g].stage == .learning && back[g].steps == 6)
    let calm = course(.chords, set { $0.chordRule.judgeSlow = false }), strict = course(.chords, set { $0.chordRule.slow = 1; $0.chordRule.quick = 0.5 })
    for it in [calm, strict] { for _ in 0..<12 { it.answer(chord: c, right: true, seconds: 1) }; it.answer(chord: g, right: true, seconds: 1.5) }
    expect("slow: never, or from 1 times the usual time", calm[g].steps == 1 && calm.limit(g) == nil && strict[g].steps == 0 && strict.limit(g) == 1)
    let wide = course(.chords, set { $0.chordRule.start = 6; $0.chordRule.few = 5; $0.chordRule.firm = 1 })
    let first = wide.learning.count; wide.answer(chord: g, right: true, seconds: 1); wide.answer(chord: c, right: true, seconds: 1)
    expect("6 at the start, the next one when fewer than 5 are drilled", first == 6 && wide.learning.count == 7)
    for (fresh, least, most) in [(0, 0.0, 0.45), (100, 0.9, 1.0)] {
        let it = course(.chords, set { $0.chordRule.fresh = fresh; $0.chordRule.known = 1; $0.chordRule.start = 20; $0.chordRule.few = 1 })
        for item in it.path.prefix(15) { it.answer(chord: item, right: true, seconds: 1) }
        var old = 0
        for _ in 0..<200 { let item = it.next(); if it[item].stage == .known { old += 1 }; it.answer(chord: item, right: true, seconds: 1) }
        expect("\(fresh) % to known ones: \(old / 2) %", Double(old) / 200 >= least && Double(old) / 200 <= most)
    }
    let few = course(.chords, set { $0.autoFrequent = 10 }), own = course(.chords, set { $0.autoChosen = true; $0.roots = [0, 9]; $0.chords = [ChordType.allCases[0]] })
    let plain = course(.chords, set { $0.autoChosen = true; $0.roots = [0, 9]; $0.chords = [.major]; $0.inversions = false; $0.otherBass = false })
    expect("the 10 most frequent chords; only chosen ones: \(own.path)", few.path.count == 10 && !own.path.isEmpty && plain.path == ["0:", "9:"] && own.path.contains("0:|4") && own.path.allSatisfy { $0.hasPrefix("0:") || $0.hasPrefix("9:") })
    let none = course(.chords, set { $0.autoChosen = true; $0.chords = [] })
    expect("none chosen: all", none.path.count == FrequentChord.all.count)
    // Single notes and what is made of them; what is asked besides them stands in turns with them, and Automatic practice trains each by itself.
    func singles(_ settings: Settings = Settings()) -> Course { let own = course(.notes, settings); own.focus(on: ""); return own }
    func onlyNotes(_ own: Course) -> [String] { own.path.filter { Quiz.kind($0) == nil } }
    let low = singles(set { $0.autoLow = 36; $0.autoHigh = 59; $0.autoCount = 3 }), tiny = singles(set { $0.autoLow = 61; $0.autoHigh = 61; $0.autoCount = 1 })
    expect("C2 to B3, at most three in a row", onlyNotes(low).filter { !EarRow.isTogether($0) }.count == 26 && onlyNotes(low).prefix(7) == ["55", "57", "59", "50", "53", "x2", "x3"] && low.standing.hasPrefix("0 of 12 notes, 0 of "))
    let keyboard = onlyNotes(singles(set { $0.autoLow = 21; $0.autoHigh = 108; $0.autoCount = 20 }))
    expect("88 keys, up to 20 in a row, the far octaves after both hands; without several notes at once; one note at a time", keyboard.filter { Int($0) != nil }.count == 88 && keyboard.last == "x20" && keyboard.firstIndex(of: "84")! > keyboard.firstIndex(of: "b:33:3")!
           && onlyNotes(singles(set { $0.autoTogether = false })).count == 43 && onlyNotes(singles(set { $0.autoCount = 1 })).count == 36)
    expect("a single note", onlyNotes(tiny) == ["61"] && tiny.question(after: []).notes == [61] && tiny.room == [61])
    let blind = singles(set { $0.showNew = false })
    expect("new notes asked at once", !blind.question(after: []).isNew)
    let sight = course(.keys, set { $0.autoGrades = [4, 10]; $0.autoKeysChosen = true; $0.sightKeys = MusicKey.major; $0.gradeSigns = 7 })
    expect("grades 4 and 10, major keys, the harder one last", sight.path.count == 30 && sight.path.prefix(14).allSatisfy { $0.hasPrefix("4:") } && sight.path.last!.hasPrefix("10:"))
    let aim = course(.keys, set { ($0.practiceLow, $0.practiceHigh) = (90, 100); $0.tempoStep = 10; $0.slowest = 45; $0.weakHand = false; $0.easySteps = 4 })
    func exercise(_ share: Double, _ tempo: Int) { aim.played("2:7", "2-1", share: share, staves: [1, 0.5], alone: false, tempo: tempo, goal: 60, automatic: true) }
    exercise(0.89, 60)
    expect("target 95: 89 % is too hard, 10 slower, no hand alone", aim.tempo(60) == 50 && aim["2:7"].hand == nil)
    exercise(0.5, 50)
    expect("not under 45", aim.tempo(60) == 45)
    exercise(0.97, 45); let kept = aim.tempo(60); exercise(1, 45)
    expect("97 % keeps it, 100 % is over it", kept == 45 && aim.tempo(60) == 55)
    exercise(1, 60)
    expect("one over the target is enough", aim["2:7"].stage == .known)
    // Extracts: the level of each style goes to where the target is met, wherever it begins, and stays there.
    for (reader, target, band) in [(1.5, 80, nil), (6, 80, nil), (9, 70, nil), (4, 80, 0.8...0.9)] as [(Double, Int, ClosedRange<Double>?)] {
        let it = course(.keys, set { ($0.practiceLow, $0.practiceHigh) = (target - 5, target + 5) }); it.steer(band)
        var shares: [Double] = [], needed = 0
        for number in 0..<120 {
            let item = it.next(), style = ["Baroque", "Folk"][number % 2], level = min(10, max(1, it.level(style) + .random(in: -0.5...0.5)))
            // A level more is ten per cent less; the reader's own is where 80 % is right.
            let share = min(1, max(0, 0.8 - 0.1 * (level - reader) + .random(in: -0.08...0.08)))
            it.played(extract: "\(number)", style: style, level: level, item, share: share, staves: [share, share], alone: false)
            shares.append(share)
            let wanted = band.map { 50 * ($0.lowerBound + $0.upperBound) } ?? Double(target)
            if needed == 0, abs(it.level(style) - reader - (80 - wanted) / 10) < 0.7 { needed = number + 1 }
        }
        let mean = shares.suffix(80).reduce(0, +) / 80
        expect("reader at level \(reader), \(band == nil ? "\(target) %" : "80 to 90 %") of the notes wanted: there after \(needed) extracts, then \(Int(100 * mean)) % right",
               needed > 0 && needed <= 30 && (band?.contains(mean) ?? (abs(mean - Double(target) / 100) < 0.03)))
    }
    // Someone to whom leaps are harder than their level says, and ledger lines easier: learned from the results.
    var spreads: [Double] = []
    for fits in [false, true] {
        let it = course(.keys, set { $0.fitsLevels = fits }), leaps = 1 << Library.difficulties.firstIndex(of: "leaps")!, ledger = 1 << Library.difficulties.firstIndex(of: "ledger lines")!
        var off: [Double] = []
        it.steer(0.8...0.9)
        for number in 0..<300 {
            let item = it.next(), sharps = Course.key(item)!.key.sharps, wanted = it.level("Folk")
            var level = 0.0, marks = 0
            repeat { (level, marks) = (.random(in: 1...10), .random(in: 0..<1 << Library.difficulties.count)) } while abs(level + (it.fit?.off(marks, sharps: sharps) ?? 0) - wanted) > 0.5
            let own = level + (marks & leaps != 0 ? 1.4 : 0) - (marks & ledger != 0 ? 0.8 : 0), share = min(1, max(0, 0.85 - 0.1 * (own - 5) + .random(in: -0.08...0.08)))
            it.played(extract: "\(number)", style: "Folk", level: level, marks: marks, item, share: share, staves: [share, share], alone: false)
            if number >= 100 { off.append(own) }
        }
        let mean = off.reduce(0, +) / Double(off.count)
        spreads.append(off.map { abs($0 - mean) }.reduce(0, +) / Double(off.count))
        guard fits else { continue }
        let found = it.fit!, a = found.weights[1], b = found.weights[0], rest = found.weights.enumerated().filter { $0.offset > 1 }.map { abs($0.element) }.max()!
        // What is clean says less of how hard it was: about two thirds are found.
        expect("leaps 1.4 levels harder, ledger lines 0.8 easier, nothing else: found \((a * 10).rounded() / 10), \((b * 10).rounded() / 10), the rest at most \((rest * 10).rounded() / 10)", a > 0.7 && a < 1.8 && b < -0.3 && b > -1.2 && rest < 0.45)
        expect("a curve by day, \(it.curve.count) of them, the last at \((it.curve.last!.levels["Folk"]! * 10).rounded() / 10)", it.curve.last!.levels["Folk"] == it.level("Folk") && it.extractsRead == 300)
    }
    expect("more even by it: \((spreads[0] * 100).rounded() / 100) levels off against \((spreads[1] * 100).rounded() / 100)", spreads[1] < spreads[0])
    // Technique, the automatic mode: one exercise through its keys, then it is put away; another group next; what is at work before what is new.
    let start = day
    (Speeds.shared, Shades.shared) = (Speeds(isKept: false), Shades(isKept: false))
    Speeds.shared.today = { day }; Shades.shared.today = { day }
    let drills = course(.technique), push = Push()
    drills.reach("major:run", 300)
    /// Plays one until it is put away; `able`: notes a minute that are clean.
    var marks = false
    func climb(_ able: (Course.Exercise, Int) -> Int) -> Course.Exercise? {
        for _ in 0..<20 {
            guard let turn = drills.nextTurn(push) else { return nil }
            guard case .climb(let own, var climb) = turn else { Shades.shared.played(Shades.shared.next { _ in true }!, right: 8, of: 8); continue }
            while !climb.isOver {
                let key = climb.key, tempo = climb.tempo, turn: Climb.Turn = tempo <= able(own, key) ? .clean : .mistake
                _ = climb.count(turn, push); _ = Speeds.shared.keep(climb, of: own.id, clean: turn == .clean ? (key, tempo) : nil)
                if marks, turn == .mistake, own.variation == nil { Speeds.shared.note([(7, 0), (8, 0), (8, 0)], of: own.id, key) }
            }
            drills.climbed(own, climb)
            return own
        }
        return nil
    }
    var days: [[Course.Exercise]] = []
    for _ in 0..<3 {
        days.append([])
        // Below the share of the goal at which other leaps come in.
        for _ in Drill.Family.allCases { if let own = climb({ own, key in Int(0.55 * Double(own.goal)) - 2 * abs(MusicKey(rawValue: key).sharps) }) { days[days.count - 1].append(own) } }
        day += 1
    }
    let families = days.map { $0.map { Drill($0.group)!.family.rawValue } }
    expect("each group of Technique once before any comes again: \(families[0].joined(separator: ", "))", families.allSatisfy { Set($0).count == Drill.Family.allCases.count })
    expect("the next day the same exercises, not new ones: \(days[0].map(\.id).sorted())", Set(days[0].map(\.id)) == Set(days[1].map(\.id)) && Set(days[1].map(\.id)) == Set(days[2].map(\.id)))
    // Leaps have an order of their own, see below.
    let again = days[0].first { Drill($0.group)!.family != .leaps }!
    drills.focus(on: Drill(again.group)!.family.rawValue)
    // Until the walls are passed, then in each key on so many days at the tempo that is wanted; as many keys come on a day as fit into a turn.
    var daily: [String?] = [], there: [Int: Int] = [:]
    for _ in 0..<150 where Speeds.shared.records[again.id]?.isDone != true {
        day += 1
        daily.append(climb({ own, _ in own.goal + 9 })?.id)
        for (key, tempo) in Speeds.shared.climbs[again.id]?.reached ?? [:] where tempo >= again.goal * 99 / 100 { there[key, default: 0] += 1 }
    }
    expect("in one group: this one again every day, and done after \(daily.count) days, when each key was clean at its tempo on \(settings.goalDays) days or more: \(there.values.sorted())",
           daily.allSatisfy { $0 == again.id } && Speeds.shared.records[again.id]!.isDone && again.keys.allSatisfy { there[$0] ?? 0 >= settings.goalDays })
    let next = climb { own, _ in own.goal }
    expect("then the next one on the same day, \(next?.id ?? "none")", next != nil && next!.id != again.id)
    expect("what is done is known in all its keys, for \(Speeds.shared.records[again.id]!.gap) days", again.keys.allSatisfy { drills[again.item($0)].stage == .known })
    // A tempo that does not rise is no reason to leave it: the whole of it or its smaller part comes every day.
    var stays: [String?] = []
    for _ in 0..<10 { day += 1; stays.append(climb({ own, _ in own.group == next!.group ? 60 : own.goal })?.group) }
    expect("an exercise that gets no faster comes every day all the same", stays.allSatisfy { $0 == next!.group })
    // "Keys a day", from the smallest to the largest: so many come, each key once before any comes again; one that failed comes alone, whatever is set.
    for some in [2, 3, 4, 14, 15] {
        let kept = (Speeds.shared, Shades.shared, day)
        (Speeds.shared, Shades.shared, day) = (Speeds(isKept: false), Shades(isKept: false), 500)
        Speeds.shared.today = { day }; Shades.shared.today = { day }
        let own = course(.technique, set { $0.technique.keysADay = some }), rounds = (15 + some - 1) / some
        own.reach("major:run", 300); own.focus(on: Drill.Family.scales.rawValue)
        var came: [[Int]] = [], first: String?, limits: [Bool] = [], turns: [Double] = [], ranks: [(first: String, rank: Double)] = []
        while came.count < 200, first == nil || Speeds.shared.records[first!]?.isDone != true {
            guard case .climb(let exercise, var climb)? = own.nextTurn(push) else { break }
            first = first ?? exercise.id
            came.append(climb.keys)
            while !climb.isOver {
                let key = climb.key, tempo = climb.tempo
                // The very first key fails above half of the goal on the first day.
                let isClean = !(came.count == 1 && key == came[0][0] && tempo > exercise.goal / 2)
                _ = climb.count(isClean ? .clean : .mistake, push); _ = Speeds.shared.keep(climb, of: exercise.id, clean: isClean ? (key, tempo) : nil)
            }
            // Up to the limit, past it on the next day, and then up to the goal.
            limits.append(came.count == 1 ? climb.limit != nil : climb.keys.allSatisfy { climb.reached[$0] ?? 0 >= (came.count == 2 ? exercise.goal / 2 : exercise.goal * 98 / 100) })
            own.climbed(exercise, climb)
            // Two minutes for each key: how long the next turn will be, and what comes first on the next day.
            if came.count < 3 { own.train(Drill.Family.scales.rawValue, seconds: 120 * Double(climb.keys.count)); turns.append(own.turns(Drill.Family.scales.rawValue)) }
            day += 1
            if came.count < 3 { let all = own.areas(new: 9, most: 99).sorted { $0.rank < $1.rank }; ranks.append((all[0].area.part, all.first { $0.area.part == Drill.Family.scales.rawValue }!.rank)) }
        }
        expect("\(some) keys a day, the next turn after a key failed and after it is past its wall: \(turns.map { "\($0) × 5 min" }), in the day's order \(ranks.map { "\($0.rank)" })",
               turns == [1, max(1, 2 * Double(some) / 5)] && ranks[0] == (Drill.Family.scales.rawValue, 0) && ranks[1].rank >= turns[1])
        // The second day is the one of the key that failed.
        let round = [came[0]] + came.dropFirst(2).prefix(rounds - 1)
        expect("\(some) of the 15 keys a day: \(came.prefix(4)) …, done after \(came.count) days", came[0].count == some && came[1] == [came[0][0]] && Set(round.flatMap { $0 }).count == 15
            && came.allSatisfy { $0.count <= some } && limits.allSatisfy { $0 } && Speeds.shared.records[first!]!.isDone)
        (Speeds.shared, Shades.shared, day) = kept
    }
    // As it goes, over the days: a scale, for one who cannot play it at the first tempo in C, then can; for one who can at once; and for one whom the fifth key stops. New keys and those that
    // go: as many come on a day as fit into the turn of an area, from the shortest turn to the longest, and each has its turn before any comes again.
    // The check-up found scales at 75, or at 120: then it begins at 60 % of that.
    for (name, speed, turn, able) in [("not at 60 in C for 12 days", 300, 5, { _, day in day < 12 ? 50 : 200 }), ("all keys at once", 300, 1, { _, _ in 200 }), ("all keys at once", 300, 5, { _, _ in 200 }), ("all keys at once", 300, 60, { _, _ in 200 }),
                                      ("all keys at once", 480, 5, { _, _ in 200 }), ("the fifth key fails for two days", 480, 5, { place, day in place == 4 && day < 2 ? 50 : 200 })] as [(String, Double, Int, (Int, Int) -> Double)] {
        let kept = (Speeds.shared, Shades.shared, day), first = 500
        (Speeds.shared, Shades.shared, day) = (Speeds(isKept: false), Shades(isKept: false), first)
        Speeds.shared.today = { day }; Shades.shared.today = { day }
        let own = course(.technique, set { $0.practiceBlock = turn; $0.practiceShort = 1 })
        own.reach("major:run", speed); own.focus(on: Drill.Family.scales.rawValue)
        var came: [[Int]] = [], starts: [Int] = [], figures: [Int] = [], keys: [Int] = [], minutes: [Double] = [], news: [[Double]] = [], id = ""
        while came.count < 40 {
            guard case .climb(let exercise, var climb)? = own.nextTurn(push), id.isEmpty || exercise.id == id else { break }
            (keys, id) = (exercise.keys, exercise.id)
            let drill = own.drill(exercise, climb)
            if climb.opens == true { starts.append(climb.tempo); figures.append(drill.figure) }
            var heard: [Int] = [], time = 0.0, new: [Double] = []
            while !climb.isOver {
                let key = climb.key, tempo = climb.tempo, isClean = Double(tempo) / Double(drill.figure) <= able(keys.firstIndex(of: key)!, day - first)
                let isNew = !heard.contains(key), before = time
                if isNew { heard.append(key) }
                time += (Double(drill.lengths(in: MusicKey(rawValue: key)).map { $0.reduce(0) { $0 + $1.ticks } }.max()!) / 480 + Double(climb.isAlone ? settings.gapSame : settings.gap)) * Double(drill.figure) / Double(tempo)
                if isNew { new.append(time - before) }
                _ = climb.count(isClean ? .clean : .mistake, push); _ = Speeds.shared.keep(climb, of: exercise.id, clean: isClean ? (key, tempo) : nil)
            }
            came.append(heard); minutes.append(time); news.append(new); own.climbed(exercise, climb); day += 1
        }
        // The days on which its keys opened, and those after them.
        let opened = came.indices.first { Set(came[...$0].joined()).count == 15 } ?? 0, after = Array(came.dropFirst(opened + 1)), long = minutes.dropFirst(opened + 1).max() ?? 0
        let turns = keys.map { key in after.indices.filter { after[$0].contains(key) } }, rounds = zip(after.indices, after).allSatisfy { index, now in now.allSatisfy { key in keys.allSatisfy { other in
            // None comes a third time before each had its second one, and so on; with the day on which it is alone after it failed, twice as often.
            after[..<index].filter { $0.contains(key) }.count <= after[..<index].filter { $0.contains(other) }.count + 2 } } }
        /// From this day to the one on which the last key opened: these keys in their order, each day as many as fit, and not one more.
        func opens(from: Int, _ own: ArraySlice<Int>) -> Bool {
            Array(came[from...max(from, opened)].joined()) == Array(own) && (from..<max(from, opened)).allSatisfy { minutes[$0] + news[$0 + 1][0] > Double(turn) } && (from...max(from, opened)).allSatisfy { came[$0].count == 1 || news[$0].reduce(0, +) <= Double(turn) }
        }
        let isOpened = switch name {
        case "all keys at once": opens(from: 0, keys[...])
        case "the fifth key fails for two days": came[0] == Array(keys.prefix(5)) && came[1] == [keys[4]] && came[2] == [keys[4]] && opens(from: 3, keys.dropFirst(5))
        // On the first day of a faster player it may still fall short of the wall: its notes to a beat are those of the slow days.
        default: came.firstIndex { $0 != [keys[0]] }.map { (13...14).contains($0) && opens(from: $0, keys.dropFirst()) } == true
        }
        if ProcessInfo.processInfo.environment["DAYS"] != nil { print("DAYS \(name) \(turn): \(came)") }
        expect("as it goes, \(name), scales at \(Int(speed / 4)), turns of \(turn) min: \(came.map(\.count)) keys from day to day, each new one from \(Set(starts).sorted()) in \(Set(figures).sorted()) notes to a beat; then \((10 * long).rounded() / 10) min at most, each key again after \(turns.compactMap { zip($0, $0.dropFirst()).map { $1 - $0 }.max() }.max() ?? 0) days at most",
               isOpened && rounds && Set(starts).count == 1 && Set(figures).count == 1 && starts[0] == (speed == 480 ? 288 : push.firstTempo * figures[0]) && turns.allSatisfy { !$0.isEmpty } && (long <= Double(turn) * 1.3 || after.allSatisfy { $0.count == 1 }))
        (Speeds.shared, Shades.shared, day) = kept
    }
    // Settings that an earlier version saved: all keys and three new ones were not chosen by anybody; another number was.
    for (keys, new, wanted) in [(15, 3, [0, 0]), (3, 1, [3, 1]), (14, 15, [14, 15])] {
        var old = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(Settings())) as! [String: Any], technique = old["technique"] as! [String: Any], playing = old["playing"] as! [String: Any]
        (technique["keysADay"], playing["newKeys"]) = (keys, new); (old["technique"], old["playing"], old["leftButton"]) = (technique, playing, nil)
        let before = try! Settings(saved: JSONSerialization.data(withJSONObject: old))
        old["leftButton"] = 66
        let after = try! Settings(saved: JSONSerialization.data(withJSONObject: old))
        expect("saved with \(keys) keys and \(new) new ones a day: \(KeysADay.name(before.technique.keysADay)), \(KeysADay.name(before.playing.newKeys)); by this version it stays", [before.technique.keysADay, before.playing.newKeys] == wanted && [after.technique.keysADay, after.playing.newKeys] == [keys, new])
    }
    // Each leap weighs as much as it is frequent in music: whoever has those up to an octave is strong, the widest hardly count.
    for (name, reaches, wanted) in [("up to an octave", 1...12, 0.8...0.9), ("two octaves", 13...24, 0.08...0.16), ("three and four octaves", 25...48, 0.001...0.01)] {
        let kept = Speeds.shared
        Speeds.shared = Speeds(isKept: false); Speeds.shared.today = { day }
        let own = course(.technique)
        for exercise in own.exercises(in: Drill.Family.leaps.rawValue) where reaches.contains(Drill(exercise.group)!.leap.reach) { Speeds.shared.take(exercise.id, exercise.keys, tempo: exercise.goal, due: day, push) }
        let strength = own.strength(Drill.Family.leaps.rawValue)
        expect("leaps, only those of \(name) at their tempo: \((1000 * strength).rounded() / 10) % learned", wanted.contains(strength))
        Speeds.shared = kept
    }
    // Leaps: clean at once, the next ones come in growing steps; those that are clean enough come back in turn with the ones that go ahead, and with the same in minor.
    drills.focus(on: Drill.Family.leaps.rawValue)
    let ladder = drills.leaps
    var leapt: [Int] = [], kinds: [String] = []
    // In a few keys a day the first ones, which failed above, have several turns before that.
    for _ in 0..<40 {
        if let own = climb({ own, _ in own.goal + 9 }) {
            let place = ladder.firstIndex(of: own.group) ?? -1, far = zip(leapt, kinds).filter { $0.1 != "minor" }.map(\.0).max() ?? -1
            leapt.append(place); kinds.append(own.group.hasPrefix("harmonic") ? "minor" : place <= far ? "back" : "ahead")
            if ProcessInfo.processInfo.environment["DAYS"] != nil { print("LEAP \(place) \(own.id) \(kinds.last!) strides \(drills.strides) record \(Speeds.shared.records[own.id].map { "\($0.count ?? -1) turns, first \($0.first ?? -1)" } ?? "-") tempos \(own.keys.map { Speeds.shared.last["\(own.id):\($0)"]?.tempo ?? 0 }), goal \(own.goal)") }
        }
        day += 1
    }
    let ahead = zip(leapt, kinds).filter { $0.1 == "ahead" }.map(\.0)
    expect("leaps that are clean at once go ahead in growing steps: \(ahead) of \(ladder.count)", ahead.count >= 5 && zip(ahead, ahead.dropFirst()).allSatisfy { $0 < $1 } && ahead.last! - ahead.first! > 2 * ahead.count)
    expect("in turn with them the same in minor and those that come back: \(kinds.joined(separator: ", "))", kinds.contains("minor") && zip(kinds, kinds.dropFirst()).allSatisfy { $0 != "ahead" || $1 != "ahead" })
    // So they do where a day holds only a few of their new keys.
    do {
        let kept = (Speeds.shared, Shades.shared, day), own = course(.technique, set { $0.practiceBlock = 1; $0.practiceShort = 1 })
        (Speeds.shared, Shades.shared) = (Speeds(isKept: false), Shades(isKept: false))
        Speeds.shared.today = { day }; Shades.shared.today = { day }
        own.focus(on: Drill.Family.leaps.rawValue)
        var places: [Int] = [], first: [Int] = []
        for _ in 0..<60 {
            guard case .climb(let exercise, var climb)? = own.nextTurn(push) else { day += 1; continue }
            if climb.opens == true, first.count < 3 { first.append(climb.keys.count) }
            while !climb.isOver { let key = climb.key, tempo = climb.tempo; _ = climb.count(.clean, push); _ = Speeds.shared.keep(climb, of: exercise.id, clean: (key, tempo)) }
            own.climbed(exercise, climb)
            if let place = own.leaps.firstIndex(of: exercise.group), !exercise.group.hasPrefix("harmonic"), place > places.max() ?? -1 { places.append(place) }
            day += 1
        }
        expect("in turns of 1 min, \(first) new keys on the first days, they go ahead in growing steps, too: \(places)", first[0] < 15 && places.count >= 4 && places.last! - places.first! > 2 * places.count)
        (Speeds.shared, Shades.shared, day) = kept
    }
    // One that goes wrong at the same place until that place was practised by itself.
    drills.focus(on: Drill.Family.scales.rawValue)
    // The one at work gets done first.
    for _ in 0..<90 {
        let own = climb { own, _ in own.goal + 9 }
        day += 1
        if own.map({ Speeds.shared.records[$0.id]?.isDone == true }) != false { break }
    }
    marks = true
    var turns: [String] = [], reached: [Int] = [], slip: Course.Exercise?
    for _ in 0..<150 where slip == nil || Speeds.shared.records[slip!.id]?.isDone != true {
        let own = climb { own, _ in
            if slip == nil, own.variation == nil, Drill(own.group)!.canBeCut { slip = own }
            return own.group != slip?.group || turns.contains("part") || own.variation == "part" ? own.goal + 9 : 100
        }
        if let own, own.group == slip?.group { turns.append(own.variation ?? "whole"); reached.append(own.keys.compactMap { Speeds.shared.last["\(own.id):\($0)"]?.tempo }.min() ?? 0) }
        day += 1
    }
    expect("the place where it goes wrong by itself after \(turns.firstIndex(of: "part") ?? -1) days, then the whole again: \(zip(turns, reached).map { "\($0) \($1)" })",
           // A day later where the second day still brought a gain.
           [settings.partTurns + 1, settings.partTurns + 2].contains(turns.firstIndex(of: "part") ?? -1) && turns.drop { $0 == "whole" }.drop { $0 == "part" }.first == "whole" && !Speeds.shared.records.keys.contains { $0.hasSuffix("~part") } && Speeds.shared.records[slip!.id]!.isDone)
    day = start
    // Rhythm: clean once, or tried three times, and it rests until the next day. One area at a time.
    let beats = course(.rhythm)
    beats.steer(0.8...0.9); beats.focus(on: beats.parts[0])
    var often: [String: Int] = [:], strange = 0
    for _ in 0..<60 where !beats.isSpent {
        let item = beats.next()
        often[item, default: 0] += 1
        if beats.part(of: item) != beats.parts[0] { strange += 1 }
        beats.played(rhythm: item, share: item == beats.path[0] ? 0.6 : 1, staves: [1, 1], alone: false)
    }
    expect("a rhythm once a day when it is clean, three times at most: \(often.values.sorted())", often[beats.path[0]] == settings.tries && often.filter { $0.key != beats.path[0] }.values.allSatisfy { $0 == 1 } && strange == 0 && beats.isSpent)
    // A progression that never goes well, the very first tries of a new one with it: no more often on a day than is set, at the smallest value too.
    for most in [1, 2, 3, 6] {
        let own = course(.harmony, set { $0.tries = most }), before = day
        var counts: [Int] = []
        for _ in 0..<3 {
            var tries: [String: Int] = [:], last: String?
            for _ in 0..<60 {
                let item = own.next(not: last)
                if own.isPutAway(item) { break }
                tries[item, default: 0] += 1; last = own.played(harmony: item, share: 0.5) ? nil : item
            }
            counts.append(tries.values.max() ?? 0); day += 1
        }
        expect("a progression that goes wrong comes \(most) times on a day at most: \(counts)", counts.allSatisfy { (1...most).contains($0) } && counts.contains(most))
        day = before
    }
    // As a rule it is pushed: perfect at 30, and at 36 a mistake; put away for the day, and the next day faster.
    let pushed = course(.rhythm), figure = pushed.path[0], rhythmDay = day
    func climbing(to limit: Int) -> [Int] {
        guard var climb = pushed.climb(rhythm: figure) else { return [] }
        var tempos: [Int] = []
        while !climb.isOver, tempos.count < 100 {
            tempos.append(climb.tempo)
            let isClean = climb.tempo <= limit
            _ = climb.count(isClean ? .clean : .mistake, settings.push)
            _ = Speeds.shared.keep(climb, of: Course.id(rhythm: figure), clean: isClean ? (0, tempos.last!) : nil)
            pushed.played(rhythm: figure, share: isClean ? 1 : 0.9, staves: [1, 1], alone: false, climb: climb)
        }
        return tempos
    }
    let slow = climbing(to: 60), secondTry = climbing(to: 60), rests = pushed.isPutAway(figure)
    day += 1
    let fast = climbing(to: 70)
    print("       a rhythm pushed: \(slow), the next day \(fast)")
    expect("a rhythm: faster until its first mistake, back to before it, away until the next day",
           slow.filter { $0 > 60 }.count == 1 && slow.last! <= 60 && secondTry.isEmpty && rests && fast.max()! > slow.max()! && fast.last! <= 70)
    day = rhythmDay
    beats.train(beats.parts[0]); beats.focus(on: nil)
    let now = beats.areas(new: 1, most: 2), later = { day += 1; return beats.areas(new: 1, most: 2) }()
    expect("trained today: only new ones, and not a second one; tomorrow it comes again: \(later.map(\.area.name))", now.isEmpty && later.contains { $0.area.part == beats.parts[0] && !$0.isNew } && later.filter(\.isNew).count == 1)
    day = start
    let hands = course(.keys), left = hands.next()
    hands.played(extract: "a", style: "Folk", level: 1.7, left, share: 0.6, staves: [0.95, 0.4], alone: false)
    let weak = hands[left].hand, stood = hands.level("Folk")
    hands.played(extract: "b", style: "Folk", level: 1.7, left, share: 0.1, staves: [0, 0.1], alone: true)
    expect("the weak hand is asked alone next, which does not move the level", weak == 1 && hands.level("Folk") == stood && hands.isSeen("a") && hands.isSeen("b"))
    let far = course(.keys); far.played(extract: "c", style: "Folk", level: 6, far.next(), share: 1, staves: [1, 1], alone: false)
    for number in 0..<20 { far.played(extract: "\(number)", style: "Folk", level: 7, far.next(), share: 0.8, staves: [0.8, 0.8], alone: false) }
    expect("the book's grade 2 is too easy for a reader of level 7", !far.isNear(grade: 2) && course(.keys).isNear(grade: 2))
    // Too easy: kinds of chords that were not met yet, on whatever root; not so in a training by itself.
    for band in [nil, 0.8...0.9] as [ClosedRange<Double>?] {
        let it = course(.chords); it.steer(band)
        for _ in 0..<80 { it.answer(chord: it.next(), right: true, seconds: 1) }
        let met = it.path.filter { it[$0].stage != .waiting }, kinds = Set(met.map { $0.drop { $0 != ":" } }).count
        expect("80 right answers, \(band == nil ? "by itself" : "in the band"): \(met.count) chords of \(kinds) kinds", band == nil ? met.count < 20 : kinds > 8)
    }
    let changing = course(.chords)
    for _ in 0..<30 { changing.answer(chord: changing.next(), right: true, seconds: 1) }
    let kept2 = changing[g]; changing.adopt(set { $0.chordRule.known = 2; $0.chordRule.nextDay = false; $0.autoFrequent = 1 })
    expect("changed in between: what was answered stays", changing[g] == kept2 && changing.path == [g] && changing.next() == g && changing.next() == g)

    // The order that the user makes: what it names first, then the others as they were.
    let mine = course(.chords, set { $0.chordOrder = ["9:m", "gone", "4:"] })
    expect("own order: named first, the others behind, all still there", mine.path.prefix(4) == ["9:m", "4:", "7:", "0:"] && mine.path.count == FrequentChord.all.count && Set(mine.path).count == mine.path.count && mine.learning == ["9:m", "4:"])
    let turned = course(.chords)
    for _ in 0..<40 { turned.answer(chord: turned.next(), right: true, seconds: 1) }
    let had = turned.learning, nextOne = turned.path.last { turned[$0].stage == .waiting }!
    turned.adopt(set { $0.chordOrder = [nextOne] })
    expect("changed on the way: what is learned stays, the named one is next", Set(had).isSubset(of: Set(turned.learning)) && (turned.upcoming == nextOne || turned[nextOne].stage == .learning))
    turned.adopt(Settings())
    expect("default order again", turned.path == course(.chords).path)
    let rowsFirst = singles(set { $0.noteOrder = ["x4", "x2"] })
    var inside = true
    for _ in 0..<200 {
        let question = rowsFirst.question(after: []).notes, room = rowsFirst.room
        inside = inside && question.allSatisfy { $0 >= room.min()! && $0 <= room.max()! }
        rowsFirst.answer(question, question, seconds: 1)
    }
    expect("several in a row first: every question is within the staves", inside)

    // The other numbers of the rule.
    let exact = climb(course(.chords, set { $0.chordRule.chance = 0; $0.chordRule.nextDay = false; $0.chordRule.known = 5 }))
    let exact2 = climb(course(.chords, set { $0.chordRule.chance = 0; $0.chordRule.nextDay = false; $0.chordRule.known = 5 }))
    expect("no chance: the same distances each time \(exact)", exact == exact2)
    let soonest = course(.chords, set { $0.chordRule.soonDays = 5; $0.chordRule.known = 1; $0.chordRule.slips = 2 })
    soonest.answer(chord: g, right: true, seconds: 1); soonest.answer(chord: g, right: false, seconds: 1)
    expect("a miss that is let go: again after 5 days", soonest[g].stage == .known && soonest[g].due == day + 5)
    let early = course(.chords, set { $0.chordRule.timesLeast = 3; $0.chordRule.times = 5 })
    for _ in 0..<2 { early.answer(chord: c, right: true, seconds: 4) }
    let noLimit = early.limit(c)
    for _ in 0..<5 { early.answer(chord: c, right: true, seconds: 1) }
    expect("usual time from the last 5, from 3 answers on", noLimit == nil && early.limit(c) == 2)
    for within in [1, 6] {
        var latest = 0
        for _ in 0..<60 {
            // E is known and not due: only the mistake brings it.
            let it = singles(set { $0.autoCount = 1; $0.mistakenWithin = within; $0.noteRule.fresh = 0; $0.noteRule.known = 1 })
            it.answer([64], [64], seconds: 1); it.answer([60], [64], seconds: 1)
            var waited = 0; while case let question = it.question(after: []).notes, question != [64], waited < 40 { waited += 1; it.answer(question, question, seconds: 1) }
            latest = max(latest, waited)
        }
        expect("the note played instead comes after at most \(within) others: latest \(latest)", latest == within)
    }

    // Settings: an older file keeps the user's values, new ones get theirs.
    let saved = try! JSONSerialization.data(withJSONObject: ["tempo": 72, "length": 40, "byFrequency": true, "keys": [0, 4], "chordRule": ["known": 5]])
    let merged = try! Settings(saved: saved)
    expect("settings of an older version", merged.tempo == 72 && merged.length == 40 && merged.byFrequency && merged.keys == [0, 4] && merged.chordRule.known == 5
           && merged.chordRule.firm == 3 && merged.noteRule == Settings().noteRule && merged.practiceLow == 80)
    var all = Settings(); all.practiceLow = 70; all.noteRule.growth = 1.5; all.rightColor = [0.1, 0.2, 0.3]; all.sightKeys = MusicKey.minor
    expect("saved and read again", try! Settings(saved: JSONEncoder().encode(all)) == all)
    // What several trainings had each for itself until version 35.
    let several = try! Settings(saved: JSONSerialization.data(withJSONObject: ["harmony": ["listens": false, "exact": true, "bass": true, "showsNew": true, "source": "both"], "leads": ["listens": false, "exact": false, "bass": false],
                                                                               "rhythm": ["listens": true, "most": 160], "solo": ["source": "jazz"], "noteErrors": 5, "keyErrors": 8] as [String: Any]))
    expect("set in one of them, set for all", several.listens && several.exact && !several.playsBass && several.showsNew && several.chordSource == .jazz && several.errors == 8 && several.rhythm.most == 160)
    expect("only once", { var own = several; (own.listens, own.errors) = (false, 5); return try! Settings(saved: JSONEncoder().encode(own)) == own }())

    // Sessions with a learner. `chance`: the share of right answers to an item asked for the nth time.
    for (name, subject, days, perDay, chance) in [
        ("knows all notes", Subject.notes, 20, 100, { _ in 1.0 }), ("knows all chords", .chords, 60, 60, { _ in 1.0 }),
        ("guesses, right half of the time", .chords, 60, 60, { _ in 0.5 }), ("right three of four times", .chords, 60, 60, { _ in 0.75 }),
        ("nine of ten", .chords, 60, 60, { _ in 0.9 }), ("learns: 40 %, 100 % from the 20th time on", .chords, 60, 60, { min(1, 0.4 + 0.03 * Double($0)) }),
        ("learns the notes the same way", .notes, 60, 100, { min(1, 0.4 + 0.03 * Double($0)) }),
    ] as [(String, Subject, Int, Int, (Int) -> Double)] {
        let it = subject == .notes ? singles() : course(subject), all = subject == .notes ? onlyNotes(it).filter { !EarRow.isTogether($0) }.count : it.path.count; var last = "", twice = 0, waiting = 0, drilled = 0, asked = 0, right = 0, late = 0, times: [String: Int] = [:], ever: Set<String> = [], most = 0
        for _ in 0..<days {
            it.begin()
            for _ in 0..<perDay {
                let item = it.next()
                if item == last { twice += 1 }
                if it[item].stage == .waiting { waiting += 1 }
                if it[item].stage == .learning, it[item].steps < 3 { drilled += 1 }
                let good = Double.random(in: 0..<1) < chance(times[item, default: 0])
                times[item, default: 0] += 1; asked += 1; last = item; right += good ? 1 : 0
                if subject == .chords { it.answer(chord: item, right: good, seconds: 1) } else {
                    if let note = Int(item) { it.answer([note], [good ? note : 1], seconds: 1) } else { it.answer(chord: item, right: good, seconds: 1) }
                }
                most = max(most, it.drilled.count)
            }
            ever.formUnion(it.items(.known))
            day += 1
            late = max(late, it.items(.known).map { day - 1 - it[$0].due }.max() ?? 0)
        }
        let known = it.items(.known).count
        expect("\(name): known \(known) of \(all) after \(days) days (ever \(ever.count)), met \(times.count), \(100 * right / asked) % right, \(100 * drilled / asked) % of the questions to the drilled ones, at most \(most); longest overdue \(late) days", twice == 0 && waiting == 0)
        if name.hasPrefix("knows all n") { expect("  all known", known == all) }
        if name.hasPrefix("guesses") { expect("  guessing makes next to nothing known, and brings in little", known <= 1 && times.count < 20) }
    }

    // Ear training: new notes, sequences, the note that was heard instead.
    let ear = singles(); var previous: [Int] = [], news: [Int] = [], sizes: [Int: Int] = [:], follows = 0, unknown = 0
    for _ in 0..<16 {
        ear.begin()
        for _ in 0..<300 {
            let row = ear.question(after: previous), question = row.notes
            if row.isLine, previous.last == question.first { follows += 1 }
            if question.count > 1, question.contains(where: { ear["\($0)"].steps < 3 }) { unknown += 1 }
            previous = question
            if row.isNew { news.append(question[0]); ear.shown("\(question[0])"); continue }
            if row.isLine { sizes[question.count, default: 0] += 1 }
            ear.answer(row, question, isRight: true, seconds: 1)
        }
        day += 1
    }
    let places = news.map { note in onlyNotes(ear).firstIndex(of: "\(note)")! }
    expect("each new note is shown once, near its place in the path", news.count == 36 && Set(news).count == 36 && places.indices.allSatisfy { i in !places[..<i].contains { $0 > places[i] + 3 } })
    expect("no row begins with the last note, none unknown in a sequence", follows == 0 && unknown == 0)
    if ear.items(.known).count < 43 { print("stuck:", news.count, ear.standing, ear.learning.map { "\(ear.name($0)) \(ear[$0])" }, "limit", ear.limit("60") ?? 0) }
    expect("up to eight in a row: \(sizes.sorted { $0.key < $1.key }.map { "\($0.key)x\($0.value)" })", ear.longest == 8 && ear.standing.hasPrefix("36 of 36 notes, 8 in a row, 0 of "))
    let mix = course(.notes); mix.focus(on: "")
    for _ in 0..<8 { for note in [60, 64, 67, 62] { mix.shown("\(note)"); mix.answer([note], [note], seconds: 1) } }
    mix.answer([62], [64], seconds: 1)
    let after = mix["62"].steps
    var order: [Int] = []; for _ in 0..<12 { let next = mix.question(after: order.suffix(1)).notes[0]; order.append(next); mix.answer([next], [next], seconds: 1) }
    expect("D taken for E: both come back: \(order)", after == 0 && order.contains(62) && order.contains(64))
    expect("quick is within twice the usual time: \(mix.limit("60") ?? 0)", mix.limit("60") == 2)

    rows(root)

    // Sight reading: 80 to 90 % right. The tempo, one hand alone, exercises played.
    let read = course(.keys), key = "2:7"
    func play(_ share: Double, _ staves: [Double] = [0.8, 0.8], alone: Bool = false, at tempo: Int) {
        read.played(key, "2-\(Int.random(in: 1...90))", share: share, staves: staves, alone: alone, tempo: tempo, goal: 60, automatic: true)
    }
    play(0.7, at: 60)
    expect("70 %: 5 slower", read.tempo(60) == 55 && read[key].steps == 0)
    for _ in 0..<5 { play(0.8, at: 55) }
    expect("80 %: the tempo stays, however often; below the goal it is no step", read.tempo(60) == 55 && read[key].steps == 0)
    play(0.92, at: 55)
    expect("92 %: faster", read.tempo(60) == 60 && read[key].steps == 0)
    for tempo in stride(from: 60, through: 20, by: -5) { play(0.2, at: tempo) }
    expect("not under 20, not over the goal", read.tempo(60) == 20 && read.tempo(10) == 10)
    play(0.7, [0.95, 0.5], at: 40)
    expect("the weak hand comes alone, once", read[key].hand == 1 && read.takeHand(key) == 1 && read.takeHand(key) == nil)
    let before = read[key]
    play(1, [1, 1], alone: true, at: 40)
    expect("and it counts neither way", read[key] == before && read.tempo(60) == 35)
    play(0.6, [0.6, 0.6], at: 40)
    expect("both weak: both hands", read[key].hand == nil)
    for _ in 0..<3 { play(0.8, at: 60) }
    expect("three at the goal: not yet", read[key].stage == .learning && read[key].steps == 3)
    play(0.8, at: 60)
    expect("the fourth: known, the next key comes in", read[key].stage == .known && read.learning.map(read.name) == ["Am, \(Course.words(2))", "G, \(Course.words(2))"])
    let easy = course(.keys)
    for _ in 0..<2 { easy.played(key, "2-1", share: 0.95, staves: [0.95, 0.95], alone: false, tempo: 60, goal: 60, automatic: true) }
    expect("too easy: two are enough", easy[key].stage == .known)
    expect("played exercises are kept until a grade is through", { (1...90).contains { read.isSeen("2-\($0)") } }())
    read.forget(grade: 2)
    expect("then forgotten", !(1...90).contains { read.isSeen("2-\($0)") })
    // Readers of whom each loses a share of the notes for every step in the path and every beat a minute more.
    for (name, first, perStep, perBeat, gain) in [("weak reader", 0.62, 0.012, 0.007, 0.0), ("middling reader", 0.8, 0.008, 0.007, 0.0), ("good reader", 0.99, 0.005, 0.004, 0.0), ("one who gets better", 0.65, 0.01, 0.007, 0.0008)] {
        let it = course(.keys); var shares: [Double] = [], tempi: [Int] = []
        for exercise in 0..<400 {
            let item = it.next(), tempo = it.tempo(60)
            let share = min(1, max(0, first + gain * Double(exercise) - perStep * Double(it.path.firstIndex(of: item)!) + perBeat * Double(60 - tempo) + .random(in: -0.08...0.08)))
            shares.append(share); tempi.append(tempo)
            it.played(item, "2-\(exercise)", share: share, staves: [share, share], alone: false, tempo: tempo, goal: 60, automatic: true)
            if exercise % 12 == 11 { day += 1 }
        }
        let mean = shares.dropFirst(40).reduce(0, +) / 360
        expect("\(name): \(Int(100 * mean)) % right, first 40: \(Int(100 * shares.prefix(40).reduce(0, +) / 40)) %, tempo \(tempi.dropFirst(40).min()!) to \(tempi.max()!), \(it.items(.known).count) known, at last \(it.learning.first.map(it.name) ?? "-")", name.hasPrefix("good") || (0.74...0.88).contains(mean))
    }
    leadSheets()
    songs()

    // A further key waits until one of the keys went clean at the first tempo.
    func keyed(_ subject: Subject, _ group: (String) -> String) {
        let own = course(subject), first = own.learning[0], name = group(first)
        let rest = own.path.filter { group($0) == name && $0 != first }
        func met(_ it: Course) -> [String: Int] { Dictionary(grouping: it.path.filter { it[$0].stage != .waiting }, by: group).mapValues(\.count) }
        expect("\(subject.title): one key of each at the start: \(met(own).count) begun", met(own).values.allSatisfy { $0 == 1 } && !rest.contains(where: own.hasKey))
        for _ in 0..<2 { own.played(harmony: first, share: 0.3) }
        expect("not clean: no further key", !rest.contains(where: own.hasKey))
        let quick = course(subject)
        quick.played(harmony: first, share: 1)
        expect("clean at the first tempo: the others can come on the same day", rest.allSatisfy(quick.hasKey))
        let slow = course(subject)
        for _ in 0..<8 { slow.played(harmony: first, share: 0.3) }
        slow.played(harmony: first, share: 1)
        expect("clean at \(Int(slow.tempo(harmony: name))) only: none yet", !rest.contains(where: slow.hasKey))
    }
    keyed(.harmony, Harmony.group); keyed(.solo, Harmony.group); keyed(.leads, Leads.group)

    // What was learned and comes back: at most 15 of 100 of a day, the first one at once.
    do {
        let share = Returning(isKept: false)
        Returning.shared = share
        let mixed = course(.chords, set { $0.chordRule.known = 1; $0.chordRule.start = 12; $0.chordRule.few = 1 })
        for item in mixed.path.prefix(10) { mixed.answer(chord: item, right: true, seconds: 1) }
        day += 2
        expect("ten are due, and there is time for the first one", mixed.due.count == 10 && share.isOpen)
        var (old, all) = (0.0, 0.0)
        for _ in 0..<150 {
            let item = mixed.next(), isBack = mixed[item].stage == .known && mixed[item].due <= day
            share.practised(4, day: "a"); all += 4; if isBack { old += 4 }
            mixed.answer(chord: item, right: isBack, seconds: 1)
        }
        expect("\(Int(old)) of \(Int(all)) s went to what came back, \(mixed.due.count) wait", old > 0 && old <= 0.15 * all + 4 && old >= 0.05 * all)
        share.practised(100, day: "b"); share.count(isBack: false)
        let left = share.left
        share.practised(300, day: "b"); share.count(isBack: true)
        let debt = share.left
        share.practised(20, day: "c"); share.count(isBack: false)
        expect("a new day begins with no more than its own time: \(left); five minutes at once are taken off the next days: \(debt), \(share.left)", left == 15 && debt == 15 + 45 - 300 && share.left == debt + 3 && !share.isOpen)
    }

    for it in [notes, chords, keys, one, ear, mix, read] { it.flush() }

    /// Improvisation over whole songs; the list `Whole.songs` stands beside the check.
    func songs() {
        guard !Songs.all.isEmpty else { return print("     no songs beside the check: nothing of them was looked at") }
        // One's own ideas are open over one progression; check-ideas.swift has what comes before. Nothing is known of what the player plays.
        let none = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        (Repertoire.shared, Pieces.shared) = (Repertoire(none), Pieces(none))
        func opened() -> Course { let own = course(.solo); own.keep(own.path.first { Solo.way($0) == .tones }!, isKnown: true, steps: 0, due: 999); return own }
        let solo = opened(), chords = course(.chords), harmony = course(.harmony), leads = course(.leads), all = [Subject.solo: solo, .chords: chords, .harmony: harmony, .leads: leads]
        let isSong = { (item: String) in Songs.split(item) != nil }, before = Array(solo.path.prefix { !isSong($0) })
        func firm(_ course: Course, _ items: [String]) { for item in items { course.keep(item, isKnown: true, steps: 0, due: 999) } }
        expect("the areas of Improvisation: the ways over progressions, then the songs: \(solo.parts.joined(separator: " "))", Set(solo.parts.prefix(7)) == Set(SoloWay.allCases.filter { !$0.isOnSongs }.map(\.rawValue)) && solo.parts.suffix(3) == ["half", "varied", "chorus"])
        expect("the first song is item \(before.count + 1) of \(solo.path.count)", before.count > 7 && Set(solo.path).count == solo.path.count)
        expect("nothing of a song in the beginning", !solo.learning.contains(where: isSong))
        solo.startCheckUp()
        expect("no song in the check-up: \(solo.placement?.plan?.joined(separator: " ") ?? "none")", solo.placement?.plan?.count == 7 && solo.placement?.plan?.contains { SoloWay(rawValue: $0)?.isOnSongs == true } == false)
        for item in ["I-V-vi-IV:few:7", "I-V-vi-IV:tones:7"] { solo.placed(item, 1) }
        solo.finishPlacing()
        expect("nor is one taken as learned after it", !solo.path.contains { isSong($0) && solo[$0].stage != .waiting })

        // What waits.
        Songs.arrange(all, isStrict: true)
        expect("Automatic practice: without firm chords all songs wait", Songs.all.allSatisfy { solo.later.contains($0.item(.chorus)) && solo.later.contains($0.item(.half)) } && !solo.hasWork("chorus") && !solo.hasWork("half"))
        Songs.arrange(all, isStrict: false)
        let blues = Songs.first(Songs.all, [])!, place = blues.chords.map { chords.path.firstIndex(of: $0) ?? -1 }
        expect("by itself: then only the choruses do, for the first one, a blues", solo.later == Set(Songs.all.filter { $0.id != blues.id }.map { $0.item(.chorus) }))
        expect("it is \(blues.title), \(blues.bars) bars; its chords stand at \(place.map { $0 + 1 }.sorted()) in Chord notation", blues.isBlues && blues.bars == 12 && !place.contains(-1))
        firm(chords, Array(chords.path.prefix(8)))
        Songs.arrange(all, isStrict: true)
        expect("no other chorus before it, but tunes", !solo.hasWork("chorus") && solo.hasWork("half"))
        firm(solo, [blues.item(.chorus)])
        let known = Set(chords.path.prefix(8)), open = Songs.all.filter { Set($0.chords).isSubset(of: known) }
        for isStrict in [true, false] {
            Songs.arrange(all, isStrict: isStrict)
            expect("eight firm chords open \(open.count) songs, \(isStrict ? "in Automatic practice" : "by itself"): \(open.prefix(4).map(\.title).joined(separator: ", "))", !open.isEmpty && Set(solo.path.filter { isSong($0) && !solo.later.contains($0) }.map { $0.prefix { $0 != ":" } }) == Set((open + [blues]).map { Substring($0.id) }))
        }
        expect("a tune is not changed as a whole before its second half was", solo.hasWork("half") && !solo.hasWork("varied"))
        solo.focus(on: "half")
        let first = solo.learning.first(where: isSong), easiest = Songs.order(.half, .both).first { song in open.contains { $0.id == song.id } }!
        expect("the easiest of them comes first: \(first.map(solo.name) ?? "none")", first == easiest.item(.half))
        firm(solo, [easiest.item(.half)])
        expect("then that tune can be changed as a whole", solo.hasWork("varied"))
        solo.focus(on: "varied")
        expect("and is", solo.learning.first(where: isSong) == easiest.item(.varied))
        solo.focus(on: "chorus")
        expect("a chorus over the one whose chords and progressions come most: \(solo.learning.first(where: isSong).map(solo.name) ?? "none")", solo.learning.first(where: isSong) == Songs.order(.chorus, .both).first { song in open.contains { $0.id == song.id } }!.item(.chorus))

        // What comes sooner.
        let again = opened(), met = Songs.order(.half, .both).filter { song in open.contains { $0.id == song.id } }.last!
        leads.see(Songs.mark(met.id))
        firm(again, [blues.item(.chorus)])
        Songs.arrange([.solo: again, .chords: chords, .harmony: harmony, .leads: leads], isStrict: true)
        again.focus(on: "half")
        // As many come at once as the rule says, the others in the order of the path.
        let begun = again.learning.filter(isSong)
        expect("a tune that was met in Lead sheets is begun with the first \(begun.count), though it is the last of \(open.count): \(met.title)", begun.count < open.count && begun.contains(met.item(.half)))
        let ready = Songs.order(.chorus, .both).last { song in open.contains { $0.id == song.id } && !song.progressions.isEmpty }!, items = ready.progressions.compactMap { name in harmony.path.first { item in Harmony.key(item).map { "\(item.prefix { $0 != ":" }):\(Together.tonic($0))" } == name } }
        firm(harmony, items)
        Songs.arrange([.solo: again, .chords: chords, .harmony: harmony, .leads: leads], isStrict: true)
        again.focus(on: "chorus")
        let choruses = again.learning.filter(isSong), firmOnes = Songs.order(.chorus, .both).filter { song in open.contains { $0.id == song.id } && !song.progressions.isEmpty && Set(song.progressions).isSubset(of: Set(ready.progressions)) }
        expect("choruses over songs whose progressions are firm are begun first: \(choruses.map(again.name).joined(separator: ", "))", items.count == ready.progressions.count && choruses.count < open.count && Set(firmOnes.prefix(choruses.count).map { $0.item(.chorus) }).isSubset(of: Set(choruses)) && !firmOnes.isEmpty)
        let part = again.path.first(where: isSong)!
        again.played(harmony: part, share: 1)
        expect("a song has a tempo of its own: \(Int(again.tempo(harmony: Harmony.group(part)))) after \(Int(Double(Settings().solo.first) * Solo.pace(part)))", again.tempo(harmony: Harmony.group(part)) > Double(Settings().solo.first) * Solo.pace(part) - 0.01)
    }

    /// The left hand of one's own comes after tune and chords in the same key, whole tunes after that, and then the same from memory.
    func leadSheets() {
        let lead = course(.leads), free = LeadWay.allCases.filter { $0.group == .yours }
        func way(_ item: String) -> LeadWay { Leads.split(item)!.way }
        expect("lead sheets: three ways with a free left hand in \(Set(lead.path.filter { way($0) == .yours }).count) keys", free == [.yours, .whole, .heart] && free.allSatisfy { own in lead.path.filter { way($0) == own }.count == 15 })
        var first: [LeadWay: Int] = [:], early: [String] = [], begun: Set<String> = [], level: [Double] = []
        for number in 0..<1500 {
            let item = lead.next()
            if begun.insert(item).inserted {
                if let before = Leads.before(item), !lead.isFirm(before) { early.append(item) }
                if first[way(item)] == nil { first[way(item)] = number }
            }
            if way(item) == .yours, level.count < 200 { level.append(lead.tuneLevel(for: item)) }
            lead.played(harmony: item, share: Double.random(in: 0..<1) < 0.9 ? 1 : 0.6)
            if number % 12 == 11 { day += 1 }
        }
        expect("none before what goes before it \(early.prefix(3))", early.isEmpty)
        expect("all three come, one after the other: \(free.map { first[$0] ?? -1 }), tune and chords at \(first[.left] ?? -1)", free.allSatisfy { first[$0] != nil } && first[.left]! < first[.yours]! && first[.yours]! < first[.whole]! && first[.whole]! < first[.heart]!)
        expect("begins with the easiest tunes, whatever came before: \(level.first ?? 0), then up to \(level.max() ?? 0)", level.first == 1 && level.max()! > 2)

        // One tune learned by heart.
        let own = course(.leads), all: Set<String> = ["A", "B", "C"]
        expect("nothing learned yet: any tune", own.tuneByHeart(3, among: all) == nil)
        own.learn("A", "whole:3", share: 0.4)
        expect("a whole tune that did not go well is not one to learn by heart", own.tuneByHeart(3, among: all) == nil)
        own.learn("A", "whole:3", share: 1); day += 1; own.learn("B", "whole:3", share: 1)
        expect("the one that went well last, and only in its key", own.tuneByHeart(3, among: all) == "B" && own.tuneByHeart(-3, among: all) == nil && own.tuneByHeart(3, among: ["A"]) == "A")
        var hidden = [own.hidden(tune: "A", 3)]
        own.learn("A", "heart:3", share: 1); hidden.append(own.hidden(tune: "A", 3))
        expect("then the one that is furthest", own.tuneByHeart(3, among: all) == "A")
        while hidden.count < own.needed { own.learn("A", "heart:3", share: 1); hidden.append(own.hidden(tune: "A", 3)) }
        expect("more hidden each time: \(hidden.map { Int((100 * $0).rounded()) }) %", zip(hidden, hidden.dropFirst()).allSatisfy { $0 < $1 } && hidden.last == 1 && hidden.count == own.needed && own.hidden(tune: "B", 3) == 1 / Double(own.needed))
        let before = own.hidden(tune: "B", 3)
        own.learn("B", "heart:3", share: 0.5)
        expect("no more after one that went wrong; two on the page count both", own.hidden(tune: "B", 3) == before && own.hidden(tune: "B", 3, ahead: 1) > before)
        own.learn("A", "heart:3", share: 1)
        expect("all of it hidden, and right: no more to come", own.hidden(tune: "A", 3) == 1)
        expect("known by heart: the other one has its turn", own.tuneByHeart(3, among: all) == "B")
        own.flush()
        let again = Course(.leads, Settings(), root.appending(path: "\(number)")); again.today = { day }
        expect("the same after a restart", again.tuneByHeart(3, among: all) == "B" && again.hidden(tune: "A", 3) == 1)

        // Number charts: one key until one went well, then another one each time, and only keys whose chords are known.
        let charts = course(.leads); var signs: [Int] = []
        for share in [0.3, 0.3, 1] + Array(repeating: 0.9, count: 15) { signs.append(charts.chartKey { _ in true }); charts.played(harmony: "chart:0", share: share) }
        expect("number charts: one item, one key until it went well, then the others, the most frequent first \(signs)", charts.path.filter { way($0) == .chart } == ["chart:0"] && signs.prefix(3) == [0, 0, 0] && Set(signs[2..<17]).count == 15
               && zip(signs[2..<17], signs[3..<17]).allSatisfy { MusicKey.place(signs: $0) < MusicKey.place(signs: $1) } && signs[17] == 0)
        expect("only keys whose chords are known, and none known: the first one", (0..<5).allSatisfy { _ in charts.played(harmony: "chart:0", share: 1); return [-1, 0, 1].contains(charts.chartKey { abs($0) < 2 }) } && charts.chartKey { _ in false } == 0)

        // A check-up asks for no whole tune, and takes none as known.
        UserDefaults.standard.register(defaults: ["checkUp": true])
        let new = course(.leads); new.begin()
        var asked: [String] = []
        while new.isPlacing, asked.count < 200 { asked.append(new.next()); new.played(harmony: asked.last!, share: 1) }
        UserDefaults.standard.register(defaults: ["checkUp": false])
        expect("a check-up of \(asked.count) exercises, all right: \(asked.filter { way($0) == .yours }.count) with a free left hand, no whole tune asked or taken as known", !asked.contains { way($0).isWhole } && !new.path.contains { way($0).isWhole && new.isFirm($0) } && new.path.contains { !way($0).isWhole && new.isFirm($0) })

        // Only keys in which there is a tune whose chords are all firm in Chord notation.
        guard LeadBook.isThere else { print("       no tunes here: what waits for its chords is not checked"); return }
        let read = course(.chords), others = course(.leads), book = LeadBook.shared
        let none = Together.later(read, leads: others)
        expect("no chord firm: every key waits", none == Set(others.path))
        var opened: [(chords: Int, some: Int, whole: Int)] = []
        for round in 0..<4000 {
            read.answer(chord: read.next(), right: true, seconds: 1)
            if round % 60 == 59 { day += 1 }
            guard round % 400 == 399 else { continue }
            let later = Together.later(read, leads: others), knows = Together.knows(read), open = others.path.filter { !later.contains($0) }
            opened.append((read.path.filter(read.isFirm).count, open.filter { way($0) == .left }.count, open.filter { way($0) == .whole }.count))
            for item in open.filter({ [.left, .whole].contains(way($0)) }) {
                let sharps = Leads.split(item)!.sharps, some = book.known(book.takes(Leads(), whole: way(item).isWhole), sharps: sharps, knows)
                // Each of its symbols, spelled out, is firm.
                let odd = some.prefix(5).filter { place in LeadExercise(book.tunes[place.tune], book.music(place), .yours, sharps: sharps, tempo: 80)!.symbols.count == 0 }
                if some.isEmpty || !odd.isEmpty { expect("a key that is open has a tune: \(item)", false) }
            }
        }
        expect("firm chords, keys with eight bars, keys with a whole tune: \(opened)", zip(opened, opened.dropFirst()).allSatisfy { $0.some <= $1.some } && opened.last!.some > 0 && opened.last!.whole <= opened.last!.some)
        let from = clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID)
        for _ in 0..<50 { _ = Together.later(read, leads: others) }
        print("       what waits for its chords: \(Double((clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID) - from) / 500_000) / 100) ms of the processor")
    }
}
/// Ear beyond single notes: how rows go on, what waits for what, what an earlier version saved, and what is right.
@MainActor func rows(_ root: URL) {
    setvbuf(stdout, nil, _IOLBF, 0)
    var day = 200, number = 0
    func course(_ subject: Subject, _ settings: Settings = Settings()) -> Course {
        number += 1
        let course = Course(subject, settings, root.appending(path: "rows-\(number)"))
        course.today = { day }
        return course
    }
    func set(_ change: (inout Settings) -> Void) -> Settings { var own = Settings(); change(&own); return own }

    // Made up: as often as tunes take each step.
    var steps = [Int](repeating: 0, count: 13), all = 0, last: Int?, ends = 0
    for _ in 0..<4000 {
        let row = Steps.row(6, from: Array(48...83), with: Int.random(in: 55...76), after: last)
        if row.first == last { ends += 1 }
        last = row.last
        for (a, b) in zip(row, row.dropFirst()) where abs(a - b) <= 12 { steps[abs(a - b)] += 1; all += 1 }
    }
    let shares = steps.map { (1000 * Double($0) / Double(all)).rounded() / 10 }
    expect("made up: same note, half step ... octave in % \(shares), wanted \(Steps.shares)", ends == 0 && zip(shares, Steps.shares).allSatisfy { abs($0 - $1) < 3 } && shares[2] > shares[1] && shares[1] > shares[3])
    for pool in [[60, 64], [60, 64, 67], [60, 62, 64, 65, 67]] {
        let made = (0..<2000).map { _ in Steps.row(3, from: pool, with: pool[0]) }, same = made.flatMap { zip($0, $0.dropFirst()).map { $0 == $1 } }
        expect("of \(pool.count) notes: all of them, never three times the same, \(100 * same.filter { $0 }.count / same.count) % follow themselves", Set(made.joined()) == Set(pool) && made.allSatisfy { $0.contains(60) && Set($0).count > 1 } && Double(same.filter { $0 }.count) / Double(same.count) < 0.2)
    }

    // Several at once, made up from the notes that are known.
    let whole = Array(48...83), items = Settings().noteItems.filter(EarRow.isTogether)
    /// Each question is what its item says, with known notes only.
    func fits(_ item: String, _ row: EarRow, _ pool: [Int]) -> Bool {
        let parts = item.split(separator: ":").map(String.init), count = Int(parts.last!)!, keys = row.moments.map { $0.map(\.key) }
        guard Set(row.notes).isSubset(of: Set(pool)), keys.allSatisfy({ $0 == $0.sorted() && Set($0).count == $0.count }), row.item == item, !"pm".contains(item.first!) || EarRow.isNear(keys) else { return false }
        switch parts[0] {
        case "p": return keys.count == count && keys.allSatisfy { $0.count == 2 && (["third": [3, 4], "octave": [12], "sixth": [8, 9]][parts[1]] ?? Array(1...12)).contains($0[1] - $0[0]) }
        case "m": return keys.count == count && keys.contains { $0.count == 1 } && keys.contains { parts[1] == "pair" ? $0.count == 2 : $0.count > 2 }
        case "b": return keys.count == count && keys.contains { $0.count >= Int(parts[1])! / 10 + Int(parts[1])! % 10 }
        default: return keys.count > count && !row.sounds.isEmpty && Set(row.sounds.map(\.key)) == Set(row.notes)
        }
    }
    var wrong: [String] = []
    for item in items where !item.hasPrefix("r") {
        for pool in [whole, whole.filter { Written(key: $0).alter == 0 }] {
            for _ in 0..<20 { if let row = EarRow.made(item, from: pool), fits(item, { var own = row; own.item = item; return own }(), pool) { continue }; wrong.append(item) }
        }
    }
    expect("made up: \(items.count - 3) items, on all keys and on the white ones; not so: \(wrong)", wrong.isEmpty && items.count == 36)

    // What waits for what.
    func firm(_ course: Course, _ items: [String]) { for item in items { course.answer(chord: item, right: true, seconds: 1) } }
    /// Learned as far as the drill goes: so many right answers, each at its time.
    func learn(_ course: Course, _ items: [String]) {
        for _ in 0..<60 where !items.allSatisfy(course.isFirm) { firm(course, items); firm(course, Array(repeating: "none", count: 20)) }
    }
    /// Ear with these items known, its check-up long ago, as version 36 saved it.
    func saved(_ items: [String]) -> URL {
        number += 1
        let folder = root.appending(path: "rows-\(number)"), item: [String: Any] = ["stage": "known", "steps": 7, "when": 0, "due": day + 5, "gap": 8, "misses": 0, "since": 0, "shown": true]
        try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try! JSONSerialization.data(withJSONObject: ["version": 3, "asked": 4000, "times": [1.0], "seen": [], "isPlaced": true, "ladder": 3, "items": Dictionary(uniqueKeysWithValues: items.map { ($0, item) })] as [String: Any])
            .write(to: folder.appending(path: "notes.json"))
        return folder
    }
    func read(_ folder: URL, _ settings: Settings) -> Course { let own = Course(.notes, settings, folder); own.today = { day }; return own }
    let settings = Settings(), first = course(.notes), notes = first.path.filter { Int($0) != nil }, rows = (2...8).map { "x\($0)" }, others = first.path.filter { Quiz.kind($0) != nil }
    expect("a row waits for three notes, pairs for twelve", first.waits("x2") && first.waits("p:third:2") && !first.waits("65"))
    expect("all that is waited for is in the path, and nothing but the new steps and rows waits: \(others.count) other questions", first.path.allSatisfy { EarRow.needs($0).items.allSatisfy(first.path.contains) } && !others.contains(where: first.waits))
    // Each case has an Ear of its own, where the notes and rows are known, and these.
    func waits(_ item: String, _ heard: [String], _ settings: Settings = Settings()) -> Bool { read(saved(notes + rows + heard), settings).waits(item) }
    expect("octaves at once are known, thirds are not: rows of octaves come, those of thirds wait", !waits("p:octave:2", ["interval:t12"]) && waits("p:third:2", ["interval:t12"]) && waits("p:octave:2", []))
    expect("thirds known, too: they come, longer rows of them and both hands wait", !waits("p:third:2", ["interval:t3", "interval:t4"]) && waits("p:third:3", ["interval:t3", "interval:t4"]) && waits("b:12:1", ["interval:t3", "interval:t4"]))
    var off = settings; off.leavesAreas = true; off.practiceWithoutAreas = [Area(subject: .notes, part: "interval").id]
    expect("intervals switched off in Automatic practice: thirds do not wait", !waits("p:third:2", [], off))
    var limited = settings; limited.heard.limited = true; limited.heard.kinds = [.chord]
    expect("only chords chosen: thirds do not wait", !waits("p:third:2", [], limited))
    // Everything known but what waits: single notes go on with that, and Automatic practice finds nothing to do in them, or something else.
    let stuck = read(saved(notes + rows + ["p:third:2", "p:octave:2"] + others.filter { !$0.hasPrefix("interval:t") }), settings); stuck.focus(on: "")
    var asked: Set<String> = [], previous: [Int] = []
    for _ in 0..<200 { let row = stuck.question(after: previous); previous = row.notes; asked.insert(row.item) }
    let waiting = stuck.items(.waiting).filter(EarRow.isTogether)
    expect("known but for \(waiting.count) that wait: 200 more questions, none of them of these", !waiting.isEmpty && waiting.allSatisfy(stuck.waits) && asked.isDisjoint(with: waiting) && asked.count > 10)
    expect("Automatic practice: single notes have work only while something is due or learned", stuck.hasWork("") == (!stuck.due.isEmpty || !stuck.items(.learning).filter { stuck.part(of: $0) == "" }.isEmpty))
    learn(stuck, others.filter { $0.hasPrefix("interval:t") })
    expect("intervals learned: what waited comes in: \(stuck.learning)", stuck.items(.waiting).filter(EarRow.isTogether).count < waiting.count && stuck.hasWork(""))
    // All of it, in the order of the path, by someone who always answers right.
    let player = course(.notes)
    var came: [String] = [], questions = 0
    previous = []
    while player.items(.waiting).contains(where: EarRow.isTogether), questions < 20000 {
        if questions % 300 == 0 { day += 1 }
        let next = player.next(not: previous.last.map { "\($0)" })
        if Quiz.kind(next) != nil { player.answer(heard: next, right: true, seconds: 1) } else {
            let row = player.question(next, after: previous); previous = row.notes
            if row.isNew { player.shown(row.item) } else { player.answer(row, row.notes, isRight: true, seconds: 1) }
        }
        questions += 1
        came += player.path.filter { Quiz.kind($0) == nil && player[$0].stage != .waiting && !came.contains($0) }
    }
    let own = player.path.filter { Quiz.kind($0) == nil }
    expect("with all other questions in turns: all \(own.filter(EarRow.isTogether).count) with several notes at once came in after \(questions) questions", !player.items(.waiting).contains(where: EarRow.isTogether))
    let places = came.enumerated().map { $0.offset - own.firstIndex(of: $0.element)! }
    print("    farthest from its place in the path: \(places.map(abs).max() ?? 0); the first with more at once: \(came.firstIndex(where: EarRow.isTogether).map { "\($0) \(came[$0])" } ?? "none")")

    // All that version 36 has, checked up and known.
    UserDefaults.standard.set(true, forKey: "checkUp")
    let kept = read(saved(notes + rows + others), settings); kept.begin()
    expect("an earlier version's progress: \(kept.items(.known).count) known, no second check-up, new ones come in: \(kept.learning)", kept.items(.known).count == 43 + others.count && !kept.isPlacing && !kept.awaitsPlacement && !kept.learning.isEmpty && kept.learning.allSatisfy(EarRow.isTogether))
    UserDefaults.standard.removeObject(forKey: "checkUp")

    // The first times: the first note stands there, and it is heard twice; then neither.
    let ways = course(.notes); ways.focus(on: ""); learn(ways, notes + ["x2", "x3", "x4"] + others.filter { $0.hasPrefix("interval:t") })
    var seen: [Int: (given: Bool, twice: Bool)] = [:]
    for _ in 0..<4000 where seen.count < 4 {
        let row = ways.question(after: previous), state = ways[row.item]; previous = row.notes
        if row.item.hasPrefix("p:"), state.stage == .learning { seen[min(3, state.steps)] = (row.isGiven, row.isTwice) }
        ways.answer(row, row.notes, isRight: true, seconds: 1)
    }
    expect("pairs: the first note stands there once, twice it sounds twice \(seen.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" })", seen[0]?.given == true && seen[0]?.twice == true && seen[1]?.given == false && seen[1]?.twice == true && seen[2]?.given == false && seen[2]?.twice == false)

    // What is right.
    /// Each key goes up when the next but so many come down; nothing: all stay down.
    func strokes(_ keys: [Int], held: Int? = nil) -> [EarRow.Stroke] {
        keys.indices.map { index in
            let up = held.map { index + 1 + $0 }
            return EarRow.Stroke(key: keys[index], up: up ?? keys.count < keys.count ? up : nil)
        }
    }
    func row(_ keys: [[Int]], _ item: String = "p:third:2") -> EarRow { EarRow(keys.map { $0.map(Written.init) }, item: item) }
    let pairs = row([[60, 64], [62, 65]])
    expect("pairs: right in any order inside of each", pairs.judge(strokes([60, 64, 62, 65])).isRight && pairs.judge(strokes([64, 60, 65, 62], held: 1)).isRight && pairs.judge(strokes([60, 64, 62, 65], held: 1)).share == 1)
    let mixedUp = pairs.judge(strokes([60, 62, 64, 65])), broken = pairs.judge(strokes([60, 64, 62, 65], held: 0)), higher = pairs.judge(strokes([72, 76, 74, 77])), slip = pairs.judge(strokes([60, 64, 62, 66]))
    expect("wrong: across the pairs, one after the other, another octave, one key", !mixedUp.isRight && !broken.isRight && broken.isApart && !higher.isRight && higher.isShifted && !slip.isRight && !slip.isApart && !slip.isShifted && slip.hits == [true, true, true, false])
    let line = EarRow([60, 62, 60], item: "x3")
    expect("a row: only in its order", line.judge(strokes([60, 62, 60], held: 0)).isRight && !line.judge(strokes([60, 60, 62])).isRight && line.judge(strokes([48, 50, 48])).isShifted)
    let bar = row([[48, 64], [67], [55, 65], [64], [48, 52, 60]], "r:1"), keys = [48, 64, 67, 55, 65, 64, 48, 52, 60]
    let one = bar.judge(strokes([48, 64, 67, 55, 65, 64, 48, 53, 60], held: 0)), two = bar.judge(strokes([48, 63, 67, 55, 65, 64, 48, 53, 60])), less = bar.judge(strokes([48, 64, 67, 55, 65, 64, 48, 52])), more = bar.judge(strokes([48, 64, 66, 67, 55, 65, 64, 48, 52]))
    expect("bars of a piece: 85 % are enough; one of nine wrong \(one.share), two wrong \(two.share), one missing \(less.share), one too many and one missing \(more.share)", bar.judge(strokes(keys)).share == 1 && one.isRight && !two.isRight && less.isRight && more.isRight)

    // With the app's own music, where there is some.
    guard CommandLine.arguments.count > 2 else { return print("    no folder with music: real rows not run") }
    let files = (try? FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: CommandLine.arguments[2]), includingPropertiesForKeys: nil)) ?? []
    func read(_ end: String) -> [URL] { files.filter { $0.pathExtension == end }.map { $0.resolvingSymlinksInPath() }.sorted { $0.path < $1.path } }
    let music = EarMusic.shared, library = Library(read("scores"))
    music.take(EarMusic.lines(of: LeadBook(read("leads"))))
    music.take(library, EarMusic.easy(library))
    for (name, pool) in [("five notes", [60, 62, 64, 65, 67]), ("C4 to C5", Array(60...72)), ("all", whole)] {
        for count in [3, 5, 8] {
            let rows = (0..<300).compactMap { _ in music.row(count, from: pool, with: pool.randomElement()!, after: 60) }, same = rows.flatMap { zip($0.notes, $0.notes.dropFirst()).map { $0 == $1 } }
            expect("from tunes, \(name), \(count) in a row: \(rows.count / 3) %, of \(Set(rows.compactMap(\.title)).count) tunes, \(100 * same.filter { $0 }.count / max(1, same.count)) % follow themselves", rows.count > 270 && rows.allSatisfy { $0.notes.count == count && Set($0.notes).isSubset(of: Set(pool)) && $0.notes[0] != 60 && Set($0.notes).count > 1 })
        }
    }
    expect("not from three notes, nor rows of two", music.row(3, from: [60, 64, 67], with: 60, after: nil) == nil && music.row(2, from: whole, with: 60, after: nil) == nil)
    for item in items {
        let rows = (0..<25).compactMap { _ in music.row(item, from: whole, most: 4 + 4 * Int(item.split(separator: ":").last!)!) }, titles = Set(rows.compactMap(\.title)), bad = rows.filter { !fits(item, $0, whole) }
        expect("\(item): \(rows.filter { $0.title != nil }.count) of 25 from \(titles.count) extracts, \(rows.map(\.notes.count).min() ?? 0) to \(rows.map(\.notes.count).max() ?? 0) notes", rows.count == 25 && bad.isEmpty)
        if let own = bad.first { print("      ", own.moments.map { $0.map(\.key) }, own.title ?? "made up") }
    }
    expect("with extracts the path ends with bars of pieces", course(.notes).path.suffix(4) == ["x8", "r:1", "r:2", "r:4"])
    music.take([]); music.take(library, [])
}
MainActor.assumeIsolated { go() }
print(bad == 0 ? "all checks passed" : "\(bad) BAD"); exit(bad == 0 ? 0 : 1)
