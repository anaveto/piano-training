// Chords that were played once, in every key and position, and the left hand of a bar under other chords.
// FOLDER is empty.
//   tools/session/build.sh OUT tools/check-own.swift
import Foundation
var failed = 0
@MainActor func say(_ ok: Bool, _ text: String) { print("\(ok ? "ok  " : "BAD ") \(text)"); if !ok { failed += 1 } }

@MainActor func played(_ chords: [[Int]], every seconds: Double = 1.5) -> OwnChords {
    var own = OwnChords()
    for (number, keys) in chords.enumerated() {
        let at = Double(number) * seconds
        for (index, key) in keys.enumerated() { own.key(key, true, at + 0.02 * Double(index)) }
        for key in keys { own.key(key, false, at + 0.8 * seconds) }
    }
    return own
}

@MainActor func chords() throws {
    let engraver = Engraver(fonts: Bundle.main.url(forResource: "data", withExtension: nil)!)!
    let two = played([[38, 53, 57, 60, 64], [43, 53, 59, 62, 64], [36, 52, 55, 59, 62]])
    say(two.chords.map(\.keys) == [[38, 53, 57, 60, 64], [43, 53, 59, 62, 64], [36, 52, 55, 59, 62]], "three chords: \(two.names), \(two.key.name), \(two.tempo) quarter notes a minute")
    say(two.key.name == "C" && two.tempo == 80, "in C, two to a bar as fast as they were played")
    for (chords, names, key) in [([[60, 64, 67], [57, 60, 65], [59, 62, 67], [60, 64, 67]], ["C", "F/A", "G/B", "C"], "C"), ([[63, 66, 70], [59, 63, 66], [61, 65, 68], [63, 66, 70]], ["E♭m", "C♭", "D♭", "E♭m"], "E♭m"),
                                 ([[45, 60, 64], [40, 56, 59, 62], [45, 60, 64]], ["Am", "E7", "Am"], "Am"), ([[50, 66, 69, 73], [55, 66, 71, 74]], ["Dmaj7", "Gmaj7"], "D")] {
        let own = played(chords)
        say(own.names == names && own.key.name == key, "\(own.names) in \(own.key.name)")
    }
    // One key alone, and legato: the next chord begins when a key of the last one was let go.
    var slurred = OwnChords()
    for (key, down) in [(70, true), (70, false), (60, true), (64, true), (67, true), (60, false), (62, true), (64, false), (67, false), (65, true), (69, true)] { slurred.key(key, down, 0) }
    say(slurred.chords.map(\.keys) == [[60, 64, 67], [62, 65, 69]], "slurred, after a single key: \(slurred.chords.map(\.keys))")
    slurred.removeLast()
    say(slurred.chords.count == 1, "the last one taken back")
    let sheet = two.sheet(every: true), count = sheet.bars.count
    say(two.positions == 4 && count == 8, "\(two.positions) positions of the upper hand, \(count) bars")
    let tops = stride(from: 0, to: count, by: 2).map { bar in sheet.bars[bar].voices[0].events[0].pitches.map(\.key) }
    say(Set(tops.map { Set($0.map { $0 % 12 }) }).count == 1 && Set(tops.map { $0.max()! % 12 }).count == 4, "each note on top once: \(tops)")
    for sharps in -7...7 { _ = try sheet.transposed(to: sharps).engraved(engraver) }
    say(true, "drawn in 15 keys")
    let work = two.work(every: true)
    say(work.excerpts.map(\.bars) == [0..<2, 2..<4, 4..<6, 6..<8], "passages: \(work.excerpts.map(work.name))")
}

