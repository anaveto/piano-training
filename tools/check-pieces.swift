// Checks changes to a sheet, writing by hand and in time, playing in free tempo, the store of pieces and the course of passages.
//   check-pieces FOLDER [FILE...]     FOLDER: empty; FILE: MusicXML, of which "read-" ones came from pictures. Needs Verovio's data beside it.
import Foundation
import os

let log = Logger(subsystem: "check", category: "check")
// Without check-ups (tools/check-skills.swift has them).
UserDefaults.standard.register(defaults: ["checkUp": false])
var failed = 0
func check(_ right: Bool, _ what: String) {
    if !right { failed += 1 }
    print(right ? "ok  " : "BAD ", what)
}

func keys(_ sheet: Sheet) -> [[Int]] {
    var out: [[Int]] = [], begun = 0
    for bar in sheet.bars.indices {
        let whole = sheet.ticks(of: bar)
        for voice in sheet.bars[bar].voices {
            let starts = Sheet.starts(voice.events, bar: whole)
            for (index, event) in voice.events.enumerated() { for pitch in event.pitches { out.append([begun + starts[index], pitch.key, starts[index + 1] - starts[index]]) } }
        }
        begun += whole
    }
    return out.sorted { $0.lexicographicallyPrecedes($1) }
}

@MainActor func go() throws {
    let folder = URL(fileURLWithPath: CommandLine.arguments[1]), files = CommandLine.arguments.dropFirst(2).map { URL(fileURLWithPath: $0) }
    let engraver = Engraver(fonts: URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().appending(path: "data"))!
    typealias Spot = Sheet.Spot
    func empty(_ time: Sheet.Time = .init(), sharps: Int = 0) -> Sheet {
        var sheet = Sheet()
        sheet.bars = [Sheet.Bar(clefs: [.treble, .bass], time: time, sharps: sharps)]
        return sheet
    }

    // Writing on with the keys.
    var sheet = empty(sharps: 2), at = Spot(bar: 0, voice: 0, event: 0, pitch: nil)
    func write(_ keys: [Int], _ length: Sheet.Length) { at = sheet.write(keys.map { Sheet.Pitch(key: $0, sharps: sheet.sharps(at: at.bar)) }, length, at: at) }
    for key in [62, 64, 66, 67] { write([key], .init(type: 8)) }
    write([69, 74], .init(type: 2))
    write([71], .init(type: 1))
    check(keys(sheet).map { [$0[0], $0[1]] } == [[0, 62], [240, 64], [480, 66], [720, 67], [960, 69], [960, 74], [1920, 71]], "writes on, one bar after the other")
    check(sheet.bars[0].voices[0].events[2].pitches == [Sheet.Pitch(step: 31, alter: 1)], "F♯ in D major is written so")
    check(sheet.bars.indices.allSatisfy { sheet.excess($0) == 0 }, "every bar is full")
    sheet = empty(); at = Spot(bar: 0, voice: 1, event: 0, pitch: nil)
    for key in [48, 52, 55] { write([key], .init(type: 8, actual: 3, normal: 2)) }
    write([60], .init(type: 4, dots: 1))
    write([59], .init(type: 1))
    check(sheet.excess(0) == 0 && sheet.excess(1) == 0 && sheet.bars.count == 2, "triplets, and a whole note tied over the bar line")
    let long = keys(sheet).filter { $0[1] == 59 }
    check(long.map { $0[2] }.reduce(0, +) == 1920, "the tied note keeps its length: \(long)")
    let drawn = try sheet.engraved(engraver).piece
    check(drawn.notes.filter { $0.key == 59 && $0.end > $0.start }.count == 1, "it is one key held")
    write([], .init(type: 4))
    check(sheet.bars.count == 2 && sheet.excess(1) == 0, "a rest is written on")

    // Changes to one note.
    sheet = empty(sharps: 1); at = Spot(bar: 0, voice: 0, event: 0, pitch: nil)
    for key in [64, 65, 67, 69] { write([key], .init(type: 4)) }
    let second = Spot(bar: 0, voice: 0, event: 1, pitch: 0)
    sheet.move(second, steps: 1); check(sheet.event(second)!.pitches[0].key == 67, "a step up in G major from F: G")
    sheet.move(second, steps: -1); check(sheet.event(second)!.pitches[0].key == 66, "a step down again: F♯, as the signature says")
    sheet.changePitches(second) { $0.alter = 0 }; check(sheet.event(second)!.pitches[0].key == 65, "natural")
    sheet.move(second, steps: 7); check(sheet.event(second)!.pitches[0].key == 77, "an octave up")
    sheet.set(second, keys: [72, 76, 79]); check(sheet.event(second)!.pitches.map(\.key) == [72, 76, 79], "the keys pressed in its place")
    sheet.delete(Spot(bar: 0, voice: 0, event: 1, pitch: 1)); check(sheet.event(second)!.pitches.map(\.key) == [72, 79], "one note of a chord deleted")
    let more = sheet.insert(after: second); check(sheet.excess(0) == 480 && more.event == 2, "a note too many: the bar is a quarter too long")
    check((try? sheet.fitted.engraved(engraver)) != nil, "a bar that is too long can be shown")
    sheet.delete(more); check(sheet.excess(0) == 0, "and is right again without it")
    for event in 0..<3 { sheet.change(Spot(bar: 0, voice: 0, event: event, pitch: nil)) { $0.length = .init(type: 8) } }
    sheet.triplet(Spot(bar: 0, voice: 0, event: 0, pitch: nil)); check(sheet.bars[0].voices[0].events.prefix(3).allSatisfy { $0.length.isTuplet } && sheet.excess(0) == -960, "three eighths become a triplet")
    sheet.triplet(Spot(bar: 0, voice: 0, event: 2, pitch: nil)); check(!sheet.bars[0].voices[0].events.contains { $0.length.isTuplet }, "and plain again from its last note")
    sheet.insertBar(after: 0); sheet.setSharps(-3, at: 1); sheet.setTime(.init(beats: 3, unit: 4), at: 1); sheet.insertBar(after: 1); sheet.deleteBar(1)
    check(sheet.sharps(at: 1) == -3 && sheet.time(at: 1).beats == 3, "key and metre stay when their bar is deleted")

    // Another voice, which has only a rest at first: the editor shows it, all other pages leave it out.
    var two = empty(); two.bars[0].voices[0].events = (0..<4).map { .init(pitches: [.init(step: 35 + $0, alter: 0)], length: .init(type: 4)) }
    two.bars[0].voices.append(.init(staff: 0, events: [.init(length: .init(type: 0))]))
    let shown = try two.engraved(engraver, empty: true), plain = try two.engraved(engraver)
    check(shown.spots.contains { $0.voice == two.bars[0].voices.count - 1 } && !plain.spots.contains { $0.voice == two.bars[0].voices.count - 1 }, "a new voice shows its rest in the editor: \(shown.spots.count) signs, elsewhere \(plain.spots.count)")

    // Playing in time: what is written down is what was meant.
    for file in files where !file.lastPathComponent.hasPrefix("read-") {
        guard var own = try? Sheet(file: Data(contentsOf: file)) else { continue }
        own = own.excerpt(0..<min(8, own.bars.count))
        guard own.time(at: 0) == Sheet.Time(), own.bars.allSatisfy({ $0.time == nil || $0.time == Sheet.Time() }), own.bars.allSatisfy({ $0.ticks == nil }) else { continue }
        let tempo = 80, tick = 1 / (8 * Double(tempo)), sounding = own.sounding(tempo: tempo)
        // 15 ms off here and there, and each key let go a little early.
        let played = sounding.map { Sheet.Played(key: $0.key, on: ($0.on + .random(in: -0.015...0.015)) / tick, off: ($0.on + ($0.off - $0.on) * 0.92) / tick) }
        var new = empty(sharps: own.sharps(at: 0))
        new.write(played: played, from: 0)
        func onsets(_ sheet: Sheet) -> Set<[Int]> { Set(sheet.sounding(tempo: tempo).map { [Int((($0.on / tick) / 20).rounded()), $0.key] }) }
        let a = onsets(own), b = onsets(new)
        print("     \(file.lastPathComponent): \(a.intersection(b).count) of \(a.count) notes at their time, \(b.subtracting(a).count) others; \(new.bars.indices.filter { new.excess($0) != 0 }.count) bars that do not fit; engraved: \((try? new.engraved(engraver)) != nil)")
        if new.bars.indices.contains(where: { new.excess($0) != 0 }) || (try? new.engraved(engraver)) == nil { failed += 1 }
    }

    // Pictures: bars that did not fit, before and after the triplets were found.
    for file in files where file.lastPathComponent.hasPrefix("read-") {
        var own = try Sheet(file: Data(contentsOf: file))
        let before = own.bars.indices.filter { own.excess($0) != 0 }
        own.repairRhythm()
        let after = own.bars.indices.filter { own.excess($0) != 0 }
        for bar in after {
            print("       bar \(bar + 1), \(own.excess(bar)) of \(own.ticks(of: bar)) too much:", own.bars[bar].voices.map { voice in "[\(voice.staff)] " + voice.events.map { $0.gap.map { "gap\($0)" } ?? "\($0.length.type)\($0.length.dots > 0 ? "." : "")\($0.length.isTuplet ? "t" : "")\($0.pitches.isEmpty ? "r" : "x\($0.pitches.count)")\($0.isGrace ? "g" : "")" }.joined(separator: " ") }.joined(separator: " | "))
        }
        print("     \(file.lastPathComponent): \(own.bars.count) bars; do not fit: \(before.map { $0 + 1 }), after the repair \(after.map { $0 + 1 }), repaired \(own.bars.indices.filter { own.bars[$0].isRepaired }.map { $0 + 1 }); places in the picture \(own.bars.flatMap { $0.voices.flatMap { $0.events } }.filter { $0.spot != nil }.count)")
        check((try? own.fitted.engraved(engraver, tolerant: true)) != nil, "it is engraved")
    }

    // Free tempo.
    sheet = empty(); at = Spot(bar: 0, voice: 0, event: 0, pitch: nil)
    for key in [60, 62, 64, 65, 67, 69, 71, 72, 74, 76, 77, 79] { write([key], .init(type: 4)) }
    sheet.bars[1].voices[1].events = [Sheet.Event(pitches: [Sheet.Pitch(key: 48, sharps: 0), Sheet.Pitch(key: 52, sharps: 0)], length: .init(type: 1))]
    while sheet.bars.last == Sheet.Bar() { sheet.bars.removeLast() }
    let piece = try sheet.engraved(engraver).piece
    func play(_ keys: [Int], slow: Int? = nil) -> Passage {
        let passage = Passage(piece, Settings(), tempo: 60, extract: ("x", "Pieces", 0))
        passage.free()
        var now = 100.0
        for (index, key) in keys.enumerated() {
            // The left hand's chord comes with the right hand's note.
            now += index == slow ? 3 : [48, 52].contains(key) || index > 0 && [48, 52].contains(keys[index - 1]) ? 0.02 : 0.5
            passage.follow(key, at: now, velocity: 60)
        }
        return passage
    }
    let right = [60, 62, 64, 65, 48, 52, 67, 69, 71, 72, 74, 76, 77, 79]
    var passage = play(right)
    check(passage.waiting == nil && passage.score.points == 14 && passage.extras.isEmpty, "free tempo: all right, at the end; \(passage.ownTempo ?? 0) quarters a minute")
    passage = play([60, 62, 63, 64, 65, 67, 52, 48, 69, 71, 72, 74, 76, 77, 79])
    check(passage.waiting == nil && passage.score.points == 14 && passage.extras.count == 1, "one wrong key: the music waits for the right one")
    passage = play([60, 62, 65, 67, 48, 52, 69, 71, 72, 74, 76, 77, 79])
    check(passage.waiting == nil && passage.marks.filter { $0 == .wrong }.count == 1 && passage.extras.isEmpty, "one left out: red, and the music goes on after two right ones")
    passage = play(right, slow: 10)
    check(passage.hesitations(sheet.begins) == [false, false, true], "a hesitation in the third bar: \(passage.hesitations(sheet.begins))")
    check(play([60, 62, 60, 61, 64]).shares(sheet.begins).map { $0 ?? -1 } == [0.6, -1, -1], "the share of a bar, and none for those not reached: \(play([60, 62, 60, 61, 64]).shares(sheet.begins))")

    // The store.
    Pieces.shared = Pieces(folder.appending(path: "pieces"))
    let id = Pieces.newID()
    Pieces.shared.save(Work(id: id, sheet: sheet, source: .hand))
    let excerpt = Pieces.shared.add(0..<2, of: id)!
    Pieces.shared.flush()
    check(Pieces(folder.appending(path: "pieces")).all == Pieces.shared.all, "a piece is read back as it was saved")
    let items = Pieces.shared.items
    check(items.count == 17 && Set(items.compactMap { Pieces.shared.find($0)?.key?.sharps }) == Set(-7...7) && Array(items.prefix(2)) == ["\(excerpt.id):7", "\(excerpt.id):heart"], "all 15 keys, its own first, then by heart, at last within the piece: \(items.compactMap { Pieces.shared.find($0)?.key?.name })")
    for item in items {
        let own = try Pieces.shared.sheet(item), high = keys(own).map { $0[1] }
        check((try? own.engraved(engraver)) != nil && (item.hasSuffix("in") || abs(high[0] - 60) <= 7), "\(Pieces.shared.name(item)!), \(own.bars.count) bars")
    }
    // Its theme in both hands.
    for apart in [1, 2] {
        let both = Pieces.shared.add(0..<2, of: id, apart: apart)!, own = Pieces.shared[id]!
        let all = Pieces.shared.items(of: both, own), theme = keys(sheet.excerpt(0..<2)).reduce(into: [Int: Int]()) { $0[$1[0]] = max($0[$1[0]] ?? 0, $1[1]) }
        var ok = all.count == 16 && both.id != excerpt.id
        for item in all {
            let passage = try Pieces.shared.sheet(item), voices = (0...1).map { staff in passage.bars.flatMap { bar in bar.voices.filter { $0.staff == staff }.flatMap { $0.events.map { $0.pitches.map(\.key) } } } }
            ok = ok && voices[1] == voices[0].map { $0.map { $0 - 12 * apart } } && voices[0].allSatisfy { $0.count < 2 } && (try? passage.engraved(engraver)) != nil
            if item == all[0] { ok = ok && keys(passage).filter { theme[$0[0]] == $0[1] }.count >= min(4, theme.count) }
        }
        check(ok, Pieces.shared.name(all[0])! + ", in 15 keys")
        var piece = own
        piece.excerpts.removeAll { $0.id == both.id }
        Pieces.shared.save(piece)
    }
    for rhythm in Sheet.Rhythm.allCases {
        var runs = empty(); at = Spot(bar: 0, voice: 0, event: 0, pitch: nil); sheet = runs
        for key in [60, 62, 64, 65, 67, 69, 71, 72] { write([key], .init(type: 8)) }
        runs = sheet
        runs.play(rhythm)
        check(runs != sheet && runs.excess(0) == 0 && (try? runs.engraved(engraver)) != nil, "the rhythm “\(rhythm.rawValue)”: \(Sheet.starts(runs.bars[0].voices[0].events, bar: 1920))")
    }

    // Weeks of practice: the tempo and the keys.
    let course = Course(.passages, Settings(), folder.appending(path: "course"))
    var day = 0, skill = 0.45, hearts: [Double] = [], early = false, shares: [Double] = [], hands: [Int?] = []
    course.today = { day }
    course.steer(0.8...0.9)
    for _ in 0..<40 {
        for _ in 0..<14 {
            let item = course.next(), own = Pieces.shared.find(item)!, hand = own.key == nil ? nil : course.hand(passage: item, of: excerpt.id)
            if item.hasSuffix(":heart") {
                // It begins when the passage is known, and hides more from step to step.
                if hearts.isEmpty { early = course["\(excerpt.id):7"].stage != .known }
                hearts.append(course.hidden(item))
                let before = course.pace(of: excerpt.id)
                course.played(passage: item, of: excerpt.id, share: 0.86, staves: [0.86, 0.86], hand: nil)
                if course.pace(of: excerpt.id) != before { early = true }
                continue
            }
            // Half as good in a key not met yet, and better with each time.
            let tempo = course.pace(of: excerpt.id), new = course[item].shown ? 1 : 0.92
            let share = min(1, max(0.2, 0.85 - 1.2 * (tempo / (skill * new * (hand == nil ? 1 : 1.2)) - 1) + .random(in: -0.04...0.04)))
            skill = min(1.2, skill * 1.003)
            hands.append(hand); if hand == nil { shares.append(share) }
            course.played(passage: item, of: excerpt.id, share: share, staves: [share, share], hand: hand)
        }
        if [0, 2, 6, 13, 27, 39].contains(day) { print("     day \(day + 1): \(Int(course.pace(of: excerpt.id) * 100)) % of the tempo, known \(course.items(.known).count) of \(course.path.count), last ones right \(shares.suffix(14).map { Int($0 * 100) })") }
        day += 1
    }
    check(hands.prefix(2) == [0, 1] || hands.prefix(6).contains(0) && hands.prefix(9).contains(1), "each hand alone first: \(hands.prefix(6).map { $0 ?? 2 })")
    check(!early && hearts.first! < 0.5 && hearts.last == 1 && hearts == hearts.sorted(), "by heart after its own key, with a tempo of its own, hidden: \(hearts.prefix(8).map { Int($0 * 100) }) %")
    check(course.items(.known).count == 17, "all keys known in the end: \(course.items(.known).count)")
    let band = shares.dropFirst(20).filter { (0.75...0.95).contains($0) }.count
    print("     right on average \(Int(100 * shares.reduce(0, +) / Double(shares.count))) %, \(100 * band / max(1, shares.count - 20)) % of the exercises between 75 and 95 %")

    // Switched off, and chosen again; deleted, and another one made.
    var own = Pieces.shared[id]!; own.excerpts[0].isOn = false; Pieces.shared.save(own)
    check(Pieces.shared.items.isEmpty && Pieces.shared.add(0..<2, of: id)?.id == excerpt.id && Pieces.shared.items.count == 17, "a passage that was off is on when it is chosen again")
    own = Pieces.shared[id]!; own.excerpts = []; Pieces.shared.save(own); course.forget(passages: [excerpt.id + ":"])
    let other = Pieces.shared.add(1..<3, of: id)!; course.adopt(Settings())
    check(other.id == excerpt.id && course.items(.known).isEmpty && course.pace(of: other.id) < 1, "a new passage does not take the progress of a deleted one: known \(course.items(.known).count)")

    // What makes passages hard, by the files' names.
    for file in files where !file.lastPathComponent.hasPrefix("read-") {
        guard let own = try? Sheet(file: Data(contentsOf: file)) else { continue }
        var found: [String: Int] = [:]
        for first in stride(from: 0, to: own.bars.count, by: 4) { for find in own.finds(first..<min(first + 4, own.bars.count)) { found[find.name, default: 0] += 1 } }
        print("     \(own.title) (\(own.bars.count) bars): \(found.sorted { $0.value > $1.value }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))")
    }
    print(failed == 0 ? "all right" : "\(failed) BAD")
    exit(failed == 0 ? 0 : 1)
}

try MainActor.assumeIsolated { try go() }
