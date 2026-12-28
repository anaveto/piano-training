// A tempo that an exercise does not get past: how often it is found, and how often a player without one is stopped for nothing; what is named, and what comes on the days after.
// Invented players go through the app's own days: Climbing.swift with its smaller parts, Push.swift, Wall.swift; some of them through the engine itself, at a clock that runs by itself.
//   built as check-fingering.swift, with Waller; check-wall FOLDER [PLAYERS [NOTES]], an empty one, beside the folder `data` (see Engraver.swift)
import Foundation
import os

let log = Logger(OSLog.disabled)
UserDefaults.standard.register(defaults: ["checkUp": false])
setvbuf(stdout, nil, _IOLBF, 0)
var bad = 0
func expect(_ name: String, _ isRight: Bool, _ more: String = "") { print(isRight ? "ok  " : "BAD ", name, more); if !isRight { bad += 1 } }
struct Dice: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s &+= 0x9E3779B97F4A7C15; var z = s; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) } }
var dice = Dice(s: 7)
func u(_ a: Double, _ b: Double) -> Double { Double.random(in: a..<b, using: &dice) }
func gauss() -> Double { (-2 * Foundation.log(u(1e-9, 1))).squareRoot() * cos(2 * .pi * u(0, 1)) }
/// Clean at this tempo, where the hand can do it up to a limit.
func can(_ tempo: Double, _ limit: Double) -> Bool { u(0, 1) < 1 / (1 + exp((tempo - limit) / (0.03 * limit))) }

enum Kind: String, CaseIterable { case learner, slow, pauses, careless, joins, wallOne, wallTwo, wallAll }
/// One who learns: each step from note to note has the fastest tempo at which the hand can do it, today and at best.
struct Learner {
    let kind: Kind, steps: Int, goal: Double, form: Double, tau: Double, slip: Double, places: [Int]
    var first: [Double], top: [Double], whole = 1e9, practised = 0.0
    let keys: [Int: Double]

    init(_ kind: Kind, steps: Int, goal: Double, keys: [Int], form: Double) {
        (self.kind, self.steps, self.goal, self.form) = (kind, steps, goal, form)
        let base = u(0.35, 0.65) * goal, wall = goal * u(0.6, 0.9), place = Int.random(in: 2..<steps - 2, using: &dice), other = 1 + (place + steps / 3) % (steps - 2)
        first = (0..<steps).map { _ in base * u(1, 1.25) }
        top = (0..<steps).map { _ in goal * u(1.25, 1.7) }
        tau = kind == .slow ? u(50, 140) : u(10, 35)
        slip = kind == .careless ? u(0.10, 0.20) : u(0.01, 0.05)
        self.keys = Dictionary(uniqueKeysWithValues: keys.map { ($0, keys.count == 1 ? 1 : 1 + 0.02 * gauss()) })
        switch kind {
        case .wallOne: (top[place], places) = (wall, [place])
        case .wallTwo: (top[place], top[other], places) = (wall, wall * u(1, 1.04), [place, other])
        case .wallAll: (top, places) = (top.map { _ in wall * u(1, 1.12) }, [])
        case .joins: (whole, places) = (wall, [])
        default: places = []
        }
        for step in 0..<steps { first[step] = min(first[step], 0.9 * top[step]) }
    }
    func limits(_ today: Double, _ key: Int) -> [Double] { zip(first, top).map { ($1 - ($1 - $0) * exp(-practised / tau)) * today * (keys[key] ?? 1) } }
    /// Where it breaks at this tempo: some of its steps, or all of it with its joins.
    func breaks(_ tempo: Double, _ limits: [Double], _ today: Double, _ part: Range<Int>? = nil, slip share: Double = 1) -> Int? {
        let own = part ?? 0..<steps
        if u(0, 1) < slip * share { return Int.random(in: own, using: &dice) }
        if part == nil, whole < 1e9, !can(tempo, whole * today) { return [steps / 4, steps / 2, 3 * steps / 4].randomElement(using: &dice)! }
        return own.first { !can(tempo, limits[$0]) }
    }
}

struct Life { var found: Int?, wall: Wall?, isRight = false, plays = 0, done: Int?, past: Int?, seen: [String] = [], faster = 0, parts = 0 }