@MainActor func accompaniments() throws {
    let engraver = Engraver(fonts: Bundle.main.url(forResource: "data", withExtension: nil)!)!
    func piece(_ keys: [Int], _ type: Int, sharps: Int = 0, dots: Int = 0) -> Sheet {
        var sheet = Sheet()
        sheet.title = "Test"
        let events = keys.map { Sheet.Event(pitches: [Sheet.Pitch(key: $0, sharps: sharps)], length: Sheet.Length(type: type, dots: dots)) }
        sheet.bars = [Sheet.Bar(voices: [Sheet.Voice(staff: 0, events: [Sheet.Event(length: Sheet.Length(type: 0))]), Sheet.Voice(staff: 1, events: events)], time: Sheet.Time(beats: keys.count * 16 / type / 4), sharps: sharps)]
        return sheet
    }
    let alberti = Accompaniment(piece([48, 55, 52, 55, 48, 55, 52, 55], 8), bar: 0, id: "a")!
    say(alberti.strokes.map(\.steps) == [[0], [4], [2], [4], [0], [4], [2], [4]], "Alberti bass by its places in the chord: \(alberti.strokes.map(\.steps))")
    let tenth = Accompaniment(piece([43, 50, 59, 50], 4), bar: 0, id: "b")!
    say(tenth.strokes.map(\.steps) == [[0], [4], [9], [4]], "root, fifth, tenth: \(tenth.strokes.map(\.steps))")
    say(Accompaniment(piece([48, 49, 50, 51], 4), bar: 0, id: "c") == nil, "a chromatic run is none")
    let turned = Accompaniment(piece([52, 55, 60, 55], 4), bar: 0, id: "d")!
    say(turned.strokes.map(\.steps) == [[2], [4], [7], [4]], "from the third up: \(turned.strokes.map(\.steps))")
    // Under every progression in every key: the notes are those of the chord.
    var count = 0, strange: [String] = [], low = 127, high = 0
    for progression in Progression.all { for key in progression.keys { for own in [alberti, tenth, turned] {
        guard let exercise = HarmonyExercise(progression, .close, in: key, tempo: 60, rounds: 1, own: own) else { strange.append("\(progression.id) not made"); continue }
        count += 1
        if exercise.sheet.bars.contains(where: { bar in bar.voices.contains { abs($0.events.reduce(0) { $0 + $1.length.ticks } - 1920) > 2 && $0.events.first?.length.type != 0 } }) { strange.append("\(progression.id) in \(key.name): a bar that is not full") }
        var tick = 0
        for (place, (at, name, _, _)) in exercise.symbols.enumerated() {
            let end = place + 1 < exercise.symbols.count ? exercise.symbols[place + 1].tick : exercise.sheet.bars.count * 1920
            let chord = place < progression.chords.count ? progression.chords[place] : nil
            guard let chord else { continue }
            let notes = Set(Voicing.tones(chord, in: key).map { ((Sheet.Pitch(step: $0.letter, alter: $0.alter).key % 12) + 12) % 12 })
            tick = at
            while tick < end {
                let bar = tick / 1920, voice = exercise.sheet.bars[bar].voices[1]
                var now = 0
                for event in voice.events {
                    if bar * 1920 + now >= at, bar * 1920 + now < end { for pitch in event.pitches { (low, high) = (min(low, pitch.key), max(high, pitch.key)); if !notes.contains(pitch.key % 12), own != tenth || chord.type.intervals.count > 2 { strange.append("\(name) in \(key.name): \(pitch.key)") } } }
                    now += Int(event.length.ticks.rounded())
                }
                tick = (bar + 1) * 1920
            }
        }
        if count % 97 == 0 { _ = try exercise.sheet.engraved(engraver) }
    } } }
    say(strange.isEmpty, "\(count) progressions with an own accompaniment, from \(low) to \(high)\(strange.isEmpty ? "" : ": \(strange.count) wrong, \(strange.prefix(5))")")
    let data = try JSONEncoder().encode(alberti)
    say(try JSONDecoder().decode(Accompaniment.self, from: data) == alberti, "kept: \(data.count) bytes")
}

MainActor.assumeIsolated { try! chords(); try! accompaniments(); print(failed == 0 ? "all checks passed" : "\(failed) checks failed") }
