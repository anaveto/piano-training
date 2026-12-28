// Playing with others: every step in every stage at every level has music; made-up players who keep strict time, drift, rush, leave out a bar, stop or go
// their own way play it, and what is said of each is what was done; how far the partner that follows is from them, in thousandths of a second; the band's drums.
//   swiftc -O -swift-version 5 -I ../Verovio/include -L ../Verovio/macosx -o check-others check-others.swift(as main.swift)
//   ../PianoTraining/{Duets,OthersExercise,OthersRun,SheetView}.swift and those of check-course.swift; beside it the .duets and .leads files, Verovio's data in data/
import AppKit
import Foundation
import os
import SwiftUI

let log = Logger(OSLog.disabled)
setvbuf(stdout, nil, _IOLBF, 0)
var bad = 0, seed: UInt64 = 7
func fail(_ text: String) { bad += 1; if bad < 60 { print("BAD ", text) } }
func ok(_ is: Bool, _ text: String) { `is` ? print("ok  ", text) : fail(text) }
func chance() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 33) / Double(1 << 31) }
/// With this spread around 0.
func noise(_ spread: Double) -> Double { spread * (-2 * log2(max(1e-9, chance())) / log2(M_E)).squareRoot() * cos(2 * .pi * chance()) }

enum Player: String, CaseIterable {
    /// Goes with the partner; the same with a spread of 60 ms; its own tempo, 4 % faster; 8 % faster; leaves out one bar and is there again; stops in the middle.
    case listens, loose, drifts, rushes, leavesOut, stops
    /// Where the user leads: its own tempo with what the page asks for; without that; one bar further on in one jump; waits for two seconds in the middle.
    case leads, ignores, skips, waits
}

struct Played { let result: OthersRun.Result, gaps: [Double], after: [Double], end: Double, run: OthersRun }

/// Plays an exercise in steps of 10 ms, and hears the partner as a user would.
func play(_ exercise: OthersExercise, _ player: Player, spread: Double = 0.012, volume: Int = 60) -> Played {
    var run = OthersRun(exercise), clock = 100.0, heard: [(Double, Double)] = []
    let bar = exercise.lines.count > 1 ? exercise.lines[1].tick - exercise.lines[0].tick : 1920, middle = exercise.lines[exercise.lines.count / 2].tick, waits = exercise.cues.contains(exercise.moments[0].tick)
    let zero = clock - exercise.plan.time(exercise.from)
    if !waits { run.begin(at: zero) }
    if !run.follows { heard += run.due(clock, until: .infinity).map { ($0.note.on, $0.on) } }
    let pace = 1 / 8 / exercise.tempo * (player == .drifts ? 0.96 : player == .rushes ? 0.92 : 1)
    var next = 0, last: (tick: Double, time: Double)?, jumped: Double?, shift = 0.0, hasWaited = false, off = noise(spread)
    let limit = clock + 4 * exercise.plan.time(exercise.total) + 60
    while clock < limit {
        if run.follows { heard += run.due(clock, until: clock + 0.07).map { ($0.note.on, $0.on) } }
        while next < exercise.moments.count {
            let moment = exercise.moments[next]
            if player == .leavesOut, middle <= moment.tick, moment.tick < middle + bar { next += 1; continue }
            if player == .stops, moment.tick >= middle { next = exercise.moments.count; break }
            if player == .skips, jumped == nil, moment.tick >= middle {
                // The bar is left out, and what comes after it sounds in its place.
                guard let there = exercise.moments.indices.first(where: { exercise.moments[$0].tick >= moment.tick + bar }) else { jumped = 0; continue }
                (jumped, shift, next) = (exercise.moments[there].tick, exercise.moments[there].tick - moment.tick, there)
                continue
            }
            var at: Double
            let isOwn = exercise.leads(at: moment.tick)
            if isOwn || [.drifts, .rushes].contains(player) {
                // By its own beat from the last note on.
                let from = last ?? (moment.tick, waits ? clock : run.time(moment.tick)), long = moment.tick - from.tick - (jumped == moment.tick ? shift : 0)
                var time = long * pace
                if player != .ignores {
                    for ask in exercise.asks where ask.from <= from.tick && from.tick < ask.to { time *= ask.kind == .slower ? 1.25 : 1.8 }
                }
                if player == .waits, !hasWaited, moment.tick >= middle { time += 2 }
                at = from.time + time
            } else { at = run.time(moment.tick) }
            let hit = at + off
            if hit > clock { break }
            if player == .waits, moment.tick >= middle { hasWaited = true }
            for key in moment.keys.sorted() { run.press(key, Int(Double(volume) * 0.8 * (exercise.notes.last { $0.on <= moment.tick }?.force ?? 1)), at: hit + 0.002 * Double(key % 4)) }
            last = (moment.tick, at)
            next += 1
            off = noise(player == .loose ? 0.06 : spread)
        }
        clock += 0.01
        if run.isBegun, clock > run.end + 0.3 { break }
        if !run.isBegun, clock > 105 { break }
    }
    if clock >= limit { fail("\(exercise.step):\(exercise.stage) \(exercise.mark) \(player): never ends") }
    // How far the partner was at each moment that both have, where the user leads; and after a jump from a bar later on.
    var gaps: [Double] = [], after: [Double] = []
    for (index, moment) in exercise.moments.enumerated() {
        guard exercise.leads(at: moment.tick) || !run.follows, let own = run.played[index]?.times.values.min(), let sent = run.sent[moment.tick], !exercise.cues.contains(moment.tick) else { continue }
        gaps.append(1000 * abs(own - sent))
        if let jumped, moment.tick >= jumped + bar { after.append(1000 * abs(own - sent)) }
    }
    return Played(result: run.result(volume: volume, latest: clock), gaps: gaps, after: after, end: clock - 100, run: run)
}
func mean(_ all: [Double]) -> Double { all.isEmpty ? 0 : all.reduce(0, +) / Double(all.count) }
func words(_ all: [Double]) -> String {
    let sorted = all.sorted()
    return all.isEmpty ? "none" : "\(Int(mean(all))) ms on average, half under \(Int(sorted[sorted.count / 2])), nine of ten under \(Int(sorted[sorted.count * 9 / 10])) (\(all.count))"
}

