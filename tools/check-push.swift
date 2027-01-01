// Checks the ladder on which an exercise is worked (Push.swift): one round to read, 60, 40, 20 with rounds in free tempo between them, faster while it is clean,
// back to what was clean, the time of a day, a pause, the next day, the order of the keys, the days until it comes back, and what is played anyway.
//   tools/session/build.sh check-push tools/check-push.swift; ./check-push
import Foundation

var bad = 0
func say(_ ok: Bool, _ text: String) { if !ok { bad += 1 }; print(ok ? "ok " : "BAD", text) }

/// One day of one passage: what was played, "f" in free tempo or the tempo with "+" or "-". `plays`: whether a round at this tempo is clean, after so many free ones.
func day(_ climb: Climb, _ push: Push = Push(), late: Int = .max, _ plays: (_ tempo: Int, _ frees: Int) -> Bool) -> (way: String, climb: Climb) {
    var climb = climb, way: [String] = [], frees = 0
    while !climb.isOver, way.count < 200 {
        // As after a pause or a new start of the app: only what is kept goes on.
        climb = try! JSONDecoder().decode(Climb.self, from: JSONEncoder().encode(climb))
        let isLate = way.count >= late
        if case .graded(let tempo) = climb.round {
            let isClean = plays(tempo, frees)
            way.append("\(tempo)\(isClean ? "+" : "-")")
            _ = climb.count(isClean ? .clean : .mistake, push, isLate: isLate)
        } else {
            (way, frees) = (way + ["f"], frees + 1)
            _ = climb.count(.free, push, isLate: isLate)
        }
    }
    return (way.joined(separator: " "), climb)
}

