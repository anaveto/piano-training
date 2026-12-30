// Improvisation: every progression with every way of improvising in every key: the notes that fit hold the chord's own, the app plays only those,
// at the right time and in reach of the keyboard, and what is played by the rules is 100 % right, what is not is less.
//   swiftc -O -swift-version 5 -I ../Verovio/include -L ../Verovio/macosx -o check-solo check-solo.swift(as main.swift)
//   ../PianoTraining/Solo.swift and those of check-quiz.swift
import Foundation
import os

let log = Logger(subsystem: "check", category: "solo")
setvbuf(stdout, nil, _IOLBF, 0)
var bad = 0
func fail(_ text: String) { bad += 1; if bad < 40 { print("BAD ", text) } }
let names = ["C", "D♭", "D", "E♭", "E", "F", "F♯", "G", "A♭", "A", "B♭", "B"]
func list(_ classes: Set<Int>) -> String { classes.sorted().map { names[$0] }.joined(separator: " ") }

typealias Hit = SoloExercise.Hit
/// The nearest key to a middle one with such a pitch class.
func near(_ classes: Set<Int>, _ middle: Int = 72) -> Int { (48...96).filter { classes.contains($0 % 12) }.min { (abs($0 - middle), $0) < (abs($1 - middle), $1) }! }

/// Played by the rules of the way.
func exact(_ own: SoloExercise) -> [Hit] {
    switch own.way {
    case .few, .tones: return own.moments.flatMap { m in stride(from: m.from, to: m.to, by: 0.5).map { Hit(key: near(m.tones, 60 + Int($0 * 2) % 24), beat: $0) } }
    case .altered: return own.moments.flatMap { m in stride(from: m.from, to: m.to, by: 0.5).map { Hit(key: near(m.altered.isEmpty ? m.scale : m.altered, 60 + Int($0 * 2) % 24), beat: $0) } }
    case .scale: return own.moments.flatMap { m in stride(from: m.from, to: m.to, by: 0.5).map { Hit(key: near(m.scale, 60 + Int($0 * 2) % 24), beat: $0) } }
    case .guide: return own.moments.flatMap { m in [Hit(key: near(m.guide), beat: m.from), Hit(key: near(m.scale, 76), beat: m.from + 1)] }
    case .fours: return stride(from: 0.0, to: own.beats, by: 1).filter(own.isUsers).map { Hit(key: near(own.moments[own.moment(at: $0)].scale), beat: $0) }
    case .motif:
        // As a player would: from a fitting note on, each next one fits its own chord and goes the way of the motif.
        return (0..<own.bars).flatMap { bar -> [Hit] in
            var out: [Hit] = []
            for (index, beat) in own.motif!.beats.enumerated() {
                let at = Double(4 * bar) + beat, scale = own.moments[own.moment(at: at)].scale
                guard let last = out.last else { out.append(Hit(key: near(scale, 74), beat: at)); continue }
                let way = own.motif!.steps[index] - own.motif!.steps[index - 1]
                out.append(Hit(key: way > 0 ? (last.key + 1...100).first { scale.contains($0 % 12) }! : way < 0 ? (40..<last.key).last { scale.contains($0 % 12) }! : last.key, beat: at))
            }
            return out
        }
    }
}

