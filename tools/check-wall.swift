// A tempo that an exercise does not get past: how often it is found, and how often a player without one is stopped for nothing; what is named, and what comes on the days after.
// Invented players go through the app's own days: Climbing.swift with its smaller parts, Push.swift, Wall.swift; some of them through the engine itself, at a clock that runs by itself.
//   tools/session/build.sh OUT tools/check-wall.swift -O     with the keys of tools/player.swift; HOMEDIR=(an empty folder) OUT FOLDER [PLAYERS [NOTES]], an empty one, beside it the folder `data` (see Engraver.swift)
import Foundation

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

enum Kind: String, CaseIterable { case learner, slow, pauses, away, careless, joins, wallOne, wallAway, wallTwo, wallAll }
/// One who learns: each step from note to note has the fastest tempo at which the hand can do it, today and at best.
struct Learner {
    let kind: Kind, steps: Int, goal: Double, form: Double, tau: Double, slip: Double, places: [Int]
    var first: [Double], top: [Double], whole = 1e9, practised = 0.0
    let keys: [Int: Double]

    init(_ kind: Kind, steps: Int, goal: Double, keys: [Int], form: Double) {
        (self.kind, self.steps, self.goal, self.form) = (kind, steps, goal, form)
        let base = u(0.35, 0.65) * goal, wall = goal * u(0.6, 0.9), place = steps > 4 ? Int.random(in: 2..<steps - 2, using: &dice) : Int.random(in: 0..<steps, using: &dice), other = steps > 2 ? 1 + (place + steps / 3) % (steps - 2) : 0
        first = (0..<steps).map { _ in base * u(1, 1.25) }
        top = (0..<steps).map { _ in goal * u(1.25, 1.7) }
        tau = kind == .slow ? u(50, 140) : u(10, 35)
        slip = kind == .careless ? u(0.10, 0.20) : u(0.01, 0.05)
        self.keys = Dictionary(uniqueKeysWithValues: keys.map { ($0, keys.count == 1 ? 1 : 1 + 0.02 * gauss()) })
        switch kind {
        case .wallOne, .wallAway: (top[place], places) = (wall, [place])
        case .wallTwo: (top[place], top[other], places) = (wall, wall * u(1, 1.04), [place, other])
        case .wallAll: (top, places) = (top.map { _ in wall * u(1, 1.12) }, [])
        case .joins: (whole, places) = (wall, [])
        default: places = []
        }
        for step in 0..<steps { first[step] = min(first[step], 0.9 * top[step]) }
    }
    func limits(_ today: Double, _ key: Int) -> [Double] { zip(first, top).map { ($1 - ($1 - $0) * exp(-practised / tau)) * today * (keys[key] ?? 1) } }
    /// Days without it: some of what was learned goes. `loss`: of a turn, on each day.
    mutating func leave(_ days: Int, _ loss: Double) { practised = max(0, practised - loss * Double(days)) }
    /// Where it breaks at this tempo: some of its steps, or all of it with its joins. `times`: so often each step comes in it.
    func breaks(_ tempo: Double, _ limits: [Double], _ today: Double, _ part: Range<Int>? = nil, slip share: Double = 1, times: Int = 1) -> Int? {
        let own = part ?? 0..<steps
        if u(0, 1) < slip * share { return Int.random(in: own, using: &dice) }
        if part == nil, whole < 1e9, !can(tempo, whole * today) { return [steps / 4, steps / 2, 3 * steps / 4].randomElement(using: &dice)! }
        for _ in 0..<times { if let step = own.first(where: { !can(tempo, limits[$0]) }) { return step } }
        return nil
    }
}

/// `rest`: the day on which it is put away after two changes, the days from one turn to the next up to then, and the day on which it comes again.
struct Life { var found: Int?, turn: Int?, wall: Wall?, isRight = false, plays = 0, done: Int?, past: Int?, seen: [String] = [], faster = 0, parts = 0, rest: (day: Int, gap: Int, back: Int?)?, rests = 0 }

/// One day of an exercise as SightReader goes through it: its keys one after the other while it has time, each round counted and kept, those in free tempo, too. `next`: what the ladder has for it;
/// `seconds`: how long a round is at a tempo; `plays`: whether one with the beat is clean; `over`: a key was put away. How many rounds with the beat it were.
@MainActor func work(_ id: String, _ push: Push, seconds: (Int) -> Double, _ next: () -> Climb?, over: (Climb) -> Void = { _ in }, plays: (Climb) -> Bool) -> Int {
    let speeds = Speeds.shared
    var count = 0
    while count < 400, var climb = next() {
        while !climb.isOver, count < 400 {
            let at = climb.tempo
            climb.seconds += seconds(at)
            let isLate = push.minutes > 0 && speeds.climbs(today: id).filter { $0.key != climb.key }.reduce(climb.seconds) { $0 + $1.seconds } >= Double(60 * push.minutes)
            var isClean = false
            if case .free = climb.round { _ = climb.count(.free, push, isLate: isLate) } else {
                count += 1
                isClean = plays(climb)
                _ = climb.count(isClean ? .clean : .mistake, push, isLate: isLate)
            }
            _ = speeds.keep(climb, of: id, clean: isClean ? at : nil)
        }
        if climb.isOver { over(climb) }
    }
    return count
}

