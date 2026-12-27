// Plays extracts to the judge with each of the reading options: swing, another key than written, the other hand by the app; and what is said
// of the dynamics, the melody and the pedal, of music that is played as it is written and of music that is not.
//   swiftc -O -swift-version 5 -I ../Verovio/include -L ../Verovio/macosx -o check-options check-options.swift(as main.swift) player.swift
//     ../PianoTraining/{Bank,Library,Fit,Music,Evenness,Push,Kept,Day,Shade,ChordTypes,ChordOrder,Technique,Leaps,FirstSteps,TechniqueForms,TechniqueNotation,Rhythm,RhythmPieces,RhythmOrder,Harmony,Voicing,Quiz,Theory,TheoryOrder,KeyOrder,Examples,Harmonising,Solo,Sheet,SheetNotation,SheetEdit,SheetRepair,Engraver,Lead,Passage,Expression,RhythmWriter,Course,Placement,SkillMap,Statistics,NoteLog,Pieces}.swift; check-options FILE.scores... PART PARTS; beside it a folder `data`, see Engraver.swift
import Foundation
import os

let log = Logger(OSLog.disabled)

@MainActor func signs() {
    typealias Sign = Piece.Sign
    func level(_ level: Double, _ at: Int) -> Sign { Sign(kind: .level(level), staff: 0, start: at, end: at) }
    let bar = 1920
    // p, a crescendo of a bar, f.
    let music = [level(2, 0), Sign(kind: .louder, staff: 0, start: bar, end: 2 * bar), level(5, 2 * bar)]
    say(Expression.stretches(music, 3 * bar) == [.init(start: 0, end: bar, from: 2, to: 2), .init(start: bar, end: 2 * bar, from: 2, to: 5), .init(start: 2 * bar, end: 3 * bar, from: 5, to: 5)], "p < f in stretches")
    func strokes(_ velocity: (Int) -> Double) -> [Expression.Stroke] { (0..<24).map { .init(tick: $0 * 240, key: 60 + $0 % 5, staff: 0, velocity: Int(velocity($0 * 240))) } }
    let right = strokes { $0 < bar ? 44 : $0 < 2 * bar ? 44 + 38 * Double($0 - bar) / Double(bar) : 82 }
    var result = Expression.dynamics(music, right, ticks: 3 * bar, touch: 0)
    say(result.right == 2 && result.count == 2, "p < f as written: \(result.text)")
    result = Expression.dynamics(music, strokes { _ in 60 }, ticks: 3 * bar, touch: 0)
    say(result.count == 2 && result.right <= 1, "all the same: \(result.text)")
    result = Expression.dynamics(music, right.map { .init(tick: $0.tick, key: $0.key, staff: 0, velocity: $0.velocity + 25) }, ticks: 3 * bar, touch: 25)
    say(result.right == 2, "all harder, on a keyboard where that is usual: \(result.text)")
    let touch = Expression.touch(music, right.map { .init(tick: $0.tick, key: $0.key, staff: 0, velocity: $0.velocity + 25) }, ticks: 3 * bar) ?? 0
    say(abs(touch - 25) < 1, "how much harder: \(touch)")
    for value in stride(from: 0.0, through: 7, by: 0.5) { if abs(Expression.level(Expression.velocity(value)) - value) > 0.001 { say(false, "level \(value) and back") } }

    // The right hand f, the left one p: what counts is the difference, whoever plays loud or soft on the whole.
    let hands = [Sign(kind: .level(5), staff: 0, start: 0, end: 0), Sign(kind: .level(2), staff: 1, start: 0, end: 0)]
    for (upper, lower, right) in [(96, 64, 1), (60, 45, 1), (70, 70, 0), (64, 96, 0)] {
        let own = (0..<16).flatMap { beat in [(72, 0, upper), (48, 1, lower)].map { Expression.Stroke(tick: beat * 480, key: $0.0, staff: $0.1, velocity: $0.2) } }
        result = Expression.dynamics(hands, own, ticks: 4 * bar, touch: 0)
        say(result.right == right && result.count == 1, "right hand \(upper), left hand \(lower): \(result.text)")
    }

    let chords = (0..<12).flatMap { beat in [(72, 0), (64, 0), (48, 1)].map { Expression.Stroke(tick: beat * 480, key: $0.0, staff: $0.1, velocity: $0.0 == 72 ? 80 : 60) } }
    say(Expression.melody(chords, bar: bar, upbeat: 0, least: 5) == .init(right: 3, count: 3, text: "melody 20 louder"), "melody above the rest")
    say(Expression.melody(chords.map { .init(tick: $0.tick, key: $0.key, staff: $0.staff, velocity: 60) }, bar: bar, upbeat: 0, least: 5).right == 0, "melody as loud as the rest")

    let pedal = [Sign(kind: .down, staff: 1, start: 0, end: 0), Sign(kind: .up, staff: 1, start: bar, end: bar), Sign(kind: .down, staff: 1, start: bar, end: bar), Sign(kind: .up, staff: 1, start: 2 * bar, end: 2 * bar)]
    say(Expression.pedal(pedal, [(20, true), (1930, false), (2040, true), (3850, false)], notes: [], second: 480) == .init(right: 3, count: 3, text: "pedal 3 of 3"), "pedal as written")
    say(Expression.pedal(pedal, [(20, true)], notes: [], second: 480).right == 1, "pedal never lifted")
    let harmony = [(0, 48, 64), (bar, 43, 62), (2 * bar, 48, 64)].flatMap { [Piece.Note(key: $0.1, start: $0.0, end: $0.0 + bar, staff: 1, voice: 0, touch: .plain), Piece.Note(key: $0.2, start: $0.0, end: $0.0 + bar, staff: 0, voice: 0, touch: .plain)] }
    let clean = Expression.pedal([], [(40, true), (1935, false), (2050, true), (3860, false), (3980, true)], notes: harmony, second: 480)
    say(clean.right == 2 && clean.count == 2, "pedal with the bass: \(clean.text)")
    let muddy = Expression.pedal([], [(40, true)], notes: harmony, second: 480)
    say(muddy.right == 0 && muddy.count > 0, "pedal through: \(muddy.text)")
}

