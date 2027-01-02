// Test stand-in for the piano: virtual MIDI keyboards inside the iPad simulator (it has its own MIDI server, so
// virtual keyboards on the Mac do not reach it). Answers each question of the app: first wrong, then right.
// In sight reading it plays the first exercise right, with one wrong key in it, leaves the second one out, plays the
// third 0.2 s late, and the others right.
//   stdin: the app's log lines, among them the steps of the tests, "STEP pedal", in the order in which app and test came to them; and "add NAME ID", "remove NAME", "quit"
import CoreMIDI
import Foundation
import os

let log = Logger(OSLog.disabled)

var client = MIDIClientRef()
// The MIDI service of a simulator ends when nobody has used it for a while. A program that asks in that moment gets an error, and the same one each time it asks again: it starts anew.
if MIDIClientCreateWithBlock("fakepiano" as CFString, &client, nil) != 0 {
    usleep(250_000)
    let tries = Int(CommandLine.arguments.dropFirst().first ?? "") ?? 0
    if tries < 20 { execv(CommandLine.arguments[0], [strdup(CommandLine.arguments[0]), strdup("\(tries + 1)"), nil]) }
}
var sources: [(name: String, ref: MIDIEndpointRef)] = []

/// A line that is cut off, or not of the form that is known here, is told, and the next one is heard: a test piano that ends leaves the app without a keyboard until its last case.
struct Unread: Error {}
func need<Value>(_ value: Value?) throws -> Value { guard let value else { throw Unread() }; return value }
func number(_ text: some StringProtocol) throws -> Double { try need(Double(text).flatMap { $0.isFinite && abs($0) < 1e9 ? $0 : nil }) }
func whole(_ text: some StringProtocol) throws -> Int { try need(Int(text).flatMap { abs($0) < 1_000_000_000 ? $0 : nil }) }
/// What stands after "NAME=", up to the next space.
func value(_ name: String, in text: String) throws -> String { try String(need(need(text.range(of: name + "=").map { text[$0.upperBound...] }).split(separator: " ", omittingEmptySubsequences: false).first)) }
/// The keyboard that the app listens to; it may be gone by now.
func playing() throws -> MIDIEndpointRef { try need(sources.first { $0.name == selected }).ref }
var pedalFree = DispatchTime.now()
var inputs: [String: MIDIEndpointRef] = [:]

/// The clock of the small one stands here, as that of the real SMK25Mini does by Bluetooth: all that it sends has this stamp.
var standing: Double?

/// `time`: when it was meant to be, in seconds of the host clock; the timer comes up to 2 ms later. Without it, now: each message of a real keyboard has its time, too.
func send(_ bytes: [UInt32], _ source: MIDIEndpointRef, at time: Double? = nil) {
    var list = MIDIEventList()
    let packet = MIDIEventListInit(&list, ._1_0), time = (isSmall ? standing : nil) ?? time
    _ = MIDIEventListAdd(&list, 1024, packet, time.map { UInt64($0 * 1e9 * Double(timebase.denom) / Double(timebase.numer)) } ?? mach_absolute_time(), bytes.count, bytes)
    MIDIReceivedEventList(source, &list)
}

/// The one named "SMK25Mini" has 25 keys, from C3 to C5, and nobody presses its octave buttons.
var isSmall: Bool { selected == "SMK25Mini" }
/// The keys in the octave in which they lie there, all together or else each moment by itself, a chord that is too wide with its notes above the lowest one.
func lying(_ moments: [[Int]]) -> [[Int]] {
    guard isSmall else { return moments }
    func moved(_ keys: [Int]) -> Int? { [0, -12, 12, -24, 24, -36, 36].first { by in keys.allSatisfy { (48...72).contains($0 + by) } } }
    if let by = moved(moments.flatMap { $0 }) { return moments.map { $0.map { $0 + by } } }
    return moments.map { keys in
        if let by = moved(keys) { return keys.map { $0 + by } }
        guard let least = keys.min() else { return keys }
        let low = 48 + least % 12
        return keys.map { low + (($0 - low) % 12 + 12) % 12 }
    }
}

func press(_ note: Int, held: Double = 0.15) {
    // The keyboard beside it strikes five keys higher.
    guard (0...122).contains(note) else { return say("NO SUCH KEY: \(note)") }
    if isSmall, !(48...72).contains(note) { return say("NO SUCH KEY: \(note)") }
    // As a real keyboard: active sensing, note on, then a note on with velocity 0 as the release.
    // The keyboards that are not selected send another note first; the app must not hear it.
    for (name, source) in sources.sorted(by: { a, _ in a.name != selected }) {
        let key = UInt32(name == selected ? note : note + 5)
        send([0x10FE0000, 0x20900050 | key << 8], source)
        DispatchQueue.main.asyncAfter(deadline: .now() + held) { send([0x20900000 | key << 8], source) }
    }
}