@MainActor func go() async {
    Later.begin()
    let root = URL(fileURLWithPath: CommandLine.arguments[1]), players = CommandLine.arguments.count > 2 ? Int(CommandLine.arguments[2])! : 500
    let settings = Settings(), rule = settings.wall, push = settings.push, group = "major:run"
    var day = 0, number = 0
    Settings().save()
    func course(_ subject: Subject = .technique, _ settings: Settings) -> Course {
        number += 1
        let course = Course(subject, settings, root.appending(path: "wall-\(number)"))
        course.today = { day }
        return course
    }
    func course(_ subject: Subject = .technique) -> Course { course(subject, settings) }
    let shared = course(), goal = shared.goal(group), key = 7, blind: Course = { var own = settings; own.wall.isOn = false; return course(.technique, own) }()

    /// So many turns of one player with one exercise. `every`: the days from one turn to the next; on each day without it something is forgotten. `helps`: which change at the wall, by its number in the table, lets the place get faster, -1 for none; nothing: only up to
    /// the answer of the trial. `sees`: the app looks for walls.
    func live(_ learner: Learner, keys: [Int], turns: Int, every: Int = 1, forgets: Double = 0, helps: Int? = nil, sees: Bool = true) -> Life {
        var p = learner, out = Life(), focus = p.places.first ?? 0
        let speeds = Speeds(isKept: false), own = sees ? shared : blind
        (Speeds.shared, day) = (speeds, 0)
        speeds.today = { day }
        let whole = Course.Exercise(id: group, group: group, keys: keys, goal: goal)
        var last = 0
        let per = Double(Drill(group)!.figure), steps = p.steps
        for turn in 0..<turns {
            // A week with it and a week without; or four weeks without it, after a month.
            let d = every * turn + (p.kind == .pauses ? 7 * (turn / 7) : [.away, .wallAway].contains(p.kind) && turn >= 30 ? 28 : 0)
            day = d
            if d > last + every { p.leave(d - last - every, 0.3) }
            p.leave(every - 1, forgets)
            last = d
            let today = 1 + p.form * gauss()
            // What stands at a wall comes first.
            if var wall = speeds.stops[group], wall.isDue(d) {
                let limits = p.limits(today, wall.key), near = wall.answer == .all ? 0..<p.steps : max(0, focus - 3)..<min(p.steps, focus + 4)
                switch wall.step {
                case .trial:
                    let (answer, place, plays) = trial(p, limits, today, wall)
                    if out.found == nil { (out.found, out.turn, out.isRight, out.plays) = (d, turn, place != nil, plays) }
                    focus = place ?? focus
                    wall.answered(answer, d)
                    if out.wall == nil { out.wall = wall }
                    if helps == nil { return out }
                    wall.table = (answer.answer == .all ? [Wall.Kind.grouped, .fingers] : [.turn, .black, .grouped, .fingers]).map { .init(kind: $0) }
                case .ways:
                    var both = Fingering.Trial([rule.slow, 100, rule.trial].flatMap { Array(repeating: wall.tempo * $0 / 100, count: rule.again) }, ahead: max(2, rule.again))
                    let isIt = wall.change == helps
                    while let next = both.next { let limit = limits[near].min()! * (isIt && next.way == 1 ? 1.35 : 1); both.count(can(Double(next.tempo), limit), 1) }
                    wall.compared(isBetter: both.winner == 1, words: "new", d)
                    // What helped goes on helping.
                    if both.winner == 1, isIt { for step in near { p.top[step] = max(p.top[step], 1.4 * Double(wall.tempo)); p.first[step] = max(p.first[step], 1.2 * Double(wall.tempo)) } }
                case .groups:
                    // By itself it has as much time as it takes.
                    var alone = push
                    alone.minutes = 0
                    _ = work(group + "~place", alone, seconds: { _ in 0 }, { speeds.climb(group + "~place", [wall.key], start: wall.tempo * rule.slow / 100, most: wall.top(rule), per: per, reads: false, push) }, over: { wall.played($0.fastest ?? 0, rule, d) }) {
                        p.breaks(Double($0.tempo), limits, today, near, slip: 0.3) == nil
                    }
                case .rest: out.rests += 1
                default: break
                }
                wall.isSaid = true
                out.seen.append("\(d) \(wall.step.rawValue)\(wall.step == .ways ? " \(wall.change + 1)" : "")")
                speeds.stop(wall, group)
            }
            guard let exercise = [own.smaller(whole), whole].compactMap({ $0 }).first(where: own.isOpen) else { continue }
            if out.rest != nil, out.rest!.back == nil { out.rest!.back = d }
            let isPart = exercise.variation == "part", isAtWork = speeds.stops[group]?.isAtWork == true
            if isPart { out.parts += 1 }
            // At a wall no other key opens, and it goes no faster than it is clean.
            let most = isAtWork ? speeds.stops[group]!.most(exercise.goal, rule) : exercise.goal, met = isAtWork ? exercise.keys.filter { speeds.last["\(exercise.id):\($0)"] != nil } : [], open = met.isEmpty ? exercise.keys : met
            _ = work(exercise.id, push, seconds: { (Double(steps) + 4 * per) * 60 / Double($0) }, { speeds.climb(exercise.id, open, start: Int(Double(push.firstTempo) * per), most: most, per: per, isHeld: isAtWork, push) }, over: { own.climbed(exercise, $0) }) { climb in
                let (at, key) = (climb.tempo, climb.key), limits = p.limits(today, key), some = isPart ? speeds.spot(group, key).map { max(0, $0.place - 4)..<min(p.steps, $0.place + 5) } : nil
                let broken = p.breaks(Double(at), limits, today, some), isClean = broken == nil
                if isAtWork, Double(at) > 0.86 * Double(speeds.stops[group]!.tempo) { out.faster += 1 }
                speeds.tried(group, key, at: at, isClean, broken.map { [($0, 0)] } ?? [])
                if let broken, !isPart { speeds.note([(broken, 0)], of: group, key) }
                return isClean
            }
            p.practised += 1
            if out.rest == nil, let own = speeds.stops[group], own.step == .rest { out.rest = (d, own.away / rule.rest, nil) }
            if speeds.records[group]?.isDone == true, out.done == nil { out.done = d }
            if speeds.stops[group]?.step == .past, out.past == nil { out.past = d }
            if out.done != nil, helps == nil { break }
        }
        return out
    }
    /// Each group by itself; a step belongs to the group in which the note is that it goes to.
    let line = shared.walled(group, Wall(key: key, tempo: goal / 2, place: 0, hand: 0, day: 0))!, ticks = line.line.moments[0].map(\.tick), steps = ticks.count, parts = Wall.groups(line.line.moments, beat: 480)
    print("     \(group): \(steps) notes, goal \(goal) notes a minute, \(parts.count) groups")
    func trial(_ p: Learner, _ limits: [Double], _ today: Double, _ wall: Wall) -> (Wall.Trial, Int?, Int) {
        var trial = Wall.Trial(parts, both: Set(parts.indices)), plays = 0
        while let (group, hand) = trial.next {
            plays += 1
            let own = ticks.indices.filter { parts[group].contains(ticks[$0]) && ticks[$0] > parts[group].lowerBound }
            // One hand is enough to stop it: the right one.
            let broken = hand == 1 ? nil : p.breaks(Double(wall.top(rule)), limits, today, own.first!..<own.last! + 1, slip: 0.3)
            trial.count(broken == nil, broken.map { .init(tick: ticks[$0], hand: 0) })
        }
        guard trial.answer == .place else { return (trial, nil, plays) }
        let named = trial.failed[0].map { parts[$0] }
        return (trial, p.places.first { place in named.contains { $0.contains(ticks[place]) } }, plays)
    }

    // MARK: Is it one?
    func percent(_ part: Int, _ all: Int) -> Int { all == 0 ? 0 : Int((100 * Double(part) / Double(all)).rounded()) }
    var table: [String: (named: Int, place: Int, right: Int)] = [:]
    let one = [0.02, 0.04, 0.07]
    for (keys, forms, count, every, forgets) in [([key], one, players, 1, 0), ([key], one, players / 2, 2, 0), ([key], one, players / 2, 3, 0), ([key], [0.04], players / 2, 2, 0.3), ([key], [0.04], players / 2, 3, 0.3), (Array(0..<15), [0.04], players / 4, 1, 0)] as [([Int], [Double], Int, Int, Double)] {
        for form in forms {
            print("     \(keys.count) key\(keys.count == 1 ? "" : "s"), \(["every day", "every second day", "every third day"][every - 1])\(forgets > 0 ? ", \(forgets) of a turn forgotten a day" : ""), form ±\(Int(form * 100)) %, \(count) of each; sent to the trial, on day | place, joining, all of it | the right place")
            for kind in Kind.allCases {
                let lives = (0..<count).map { _ in live(Learner(kind, steps: steps, goal: Double(goal), keys: keys, form: form), keys: keys, turns: 90, every: every, forgets: forgets) }, found = lives.filter { $0.found != nil }
                func times(_ answer: Wall.Answer) -> Int { found.filter { $0.wall!.answer == answer }.count }
                let days = found.map { $0.found! }.sorted(), right = found.filter { $0.wall!.answer == .place && $0.isRight }.count
                table["\(kind) \(keys.count) \(Int(form * 100)) \(every) \(forgets > 0)"] = (percent(times(.place) + times(.joining), count), percent(times(.place), count), percent(right, times(.place)))
                print("       \(kind.rawValue.padding(toLength: 9, withPad: " ", startingAt: 0)) \(percent(found.count, count)) %, \(days.isEmpty ? "-" : "\(days[days.count / 2])") | \(percent(times(.place), count)) \(percent(times(.joining), count)) \(percent(times(.all), count)) % | \(times(.place) == 0 || !kind.rawValue.hasPrefix("wall") ? "-" : "\(percent(right, times(.place))) %") | learned \(percent(lives.filter { $0.done != nil }.count, count)) %, smaller parts on \(lives.reduce(0) { $0 + $1.parts } / count) days, \(found.isEmpty ? 0 : found.map(\.plays).sorted()[found.count / 2]) plays")
            }
        }
    }
    for (every, forgets) in [(1, false), (2, false), (3, false), (2, true), (3, true)] { for form in forgets ? [4] : [2, 4, 7] {
        func own(_ kind: Kind) -> (named: Int, place: Int, right: Int) { table["\(kind) 1 \(form) \(every) \(forgets)"]! }
        expect("every \(every == 1 ? "day" : "\(every) days")\(forgets ? ", some of it forgotten" : ""), form ±\(form) %: of 100 walls at one place something is named for \(own(.wallOne).named), the right place in \(own(.wallOne).right) of 100; of 100 who simply learn \(own(.learner).named) are stopped for nothing, of the careless \(own(.careless).named); after four weeks without it \(own(.away).named), of 100 walls \(own(.wallAway).named)",
               own(.wallOne).named >= 90 && own(.wallOne).right >= 95 && own(.learner).named <= 5 && own(.careless).named <= 3 && own(.away).named <= 5 && own(.wallAway).named >= 90)
    } }

    // MARK: What comes after it
    var left: [String: Int] = [:], faster = 0
    let count = players / 2
    /// Those whose trial gives one of these answers: how many get past the wall, and after how many days.
    func past(_ kind: Kind, _ helps: Int, _ answers: [Wall.Answer], _ count: Int) -> (got: [Int], all: Int, done: Int) {
        var got: [Int] = [], all = 0, done = 0
        for _ in 0..<count {
            let life = live(Learner(kind, steps: steps, goal: Double(goal), keys: [key], form: 0.04), keys: [key], turns: 250, helps: helps)
            faster += life.faster
            guard let answer = life.wall?.answer, answers.contains(answer) else { continue }
            all += 1
            if life.done != nil { done += 1 }
            if let found = life.found, let own = life.past { got.append(own - found) }
        }
        return (got.sorted(), all, done)
    }
    for helps in 0..<4 {
        let own = past(.wallOne, helps, [.place, .joining], helps == 0 ? count : count / 2)
        expect("where change \(helps + 1) is the one that helps, \(own.got.count) of \(own.all) get past the wall, \(own.got.isEmpty ? 0 : own.got[own.got.count / 2]) days after the trial, 9 of 10 within \(own.got.isEmpty ? 0 : own.got[own.got.count * 9 / 10]); \(own.done) reach the goal", 10 * own.got.count >= 8 * own.all)
    }
    let two = past(.wallTwo, 0, [.place, .joining], count / 2)
    expect("two places with a wall: \(two.got.count) of \(two.all) get past the first one, \(two.done) past both, up to the goal", 10 * two.got.count >= 8 * two.all && 10 * two.done >= 6 * two.all)
    for helps in 0..<2 {
        let own = past(.wallAll, helps, [.all], count)
        expect("the whole hand has a wall and change \(helps + 1) of all of it helps: \(own.got.count) of \(own.all) get past it, \(own.got.isEmpty ? 0 : own.got[own.got.count / 2]) days after the trial", own.all == 0 || 10 * own.got.count >= 8 * own.all)
    }
    // What a change and a rest cost those who only learn slowly.
    for kind in [Kind.learner, .slow, .careless] {
        var all: [[Life]] = [[], []]
        for number in 0..<count / 2 { for sees in [false, true] {
            dice = Dice(s: UInt64(1000 + number))
            let learner = Learner(kind, steps: steps, goal: Double(goal), keys: [key], form: 0.04)
            all[sees ? 1 : 0].append(live(learner, keys: [key], turns: 200, helps: -1, sees: sees))
        } }
        let days = all.map { $0.map { $0.done ?? 200 }.sorted() }, middle = days.map { $0[$0.count / 2] }, rested = all[1].filter { $0.rests > 0 }.count
        expect("\(kind.rawValue): \(percent(all[1].filter { $0.found != nil }.count, count / 2)) of 100 get a trial and \(percent(rested, count / 2)) a rest; at the goal after \(middle[1]) days in the middle, without the app's looking for walls after \(middle[0]); within 200 days \(all[1].filter { $0.done != nil }.count) and \(all[0].filter { $0.done != nil }.count) of \(count / 2)",
               Double(middle[1]) <= 1.15 * Double(middle[0]) + 3)
    }
    dice = Dice(s: 11)
    var walked: [String] = [], rests = 0, seldoms = 0, again = 0, named = 0
    for every in 1...3 {
        let lives = (0..<count / 4).map { _ in live(Learner(.wallOne, steps: steps, goal: Double(goal), keys: [key], form: 0.04), keys: [key], turns: 200, every: every, helps: -1) }, all = lives.compactMap(\.rest)
        let left = all.compactMap { rest in rest.back.map { $0 - rest.day } }.sorted(), gaps = Dictionary(grouping: all, by: \.gap).mapValues(\.count).sorted { $0.key < $1.key }.map { "\($0.value) with \($0.key)" }.joined(separator: ", ")
        expect("who plays every \(every == 1 ? "day" : "\(every) days") and two changes did not help: it comes again after \(left.isEmpty ? 0 : left[left.count / 2]) days in the middle, \(left.first ?? 0) to \(left.last ?? 0)", left.count > count / 8 && left[left.count / 2] >= rule.rest * every && left[left.count / 2] <= (rule.rest + 1) * every, "days from turn to turn: \(gaps)")
    }
    for _ in 0..<count {
        let life = live(Learner(.wallOne, steps: steps, goal: Double(goal), keys: [key], form: 0.04), keys: [key], turns: 400, helps: -1)
        guard life.wall?.answer == .place || life.wall?.answer == .joining else { continue }
        named += 1
        let steps = life.seen.map { $0.split(separator: " ").dropFirst().joined(separator: " ") }
        if steps.contains("rest") { rests += 1 }
        if let end = steps.firstIndex(of: "seldom") {
            seldoms += 1
            if steps[end...].contains("ways 1") { again += 1 }
            if walked.isEmpty { walked = life.seen }
        }
        for step in Set(steps) { left[step, default: 0] += 1 }
        faster += life.faster
    }
    print("     where nothing helps, \(named) players:", left.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ")); print("     one of them:", walked.joined(separator: ", "))
    expect("where nothing helps: a rest for \(rests) of \(named), each change of the table and then seldom for \(seldoms), a new trial after that for \(again)", 10 * rests >= 7 * named && 10 * seldoms >= 6 * named && again > 0)
    expect("meanwhile the whole of it is never faster than \(rule.cap) % of the limit", faster == 0, "\(faster) times")

    // MARK: No other key opens
    // A new exercise begins in one key, and there it has a wall below its first tempo: until it is past that no other key comes. Where the settings ask for some keys on each day the others came
    // before the wall is found, and none that is new comes while it is worked on.
    for (keys, minutes, helps) in [(0, 10, 0), (0, 10, 1), (0, 0, 0), (3, 10, 0)] {
        var some = settings
        (some.push.keys, some.push.minutes) = (keys, minutes)
        let own = course(.technique, some), speeds = Speeds(isKept: false), push = some.push, per = Double(Drill(group)!.figure), limit = Int(0.8 * Double(push.firstTempo) * per)
        (Speeds.shared, day) = (speeds, 0)
        speeds.today = { day }
        own.reach(group, 300); own.focus(on: Drill.Family.scales.rawValue)
        var came: [[Int]] = [], seen: [String] = [], isGood = false, over: Int?, fastest = 0, first = -1, new = 0, start = 0, isOther = false
        while came.count < 150, !isOther {
            if let (id, found) = own.wallTurn, let walled = own.walled(id, found) {
                var wall = found
                switch wall.step {
                case .trial:
                    let tick = walled.tick(wall.place)
                    var trial = Wall.Trial(walled.groups, both: [])
                    while let (group, _) = trial.next { let isIt = trial.groups[group].contains(tick) && trial.groups[group].lowerBound < tick; trial.count(!isIt, isIt ? .init(tick: tick, hand: 0) : nil) }
                    wall.answered(trial, day)
                    wall.table = [.init(kind: .turn), .init(kind: .black)]
                case .ways:
                    isGood = isGood || wall.change == helps
                    wall.compared(isBetter: wall.change == helps, words: "new", day)
                case .groups: wall.played(wall.top(rule), rule, day)
                default: break
                }
                wall.isSaid = true
                seen.append("\(day) \(found.step.rawValue) in \(wall.key)")
                if wall.step == .whole, over == nil { over = came.count }
                speeds.stop(wall, id)
            }
            let isAtWork = speeds.stops[group]?.isAtWork == true, known = Set(came.joined())
            var heard: [Int] = [], turn: Course.Exercise?
            _ = work(group, push, seconds: { (Double(steps) + 4 * per) * 60 / Double($0) }, {
                // Another exercise when this one had its time.
                guard case .climb(let exercise, let climb)? = own.nextTurn(push), exercise.id == group else { isOther = isOther || heard.isEmpty; return nil }
                turn = exercise
                return climb
            }, over: { own.climbed(turn!, $0) }) { climb in
                if first < 0 { (first, start) = (climb.key, climb.tempo) }
                let (at, key) = (climb.tempo, climb.key), isClean = key != first || isGood || at <= limit
                if !heard.contains(key) { heard.append(key) }
                if isAtWork, let wall = speeds.stops[group] { fastest = max(fastest, 100 * at / wall.tempo) }
                speeds.tried(group, key, at: at, isClean, isClean ? [] : [(5, 0)])
                return isClean
            }
            if isAtWork { new += Set(heard).subtracting(known).count }
            came.append(heard)
            day += 1
        }
        let end = over ?? came.count, next = came.indices.first { $0 > 0 && came[$0] != [first] } ?? came.count, all = Set(came.joined()).count, name = "\(keys == 0 ? "as many keys as there is time for" : "\(keys) keys a day"), \(minutes == 0 ? "no longest time" : "\(minutes) minutes")"
        print("     \(name): \(group) begins at \(start) in key \(first); \(seen.joined(separator: ", ")); keys from day to day \(came.map(\.count))")
        let isAlone = keys > 0 || next > end && next <= end + 3
        expect("\(name), the first key stops below the first tempo and change \(helps + 1) helps: trial in that key\(keys > 0 ? "" : ", only it up to day \(next)"), the work on the place over on day \(end), meanwhile \(new) new keys; \(all) of 15 keys within \(came.count) days, at the wall \(fastest) % of the limit at most",
               !isOther && over != nil && seen.first?.hasSuffix("trial in \(first)") == true && isAlone && new == 0 && all == 15 && fastest <= rule.cap)
    }

    // MARK: Rhythms and progressions
    let beats = course(.rhythm), played = beats.path.compactMap { item -> (item: String, own: Walled, places: [Int])? in
        guard Rhythm.places(item) > 1, let own = beats.walled(Course.id(rhythm: item), Wall(key: 0, tempo: 60, place: 0, hand: 0, day: 0)), let bars = own.bars else { return nil }
        return (item, own, Set(own.line.moments.joined().map { Rhythm.place($0.tick, bars.starts) }).sorted())
    }
    let alone = beats.path.filter { Rhythm.places($0) < 2 }, real = beats.path.filter { $0.hasSuffix(":\(Rhythm.piece)") }
    print("     \(played.count) of \(beats.path.count) rhythms have bars for a trial; \(alone.count) have one place only (\(alone.prefix(4).joined(separator: " "))…), \(real.count) are in real pieces")
    let unlike = played.filter { $0.places.count != Rhythm.places($0.item) }
    print("     places as counted and as written differ in \(unlike.count):", unlike.prefix(12).map { "\($0.item) \(Rhythm.places($0.item)) \($0.places.count)" }.joined(separator: ", "))
    /// A rhythm whose bars are others each time: each place of its beat has a limit, and comes some times.
    func rhythm(_ kind: Kind, _ item: String, _ own: Walled, _ places: [Int], form: Double, every: Int) -> Life {
        let goal = beats.goal(rhythm: item), id = Course.id(rhythm: item), speeds = Speeds(isKept: false)
        var p = Learner(kind, steps: places.count, goal: Double(goal), keys: [0], form: form), out = Life()
        (Speeds.shared, day) = (speeds, 0)
        speeds.today = { day }
        for turn in 0..<90 {
            day = every * turn
            let today = 1 + form * gauss(), limits = p.limits(today, 0)
            // Four bars, and a count of one.
            _ = work(id, push, seconds: { 20 * 60 / Double($0) }, { speeds.climb(id, [0], start: push.firstTempo, most: goal, push) }, over: { beats.climbed(rhythm: item, $0) }) { climb in
                let broken = p.breaks(Double(climb.tempo), limits, today, times: 4)
                speeds.tried(id, 0, at: climb.tempo, broken == nil, broken.map { [(places[$0], 0)] } ?? [])
                return broken == nil
            }
            p.practised += 1
            if let wall = speeds.stops[id], wall.step == .trial {
                var trial = Wall.Trial(own.groups, both: [], places: own.places, near: own.near)
                while let (group, _) = trial.next {
                    let ticks = own.line.moments.joined().map(\.tick).filter { trial.groups[group].contains($0) }.sorted()
                    let slip = u(0, 1) < 0.3 * p.slip ? ticks.randomElement(using: &dice) : nil
                    let broken = slip ?? ticks.first { tick in !can(Double(wall.top(rule)), limits[places.firstIndex(of: Rhythm.place(tick, own.bars!.starts))!]) }
                    trial.count(broken == nil, broken.map { .init(tick: $0, hand: 0) })
                }
                let met = trial.answer == .place ? trial.failed[0].flatMap { trial.faults[$0] ?? [] }.map { Rhythm.place($0.tick, own.bars!.starts) } : []
                (out.found, out.turn, out.wall, out.isRight) = (day, turn, wall, p.places.contains { place in 2 * met.filter { $0 == places[place] }.count > met.count })
                out.wall!.answer = trial.answer
                return out
            }
            if speeds.records[id]?.isDone == true { out.done = turn; return out }
        }
        return out
    }
    /// A progression: each of its chords has a limit, in one key after the other.
    func progression(_ kind: Kind, _ group: String, _ items: [String], _ chords: Int, form: Double, every: Int) -> Life {
        let own = course(.harmony), id = Course.id(harmony: group), speeds = Speeds(isKept: false), rounds = settings.harmony.rounds, beats = Harmony.split(group)!.progression.chords.map(\.beats).reduce(0, +)
        var p = Learner(kind, steps: chords, goal: Double(own.goal(harmony: group)), keys: items.compactMap { Harmony.key($0)?.rawValue }, form: form), out = Life()
        (Speeds.shared, day) = (speeds, 0)
        speeds.today = { day }
        for turn in 0..<90 {
            day = every * turn
            let today = 1 + form * gauss()
            _ = work(id, push, seconds: { Double(rounds * beats + 4) * 60 / Double($0) }, { own.climb(harmony: group) }, over: { own.climbed(harmony: group, $0) }) { climb in
                let broken = p.breaks(Double(climb.tempo), p.limits(today, climb.key), today, times: rounds)
                speeds.tried(id, 0, at: climb.tempo, broken == nil, broken.map { [(2 * $0, 2)] } ?? [])
                return broken == nil
            }
            p.practised += 1
            if let wall = speeds.stops[id], wall.step == .trial {
                (out.found, out.turn, out.wall, out.isRight) = (day, turn, wall, p.places.contains(wall.place / 2))
                return out
            }
        }
        return out
    }
    for every in 1...3 {
        let count = max(20, players / 5)
        for kind in [Kind.learner, .slow, .careless, .wallOne, .wallTwo] {
            let lives = (0..<count).map { number in let own = played[number * 7 % played.count]; return rhythm(kind, own.item, own.own, own.places, form: 0.04, every: every) }, found = lives.filter { $0.found != nil }, named = found.filter { $0.wall!.answer != .all }, right = named.filter(\.isRight).count
            let said = "rhythms, every \(every == 1 ? "day" : "\(every) days"), \(kind.rawValue): a wall for \(percent(found.count, count)) of 100, something is named for \(percent(named.count, count)), the right place in \(percent(right, named.count)) of 100, after \(found.isEmpty ? 0 : found.compactMap(\.turn).sorted()[found.count / 2]) turns"
            switch kind {
            case .wallOne: expect(said, 100 * named.count >= 80 * count && 100 * right >= 95 * named.count)
            case .learner: expect(said, 100 * named.count <= 5 * count)
            case .careless: expect(said, 100 * named.count <= 3 * count)
            default: print("     \(said)")
            }
        }
    }
    let voiced = course(.harmony), groups = Dictionary(grouping: voiced.path, by: Harmony.group).compactMap { group, items in Harmony.split(group).map { (group: group, items: items, chords: $0.0.chords.count) } }.filter { $0.chords > 1 }.sorted { $0.group < $1.group }
    for (name, sizes) in [("2 to 4 chords", 2...4), ("5 to 8 chords", 5...8), ("more chords", 9...99)] {
        let some = groups.filter { sizes.contains($0.chords) }, count = max(20, players / 10)
        guard !some.isEmpty else { print("     no progressions of \(name)"); continue }
        for kind in [Kind.learner, .careless, .wallOne] { for every in kind == .wallOne ? [1, 3] : [1] {
            let lives = (0..<count).map { number in let own = some[number * 7 % some.count]; return progression(kind, own.group, own.items, own.chords, form: 0.04, every: every) }, found = lives.filter { $0.found != nil }, right = found.filter(\.isRight).count
            let said = "\(some.count) progressions of \(name), every \(every == 1 ? "day" : "\(every) days"), \(kind.rawValue): a wall for \(percent(found.count, count)) of 100, at the right chord \(percent(right, found.count)) of 100, after \(found.isEmpty ? 0 : found.compactMap(\.turn).sorted()[found.count / 2]) turns"
            if kind != .wallOne { expect(said, 100 * found.count <= 5 * count) } else if sizes.upperBound == 4 { expect(said, 100 * found.count >= 80 * count && 100 * right >= 95 * found.count) } else { print("     \(said)") }
        } }
    }
    // Leaps and four notes in any order: the notes are others each time, each distance or step has a limit.
    let drawings = ["major:leap.1-1.7.t", "major:leap.1-1.12.a", "major:leap.1-1.24.t", "major:leap.3-3.12.t", "major:leap.f1.0.t", "major:orders", "M:orders"].filter { Drill($0) != nil }
    struct Drawing { let places: [Int], tries: [(drill: Drill, notes: [(place: Int, hand: Int)])], share: (Int) -> Double }
    var drawingOf: [String: Drawing] = [:]
    for group in drawings {
        let key = MusicKey(rawValue: 7), base = Drill(group, speed: Double(shared.goal(group)), hand: nil, variation: nil)
        let all = (0..<150).map { number -> (drill: Drill, notes: [(place: Int, hand: Int)]) in
            var own = base
            if base.form == .reach { own.seed = 7000 + number } else { (own.order, own.four) = (number % 24, base.source.isChord || number / 24 % 2 == 0 ? [1, 2, 3, 4] : [1, 2, 3, 5]) }
            let hands = (0...1).map { own.shapes($0, in: key) }
            return (own, (0..<(hands.map(\.count).max() ?? 0)).flatMap { index in (0...1).compactMap { hand in hands[hand].indices.contains(index) ? hands[hand][index].map { ($0, hand) } : nil } })
        }
        drawingOf[group] = Drawing(places: Array(Set(all.flatMap { $0.notes.map(\.place) })).sorted(), tries: all, share: base.odds(in: key).share)
        let each = Dictionary(grouping: all.flatMap(\.notes), by: \.place).mapValues(\.count), sum = each.values.reduce(0, +)
        print("     \(group): \(all[0].notes.count) \(base.form == .reach ? "leaps" : "steps") a time, goal \(shared.goal(group)); of 100 by chance: \(each.sorted { $0.key < $1.key }.map { "\($0.key): \(percent($0.value, sum))" }.joined(separator: ", "))")
    }
    var drawnWalls: [String: Walled] = [:]
    func drawn(_ kind: Kind, _ group: String, form: Double, every: Int) -> Life {
        let own = shared, base = Drill(group)!, isLeap = base.form == .reach, pool = drawingOf[group]!, places = pool.places, goal = own.goal(group), keys = [7, 8, 6], speeds = Speeds(isKept: false), per = Double(base.figure)
        var p = Learner(kind, steps: places.count, goal: Double(goal), keys: keys, form: form), out = Life()
        // A place that comes often enough, as one draws it; far leaps are harder than near ones.
        let common = places.filter { pool.share($0) > 0.1 }, wall = p.top.min()!, focus = common.randomElement(using: &dice)!, near = isLeap ? 1 : 0
        if isLeap { for (index, place) in places.enumerated() { let far = Double(place) / Double(places.last!); (p.first[index], p.top[index]) = (p.first[index] * (1.2 - 0.2 * far), Double(goal) * (1.7 - 0.45 * far)) } }
        if kind == .wallOne { for (index, place) in places.enumerated() { p.top[index] = abs(place - focus) <= near ? wall : max(p.top[index], 1.25 * Double(goal)); p.first[index] = min(p.first[index], 0.9 * p.top[index]) } }
        (Speeds.shared, day) = (speeds, 0)
        speeds.today = { day }
        let whole = Course.Exercise(id: group, group: group, keys: keys, goal: goal)
        for turn in 0..<120 {
            day = every * turn
            let today = 1 + form * gauss()
            var tries: [Int: Int] = [:]
            guard own.isOpen(whole) else { continue }
            _ = work(group, push, seconds: { (Double(pool.tries[0].notes.count) + 4 * per) * 60 / Double($0) }, { speeds.climb(group, keys, start: Int(Double(push.firstTempo) * per), most: goal, per: per, push) }, over: { own.climbed(whole, $0) }) { climb in
                let at = climb.tempo, key = climb.key, limits = p.limits(today, key), number = isLeap ? Int.random(in: 0..<pool.tries.count, using: &dice) : tries[key] ?? Int.random(in: 0..<pool.tries.count, using: &dice), next = pool.tries[number]
                tries[key] = number
                let slip = u(0, 1) < p.slip ? next.notes.randomElement(using: &dice) : nil, broken = slip ?? next.notes.first { !can(Double(at), limits[places.firstIndex(of: $0.place)!]) }
                for mark in next.drill.marks(in: MusicKey(rawValue: 7)) { speeds.tried(group, mark, at: at, broken == nil, broken.map { [$0] } ?? []) }
                return broken == nil
            }
            p.practised += 1
            if let wall = speeds.stops[group], wall.step == .trial {
                let name = "\(group) \(wall.place) \(wall.hand)", own = drawnWalls[name] ?? shared.walled(group, wall)!, limits = p.limits(today, 7)
                drawnWalls[name] = own
                var trial = Wall.Trial(own.groups, both: Set(own.groups.indices.filter { group in own.shapes.allSatisfy { $0.keys.contains { $0 > own.groups[group].lowerBound && own.groups[group].contains($0) } } }), places: own.places, near: own.near)
                while let (number, hand) = trial.next {
                    let ticks = own.groups[number], notes = (0...1).filter { hand == nil || $0 == hand }.flatMap { side in own.shapes[side].filter { $0.key > ticks.lowerBound && $0.key <= ticks.upperBound }.map { (tick: $0.key, hand: side, place: $0.value) } }.sorted { ($0.tick, $0.hand) < ($1.tick, $1.hand) }
                    let broken = u(0, 1) < 0.3 * p.slip ? notes.randomElement(using: &dice) : notes.first { note in !can(Double(wall.top(rule)), limits[places.firstIndex(of: note.place) ?? places.indices.min { abs(places[$0] - note.place) < abs(places[$1] - note.place) }!]) }
                    trial.count(broken == nil, broken.map { .init(tick: $0.tick, hand: $0.hand) })
                }
                let met = trial.answer == .place ? trial.failed[0].flatMap { trial.faults[$0] ?? [] }.compactMap { own.shapes[$0.hand][$0.tick] } : []
                (out.found, out.turn, out.wall, out.isRight) = (day, turn, wall, kind == .wallOne && 2 * met.filter { abs($0 - focus) <= 2 * near }.count > met.count)
                out.wall!.answer = trial.answer
                return out
            }
            if speeds.records[group]?.isDone == true { out.done = turn; return out }
        }
        return out
    }
    for (name, some) in [("leaps", drawings.filter { Drill($0)!.form == .reach }), ("four notes in any order", drawings.filter { Drill($0)!.form == .orders })] { for every in 1...3 {
        let count = max(20, players / 5)
        for kind in [Kind.learner, .slow, .careless, .wallOne] {
            let lives = (0..<count).map { drawn(kind, some[$0 % some.count], form: 0.04, every: every) }, found = lives.filter { $0.found != nil }, named = found.filter { $0.wall!.answer != .all }, right = named.filter(\.isRight).count
            let said = "\(name), every \(every == 1 ? "day" : "\(every) days"), \(kind.rawValue): a wall for \(percent(found.count, count)) of 100, something is named for \(percent(named.count, count)), the right place in \(percent(right, named.count)) of 100, after \(found.isEmpty ? 0 : found.compactMap(\.turn).sorted()[found.count / 2]) turns; learned \(percent(lives.filter { $0.done != nil }.count, count))"
            switch kind {
            case .wallOne: expect(said, 100 * named.count >= 80 * count && 100 * right >= 95 * named.count)
            case .learner: expect(said, 100 * named.count <= 5 * count)
            case .careless: expect(said, 100 * named.count <= 3 * count)
            default: print("     \(said)")
            }
        }
    } }

    // Every progression has groups for the trial, and each place has its chord.
    var bare: [String] = [], tested = 0
    for (group, _, chords) in groups {
        guard let own = voiced.walled(Course.id(harmony: group), Wall(key: 0, tempo: 60, place: 2, hand: 2, day: 0)) else { bare.append("\(group) none"); continue }
        tested += 1
        if own.groups.isEmpty || own.groups.count > chords + 1 { bare.append("\(group) \(own.groups.count) groups") }
        for place in 0..<chords where !own.line.moments.joined().contains(where: { $0.tick >= own.tick(2 * place) && $0.tick < own.tick(2 * place) + 480 }) || own.place(own.tick(2 * place)) == nil { bare.append("\(group) chord \(place)") }
    }
    for own in played { for place in own.places where own.own.place(own.own.tick(place)) == nil || Rhythm.place(own.own.tick(place), own.own.bars!.starts) != place { bare.append("\(own.item) place \(place)") } }
    expect("\(tested) progressions and \(played.count) rhythms can be tried in groups, and each place is told in words", bare.isEmpty && tested == groups.count, bare.prefix(8).joined(separator: "; "))
    for own in played.prefix(6) { print("     \(own.item): \(own.own.groups.count) groups; \(own.places.map { own.own.place(own.own.tick($0)) ?? "-" }.joined(separator: ", "))") }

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
    for kind in Wall.Kind.allCases where kind.isDrawn { for hand in 0...1 {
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
    for group in shared.parts.flatMap({ shared.patterns[$0] ?? [] }) {
        let drill = Drill(group)!, some = drill.form == .orders ? [12, 34, Drill.seam] : drill.form == .reach && !drill.leap.kind.isFind ? [drill.leap.reach - 1] : [12]
        for (key, place) in drill.isDrawn ? some.map({ (Drill.marked, $0) }) : [(7, 3), (1, 3), (12, 3)] {
            let wall = Wall(key: key, tempo: max(60, shared.goal(group) * 6 / 10), place: place, hand: 2, day: 0)
            guard let own = shared.walled(group, wall) else { without.append("\(group):\(key)"); continue }
            all += 1
            let groups = own.groups, top = Double(own.say(wall.top(rule)))
            if drill.isDrawn {
                // The place is in some of the groups and not in all of them.
                let with = groups.filter { group in own.shapes.contains { $0.contains { $0.key > group.lowerBound && group.contains($0.key) && abs($0.value - place) <= own.near } } }.count
                if with == 0 || with == groups.count { without.append("\(group) \(place): in \(with) of \(groups.count) groups") }
            }
            if groups.count < 2 { few += 1; without.append("\(group):\(key) \(groups.count)") }; if groups.count > 13 { many += 1 }
            seconds.append(groups.reduce(0) { $0 + 0.4 + settings.countWait + 0.7 + (Double(settings.countdown) + Double($1.upperBound - $1.lowerBound) / 480 + 0.5) * 60 / top })
            if own.fingers.joined().joined().allSatisfy({ $0 > 0 }) { known += 1 }
            if !own.line.moments.joined().contains(where: { $0.tick == own.tick(place) }) { without.append("\(group):\(key) place") }
        }
    }
    seconds.sort()
    expect("\(all) exercises in three keys can be tried in groups; all fingers are known in \(known)", without.isEmpty && many == 0, "\(without.prefix(8)) few \(few) many \(many)")
    print("     a trial without a mistake: \(Int(seconds[seconds.count / 2])) s, the shortest \(Int(seconds[0])), the longest \(Int(seconds.last!))")

    // MARK: The groups are judged as they stand in the whole
    guard let engraver = Library.shared.engraver else { print("BAD  no engraver"); exit(1) }
    var clean = 0, met = 0, cut = 0, faults: [String] = []
    for group in ["major:run", "minor:run", "major:broken", "major:solid", "major:octaves", "major:thirds", "chromatic:run"] + drawings where Drill(group) != nil {
        for key in Drill(group)!.isDrawn ? [Drill.marked] : [7, 4, 10] {
            guard let own = shared.walled(group, Wall(key: key, tempo: 240, place: Drill(group)!.isDrawn ? 12 : 0, hand: 2, day: 0)), let whole = try? own.line.sheet.engraved(engraver).piece else { continue }
            for ticks in own.groups { for hand in [nil, 0, 1] {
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
    /// Up to eight days with what stands at a wall, each of them until it is over; `slips` says where the player goes wrong.
    func lead(_ own: Course, _ id: String, _ first: Wall, _ name: String, _ slips: @escaping (Waller, Passage) -> Set<[Int]>) async -> (wall: Wall, steps: [String]) {
        var wall = first, steps = [wall.step.rawValue]
        for _ in 0..<8 {
            guard wall.isDue(day) else { day += 1; continue }
            guard let walled = own.walled(id, wall) else { ends["no music for \(id)", default: 0] += 1; break }
            let waller = Waller(Player(), statistics, own, walled, wall, isAsked: false), hands = Hands(key: { waller.key($0, $1, at: $2) }, done: { waller.done() }), begun = now
            waller.start(settings, waiting: false)
            var phase: Waller.Phase?, at = 0.0
            let isOver = await Later.run(3600, each: {
                hands.see(waller.passage) { slips(waller, $0) }
                guard waller.phase != phase || now > at + 5 else { return }
                (phase, at) = (waller.phase, now)
                @MainActor func later(_ go: @escaping () -> Void) { Later.at(now + 3, go) }
                switch waller.phase {
                case .notice: later { if waller.phase == .notice { waller.test() } }
                case .answer: asked.append("\(name): \(waller.answer)"); later { if waller.phase == .answer { waller.proceed() } }
                case .change: later { if waller.phase == .change { waller.compare() } }
                case .said: later { if waller.phase == .said { waller.wall.step == .ways ? waller.proceed() : waller.leave() } }
                default: break
                }
            }) { waller.isDone }
            if !isOver { ends["does not end in \(waller.phase): \(name)", default: 0] += 1 }
            if steps.count == 1 { lasted.append(now - begun) }
            rounds += hands.rounds
            waller.stop()
            guard let next = Speeds.shared.stops[id] else { break }
            wall = next
            steps.append(wall.step.rawValue)
            day += 1
        }
        return (wall, steps)
    }
    func isEasy(_ waller: Waller, _ tempo: Int, _ helps: Bool) -> Bool {
        let quick = waller.next.map { $0.tempo > tempo * 9 / 10 } ?? false, isNew = waller.phase == .ways && waller.both?.next?.way == 1 || waller.phase == .place
        return !quick || isNew && helps
    }
    func way(_ steps: [String]) -> String { steps.reduce(into: [String]()) { if $0.last != $1 { $0.append($1) } }.joined(separator: " → ") }
    for run in 0..<24 {
        Speeds.shared = Speeds(isKept: false); Speeds.shared.today = { day }; day = 10
        let own = course(), groups = ["major:run", "minor:run", "major:broken", "major:octaves"], group = groups[run % groups.count], tempo = 300
        let begun = Wall(key: 7, tempo: tempo, place: 6, hand: 0, day: day)
        // It breaks at one place, in one hand or between both; or only where groups are joined; or everywhere. The new way helps, or it does not.
        let kind = [Wall.Answer.place, .place, .joining, .all][run / 4 % 4], helps = run % 3 != 0, isBoth = run % 8 > 5
        guard let walled = own.walled(group, begun) else { continue }
        let ticks = walled.line.moments[0].map(\.tick), bad = ticks[6]
        let (wall, steps) = await lead(own, group, begun, "\(group) \(kind.rawValue)\(isBoth ? ", both hands" : "")") { waller, passage in
            if isEasy(waller, tempo, helps) { return [] }
            if kind == .all { return Set(passage.piece.notes.filter { $0.key > 0 }.prefix(1).map { [$0.staff, $0.start] }) }
            if kind == .joining, waller.phase == .trial || isBoth && passage.hand != nil { return [] }
            if isBoth, passage.hand != nil { return [] }
            return passage.hand == 1 ? [] : [[0, bad - (waller.part?.begins ?? 0)]]
        }
        ends["\(kind.rawValue)\(helps ? ", helped" : ", not helped"): \(way(steps))", default: 0] += 1
        if wall.answer != kind { ends["wrong answer: \(kind.rawValue) as \(wall.answer?.rawValue ?? "none")", default: 0] += 1 }
        if kind == .place, wall.side != (isBoth ? 2 : 0) { ends["wrong hand", default: 0] += 1 }
        if kind == .place, !isBoth, let at = wall.at, ticks[at] != bad { ends["wrong note", default: 0] += 1 }
    }
    // A rhythm and a progression in turns: one of its places, or one of its chords, stops it.
    for run in 0..<16 {
        Speeds.shared = Speeds(isKept: false); Speeds.shared.today = { day }; day = 10
        let isRhythm = run % 2 == 0, helps = run % 4 < 2, beat = played[run * 5 % played.count], chords = groups[run * 7 % groups.count], tempo = isRhythm ? 80 : 90
        let id = isRhythm ? Course.id(rhythm: beat.item) : Course.id(harmony: chords.group), place = isRhythm ? beat.places[run / 2 % beat.places.count] : 2 * (run / 2 % chords.chords)
        var own: Walled?
        let (wall, steps) = await lead(isRhythm ? beats : voiced, id, Wall(key: 0, tempo: tempo, place: place, hand: isRhythm ? 0 : 2, day: day), id) { waller, passage in
            own = waller.own
            if isEasy(waller, tempo, helps) { return [] }
            let begins = waller.part?.begins ?? 0
            return Set(passage.piece.notes.filter { note in
                guard note.key > 0, note.end > note.start else { return false }
                if let bars = waller.own.bars { return Rhythm.place(note.start + begins, bars.starts) == place }
                // It is the way to that chord which stops it.
                return note.start > 0 && waller.own.chords.enumerated().contains { $0.offset % waller.own.round == place / 2 && $0.element.tick == note.start + begins }
            }.map { [$0.staff, $0.start] })
        }
        ends["\(isRhythm ? "a rhythm" : "a progression")\(helps ? ", helped" : ", not helped"): \(way(steps))", default: 0] += 1
        guard let own, let at = wall.at, let hand = own.line.hands.first(where: { own.line.moments[$0].indices.contains(at) }), wall.answer == .place else { ends["wrong answer: \(id) at \(place) as \(wall.answer?.rawValue ?? "none")", default: 0] += 1; continue }
        let tick = own.line.moments[wall.side == 1 ? 1 : hand][at].tick
        if isRhythm ? Rhythm.place(tick, own.bars!.starts) != place : (own.chords.lastIndex { $0.tick <= tick } ?? 0) % own.round != place / 2 { ends["wrong place: \(id), \(own.place(tick) ?? "-") for \(own.place(own.tick(place)) ?? "-")", default: 0] += 1 }
        if isRhythm != (wall.kinds.first == .beat) { ends["wrong kind: \(id) \(wall.kinds)", default: 0] += 1 }
    }
    // The same with leaps and with four notes in any order: one distance, or one step, stops them.
    for run in 0..<12 {
        Speeds.shared = Speeds(isKept: false); Speeds.shared.today = { day }; day = 10
        let own = course(), group = drawings[run % drawings.count], drill = Drill(group)!, helps = run % 3 != 0, tempo = 120, place = drill.form == .orders ? [34, 12][run / 7] : drill.leap.kind.isFind ? 12 : drill.leap.reach - 1
        let begun = Wall(key: Drill.marked + (drill.form == .orders ? place : 0), tempo: tempo, place: place, hand: 0, day: day)
        var walled: Walled?
        let (wall, steps) = await lead(own, group, begun, group) { waller, passage in
            walled = waller.own
            if isEasy(waller, tempo, helps) { return [] }
            let begins = waller.part?.begins ?? 0
            return Set(passage.piece.notes.filter { note in note.key > 0 && note.end > note.start && note.start > 0 && waller.own.shapes[note.staff][note.start + begins].map { abs($0 - place) <= waller.own.near } == true }.map { [$0.staff, $0.start] })
        }
        ends["\(drill.form == .reach ? "leaps" : "four notes")\(helps ? ", helped" : ", not helped"): \(way(steps))", default: 0] += 1
        guard let walled, wall.answer == .place, let at = wall.at else { ends["wrong answer: \(group) at \(place) as \(wall.answer?.rawValue ?? "none")", default: 0] += 1; continue }
        let hand = wall.side == 1 ? 1 : 0, tick = walled.line.moments[hand][at].tick
        if walled.shapes[hand][tick].map({ abs($0 - place) <= walled.near }) != true { ends["wrong place: \(group), \(walled.shapes[hand][tick] ?? -1) for \(place)", default: 0] += 1 }
        if (drill.form == .reach) != (wall.kinds.first { $0 != .together } == .leap) { ends["wrong kind: \(group) \(wall.kinds)", default: 0] += 1 }
        if wall.drawn != walled.drawn || wall.table.count < 2 && drill.form == .orders { ends["wrong notes: \(group), \(wall.table.count) changes", default: 0] += 1 }
    }
    // "Something else": a change that comes later, and then one that was tried, each chosen by hand. It is compared at once, and none is lost.
    var chosen = [0, 0], choices = 0
    for (run, group) in ["major:run", "minor:run", "major:broken", "major:octaves"].enumerated() {
        Speeds.shared = Speeds(isKept: false); Speeds.shared.today = { day }; day = 10
        let own = course(), begun = Wall(key: 7, tempo: 300, place: 6, hand: 0, day: day)
        guard let walled = own.walled(group, begun) else { ends["no music for \(group)", default: 0] += 1; continue }
        let waller = Waller(Player(), statistics, own, walled, begun, isAsked: run % 2 == 0), hands = Hands(key: { waller.key($0, $1, at: $2) }, done: { waller.done() }), bad = walled.line.moments[0][6].tick
        waller.start(settings, waiting: false)
        for number in 0...1 {
            var phase: Waller.Phase?
            let isThere = await Later.run(3600, each: {
                hands.see(waller.passage) { passage in isEasy(waller, 300, false) || passage.hand == 1 ? [] : [[0, bad - (waller.part?.begins ?? 0)]] }
                guard waller.phase != phase else { return }
                phase = waller.phase
                Later.at(now + 3) { if waller.phase == .notice { waller.test() } else if [.answer, .said].contains(waller.phase) { waller.proceed() } }
            }) { waller.phase == .change || waller.isDone }
            guard isThere, waller.phase == .change, let stood = waller.change, let other = number == 0 ? waller.choices.last : waller.choices.first(where: { $0.index < waller.wall.change }) else { ends["wrong choice: none for \(group), \(number)", default: 0] += 1; break }
            let table = waller.wall.table, wanted = table[other.index], names = Set(waller.choices.map(\.name))
            choices += waller.choices.count
            waller.choose(other.index)
            let left = waller.wall.table
            if waller.phase == .change, waller.change == wanted, left[waller.wall.change] == wanted, left[waller.wall.change + 1] == stood, left.count == table.count + number, table.allSatisfy(left.contains), number == 1 || names.count == table.count - 1,
               waller.words == other.name, !waller.choices.contains(where: { $0.name == other.name }), Speeds.shared.stops[group]?.table == left { chosen[number] += 1 }
            // It is tried, does not help, and the next one comes.
            waller.compare()
        }
        waller.stop()
    }
    expect("something else is chosen by hand: one that comes later \(chosen[0]) of 4, one that was tried \(chosen[1]) of 4; \(choices) stood in the menus", chosen == [4, 4])
    for end in ends.sorted(by: { $0.key < $1.key }) { print("     \(end.value) × \(end.key)") }
    var said: [String] = []
    for text in asked where !said.contains(text) { said.append(text) }
    for text in said.prefix(30) { print("     \(text)") }
    lasted.sort()
    expect("the engine leads 52 players through all of it, \(rounds) rounds; the first day takes \(Int((lasted.first ?? 0) / 60)) to \(Int((lasted.last ?? 0) / 60)) min", !ends.keys.contains { $0.hasPrefix("does not") || $0.hasPrefix("wrong") || $0.hasPrefix("no music") })
    Settings().save()
    print(bad == 0 ? "All well." : "\(bad) BAD"); exit(bad == 0 ? 0 : 1)
}
Task { @MainActor in await go() }
RunLoop.main.run()
