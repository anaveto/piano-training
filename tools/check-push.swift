// Checks how the speed is pushed: slowly at first, faster until the first mistake, back before it for the clean ones, put away until the
// next day; through the keys, all at one tempo, then the ones with a mistake by themselves until they are past the wall.
//   swiftc -O -swift-version 5 -o check-push check-push.swift(as main.swift) no-passages.swift no-tunes.swift ../PianoTraining/{Music,Scale,Swing,Evenness,Push,Kept,Day,Shade,Expression,Bank,ChordTypes,ChordOrder,Technique,Leaps,TechniqueForms,Rhythm,Harmony,Styles,OwnChords,Accompaniment,Voicing,Quiz,Finding,Theory,TheoryOrder,KeyOrder,Harmonising,Solo,SoloSong,Ideas,SameTune,Song,Lead,Transposing,SongOrder,Sheet,SheetSigns,SheetNotation,SheetEdit,Signs,TechniqueNotation,Engraver,Sparing,Others,Fingers,Fingering,FingerOrder,Wall,Performing,Library,Recall,Shift,SkillMap,Course,Statistics,EarRows,Areas,Figures,FirstSteps,OwnPlaying,Pieces,Placement,NoteLog,Notices,OwnVerdict,Slips,Repertoire,Practice,Books,WorkTime}.swift; ./check-push
import Foundation
import os

let log = Logger(OSLog.disabled)

var bad = 0
func say(_ ok: Bool, _ text: String) { if !ok { bad += 1 }; print(ok ? "ok " : "BAD", text) }
let names = [7: "C", 8: "G", 6: "F", 9: "D", 5: "B♭", 10: "A", 4: "E♭", 11: "E", 3: "A♭", 12: "B", 2: "D♭", 13: "F♯", 1: "G♭", 14: "C♯", 0: "C♭"]

struct Day { var plays: [(key: Int, tempo: Int)] = [], texts: [String] = [], climb: Climb! }
/// One exercise through one day; in each key the player is clean as long as it is no faster than `limits` says.
@MainActor func play(_ speeds: Speeds, _ push: Push, _ keys: [Int] = [7], start: Int = 60, can limits: (Int) -> Int, also: ((Int, Climb) -> Climb.Turn?)? = nil) -> Day? {
    guard var climb = speeds.climb("a", keys, start: start, push) else { return nil }
    var out = Day()
    while !climb.isOver, out.plays.count < 1000 {
        let (key, tempo) = (climb.key, climb.tempo), turn = also?(out.plays.count, climb) ?? (tempo > limits(key) ? .mistake : .clean)
        out.plays.append((key, tempo))
        out.texts.append(climb.count(turn, push, name: { names[$0]! }))
        _ = speeds.keep(climb, of: "a", clean: turn == .clean ? (key, tempo) : nil)
    }
    out.climb = climb
    return out
}

/// The same with so many on the page, put there as if all before them were clean; each counts in its own key at the tempo it comes with.
@MainActor func play(_ speeds: Speeds, _ push: Push, _ keys: [Int], start: Int = 60, onPage: Int, isNew: Bool = false, can limits: (Int) -> Int, also: (Int) -> Bool = { _ in false }) -> (day: Day, beside: Int, after: Int)? {
    guard var climb = speeds.climb("a", keys, start: start, isNew: isNew, push) else { return nil }
    var out = Day(), page: [Int] = [], beside = 0, after = 0
    while out.plays.count < 1000 {
        var way = climb
        for key in page { _ = way.count(.clean, of: key, at: way.standing(key, push).tempo, push) }
        while page.count < onPage, !way.isOver { page.append(way.key); _ = way.count(.clean, of: way.key, at: way.tempo, push) }
        if page.isEmpty { break }
        let key = page.removeFirst(), next = climb.standing(key, push), turn = next.tempo > limits(key) || also(out.plays.count) ? Climb.Turn.mistake : .clean
        if climb.isOver { after += 1 } else {
            out.plays.append((key, next.tempo))
            if !next.isNext { beside += 1 }
        }
        out.texts.append(climb.count(turn, of: key, at: next.tempo, push, name: { names[$0]! }))
        _ = speeds.keep(climb, of: "a", clean: turn == .clean ? (key, next.tempo) : nil)
    }
    out.climb = climb
    return (out, beside, after)
}

@MainActor var now = 0

/// As it goes: the new keys open one after the other. `onPage`: so many stand there, put there as if all before them were clean. Days of it until `days` are over.
@MainActor func opening(_ keys: [Int], _ push: Push, days: Int, onPage: Int = 1, start: Int = 60, goesOn: Bool = false, can limits: (Int, Int) -> Int, slips: Double = 0) -> (days: [[(key: Int, tempo: Int)]], texts: [String], speeds: Speeds) {
    let speeds = Speeds(isKept: false)
    var out: [[(key: Int, tempo: Int)]] = [], texts: [String] = []
    speeds.today = { out.count }
    while out.count < days {
        // As Course does (Climbing.swift, `some`).
        let walls = speeds.walls["a"] ?? [:], new = keys.filter { speeds.last["a:\($0)"] == nil }, opens = walls.isEmpty && !new.isEmpty
        var plays: [(key: Int, tempo: Int)] = [], page: [Int] = []
        if var climb = speeds.climb("a", !walls.isEmpty ? keys.filter { walls[$0] != nil } : opens ? new : keys, start: start, isNew: opens, opens: opens, goesOn: goesOn && new.count == keys.count, push) {
            while plays.count < 2000 {
                var way = climb
                for key in page { _ = way.count(.clean, of: key, at: way.standing(key, push).tempo, push) }
                while page.count < onPage, !way.isOver { page.append(way.key); _ = way.count(.clean, of: way.key, at: way.tempo, push) }
                if page.isEmpty { break }
                let key = page.removeFirst(), next = climb.standing(key, push), isClean = next.tempo <= limits(key, out.count) && Double.random(in: 0..<1) >= slips
                if !climb.isOver { plays.append((key, next.tempo)) }
                texts.append(climb.count(isClean ? .clean : .mistake, of: key, at: next.tempo, push, name: { names[$0]! }))
                _ = speeds.keep(climb, of: "a", clean: isClean ? (key, next.tempo) : nil)
                // As the page does (SightReader, `relay`): what comes now takes the place of what stands there.
                if climb.opens == true, !climb.isOver, let there = page.first, there != climb.key { page = [] }
            }
        }
        out.append(plays)
    }
    return (out, texts, speeds)
}