/// What the maker's own messages of the app get for an answer: to the sign-in, to the question for the player's sound, and to each value that is set.
nonisolated(unsafe) var own: (rest: [UInt8], first: UInt32?) = ([], nil)
func answer(_ word: UInt32, _ source: MIDIEndpointRef) {
    guard let first = own.first else {
        if word >> 28 == 3 { own.first = word }
        return
    }
    let count = Int(first >> 16 & 0xF), place = first >> 20 & 0xF
    if place < 2 { own.rest = [] }
    own.rest += [first >> 8, first, word >> 24, word >> 16, word >> 8, word].map { UInt8($0 & 0x7F) }.prefix(count)
    own.first = nil
    guard place == 0 || place == 3 else { return }
    let message = own.rest
    func say(_ bytes: [UInt8]) {
        let all = [0x40, 0x7F] + bytes
        send(stride(from: 0, to: all.count, by: 6).flatMap { start -> [UInt32] in
            let part = Array(all[start..<min(start + 6, all.count)]), six = part + Array(repeating: 0, count: 6 - part.count)
            let place: UInt32 = all.count <= 6 ? 0 : start == 0 ? 1 : start + 6 >= all.count ? 3 : 2
            return [0x3000_0000 | place << 20 | UInt32(part.count) << 16 | UInt32(six[0]) << 8 | UInt32(six[1]), six[2...].reduce(0) { $0 << 8 | UInt32($1) }]
        }, source)
    }
    switch message.dropFirst(2).first {
    case 0x7E where Array(message.suffix(2)) == [1, 1]: say([0x7E, 0x04, 0x1E, 0x02, 0x00, 0x40])
    case 0x02: say([0x10, 0x04, 0x1E, 0x55, 0x00, 0x00, 0x5F, 0x70, 0x00]); say([0x03, 0x04, 0x1E, 0x55, 0x00, 0x7F])
    case 0x10: say([0x07, 0x04, 0x1E] + message[5...7])
    default: break
    }
}

/// Sight reading: the exercises by the time of their first note, in the order of the session.
var starts: [Double] = []
/// The name of each of them; the one that the app names next, and from which tick it is played; and when the session was last paused.
var names: [Double: String] = [:], coming = (name: "", from: 0), paused = Double.infinity
/// How often each key was struck.
var strikes: [Int: Int] = [:]
/// What to do at which time of the host clock, for the exercise with that start.
var planned: [(time: Double, start: Double, up: Bool, work: () -> Void)] = []
var timebase = mach_timebase_info()
mach_timebase_info(&timebase)
let player = DispatchSource.makeTimerSource(flags: .strict, queue: .main)
player.setEventHandler {
    let clock = Double(mach_absolute_time()) * Double(timebase.numer) / Double(timebase.denom) / 1e9
    let due = planned.filter { $0.time <= clock }.sorted { $0.time < $1.time }
    guard !due.isEmpty else { return }
    planned.removeAll { $0.time <= clock }
    due.filter { starts.contains($0.start) }.forEach { $0.work() }
}
player.schedule(deadline: .now(), repeating: .milliseconds(2), leeway: .nanoseconds(0))
player.resume()
func read(_ line: String) throws {
    let start = try number(value("start", in: line)), tick = try number(value("tick", in: line)), source = try playing()
    // Key, from, to, hand, and the force where one is asked for.
    let all = try line.split(separator: " ").filter { $0.contains(":") }.map { try $0.split(separator: ":", omittingEmptySubsequences: false).map { try whole($0) } }
    guard all.allSatisfy({ [4, 5].contains($0.count) && (0...127).contains($0[0]) && (0...127).contains($0.count > 4 ? $0[4] : 0) }) else { throw Unread() }
    // A long exercise comes in several lines.
    let isNew = !starts.contains(start)
    if isNew {
        // After a break the session goes on with new times: the old plan ends, and its keys go up. The exercise that was broken off keeps its number: counted by the times,
        // it was the next one after a pause as long as itself, and was played right in place of left out (1 January 2027).
        if let last = starts.last, start < last {
            planned.filter(\.up).forEach { $0.work() }
            planned = []
            let same = starts.indices.filter { names[starts[$0]] == coming.name }
            starts.removeSubrange((same.last { starts[$0] <= paused } ?? same.first ?? starts.firstIndex { $0 >= start }!)...)
        }
        starts.append(start)
        names[start] = coming.name
    }
    let part = starts.firstIndex(of: start)!
    let slips = staff == nil && !exact && goesWrong == nil
    if part == 1, slips { return }
    let shift = part == 2 && slips ? 0.2 : 0
    let notes = all.filter { $0[0] > 0 && $0[2] > $0[1] && (staff == nil || $0[3] == staff) }
    func at(_ time: Double, up: Bool = false, _ work: @escaping () -> Void) { planned.append((time, start, up, work)) }
    let moments = Set(notes.map { $0[1] }).sorted()
    // The second note that a hand strikes in a round that is to go wrong: the key beside it.
    let hand = notes.map { $0[3] }.min() ?? 0, slip = goesWrong == true && !exact && isNew ? notes.filter { $0[3] == hand && $0[1] > notes.filter { $0[3] == hand }.map { $0[1] }.min()! }.min { $0[1] < $1[1] } : nil
    for (place, group) in Dictionary(grouping: notes, by: { [$0[0], $0[1]] }) {
        let next = notes.filter { $0[0] == place[0] && $0[1] > place[1] }.map { $0[1] }.min() ?? .max
        let isBass = misses && group[0][3] == 1 && !notes.contains { $0[3] == 1 && $0[1] == place[1] && $0[0] < place[0] }
        let end = min(group.map { $0[2] }.max()!, next), key = UInt32(slip.map { [$0[0], $0[1]] } == place ? place[0] + 1 : isBass ? place[0] - 1 : place[0]) << 8
        // A key that was struck again since stays down: the exercise played late may reach into the next one.
        var strike = 0
        let number = moments.firstIndex(of: place[1])!, off = uneven ? [0, 0.016, -0.014, 0][number % 4] : 0
        let force: UInt32 = uneven && number == 9 ? 0x7A : sings ? group[0][3] == 0 ? 0x60 : 0x40 : group[0].count > 4 && !flat ? UInt32(group[0][4]) : 0x50
        let time = start + shift + Double(place[1]) * tick + off
        if isSmall, !(48...72).contains(place[0]) { say("NO SUCH KEY: \(place[0])"); continue }
        at(time) { strikes[place[0], default: 0] += 1; strike = strikes[place[0]]!; send([0x20900000 | force | key], source, at: time) }
        // A grace note is shorter than that: its key went up before it came down, and stayed there (1 January 2027).
        at(start + shift + max(Double(end) * tick - 0.05, Double(place[1] + end) / 2 * tick), up: true) { if strike == strikes[place[0]] { send([0x20900000 | key], source) } }
    }
    // The pedal goes down with each moment and up before the next one, or before a note ends: held on, it fills rests, and the judge says so.
    if sings {
        for (place, moment) in moments.enumerated() {
            let ends = notes.filter { $0[1] <= moment && $0[2] > moment }.map { $0[2] } + moments.dropFirst(place + 1).prefix(1)
            guard let end = ends.min(), Double(end - moment) * tick > 0.3 else { continue }
            at(start + Double(moment) * tick + 0.1) { send([0x20B0407F], source) }
            at(start + Double(end) * tick - 0.1, up: true) { send([0x20B04000], source) }
        }
    }
    if part == 0, isNew, slips, coming.from == 0, let first = notes.first, let free = (first[0]...127).first(where: { key in !notes.contains { $0[0] == key } }) {
        let key = UInt32(free) << 8
        at(start + 3.3) { send([0x20900050 | key], source) }
        at(start + 3.5, up: true) { send([0x20900000 | key], source) }
    }
}