@MainActor func go() async {
    let root = URL(fileURLWithPath: CommandLine.arguments[1]), players = CommandLine.arguments.count > 2 ? Int(CommandLine.arguments[2])! : 500
    let settings = Settings(), rule = settings.wall, push = settings.push, group = "major:run"
    var day = 0, number = 0
    Settings().save()
    func course(_ subject: Subject = .technique) -> Course {
        number += 1
        let course = Course(subject, settings, root.appending(path: "wall-\(number % 50)-\(ProcessInfo.processInfo.processIdentifier)"))
        course.today = { day }
        return course
    }
    let shared = course(), goal = shared.goal(group), key = 7

    /// The days of one player with one exercise. `helps`: whether a change at the wall lets the place get faster; nothing: only up to the answer of the trial.
    func live(_ learner: Learner, keys: [Int], days: Int, helps: Bool? = nil) -> Life {
        var p = learner, out = Life()
        let speeds = Speeds(isKept: false), own = shared
        (Speeds.shared, day) = (speeds, 0)
        speeds.today = { day }
        let whole = Course.Exercise(id: group, group: group, variation: nil, keys: keys, met: nil, goal: goal)
        for d in 0..<days {
            day = d
            if p.kind == .pauses, (d / 7) % 2 == 1 { p.practised = max(0, p.practised - 0.3); continue }
            let today = 1 + p.form * gauss()
            // What stands at a wall comes first.
            if var wall = speeds.stops[group], wall.isDue(d) {
                let limits = p.limits(today, wall.key), place = p.places.first ?? 0, near = max(0, place - 3)..<min(p.steps, place + 4)
                switch wall.step {
                case .trial:
                    let (answer, isRight, plays) = trial(p, limits, today, wall)
                    (out.found, out.isRight, out.plays) = (d, isRight, plays)
                    wall.answered(answer, d)
                    out.wall = wall
                    if helps == nil { return out }
                    wall.changes = 2
                case .ways:
                    var both = Fingering.Trial([rule.slow, 100, rule.trial].flatMap { Array(repeating: wall.tempo * $0 / 100, count: rule.again) }, ahead: max(2, rule.again))
                    while let next = both.next { let limit = limits[near].min()! * (helps == true && next.way == 1 ? 1.35 : 1); both.count(can(Double(next.tempo), limit), 1) }
                    wall.compared(isBetter: both.winner == 1, words: "new", d)
                    // What helped goes on helping.
                    if both.winner == 1, helps == true { for step in near { p.top[step] = max(p.top[step], 1.4 * Double(wall.tempo)); p.first[step] = 1.2 * Double(wall.tempo) } }
                case .groups:
                    if var climb = speeds.climb(group + "~place", [wall.key], start: wall.tempo * rule.slow / 100, most: wall.top(rule), push) {
                        while !climb.isOver { let at = climb.tempo, ok = p.breaks(Double(at), limits, today, near, slip: 0.3) == nil; _ = climb.count(ok ? .clean : .mistake, push); _ = speeds.keep(climb, of: group + "~place", clean: ok ? (wall.key, at) : nil) }
                        wall.played(climb.fastest?[wall.key] ?? 0, rule, d)
                    }
                default: break
                }
                wall.isSaid = true
                out.seen.append("\(d) \(wall.step.rawValue)")
                speeds.stop(wall, group)
            }
            guard let exercise = [own.smaller(whole), whole].compactMap({ $0 }).first(where: own.isOpen) else { continue }
            let most = speeds.stops[group]?.most(exercise.goal, rule) ?? exercise.goal
            guard var climb = speeds.climb(exercise.id, exercise.now, start: 120, most: most, isNew: d == 0, push) else { continue }
            let isPart = exercise.variation == "part", isAtWork = speeds.stops[group]?.isAtWork == true
            if isPart { out.parts += 1 }
            var count = 0
            while !climb.isOver, count < 400 {
                count += 1
                let (at, key) = (climb.tempo, climb.key), limits = p.limits(today, key), some = isPart ? speeds.spot(group, key).map { max(0, $0.place - 4)..<min(p.steps, $0.place + 5) } : nil
                let broken = p.breaks(Double(at), limits, today, some), isClean = broken == nil
                if isAtWork, Double(at) > 0.86 * Double(speeds.stops[group]!.tempo) { out.faster += 1 }
                speeds.tried(group, key, at: at, isClean, broken.map { [($0, 0)] } ?? [])
                _ = climb.count(isClean ? .clean : .mistake, push)
                _ = speeds.keep(climb, of: exercise.id, clean: isClean ? (key, at) : nil)
                if climb.isOver { own.climbed(exercise, climb) }
                if let broken, !isPart { speeds.note([(broken, 0)], of: group, key) }
            }
            p.practised += 1
            if speeds.records[group]?.isDone == true, out.done == nil { out.done = d }
            if speeds.stops[group]?.step == .past, out.past == nil { out.past = d }
            if out.done != nil, helps == nil { break }
        }
        return out
    }
    /// Each group by itself; a step belongs to the group in which the note is that it goes to.
    let line = shared.walled(group, Wall(key: key, tempo: goal / 2, place: 0, hand: 0, day: 0))!, ticks = line.line.moments[0].map(\.tick), steps = ticks.count, parts = Wall.groups(line.line.moments, beat: 480)
    print("     \(group): \(steps) notes, goal \(goal) notes a minute, \(parts.count) groups")
    func trial(_ p: Learner, _ limits: [Double], _ today: Double, _ wall: Wall) -> (Wall.Trial, Bool, Int) {
        var trial = Wall.Trial(parts, both: Set(parts.indices)), plays = 0
        while let (group, hand) = trial.next {
            plays += 1
            let own = ticks.indices.filter { parts[group].contains(ticks[$0]) && ticks[$0] > parts[group].lowerBound }
            // One hand is enough to stop it: the right one.
            let broken = hand == 1 ? nil : p.breaks(Double(wall.top(rule)), limits, today, own.first!..<own.last! + 1, slip: 0.3)
            trial.count(broken == nil, broken.map { .init(tick: ticks[$0], hand: 0) })
        }
        guard trial.answer == .place else { return (trial, false, plays) }
        let named = trial.failed[0].map { parts[$0] }
        return (trial, p.places.contains { place in named.contains { $0.contains(ticks[place]) } }, plays)
    }

    // MARK: Is it one?
    func percent(_ part: Int, _ all: Int) -> Int { all == 0 ? 0 : Int((100 * Double(part) / Double(all)).rounded()) }
    var table: [String: (named: Int, place: Int, right: Int)] = [:]
    for (keys, forms, count) in [([key], [0.02, 0.04, 0.07], players), (Array(0..<15), [0.04], players / 4)] {
        for form in forms {
            print("     \(keys.count) key\(keys.count == 1 ? "" : "s"), form ±\(Int(form * 100)) %, \(count) of each; sent to the trial, on day | place, joining, all of it | the right place")
            for kind in Kind.allCases {
                let lives = (0..<count).map { _ in live(Learner(kind, steps: steps, goal: Double(goal), keys: keys, form: form), keys: keys, days: 90) }, found = lives.filter { $0.found != nil }
                func times(_ answer: Wall.Answer) -> Int { found.filter { $0.wall!.answer == answer }.count }
                let days = found.map { $0.found! }.sorted(), right = found.filter { $0.wall!.answer == .place && $0.isRight }.count
                table["\(kind) \(keys.count) \(Int(form * 100))"] = (percent(times(.place) + times(.joining), count), percent(times(.place), count), percent(right, times(.place)))
                print("       \(kind.rawValue.padding(toLength: 9, withPad: " ", startingAt: 0)) \(percent(found.count, count)) %, \(days.isEmpty ? "-" : "\(days[days.count / 2])") | \(percent(times(.place), count)) \(percent(times(.joining), count)) \(percent(times(.all), count)) % | \(times(.place) == 0 || !kind.rawValue.hasPrefix("wall") ? "-" : "\(percent(right, times(.place))) %") | learned \(percent(lives.filter { $0.done != nil }.count, count)) %, smaller parts on \(lives.reduce(0) { $0 + $1.parts } / count) days, \(found.isEmpty ? 0 : found.map(\.plays).sorted()[found.count / 2]) plays")
            }
        }
    }
    for form in [2, 4, 7] {
        let one = table["wallOne 1 \(form)"]!, normal = table["learner 1 \(form)"]!, careless = table["careless 1 \(form)"]!
        expect("form ±\(form) %: of 100 walls at one place something is named for \(one.named), the right place in \(one.right) of 100; of 100 who simply learn \(normal.named) are stopped for nothing, of the careless \(careless.named)", one.named >= 90 && one.right >= 95 && normal.named <= 5 && careless.named <= 3)
    }

    // MARK: What comes after it
    var past: [Int] = [], left: [String: Int] = [:], faster = 0, changed = 0
    let count = players / 2
    for _ in 0..<count {
        let life = live(Learner(.wallOne, steps: steps, goal: Double(goal), keys: [key], form: 0.04), keys: [key], days: 150, helps: true)
        if let found = life.found, let own = life.past { past.append(own - found) }
        if life.wall?.answer == .place || life.wall?.answer == .joining { changed += 1 }
        faster += life.faster
    }
    past.sort()
    expect("where a change helps, \(past.count) of \(changed) get past the wall, \(past.isEmpty ? 0 : past[past.count / 2]) days after the trial, 9 of 10 within \(past.isEmpty ? 0 : past[past.count * 9 / 10])", 10 * past.count >= 8 * changed)
    var way: [String] = [], rests = 0, teachers = 0, named = 0
    for _ in 0..<count {
        let life = live(Learner(.wallOne, steps: steps, goal: Double(goal), keys: [key], form: 0.04), keys: [key], days: 200, helps: false)
        guard life.wall?.answer == .place || life.wall?.answer == .joining else { continue }
        named += 1
        let steps = life.seen.map { String($0.split(separator: " ")[1]) }
        if steps.contains("rest") { rests += 1 }
        if steps.contains("teacher") { teachers += 1 }
        for step in Set(steps) { left[step, default: 0] += 1 }
        if way.isEmpty, steps.contains("teacher") { way = life.seen }
        faster += life.faster
    }
    print("     where nothing helps, \(named) players:", left.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ")); print("     one of them:", way.joined(separator: ", "))
    expect("where nothing helps: a rest for \(rests) of \(named), then the word on a teacher for \(teachers)", 10 * rests >= 7 * named && 10 * teachers >= 6 * named)
    expect("meanwhile the whole of it is never faster than \(rule.cap) % of the limit", faster == 0, "\(faster) times")

    // MARK: What stands there
    func moments(_ keys: [[Int]]) -> [Fingering.Moment] { keys.enumerated().map { place, keys in .init(tick: place * 240, keys: keys, ends: keys.map { _ in (place + 1) * 240 }, voices: keys.map { _ in 0 }) } }
    let scale = [60, 62, 64, 65, 67, 69, 71, 72].map { [$0] }, fingers = [1, 2, 3, 1, 2, 3, 4, 5].map { [$0] }
    let kinds: [(name: String, keys: [[Int]], at: Int, fingers: [[Int]]?, kind: Wall.Kind)] = [
        ("the thumb goes under", scale, 3, fingers, .turn), ("five fingers on five keys", scale, 2, fingers, .fingers), ("without fingers the turn is not claimed", scale, 3, nil, .fingers), ("after five notes in one direction it is", scale, 6, nil, .turn),
        ("a leap", [[60], [62], [79]], 2, nil, .leap), ("a wide step", [[60], [62], [71]], 2, nil, .wide), ("the same key", [[60], [62], [62]], 2, nil, .same), ("the line turns round", [[60], [62], [64], [62]], 3, nil, .direction),
        ("to a black key", [[60], [62], [63]], 2, nil, .black), ("octaves", [[60, 72], [62, 74], [64, 76]], 2, nil, .octaves), ("chords", [[60, 64, 67], [62, 65, 69]], 1, nil, .chords), ("to and fro", [[60], [67], [60], [67], [60]], 4, nil, .shake)]
    let wrong = kinds.filter { Wall.kinds(moments($0.keys), at: $0.at, 0, fingers: $0.fingers).first != $0.kind }
    expect("\(kinds.count) kinds of places are told apart", wrong.isEmpty, wrong.map { "\($0.name): \(Wall.kinds(moments($0.keys), at: $0.at, 0, fingers: $0.fingers))" }.joined(separator: "; "))
    // The drawn hand has its finger on the key when it is struck.
    var off = 0, strikes = 0
    for kind in Wall.Kind.allCases { for hand in 0...1 {
        let own = hand == 0 ? fingers : [5, 4, 3, 2, 1, 3, 2, 1].map { [$0] }, motion = HandMotion(moments(scale), own, hand, at: 3, kind, tempo: 60)
        for (index, time) in motion.times.enumerated() { strikes += 1; if abs(motion.tip(own[index][0], time + 0.001).x - Fingers.place(scale[index][0])) > 0.05 || !motion.down(time + 0.001).contains(scale[index][0]) { off += 1 } }
    } }
    expect("the drawn hand strikes \(strikes) notes with the right finger", off == 0, "\(off) beside them")

    // MARK: The days before
    if CommandLine.arguments.count > 3 {
        let turns = Wall.turns(URL(fileURLWithPath: CommandLine.arguments[3]), today: Date.days(since: 2026)), all = turns.values.joined()
        expect("the turns of an older version are read from its log: \(turns.count) exercises, \(all.reduce(0) { $0 + $1.clean.count }) times clean, \(all.reduce(0) { $0 + $1.missed.count }) not", !turns.isEmpty && turns.keys.allSatisfy { Drill.split($0) != nil || $0.contains("/") })
    }

    // MARK: Every exercise
    var without: [String] = [], few = 0, many = 0, seconds: [Double] = [], known = 0, all = 0
    for group in shared.parts.flatMap({ shared.patterns[$0] ?? [] }) where Drill(group)!.form != .reach && Drill(group)!.form != .orders {
        for key in [7, 1, 12] {
            let wall = Wall(key: key, tempo: max(60, shared.goal(group) * 6 / 10), place: 3, hand: 2, day: 0)
            guard let own = shared.walled(group, wall) else { without.append("\(group):\(key)"); continue }
            all += 1
            let groups = Wall.groups(own.line.moments, beat: 480), top = Double(own.say(wall.top(rule)))
            if groups.count < 2 { few += 1; without.append("\(group):\(key) \(groups.count)") }; if groups.count > 13 { many += 1 }
            seconds.append(groups.reduce(0) { $0 + 0.4 + settings.countWait + 0.7 + (Double(settings.countdown) + Double($1.upperBound - $1.lowerBound) / 480 + 0.5) * 60 / top })
            if own.fingers.joined().joined().allSatisfy({ $0 > 0 }) { known += 1 }
            if !own.line.moments.joined().contains(where: { $0.tick == own.tick(3) }) { without.append("\(group):\(key) place") }
        }
    }
    seconds.sort()
    expect("\(all) exercises in three keys can be tried in groups; all fingers are known in \(known)", without.isEmpty && many == 0, "\(without.prefix(8)) few \(few) many \(many)")
    print("     a trial without a mistake: \(Int(seconds[seconds.count / 2])) s, the shortest \(Int(seconds[0])), the longest \(Int(seconds.last!))")

    // MARK: The groups are judged as they stand in the whole
    guard let engraver = Library.shared.engraver else { print("BAD  no engraver"); exit(1) }
    var clean = 0, met = 0, cut = 0, faults: [String] = []
    for group in ["major:run", "minor:run", "major:broken", "major:solid", "major:octaves", "major:thirds", "chromatic:run"] where Drill(group) != nil {
        for key in [7, 4, 10] {
            guard let own = shared.walled(group, Wall(key: key, tempo: 240, place: 0, hand: 2, day: 0)), let whole = try? own.line.sheet.engraved(engraver).piece else { continue }
            for ticks in Wall.groups(own.line.moments, beat: 480) { for hand in [nil, 0, 1] {
                let (piece, notes, begins) = whole.part(ticks, hand)
                guard !notes.isEmpty else { continue }
                cut += 1
                func play(_ change: ([Press]) -> [Press]) -> Passage {
                    let passage = Passage(piece, settings, tempo: 80, hand: hand, extract: ("wall", "", 0), strict: settings.strict)
                    passage.schedule(start: 10, tick: passage.pace); perform(passage, change(score(passage))); passage.score(at: passage.end + 1); passage.judge()
                    return passage
                }
                let right = play { $0 }
                if right.isClean { clean += 1 } else { faults.append("\(group):\(key) \(ticks) \(hand ?? 2) \(right.evenly?.problems ?? [])") }
                // One wrong key: it is found at its place in the whole.
                let place = Int.random(in: 0..<notes.count, using: &dice), note = whole.notes[notes[place]]
                let slipped = play { $0.map { press in press.key == note.key && abs(press.on - (10 + Double(note.start - begins) * 60 / 80 / 480)) < 0.001 ? Press(key: press.key + (piece.notes.contains { $0.key == press.key + 1 } ? -1 : 1), on: press.on, off: press.off) : press } }
                if !slipped.isClean, let first = slipped.faulty.min(by: { $0.tick < $1.tick }), first.tick + begins == note.start { met += 1 }
            } }
        }
    }
    expect("\(cut) groups cut out of exercises: clean when all is right in \(clean), a wrong key found at its place in \(met)", clean == cut && 100 * met >= 97 * cut, faults.prefix(5).joined(separator: "; "))

    // MARK: The engine itself
    let statistics = Statistics(root.appending(path: "statistics"))
    var ends: [String: Int] = [:], asked: [String] = [], rounds = 0, lasted: [Double] = []
    for run in 0..<24 {
        Speeds.shared = Speeds(isKept: false); Speeds.shared.today = { day }; day = 10
        let own = course(), groups = ["major:run", "minor:run", "major:broken", "major:octaves"], group = groups[run % groups.count], tempo = 300
        var wall = Wall(key: 7, tempo: tempo, place: 6, hand: 0, day: day)
        // It breaks at one place, in one hand or between both; or only where groups are joined; or everywhere. The new way helps, or it does not.
        let kind = [Wall.Answer.place, .place, .joining, .all][run / 4 % 4], helps = run % 3 != 0, isBoth = run % 8 > 5
        guard let walled = own.walled(group, wall) else { continue }
        let ticks = walled.line.moments[0].map(\.tick), bad = ticks[6]
        var steps = [wall.step.rawValue]
        for _ in 0..<8 {
            guard wall.isDue(day) else { day += 1; continue }
            let waller = Waller(Player(), statistics, own, walled, wall, isAsked: false), hands = Hands { waller.key($0, $1, at: $2) }, begun = now
            waller.start(settings, waiting: false)
            var phase: Waller.Phase?, at = 0.0
            let isOver = await Clock.run(3600, each: {
                hands.see(waller.passage) { passage in
                    let quick = waller.next.map { $0.tempo > tempo * 9 / 10 } ?? false, begins = waller.part?.begins ?? 0, isNew = waller.phase == .ways && waller.both?.next?.way == 1 || waller.phase == .place && helps
                    guard quick, !(isNew && helps) else { return [] }
                    if kind == .all { return Set(passage.piece.notes.filter { $0.key > 0 }.prefix(1).map { [$0.staff, $0.start] }) }
                    if kind == .joining, waller.phase == .trial { return [] }
                    if isBoth, passage.hand != nil { return [] }
                    return passage.hand == 1 ? [] : [[0, bad - begins]]
                }
                guard waller.phase != phase || now > at + 5 else { return }
                (phase, at) = (waller.phase, now)
                func later(_ go: @escaping () -> Void) { Clock.at(now + 3, go) }
                switch waller.phase {
                case .notice: later { if waller.phase == .notice { waller.test() } }
                case .answer: asked.append("\(group) \(kind.rawValue)\(isBoth ? ", both hands" : ""): \(waller.answer)"); later { if waller.phase == .answer { waller.proceed() } }
                case .change: later { if waller.phase == .change { waller.compare() } }
                case .said: later { if waller.phase == .said { waller.wall.step == .ways ? waller.proceed() : waller.leave() } }
                default: break
                }
            }) { waller.isDone }
            if !isOver { ends["does not end in \(waller.phase)", default: 0] += 1 }
            if steps.count == 1 { lasted.append(now - begun) }
            rounds += hands.rounds
            waller.stop()
            guard let next = Speeds.shared.stops[group] else { break }
            wall = next
            steps.append(wall.step.rawValue)
            day += 1
        }
        ends["\(kind.rawValue)\(kind == .all ? "" : helps ? ", helped" : ", not helped"): \(steps.reduce(into: [String]()) { if $0.last != $1 { $0.append($1) } }.joined(separator: " → "))", default: 0] += 1
        if kind != .all, wall.answer != (kind == .place ? .place : .joining) { ends["wrong answer: \(kind.rawValue) as \(wall.answer?.rawValue ?? "none")", default: 0] += 1 }
        if kind == .place, wall.side != (isBoth ? 2 : 0) { ends["wrong hand", default: 0] += 1 }
        if kind == .place, !isBoth, let at = wall.at, ticks[at] != bad { ends["wrong note", default: 0] += 1 }
    }
    for end in ends.sorted(by: { $0.key < $1.key }) { print("     \(end.value) × \(end.key)") }
    for text in asked.reduce(into: [String]())({ if !$0.contains($1) { $0.append($1) } }).prefix(12) { print("     \(text)") }
    lasted.sort()
    expect("the engine leads 24 players through all of it, \(rounds) rounds; the first day takes \(Int((lasted.first ?? 0) / 60)) to \(Int((lasted.last ?? 0) / 60)) min", !ends.keys.contains { $0.hasPrefix("does not") || $0.hasPrefix("wrong") })
    Settings().save()
    print(bad == 0 ? "All well." : "\(bad) BAD"); exit(bad == 0 ? 0 : 1)
}
Task { @MainActor in await go() }
RunLoop.main.run()
