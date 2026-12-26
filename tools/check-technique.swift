// Checks Technique: the fingers against the usual tables, then exercises of every kind, each in one key after another:
// engraved with the keys that belong there, and played exactly, right all over.
//   swiftc -O -swift-version 5 -I ../Verovio/include -L ../Verovio/macosx -o check-technique check-technique.swift(as main.swift) player.swift
//   ../PianoTraining/{Technique,TechniqueNotation,Engraver,Passage,Expression,Bank,Music,ChordTypes,ChordOrder,Rhythm,Harmony,Voicing,Sheet,Lead}.swift; check-technique PART PARTS
// beside a folder `data`, see Engraver.swift.
import Foundation
import os

let log = Logger(OSLog.disabled)

@MainActor func fingers() {
    func scales(_ text: String) -> [String] { text.split(separator: " ").map(String.init) }
    // From the tonic up, in the order of the signatures from seven flats to seven sharps; "Scales, Chords, Arpeggios and Cadences" and ABRSM.
    let tables = [("major", 0, "1231234 2341231 2312341 3412312 3123412 4123123 1234123 1231234 1231234 1231234 1231234 1231234 1231234 2341231 2312341"),
                  ("major", 1, "1321432 4321321 3214321 3214321 3214321 3214321 1432132 1432132 1432132 1432132 1432132 1432132 1321432 4321321 3214321"),
                  ("harmonic", 0, "3412312 3123412 4123123 1234123 1231234 1231234 1231234 1231234 1231234 1231234 3412312 3412312 3412312 3123412 4123123"),
                  ("harmonic", 1, "3214321 2143213 2132143 1432132 1432132 1432132 1432132 1432132 1432132 1321432 4321321 3214321 3214321 2143213 2132143")]
    for (material, staff, table) in tables {
        let drill = Drill("\(material):run")!
        for (key, usual) in zip(drill.keys, scales(table)) {
            let own = Drill.cycle(drill.hands(in: key)[staff].prefix(7).map { $0[0].key }, left: staff == 1).map(String.init).joined()
            say(own == usual, "\(drill.name) in \(key.name), \(staff == 0 ? "right" : "left") hand: \(own)\(own == usual ? "" : ", usual \(usual)")")
        }
    }
    let arpeggios = [("M:run", 0, 7, "1231235321321"), ("M:run", 1, 7, "5421421241245"), ("M:run", 1, 9, "5321321231235"), ("M:run", 0, 5, "2124124214212"), ("M:run", 1, 5, "3213213123123"), ("m:run", 1, 26, "2142142412412")]
    for (group, staff, key, usual) in arpeggios {
        let drill = Drill(group)!, key = MusicKey(rawValue: key), own = drill.fingers(staff, drill.hands(in: key)[staff]).map { "\($0[0])" }.joined()
        say(own == usual, "\(drill.name) in \(key.name), \(staff == 0 ? "right" : "left") hand: \(own), usual \(usual)")
    }
    // No finger twice in a row.
    for material in Material.all {
        let drill = Drill("\(material.id):run")!
        for key in drill.keys { for staff in 0...1 {
            let line = drill.hands(in: key)[staff], own = drill.fingers(staff, line).map { $0[0] }
            let twice = zip(own, own.dropFirst()).contains { $0 == $1 }
            if twice { say(false, "\(drill.name) in \(key.name), \(staff == 0 ? "right" : "left") hand: the same finger twice \(own)") }
        } }
    }
}

