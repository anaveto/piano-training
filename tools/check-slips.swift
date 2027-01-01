// Measures what single slips do to the tempo of an exercise over eight weeks (Push.swift): a turn a day, in one key, two and fifteen, with a slip in 0 to 10 % of
// the rounds, for a player who gets better, who stays, whose start was too fast, and who can do less after four weeks.
//   tools/session/build.sh OUT tools/check-slips.swift; OUT
import Foundation
import os

var bad = 0
func say(_ ok: Bool, _ text: String) { if !ok { bad += 1 }; print(ok ? "ok " : "BAD", text) }

struct Dice: RandomNumberGenerator { var state: UInt64; mutating func next() -> UInt64 { state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407; var x = state; x ^= x >> 33; x = x &* 0xff51_afd7_ed55_8ccd; x ^= x >> 33; return x } }

/// What a player can do on a day, in the first key; each other one is 1 % harder.
enum Who: String, CaseIterable {
    case better = "gets better", same = "stays", slow = "start too fast", less = "less after 4 weeks"
    var first: Double { self == .slow ? 40 : 90 }
}

struct Weeks { var tempo: [Int] = [], can: [Int] = [], rounds: [Int] = [], minutes: [Double] = [], fastest: [Int] = [], turns = 0
    /// Of one who can do less: the days until the tempo is no more than a step faster than that.
    var down: Int { (28..<56).first { Double(tempo[$0]) <= 1.08 * Double(can[$0]) }.map { $0 - 27 } ?? 99 }
    /// The tempo fell by more than a fifth although the player could do no less.
    func sank(_ days: Int) -> Bool { (1..<days).contains { Double(tempo[$0]) < 0.8 * Double(tempo[..<$0].max()!) } }
}

/// What a round of the ladder comes to: in free tempo it was played to its end.
func turn(_ climb: Climb, _ isClean: Bool) -> Climb.Turn { if case .free = climb.round { .free } else { isClean ? .clean : .mistake } }

/// Eight weeks: at the end of each day the tempo that the slowest key has, and what it can do; of each turn the rounds, the minutes and the fastest clean tempo in all.
@MainActor func weeks(_ who: Who, keys count: Int, slips: Double, seed: Int, notes: Double = 30, end: Int = Climb.fastest) -> Weeks {
    var dice = Dice(state: UInt64(seed * 1_000_003 + count * 101 + Int(slips * 1000) * 7 + 5)), can = Dictionary(uniqueKeysWithValues: (0..<count).map { ($0, who.first * (1 - 0.01 * Double($0))) }), out = Weeks(), day = 0
    let push = Push(), keys = Array(0..<count), speeds = Speeds(isKept: false)
    speeds.today = { 100 + day }
    for number in 0..<56 {
        day = number
        if who == .less, day == 28 { can = can.mapValues { 0.5 * $0 } }
        if speeds.records["a"]?.due ?? 0 <= 100 + day {
            var rounds = 0, seconds = 0.0, played: Set<Int> = [], fastest = 0
            // One key after the other, while there is time.
            while var climb = speeds.climb("a", keys, start: push.firstTempo, most: end, limit: end, push), rounds < 3000 {
                let (key, tempo) = (climb.key, climb.tempo), isClean = Double(tempo) <= can[key]! && .random(in: 0..<1, using: &dice) >= slips
                // Its notes, and the count-off of four beats of two notes.
                let now = 60 * (notes + 8) / Double(tempo), own = turn(climb, isClean)
                (rounds, seconds) = (rounds + 1, seconds + now); played.insert(key); climb.seconds += now
                _ = climb.count(own, push, isLate: push.minutes > 0 && speeds.climbs(today: "a").filter { $0.key != key }.reduce(climb.seconds) { $0 + $1.seconds } >= Double(60 * push.minutes))
                if own == .clean { fastest = max(fastest, tempo) }
                _ = speeds.keep(climb, of: "a", clean: own == .clean ? tempo : nil)
            }
            speeds.settle("a", keys, goal: 99 * end / 100, days: 3, gaps: (2, { days, _ in 2 * days }), stuck: (5, 1))
            if who == .better { for key in played { can[key]! *= 1.01 } }
            out.turns += 1; out.rounds.append(rounds); out.minutes.append(seconds / 60); out.fastest.append(fastest)
        }
        let slowest = keys.min { speeds.last["a:\($0)"]?.tempo ?? 0 < speeds.last["a:\($1)"]?.tempo ?? 0 }!
        out.tempo.append(speeds.last["a:\(slowest)"]?.tempo ?? 0); out.can.append(Int(can.values.min()!))
    }
    return out
}