let duets = Duets(try FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: "."), includingPropertiesForKeys: nil).filter { $0.pathExtension == "duets" })
print("\(duets.pieces.count) entries, \(duets.curves.count) performances with the lengths of their bars")
ok(duets.pieces.count > 300, "there is music with a partner")
ok(duets.curves.count >= 100, "real performances")
let book = LeadBook(try FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: "."), includingPropertiesForKeys: nil).filter { $0.pathExtension == "leads" })

func made(_ step: OthersStep, _ stage: Int, level: Double, _ turn: Int, share: Double? = nil) -> OthersExercise? {
    let share = share ?? [0.8, 0.9, 1][stage - 1]
    if step == .band { return OthersExercise.band(stage, Others(), of: book, tempo: 100 * share, turn: turn, isSeen: { _ in false }) }
    for turn in turn..<turn + 12 {
        guard let (piece, cut) = duets.choose(step, stage, level: level, turn: turn, isSeen: { _ in false }) else { return nil }
        do { if let made = OthersExercise(step, stage, duets.pieces[piece], cut, try duets.music(piece), curves: duets.curves, turn: turn, tempo: share) { return made } } catch { fail("\(duets.pieces[piece].id): \(error)") }
    }
    return nil
}

// Every step has music, and it is as it should be.
var all: [OthersStep: [OthersExercise]] = [:], slowest = 0.0
for step in OthersStep.allCases {
    var far: [Double] = [], none: [String] = [], pieces: Set<String> = []
    for stage in 1...3 {
        for level in [1.5, 3, 4.5, 6, 7.5] {
            for turn in 0..<4 {
                let began = Date()
                guard let own = made(step, stage, level: level, turn * 13 + Int(level * 10) + stage) else { none.append("\(stage) at \(level)"); continue }
                slowest = max(slowest, Date().timeIntervalSince(began))
                all[step, default: []].append(own)
                pieces.insert(own.mark)
                if step != .band { far.append(abs(own.level - level)) }
                let what = "\(step):\(stage) \(own.mark)"
                if own.moments.isEmpty || own.notes.isEmpty { fail("\(what): nobody plays") }
                if zip(own.moments, own.moments.dropFirst()).contains(where: { $0.tick >= $1.tick }) || zip(own.lines, own.lines.dropFirst()).contains(where: { $0.tick >= $1.tick }) { fail("\(what): out of order") }
                if zip(own.plan.points, own.plan.points.dropFirst()).contains(where: { $0.time >= $1.time || $0.tick >= $1.tick }) { fail("\(what): the time goes back") }
                if own.moments.contains(where: { $0.keys.contains { !(21...108).contains($0) } }) { fail("\(what): beside the keyboard") }
                if own.moments.contains(where: { $0.tick < 0 || $0.tick >= own.total }) { fail("\(what): outside of the music") }
                if step == .band ? own.stage == 3 && own.solos.isEmpty : step == .goesOn ? own.covered.isEmpty : step == .trouble ? own.jumps.isEmpty : step == .turns ? own.leads.isEmpty || own.leads(at: 0) && own.leads(at: own.total - 1) && own.leads.count == 1 : false { fail("\(what): without what the step is about") }
                if step == .entries, own.from < 0, own.notes.first!.on >= 0 { fail("\(what): nothing to count to") }
                // The page has the notes that are judged.
                let sheet = Set(own.sheet.sounding(tempo: 60, .plain).map { [Int((480 * $0.on).rounded()), $0.key] })
                let missing = own.moments.flatMap { moment in moment.keys.map { [moment.page, $0] } }.filter { !sheet.contains($0) }
                if !missing.isEmpty { fail("\(what): \(missing.count) of the notes are not on the page: \(missing.prefix(3))") }
            }
        }
    }
    print("\(step.name): \(all[step]?.count ?? 0) made, \(pieces.count) different; level off by \((10 * mean(far)).rounded() / 10)\(none.isEmpty ? "" : "; none for \(none.count): \(none.prefix(4))")")
    ok(none.isEmpty, "\(step.name) has music in each stage at each level")
}
print("slowest to make: \(Int(1000 * slowest)) ms")

