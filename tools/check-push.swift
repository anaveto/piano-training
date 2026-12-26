// Checks how the speed is pushed: slowly at first, faster until the first mistake, back before it for the clean ones, put away until
// the next day.
//   swiftc -O -swift-version 5 -o check-push check-push.swift(as main.swift) ../PianoTraining/Push.swift; ./check-push
import Foundation

var bad = 0
func say(_ ok: Bool, _ text: String) { if !ok { bad += 1 }; print(ok ? "ok " : "BAD", text) }

/// One exercise through one day; the player is clean as long as it is no faster than `limit`.
@MainActor func day(_ speeds: Speeds, _ push: Push, start: Int = 60, limit: Int, doubtful: Set<Int> = [], also: (Int) -> Climb.Turn? = { _ in nil }) -> (tempos: [Int], texts: [String], climb: Climb) {
    var climb = speeds.climb("a", start: start, push), tempos: [Int] = [], texts: [String] = []
    while !climb.isOver, tempos.count < 100 {
        let tempo = climb.tempo, turn = also(tempos.count) ?? (tempo > limit ? .mistake : doubtful.contains(tempo) && tempos.last != tempo ? .doubtful : .clean)
        tempos.append(tempo)
        texts.append(climb.count(turn, push))
        _ = speeds.keep(climb, of: "a", clean: turn == .clean ? tempo : nil)
    }
    return (tempos, texts, climb)
}

MainActor.assumeIsolated {
    let push = Push(), speeds = Speeds(isKept: false)
    var now = 0
    speeds.today = { now }
    let first = day(speeds, push, limit: 120)
    print("     ", first.tempos, first.texts.last!)
    let climb = first.tempos.dropLast(push.again)
    say(first.tempos[0] == 60 && zip(climb, climb.dropFirst()).allSatisfy { $1 > $0 && $1 <= Int((1.09 * Double($0)).rounded(.up)) }, "the first time from the tempo that is set, faster step by step")
    say(climb.filter { $0 > 120 }.count == 1 && climb.last! > 120, "the first mistake is the limit: nothing faster after it")
    say(Array(first.tempos.suffix(push.again)) == Array(repeating: climb.dropLast().last!, count: push.again) && climb.dropLast().last! <= 120, "back to the last clean tempo, clean \(push.again) times")
    say(first.climb.limit == climb.last && first.climb.clean == climb.dropLast().last, "limit \(first.climb.limit!), clean at \(first.climb.clean!)")
    say(speeds.rests("a") && speeds.climb("a", start: 60, push).isOver, "put away: it does not come again on this day")
    now = 1
    say(!speeds.rests("a"), "it comes again on the next day")
    let second = day(speeds, push, limit: 126)
    print("     ", second.tempos, second.texts.last!)
    say(second.tempos[0] == Int((0.7 * Double(first.climb.clean!)).rounded()) && second.climb.clean! >= first.climb.clean!, "from 70 % of the last clean tempo up to where it was and beyond, in smaller steps: \(second.tempos.count) times in all")

    // A mistake at the start, and one before the limit when it is played again.
    now = 2
    let low = day(speeds, push, limit: 50)
    print("     ", low.tempos, low.texts)
    say(low.tempos.max() == low.tempos[0] && low.tempos.suffix(push.again).allSatisfy { $0 <= 50 }, "too fast at the start: slower until it is clean, never faster")
    now = 3
    _ = day(speeds, push, limit: 95)
    now = 4
    let slip = day(speeds, push, limit: 90) { _ in speeds.climbs["a"]?.day == 4 && speeds.climbs["a"]?.left == 1 && speeds.climbs["a"]?.tempo ?? 0 > 80 ? .mistake : nil }
    print("     ", slip.tempos, slip.texts.suffix(4))
    say(zip(slip.tempos, slip.texts).drop { !$1.contains("limit today") }.map(\.0).max()! == slip.climb.limit, "a mistake before the limit: slower still, put away after \(push.again) clean ones")

    // One beat slightly uneven: once more decides, both ways.
    now = 5
    let start = speeds.climb("a", start: 60, push).tempo, twice = day(speeds, push, limit: 100, doubtful: [start])
    say(twice.tempos[0] == start && twice.tempos[1] == start && twice.tempos[2] > start, "not certain, then clean: goes on (\(twice.tempos.prefix(3)))")
    now = 6
    let both = day(speeds, push, limit: 100) { $0 < 2 ? .doubtful : nil }
    say(both.climb.limit == both.tempos[0] && both.tempos[2] < both.tempos[1], "not certain twice: that is the limit")
    now = 7
    var sure = push
    sure.confirms = false
    say(day(speeds, sure, limit: 100) { $0 < 1 ? .doubtful : nil }.climb.limit == speeds.climbs["a"]!.limit, "without that setting a slightly uneven beat is a mistake at once")

    // As fast as it has to be, and broken off in the middle.
    now = 8
    var own = speeds.climb("a", start: 60, push), text = ""
    for _ in 0..<50 where !own.isOver { text = own.count(.clean, push, most: 120) }
    say(own.clean == 120 && own.limit == nil, "never a mistake up to the fastest that is wanted: \(text)")
    now = 9
    own = speeds.climb("a", start: 60, push)
    _ = own.count(.clean, push)
    _ = speeds.keep(own, of: "a", clean: nil)
    say(speeds.climb("a", start: 60, push) == own && !speeds.rests("a"), "stopped in the middle: goes on from there on the same day")

    // A player who gets better by 1 % a night from 90: a month.
    let month = Speeds(isKept: false)
    var ability = 90.0, times = 0, worst = 0
    month.today = { now }
    for night in 0..<30 {
        now = 100 + night
        let own = day(month, push, limit: Int(ability))
        (times, worst) = (times + own.tempos.count, max(worst, own.tempos.filter { $0 > Int(ability) }.count))
        ability *= 1.01
    }
    let clean = Double(month.climbs["a"]!.clean!)
    say(worst <= 1 && clean > 0.92 * ability, "a month: at most \(worst) time a day beyond the limit, \(times / 30) times a day, clean at \(Int(clean)) of \(Int(ability))")
}
print(bad == 0 ? "PASS" : "FAIL: \(bad)")
exit(bad == 0 ? 0 : 1)