func middle(_ all: [Int]) -> Int { all.sorted()[all.count / 2] }
func mean(_ all: [Double]) -> Double { all.reduce(0, +) / Double(max(1, all.count)) }
func wide(_ text: String, _ count: Int) -> String { String(repeating: " ", count: max(0, count - text.count)) + text }

@MainActor func run() {
    // NOTES: of a longer exercise, as trills with 142.
    let notes = Double(ProcessInfo.processInfo.environment["NOTES"] ?? "") ?? 30, seeds = Int(ProcessInfo.processInfo.environment["SEEDS"] ?? "") ?? 40
    var wrong: [String] = []
    // One who gets better comes to the end, where it rests as in the app; with no end in sight (a real piece that is faster) it goes on.
    for (who, end) in Who.allCases.map({ ($0, Climb.fastest) }) + [(.better, 480)] {
        print("\n\(who.rawValue), up to \(end): the tempo of the slowest key after weeks 1, 2, 4, 6, 8 (in the middle of \(seeds) runs), the lowest of all runs after 8, and how many sank by more than a fifth | what it can do | fastest clean of a turn in weeks 7 and 8 | rounds and minutes a turn, the longest | turns")
        for count in [1, 2, 15] { for slips in [0, 0.01, 0.03, 0.06, 0.1] {
            let all = (0..<seeds).map { weeks(who, keys: count, slips: slips, seed: $0, notes: notes, end: end) }
            let tempo = [6, 13, 27, 41, 55].map { day in middle(all.map { $0.tempo[day] }) }, low = all.map { $0.tempo[55] }.min()!, can = middle(all.map { $0.can[55] })
            // With no rate it sinks below what was clean, but for one run in twenty at most, and who can do less comes down within a week. In fifteen keys with 6 % and more no
            // climb gets from its start to the limit, so it gets no faster there either.
            let sunk = all.filter { $0.sank(who == .less ? 28 : 56) }.count, down = middle(all.map(\.down))
            if 20 * sunk > seeds || who == .better && tempo[4] < (count < 15 || slips < 0.05 ? tempo[0] * 5 / 4 : tempo[0]) || who == .less && down > 7 { wrong.append("\(who.rawValue), up to \(end), \(count) keys, \(Int((100 * slips).rounded())) %") }
            let late = mean(all.flatMap { $0.fastest.suffix($0.turns / 4) }.map(Double.init)), rounds = mean(all.flatMap(\.rounds).map(Double.init)), minutes = mean(all.flatMap(\.minutes)), longest = all.flatMap(\.minutes).max()!
            print(wide("\(count)", 3), "keys", wide("\(Int((100 * slips).rounded()))", 3), "% |", tempo.map { wide("\($0)", 4) }.joined(), "| low", wide("\(low)", 3), "| sank", wide("\(sunk)", 3), "| can", wide("\(can)", 3), "| late", wide("\(Int(late))", 3), "|", wide("\(Int(rounds.rounded()))", 3), "rounds", wide(String(format: "%.0f", minutes), 3), "min, longest", wide(String(format: "%.0f", longest), 4), "|", middle(all.map(\.turns)), "turns" + (who == .less ? ", down after \(down) days, 19 of 20 after \(all.map(\.down).sorted()[seeds * 19 / 20])" : ""))
        } }
    }
    print("")
    say(wrong.isEmpty, "slips do not make it slower\(wrong.isEmpty ? "" : ": \(wrong.count) wrong, \(wrong.joined(separator: "; "))")")
}
MainActor.assumeIsolated { run() }
print(bad == 0 ? "PASS" : "FAIL: \(bad)")
exit(bad == 0 ? 0 : 1)