// Each partner is heard with its own sound; what is too high for the singer has the violin's.
let byID = Dictionary(duets.pieces.map { ($0.id, $0) }) { first, _ in first }
for piece in duets.pieces { if let with = piece.with, with.count != piece.other.count || piece.kind != "trio" { fail("\(piece.id): \(with.count) sounds for \(piece.other.count) partners") } }
var heard: [Sheet.Instrument: Int] = [:], several = 0
for (step, made) in all {
    for own in made {
        let by = Set(own.notes.map(\.by))
        for one in by { heard[one, default: 0] += 1 }
        if step == .band { if !by.contains(.bass) { fail("\(own.mark): a band without a bass") }; continue }
        guard let piece = byID[String(own.mark.dropFirst(2).prefix(upTo: own.mark.dropFirst(2).lastIndex(of: ":")!))] else { fail("\(own.mark): of no piece"); continue }
        let known: Set<Sheet.Instrument> = piece.with.map(Set.init) ?? (piece.instrument == .singer ? [.singer, .violin] : [piece.instrument])
        if !by.isSubset(of: known) { fail("\(own.mark): \(by.map(\.rawValue)) in place of \(known.map(\.rawValue))") }
        if by.count > 1, piece.with != nil { several += 1 }
    }
}
print("sounds: \(heard.sorted { $0.value > $1.value }.map { "\($0.key.rawValue) \($0.value)" }.joined(separator: ", ")); several partners at once in \(several)")
let waits = duets.pieces.reduce(into: [Int: Int]()) { for cut in $1.cuts where cut.kind == "wait" { $0[min(16, cut.count), default: 0] += 1 } }
ok(duets.pieces.contains { $0.kind == "trio" } && waits.filter { $0.key >= 4 }.values.reduce(0, +) >= 100, "long rests to count: \(waits.sorted { $0.key < $1.key }.map { "\($0.key) bars \($0.value)" }.joined(separator: ", "))")
// What the user chooses comes: the partner, the key, the band's style.
for partner in Partner.allCases {
    var own = Others(), steps = 0, other = 0
    own.partners = [partner]
    for step in OthersStep.allCases where step != .band {
        for stage in 1...3 {
            let next = (0..<6).compactMap { duets.choose(step, stage, level: 4, turn: $0, own, isSeen: { _ in false }) }
            if !next.isEmpty { steps += 1 }
            other += next.count { duets.pieces[$0.piece].group != partner }
        }
    }
    ok(steps >= 6 && other == 0, "\(partner.name): \(steps) of 27 stages have music, \(other) times another partner")
}
var inKey = Others(), beside = 0, without: [Int] = []
for sharps in -6...6 {
    inKey.keys = [sharps]
    let next = (0..<12).compactMap { duets.choose(.strict, 2, level: 4, turn: $0, inKey, isSeen: { _ in false }) }
    if next.isEmpty { without.append(sharps) }
    beside += next.count { ($0.cut.key ?? $0.cut.sharps) != sharps }
}
ok(beside == 0 && without.isEmpty, "music in each key that is chosen, \(beside) times in another one; none for the signatures \(without)")
for style in Others.styles {
    let sample = book.tunes.compactMap { tune in tune.extracts.indices.first { tune.extracts[$0].bars.count >= 8 && style.suits(Style.counted(tune.extracts[$0].time)) }.map { (tune, $0) } }.prefix(40)
    if sample.isEmpty { fail("no tune in the metre of \(style.name)") }
    let bad = sample.filter { tune, extract in OthersExercise(band: tune, extract: extract, stage: 1, tempo: 90, turn: 0, style: style).map { $0.groove != style.id || $0.isSwung != style.isSwung } ?? true }.count
    ok(10 * bad <= sample.count, "the band plays \(style.kind.rawValue) where it is chosen, but for \(bad) of \(sample.count) tunes")
}