var count = 0, sizes: [Int: Int] = [:], random: [SoloWay: [Double]] = [:], lowest = 200, highest = 0, seed = UInt64(5)
func chance(_ count: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(count)) }
for progression in Progression.all {
    for way in SoloWay.allCases where way.suits(progression) {
        for key in progression.keys {
            for turn in 0..<(way == .motif ? SoloExercise.motifs.count : way == .fours ? 3 : 1) {
                let own = SoloExercise(progression, way, in: key, turn: turn), name = "\(progression.title) \(way) \(key.name)"
                count += 1
                if own.moments.last!.to != own.beats { fail("\(name): \(own.moments.last!.to) of \(own.beats) beats") }
                if own.bars < 16 { fail("\(name): \(own.bars) bars") }
                if way == .few { for m in own.moments where m.scale.count > 2 { fail("\(name) \(m.symbol): \(list(m.scale))") } }
                if way == .altered, !own.moments.contains(where: { !$0.altered.isEmpty }) { fail("\(name): no altered chord") }
                if turn == 0 && way == .tones {
                    for m in own.moments {
                        sizes[m.scale.count, default: 0] += 1
                        if !m.tones.isSubset(of: m.scale) { fail("\(name) \(m.symbol): \(list(m.tones)) not in \(list(m.scale))") }
                        if !m.guide.isSubset(of: m.tones) { fail("\(name) \(m.symbol): guide \(list(m.guide))") }
                        if m.scale.count < 7 || m.scale.count > 9 { fail("\(name) \(m.symbol): \(m.scale.count) notes") }
                    }
                }
                if own.backing.isEmpty { fail("\(name): silent") }
                for note in own.backing + own.phrases {
                    if note.on < 0 || note.off <= note.on || note.off > own.beats + 0.01 { fail("\(name): \(note)") }
                    (lowest, highest) = (min(lowest, note.key), max(highest, note.key))
                }
                for note in own.phrases {
                    if own.isUsers(note.on) { fail("\(name): the app plays at \(note.on)") }
                    if !own.moments[own.moment(at: note.on)].scale.contains(note.key % 12) { fail("\(name): phrase \(note)") }
                    if !(58...86).contains(note.key) { fail("\(name): phrase out of reach \(note.key)") }
                }
                let right = own.judged(exact(own))
                if right.count == 0 || right.right != Double(right.count) { fail("\(name): exact \(right.right) of \(right.count), \(right.text)") }
                if !own.isPlayed(exact(own)) { fail("\(name): exact is not played") }
                let wild = own.judged(stride(from: 0.0, to: own.beats, by: 1).map { Hit(key: 60 + chance(24), beat: $0) })
                random[way, default: []].append(wild.count == 0 ? 0 : wild.right / Double(wild.count))
                if way == .motif {
                    guard let sheet = own.written else { fail("\(name): no motif on the staff"); continue }
                    if sheet.excess(0) != 0 { fail("\(name): bar of the motif \(sheet.excess(0))") }
                }
            }
        }
    }
}
let clock = Date(); _ = Solo().items(); print("listing the items: \(Int(Date().timeIntervalSince(clock) * 1000)) ms")
print("\(count) exercises, \(Solo().items().count) items, notes of a scale \(sizes.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }.joined(separator: ", ")); the app's keys \(lowest) to \(highest)")
for way in SoloWay.allCases { let all = random[way]!.sorted(); print("\(way.name): notes at random \(Int(100 * all[all.count / 2])) % right, \(Int(100 * all.first!)) to \(Int(100 * all.last!))") }
if Set(Solo().items()).count != Solo().items().count { fail("items twice") }
for item in Solo().items() where Solo.split(item) == nil || Harmony.key(item) == nil || Solo.name(item) == nil { fail(item) }