@MainActor func check(_ part: Int, _ parts: Int) {
    let engraver = Engraver(fonts: Bundle.main.url(forResource: "data", withExtension: nil)!)!
    var bad: [String: [String]] = [:], count = 0, number = 0, slowest = 0.0, total = 0.0
    func expect(_ name: String, _ ok: Bool, _ what: String) { if !ok { bad[name, default: []].append(what) } }
    for material in Material.all { for form in Drill.forms(material) { for (hands, motion) in [(2, Drill.Motion.octave), (0, .octave), (1, .octave), (2, .third), (2, .sixth), (2, .contrary)] {
        for (octaves, figure) in [(1, 1), (2, 2), (2, 3), (2, 4), (4, 4), (3, 6), (4, 8)] {
            number += 1
            guard number % parts == part else { continue }
            let drill = Drill(material: material.id, form: form, hands: hands, motion: motion, octaves: octaves, start: number / 5 % 3, figure: figure, touch: Drill.Touch.allCases[number % 4], accent: number % 5 == 0 ? 3 : 0)
            let key = drill.keys[number / parts % 15], name = "\(drill.id) in \(key.name)", piece: Piece, began = ProcessInfo.processInfo.systemUptime
            do { piece = try drill.piece(in: key, engraver, fingers: Technique.Fingers.allCases[number % 3]) } catch { expect("engraved", false, "\(name) \(error)"); continue }
            let took = ProcessInfo.processInfo.systemUptime - began
            (slowest, total, count) = (max(slowest, took), total + took, count + 1)
            let lines = drill.hands(in: key), beat = Piece.quarter / figure
            for staff in 0...1 {
                let written = Dictionary(grouping: piece.notes.filter { $0.staff == staff && $0.key > 0 }, by: \.start).sorted { $0.key < $1.key }
                expect("the keys", written.map { $0.value.map(\.key).sorted() } == lines[staff].map { $0.map(\.key).sorted() }, "\(name) staff \(staff)")
                expect("the times", written.map(\.key) == lines[staff].indices.map { $0 * beat }, "\(name) staff \(staff)")
            }
            expect("on the keyboard", lines.joined().joined().allSatisfy { (21...108).contains($0.key) }, name)
            let passage = Passage(piece, Settings(), tempo: 60, hand: hands < 2 ? hands : nil, extract: (drill.id, "", 1))
            passage.schedule(start: 1000, tick: passage.pace)
            let staccato = Set(piece.notes.filter { $0.touch == .staccato }.map { [$0.key, $0.start] })
            perform(passage, score(passage).map { press in
                staccato.contains([press.key, Int(((press.on - 1000) / passage.tick).rounded())]) ? Press(key: press.key, on: press.on, off: (press.on + press.off) / 2) : press
            })
            expect("played exactly: 100 %", passage.score.points == Double(passage.score.count) && passage.score.count > 0 && passage.extras.isEmpty, "\(name) \(passage.score) \(passage.extras.count)")
            let even = passage.evenness()
            expect("played exactly: even", even.time.map { $0 < 2 } ?? true && even.hands.map { $0 < 2 } ?? true, "\(name) \(even)")
        }
    } } }
    say(bad.isEmpty, "\(count) exercises; \(Int(1000 * total / Double(max(1, count)))) ms each, the slowest \(Int(1000 * slowest)) ms")
    for (name, all) in bad.sorted(by: { $0.key < $1.key }) { say(false, "\(name): \(all.count), as \(all.prefix(4))") }
}

/// Played unevenly by known amounts, the numbers under the sheet music come out.
@MainActor func evenness() {
    let engraver = Engraver(fonts: Bundle.main.url(forResource: "data", withExtension: nil)!)!
    var drill = Drill("major:run")!; drill.octaves = 4; drill.figure = 4
    let passage = Passage(try! drill.piece(in: MusicKey(rawValue: 7), engraver), Settings(), tempo: 60, extract: ("", "", 1))
    passage.schedule(start: 1000, tick: passage.pace)
    // The left hand 20 ms after the right one, both 15 ms to and fro, every other note 10 louder.
    for (index, press) in score(passage).enumerated() {
        let beat = index / 2, left = index % 2 == 0, late = (left ? 0.02 : 0) + (beat % 2 == 0 ? 0.015 : -0.015)
        passage.advance(to: press.on + late)
        if let match = passage.match(press.key, at: press.on + late) { passage.press(match.due, late: match.late, velocity: beat % 2 == 0 ? 60 : 70) }
    }
    let even = passage.evenness()
    say(abs(even.time! - 21) < 2 && abs(even.hands! - 20) < 2 && abs(even.loudness! - 7) < 1, "15 ms to and fro, the hands 20 ms apart, 10 louder and softer: \(even)")
}

@MainActor func orders() {
    var own = Technique()
    own.materials = ["major", "dorian"]; own.forms = [.run, .solid]; own.times = 2
    say(own.list.count == 2 * 2 * 15 * 2, "two scales, two forms, 15 keys, twice each: \(own.list.count)")
    own.keys = [MusicKey(rawValue: 7), MusicKey(rawValue: 22)]
    say(own.list.count == 8 && Set(own.list.map { $0.drill.title(in: $0.key).prefix(2) }) == ["C ", "A "], "C and Am alone: \(own.list.map { $0.drill.title(in: $0.key) })")
    say(Technique().items.count == Set(Technique().items).count, "\(Technique().items.count) items of the automatic mode, none twice")
    for material in Material.all {
        let drill = Drill("\(material.id):run")!
        say(Technique.Order.allCases.allSatisfy { Set($0.sorted(drill.keys, material)).count == 15 } && drill.keys(for: MusicKey.major.union(MusicKey.minor)).count == 15, "\(drill.name): every order has all 15 signatures: \(Technique.Order.fourths.sorted(drill.keys, material).map { drill.title(in: $0).components(separatedBy: " ")[0] })")
    }
    say(Drill("dorian:run")!.keys(for: [MusicKey(rawValue: 25)]).map { Drill("dorian:run")!.title(in: $0) + " \($0.sharps)" } == ["F♯ Dorian scale 4"], "F♯m chosen: F♯ Dorian with four sharps")
}

MainActor.assumeIsolated {
    let part = Int(CommandLine.arguments[1])!, parts = Int(CommandLine.arguments[2])!
    if part == 0 { fingers(); evenness(); orders() }
    check(part, parts)
}