/// One exercise as the app makes it, from what the user chose.
func chosen(_ step: OthersStep, _ stage: Int, _ own: Others, turn: Int) -> (exercise: OthersExercise, piece: DuetPiece, cut: DuetPiece.Cut)? {
    for turn in turn..<turn + 6 {
        guard let (number, cut) = duets.choose(step, stage, level: 4, turn: turn, own, isSeen: { _ in false }) else { return nil }
        do {
            let (piece, music) = try duets.taken(number, cut, own)
            if let made = OthersExercise(step, stage, piece, cut, music, curves: duets.curves, turn: turn, tempo: 0.9) { return (made, piece, cut) }
        } catch { fail("\(duets.pieces[number].id): \(error)") }
    }
    return nil
}
// A piece, a song or a tune that was chosen comes in every step, and no other one.
var asked = 0, came = 0, missing: [String] = []
for piece in stride(from: 0, to: duets.pieces.count, by: max(1, duets.pieces.count / 40)).map({ duets.pieces[$0] }) {
    var own = Others()
    own.pieces = [piece.id]
    for step in OthersStep.allCases where step != .band && !(step == .changes && piece.changes.isEmpty) {
        asked += 1
        // Where eight bars are not there nothing can go wrong in the middle.
        guard let made = chosen(step, 1, own, turn: asked) else { if step != .trouble || piece.bars >= 8 { missing.append("\(step) \(piece.id)") }; continue }
        came += 1
        if made.piece.id != piece.id { fail("\(piece.id) was chosen, \(made.piece.id) came") }
    }
}
ok(20 * missing.count <= asked, "a chosen piece comes in \(came) of \(asked) steps; not in \(missing.prefix(5))")
var tuned = 0, untuned: [String] = []
for tune in stride(from: 0, to: book.tunes.count, by: 12).map({ book.tunes[$0] }) {
    var own = Others()
    own.tunes = [tune.id]
    guard let made = OthersExercise.band(1, own, of: book, tempo: 90, turn: tuned, isSeen: { _ in false }) else { untuned.append(tune.title); continue }
    tuned += 1
    if !made.mark.hasPrefix("w:\(tune.id):") { fail("\(tune.title) was chosen, \(made.title) came") }
}
ok(10 * untuned.count <= tuned, "the band plays a chosen tune \(tuned) times, not \(untuned.count): \(untuned.prefix(5))")
// In each key: the page has its signs, and all parts are moved by the same way.
var inOther = 0, crooked = 0, keyless: [Int] = []
for sharps in -7...7 {
    var own = Others()
    own.keys = [sharps]
    // One piece at a time, so that most of them have to be moved.
    for (at, piece) in stride(from: 3, to: duets.pieces.count, by: max(1, duets.pieces.count / 12)).map({ duets.pieces[$0] }).enumerated() {
        own.pieces = [piece.id]
        guard let made = chosen(.strict, 1, own, turn: at) else { continue }
        if made.exercise.sheet.sharps(at: 0) != sharps { fail("\(piece.id): \(made.exercise.sheet.sharps(at: 0)) signs in place of \(sharps)") }
        guard made.cut.key != nil else { continue }
        inOther += 1
        var plain = made.cut
        plain.key = nil
        guard let (_, music) = try? duets.taken(duets.pieces.firstIndex { $0.id == piece.id }!, plain), let before = OthersExercise(.strict, 1, piece, plain, music, curves: duets.curves, turn: at, tempo: 0.9) else { fail("\(piece.id): not there in its own key"); continue }
        let far = Set(zip(before.moments, made.exercise.moments).flatMap { zip($0.keys.sorted(), $1.keys.sorted()).map { $1 - $0 } } + zip(before.notes, made.exercise.notes).map { $1.key - $0.key })
        if far.count != 1 || before.notes.count != made.exercise.notes.count || abs(far.first!) > 12 { crooked += 1 }
    }
    if OthersExercise.band(1, { var band = Others(); band.keys = [sharps]; return band }(), of: book, tempo: 90, turn: sharps + 7, isSeen: { _ in false })?.sheet.sharps(at: 0) != sharps { keyless.append(sharps) }
}
ok(inOther > 100 && crooked == 0, "\(inOther) pieces moved into a chosen key, \(crooked) of them with a part that went another way")
ok(keyless.isEmpty, "the band plays in each chosen key, but for \(keyless)")
// As many bars as were chosen, or all that there are.
for bars in Others.lengths.dropFirst() {
    var own = Others(), wrong: [String] = [], made = 0, short = 0, long = 0
    own.bars = bars
    for turn in 0..<12 {
        for step in [OthersStep.strict, .goesOn, .balance, .free, .turns] {
            guard let one = chosen(step, 2, own, turn: turn * 7) else { fail("\(step) has nothing with \(bars) bars"); continue }
            made += 1
            if one.exercise.sheet.bars.count != min(bars, one.piece.bars) { wrong.append("\(step) \(one.exercise.mark): \(one.exercise.sheet.bars.count) of \(one.piece.bars)") }
        }
        if let band = OthersExercise.band(1, own, of: book, tempo: 90, turn: turn * 7, isSeen: { _ in false }) { if band.sheet.bars.count < bars { short += 1 } else { long += 1 }; if band.sheet.bars.count > bars { wrong.append("band \(band.mark)") } } else { fail("the band has nothing with \(bars) bars") }
    }
    ok(wrong.isEmpty, "\(Others.length(bars)): \(made) made, \(wrong.count) of another length \(wrong.prefix(3)); the band has them \(long) times, fewer \(short) times")
}
// The part that was chosen: with the tune the user has the singer's notes, and the app the piano's.
for part in Others.Part.allCases where part != .any {
    var own = Others(), steps = 0, other = 0
    own.part = part
    for step in OthersStep.allCases where step != .band {
        for stage in 1...3 {
            guard let made = chosen(step, stage, own, turn: stage) else { continue }
            steps += 1
            switch part {
            case .any: break
            case .upper: if made.piece.side != "upper" { other += 1 }
            case .lower: if made.piece.side != "lower" && made.piece.kind != "low" { other += 1 }
            case .tune: if made.exercise.partner != "the pianist" || !made.exercise.notes.contains(where: { $0.by == .piano }) || Double(made.exercise.moments.reduce(0) { $0 + $1.keys.count }) > 1.3 * Double(made.exercise.moments.count) { other += 1 }
            }
            all[step]?.append(made.exercise)
        }
    }
    // Before Others.duets has the pieces for four hands there is no upper part.
    let isThere = part == .tune || duets.pieces.contains { $0.side != nil }
    ok(other == 0 && (steps >= 20 || !isThere), "\(part.name): \(steps) of 27 stages, \(other) times another part")
}
var melodic = Others()
melodic.part = .tune
for stage in 1...3 {
    guard let made = OthersExercise.band(stage, melodic, of: book, tempo: 90, turn: 40 + stage, isSeen: { _ in false }) else { fail("no tune over the band in stage \(stage)"); continue }
    ok(made.moments.allSatisfy { $0.keys.count == 1 } && made.notes.contains { $0.by == .piano } && made.notes.contains { $0.by == .bass }, "the tune over the band's chords, bass and drums, stage \(stage): \(made.mark)")
    all[.band]?.append(made)
}
// At a tempo that the user sets every step keeps it, also the free ones and the band; slower than by itself is told.
var beside104: [String] = [], slows = 0, sets = 0
for step in OthersStep.allCases {
    for stage in 1...3 {
        for (turn, tempo) in [(1, 30.0), (4, 60), (9, 132), (14, 240)] {
            let share = [0.8, 0.9, 1][stage - 1]
            var own: OthersExercise?, usual: Double?
            if step == .band {
                (own, usual) = (OthersExercise.band(stage, Others(), of: book, tempo: 100 * share, turn: turn, at: tempo, isSeen: { _ in false }), 100 * share)
            } else if let (number, cut) = duets.choose(step, stage, level: 4, turn: turn, isSeen: { _ in false }), let music = try? duets.music(number) {
                own = OthersExercise(step, stage, duets.pieces[number], cut, music, curves: duets.curves, turn: turn, tempo: share, at: tempo)
                usual = OthersExercise(step, stage, duets.pieces[number], cut, music, curves: duets.curves, turn: turn, tempo: share)?.tempo
            }
            guard let own, let usual else { continue }
            sets += 1
            if own.isSlow { slows += 1 }
            // The beat in the middle of all by their length: where one of the two is free, or a change is written, it is only near.
            let paces = stride(from: 0, to: own.total, by: own.beat).map { (own.plan.time($0 + own.beat) - own.plan.time($0)) / (own.beat / 8 / tempo) }.sorted(), middle = paces[paces.count / 2]
            if own.tempo != tempo || abs(middle - 1) > ([.free: 0.2, .changes: 0.35, .turns: 0.15][step] ?? 0.01) { beside104.append("\(step):\(stage) \(own.mark) \(own.tempo) in place of \(tempo), a beat \(middle)") }
            if own.isSlow != (tempo < 0.95 * usual) { beside104.append("\(step):\(stage) \(own.mark): \(tempo) \(own.isSlow ? "" : "not ")slow against \(usual)") }
        }
    }
}
ok(beside104.isEmpty && sets >= 100, "a tempo that is set holds in \(sets) exercises, slower than by itself in \(slows); \(beside104.count) others: \(beside104.prefix(4))")
UserDefaults.standard.register(defaults: ["checkUp": false])
let folder = FileManager.default.temporaryDirectory.appending(path: "check-others-\(UUID().uuidString)")
@MainActor func learned(_ isSlow: (Int) -> Bool) -> (isKnown: Bool, steps: Int, level: Double) {
    let course = Course(.others, Settings(), folder.appending(path: UUID().uuidString))
    var day = 0
    course.today = { day }
    for number in 0..<80 {
        day = number
        course.played(others: "strict:1", mark: "x\(number)", level: course.duetLevel(.strict), isGood: true, notes: 1, together: 1, isSlow: isSlow(number))
    }
    return (course["strict:1"].stage == .known, course["strict:1"].steps, course.duetLevel(.strict))
}
MainActor.assumeIsolated {
    let slow = learned { _ in true }, quick = learned { _ in false }, late = learned { $0 < 40 }, start = Course(.others, Settings(), folder.appending(path: "new")).duetLevel(.strict)
    ok(!slow.isKnown && slow.steps > 0, "80 good ones at a slower tempo: not known, \(slow.steps) steps")
    ok(quick.isKnown && late.isKnown, "known at the tempo of the step, and then also after slower ones")
    ok(slow.level > start && slow.level == quick.level, "the music gets harder at any tempo: level \(start) to \(slow.level)")
}
// Who begins has the duets that were written for that.
let firsts = (0..<20).compactMap { duets.choose(.strict, 1, level: 1.5, turn: $0, isSeen: { _ in false }) }
ok(2 * firsts.count(where: { duets.pieces[$0.piece].begins == true }) > firsts.count, "the first steps have duets for beginners \(firsts.count(where: { duets.pieces[$0.piece].begins == true })) of \(firsts.count) times")