/// Fingering and the wall: whether the round at hand is to go wrong; nothing in all else.
var goesWrong: Bool?
/// Where the groups of a trial begin.
var groups: [Int] = []
/// The fingers of a passage on C D E F G, one after the other as if nobody had thought about them, and of notes that sound together 1, 3 and 5.
func tell(_ hand: Int, _ counts: [Int]) {
    let keys = [[60, 62, 64, 65, 67], [55, 53, 52, 50, 48]][hand]
    for (index, count) in counts.enumerated() {
        for key in count == 1 ? [keys[index % 5]] : count == 2 ? [keys[0], keys[2]] : count == 3 ? [keys[0], keys[2], keys[4]] : Array(keys.prefix(count)) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5 + 0.25 * Double(index)) { press(key) }
        }
    }
}

/// Playing by ear: the moments that sounded, first with the last key wrong, then right; once more after each wrong answer.
var hearings = 0
/// Chords for a tune are asked for, where any that fits is right: neighbouring keys never fit.
var isTune = false
/// Whether the second note is higher or lower is asked: another octave of it could be on the other side.
var isSide = false
func answer(_ moments: [[Int]], after last: Double) {
    hearings += 1
    if silent { return }
    let asked = hearings, isWrong = !perfect && !exact && fresh
    fresh = false
    var keys = moments.filter { !$0.isEmpty }
    if keys.isEmpty { return }
    if isWrong, isTune, let last = keys.last, let low = last.first { keys[keys.count - 1] = last.indices.map { low + $0 } } else if isWrong {
        let classes = Set(keys[keys.count - 1].map { $0 % 12 })
        repeat { keys[keys.count - 1][keys[keys.count - 1].count - 1] += 1 } while classes.contains(keys.last!.last! % 12)
    }
    for (index, moment) in (isSide && isSmall ? keys.map { $0.map { min(72, max(48, $0)) } } : lying(keys)).enumerated() {
        for (place, key) in moment.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + last + 0.4 + Double(index) * 0.4 + Double(place) * 0.01) { if asked == hearings { press(key, held: 0.25) } }
        }
    }
}

