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

/// What is not so in a question on a tune: the symbol, the scale, what is seen, the parts by another measure (SameTune) than the one that found them.
func strange(_ own: Question, _ example: Example, _ piece: Piece, _ song: SongPassage) -> [String] {
    var odd: [String] = []
    func note(_ text: String) { odd.append("\(own.item) \(example.id): \(text)") }
    let changes = song.tune.song!.changes, begin = song.bars.lowerBound * song.whole, marked = example.marked ?? 0..<0
    let there = changes.last { $0.from <= begin + marked.lowerBound }?.chord
    func symbol(_ own: Tune.Change) -> String { Numeral(letter: own.letter, semitones: own.semitones, type: own.type).symbol(in: example.key) }
    switch own.kind {
    case .chart:
        if there.map({ own.says.hasSuffix(": " + symbol($0)) }) != true { note("\(own.says), and \(there.map(symbol) ?? "nothing") stands there") }
        if own.asks!.contains("In which bar"), Question.keys.firstIndex(of: own.answer[0][0].key) != marked.lowerBound / song.whole { note("another bar") }
        if Set(own.choices).count != own.choices.count || own.choices.count < 3 { note("choices \(own.choices)") }
    case .aims:
        let next = piece.notes.filter { $0.start == example.stop! && $0.key > 0 }, tones = Set(own.answer[0].map { $0.key % 12 }).union(own.may[0])
        if !next.contains(where: { $0.staff == 1 && tones.contains($0.key % 12) }) { note("another chord follows") }
        if piece.notes.indices.contains(where: { piece.notes[$0].start >= example.stop! && !example.hidden.contains($0) }) { note("the answer is seen") }
        if example.open == nil || example.open!.notes.count != piece.notes.count { note("not the same notes with the symbols") }
        if changes.first(where: { $0.from == begin + example.stop! }).map({ own.says.hasSuffix(symbol($0.chord)) || symbol($0.chord).hasPrefix(String(own.says.split(separator: " ").last!.prefix(1))) }) != true { note(own.says) }
    case .suits:
        let all = Set(own.answer.map { $0[0].key % 12 } + own.others.values.joined().map { $0[0].key % 12 }), held = piece.notes.filter { $0.staff == 0 && $0.key > 0 && min($0.end, marked.upperBound) - max($0.start, marked.lowerBound) >= 480 }
        if !held.allSatisfy({ all.contains($0.key % 12) }) { note("a long note of the tune is not in \(own.says)") }
        if let there, !Numeral(letter: there.letter, semitones: there.semitones, type: there.type).type.intervals.allSatisfy({ step in own.answer.contains { ($0[0].key - own.answer[0][0].key - step.semitones) % 12 == 0 } }) { note("the chord is not in \(own.says)") }
        let keys = own.answer.map { $0[0].key }
        if zip(keys, keys.dropFirst()).contains(where: { !(1...3).contains($1 - $0) }) { note("no scale: \(keys)") }
        // The others are right as well, and what is neither is not.
        for (place, others) in own.others { for other in others {
            var attempt = Attempt(own, exact: false), last = Attempt.Verdict.open
            for (number, moment) in own.answer.enumerated() where last != .wrong { last = attempt.key(number == place ? other[0].key : moment[0].key, true) }
            if last != .right { note("\(Chord.name(other[0])) is not taken") }
        } }
    case .returns, .built, .section:
        if piece.lines.count != song.lines || Set(piece.notes.map(\.staff)) != [0] { note("\(piece.lines.count) lines, \(song.lines) asked for") }
        // The parts by their notes: what is called the same is, what is not is not.
        let first = song.first!, beats = Double(song.whole) / 480, line = song.tune.song!.line.map { SameTune.Note(beat: Double($0.start) / 480, key: $0.key, length: Double($0.end - $0.start) / 480) }
        func isSame(_ a: Int, _ b: Int, _ bars: Int) -> Bool {
            SameTune.likeness(SameTune.window(line, a..<a + bars, beats), SameTune.window(line, b..<b + bars, beats), bars: bars, beats: beats).isSame(bars: bars)
        }
        let name = Quiz.rest(own.item)
        if own.kind == .returns, name != "chorus" {
            let row = Int(own.choices[Question.keys.firstIndex(of: own.answer[0][0].key)!].dropFirst(5))! - 1
            if isSame(first, first + 4 * row, 4) != (name == "first") { note("line \(row + 1) is \(name == "first" ? "not " : "")like the first one") }
            if name == "first" { for other in own.choices.compactMap({ Int($0.dropFirst(5)) }).map({ $0 - 1 }) where other != row && isSame(first, first + 4 * other, 4) { note("line \(other + 1) is like the first one, too") } }
        }
        if own.kind == .built, name.count == 4, name != "blues" {
            let size = (song.bars.count - first) / 16 * 4, letters = Array(name)
            for a in 0..<4 { for b in a + 1..<4 where isSame(first + a * size, first + b * size, size) != (letters[a] == letters[b]) { note("parts \(a + 1) and \(b + 1) of \(name)") } }
        }
        if own.choices.count < 3 { note("choices \(own.choices)") }
    case .onward, .between:
        // The tune's own chords follow, and the new one leads to the last.
        let here = changes.filter { $0.from >= begin + marked.lowerBound && $0.from < begin + song.bars.count * song.whole }, said = own.says.components(separatedBy: " – "), next = own.kind == .onward ? Array(here.dropFirst().prefix(said.count)) : Array(here.prefix(2))
        let roots = own.answer.map { $0[0].key % 12 }, wanted = next.map { Numeral(letter: $0.chord.letter, semitones: $0.chord.semitones, type: $0.chord.type).root(in: example.key) }.map { Written(step: $0.letter + 28, alter: $0.alter).key % 12 }
        if own.kind == .onward ? roots != wanted : [roots[0], roots[2]] != wanted || (roots[1] - roots[2] + 12) % 12 != 7 { note("\(own.says), and \(next.map { symbol($0.chord) }) stand there") }
        if own.kind == .onward, piece.notes.indices.contains(where: { piece.notes[$0].start >= example.stop! && !example.hidden.contains($0) }) { note("the answer is seen") }
        if own.names.count != own.answer.count { note("names \(own.names)") }
    case .repeats:
        // The way through the page, as the app plays it, goes from the coloured bar to that one.
        guard let sheet = try? song.sheet(in: example.key) else { note("no sheet"); break }
        let bar = marked.lowerBound / song.whole, order = sheet.order, time = ["first", "second", "third"].firstIndex { own.asks!.contains(" \($0) time") }! + 1
        let places = order.indices.filter { order[$0] == bar }, next = places.count >= time && places[time - 1] + 1 < order.count ? order[places[time - 1] + 1] : nil
        let first = next.flatMap { next in piece.notes.filter { $0.key > 0 && $0.start >= next * song.whole }.min { $0.start < $1.start } }
        if next == nil || next == bar + 1 { note("after bar \(bar + 1) comes \(next.map { "bar \($0 + 1)" } ?? "nothing") in \(order.map { $0 + 1 })") }
        else if first.map({ $0.key % 12 }) != own.answer[0][0].key % 12 { note("bar \(next! + 1) begins with \(first?.key ?? 0), not \(own.says)") }
        if piece.lines.count != song.lines { note("\(piece.lines.count) lines, \(song.lines) asked for") }
    default: break
    }
    return odd
}