@MainActor func open() {
    let push = Push(), keys = [7, 8, 6, 9, 5, 10, 4, 11, 3, 12, 2, 13, 1, 14, 0]
    // Not clean at 60 in C: ten days of C alone, short ones; then it goes, and the next key comes on the day after.
    for onPage in 1...3 {
        let slow = opening(keys, push, days: 14, onPage: onPage) { _, day in day < 10 ? 40 : 200 }
        print("     ", slow.days.map { "\($0.map { "\(names[$0.key]!) \($0.tempo)" }.joined(separator: " "))" }.prefix(3), slow.texts.prefix(3))
        let alone = slow.days.prefix(11)
        say(alone.allSatisfy { !$0.isEmpty && Set($0.map(\.key)) == [7] && $0.count <= 12 }, "as it goes, \(onPage) on the page: not clean at 60 in C, and C alone comes for \(alone.count) days, \(alone.map(\.count)) times a day")
        say(slow.days[0].prefix(2).map(\.tempo) == [60, 60] && slow.days[10].last!.tempo == 60, "two tries at 60, and up to 60 again before another key comes")
        say(slow.days[11].first! == (8, 60) && Set(slow.days[11].map(\.key)) == Set(keys.dropFirst()) && slow.days[11].count == 14 && Set(slow.days[12].map(\.key)) == Set(keys), "then the other keys in one go, each once at 60, and all 15 the day after")
        // Each new key right at once: all of them in one go, on the first day; where a day holds it, on from there.
        for goesOn in [false, true] {
            let all = opening(keys, push, days: 1, onPage: onPage, goesOn: goesOn) { _, _ in 100 }.days[0]
            say(all.prefix(15).map(\.key) == keys && all.prefix(15).allSatisfy { $0.tempo == 60 } && (goesOn ? all.count > 15 && all[15].tempo > 60 && all.contains { $0.tempo > 100 } : all.count == 15), "who can plays all 15 keys at once\(goesOn ? " and goes on faster" : ""): \(all.count) times in all")
        }
        // The fourth key does not go: those after it wait, those before it are not asked again until all go.
        let some = opening(keys, push, days: 5, onPage: onPage) { key, day in key == 9 && day == 0 ? 45 : 90 }
        say(Set(some.days[0].map(\.key)) == Set(keys.prefix(4)) && Set(some.days[1].map(\.key)) == [9] && Set(some.days[2].map(\.key)) == Set(keys.dropFirst(4)) && Set(some.days[3].map(\.key)) == Set(keys),
            "D does not go: \(some.days.prefix(4).map { Set($0.map(\.key)).count }) keys on the first four days, D alone on the second")
        say(some.texts.contains { $0.contains("no other key today") } && some.texts.contains { $0.hasSuffix("new keys: rests until tomorrow") }, "and the page says so")
    }
    // Where something new begins: at 60, or at 60 % of what is expected; how many rounds it takes from there up to 120.
    func rounds(_ start: Double) -> Int { var climb = Climb(day: 0, keys: [7], start: Int(start), push), count = 0; while climb.tempo < 120 { _ = climb.count(.clean, push); count += 1 }; return count }
    let firsts = [0, 74, 100, 120, 160, 200].map { push.first(60, expected: $0) }
    say(firsts == [60, 60, 60, 72, 96, 120], "a new one begins at \(firsts.map { Int($0) }) where 0, 74, 100, 120, 160 and 200 are expected; up to 120 in \(firsts.map(rounds)) rounds")
    // Not clean at 60 where the check-up found less: halfway down to it each time, then there, then step by step; it stays where it is clean. What was found is right, too low, too high, just
    // below 60, or nothing. One key that opens, one by itself as a rhythm has, and all keys at once.
    for (known, able, wanted) in [(20, 20, [40, 30, 25, 20]), (20, 27, [40, 30, 25]), (20, 45, [40]), (40, 34, [50, 40, 37, 34]), (58, 50, [56, 52, 48]), (45, 45, [52, 45]), (nil, 42, [56, 52, 48, 44, 41])] as [(Int?, Int, [Int])] {
        for (name, some, opens) in [("a new key", keys, true), ("one by itself", [7], false), ("all keys", keys, false)] {
            let speeds = Speeds(isKept: false)
            var days: [[Int]] = [], first: [Int] = []
            for day in 0..<2 {
                speeds.today = { day }
                guard var climb = speeds.climb("a", day == 0 ? some : [7], start: 60, isNew: day == 0, opens: opens && day == 0, known: known, push) else { break }
                var tempos: [Int] = []
                while !climb.isOver, tempos.count < 400 {
                    let (key, tempo) = (climb.key, climb.tempo), isClean = tempo <= able
                    tempos.append(tempo)
                    if day == 0, key == 7, climb.isAlone { first.append(tempo) }
                    _ = climb.count(isClean ? .clean : .mistake, push); _ = speeds.keep(climb, of: "a", clean: isClean ? (key, tempo) : nil)
                }
                days.append(tempos)
            }
            // The next day goes on from the last tempo that failed: up to what can be played, with one mistake.
            say(first == wanted + Array(repeating: wanted.last!, count: push.fallen) && days.count == 2 && days[1].filter { $0 > able }.count == 1 && days[1].max()! < 60,
                "\(name), \(known.map { "\($0)" } ?? "nothing") known, \(able) can be played: after 60, 60 come \(first), \(days[0].count) times in all; the next day \(days.count > 1 ? days[1] : [])")
        }
    }
    // With slips, on a page of one to three, from the slowest and from a fast first tempo: each key gets its turn in the end, none is lost, and no day is long before all go.
    for (onPage, start, slips) in [(1, 60, 0.03), (2, 60, 0.03), (3, 60, 0.03), (3, 60, 0.15), (2, 20, 0.05), (3, 240, 0.05)] {
        var longest = 0, late = 0
        for _ in 0..<60 {
            let run = opening(keys, push, days: 60, onPage: onPage, start: start, can: { _, day in start + 2 * day }, slips: slips)
            let done = run.days.firstIndex { day in Set(day.map(\.key)).count == 15 && day.count > 15 } ?? 99
            longest = max(longest, run.days.prefix(done).map(\.count).max() ?? 0); late = max(late, done)
            if !keys.allSatisfy({ run.speeds.last["a:\($0)"] != nil }) { late = 100 }
        }
        say(late < 60 && longest < 80, "slips in \(Int(100 * slips)) %, from \(start), \(onPage) on the page: all keys go after \(late) days at most, the longest day before that \(longest) times")
    }
}