/// Improvisation: what the app says about the exercise, then what is played over it. Each fourth note does not fit, unless all is to be right.
var solo: (way: String, tempo: Double, swing: Double) = ("", 60, 50)
var duetBegin = 0.0
var changes: [(from: Double, to: Double, tones: [Int], scale: [Int], guide: [Int])] = []
/// Where the second half of a tune begins, which is to be changed; how long its first bars are played back before; what is done with an idea,
/// and with how many notes of each chord, 0 for all.
var half = 0.0, modelled = 0.0, goal = "own", change = "", notes = 0
func improvise(_ begin: Double, _ motif: [Double], _ steps: [Int], copied: Double, line: [(key: Int, on: Double, off: Double)]) throws {
    if silent { return }
    let source = try playing()
    guard solo.tempo > 0, line.allSatisfy({ (0...126).contains($0.key) }) else { throw Unread() }
    var line = line, copied = copied
    let isChanged = ["half", "varied", "chorus"].contains(solo.way) || goal != "own" && copied > 0.001
    // Each beat has its chord.
    if isChanged { guard let first = changes.first, first.from <= 0, let last = changes.last, last.to < 10_000, changes.allSatisfy({ !Set($0.scale).isDisjoint(with: 0..<12) && !Set($0.tones).isDisjoint(with: 0..<12) }) else { throw Unread() } }
    if ["half", "varied", "chorus"].contains(solo.way) {
        // Over a song: a line of its own, after the first half of the tune where that is to stay; "perfect" plays the whole tune as it was.
        let end = changes.last!.to, from = perfect && solo.way != "chorus" ? end : half
        let model = line.filter { $0.on < modelled - 0.01 }.map { (key: $0.key, on: $0.on - modelled, off: $0.off - modelled) }
        line = line.filter { $0.on < from - 0.01 } + stride(from: from, to: end, by: 1).enumerated().map { index, beat in
            let scale = changes.last { $0.from <= beat }!.scale, open = (60...84).filter { scale.contains($0 % 12) }
            return (open.min { (abs($0 - 70 - 2 * (index % 4)), $0) < (abs($1 - 70 - 2 * (index % 4)), $1) }!, beat, beat + 1)
        }
        line = model + line
        copied = 0.001
    }
    if goal != "own", copied > 0.001 {
        // The idea twice; the second time as it is asked, or with "perfect" as it was.
        let round = copied, end = changes.last!.to - round
        func over(_ beat: Double) -> [Int] { let own = changes.last { $0.from <= beat }!; return ["tones", "few"].contains(solo.way) ? own.tones : own.scale }
        func near(_ key: Int, _ beat: Double, not old: Int? = nil) -> Int { (55...90).filter { over(beat).contains($0 % 12) && $0 != old }.min { (abs($0 - key), $0) < (abs($1 - key), $1) }! }
        var second = line
        if !perfect {
            switch (goal, change) {
            case ("change", "rhythm"): second = line.flatMap { own -> [(key: Int, on: Double, off: Double)] in own.off - own.on >= 1 ? [(own.key, own.on, own.on + 0.5), (own.key, own.on + 0.5, own.off)] : [own] }
            case ("change", "end"): second = line.filter { $0.on < end - 4 } + [0, 1, 2].map { beat in let at = end - 4 + beat; return (near(76 - 3 * (Int(beat) % (notes == 0 ? 3 : notes)), at, not: line.last!.key), at, at + 1) }
            case ("change", _): second = stride(from: 0, to: end, by: 4).flatMap { from in
                line.reduce(into: [(key: Int, on: Double, off: Double)]()) { out, own in
                    let last = out.last?.key, up = last == nil ? 0 : own.key - line[out.count - 1].key, open = (50...95).filter { over(from + own.on).contains($0 % 12) }
                    let key = last == nil ? near(own.key, from) : up > 0 ? open.first { $0 > last! }! : up < 0 ? open.last { $0 < last! }! : near(last!, from + own.on)
                    out.append((key, from + own.on, from + own.off))
                }
            }
            case ("manner", _): second = line.map { (near($0.key + 2, $0.on, not: $0.key), $0.on, $0.off) }
            default: break
            }
        }
        line += second.map { ($0.key, $0.on + round, $0.off + round) }
        copied = 0.001
    }
    if copied > 0 {
        // The line as the app played it, and the same once more as one's own.
        starts.append(begin)
        func time(_ beat: Double) -> Double {
            let whole = beat.rounded(.down), part = beat - whole, share = solo.swing / 100, late = part < 0.5 ? part * 2 * share : share + (part - 0.5) * 2 * (1 - share)
            return begin + (whole + late) * 60 / solo.tempo
        }
        for (index, own) in (copied < 1 ? line : line + line.map { ($0.key, $0.on + copied, $0.off + copied) }).enumerated() {
            let struck = UInt32(!exact && !perfect && index % 4 == 3 ? own.key + 1 : own.key) << 8
            planned.append((time(own.on), begin, false, { send([0x20900050 | struck], source) }))
            planned.append((max(time(own.on) + 0.05, time(own.off) - 0.05), begin, true, { send([0x20900000 | struck], source) }))
        }
        return
    }
    var beats: [(at: Double, allowed: [Int], step: Int?)] = []
    func over(_ beat: Double) -> (from: Double, to: Double, tones: [Int], scale: [Int], guide: [Int]) { changes.last { $0.from <= beat } ?? changes[0] }
    guard let end = changes.last?.to, (0..<10_000).contains(end), solo.way != "motif" || steps.count >= motif.count else { throw Unread() }
    switch solo.way {
    case "motif":
        for bar in 0..<Int(end / 4) { for (index, beat) in motif.enumerated() { let at = Double(4 * bar) + beat; beats.append((at, over(at).scale, index == 0 ? nil : steps[index] - steps[index - 1])) } }
    case "guide": for own in changes { beats += [(own.from, own.guide, nil), (own.from + 1, own.scale, nil)] }
    case "tones": for beat in stride(from: 0, to: end, by: 1) { beats.append((beat, over(beat).tones, nil)) }
    default: for beat in stride(from: 0, to: end, by: 0.5) where solo.way != "fours" || Int(beat / 16) % 2 == 1 { beats.append((beat, over(beat).scale, nil)) }
    }
    // Tones are given as the twelve.
    guard beats.allSatisfy({ !Set($0.allowed).isDisjoint(with: 0..<12) }) else { throw Unread() }
    starts.append(begin)
    var last = 72
    for (index, own) in beats.enumerated() {
        let open = (55...88).filter { own.allowed.contains($0 % 12) }
        var key = own.step.map { $0 > 0 ? open.first { $0 > last } ?? last : $0 < 0 ? open.last { $0 < last } ?? last : last } ?? open.min { (abs($0 - 72 - index % 5), $0) < (abs($1 - 72 - index % 5), $1) }!
        last = key
        if !exact, !perfect, index % 4 == 3 { key = (60...80).first { !over(own.at).scale.contains($0 % 12) && !own.allowed.contains($0 % 12) } ?? key }
        let whole = own.at.rounded(.down), part = own.at - whole, share = solo.swing / 100, late = part < 0.5 ? part * 2 * share : share + (part - 0.5) * 2 * (1 - share)
        let time = begin + (whole + late) * 60 / solo.tempo, struck = UInt32(key) << 8
        planned.append((time, begin, false, { send([0x20900050 | struck], source) }))
        planned.append((time + 0.4 * 60 / solo.tempo, begin, true, { send([0x20900000 | struck], source) }))
    }
}