@MainActor func extracts(_ files: [URL], _ part: Int, _ parts: Int) {
    let library = Library(files), keys = (0..<30).map { MusicKey(rawValue: $0) }
    var bad: [String: [String]] = [:], count = 0, swung = 0, signed = 0, sung = 0, moved: [Int: Int] = [:]
    func expect(_ name: String, _ ok: Bool, _ what: @autoclosure () -> String) { if !ok { bad[name, default: []].append(what()) } }
    for index in library.extracts.indices where index % parts == part {
        let mine = keys.filter { $0.isMinor == library.extracts[index].isMinor }, key = mine[index / parts % mine.count], name = "\(library.id(index)) in \(key.name)"
        guard let piece = try? library.piece(index, in: key) else { continue }
        count += 1
        if !piece.signs.isEmpty { signed += 1 }
        for sign in piece.signs { expect("signs lie inside", sign.start >= 0 && sign.end <= piece.ticks && sign.start <= sign.end, "\(name) \(sign) of \(piece.ticks)") }
        var settings = Settings()
        func played(_ passage: Passage) -> [Int] {
            passage.schedule(start: 1000, tick: passage.pace)
            let own = piece.notes.indices.filter { passage.isPlayed($0) }.map { piece.notes[$0] }
            return perform(passage, score(passage).map { press in
                // Staccato is played short, unless another voice holds the key.
                let here = own.filter { $0.key + passage.shift == press.key && abs(passage.start + passage.sounds($0.start) * passage.tick - press.on) < 0.001 }
                let isShort = here.contains { short in short.touch == .staccato && !here.contains { $0.touch != .staccato && $0.end >= short.end } }
                return isShort ? Press(key: press.key, on: press.on, off: (press.on + press.off) / 2) : press
            })
        }
        func yellow(_ passage: Passage) -> String { "\(piece.notes.indices.filter { passage.marks[$0] == .off || passage.marks[$0] == .wrong }.prefix(4).map { piece.notes[$0] })" }
        func right(_ passage: Passage, _ marks: [Int]) -> Bool { marks[0] == piece.notes.indices.filter { passage.isPlayed($0) && piece.notes[$0].touch != .grace }.count && marks[1] + marks[2] + marks[4] == 0 }

        // Swing.
        (settings.options.swing, settings.options.swingsAll) = (67, true)
        var passage = Passage(piece, settings, tempo: 60, extract: (library.id(index), "Baroque", 3)), marks = played(passage)
        expect("swing, played so", right(passage, marks), "\(name) \(marks) \(yellow(passage))")
        let isUneven = piece.notes.contains { abs(passage.sounds($0.start) - Double($0.start)) > 1 }
        if isUneven { swung += 1 }
        var last = -1.0
        for tick in Set(piece.notes.map(\.start)).sorted() { let now = passage.sounds(tick); expect("swing keeps the order", now > last, "\(name) \(tick)"); last = now }
        settings.options.swingsAll = false
        expect("swing only in jazz", Passage(piece, settings, tempo: 60, extract: ("", "Baroque", 3)).swing == 0.5, name)
        settings.options.swing = 50

        // Another key.
        settings.options.transposes = true
        settings.options.shift = [0, 2, -3, 5, -7][index / parts % 5]
        passage = Passage(piece, settings, tempo: 60)
        moved[passage.shift, default: 0] += 1
        let heights = piece.notes.filter { $0.key > 0 }.map { $0.key + passage.shift }
        expect("on the keyboard", heights.allSatisfy { (21...108).contains($0) }, "\(name) \(passage.shift)")
        expect("another key", passage.shift != 0, "\(name) \(settings.options.shift)")
        if let target = passage.target { expect("the key's name", ((target.sharps * 7 - piece.key.sharps * 7 - passage.shift) % 12 + 12) % 12 == 0 && target.isMinor == piece.key.isMinor, "\(name) \(passage.shift) \(target.name)") }
        marks = played(passage)
        expect("in another key, played so", right(passage, marks), "\(name) \(passage.shift) \(marks) \(yellow(passage))")
        settings.options.transposes = false

        // One hand, with the app at the other one.
        settings.options.accompanied = true
        passage = Passage(piece, settings, tempo: 60, hand: index % 2)
        expect("the app plays the other hand", passage.isPerformed, name)
        settings.options.accompanied = false

        // The singer, in the key of the extract and in another one.
        if !piece.sung.isEmpty {
            expect("without the switch no note comes from the app", !Passage(piece, settings, tempo: 60).isPerformed, name)
            settings.options.sings = true
            settings.options.transposes = true
            passage = Passage(piece, settings, tempo: 60)
            let steps = Int(piece.sung[0].key) - Music.sung(try! library.music(index).root)[0].key
            let first = piece.notes.filter { $0.key > 0 }.map(\.key), written = try! library.music(index).root.every("note").compactMap { $0.attributes["key"].flatMap(Int.init) }
            expect("the singer moves with the piano", first.min()! - written.min()! == steps && passage.sung.map(\.key) == piece.sung.map { $0.key + passage.shift }, "\(name) \(steps)")
            expect("the singer ends with the piano", piece.sung.allSatisfy { $0.start >= 0 && $0.start < $0.end && $0.end <= piece.ticks }, name)
            expect("the app plays the singer", passage.isPerformed, name)
            settings.options.sings = false
            settings.options.transposes = false
            sung += 1
        }

        // Its own dynamics and pedal, played as they are written.
        guard !piece.signs.isEmpty else { continue }
        (settings.options.dynamics, settings.options.pedal) = (.counted, .shown)
        passage = Passage(piece, settings, tempo: 60)
        _ = played(passage)
        let before = passage.score
        let levels = Expression.stretches(piece.signs.filter { ![.down, .up].contains($0.kind) }, piece.ticks)
        expect("stretches follow each other", zip(levels, levels.dropFirst()).allSatisfy { $0.end <= $1.start } && levels.allSatisfy { $0.start < $0.end }, "\(name) \(levels)")
        let strokes = piece.notes.filter { $0.key > 0 && $0.end > $0.start }.compactMap { note -> Expression.Stroke? in
            guard let here = levels.last(where: { $0.start <= note.start && $0.end > note.start }) else { return nil }
            let share = Double(note.start - here.start) / Double(here.end - here.start)
            return .init(tick: note.start, key: note.key, staff: note.staff, velocity: Int(Expression.velocity(here.from + share * (here.to - here.from))))
        }
        let isShared = Set(piece.signs.filter { ![.down, .up].contains($0.kind) }.map(\.staff)).count < 2
        if isShared {
            let result = Expression.dynamics(piece.signs, strokes, ticks: piece.ticks, touch: 0)
            expect("dynamics as written", result.right == result.count, "\(name) \(result.text) \(levels.map { "\($0.start)-\($0.end) \($0.from)>\($0.to)" })")
        }
        let own = piece.signs.filter { [.down, .up].contains($0.kind) }
        if !own.isEmpty {
            let moves = Set(own.map(\.start)).sorted().flatMap { tick -> [(tick: Double, down: Bool)] in
                let kinds = own.filter { $0.start == tick }.map(\.kind)
                return (kinds.contains(.up) ? [(Double(tick) + 10, false)] : []) + (kinds.contains(.down) ? [(Double(tick) + 80, true)] : [])
            }
            let result = Expression.pedal(piece.signs, moves, notes: piece.notes, second: 480)
            expect("pedal as written", result.right == result.count, "\(name) \(result.text)")
        }
        expect("nothing said, nothing counted", passage.score == before, name)
    }
    for (name, all) in bad.sorted(by: { $0.key < $1.key }) { say(false, "\(name): \(all.count), as \(all.prefix(3))") }
    say(bad.isEmpty, "part \(part): \(count) extracts, \(swung) with swing eighths, \(signed) with signs, \(sung) with a singer, moved by \(moved.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" })")
}

let arguments = CommandLine.arguments, part = Int(arguments[arguments.count - 2])!, parts = Int(arguments.last!)!
MainActor.assumeIsolated {
    if part == 0 { signs() }
    extracts(arguments[1..<(arguments.count - 2)].map { URL(fileURLWithPath: $0) }, part, parts)
}