// A line to copy, then one's own: written, within reach, of notes that fit; exact all is right, and each part counts by itself.
var lines = 0
/// The bar that is counted before the user's part, and nothing of the app in it.
func turns(_ own: SoloExercise, _ name: String) {
    for beat in stride(from: -own.lead, to: own.beats, by: 0.5) {
        let bar = Int((beat / 4).rounded(.down)), left = 4 - Int((beat - Double(4 * bar)).rounded(.down)), isCounted = own.way == .fours ? bar >= 0 && bar % 8 == 3 && bar + 1 < own.bars : bar == -1
        if own.left(at: beat) != (isCounted ? left : nil) { fail("\(name): \(own.left(at: beat) ?? 0) beats left at \(beat)") }
        if own.way != .fours, own.stage(at: beat) != (beat < -4 ? .listen : beat < 0 ? .count : beat < own.copied ? .copy : .own) { fail("\(name): \(own.stage(at: beat)) at \(beat)") }
    }
    if own.way != .fours, let note = (own.backing + own.phrases).first(where: { $0.off > -4 && $0.on < 0 }) { fail("\(name): \(note) in the bar that is counted") }
}
var counted: Set<Int> = [], traded: Set<Int> = []
for progression in Progression.all {
    guard let key = progression.keys.first else { continue }
    for rounds in 1...3 { turns(SoloExercise(progression, .tones, in: key, plan: .init(matches: rounds, frees: rounds)), "\(progression.title), \(rounds) rounds") }
    counted.insert(progression.bars)
    if SoloWay.fours.suits(progression) { for bars in [4, 16, 24] { let own = SoloExercise(progression, .fours, in: key, bars: bars); traded.insert(own.bars); turns(own, "\(progression.title), fours over \(own.bars) bars") } }
}
print("a bar counted before the user's part: progressions of \(counted.sorted()) bars with 1 to 3 rounds, fours over \(traded.sorted()) bars")
for (progression, _) in Progression.ladder(.both) {
    for way in SoloWay.allCases where way != .fours && way.suits(progression) {
        for key in progression.keys where abs(key.sharps) < 5 {
            for turn in 0..<(way == .motif ? SoloExercise.motifs.count : 4) {
                let own = SoloExercise(progression, way, in: key, turn: turn, plan: .init()), name = "line \(progression.title) \(way) \(key.name) \(turn)"
                lines += 1
                if own.round < 16 || own.beats != 2 * own.round || own.copied != own.round || own.lead != own.round + 4 || own.moments.last!.to != own.beats { fail("\(name): \(own.round) \(own.copied) \(own.beats)") }
                if own.line.isEmpty || own.line.contains(where: { !(55...88).contains($0.key) || $0.off <= $0.on || $0.off > own.round }) { fail("\(name): \(own.line)") }
                for note in own.line where !own.fits(note.key, at: note.on) { fail("\(name): \(note.key) at \(note.on) does not fit") }
                if way == .motif, own.judged(own.line.map { Hit(key: $0.key, beat: $0.on + own.copied) } + own.line.map { Hit(key: $0.key, beat: $0.on) }).right < 0 { fail(name) }
                if let first = own.backing.map(\.on).min(), first != -own.lead { fail("\(name): the app begins at \(first)") }
                guard let sheet = own.written else { fail("\(name): not written"); continue }
                for bar in sheet.bars.indices where sheet.excess(bar) != 0 { fail("\(name): bar \(bar + 1) \(sheet.excess(bar))") }
                let copy = own.line.map { Hit(key: $0.key, beat: $0.on, end: $0.off) }, free = copy.map { Hit(key: $0.key, beat: $0.beat + own.copied, end: $0.end! + own.copied) }
                func share(_ hits: [Hit]) -> Double { let own = own.judged(hits); return own.right / Double(own.count) }
                // A motif with other steps over some chord is not the whole of it.
                let all = share(copy + free)
                if way == .motif ? all < 0.7 : abs(all - 1) > 0.001 { fail("\(name): exact \(all), \(own.judged(copy + free).text)") }
                if own.judged(copy + free).fits.count != copy.count + free.count { fail("\(name): \(own.judged(copy + free).fits.count) notes") }
                let silent = share(copy)
                if silent > 0.51 { fail("\(name): nothing of one's own is \(silent)") }
                if share([]) != 0 { fail("\(name): nothing is \(share([]))") }
            }
        }
    }
}
print("\(lines) lines to copy")
let short = SoloExercise(Progression.named["I*2"]!, .tones, in: MusicKey(rawValue: 7), plan: .init())
print(short.line.map { "\($0.key) at \($0.on)" }.joined(separator: ", "), short.judged(short.line.map { Hit(key: $0.key, beat: $0.on) } + [Hit(key: 60, beat: 16), Hit(key: 64, beat: 17), Hit(key: 61, beat: 26), Hit(key: 67, beat: 30)]))

