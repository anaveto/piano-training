// Improvisation: every progression with every way of improvising in every key: the notes that fit hold the chord's own, the app plays only those,
// at the right time and in reach of the keyboard, and what is played by the rules is 100 % right, what is not is less.
// Then whole songs: tunes that are varied and choruses over all of a song, each song, each length; beside the check the .leads files and Whole.songs.
//   tools/session/build.sh OUT tools/check-solo.swift -O
import Foundation
import os

setvbuf(stdout, nil, _IOLBF, 0)
var bad = 0
func fail(_ text: String) { bad += 1; if bad < 40 { print("BAD ", text) } }
let names = ["C", "D♭", "D", "E♭", "E", "F", "F♯", "G", "A♭", "A", "B♭", "B"]
func list(_ classes: Set<Int>) -> String { classes.sorted().map { names[$0] }.joined(separator: " ") }

typealias Struck = SoloExercise.Hit
/// The nearest key to a middle one with such a pitch class.
func near(_ classes: Set<Int>, _ middle: Int = 72) -> Int { (48...96).filter { classes.contains($0 % 12) }.min { (abs($0 - middle), $0) < (abs($1 - middle), $1) }! }

/// Played by the rules of the way.
func exact(_ own: SoloExercise) -> [Struck] {
    switch own.way {
    case .few, .tones: return own.moments.flatMap { m in stride(from: m.from, to: m.to, by: 0.5).map { Struck(key: near(m.tones, 60 + Int($0 * 2) % 24), beat: $0) } }
    case .altered: return own.moments.flatMap { m in stride(from: m.from, to: m.to, by: 0.5).map { Struck(key: near(m.altered.isEmpty ? m.scale : m.altered, 60 + Int($0 * 2) % 24), beat: $0) } }
    case .scale: return own.moments.flatMap { m in stride(from: m.from, to: m.to, by: 0.5).map { Struck(key: near(m.scale, 60 + Int($0 * 2) % 24), beat: $0) } }
    case .guide: return own.moments.flatMap { m in [Struck(key: near(m.guide), beat: m.from), Struck(key: near(m.scale, 76), beat: m.from + 1)] }
    case .fours: return stride(from: 0.0, to: own.beats, by: 1).filter(own.isUsers).map { Struck(key: near(own.moments[own.moment(at: $0)].scale), beat: $0) }
    case .motif:
        // As a player would: from a fitting note on, each next one fits its own chord and goes the way of the motif.
        return (0..<own.bars).flatMap { bar -> [Struck] in
            var out: [Struck] = []
            for (index, beat) in own.motif!.beats.enumerated() {
                let at = Double(4 * bar) + beat, scale = own.moments[own.moment(at: at)].scale
                guard let last = out.last else { out.append(Struck(key: near(scale, 74), beat: at)); continue }
                let way = own.motif!.steps[index] - own.motif!.steps[index - 1]
                out.append(Struck(key: way > 0 ? (last.key + 1...100).first { scale.contains($0 % 12) }! : way < 0 ? (40..<last.key).last { scale.contains($0 % 12) }! : last.key, beat: at))
            }
            return out
        }
    case .half, .varied, .chorus: return []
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
                let wild = own.judged(stride(from: 0.0, to: own.beats, by: 1).map { Struck(key: 60 + chance(24), beat: $0) })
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
for way in SoloWay.allCases where !way.isOnSongs { let all = random[way]!.sorted(); print("\(way.name): notes at random \(Int(100 * all[all.count / 2])) % right, \(Int(100 * all.first!)) to \(Int(100 * all.last!))") }
if Set(Solo().items()).count != Solo().items().count { fail("items twice") }
for item in Solo().items() where Solo.split(item) == nil && Songs.split(item) == nil || Harmony.key(item) == nil || Solo.name(item) == nil { fail(item) }

// A line to copy, then one's own: written, within reach, of notes that fit; exact all is right, and each part counts by itself.
var lines = 0
/// The beats that are counted before the user's part, and nothing of the app in them.
func turns(_ own: SoloExercise, _ name: String) {
    let count = Double(own.count)
    for beat in stride(from: -own.lead, to: own.beats, by: 0.5) {
        let whole = beat.rounded(.down), isFours = own.way == .fours && beat >= 0, next = isFours ? 32 * (whole / 32).rounded(.down) + 16 : 0, left = Int(next - whole), isCounted = left > 0 && left <= (isFours ? min(16, own.count) : own.way == .fours ? 0 : own.count) && next < own.beats
        if own.left(at: beat) != (isCounted ? left : nil) { fail("\(name): \(own.left(at: beat) ?? 0) beats left at \(beat)") }
        if own.way != .fours, own.stage(at: beat) != (beat < -count ? .listen : beat < 0 ? .count : beat < own.copied ? .copy : .own) { fail("\(name): \(own.stage(at: beat)) at \(beat)") }
    }
    if own.way != .fours, let note = (own.backing + own.phrases).first(where: { $0.off > -count && $0.on < 0 }) { fail("\(name): \(note) in the beats that are counted") }
}
var counted: Set<Int> = [], traded: Set<Int> = []
for progression in Progression.all {
    guard let key = progression.keys.first else { continue }
    for rounds in 1...3 { for count in [1, 2, 4, 7, 14, 28] { for listens in [true, false] { turns(SoloExercise(progression, .tones, in: key, plan: .init(listens: listens, matches: rounds, frees: rounds), count: count), "\(progression.title), \(rounds) rounds, \(count) counted") } } }
    counted.insert(progression.bars)
    if SoloWay.fours.suits(progression) { for bars in [4, 16, 24] { for count in [1, 4, 14, 28] { let own = SoloExercise(progression, .fours, in: key, bars: bars, count: count); traded.insert(own.bars); turns(own, "\(progression.title), fours over \(own.bars) bars, \(count) counted") } } }
}
print("1 to 28 beats counted before the user's part: progressions of \(counted.sorted()) bars with 1 to 3 rounds, fours over \(traded.sorted()) bars")
for (progression, _) in Progression.ladder(.both) {
    for way in SoloWay.allCases where way != .fours && way.suits(progression) {
        for key in progression.keys where abs(key.sharps) < 5 {
            for turn in 0..<(way == .motif ? SoloExercise.motifs.count : 4) {
                let own = SoloExercise(progression, way, in: key, turn: turn, plan: .init()), name = "line \(progression.title) \(way) \(key.name) \(turn)"
                lines += 1
                if own.round < 16 || own.beats != 2 * own.round || own.copied != own.round || own.lead != own.round + 4 || own.moments.last!.to != own.beats { fail("\(name): \(own.round) \(own.copied) \(own.beats)") }
                if own.line.isEmpty || own.line.contains(where: { !(55...88).contains($0.key) || $0.off <= $0.on || $0.off > own.round }) { fail("\(name): \(own.line)") }
                for note in own.line where !own.fits(note.key, at: note.on) { fail("\(name): \(note.key) at \(note.on) does not fit") }
                if way == .motif, own.judged(own.line.map { Struck(key: $0.key, beat: $0.on + own.copied) } + own.line.map { Struck(key: $0.key, beat: $0.on) }).right < 0 { fail(name) }
                if let first = own.backing.map(\.on).min(), first != -own.lead { fail("\(name): the app begins at \(first)") }
                guard let sheet = own.written else { fail("\(name): not written"); continue }
                for bar in sheet.bars.indices where sheet.excess(bar) != 0 { fail("\(name): bar \(bar + 1) \(sheet.excess(bar))") }
                let copy = own.line.map { Struck(key: $0.key, beat: $0.on, end: $0.off) }, free = copy.map { Struck(key: $0.key, beat: $0.beat + own.copied, end: $0.end! + own.copied) }
                func share(_ hits: [Struck]) -> Double { let own = own.judged(hits); return own.right / Double(own.count) }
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
print(short.line.map { "\($0.key) at \($0.on)" }.joined(separator: ", "), short.judged(short.line.map { Struck(key: $0.key, beat: $0.on) } + [Struck(key: 60, beat: 16), Struck(key: 64, beat: 17), Struck(key: 61, beat: 26), Struck(key: 67, beat: 30)]))

// Swing there and back.
for swing in [50, 62, 67, 75] { for step in 0..<80 { let beat = Double(step) / 10; if abs(SoloExercise.straight(SoloExercise.swung(beat, swing), swing) - beat) > 1e-9 { fail("swing \(swing) \(beat)") } } }

// Single cases of the rules, in C major.
let turnaround = SoloExercise(Progression.named["I-V-vi-IV"]!, .scale, in: MusicKey(rawValue: MusicKey.major.first { $0.sharps == 0 }!.rawValue))
func share(_ way: SoloWay, _ hits: [Struck]) -> Double { let own = SoloExercise(turnaround.progression, way, in: turnaround.key).judged(hits); return own.count == 0 ? -1 : own.right / Double(own.count) }
func expect(_ name: String, _ got: Double, _ want: Double) { if abs(got - want) > 0.001 { fail("\(name): \(got), not \(want)") } else { print("ok   \(name)") } }
expect("a half step on the way to a note of the chord", share(.scale, [Struck(key: 61, beat: 1), Struck(key: 62, beat: 1.5)]), 1)
expect("a wrong note that stays", share(.scale, [Struck(key: 61, beat: 1), Struck(key: 64, beat: 1.5)]), 0.5)
expect("the next chord half a beat early", share(.tones, [Struck(key: 71, beat: 3.5)]), 1)
expect("the next chord a beat early", share(.tones, [Struck(key: 71, beat: 3)]), 0)
expect("the scale with chord tones", share(.tones, [Struck(key: 60, beat: 0), Struck(key: 62, beat: 1)]), 0.5)
expect("nothing", share(.tones, []), -1)
// With both hands: the bass sounds a moment earlier, and goes on in quarters.
let thirds = turnaround.moments.flatMap { m in let third = (72...83).first { m.guide.contains($0 % 12) }!, bass = (36...47).first { m.tones.contains($0 % 12) }!
    return [Struck(key: bass, beat: m.from - 0.02), Struck(key: third, beat: m.from)] + [1.0, 2, 3].map { Struck(key: bass, beat: m.from + $0) } }
expect("a third over a bass", share(.guide, thirds), 1)
expect("a triad with another note on top", share(.guide, turnaround.moments.flatMap { m in let third = (60...71).first { m.guide.contains($0 % 12) }!; return [Struck(key: third, beat: m.from), Struck(key: (72...83).first { m.tones.contains($0 % 12) && !m.guide.contains($0 % 12) }!, beat: m.from + 0.01)] }), 0)
let moving = SoloExercise(turnaround.progression, .motif, in: turnaround.key), played = exact(moving)
expect("a motif over a bass", { let own = moving.judged((played + stride(from: 0.0, to: moving.beats, by: 1).map { beat in Struck(key: (36...47).first { moving.moments[moving.moment(at: beat)].tones.contains($0 % 12) }!, beat: beat - 0.02) }).sorted { $0.beat < $1.beat }); return own.right / Double(own.count) }(), 1)

for (id, sharps) in [("I-V-vi-IV", 0), ("ii7-V7-Imaj7*2", 0), ("ii7-V7-Imaj7*2", -3)] { show(id, sharps, false) }
for own in Progression.all where own.group == .blues || own.group == .jazzMinor || own.chords.contains(where: { $0.type.intervals.map(\.semitones).contains(6) }) { show(own.id, 0, own.isMinor) }
func show(_ id: String, _ sharps: Int, _ isMinor: Bool) {
    guard let progression = Progression.named[id], let key = progression.keys.first(where: { $0.sharps == sharps }) else { return print(id, "not there") }
    let own = SoloExercise(progression, .scale, in: key)
    print("\(id) in \(key.name): " + own.moments.prefix(progression.chords.count).map { "\($0.symbol) = \(list($0.scale))" }.joined(separator: " | "))
}
songs()
print(Solo().items().prefix(24).map { Solo.name($0)! }.joined(separator: "; "))

/// Whole songs.
func songs() {
    let book = LeadBook.shared.tunes.filter { $0.song != nil }, all = Songs.all
    func say(_ name: String, _ ok: Bool) { if ok { print("ok   \(name)") } else { fail(name) } }
    guard !book.isEmpty else { return print("no songs beside the check: nothing of them was looked at") }
    say("\(all.count) songs in the list, each once, all of the tunes that have one", Set(all.map(\.id)) == Set(book.map(\.id)) && all.count == book.count)

    /// A line of one's own over the chords, a note on each beat, as far from the tune as it comes.
    func own(_ exercise: SoloExercise, _ part: Range<Double>) -> [Struck] {
        stride(from: part.lowerBound, to: part.upperBound, by: 1).enumerated().map { index, beat in Struck(key: near(exercise.moments[exercise.moment(at: beat)].scale, 70 + 2 * (index % 4)), beat: beat, end: min(beat + 1, part.upperBound)) }
    }
    func tune(_ exercise: SoloExercise, _ part: Range<Double>) -> [Struck] { exercise.line.filter { part.contains($0.on) }.map { Struck(key: $0.key, beat: $0.on, end: $0.off) } }
    /// Of ten notes so many wrong: moved up to three half steps, half a beat early or late, or left out (own-music, align.py).
    func slips(_ hits: [Struck], _ wrong: Int) -> [Struck] {
        hits.compactMap { hit in
            guard chance(20) >= wrong else { return nil }
            return Struck(key: hit.key + (chance(10) < wrong ? [-3, -2, -1, 1, 2, 3][chance(6)] : 0), beat: max(0, hit.beat + (chance(10) < wrong ? [-0.5, 0.5][chance(2)] : 0) + Double(chance(11) - 5) / 100), end: hit.end)
        }.sorted { $0.beat < $1.beat }
    }
    /// Its first bars, or the tune, as they are played back before.
    func model(_ exercise: SoloExercise) -> [Struck] { tune(exercise, 0..<max(0.01, exercise.modelled)).filter { _ in exercise.modelled > 0 }.map { Struck(key: $0.key, beat: $0.beat - exercise.modelled, end: $0.end! - exercise.modelled) } }
    func share(_ exercise: SoloExercise, _ hits: [Struck], after: Bool = true) -> Double { let result = exercise.judged((after ? model(exercise) : []) + hits); return result.right / Double(result.count) }
    var lines = 0, sizes: [Int: Int] = [:], fits = (0, 0), known: [Int: (Int, Int)] = [:], strange = (0, 0), changed: [Int: (Int, Int)] = [:], random: [Double] = [], models: [Int: Int] = [:], swung = 0, times: [String: Int] = [:]
    for tuneOf in book {
        guard let entry = Songs.named[tuneOf.id], let song = tuneOf.song else { continue }
        times["\(song.time[0])/\(song.time[1])", default: 0] += 1
        for way in SoloWay.onSongs where way == .chorus || entry.varies {
            for length in way == .chorus ? [0] : [8, 16, 0] {
                let name = "\(entry.title) (\(entry.id)) \(way) \(length)"
                guard let exercise = SoloExercise(tuneOf, way, bars: length) else { fail("\(name): no exercise"); continue }
                lines += 1
                sizes[exercise.bars, default: 0] += 1
                if exercise.isSwung { swung += 1 }
                if exercise.key != entry.key || length == 0 && exercise.bars != entry.bars { fail("\(name): \(exercise.key.name) \(exercise.bars) bars, not \(entry.key.name) \(entry.bars)") }
                let home = Together.tonic(exercise.key)
                if length == 0, Set(exercise.progression.chords.map { "\((home + $0.semitones) % 12):\($0.type.rawValue)" }) != Set(entry.chords) { fail("\(name): other chords than in the list") }
                if exercise.moments[0].from != 0 || exercise.moments.last!.to != exercise.beats || zip(exercise.moments, exercise.moments.dropFirst()).contains(where: { $0.to != $1.from }) { fail("\(name): the chords leave a hole") }
                if exercise.backing.isEmpty || exercise.backing.contains(where: { $0.on < -exercise.lead - 0.01 || $0.off <= $0.on || $0.off > exercise.beats + 0.01 || !(28...84).contains($0.key) }) { fail("\(name): what the app plays: \(exercise.backing.first { $0.off <= $0.on || !(28...84).contains($0.key) }.map { "\($0)" } ?? "")") }
                // The chords run on through every bar.
                for bar in 0..<exercise.bars where !exercise.backing.contains(where: { $0.on < exercise.bar * Double(bar + 1) && $0.off > exercise.bar * Double(bar) }) { fail("\(name): bar \(bar + 1) is silent") }
                if exercise.phrases.contains(where: { $0.on >= 0 || $0.on < -exercise.lead || !(40...100).contains($0.key) }) { fail("\(name): the tune sounds where it should not") }
                if exercise.lead - exercise.listened - exercise.modelled < 2.99 { fail("\(name): \(exercise.lead - exercise.listened - exercise.modelled) beats are counted") }
                if exercise.phrases.contains(where: { $0.off > -exercise.modelled - exercise.counted + 0.01 }) { fail("\(name): it sounds while it is counted or played back") }
                let heard = Int(exercise.modelled / exercise.bar)
                if way == .chorus { models[heard, default: 0] += 1; if model(exercise).count < 4 { fail("\(name): its first bars have \(model(exercise).count) notes") } }
                if exercise.modelled != (way == .chorus ? (heard == 8 ? 8 : 4) * exercise.bar : way == .varied && exercise.bars <= 16 ? exercise.beats : 0) { fail("\(name): \(exercise.modelled) beats are played back") }
                if way == .chorus { if exercise.written != nil || !(exercise.modelled...exercise.modelled + exercise.counted).contains(exercise.listened) { fail("\(name): a tune on the staff") } } else {
                    guard let sheet = exercise.written, sheet.bars.count == exercise.bars else { fail("\(name): not on the staff"); continue }
                    for bar in sheet.bars.indices where sheet.excess(bar) != 0 { fail("\(name): bar \(bar + 1) \(sheet.excess(bar))") }
                    let four = exercise.half / exercise.bar
                    if way == .half, four < 4 || four.truncatingRemainder(dividingBy: 4) != 0 || exercise.half > exercise.beats / 2 { fail("\(name): its second half begins with bar \(four + 1)") }
                }
                let end = exercise.beats, half = exercise.half, right: [Struck]
                switch way {
                case .half:
                    right = tune(exercise, 0..<half) + own(exercise, half..<end)
                    let copy = share(exercise, tune(exercise, 0..<end)), other = share(exercise, own(exercise, 0..<end)), half = share(exercise, tune(exercise, 0..<half))
                    if copy > 0.501 { fail("\(name): a plain copy is \(copy)") }
                    if other > 0.76 { strange.0 += 1 }
                    if half > 0.5 { fail("\(name): half of it is \(half)") }
                    strange.1 += 1
                    // Slips in the tune, and how many notes have to be others in the second half.
                    if length < 1 || length == 8 { for wrong in 1...4 {
                        let text = exercise.judged(slips(tune(exercise, 0..<exercise.half), wrong) + own(exercise, exercise.half..<end)).text
                        known[wrong + (length == 8 ? 0 : 10), default: (0, 0)].0 += text.hasPrefix("the first half is the tune \u{b7}") ? 1 : 0; known[wrong + (length == 8 ? 0 : 10)]!.1 += 1
                    } }
                    if length == 8 { for wrong in 0...4 {
                        var hits = tune(exercise, 0..<end)
                        for index in hits.indices where hits[index].beat >= exercise.half - 0.01 && chance(10) < wrong { hits[index] = Struck(key: hits[index].key + [-4, -3, 3, 4][chance(4)], beat: hits[index].beat, end: hits[index].end) }
                        changed[wrong, default: (0, 0)].0 += exercise.judged(hits).text.contains("the second is changed") ? 1 : 0; changed[wrong]!.1 += 1
                    } }
                case .varied:
                    right = own(exercise, 0..<end)
                    let copy = share(exercise, tune(exercise, 0..<end)), partly = share(exercise, tune(exercise, 0..<end / 2) + own(exercise, end / 2..<end))
                    if copy > 0.501 { fail("\(name): a plain copy is \(copy)") }
                    if partly > 0.76 { fail("\(name): one half as it was is \(partly)") }
                default:
                    right = own(exercise, 0..<end)
                    let part = share(exercise, own(exercise, 0..<end / 2))
                    if part > 0.76 { fail("\(name): half of the song is \(part)") }
                    random.append(share(exercise, stride(from: 0.0, to: end, by: 1).map { Struck(key: 60 + chance(24), beat: $0, end: $0 + 1) }))
                    // How well the scales suit real tunes.
                    for note in exercise.line { fits.1 += 1; if exercise.moments[exercise.moment(at: note.on)].scale.contains(note.key % 12) { fits.0 += 1 } }
                }
                let result = share(exercise, right)
                if exercise.modelled > 0, case let hidden = share(exercise, right, after: false), hidden > 0.76 { fail("\(name): without its first bars \(hidden)") }
                if result < 0.999 { fail("\(name): by the rules \(result), \(exercise.judged(model(exercise) + right).text)") }
                if share(exercise, []) != 0 || !exercise.isPlayed(right) { fail("\(name): nothing, or all of it, is not seen") }
            }
        }
    }
    // In every key: moved as a whole, on the staff as it sounds, and right by the rules there, too.
    var moved = 0
    for (number, tuneOf) in book.enumerated() where number % 12 == 0 {
        guard let entry = Songs.named[tuneOf.id], let song = tuneOf.song else { continue }
        for way in SoloWay.onSongs where way == .chorus || entry.varies {
            guard let home = SoloExercise(tuneOf, way), !home.line.isEmpty else { continue }
            for sharps in -7...7 {
                let key = MusicKey(rawValue: sharps + (tuneOf.minor ? 22 : 7)), name = "\(entry.title) (\(entry.id)) \(way) in \(key.name)"
                guard let there = SoloExercise(tuneOf, way, in: key), there.line.count == home.line.count else { fail("\(name): no exercise"); continue }
                moved += 1
                let shift = there.line[0].key - home.line[0].key, end = there.beats
                if there.key != key || (shift - 7 * (sharps - song.sharps)) % 12 != 0 || zip(home.line, there.line).contains(where: { $1.key - $0.key != shift || $0.on != $1.on }) { fail("\(name): moved by \(shift)") }
                if zip(home.moments, there.moments).contains(where: { ($1.root - $0.root - shift) % 12 != 0 || Set($0.tones.map { ($0 + shift + 24) % 12 }) != $1.tones }) { fail("\(name): other chords") }
                if way != .chorus {
                    guard let sheet = there.written, let range = sheet.range, let old = home.written?.range else { fail("\(name): not on the staff"); continue }
                    for bar in sheet.bars.indices where sheet.excess(bar) != 0 { fail("\(name): bar \(bar + 1) \(sheet.excess(bar))") }
                    if sheet.sharps(at: 0) != sharps || range.lowerBound - old.lowerBound != shift || range.upperBound - old.upperBound != shift { fail("\(name): on the staff \(range), \(sheet.sharps(at: 0)) sharps") }
                }
                let result = share(there, way == .half ? tune(there, 0..<there.half) + own(there, there.half..<end) : own(there, 0..<end))
                if result < 0.999 { fail("\(name): by the rules \(result)") }
            }
        }
    }
    say("songs in every key: \(moved) exercises", moved > 0)
    func rate(_ own: (Int, Int)?) -> String { own.map { "\($0.0) of \($0.1)" } ?? "none" }
    print("\(lines) exercises over songs, \(swung) swung, \(sizes.keys.min()!) to \(sizes.keys.max()!) bars, in \(times.sorted { $0.value > $1.value }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))")
    print("before a chorus so many bars are played back: \(models.sorted { $0.key < $1.key }.map { "\($0.key) in \($0.value) songs" }.joined(separator: ", "))")
    print("notes of the tunes themselves that the scales allow: \(100 * fits.0 / max(1, fits.1)) % of \(fits.1)")
    for wrong in 1...4 { print("the first half with \(wrong) of 10 notes wrong is known: of 4 bars \(rate(known[wrong])), of the whole song \(rate(known[wrong + 10]))") }
    print("a line of one's own in its place is taken for the tune: \(rate(strange))")
    for wrong in 0...4 { print("the second half with \(wrong) of 10 notes changed counts as changed: \(rate(changed[wrong]))") }
    random.sort(); print("a chorus of notes at random: \(Int(100 * random[random.count / 2])) % right, \(Int(100 * random[0])) to \(Int(100 * random.last!))")
    say("two slips of ten leave 19 of 20 first halves the tune, three of ten six of seven", known[2].map { 20 * $0.0 >= 19 * $0.1 } ?? false && known[3].map { 7 * $0.0 >= 6 * $0.1 } ?? false)
    let passed = random.filter { $0 >= 0.8 }.count
    say("notes at random pass for a chorus \(passed) times of \(random.count), one of twenty at most", 20 * passed <= random.count)
    say("another line passes for it in one of thirty at most", 30 * strange.0 <= strange.1)
    say("a copy is no change, four notes of ten are one", changed[0]?.0 == 0 && changed[4].map { 10 * $0.0 >= 9 * $0.1 } ?? false)

    // The order, and what an item says.
    let items = Solo().items(), first = items.firstIndex { Songs.split($0) != nil }!
    say("the songs come after the scales of the first whole progression: item \(first + 1) of \(items.count), after \(Solo.name(items[first - 1]) ?? "none")", Solo.way(items[first - 1]) == .scale)
    let songs = items.indices.filter { Songs.split(items[$0]) != nil }
    say("from there on every third item is a song", zip(songs, songs.dropFirst()).allSatisfy { $1 - $0 == 3 })
    for source in ChordSource.allCases { print("choruses, \(source.title): \(Songs.order(.chorus, source).prefix(8).map { "\($0.title) \($0.bars)" }.joined(separator: ", "))") }
    print("tunes: \(Songs.order(.half, .both).prefix(12).map { "\($0.title) \($0.level)" }.joined(separator: ", "))")
    var settings = Solo(); (settings.ways, settings.keys, settings.songs) = ([.chorus], [MusicKey(rawValue: 7)], [])
    say("by hand: a chorus in C, \(settings.list.count) songs", settings.list.count == all.filter { [7, 22].contains($0.key.rawValue) }.count)
    settings.songs = Set(all.prefix(3).map(\.id)); settings.keys = MusicKey.major.union(MusicKey.minor)
    say("three songs that were chosen", settings.list == all.prefix(3).map { $0.item(.chorus) })
    settings.chosen = true
    say("only what is chosen in the automatic mode", Set(settings.items()) == Set(settings.list))
    // Keys of their own: each chosen song in each of them, whatever is chosen for the progressions.
    func inKeys(_ songs: [Songs.Entry], _ keys: [Int]) -> [String] { songs.flatMap { song in keys.map { song.item(.chorus, in: MusicKey(rawValue: $0 + (song.key.isMinor ? 22 : 7))) } } }
    (settings.chosen, settings.songKeys, settings.keys) = (false, [-3, 2], [MusicKey(rawValue: 7)])
    say("by hand: three songs in two keys", Set(settings.list) == Set(inKeys(Array(all.prefix(3)), [-3, 2])) && settings.list.count == 6)
    say("each in its name: \(Solo.name(settings.list[0]) ?? "none")", settings.list.allSatisfy { item in Songs.split(item)!.song.key == Harmony.key(item) || Solo.name(item)!.contains(" in \(Harmony.key(item)!.name), ") })
    settings.chosen = true; settings.songKeys = Set(-7...7)
    say("in the automatic mode, too, each in its own key first", Set(settings.items()) == Set(inKeys(Array(all.prefix(3)), Array(-7...7))) && settings.items().first.map { Harmony.key($0) == Songs.split($0)!.song.key } == true)
    settings.songs = []; settings.ways = Set(SoloWay.onSongs)
    let start = Date(), every = settings.items().count
    print("all songs in all keys: \(every) items in \(Int(Date().timeIntervalSince(start) * 1000)) ms")
    settings.chosen = false
    say("without \u{201c}Only what is chosen\u{201d} each song comes in its own key", Set(settings.items()) == Set(items))
    // Listen first.
    for writes in [true, false] { for along in [true, false] { for step in SoloStep.allCases { for matches in [0, 1] {
        var own = Solo(); (own.listens, own.writes, own.along, own.matches) = (false, writes, along, matches)
        let hears = own.hears(step), isBlind = !writes && !along && (step != .own || matches > 0)
        if hears != isBlind { fail("Listen first off, on a staff \(writes), played along \(along), \(step), copied \(matches) times: \(hears)") }
        let exercise = SoloExercise(turnaround.progression, .scale, in: turnaround.key, plan: .init(listens: hears, matches: matches, along: along, writes: writes, step: step))
        if (exercise.listened > 0) != hears || exercise.phrases.contains(where: { $0.on < 0 }) != hears { fail("Listen first off: \(exercise.listened) beats sound before, \(step)") }
    } } } }
    say("names: \(Solo.name(items[first]) ?? "none")", Solo.name(items[first])?.contains(", a tune, its second half changed") == true)
}

print(bad == 0 ? "all passed" : "\(bad) bad")
exit(bad == 0 ? 0 : 1)