/// Drops what was planned for an exercise that the user left.
func leave() {
    planned.filter(\.up).forEach { $0.work() }
    (planned, starts) = ([], [])
    chordsAsked += 1
}

func say(_ text: String) { print(text); fflush(stdout) }

var selected = ""
var fresh = false, repeated = false
/// Answers 0.1 s after each question, without the wrong answer first.
var perfect = false
/// After a wrong answer plays the right one 0.1 s later, before the replay.
var eager = false
var lastQuestion: [Int] = []
/// Sight reading: plays only this staff, all of it right, or both without a mistake.
var staff: Int?
var exact = false
/// The lowest note of the lower staff is each time a half step too low.
var misses = false
/// Of four notes the second one late and the third one early, and the tenth note far too loud.
var uneven = false
/// All as loud as each other, whatever the signs ask for.
var flat = false
/// Sight reading: the right hand louder than the left, and the right pedal changed with each moment.
var sings = false
/// Plays nothing by itself.
var silent = false

/// First the chord with its highest note too high, then right: rolled, in an inversion, over both hands.
/// The same for the notes of ear training.
var notesAsked = 0
/// Counts the chords asked; the answers to a chord that is no longer asked are dropped.
var chordsAsked = 0
var turned = false
/// What "again" plays: the right answer to the chord that was asked last.
var rightChord: [Int] = []
func playChord(_ id: String) {
    chordsAsked += 1
    if silent { return }
    let asked = chordsAsked
    guard let chord = Chord(id: id) else { return }
    let keys = chord.notes.map(\.key)
    var wrong = keys
    repeat { wrong[wrong.count - 1] += 1 } while chord.judge(Set(wrong)) != .wrong
    // The right notes with another one as the lowest.
    if turned, chord.bass != nil { wrong = [keys[1] - 24] + keys }
    let right = [keys[0] - 12] + keys.dropFirst().map { $0 > 71 ? $0 - 12 : $0 }
    rightChord = right
    for (delay, answer) in perfect ? [(0.5, right)] : [(1.0, wrong), (3.0, right)] {
        for (index, note) in lying([answer])[0].enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay + Double(index) * 0.03) { if asked == chordsAsked { press(note, held: 0.8) } }
        }
    }
}
let start = Date()

/// A pedal by its controller number: down for 0.2 s and up as long; a press waits for the end of the one before.
func pedal(_ number: UInt32) {
    guard let source = sources.first(where: { $0.name == selected })?.ref else { return }
    let at = max(pedalFree, .now()); pedalFree = at + 0.4
    DispatchQueue.main.asyncAfter(deadline: at) { send([0x20B0007F | number << 8], source) }
    DispatchQueue.main.asyncAfter(deadline: at + 0.2) { send([0x20B00000 | number << 8], source); say("step pedal") }
}

