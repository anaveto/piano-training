// Theory's questions on passages of real pieces (Examples.swift): each can be asked in every key, is drawn, and its answer is what the coloured notes make.
//   compiled as check-quiz.swift, with TheoryOrder and Examples; check-examples PART PARTS TIMES LEVEL (at most, where there are such). Beside it: a folder `data` (see Engraver.swift), *.scores and *.passages.
import Foundation
import os
import SwiftUI

/// In the app from Palette.swift.
extension Color { static let paper = Color.white }

let log = Logger(OSLog.disabled)
let numbers = CommandLine.arguments.dropFirst().compactMap(Int.init), (part, parts, times, most) = (numbers[0], numbers[1], numbers[2], Double(numbers[3]))
var bad = 0
func expect(_ name: String, _ ok: Bool, _ more: @autoclosure () -> String = "") { print(ok ? "ok  " : "BAD ", name, ok ? "" : more()); if !ok { bad += 1 } }

let items = Quiz.theory.filter { Quiz.kind($0)!.isExample }, quiz = Quiz(isTheory: true)
expect("there are passages for each of \(items.count) questions", items.count > 100 && items.allSatisfy { ExampleBook.shared.count($0) >= 12 }, "\(items.filter { ExampleBook.shared.count($0) < 12 })")
var asked = 0, none: [String] = [], undrawn: [String] = [], odd: [String] = [], wrong: [String] = [], seconds: [Double] = [], levels: [Double] = []
for (number, item) in items.enumerated() where number % parts == part {
    for key in quiz.keys(for: item, all: true) { for _ in 0..<times {
        guard var own = Question.example(item, in: key, most: most) else { none.append("\(item) in \(key.name)"); continue }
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
            if !next.isEmpty, !next.contains(where: { tones.contains(piece.notes[$0].key % 12) }) { odd.append("\(own.says) \(example.id): another chord follows") }
        }
        if own.kind == .made {
            let tones = own.answer[0].map { $0.key % 12 }, marked = example.chosen.map { piece.notes[$0].key }, free = Set(own.lacks.joined())
            if marked.min()! % 12 != tones[0] { odd.append("\(own.says) \(example.id): lowest \(marked.min()!)") }
            if !Set(tones).subtracting(free).isSubset(of: Set(marked.map { $0 % 12 })) { odd.append("\(own.says) \(example.id): a note is missing") }
            if marked.filter({ tones.contains($0 % 12) }).count * 2 < marked.count { odd.append("\(own.says) \(example.id): few notes fit") }
        }
    } }
}
seconds.sort(); levels.sort()
print("     \(asked) asked, drawn in \(Int(1000 * seconds[seconds.count / 2])) ms, \(Int(1000 * seconds.last!)) at most; level \(levels[levels.count / 2]), \(levels.last!) at most")
expect("every question in each of its keys", none.isEmpty, "\(none.count), as \(none.prefix(9))")
expect("all but one of 100 can be drawn", undrawn.count * 100 <= asked, "\(undrawn.count), as \(undrawn.prefix(5))")
expect("the answer is right", wrong.isEmpty, "\(wrong.count), as \(wrong.prefix(5))")
expect("the coloured notes make the chord, with its lowest note", odd.isEmpty, "\(odd.count), as \(odd.prefix(9))")
exit(bad == 0 ? 0 : 1)