// The band's drums, in each metre and with each tune that it can play: those of its style, on each beat, silent at a stop, early with a chord that is early, and heard where the bars change hands.
var grooves: [String: Int] = [:], bands = 0, swinging = 0, even = 0, metres: [String: Int] = [:], bandless: [String: Int] = [:]
for tune in book.tunes where !tune.extracts.contains(where: { Style.hasDrums($0.time) }) { bandless[tune.extracts.map { "\($0.time[0])/\($0.time[1])" }.first ?? "", default: 0] += 1 }
ok(bandless.isEmpty, "tunes in a metre without drums: \(bandless)")
for tune in book.tunes {
    guard let extract = tune.extracts.indices.first(where: { tune.extracts[$0].bars.count >= 8 && Style.hasDrums(tune.extracts[$0].time) }) else { continue }
    let time = tune.extracts[extract].time
    var plain: OthersExercise?
    for stage in 1...3 {
        guard let own = OthersExercise(band: tune, extract: extract, stage: stage, tempo: 90, turn: bands) else { continue }
        bands += 1
        if stage == 1 { plain = own; grooves[own.groove, default: 0] += 1; metres["\(time[0])/\(time[1])", default: 0] += 1 }
        let whole = Int(own.lines[1].tick), beat = Int(own.beat)
        // A song that only swung styles have in their lists is swung, and has the drums of one of them, also where its score does not say so.
        let lists = Style.all.filter { $0.songs.contains(tune.title) }
        if stage == 1, time == [4, 4], !lists.isEmpty, lists.allSatisfy(\.isSwung), !own.isSwung || !lists.contains(where: { $0.id == own.groove }) { fail("drums \(own.mark): \(own.groove), not one of \(lists.map(\.id))") }
        let what = "drums \(stage) \(own.mark) \(own.groove)", ticks = Set(own.strokes.map(\.tick)), end = Int(own.total), bars = Array(stride(from: 0, to: end, by: whole))
        let stops = own.words.filter { $0.text == "stop" }.map(\.tick), turns = own.solos.flatMap { [Int($0.lowerBound), Int($0.upperBound)] }.filter { $0 < end }
        func has(_ key: Int, _ tick: Int) -> Bool { own.strokes.contains { $0.key == key && $0.tick == tick } }
        func isSilent(_ tick: Int) -> Bool { stops.contains { $0 < tick && tick < $0 + whole } }
        // In country only the bass drum has the beat that a chord has just come before.
        if stride(from: 0, to: end, by: beat).contains(where: { !isSilent($0) && !ticks.contains($0) && !(stage == 2 && has(36, $0 - 240)) }) { fail("\(what): a beat without a stroke") }
        if ticks.contains(where: { isSilent($0) || $0 < 0 || $0 >= end }) { fail("\(what): strokes at a stop or outside of the music") }
        if Set(own.strokes.map { [$0.tick, $0.key] }).count < own.strokes.count { fail("\(what): a stroke twice") }
        if stage == 2, stops.isEmpty || !stops.allSatisfy({ has(36, $0) }) { fail("\(what): no stroke with all at a stop") }
        if stage == 3, turns.isEmpty || !turns.allSatisfy({ has(38, $0 - beat) && has(45, $0 - 240) }) { fail("\(what): the change is not heard") }
        // A chord that the first stage has on the bar line, and the second half a beat before it.
        if stage == 2, let plain {
            let before = Set(plain.moments.map(\.tick)), after = Set(own.moments.map(\.tick)), early = bars.filter { before.contains(Double($0)) && !after.contains(Double($0)) && after.contains(Double($0 - 240)) }
            if early.isEmpty { fail("\(what): no chord comes early") }
            if !early.allSatisfy({ has(36, $0 - 240) && !has(36, $0) }) { fail("\(what): the bass drum does not come early") }
        }
        // Each beat is as long as the others; where it is swung its first half is longer.
        let spans = stride(from: 0.0, to: own.total, by: own.beat).map { (own.plan.time($0 + own.beat) - own.plan.time($0), (own.plan.time($0 + 240) - own.plan.time($0)) / own.pulse($0)) }
        if spans.contains(where: { abs($0.0 - own.beat / 8 / 90) > 1e-6 }) { fail("\(what): the beats are not equally long") }
        if !own.isSwung, spans.contains(where: { abs($0.1 - 240 / own.beat) > 1e-6 }) { fail("\(what): swung where it is not to be") }
        if own.isSwung { swinging += 1; if !spans.contains(where: { $0.1 > 0.6 }) { even += 1 } }
        // Without its notes a moment counts where there is a stroke, and only there.
        if bands % 20 == 0 {
            var bare = own
            bare.notes = []
            let shared = bare.moments.filter { ticks.contains(Int($0.tick)) }.count, one = play(bare, .listens)
            if one.result.hits == one.result.count, one.result.pairs != shared { fail("\(what): \(one.result.pairs) moments count, \(shared) have a stroke") }
        }
    }
}
print("metres: \(metres.sorted { $0.value > $1.value }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))")
print("drums: \(bands) made, \(swinging) swung; tunes by style: \(grooves.sorted { $0.value > $1.value }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))")
ok(grooves[""] == nil && grooves.count >= 8, "each tune has the drums of a style, \(grooves.count) of them")
ok(swinging > 0 && 20 * even <= swinging, "swung tunes have swung drums but for \(even), whose beats all have sixteenths")