// Swing there and back.
for swing in [50, 62, 67, 75] { for step in 0..<80 { let beat = Double(step) / 10; if abs(SoloExercise.straight(SoloExercise.swung(beat, swing), swing) - beat) > 1e-9 { fail("swing \(swing) \(beat)") } } }

// Single cases of the rules, in C major.
let turnaround = SoloExercise(Progression.named["I-V-vi-IV"]!, .scale, in: MusicKey(rawValue: MusicKey.major.first { $0.sharps == 0 }!.rawValue))
func share(_ way: SoloWay, _ hits: [Hit]) -> Double { let own = SoloExercise(turnaround.progression, way, in: turnaround.key).judged(hits); return own.count == 0 ? -1 : own.right / Double(own.count) }
func expect(_ name: String, _ got: Double, _ want: Double) { if abs(got - want) > 0.001 { fail("\(name): \(got), not \(want)") } else { print("ok   \(name)") } }
expect("a half step on the way to a note of the chord", share(.scale, [Hit(key: 61, beat: 1), Hit(key: 62, beat: 1.5)]), 1)
expect("a wrong note that stays", share(.scale, [Hit(key: 61, beat: 1), Hit(key: 64, beat: 1.5)]), 0.5)
expect("the next chord half a beat early", share(.tones, [Hit(key: 71, beat: 3.5)]), 1)
expect("the next chord a beat early", share(.tones, [Hit(key: 71, beat: 3)]), 0)
expect("the scale with chord tones", share(.tones, [Hit(key: 60, beat: 0), Hit(key: 62, beat: 1)]), 0.5)
expect("nothing", share(.tones, []), -1)
// With both hands: the bass sounds a moment earlier, and goes on in quarters.
let thirds = turnaround.moments.flatMap { m in let third = (72...83).first { m.guide.contains($0 % 12) }!, bass = (36...47).first { m.tones.contains($0 % 12) }!
    return [Hit(key: bass, beat: m.from - 0.02), Hit(key: third, beat: m.from)] + [1.0, 2, 3].map { Hit(key: bass, beat: m.from + $0) } }
expect("a third over a bass", share(.guide, thirds), 1)
expect("a triad with another note on top", share(.guide, turnaround.moments.flatMap { m in let third = (60...71).first { m.guide.contains($0 % 12) }!; return [Hit(key: third, beat: m.from), Hit(key: (72...83).first { m.tones.contains($0 % 12) && !m.guide.contains($0 % 12) }!, beat: m.from + 0.01)] }), 0)
let moving = SoloExercise(turnaround.progression, .motif, in: turnaround.key), played = exact(moving)
expect("a motif over a bass", { let own = moving.judged((played + stride(from: 0.0, to: moving.beats, by: 1).map { beat in Hit(key: (36...47).first { moving.moments[moving.moment(at: beat)].tones.contains($0 % 12) }!, beat: beat - 0.02) }).sorted { $0.beat < $1.beat }); return own.right / Double(own.count) }(), 1)

for (id, sharps) in [("I-V-vi-IV", 0), ("ii7-V7-Imaj7*2", 0), ("ii7-V7-Imaj7*2", -3)] { show(id, sharps, false) }
for own in Progression.all where own.group == .blues || own.group == .jazzMinor || own.chords.contains(where: { $0.type.intervals.map(\.semitones).contains(6) }) { show(own.id, 0, own.isMinor) }
func show(_ id: String, _ sharps: Int, _ isMinor: Bool) {
    guard let progression = Progression.named[id], let key = progression.keys.first(where: { $0.sharps == sharps }) else { return print(id, "not there") }
    let own = SoloExercise(progression, .scale, in: key)
    print("\(id) in \(key.name): " + own.moments.prefix(progression.chords.count).map { "\($0.symbol) = \(list($0.scale))" }.joined(separator: " | "))
}
print(Solo().items().prefix(24).map { Solo.name($0)! }.joined(separator: "; "))
print(bad == 0 ? "all passed" : "\(bad) bad")
exit(bad == 0 ? 0 : 1)