@MainActor func run() {
    // With a limit of ten minutes, which nobody has who does not set it.
    var push = Push(); push.minutes = 10
    func new(_ most: Int = 400) -> Climb { Climb(day: 1, start: 60, most: most, push) }

    let never = day(new()) { _, _ in false }
    say(never.way == "f 60- f f f f 40- f f f f 20- f f f f", "never clean: \(never.way)")
    say(never.climb.kept?.tempo == 0 && never.climb.kept?.tried == 20, "it is kept as never clean, tried at 20")
    let second = day(Climb(day: 2, start: 60, tried: 20, push)) { _, _ in false }
    say(second.way == "f 20- f f f f", "the next day, never clean: \(second.way)")
    say(Climb(day: 2, start: 60, tried: 40, push).tempo == 20, "the last of the three was not tried: it comes the next day")

    let always = day(new(100)) { _, _ in true }
    say(always.way == "f 60+ 80+ 100+", "always clean: \(always.way)")
    let limit = day(new()) { tempo, _ in tempo <= 70 }
    say(limit.way == "f 60+ 80- f f f f 60+ 70+", "fails above 70: \(limit.way)")
    say(limit.climb.kept?.tempo == 70 && limit.climb.kept?.limit == 80, "kept: clean at 70, limit 80")
    let fourth = day(new(60)) { _, frees in frees >= 5 }
    say(fourth.way == "f 60- f f f f 40+ 50+ 60+", "clean after four free rounds: \(fourth.way)")
    let small = day(new()) { tempo, _ in tempo < 60 }
    say(small.way == "f 60- f f f f 40+ 50+ 60- f f f f 50+ 55+", "up from 40 and back: \(small.way)")

    let next = Climb(day: 2, start: 60, before: 70, old: 76, push)
    say(next.round == .free(1, of: 1) && next.tempo == 46, "the next day begins with a free round, then at 60 % of the limit: \(next.round), \(next.tempo)")
    // Whenever a session takes one up, one round comes that is not graded, whatever was played before.
    var begun = next, starts: [Climb.Round] = []
    for turn in [Climb.Turn.free, .clean, .clean, .mistake, .free, .free, .free, .free, .clean] { _ = begun.count(turn, push); starts.append(begun.begun(reads: true).round) }
    say(starts == [.free(1, of: 1), .free(1, of: 1), .free(1, of: 1), .free(1, of: 4), .free(2, of: 4), .free(3, of: 4), .free(4, of: 4), .free(1, of: 1), .free(1, of: 1)], "taken up again after each round: \(starts)")
    say(next.begun(reads: false).round == next.round && begun.begun(reads: false) == begun, "without a round to read it goes on where it stood")
    var resumed = begun.begun(reads: true); let left = resumed.left
    _ = resumed.count(.free, push, isLate: true)
    say(!resumed.isOver && resumed.round == .graded(begun.tempo) && resumed.left == left, "after it the graded one comes, also when its time is over: \(resumed.round)")
    say(Climb(day: 2, start: 60, before: 70, old: 76, reads: false, push).round == .graded(46), "with the practice round off the next day begins graded")
    let worse = day(next) { _, _ in false }
    say(worse.way == "f 46- f f f f 36- f f f f 31- f f f f", "three failures in a row end the day: \(worse.way)")
    say(worse.climb.kept?.tempo == 70 && worse.climb.kept?.limit == 76, "a bad day does not pull the next one down")
    let again = day(next) { tempo, _ in tempo < 70 }
    say(again.way == "f 46+ 66+ 86- f f f f 66+ 76- f f f f 66+ 71- f f f f 66+", "in large steps to the first mistake, then in smaller ones, then in small ones: \(again.way)")

    let late = day(new(), late: 6) { tempo, _ in tempo < 60 }
    say(late.way == "f 60- f f f f 40+ 50+ 60- f f f f", "after its time clean rounds go on, the next failure is the last: \(late.way)")
    let during = day(new(), late: 5) { _, _ in false }
    say(during.way == "f 60- f f f f", "the time ends in the free rounds: \(during.way)")
    let fours = day(Climb(day: 1, start: 240, per: 4, push)) { _, _ in false }
    say(fours.way == "f 240- f f f f 160- f f f f 80- f f f f", "sixteenths, 60, 40 and 20 beats: \(fours.way)")

    // Over all ways of nine rounds in tempo, the time ending before any of them: no passage is put away right after a failed round.
    var ways = 0, sudden = 0
    func all(_ climb: Climb, _ depth: Int, isLate: Bool) {
        guard !climb.isOver else { return ways += 1 }
        for late in Set([isLate, true]) {
            guard case .graded = climb.round else {
                var own = climb
                _ = own.count(.free, push, isLate: late)
                all(own, depth, isLate: late)
                continue
            }
            guard depth > 0 else { ways += 1; continue }
            for turn in [Climb.Turn.clean, .mistake] {
                var own = climb
                _ = own.count(turn, push, isLate: late)
                if turn == .mistake, own.isOver || own.round != .free(1, of: push.freeRounds) { sudden += 1 }
                all(own, depth - 1, isLate: late)
            }
        }
    }
    for start in [new(), new(65), Climb(day: 2, start: 60, tried: 20, push), next, Climb(day: 2, start: 60, before: 20, push)] { all(start, 9, isLate: false) }
    say(sudden == 0, "four free rounds after every failed one, over \(ways) ways")

    let speeds = Speeds(isKept: false)
    var today = 1
    speeds.today = { today }
    /// All that comes of an exercise on this day: the keys in their order.
    func keys(_ all: [Int], seconds: Double, _ plays: (Int, Int) -> Bool) -> [Int] {
        var order: [Int] = [], count = 0
        while var climb = speeds.climb("x", all, start: 60, most: 100, push), count < 400 {
            count += 1
            if order.last != climb.key { order.append(climb.key) }
            climb.seconds += seconds
            let played = speeds.climbs(today: "x").filter { $0.key != climb.key }.reduce(climb.seconds) { $0 + $1.seconds }, late = played >= Double(60 * push.minutes), tempo = climb.tempo
            var isClean = false
            if case .graded = climb.round {
                isClean = plays(climb.key, tempo)
                _ = climb.count(isClean ? .clean : .mistake, push, isLate: late)
            } else { _ = climb.count(.free, push, isLate: late) }
            _ = speeds.keep(climb, of: "x", clean: isClean ? tempo : nil)
        }
        return order
    }
    var order = keys([7, 8, 6], seconds: 10) { _, _ in false }
    say(order == [7], "no other key before the first one goes at the first tempo: \(order)")
    today = 2
    order = keys([7, 8, 6], seconds: 10) { key, tempo in key != 8 || tempo < 70 }
    say(order == [7, 8, 6], "one key after the other: \(order)")
    today = 3
    order = keys([7, 8, 6], seconds: 200) { _, _ in true }
    say(order == [8], "the key that is much slower comes first, and no further one after ten minutes: \(order)")
    say(speeds.last["x:7"]?.goals == 1, "a key at its tempo has one day there")
    today = 4
    let one = speeds.nextKey("x", [7, 8, 6], most: 100, push)!
    speeds.leaveOut("x", one)
    let other = speeds.nextKey("x", [7, 8, 6], most: 100, push)
    say(other != nil && other != one, "a key that cannot be drawn makes room for another one: \(one), \(other.map(String.init) ?? "none")")
    for key in [7, 8, 6] { speeds.leaveOut("x", key) }
    say(speeds.nextKey("x", [7, 8, 6], most: 100, push) == nil, "none is left when none can be drawn")

    var gone = next
    gone.skip()
    say(gone.isOver && gone.kept?.tempo == 70 && gone.kept?.limit == 76, "skipped: it rests, and the next day begins as this one")

    // What is learned comes back later each time, without a longest.
    let far = Speeds(isKept: false), rests = (first: 2, next: { (days: Int, late: Int) in 2 * days + late })
    far.today = { today }
    func turn(_ all: [Int], _ isClean: (Int) -> Bool = { _ in true }) {
        while var climb = far.climb("a", all, start: 60, most: 100, push) {
            let tempo = climb.tempo, isGraded = climb.round == .graded(tempo), isRight = isClean(climb.key)
            _ = climb.count(!isGraded ? .free : isRight ? .clean : .mistake, push)
            _ = far.keep(climb, of: "a", clean: isGraded && isRight ? tempo : nil)
        }
        far.settle("a", all, goal: 99, days: 3, gaps: rests, stuck: (5, 1))
    }
    var gaps: [Int] = []
    for _ in 0..<9 { turn([7]); gaps.append(far.records["a"]!.due - today); today = far.records["a"]!.due }
    say(gaps == [1, 1, 2, 4, 8, 16, 32, 64, 128], "three days at its tempo, then it comes after \(gaps) days")
    today += 10
    turn([7])
    say(far.records["a"]!.due - today == 266, "ten days late and still right: after \(far.records["a"]!.due - today) days")

    // While a wall of it is worked on, a day that ends at the lower goal counts no day at its tempo; the first one after the wall counts.
    let held = Speeds(isKept: false)
    var counted: [Int] = []
    held.today = { today }
    for isHeld in [true, true, false] {
        while var climb = held.climb("h", [7], start: 60, most: 100, isHeld: isHeld, push) {
            let tempo = climb.tempo, isGraded = climb.round == .graded(tempo)
            _ = climb.count(isGraded ? .clean : .free, push)
            _ = held.keep(climb, of: "h", clean: isGraded ? tempo : nil)
        }
        counted.append(held.last["h:7"]?.goals ?? 0)
        today += 1
    }
    today -= 3
    say(counted == [0, 0, 1], "two days at a wall, one after it: days at its tempo \(counted)")

    // "Play it anyway": each key of today once more, and nothing of it is kept.
    today += 1
    turn([7, 8, 6]) { $0 != 6 }
    let kept = far.last
    func extra() -> [Int] {
        var had: Set<String> = [], out: [Int] = []
        while var climb = far.climb(anyway: "a", [7, 8, 6], start: 60, most: 100, had: had, push), out.count < 9 {
            while !climb.isOver { if climb.round == .graded(climb.tempo) { _ = climb.count(.clean, push) } else { _ = climb.count(.free, push) } }
            out.append(climb.isExtra == true ? climb.key : -1)
            had.insert("a:\(climb.key)")
        }
        return out
    }
    say(far.climb("a", [7, 8, 6], start: 60, most: 100, push) == nil && extra() == [7, 8, 6] && far.last == kept, "all rest: the keys of today come once more, as they are kept: \(extra())")
    say(far.failed("a", [6]) && !far.failed("a", [7, 8]), "the key that was not clean comes first the next day")
    today += 1
    say(extra().count == 1, "not played today: the key that waited longest: \(extra())")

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
    var here = Wall(key: 7, tempo: 90, place: 5, hand: 0, day: 0), there = here
    (here.kept, here.answer) = (0, .place)
    there = Wall(key: 7, tempo: 92, place: 12, hand: 0, day: 9)
    say(went == ["whole", "rest", "ways", "whole", "rest", "seldom"] && here.isElsewhere(there, near: 1) && !here.isElsewhere(Wall(key: 7, tempo: 92, place: 6, hand: 0, day: 9), near: 1), "a change in all of it: \(went.joined(separator: ", "))")
    // Four notes in any order: the steps between them, on the way up and turned over on the way down.
    let four = Drill("major:orders")!.with(.init(order: 0, four: [1, 2, 3, 4])).fitted(in: MusicKey(rawValue: 7)), plain: Drill = { var own = four; own.isMixed = false; return own }()
    say(Set(plain.shapes(0, in: MusicKey(rawValue: 7)).compactMap { $0 }) == [12, 23, 34, Drill.seam] && Set(four.shapes(0, in: MusicKey(rawValue: 7)).compactMap { $0 }).count > 5 && plain.marks(in: MusicKey(rawValue: 7)) == [112, 123, 134, 160], "1 2 3 4 has the steps \(plain.marks(in: MusicKey(rawValue: 7))), an order for each group \(four.marks(in: MusicKey(rawValue: 7)))")
}
MainActor.assumeIsolated { run() }
print(bad == 0 ? "PASS" : "FAIL: \(bad)")
exit(bad == 0 ? 0 : 1)