// What is said of each player.
for step in OthersStep.allCases {
    let own = all[step] ?? [], isLed = [.leads].contains(step)
    func share(_ player: Player, _ stage: Int? = nil, spread: Double = 0.012, _ fits: (Played) -> Bool = { $0.result.isGood }) -> (Int, Int) {
        let some = own.filter { stage == nil || $0.stage == stage }
        return (some.filter { fits(play($0, player, spread: spread)) }.count, some.count)
    }
    let good = share(isLed ? .leads : .listens)
    ok(10 * good.0 >= 9 * good.1, "\(step.name): who plays with a spread of 12 ms is good \(good.0) of \(good.1) times")
    if 10 * good.0 < 9 * good.1 { for own in own { let one = play(own, isLed ? .leads : .listens); if !one.result.isGood { print("       ", own.stage, own.mark, one.result.text(own)) } } }
    if !isLed, step != .turns {
        let loose = share(.loose, 3), rushes = share(.rushes), drifts = share(.drifts)
        ok(4 * loose.0 <= loose.1, "\(step.name): a spread of 60 ms is good in the last stage \(loose.0) of \(loose.1) times")
        ok(10 * rushes.0 <= rushes.1, "\(step.name): 8% too fast is good \(rushes.0) of \(rushes.1) times")
        print("      \(step.name): 4% too fast is good \(drifts.0) of \(drifts.1) times")
    }
    let stops = share(isLed ? .stops : .stops)
    ok(20 * stops.0 <= stops.1, "\(step.name): who stops in the middle is good \(stops.0) of \(stops.1) times")
    if [.strict, .balance].contains(step) {
        let gone = share(.leavesOut) { $0.result.slips == 1 && $0.result.back == 1 || $0.result.slips == 0 }
        ok(gone.0 == gone.1, "\(step.name): a bar left out is one slip, and back \(gone.0) of \(gone.1) times")
        // What stands red in the player's own verdict.
        let red = share(.leavesOut) { one in
            let lines = one.run.exercise.lines, bar = lines[lines.count / 2].page
            return one.result.lost.isSubset(of: [bar]) && one.result.lost.isEmpty == (one.result.slips == 0)
        }
        ok(red.0 == red.1, "\(step.name): only the bar that was left out is red \(red.0) of \(red.1) times")
        let clean = share(.listens) { $0.result.lost.isEmpty }
        ok(clean.0 == clean.1, "\(step.name): no bar is red for who plays all of it \(clean.0) of \(clean.1) times")
    }
}