/// What is not so in a question on a note, an ornament, a sign or a word.
func strange(_ own: Question, _ example: Example, _ piece: Piece) -> [String] {
    var odd: [String] = []
    func note(_ text: String) { odd.append("\(own.item) \(example.id): \(text)") }
    let rest = Quiz.rest(own.item), keys = example.chosen.map { piece.notes[$0].key }.sorted(), line = own.answer.map { $0[0].key }
    if keys.isEmpty { note("nothing is coloured") }
    if own.choices.isEmpty ? Quiz.explained(own.item) == nil : own.choices.count != 5 || Set(own.choices).count != 5 { note("choices \(own.choices)") }
    switch own.kind {
    case .goes:
        let next = piece.notes.indices.filter { piece.notes[$0].key > 0 && piece.notes[$0].start == example.stop! }
        if keys.count != 1 { note("\(keys.count) notes are coloured") }
        if !next.contains(where: { piece.notes[$0].key % 12 == line[0] % 12 && abs(piece.notes[$0].key - keys[0]) <= 2 }) { note("it does not go to \(own.says)") }
        if piece.notes.indices.contains(where: { piece.notes[$0].start >= example.stop! && !example.hidden.contains($0) }) { note("the answer is seen") }
    case .ornament:
        let main = example.only!.keys.max()!
        if keys != example.only!.keys.sorted() { note("coloured \(keys)") }
        if rest == "rolled" ? line != keys : ["crushed", "leaning", "several"].contains(rest) ? line.last != main || line.count < 2 : !line.allSatisfy({ abs($0 - main) <= 3 }) || !line.contains(main) { note("\(own.says)") }
        // What sounds has the same notes in this order.
        let heard = own.sounds.sorted { ($0.on, $0.key) < ($1.on, $1.key) }.map(\.key), all = [own.answer] + own.ways
        if !["rolled", "leaning"].contains(rest), !all.contains(where: { way in var left = way.map { $0[0].key }[...]; for key in heard where key == left.first { left.removeFirst() }; return left.isEmpty }) { note("\(own.says) does not sound") }
        for way in own.ways {
            var attempt = Attempt(own, exact: false), last = Attempt.Verdict.open
            for moment in way where last != .wrong { last = attempt.key(moment[0].key, true) }
            if last != .right || Set(way.map { $0[0].key }) == Set(line) && way == own.answer { note("another way is not taken") }
        }
    case .sign where rest.hasPrefix("8v"):
        if keys != [line[0]] { note("\(line[0]) is asked for, \(keys) coloured") }
        if Attempt(own, exact: false).exact == false { note("any octave is taken") }
    case .word: if !own.asks!.contains("“") { note(own.asks!) }
    default: break
    }
    return odd
}

