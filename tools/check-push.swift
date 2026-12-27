// Checks how the speed is pushed: slowly at first, faster until the first mistake, back before it for the clean ones, put away until the
// next day; through the keys, all at one tempo, then the ones with a mistake by themselves until they are past the wall.
//   swiftc -O -swift-version 5 -o check-push check-push.swift(as main.swift) ../PianoTraining/{Push,Kept,Day}.swift; ./check-push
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

@MainActor var now = 0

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
    say(second.plays[0].tempo < Int(0.9 * Double(tempos.last!)) && second.climb.reached[7]! >= tempos.last!, "the next day it comes again, slowly, and beyond where it was")
    now = 2
    let slip = play(one, push, can: { _ in 126 }) { _, climb in climb.isAlone && climb.left == 1 && climb.tempo > 110 ? .mistake : nil }!
    print("     ", slip.plays.map(\.tempo), slip.texts.suffix(4))
    say(slip.climb.isOver && slip.plays.suffix(push.again).allSatisfy { $0.tempo == slip.plays.last!.tempo } && slip.plays.last!.tempo < slip.climb.clean!, "a mistake before the limit: slower, and clean \(push.again) times there")
    now = 3
    let twice = play(one, push, can: { _ in 100 }) { place, _ in place == 0 ? .doubtful : nil }!
    say(twice.plays[1].tempo == twice.plays[0].tempo && twice.plays[2].tempo > twice.plays[1].tempo, "not certain, then clean: goes on")
    now = 4
    let both = play(one, push, can: { _ in 100 }) { place, _ in place == 1 || place == 2 ? .doubtful : nil }!
    say(both.plays[2].tempo == both.plays[1].tempo && both.climb.limit == both.plays[1].tempo, "not certain twice: that is the limit")
    now = 5
    let slow = play(one, push) { _ in 40 }!
    print("     ", slow.plays.map(\.tempo), slow.texts)
    let highest = slow.plays.map(\.tempo).max()!
    say(slow.plays.last!.tempo <= 40 && highest == slow.plays[0].tempo, "not clean at the start: that was too fast, so it is lowered until it can be practised")
    now = 6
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
    now = 20
    let cut = Speeds(isKept: false)
    cut.today = { now }
    var part = cut.climb("a", keys, start: 60, push)!
    for _ in 0..<20 { let (key, tempo) = (part.key, part.tempo); _ = part.count(.clean, push); _ = cut.keep(part, of: "a", clean: (key, tempo)) }
    say(cut.climb("a", keys, start: 60, push) == part && !cut.rests("a", 7), "stopped in the middle: goes on from there on the same day")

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
MainActor.assumeIsolated { run() }
print(bad == 0 ? "PASS" : "FAIL: \(bad)")
exit(bad == 0 ? 0 : 1)