// The partner that follows, by the player and the stage.
for step in [OthersStep.leads, .turns] {
    for stage in 1...3 {
        let own = (all[step] ?? []).filter { $0.stage == stage }
        for (player, most) in [(Player.leads, 60.0), (.drifts, 70), (.rushes, 90), (.ignores, 60), (.waits, 90), (.skips, .infinity)] {
            let some = own.map { play($0, player, spread: 0.015) }, gaps = some.flatMap(\.gaps)
            ok(mean(gaps) <= most, "\(step.name) \(stage), the user \(player.rawValue): the partner is off by \(words(gaps))")
            if player == .skips { let after = some.flatMap(\.after).sorted(); ok(after.isEmpty || after[after.count / 2] < 100, "    found again from the bar after next on: \(words(after))") }
        }
    }
}
let ignores = (all[.leads] ?? []).filter { play($0, .ignores).result.isGood }.count
ok(ignores == 0, "\(OthersStep.leads.name): who does not do what the page asks is good \(ignores) times")

// Where things go wrong, one who plays the page on without listening is found out.
var deaf = 0
for own in all[.trouble] ?? [] {
    var run = OthersRun(own)
    run.begin(at: 100)
    _ = run.due(100, until: .infinity)
    for (tick, group) in Dictionary(grouping: own.sheet.sounding(tempo: 60, .plain).map { ((480 * $0.on).rounded(), $0.key) }, by: { $0.0 }).sorted(by: { $0.key < $1.key }) { group.forEach { run.press($0.1, 50, at: 100 + tick / 8 / own.tempo) } }
    if run.result(volume: 60, latest: 1000).isGood { deaf += 1 }
}
ok(deaf == 0, "who plays the page on when the singer jumps is good \(deaf) times")