/// What is not so in a question on several bars or on a whole piece: by the notes that are drawn.
func strange(_ own: Question, _ example: Example, _ piece: Piece, _ sheet: Sheet) -> [String] {
    var odd: [String] = []
    func note(_ text: String) { odd.append("\(own.item) \(example.id): \(text)") }
    let id = String(own.item.split(separator: ":").last!), all = piece.notes.filter { $0.key > 0 }, marked = example.marked ?? 0..<piece.ticks, coloured = example.chosen.map { piece.notes[$0].key }
    if own.kind == .carry {
        if piece.notes.indices.contains(where: { piece.notes[$0].start >= example.stop! && !example.hidden.contains($0) }) { note("the answer is seen") }
        if coloured.isEmpty || !example.chosen.isDisjoint(with: example.hidden) { note("nothing is coloured before it") }
        // The notes that are asked for stand there, one after the other.
        if own.answer.count > 1 { var left = own.answer.map { $0[0].key }[...]; for next in all.filter({ $0.start >= example.stop! && $0.staff == 0 }).sorted(by: { ($0.start, $0.key) < ($1.start, $1.key) }) where next.key == left.first { left.removeFirst() }; if !left.isEmpty { note("\(own.says) does not stand there") } }
        return odd
    }
    if own.choices.count < min(5, Quiz.sort(own.item)!.sort.all.count) || Set(own.choices).count != own.choices.count || own.choices[Question.keys.firstIndex(of: own.answer[0][0].key)!] != Quiz.sort(own.item)!.sort.all.first(where: { $0.id == id })!.name { note("choices \(own.choices)") }
    if own.kind != .modal, coloured.isEmpty { note("nothing is coloured") }
    func classes(_ ticks: Range<Int>) -> Set<[Int]> { Set(all.filter { ticks.contains($0.start) }.map { [$0.start - ticks.lowerBound, $0.key % 12] }) }
    switch own.kind {
    case .pattern:
        let steps = zip(sheet.begins.indices.flatMap { sheet.struck(from: marked, bar: $0) }, sheet.begins.indices.flatMap { sheet.struck(from: marked.upperBound..<marked.upperBound + marked.count, bar: $0) }).map { $1 - $0 }
        if Set(steps) != [(id.hasPrefix("up") ? 1 : -1) * Int(id.suffix(1))!] { note("moved by \(Set(steps))") }
    case .modal:
        let scale = Set(all.map { $0.key % 12 }), wanted: [String: [Int]] = ["major": [0, 2, 4, 5, 7, 9, 11], "minor": [0, 2, 3, 5, 7, 8, 10], "harmonic": [0, 2, 3, 5, 7, 8, 11], "mixolydian": [0, 2, 4, 5, 7, 9, 10], "dorian": [0, 2, 3, 5, 7, 9, 10], "lydian": [0, 2, 4, 6, 7, 9, 11], "phrygian": [0, 1, 3, 5, 7, 8, 10]]
        let last = all.map(\.start).max()!, home = all.filter { $0.end > last }.map(\.key).min()!
        if scale != Set(wanted[id]!.map { (home + $0) % 12 }) { note("\(scale.sorted()) over \(home % 12)") }
    case .subject:
        let first = all.min { $0.start < $1.start }!.key
        if coloured.count != 1 || ["octave-down": -12...(-12), "octave-up": 12...12, "fifth-up": 6...8, "fourth-down": -6...(-4), "fourth-up": 4...6, "fifth-down": -8...(-6), "same": 0...0][id]?.contains(coloured[0] - first) != true { note("from \(first) to \(coloured)") }
    case .long where ["recapitulation", "return", "refrain"].contains(id):
        let a = classes(0..<marked.lowerBound), b = classes(marked.lowerBound..<2 * marked.lowerBound)
        if a.intersection(b).count * 10 < 6 * max(a.count, b.count) { note("\(a.intersection(b).count) of \(max(a.count, b.count)) notes are the same") }
    case .modern where id == "wholetone": if Set(coloured.map { $0 % 2 }).count != 1 { note("no whole tones") }
    default: break
    }
    return odd
}
private extension Sheet {
    /// The letters of the notes that begin within these ticks in one bar, one hand after the other.
    func struck(from ticks: Range<Int>, bar: Int) -> [Int] {
        let whole = begins[bar]..<begins[bar] + self.ticks(of: bar)
        guard ticks.overlaps(whole) else { return [] }
        return (0...1).flatMap { staff in Array(Set(bars[bar].voices.flatMap { zip($0.events, Sheet.starts($0.events, bar: self.ticks(of: bar))) }.map { begins[bar] + $0.1 })).sorted().filter(ticks.contains).flatMap { struck(at: $0, staff: staff).map(\.pitch.step) } }
    }
}