/// Finding mistakes, by pedals and keys alone: which version, then each mistake with its key, as often as it takes to come to its place, and its kind.
var mistakesAsked = 0
func find(_ text: String) {
    mistakesAsked += 1
    if silent { return }
    func value(_ name: String) -> String { text.components(separatedBy: " " + name + "=").last!.split(separator: " ").first.map(String.init) ?? "" }
    let isOne = ["alone", "heart", "own"].contains(value("step")), isWrong = !perfect && !isOne && mistakesAsked % 2 == 1, version = (value("version") == "0") != isWrong ? 0 : 1, kinds = value("kinds").split(separator: ",").map(String.init), asked = mistakesAsked
    let marks = text.split(separator: " ").filter { $0.filter { $0 == ":" }.count == 3 }.map { $0.split(separator: ":").map(String.init) }
    var time = 0.6
    func next(_ work: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + time) { if asked == mistakesAsked { work() } }
        time += 0.45
    }
    if value("step") != "own" { next { pedal(version == 0 ? 67 : 64) } }
    if isOne ? version == 1 : value("step") == "which" { return }
    for mark in marks {
        if let key = Int(mark[1]), key > 0 { for _ in 0..<Int(mark[2])! { next { press(lying([[key]])[0][0]) } } }
        if value("step") == "place" { if Int(mark[3])! > 1 { next { pedal(66) } }; continue }
        for _ in 0...(kinds.firstIndex(of: mark[0]) ?? 0) { next { pedal(64) } }
        next { pedal(66) }
    }
    if isOne { next { pedal(66) } }
}
/// A long piece in free tempo comes in several lines.
var moments: [String] = []
/// How many trainings were left so far: the keys of a round in free tempo and the pedal that ends it belong to that round. In the next work they would be wrong, and begin or pause something.
var left = 0
func handleLine(_ line: String) throws {
    guard let range = line.range(of: "[PianoTraining:app] ") else { return }
    let text = String(line[range.upperBound...])
    say(String(format: "%6.2f  ", Date().timeIntervalSince(start)) + text)
    if text.hasPrefix("STEP ") { return try obey(String(text.dropFirst(5))) }
    if let one = text.firstMatch(of: #/^(?:exercise|practice round) (.+?) in .+? at [\d.]+ from (\d+)/#) { coming = try (String(one.1), whole(one.2)) }
    if text.hasPrefix("paused; ") { paused = Double(mach_absolute_time()) * Double(timebase.numer) / Double(timebase.denom) / 1e9 }
    if text.hasPrefix("notes start=") { if !silent { try read(text) }; return }
    if text.contains(" stops after ") {
        (left, moments) = (left + 1, [])
        leave()
    }
    // A piece in free tempo or a take: one moment after the other, a third of a second apart, with a pause in the middle, where a wrong key is struck twice; "perfect" strikes none. Then the
    // pedal says that it is done, which it does only once all of its notes were struck. In a take there is no wrong key, the pause is a stop, unless all is to be "exact", and the end comes by itself.
    // What the app says of a key in it, "free 55: not what comes", is no music.
    let isTake = text.hasPrefix("take ") && text.dropFirst(5).first?.isNumber == true
    if text.hasPrefix("free ") && !text.contains(":") || isTake {
        if silent { return }
        if moments.isEmpty {
            leave()
            let own = left
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                guard own == left else { return }
                if !isTake {
                    let middle = moments.count / 2
                    let keys = moments.flatMap { $0.split(separator: "+").compactMap { Int($0) } }
                    if !perfect, moments.count > 7, let wrong = (60...72).first(where: { key in !keys.contains { $0 % 12 == key % 12 } }) { moments.insert(contentsOf: ["\(wrong)", "\(wrong)"], at: middle) }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3.5 + Double(moments.count) * 0.33) { if own == left { command("pedal") } }
                }
                strike(moments, every: 0.33, pause: !isTake ? 2 : exact ? 0 : 6)
                moments = []
            }
        }
        moments += text.split(separator: " ").dropFirst().map(String.init)
        return
    }
    // What was heard is looked for: one moment after the other, a wrong key before the one in the middle unless "perfect". It ends by itself, without the pedal.
    if text.hasPrefix("to find ") {
        if silent { return }
        if moments.isEmpty {
            leave()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                let middle = moments.count / 2
                if !perfect, !moments.isEmpty, let first = moments[middle].split(separator: "+").first.flatMap({ Int($0) }) { moments.insert("\(first + 1)", at: middle) }
                strike(moments, every: 0.33)
                moments = []
            }
        }
        moments += text.split(separator: " ").dropFirst(2).map(String.init)
        return
    }
    if text.hasPrefix("quiz "), text.contains(" asked ") { (fresh, isTune, isSide) = (true, text.hasPrefix("quiz tune:"), text.hasPrefix("quiz side:")); return }
    // The own way goes wrong, the other one is clean; of the groups at a wall the second one stops, with the right hand.
    if text.hasPrefix("fingering round tempo=") { goesWrong = text.contains("way=0"); return }
    if text.hasPrefix("wall round "), text.contains(" from=") {
        let from = Int(text.components(separatedBy: " from=")[1].split(separator: " ")[0])!
        if text.contains("trial"), !groups.contains(from) { groups.append(from) }
        goesWrong = text.contains("ways ") ? text.hasSuffix("way=0") : text.contains("trial") && groups.firstIndex(of: from) == 1 && !text.contains("hand=1 ")
        return
    }
    if text.hasPrefix("wall trial: ") { groups = []; return }
    if text.hasPrefix("exercise ") { goesWrong = nil }
    if text.hasPrefix("fingering "), text.contains(" hand=") {
        func value(_ name: String) -> String { String(text.components(separatedBy: " " + name + "=").last!.split(separator: " ")[0]) }
        if silent { return }
        if text.hasPrefix("fingering tell ") { tell(Int(value("hand"))!, value("counts").split(separator: ",").map { Int($0)! }) }
        if text.hasPrefix("fingering reach ") { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { press(Int(value("low"))!, held: 1); press(Int(value("high"))!, held: 1) } }
        return
    }
    if text.hasPrefix("heard ") {
        let words = text.split(separator: " ").dropFirst().map(String.init)
        try answer(words.dropLast().map { $0.split(separator: "+").compactMap { Int($0) } }, after: number(need(words.last).dropFirst(5)))
        return
    }
    // Playing with others: when the music begins, and then what the user has to play, in seconds from there.
    if text.hasPrefix("duet ") {
        let words = text.split(separator: " ").dropFirst().map(String.init)
        if words[0].hasPrefix("begin=") {
            leave()
            duetBegin = Double(words[0].dropFirst(6))!
            starts.append(duetBegin)
            return
        }
        guard !silent, let source = sources.first(where: { $0.name == selected })?.ref else { return }
        for (index, moment) in words.enumerated() {
            let parts = moment.split(separator: ":"), time = duetBegin + Double(parts[0])!
            for key in parts[1].split(separator: "+").compactMap({ Int($0) }) {
                let struck = UInt32(!exact && !perfect && index % 4 == 3 ? key + 1 : key) << 8
                planned.append((time, duetBegin, false, { send([0x20900030 | struck], source, at: time) }))
                planned.append((time + 0.15, duetBegin, true, { send([0x20900000 | struck], source) }))
            }
        }
        return
    }
    if text.hasPrefix("solo ") || text.hasPrefix("over ") || text.hasPrefix("improvise ") {
        // "in" is a word of its own there, and the way stands before it.
        func own(_ name: String) throws -> Double { try number(value(" " + name, in: text)) }
        func list(_ name: String) throws -> [Double] { try value(" " + name, in: text).split(separator: ",").map { try number($0) } }
        func keys(_ name: String) throws -> [Int] { try list(name).map { Int($0) } }
        if text.hasPrefix("solo ") {
            leave()
            (solo, changes) = ((try need(text.components(separatedBy: " in ")[0].components(separatedBy: ":").last), try own("tempo"), try own("swing")), [])
        } else if text.hasPrefix("over ") {
            changes.append(try (own("from"), own("to"), keys("tones"), keys("scale"), keys("guide")))
        } else {
            let line = try value(" line", in: text).split(separator: ",").map { try $0.split(whereSeparator: { "@:".contains($0) }).map { try number($0) } }
            guard line.allSatisfy({ $0.count > 2 }) else { throw Unread() }
            (half, modelled, notes) = try (own("half"), own("modelled"), Int(own("notes")))
            (goal, change) = try (value(" goal", in: text), value(" change", in: text))
            try improvise(own("begin"), list("motif"), keys("steps"), copied: own("copied"), line: line.map { (Int($0[0]), $0[1], $0[2]) })
            // After a pause it goes on with a bar in the middle.
            let first = try own("begin") + own("from") * 60 / solo.tempo - 0.02
            planned.removeAll { $0.time < first }
        }
        return
    }
    if text.hasPrefix("connected ") { selected = String(try need(text.split(separator: " ").dropFirst().first)) }
    if text.hasPrefix("question") { notesAsked += 1; fresh = !perfect; repeated = perfect; return }
    if eager, text.hasPrefix("played"), text.hasSuffix("correct=false") {
        repeated = false
        for (index, note) in lastQuestion.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1 + Double(index) * 0.1) { press(note) }
        }
        return
    }
    if text.hasPrefix("mistakes ") { find(text); return }
    if text.hasPrefix("chord "), let asked = text.range(of: " asked ") { playChord(String(text[asked.upperBound...])); return }
    guard text.hasPrefix("sound ["), let open = text.firstIndex(of: "["), let close = text.firstIndex(of: "]"), open < close else { return }
    let notes = try text[text.index(after: open)..<close].split(separator: ",").map { try whole($0.trimmingCharacters(in: .whitespaces)) }
    let duration = try number(value("duration", in: text))
    if notes.isEmpty { throw Unread() }
    lastQuestion = notes
    if silent { return }
    var answer = notes
    if fresh { fresh = false; repeated = true; answer[answer.count - 1] += 1 } else if repeated { repeated = false } else { return }
    let spacing = try number(value("spacing", in: text))
    let wait = Double(notes.count - 1) * (duration + spacing) + (perfect ? 0.1 : 1.5)
    let asked = notesAsked
    for (index, note) in answer.enumerated() {
        DispatchQueue.main.asyncAfter(deadline: .now() + wait + Double(index) * (perfect ? 0.1 : 0.3)) { if asked == notesAsked { press(note) } }
    }
}