@MainActor func run() {
    let push = Push()
    // One key by itself.
    let one = Speeds(isKept: false)
    one.today = { now }
    let first = play(one, push) { _ in 120 }!, tempos = first.plays.map(\.tempo), way = tempos.dropLast(push.again)
    print("     ", tempos, first.texts.last!)
    say(tempos[0] == 60 && zip(way, way.dropFirst()).allSatisfy { $1 > $0 }, "one key: slowly at first, faster step by step")
    say(way.filter { $0 > 120 }.count == 1 && way.last! > 120, "the first mistake is the limit: nothing faster after it")
    say(Array(tempos.suffix(push.again)) == Array(repeating: way.dropLast().last!, count: push.again), "back to the last clean tempo, clean \(push.again) times")
    say(one.rests("a", 7) && play(one, push) { _ in 120 } == nil, "put away: no second time on the same day")
    now = 1
    let second = play(one, push) { _ in 126 }!
    print("     ", second.plays.map(\.tempo), second.texts.last!)
    say(second.plays[0].tempo == Int((0.6 * Double(first.climb.limit!)).rounded()) && second.climb.reached[7]! >= tempos.last!, "the next day it comes again, at 60 % of the limit of \(first.climb.limit!), and up to where it was or beyond")
    now = 2
    let slip = play(one, push, can: { _ in 126 }) { _, climb in climb.isAlone && climb.left == 1 && climb.tempo > 110 ? .mistake : nil }!
    print("     ", slip.plays.map(\.tempo), slip.texts.suffix(4))
    say(slip.climb.isOver && slip.plays.suffix(push.again).allSatisfy { $0.tempo == slip.plays.last!.tempo } && slip.plays.last!.tempo < slip.climb.clean!, "a mistake before the limit: slower, and clean \(push.again) times there")
    now = 5
    let slow = play(one, push) { _ in 40 }!, falling = slow.plays.map(\.tempo).prefix { $0 > 40 }, there = slow.plays.map(\.tempo).dropFirst(falling.count)
    print("     ", slow.plays.map(\.tempo), slow.texts)
    say(falling.count > 1 && zip(falling, falling.dropFirst()).allSatisfy { $1 < $0 && Double($1) > 0.9 * Double($0) } && Set(there).count == 1 && there.count == 1 + push.fallen,
        "not clean at the start: slower step by step until it is, then \(push.fallen) more there and away")
    now = 6
    let after = play(one, push) { _ in 70 }!
    say(after.plays[0].tempo == Int((0.6 * Double(falling.last!)).rounded()), "the next day it begins at 60 % of the slowest tempo that was not clean")
    now = 7
    let shaky = play(one, push, can: { _ in 50 }) { place, _ in place == 0 || place == 3 ? .mistake : nil }!
    print("     ", shaky.plays.map(\.tempo), shaky.texts)
    say(shaky.climb.isOver && shaky.plays.suffix(1 + push.fallen).allSatisfy { $0.tempo == shaky.plays.last!.tempo } && shaky.plays.last!.tempo < shaky.plays[3].tempo, "a mistake there: one step slower, and all of them again")
    now = 8
    var own = one.climb("a", [7], start: 60, most: 120, push)!, text = ""
    for _ in 0..<50 where !own.isOver { text = own.count(.clean, push) }
    say(own.clean == 120 && own.limit == nil, "never a mistake up to the fastest that is wanted: \(text)")

    // The user's example: broken octaves through all keys; A♭ and B fail.
    let keys = [7, 8, 6, 9, 5, 10, 4, 11, 3, 12, 2, 13, 1, 14, 0], all = Speeds(isKept: false)
    var ability = Dictionary(uniqueKeysWithValues: keys.map { ($0, $0 == 3 || $0 == 12 ? 88 : 125) })
    all.today = { now }
    now = 10
    func rounds(_ day: Day) -> String {
        var out: [(tempo: Int, keys: [Int])] = []
        for play in day.plays { if out.last?.tempo == play.tempo { out[out.count - 1].keys.append(play.key) } else { out.append((play.tempo, [play.key])) } }
        return out.map { "\($0.tempo): \($0.keys.count == keys.count ? "all" : $0.keys.map { names[$0]! }.joined(separator: " "))" }.joined(separator: " | ")
    }
    let begin = play(all, push, keys) { ability[$0]! }!
    print("     ", rounds(begin)); print("     ", begin.texts.filter { !$0.hasSuffix("clean at \($0.split(separator: " ").last!)") }.joined(separator: " / "))
    let limit = begin.climb.limit!, through = begin.plays.prefix { $0.tempo != limit }, alone = begin.plays.drop { $0.tempo != limit }.dropFirst(keys.count)
    let evenly = stride(from: 0, to: through.count, by: keys.count).allSatisfy { first in
        let own = begin.plays[first..<first + keys.count]
        return Set(own.map(\.tempo)).count == 1 && own.map(\.key) == keys
    }
    say(through.count % keys.count == 0 && evenly, "all keys at one tempo, then all of them faster")
    say(begin.plays.filter { $0.tempo == limit }.map(\.key) == keys && begin.climb.failed == [3, 12], "at the wall of \(limit) all keys are heard: A♭ and B fail")
    let prior = begin.climb.clean!, isUnder = alone.allSatisfy { $0.tempo <= prior }, isBack = [3, 12].allSatisfy { key in alone.filter { $0.key == key }.suffix(push.again).allSatisfy { $0.tempo == prior } }
    say(Set(alone.map(\.key)) == [3, 12] && alone.first!.tempo < prior && isUnder && isBack, "only these two alone, from \(alone.first!.tempo) back up to \(begin.climb.clean!), before the point of failure")
    say(play(all, push, keys) { ability[$0]! } == nil && begin.climb.isOver, "then it is put away for the day")
    now = 11
    let next = play(all, push, keys) { ability[$0]! }!
    print("     ", rounds(next), next.texts.last!)
    say(Set(next.plays.map(\.key)) == [3, 12] && next.climb.stand == [3: limit, 12: limit], "the next day only A♭ and B; not past the wall yet")
    now = 12
    ability[3] = 97
    let past = play(all, push, keys) { ability[$0]! }!
    print("     ", rounds(past), past.texts.last!)
    say(Set(past.plays.map(\.key)) == [3, 12] && Set(past.climb.stand.keys) == [12], "A♭ gets past it, B does not")
    now = 13
    ability[12] = 97
    let last = play(all, push, keys) { ability[$0]! }!
    print("     ", rounds(last), last.texts.last!)
    say(Set(last.plays.map(\.key)) == [12] && last.climb.stand.isEmpty && play(all, push, keys) { ability[$0]! } == nil, "then only B, until it is past it too; the others wait for the next day")
    now = 14
    ability[13] = 108
    let again = play(all, push, keys) { ability[$0]! }!
    print("     ", rounds(again), again.texts.last!)
    say(Array(again.plays.prefix(keys.count).map(\.key)) == keys && again.climb.limit! >= limit && !again.climb.failed.isEmpty, "all keys come back and find the next wall, \(again.climb.limit!): \(Climb.list(again.climb.failed.map { names[$0]! }))")

    // Stopped in the middle, and gone on with on the same day or the next one.
    now = 15
    // The start is too fast for all, then only for two of them.
    let fast = Speeds(isKept: false)
    fast.today = { now }
    let hard = play(fast, push, keys, start: 100) { $0 == 12 ? 60 : 80 }!, parts = Dictionary(grouping: hard.plays, by: \.key).mapValues { $0.map(\.tempo) }
    print("     ", rounds(hard)); print("     ", hard.texts.prefix(6).joined(separator: " / "))
    say(hard.climb.isOver && keys.allSatisfy { key in parts[key]!.suffix(1 + push.fallen).allSatisfy { $0 == parts[key]!.last! && $0 <= (key == 12 ? 60 : 80) && Double($0) > 0.9 * (key == 12 ? 60 : 80) } } && hard.climb.stand.isEmpty,
        "a start too fast for all keys: each falls to where it is clean, \(hard.plays.count) plays in all; the next day all of them again")
    let two = Speeds(isKept: false)
    two.today = { now }
    let some = play(two, push, keys, start: 100) { $0 == 3 || $0 == 12 ? 80 : 125 }!
    print("     ", rounds(some))
    say(some.plays.prefix(15).map(\.key) == keys && Set(some.plays.dropFirst(15).map(\.key)) == [3, 12] && some.climb.stand == [3: 100, 12: 100], "too fast for two keys only: all are heard, then these two fall")
    now = 20
    let cut = Speeds(isKept: false)
    cut.today = { now }
    var part = cut.climb("a", keys, start: 60, push)!
    for _ in 0..<20 { let (key, tempo) = (part.key, part.tempo); _ = part.count(.clean, push); _ = cut.keep(part, of: "a", clean: (key, tempo)) }
    say(cut.climb("a", keys, start: 60, push) == part && !cut.rests("a", 7), "stopped in the middle: goes on from there on the same day")

    // Broken off on the way down: 49 and 42 were clean once, everything else was not (Rhythm, 2026-12-27).
    now = 30
    let fell = Speeds(isKept: false), order: [Climb.Turn] = [.mistake, .mistake, .clean, .mistake, .mistake, .clean] + Array(repeating: .mistake, count: 6)
    fell.today = { now }
    func turns(_ turns: [Climb.Turn], start: Int) -> [Int] {
        turns.map { turn in
            var own = fell.climb("a", [7], start: start, push)!
            if let last = fell.climbs["a"], last.day == now { own = last }
            let tempo = own.tempo
            _ = own.count(turn, push); _ = fell.keep(own, of: "a", clean: turn == .clean ? (7, tempo) : nil)
            return tempo
        }
    }
    let down = turns(order, start: 57), low = fell.climbs["a"]!.tempo, back = fell.climb("a", [7], start: 57, push)!
    print("     ", down, low)
    say(down == [57, 53, 49, 49, 45, 42, 42, 39, 36, 33, 31, 29] && low == 27 && back.tempo == 42 && back.left == 1 + push.fallen, "fallen to \(low), begun again on the same day: at \(back.tempo), clean there last")
    say(fell.last["a:7"]!.limit == 49 && fell.last["a:7"]!.tempo == 42, "the limit of the day is \(fell.last["a:7"]!.limit!), not the end of the fall")
    let still = play(fell, push) { _ in 40 }!
    print("     ", still.plays.map(\.tempo), still.texts.last!)
    say(still.plays[0].tempo == 42 && still.plays[1].tempo == 39 && still.plays.last!.tempo == 39 && still.climb.isOver && fell.last["a:7"]!.limit == 49, "a mistake there: it falls again, and is put away where it is clean")
    now = 31
    say(fell.climb("a", [7], start: 57, push)!.tempo == 29, "the next day it begins at 60 % of 49")
    // One that was clean, failed at the next tempo, and then at the clean one and below.
    now = 40
    let slid = turns([.clean, .mistake, .mistake, .mistake], start: 58), end = fell.climbs["a"]!.tempo, up = fell.climb("a", [7], start: 58, push)!
    print("     ", slid, end)
    say(up.tempo == slid[0] && up.left == push.again && fell.last["a:7"]!.limit! >= slid[0], "fallen to \(end) after \(slid[0]) was clean: again at \(up.tempo), \(up.left) times")

    // The next ones stand on the page. One at a time it is what it was; with more the same keys are put away at the same tempos.
    now = 50
    func limits(_ seed: Int) -> [Int: Int] { Dictionary(uniqueKeysWithValues: keys.enumerated().map { ($1, 70 + (seed * 37 + $0 * 53) % 90) }) }
    var same = 0, alike = 0, most = 0, late = 0, open = 0, count = 0, wrong: [String] = []
    for seed in 0..<40 { for size in [1, 3, 15] {
        let own = Array(keys.prefix(size)), can = limits(seed), one = Speeds(isKept: false)
        one.today = { now }
        let plain = play(one, push, own) { can[$0]! }!
        for onPage in [1, 4, 6] {
            let some = Speeds(isKept: false)
            some.today = { now }
            let (day, beside, after) = play(some, push, own, onPage: onPage) { can[$0]! }!
            count += 1
            if onPage == 1 { same += day.plays.elementsEqual(plain.plays, by: ==) && beside + after == 0 ? 1 : 0; continue }
            if day.climb.stand == plain.climb.stand, own.allSatisfy({ some.last["a:\($0)"]?.tempo == one.last["a:\($0)"]?.tempo }) { alike += 1 } else { wrong.append("\(seed)/\(size)/\(onPage): \(day.climb.stand) \(plain.climb.stand)") }
            (most, late, open) = (max(most, beside), max(late, after), open + (day.climb.isOver ? 0 : 1))
        }
    } }
    print("     ", wrong.count, wrong.prefix(4))
    say(same == 120 && count == 360, "one on the page: \(same) of 120 days as they were")
    say(alike == 240 && open == 0, "four and six on the page: \(alike) of 240 days end with the same tempos; at most \(most) once more, \(late) after the end")
    // Slips anywhere: every key is put away, and a key that is played before its turn keeps where the other one was.
    var ends = 0, longest = 0
    for seed in 0..<200 {
        let some = Speeds(isKept: false), can = limits(seed)
        some.today = { now }
        let (day, _, _) = play(some, push, Array(keys.prefix([1, 3, 15][seed % 3])), onPage: 4 + seed % 3) { can[$0]! } also: { ($0 * 7919 + seed * 104_729) % 11 == 0 }!
        ends += day.climb.isOver ? 1 : 0; longest = max(longest, day.plays.count)
    }
    say(ends == 200 && longest < 400, "with slips: \(ends) of 200 days end, the longest after \(longest)")
    // One that was kept by an earlier version is read, and goes on.
    let old = Speeds(isKept: false)
    old.today = { now }
    var before = old.climb("a", Array(keys.prefix(3)), start: 60, push)!
    _ = before.count(.clean, push)
    var fields = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(before)) as! [String: Any]
    let isNew = fields.removeValue(forKey: "kept") == nil
    say(isNew && (try? JSONDecoder().decode(Climb.self, from: JSONSerialization.data(withJSONObject: fields))) == before, "a climb of an earlier version is read")

    // Never played before: two tries at the first tempo, and only the second one makes it slower.
    now = 60
    /// The first tempos of a day, with a mistake at these places.
    func newly(_ keys: [Int] = [7], by push: Push = Push(), wrong: Set<Int>, again: Bool = false) -> (plays: [(key: Int, tempo: Int)], texts: [String], climb: Climb, speeds: Speeds) {
        let speeds = Speeds(isKept: false)
        speeds.today = { now }
        var plays: [(key: Int, tempo: Int)] = [], texts: [String] = [], climb = speeds.climb("a", keys, start: push.firstTempo, isNew: true, push)!
        while !climb.isOver, plays.count < 600 {
            // Broken off after each one, kept, read and begun again.
            if again, let kept = speeds.climbs["a"] { climb = try! JSONDecoder().decode(Climb.self, from: JSONEncoder().encode(kept)).again(push) }
            let (key, tempo) = (climb.key, climb.tempo), isClean = !wrong.contains(plays.count) && tempo <= 100
            plays.append((key, tempo))
            texts.append(climb.count(isClean ? .clean : .mistake, push, name: { names[$0]! }))
            _ = speeds.keep(climb, of: "a", clean: isClean ? (key, tempo) : nil)
            if plays.count == 1, !isClean, push.tries > 1 { say(speeds.last.isEmpty && speeds.walls.isEmpty && !speeds.knows("a") && climb.limit == nil && climb.missed == nil, "a first try that is not clean leaves no limit, no wall and no record: \(texts[0])") }
        }
        return (plays, texts, climb, speeds)
    }
    let steps = [60, 65, 70, 76, 82, 89, 96]
    for again in [false, true] {
        let name = again ? ", broken off after each" : ""
        let good = newly(wrong: [], again: again), slipped = newly(wrong: [0], again: again), both = newly(wrong: [0, 1], again: again), more = newly(wrong: [0, 1, 2], again: again)
        for own in [good, slipped, both, more] { print("     ", own.plays.map(\.tempo), own.texts.prefix(3)) }
        say(Array(good.plays.map(\.tempo).prefix(7)) == steps, "new and clean: from 60 up\(name)")
        say(Array(slipped.plays.map(\.tempo).prefix(8)) == [60] + steps && slipped.texts[0] == "not clean at 60: once more at 60", "the first try not clean: once more at 60, then up as if nothing was\(name)")
        say(both.plays.map(\.tempo) == [60, 60, 56, 56, 56, 56, 56] && both.climb.limit == 60 && both.climb.isOver, "both not clean: a step slower, clean there, and four more\(name)")
        say(Array(more.plays.map(\.tempo).prefix(5)) == [60, 60, 56, 52, 52], "a mistake below 60 falls at once, as before\(name)")
    }
    var once = Push(), thrice = Push()
    (once.tries, thrice.tries, thrice.firstTempo) = (1, 3, 70)
    say(newly(by: once, wrong: [0]).plays.map(\.tempo).prefix(2) == [60, 56], "one try: slower at once")
    say(newly(by: thrice, wrong: [0, 1]).plays.map(\.tempo).prefix(4) == [70, 70, 70, 76] && newly(by: thrice, wrong: [0, 1, 2]).plays.map(\.tempo).prefix(4) == [70, 70, 70, 65], "three tries at 70")
    say(newly(wrong: [0, 2]).plays.map(\.tempo).prefix(5) == [60, 60, 65, 60, 60], "from the second try at 60 on the first mistake is the limit")
    // Through keys: the same key at once again; each has its own two tries, only in the first round, until three keys have failed and fewer were clean.
    let whole = newly(keys, wrong: [0, 3, 4]), heard = whole.plays.prefix(17), rest = whole.plays.dropFirst(17)
    print("     ", rounds(Day(plays: whole.plays)), whole.texts.prefix(6))
    say(heard.map(\.key) == [7, 7, 8, 6, 6] + keys.dropFirst(3) && heard.allSatisfy { $0.tempo == 60 }, "fifteen keys: a key that is not clean comes once more at once, all at 60")
    say(Set(rest.map(\.key)) == [6] && rest.first!.tempo == 56 && whole.climb.stand == [6: 60], "the key whose second try is not clean comes alone, a step slower")
    // Both ends: nothing clean in any key, with one to five tries, from 20 to 120.
    for (some, first, tries) in [([7], 20, 1), ([7], 20, 5), ([7], 120, 2), (keys, 20, 2), (keys, 60, 2), (keys, 60, 1), (keys, 120, 5), (Array(keys.prefix(2)), 60, 2)] {
        var push = Push(); (push.firstTempo, push.tries) = (first, tries)
        let own = newly(some, by: push, wrong: Set(0..<600)), wanted = min(3, some.count) * tries, at = own.plays.prefix { $0.tempo == first }, all = Dictionary(grouping: at) { $0.key }.mapValues(\.count)
        // Where it cannot get slower it is put away with that; else each key falls by itself.
        let isRight = at.count == wanted && all.values.allSatisfy { $0 == tries } && own.plays.dropFirst(wanted).allSatisfy { $0.tempo < first } && Set(own.plays.map(\.key)).count == (first == Climb.slowest ? min(3, some.count) : some.count)
        say(isRight && own.climb.isOver && own.plays.allSatisfy { $0.tempo >= Climb.slowest }, "nothing clean from \(first), \(some.count) keys, \(tries) tries: \(at.count) rounds at \(first), \(own.plays.count) in all, the slowest \(own.plays.map(\.tempo).min()!)")
    }
    // How long it stays at 60: no key clean, and every fourth one not clean, which is no start that was too fast.
    for (size, all, fourth) in [(1, 2, 1), (2, 4, 2), (3, 6, 3), (12, 6, 15), (15, 6, 18)] { for isAll in [true, false] {
        let some = Array(keys.prefix(size)), missed = Set(isAll ? some : some.enumerated().filter { $0.offset % 4 == 3 }.map(\.element))
        let counts = [1, 4, 6].map { onPage in
            let speeds = Speeds(isKept: false)
            speeds.today = { now }
            let plays = play(speeds, push, some, onPage: onPage, isNew: true) { missed.contains($0) ? 50 : 100 }!.day.plays
            return plays.filter { $0.tempo == 60 }.count
        }
        // What stands on the page already is played first.
        say(counts[0] == (isAll ? all : fourth) && counts[1] <= max(all, fourth) + 4 && counts[2] <= max(all, fourth) + 6, "\(size) keys, \(isAll ? "none" : "all but \(missed.count)") clean: \(counts[0]) rounds at 60; with four and six on the page \(counts[1]) and \(counts[2])")
    } }
    // A record is there already, or the day after: one try.
    let known = whole.speeds
    now = 61
    say(known.knows("a") && known.climb("a", keys, start: 60, isNew: true, push)!.tries == nil, "the next day no key has two tries")
    // On the page ahead: every first day ends, and a key has no more than its two tries at the first tempo.
    var ended = 0, twice = 0, times = 0
    for seed in 0..<100 { for size in [1, 3, 15] { for onPage in [4, 6] {
        let some = Speeds(isKept: false), can = limits(seed).mapValues { $0 - 20 }
        some.today = { now }
        let (day, _, _) = play(some, push, Array(keys.prefix(size)), onPage: onPage, isNew: true) { can[$0]! }!
        (times, ended) = (times + 1, ended + (day.climb.isOver ? 1 : 0))
        twice = max(twice, Dictionary(grouping: day.plays.filter { $0.tempo == 60 && $0.tempo > can[$0.key]! }, by: \.key).mapValues(\.count).values.max() ?? 0)
    } } }
    say(ended == times && twice == 2, "on the page ahead: \(ended) of \(times) first days end; a key is not clean at 60 at most \(twice) times")

    // One slip at the start of a day: what was clean before stays, in all keys, and so does the limit; no key comes alone the next day.
    now = 70
    let steady = Speeds(isKept: false)
    steady.today = { now }
    func day(_ slips: Set<Int> = [], can: Int = 100) -> Day { play(steady, push, keys, can: { _ in can }) { place, _ in slips.contains(place) ? .mistake : nil }! }
    let found = day(); now = 71
    // Past the wall of the first day.
    while steady.walls["a"] != nil { _ = play(steady, push, keys) { _ in 110 }; now += 1 }
    let kept = steady.last, slipping = day([4])
    now += 1
    say(kept.allSatisfy { key, last in steady.last[key]!.tempo == last.tempo && steady.last[key]!.limit == last.limit } && steady.walls.isEmpty && slipping.climb.clean == nil && slipping.climb.isOver, "a slip at \(slipping.plays[4].tempo) in one of fifteen keys, found \(found.climb.limit!) before: limits and tempos stay, and no wall")
    let next1 = day([4])
    say(next1.plays[0].tempo == slipping.plays[0].tempo && steady.last["a:\(keys[4])"]!.slips == [slipping.plays[4].tempo, next1.plays[4].tempo], "the same key slips again: still the same start, two slips in a row")
    now += 1
    _ = day([15 + 7])
    say(steady.last["a:\(keys[4])"]!.slips == [] && steady.last["a:\(keys[7])"]!.slips!.count == 1, "clean there: its slips are gone")
    now += 1
    let above = day(can: 125), top = above.climb.limit!
    say(top > 125 && Set(above.climb.stand.values) == [top] && steady.last["a:7"]!.limit == top, "the first mistake above what was clean is the limit: \(top)")
    // Somewhat slower than before, a mistake a day: that is the limit when so many came in a row.
    now = 80
    let tired = Speeds(isKept: false)
    tired.today = { now }
    _ = play(tired, push) { _ in 100 }
    let could = tired.last["a:7"]!
    var begun: [Int] = [], fallen: [Int] = []
    for _ in 0...push.slips { now += 1; begun.append(play(tired, push) { _ in 80 }!.plays[0].tempo); fallen.append(tired.last["a:7"]!.tempo) }
    print("     ", begun, fallen, could.tempo, could.limit!)
    say(Set(begun.dropLast()).count == 1 && Set(fallen.prefix(push.slips - 1)) == [could.tempo] && fallen.dropFirst(push.slips - 1).allSatisfy { 70...80 ~= $0 } && begun.last! < begun[0], "clean at \(could.tempo) before, now at \(fallen.last!): the limit after \(push.slips) mistakes in a row")
    // The same with other numbers of slips: so many days begin as before, the next one slower.
    for most in [1, 2, 3, 20] {
        var push = push; push.slips = most
        now = 80
        let own = Speeds(isKept: false)
        own.today = { now }
        _ = play(own, push) { _ in 100 }
        var begun: [Int] = []
        for _ in 0...most { now += 1; begun.append(play(own, push) { _ in 80 }!.plays[0].tempo) }
        say(Set(begun.dropLast()).count == 1 && begun.last! < begun[0], "\(most) slips: \(begun)")
    }
    // Clean at the tempo that is wanted counts only on the day on which it was, not on one that ended with a slip.
    now = 90
    let goal = Speeds(isKept: false)
    goal.today = { now }
    func turn(_ slips: Set<Int>) {
        var climb = goal.climb("a", [7], start: 60, most: 80, push)!, count = 0
        while !climb.isOver { let tempo = climb.tempo, isClean = !slips.contains(count); count += 1; _ = climb.count(isClean ? .clean : .mistake, push); _ = goal.keep(climb, of: "a", clean: isClean ? (7, tempo) : nil) }
        goal.settle("a", [7], goal: 79, days: 3, gaps: (2, { days, _ in 2 * days }), stuck: (5, 1)); now += 1
    }
    turn([]); turn([1]); let half = goal.records["a"]!; turn([]); turn([])
    say(half.atGoal == 1 && !half.isDone && goal.last["a:7"]!.tempo == 80 && goal.records["a"]!.atGoal == 3 && goal.records["a"]!.isDone, "a day with a slip is none of the three at the goal")
    // Passed in a check-up, but never played: no slip.
    let passed = Speeds(isKept: false)
    passed.today = { now }
    passed.take("a", [7], tempo: 90, due: now, push)
    let real = play(passed, push) { _ in 40 }!
    say(passed.last["a:7"]!.limit! < 50 && passed.last["a:7"]!.tempo <= 40, "passed at 90 without being played, clean at \(real.plays.last!.tempo): that counts at once")
    say((try? JSONDecoder().decode(Speeds.Last.self, from: Data(#"{"tempo":70,"day":5,"isOver":true,"limit":76}"#.utf8))) == .init(tempo: 70, day: 5, isOver: true, limit: 76), "what an earlier version kept is read")

    // At a wall the turns count, not the days between them: the same turns on every day, every second or third one, and with a holiday in between.
    let rule = Wall.Rule(), stand = (0..<rule.turns + 1).map { _ in Wall.Turn(day: 0, clean: [60, 80, 90], missed: [[96, 5, 0]]) }
    for (name, days) in [("every day", (0...rule.turns).map { $0 }), ("every second day", (0...rule.turns).map { 2 * $0 }), ("every third day", (0...rule.turns).map { 3 * $0 }), ("with four weeks off", (0...rule.turns).map { $0 + ($0 > 3 ? 28 : 0) })] {
        let turns = zip(stand, days).map { turn, day in Wall.Turn(day: day, clean: turn.clean, missed: turn.missed) }, gap = Wall.gap(days)
        let found = Wall.found(turns, goal: 120, rule), usual = days[1] - days[0]
        var wall = Wall(key: 7, tempo: 90, place: 5, hand: 0, day: days.last!)
        // Of four changes two come one after the other, and each of the others after a rest.
        (wall.table, wall.answer) = ([Wall.Kind.turn, .black, .grouped, .fingers].map { .init(kind: $0) }, .place)
        var way: [String] = [], now = days.last!
        while way.count < 12, wall.step != .seldom {
            wall.again(rule, now, gap: gap)
            way.append(wall.step == .ways ? "\(wall.change + 1)" : "\(wall.step.rawValue) \(wall.away / gap)")
            now = max(now, wall.due)
        }
        say(found?.tempo == 90 && found?.place == 5 && gap == usual && way == ["2", "rest \(rule.rest)", "3", "rest \(rule.rest)", "4", "rest \(rule.rest)", "seldom \(rule.turns)"] && wall.away == rule.turns * usual,
            "\(rule.turns) turns \(name): a wall at 90; after the first change \(way.joined(separator: ", ")) turns, the last one \(wall.away) days")
        say(Wall.found(Array(turns.dropLast(2)), goal: 120, rule) == nil, "two turns fewer \(name): none yet")
    }
    // Rhythms: of three places one comes more often than by chance, or it does not.
    let each = (0...rule.turns).map { $0 }
    func rhythm(_ places: [Int]) -> Wall? { Wall.found(each.map { Wall.Turn(day: $0, clean: [60, 80, 90], missed: [[96, places[$0 % places.count], 0]]) }, goal: 120, odds: .among(3), rule).map { Wall(key: 0, tempo: $0.tempo, place: $0.place, hand: $0.hand, day: 0) } }
    say(rhythm([20])?.place == 20 && rhythm([0, 20, 40]) == nil && Wall.found(each.map { Wall.Turn(day: $0, clean: [60, 90], missed: [[96, 0, 0]]) }, goal: 120, odds: .among(1), rule) == nil, "a rhythm: always the same one of its three places is a wall, any of them is none, and one place alone tells nothing")
    say(rhythm([20])!.most(120, rule) == 90 * rule.cap / 100, "meanwhile it comes at \(90 * rule.cap / 100) at most")
    // Where all of it is changed: each change has a rest after it, and what helped at one place says nothing of another.
    var changed = Wall(key: 7, tempo: 90, place: 5, hand: 0, day: 0), went: [String] = []
    (changed.table, changed.answer) = ([Wall.Kind.grouped, .fingers].map { .init(kind: $0) }, .all)
    for _ in 0..<2 { changed.compared(isBetter: false, words: "new", 0); went.append(changed.step.rawValue); changed.again(rule, 7, gap: 1); went.append(changed.step.rawValue); changed.again(rule, 28, gap: 1); went.append(changed.step.rawValue) }
    var here = Wall(key: 7, tempo: 90, place: 5, hand: 0, day: 0), other = here
    (here.kept, here.answer) = (0, .place)
    other = Wall(key: 7, tempo: 92, place: 12, hand: 0, day: 9)
    say(went == ["whole", "rest", "ways", "whole", "rest", "seldom"] && here.isElsewhere(other, near: 1) && !here.isElsewhere(Wall(key: 7, tempo: 92, place: 6, hand: 0, day: 9), near: 1), "a change in all of it: \(went.joined(separator: ", "))")
    // Four notes in any order: the steps between them, on the way up and turned over on the way down.
    let four = Drill("major:orders")!.with(.init(order: 0, four: [1, 2, 3, 4])).fitted(in: MusicKey(rawValue: 7)), plain: Drill = { var own = four; own.isMixed = false; return own }()
    say(Set(plain.shapes(0, in: MusicKey(rawValue: 7)).compactMap { $0 }) == [12, 23, 34, Drill.seam] && Set(four.shapes(0, in: MusicKey(rawValue: 7)).compactMap { $0 }).count > 5 && plain.marks(in: MusicKey(rawValue: 7)) == [112, 123, 134, 160], "1 2 3 4 has the steps \(plain.marks(in: MusicKey(rawValue: 7))), an order for each group \(four.marks(in: MusicKey(rawValue: 7)))")

    // A player whose keys get better by 2 % a night when they are played: how many days until all are clean at 120.
    let month = Speeds(isKept: false)
    month.today = { now }
    var skill = Dictionary(uniqueKeysWithValues: keys.enumerated().map { ($1, 100.0 - 2 * Double($0)) }), days = 0, plays = 0, over = 0
    while days < 200, skill.values.min()! < 120 {
        now = 100 + days
        guard let own = play(month, push, keys, can: { Int(skill[$0]!) }) else { break }
        over = max(over, Dictionary(grouping: own.plays.filter { $0.tempo > Int(skill[$0.key]!) }, by: \.key).mapValues(\.count).values.max() ?? 0)
        for key in Set(own.plays.map(\.key)) { skill[key]! *= 1.02 }
        (days, plays) = (days + 1, plays + own.plays.count)
    }
    say(days < 60 && over <= 2, "a player from 72 to 100: all 15 keys clean at 120 after \(days) days, \(plays / days) times through a key a day; a key at most \(over) times a day beyond what it can")
}
MainActor.assumeIsolated { open(); run() }
print(bad == 0 ? "PASS" : "FAIL: \(bad)")
exit(bad == 0 ? 0 : 1)