let items = Quiz.theory.filter { Quiz.kind($0)!.isExample }, quiz = Quiz(.theory)
// The app chooses among six.
expect("there are passages for each of \(items.count) questions", items.count > 100 && items.allSatisfy { ExampleBook.shared.count($0) >= 6 }, "\(items.filter { ExampleBook.shared.count($0) < 6 })")
var asked = 0, sought = 0, named = 0, none: [String] = [], undrawn: [String] = [], odd: [String] = [], wrong: [String] = [], seconds: [Double] = [], levels: [Double] = []
for (number, item) in items.enumerated() where number % parts == part {
    // A chord also as it is met for the first time.
    for key in quiz.keys(for: item, all: true) { for round in 0..<(Quiz.kind(item) == .made ? 2 : 1) * times {
        let isMet = Quiz.kind(item) == .made && round % 2 == 1
        let from = Date()
        guard var own = Question.example(item, in: key, met: isMet, most: isMet ? 3 : most) else { none.append("\(item) in \(key.name)"); continue }
        asked += 1
        let isDrawn = own.engrave(tempo: 90)
        seconds.append(Date().timeIntervalSince(from))
        guard isDrawn, let example = own.example, let piece = example.piece else { undrawn.append("\(item) \(own.example?.id ?? "")"); continue }
        if let extract = example.extract { levels.append(Library.shared.level(extract, sharps: example.key.sharps)) }
        if let song = example.song, ![.leads, .chain, .carry, .pattern].contains(own.kind) { odd += strange(own, example, piece, song) }
        if [.goes, .ornament, .sign, .word].contains(own.kind) { odd += strange(own, example, piece) }
        if [.chain, .carry, .pattern, .swap, .modal, .modern, .subject, .long].contains(own.kind), let sheet = try? example.sheet ?? example.song?.sheet(in: example.key) { odd += strange(own, example, piece, sheet) }
        if own.sounds.isEmpty { odd.append("\(item) \(example.id): silent") }
        // The answer is right when it is played, and the tonic, the chord and the note fit what is coloured.
        var attempt = Attempt(own, exact: false), last = Attempt.Verdict.open
        for moment in own.answer where last == .open || last == .moment {
            for note in moment { last = attempt.key(note.key, true); if last == .complete { last = attempt.advance() } }
            for note in moment where last != .right { _ = attempt.key(note.key, false) }
        }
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
            let begins = (try? Sheet(Library.shared.music(example.extract!).transposed(to: example.key.sharps).root).begins) ?? [], seen = (begins.lastIndex { $0 <= first } ?? -1)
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