DispatchQueue.global().async {
    while let line = readLine() {
        DispatchQueue.main.async { command(line) }
    }
    exit(0)
}

/// "60 62+65": one key, then two together.
func strike(_ moments: [String], every: Double, pause: Double = 0) {
    for (index, moment) in moments.enumerated() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5 + Double(index) * every + (index > moments.count / 2 ? pause : 0)) { moment.split(separator: "+").compactMap { Int($0) }.forEach { press($0) } }
    }
}

/// The keyboards that a step names by a letter.
let letters: [String: (name: String, id: Int32)] = ["A": ("Piano-A", 7001), "B": ("Piano-B", 7002), "S": ("SMK25Mini", 7003), "C": ("SINCO-SMK25Mini", 7004)]
func command(_ line: String) { do { try obey(line) } catch { say("NOT READ: \(line.prefix(300))") } }
func obey(_ line: String) throws {
    let words = line.split(separator: " ").map(String.init)
    switch words.first {
    case "pedal":
        // By its controller number or its side, the middle one if none is named.
        _ = try playing()
        let named = words.dropFirst().first ?? "66"
        pedal(UInt32(try need(["left": 67, "right": 64][named] ?? UInt8(named))))
    case "add":
        let own = try need(words.dropFirst().first), name = letters[own]?.name ?? own, id = try need(letters[own]?.id ?? words.dropFirst(2).first.flatMap { Int32($0) })
        // Two of one name could not be told apart, nor taken away one by one.
        if sources.contains(where: { $0.name == name }) { return say("\(name) is there already") }
        var source = MIDIEndpointRef()
        let status = MIDISourceCreateWithProtocol(client, name as CFString, ._1_0, &source)
        MIDIObjectSetIntegerProperty(source, kMIDIPropertyUniqueID, id)
        sources.append((name, source))
        // Its input: what the app sends is printed with the time.
        var input = MIDIEndpointRef()
        MIDIDestinationCreateWithProtocol(client, name as CFString, ._1_0, &input) { list, _ in
            // As a Kawai piano, which plays its metronome and a voice for a program that has signed in; Piano-B is another make and says nothing.
            if name == "Piano-A" { for word in list.unsafeSequence().flatMap({ Array($0.words()) }) { answer(word, source) } }
            let words = list.unsafeSequence().flatMap { Array($0.words()) }.map { String(format: "%06X", $0 & 0xFFFFFF) }
            DispatchQueue.main.async { say(String(format: "%6.2f  ", Date().timeIntervalSince(start)) + "\(name) gets \(words)") }
        }
        inputs[name] = input
        say("add \(name) status=\(status)")
    case "remove":
        let own = try need(words.dropFirst().first), name = letters[own]?.name ?? own
        sources.filter { $0.name == name }.forEach { MIDIEndpointDispose($0.ref) }
        sources.removeAll { $0.name == name }
        if let input = inputs.removeValue(forKey: name) { MIDIEndpointDispose(input) }
        say("remove \(name)")
    case "keys": strike(Array(words.dropFirst()), every: 0.4)
    // A whole playing from a file: "second key velocity seconds" in each line.
    case "play":
        guard let source = sources.first(where: { $0.name == selected })?.ref, let text = try? String(contentsOfFile: words[1], encoding: .utf8) else { return say("no file to play") }
        let now = Double(mach_absolute_time()) * Double(timebase.numer) / Double(timebase.denom) / 1e9 + 0.5
        for line in text.split(separator: "\n") {
            let own = line.split(separator: " ").compactMap { Double($0) }, key = UInt32(own[1]) << 8
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5 + own[0]) { send([0x20900000 | key | UInt32(own[2])], source, at: now + own[0]) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5 + own[0] + own[3]) { send([0x20900000 | key], source, at: now + own[0] + own[3]) }
        }
        say("plays \(words[1])")
    case "perfect": perfect = true
    case "leave": leave()
    case "again": rightChord.forEach { press($0, held: 0.8) }
    case "eager": eager = true
    // The question that was asked last, answered when the test says so ("silent" before it): with its last key one too high, and right.
    case "wrong", "right": for (index, note) in lastQuestion.enumerated() { DispatchQueue.main.asyncAfter(deadline: .now() + Double(index) * 0.3) { press(words[0] == "wrong" && index == lastQuestion.count - 1 ? note + 1 : note) } }
    case "upper": staff = 0
    // A page test goes on when it reads that these are done.
    case "exact": exact = true; say("step exact")
    case "stops": exact = false; say("step stops")
    case "sings": sings = true
    case "uneven": uneven = true
    case "flat": flat = true
    case "shaded": flat = false
    case "even": uneven = false
    case "bass": misses = true
    case "turned": turned = true
    case "stands": standing = Double(mach_absolute_time()) * Double(timebase.numer) / Double(timebase.denom) / 1e9
    case "goes": standing = nil
    // What it still had to play goes, too: the rest of a round in free tempo and the pedal at its end came into the next test, and ended the break that this one looked at.
    case "silent": (silent, left, moments) = (true, left + 1, []); leave(); say("step silent")
    case "loud": silent = false; say("step loud")
    case "quit": exit(0)
    default: try handleLine(line)
    }
}

dispatchMain()