// The page: the partner's staff above the two of the piano.
if let engraver = Engraver(fonts: URL(fileURLWithPath: "data")) {
    var drawn = 0, alone = 0, broken: [String: Int] = [:], some: [(OthersExercise, Engraving)] = []
    let pages = OthersStep.allCases.flatMap { (all[$0] ?? []).prefix(24) }
    for own in pages {
        guard let above = own.above else {
            do { _ = try own.sheet.engraved(engraver, tolerant: true); alone += 1 } catch { fail("\(own.mark): not drawn: \(error)") }
            continue
        }
        do {
            let page = try own.sheet.engraved(engraver, tolerant: true, above: above)
            drawn += 1
            if page.spots.count != page.piece.notes.count { fail("\(own.mark): \(page.spots.count) places for \(page.piece.notes.count) notes") }
            let theirs = page.spots.filter { $0.voice >= 100 && $0.pitch != nil }.count
            if theirs == 0 { fail("\(own.mark): nothing of the partner's on the page") }
            some.append((own, page))
        } catch { broken["\(error)", default: 0] += 1; do { _ = try own.sheet.engraved(engraver, tolerant: true) } catch { fail("\(own.mark): not drawn at all: \(error)") } }
    }
    print("pages: \(drawn) with the partner's staff, \(alone) that have none, \(broken.values.reduce(0, +)) only without it: \(broken)")
    ok(broken.values.reduce(0, +) * 20 <= max(1, drawn), "nineteen of twenty pages have the partner's staff")

    // A bar with 96 small notes in one of the parts goes over several lines, and each note of both parts stands there once, at its time.
    func music(_ small: Bool, _ staves: Int, key step: Int) -> Sheet {
        var out = Sheet()
        for bar in 0..<3 {
            let isFull = small && bar == 1, length = isFull ? Sheet.Length(type: 64, dots: 0, actual: 3, normal: 2) : Sheet.Length(type: 4, dots: 0, actual: 1, normal: 1)
            out.bars.append(Sheet.Bar(voices: (0..<staves).map { staff in
                let isMany = isFull && staff == 0, quarter = Sheet.Length(type: 4, dots: 0, actual: 1, normal: 1)
                return Sheet.Voice(staff: staff, events: (0..<(isMany ? 96 : 4)).map { Sheet.Event(pitches: [Sheet.Pitch(step: (staff == 0 ? step : step - 14) + $0 % 5)], length: isMany ? length : quarter) })
            }, time: bar == 0 ? Sheet.Time() : nil, sharps: bar == 0 ? 0 : nil))
        }
        return out
    }
    for (own, theirs, what) in [(music(false, 2, key: 35), music(true, 1, key: 37), "the partner's part"), (music(true, 2, key: 35), music(false, 1, key: 37), "the player's part")] {
        do {
            let page = try own.engraved(engraver, above: theirs), rows = page.lines.filter { $0 == 1..<2 }.count
            var there: [String: Int] = [:], late = 0
            for (spot, note) in zip(page.spots, page.piece.notes) where spot.pitch != nil {
                there["\(spot.bar) \(spot.voice) \(spot.event)", default: 0] += 1
                let voices = (spot.voice >= 100 ? theirs : own).bars[spot.bar].voices
                if note.start != 1920 * spot.bar + Sheet.starts(voices[spot.voice % 100].events, bar: 1920)[spot.event] { late += 1 }
            }
            let wanted = [own, theirs].flatMap(\.bars).flatMap(\.voices).reduce(0) { $0 + $1.events.count }
            ok(rows > 1 && there.count == wanted && there.values.allSatisfy { $0 == 1 } && late == 0 && page.unread.isEmpty, "a bar with 96 notes in \(what) goes over \(rows) lines; \(there.count) of \(wanted) notes there, \(late) at another time")
        } catch { fail("a bar with 96 notes in \(what): \(error)") }
    }
}
if let place = CommandLine.arguments.dropFirst().first {
    // To look at: the first lines of a page of each step.
    MainActor.assumeIsolated {
        for step in OthersStep.allCases {
            guard let own = all[step]?.last(where: { step == .band || $0.above != nil }) else { continue }
            guard let plate = try? Plate(own.sheet, above: own.above) else { print("no picture of \(step.name)"); continue }
            let renderer = ImageRenderer(content: VStack(alignment: .leading) {
                Text("\(step.name) \(own.stage): \(own.title)")
                ForEach(0..<min(2, plate.engraving.lines.count), id: \.self) { SheetLine(plate: plate, number: $0).frame(width: 1100) }
            }.padding().background(.white).foregroundStyle(.black))
            guard let image = renderer.cgImage, let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { print("no picture of \(step.name)"); continue }
            try? data.write(to: URL(fileURLWithPath: "\(place)/others-\(step.rawValue).png"))
        }
    }
    try? JSONSerialization.data(withJSONObject: ["bad": bad]).write(to: URL(fileURLWithPath: place + "/others.json"))
}
print(bad == 0 ? "check-others: all right" : "check-others: \(bad) BAD")
exit(bad == 0 ? 0 : 1)
