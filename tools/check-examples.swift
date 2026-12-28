// Theory's questions on passages of real pieces (Examples.swift): each can be asked in every key, is drawn, and its answer is what the coloured notes make.
//   compiled as check-quiz.swift, with TheoryOrder and Examples; check-examples PART PARTS TIMES LEVEL (at most, where there are such). Beside it: a folder `data` (see Engraver.swift), *.scores and *.passages.
import Foundation
import os
import SwiftUI

/// In the app from Palette.swift.
extension Color { static let paper = Color.white }
extension ShapeStyle where Self == Color { static var reading: Color { .gray } }

let log = Logger(OSLog.disabled)
let numbers = CommandLine.arguments.dropFirst().compactMap(Int.init), (part, parts, times, most) = (numbers[0], numbers[1], numbers[2], Double(numbers[3]))
var bad = 0
func expect(_ name: String, _ ok: Bool, _ more: @autoclosure () -> String = "") { print(ok ? "ok  " : "BAD ", name, ok ? "" : more()); if !ok { bad += 1 } }

let items = Quiz.theory.filter { Quiz.kind($0)!.isExample }, quiz = Quiz(.theory)
// The app chooses among six.
expect("there are passages for each of \(items.count) questions", items.count > 100 && items.allSatisfy { ExampleBook.shared.count($0) >= 6 }, "\(items.filter { ExampleBook.shared.count($0) < 6 })")
var asked = 0, sought = 0, named = 0, none: [String] = [], undrawn: [String] = [], odd: [String] = [], wrong: [String] = [], seconds: [Double] = [], levels: [Double] = []
for (number, item) in items.enumerated() where number % parts == part {
    // A chord also as it is met for the first time.
    for key in quiz.keys(for: item, all: true) { for round in 0..<(Quiz.kind(item) == .made ? 2 : 1) * times {
        let isMet = Quiz.kind(item) == .made && round % 2 == 1
        guard var own = Question.example(item, in: key, met: isMet, most: isMet ? 3 : most) else { none.append("\(item) in \(key.name)"); continue }
        asked += 1
        let from = Date(), isDrawn = own.engrave(tempo: 90)
        seconds.append(Date().timeIntervalSince(from))
        guard isDrawn, let example = own.example, let piece = example.piece else { undrawn.append("\(item) \(own.example?.id ?? "")"); continue }
        levels.append(Library.shared.level(example.extract, sharps: example.key.sharps))
        if own.sounds.isEmpty { odd.append("\(item) \(example.id): silent") }
        // The answer is right when it is played, and the tonic, the chord and the note fit what is coloured.
        var attempt = Attempt(own, exact: false), last = Attempt.Verdict.open
        for note in own.answer[0] where last == .open { last = attempt.key(note.key, true); if last == .complete { last = attempt.advance() } }
        if last != .right { wrong.append("\(item) in \(key.name): \(last)") }
        if own.kind == .leads {
            // Nothing of what comes next stands there, and one of its notes sounds there.
            let next = piece.notes.indices.filter { piece.notes[$0].key > 0 && piece.notes[$0].start == example.stop! }, tones = Set(own.answer[0].map { $0.key % 12 }).union(own.may[0])
            if next.contains(where: { !example.hidden.contains($0) }) || !example.chosen.isDisjoint(with: example.hidden) { odd.append("\(own.says) \(example.id): the answer is seen") }
            if piece.notes.indices.contains(where: { piece.notes[$0].start >= example.stop! && !example.hidden.contains($0) }) { odd.append("\(own.says) \(example.id): notes or rests after it are seen") }
            if !next.isEmpty, !next.contains(where: { tones.contains(piece.notes[$0].key % 12) }) { odd.append("\(own.says) \(example.id): another chord follows") }
        }
        if own.kind == .made, !isMet, !example.isSecret {
            // One of five, and none of the others is what stands there.
            named += 1
            let name = String(item.split(separator: ":").last!), marked = Set(example.chosen.map { piece.notes[$0].key % 12 }), low = example.chosen.map { piece.notes[$0].key }.min()! % 12, home = Question.tonic(key, from: 48).key
            if own.choices.count != 5 || Set(own.choices).count != 5 || own.choices.firstIndex(of: name) != Question.keys.firstIndex(of: own.answer[0][0].key) { odd.append("\(item): \(own.choices)") }
            for other in own.choices where other != name {
                let chord = Quiz.chord(other), all = chord.type.intervals.map { (home + chord.semitones + $0.semitones) % 12 }, bass = chord.bass.flatMap { bass in chord.type.intervals.first { $0.letters == bass - 1 } }.map { (home + chord.semitones + $0.semitones) % 12 } ?? all[0]
                if Set(all) == marked, bass == low { odd.append("\(own.says) \(example.id): \(other) is right, too") }
            }
            if own.asks?.split(whereSeparator: { " ?".contains($0) }).contains(where: { $0 == name }) == true { odd.append("\(item): the answer stands in the question") }
        }
        if own.kind == .made, example.isSecret {
            // What is looked for stands in the bar that is right, and the whole passage is heard.
            sought += 1
            let bar = Question.keys.firstIndex(of: own.answer[0][0].key)!, first = example.marked!.lowerBound
            // By the bars of the extract's own music.
            let begins = (try? Sheet(Library.shared.music(example.extract).transposed(to: example.key.sharps).root).begins) ?? [], seen = (begins.lastIndex { $0 <= first } ?? -1)
            if seen != bar { odd.append("\(own.says) \(example.id): stands in bar \(seen + 1), not \(bar + 1)") }
            if own.asks?.contains("In which bar") != true || own.choices.count < 3 { odd.append("\(own.says) \(example.id): \(own.asks ?? "")") }
        } else if own.kind == .made {
            let tones = example.tones, marked = example.chosen.map { piece.notes[$0].key }, free = example.free
            if marked.min()! % 12 != tones[0] { odd.append("\(own.says) \(example.id): lowest \(marked.min()!)") }
            if !Set(tones).subtracting(free).isSubset(of: Set(marked.map { $0 % 12 })) { odd.append("\(own.says) \(example.id): a note is missing") }
            if marked.filter({ tones.contains($0 % 12) }).count * 2 < marked.count { odd.append("\(own.says) \(example.id): few notes fit") }
        }
    } }
}
seconds.sort(); levels.sort()
print("     \(asked) asked, \(sought) to be looked for, \(named) to be named, drawn in \(Int(1000 * seconds[seconds.count / 2])) ms, \(Int(1000 * seconds.last!)) at most; level \(levels[levels.count / 2]), \(levels.last!) at most")
expect("every question in each of its keys", none.isEmpty, "\(none.count), as \(none.prefix(9))")
// A chord is first gathered from a passage, then asked for by its name, then led on.
var place: [String: Int] = [:], late: [String] = []
for (number, item) in Quiz.theory.enumerated() { place[item] = number }
let chords = Quiz.theory.filter { Quiz.kind($0) == .made }
for item in Quiz.theory where Quiz.kind(item) == .numeral {
    let rest = Quiz.rest(item), own = place[item]!
    if let made = place["made:" + rest], made > own { late.append(item) }
    if let leads = place["leads:" + rest], leads < own { late.append(item) }
}
expect("a chord is met in a real piece before its name is asked, and led on after it: \(chords.count)", late.isEmpty && chords.count > 120, "\(late.count), as \(late.prefix(6))")
expect("all but one of 100 can be drawn", undrawn.count * 100 <= asked, "\(undrawn.count), as \(undrawn.prefix(5))")
expect("the answer is right", wrong.isEmpty, "\(wrong.count), as \(wrong.prefix(5))")
expect("the coloured notes make the chord, with its lowest note", odd.isEmpty, "\(odd.count), as \(odd.prefix(9))")
exit(bad == 0 ? 0 : 1)
