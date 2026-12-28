// Checks the way in which a piece is learned: its sections, how firm they are, and what comes next.
//   check-learning REPERTOIRE.pieces     or MusicXML files
import Foundation
import os

let log = Logger(subsystem: "check", category: "check")
var failed = 0
setvbuf(stdout, nil, _IOLBF, 0)
func check(_ right: Bool, _ what: String) {
    if !right { failed += 1 }
    if !right || !what.hasPrefix("·") { print(right ? "ok  " : "BAD ", what) }
}

struct Entry: Decodable { let id: String, title: String, composer: String, offset: Int, length: Int }
func scores(_ file: String) throws -> [(String, Sheet)] {
    let data = try Data(contentsOf: URL(fileURLWithPath: file), options: .mappedIfSafe), length = Int(UInt32(littleEndian: data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self) }))
    var bad: [String] = []
    let out = try JSONDecoder().decode([Entry].self, from: data[8..<8 + length]).compactMap { entry -> (String, Sheet)? in
        do { return ("\(entry.composer): \(entry.title)", try Sheet(file: (Data(data[entry.offset..<entry.offset + entry.length]) as NSData).decompressed(using: .lzma) as Data)) } catch { bad.append("\(entry.id): \(error)"); return nil }
    }
    check(bad.isEmpty, "\(out.count) scores open, \(bad.count) do not: \(bad.prefix(8))")
    return out
}

let all = try scores(CommandLine.arguments[1])
var lengths: [Int: Int] = [:]
for (name, sheet) in all {
    let work = Work(id: "x", sheet: sheet, source: .own), sections = work.sections
    check(sections.first?.lowerBound == 0 && sections.last?.upperBound == sheet.bars.count && zip(sections, sections.dropFirst()).allSatisfy { $0.upperBound == $1.lowerBound } && sections.allSatisfy { !$0.isEmpty }, "· \(name): \(sections)")
    for section in sections { lengths[section.count, default: 0] += 1 }
}
print("sections by their length:", lengths.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }.joined(separator: ", "))
for part in ["Prelude in E minor, Op. 28 No. 4", "Für Elise", "K. 545, mvt 1", "Nocturne in E-flat major, Op. 9 No. 2", "Clair de lune", "Invention in C major", "Op. 68 No. 10", "The Entertainer"] {
    if let (name, sheet) = all.first(where: { $0.0.contains(part) }) { print(name, "|", sheet.bars.count, "bars |", Work(id: "x", sheet: sheet, source: .own).sections.map { "\($0.lowerBound + 1)–\($0.upperBound)" }.joined(separator: " ")) }
}

// Whole pieces as they are printed: written out bar by bar with their repeats, and at the tempos of the page.
do {
    func bar(_ text: String? = nil, _ name: String = "words") -> Sheet.Bar { var own = Sheet.Bar(); own.signs = text.map { [Sheet.Sign(name: name, staff: 0, tick: 0, text: $0)] }; return own }
    func order(_ title: String, _ first: String?, _ last: String) -> Int {
        var sheet = all[0].1
        (sheet.title, sheet.bars) = (title, [bar(first), bar(), bar(last, "jump")])
        return sheet.order.count
    }
    for (title, first, last, back) in [("Bourrée II", nil, "[Bourrée I da capo]", false), ("Trio", nil, "Menuett da capo.", false), ("Menuet II", nil, "Menuet I da capo", false), ("Water Music", "Minuet", "play repeat signs after D.C.", false),
                                       ("Sonata", "MENUETTO.", "Menuetto D.C.", true), ("Sonata", "Scherzo", "Scherzo D. C.", true), ("Menuet", nil, "Menuetto da capo", true), ("Mazurka", nil, "D.C.", true), ("Study", "Fine", "Minore D.C. al Fine", true), ("Minuetto", nil, "Da Capo il Maggiore", true)] as [(String, String?, String, Bool)] {
        check((order(title, first, last) > 3) == back, "\(title), “\(last)”: \(back ? "goes back to the beginning" : "no jump on this page")")
    }
}
do {
    // A minuet of two bars, its Fine, a trio of two, and back.
    for (fine, last, count) in [("Fine", "D.C. al Fine", 6), ("Fine.", "D.C.", 6), ("FINE.", "D. C. AL FINE.", 6), ("Fin.", "Da Capo al Fine.", 6), ("Fine o da Capo", "D.C.", 6), ("poco a poco al Fine", "D.C.", 8)] {
        var sheet = all[0].1
        func bar(_ text: String?) -> Sheet.Bar { var own = Sheet.Bar(); own.signs = text.map { [Sheet.Sign(name: Sheet.Sign.isJump($0) ? "jump" : "words", staff: 0, tick: 0, text: $0)] }; return own }
        (sheet.title, sheet.bars) = ("Menuet", [bar(nil), bar(fine == "Fine o da Capo" ? "Fine" : fine), bar(nil), bar(last)])
        check(sheet.order.count == count, "“\(fine)” and “\(last)”: \(sheet.order.count) bars")
    }
    for (heading, count) in [("Trio", 6), ("TRIO.", 6), ("Menuetto II", 6), ("dolce", 8)] {
        var sheet = all[0].1
        func bar(_ text: String?) -> Sheet.Bar { var own = Sheet.Bar(); own.signs = text.map { [Sheet.Sign(name: Sheet.Sign.isJump($0) ? "jump" : "words", staff: 0, tick: 0, text: $0)] }; return own }
        (sheet.title, sheet.bars) = ("Menuetto", [bar(nil), bar(nil), bar(heading), bar("Menuetto da capo")])
        check(sheet.order.count == count, "no Fine, “\(heading)”: \(sheet.order.count) bars")
    }
    check(["Fine", "Fine.", "FINE.", "Fin.", "Fine o | da Capo"].allSatisfy(Sheet.Sign.isFine) && !["al Fine", "D.C. al Fine", "rit. al fine", "morendo jusqu'à la fin", "Final", "Finale"].contains(where: Sheet.Sign.isFine), "Fine in every spelling, and what is none")
}
var repeated = 0, bent = 0, longest = (0.0, "")
for (name, sheet) in all {
    let (written, order) = sheet.writtenOut, bends = sheet.bends(order)
    repeated += sheet.hasRepeats ? 1 : 0
    bent += bends.isEmpty ? 0 : 1
    let share = Double(order.count) / Double(sheet.bars.count)
    if share > longest.0 { longest = (share, name) }
    check(written.bars.count == order.count && zip(written.bars, order).allSatisfy { new, bar in new.voices.map { $0.events.map { $0.pitches.map(\.key) } } == sheet.bars[bar].voices.map { $0.events.map { $0.pitches.map(\.key) } } }, "· \(name): written out, the notes of each bar stay")
    check(order.indices.allSatisfy { written.ticks(of: $0) == sheet.ticks(of: order[$0]) && written.sharps(at: $0) == sheet.sharps(at: order[$0]) && written.time(at: $0).beats == sheet.time(at: order[$0]).beats && written.time(at: $0).unit == sheet.time(at: order[$0]).unit }, "· \(name): written out, each bar keeps its length, key and metre")
    check(order.first == 0 && order.last! == sheet.bars.count - 1 || sheet.bars.contains { $0.signs?.contains { $0.name == "jump" } == true } || sheet.bars.contains { $0.ending != nil }, "· \(name): begins and ends where the page does")
    check(!written.hasRepeats, "· \(name): nothing is repeated any more")
    check(zip(bends, bends.dropFirst()).allSatisfy { $0.end <= $1.start } && bends.allSatisfy { $0.start < $0.end }, "· \(name): places in another tempo follow each other")
}
print("\(repeated) of \(all.count) with repeats or jumps, \(bent) with changes of tempo; written out the longest is \(longest.0) times its page: \(longest.1)")

// A piece of twelve bars, learned over three days.
var piece = Work(id: "y", sheet: all.first { $0.1.bars.count == 12 }?.1 ?? all[0].1, source: .own)
let bars = 0..<piece.sheet.bars.count
func play(_ own: Range<Int>, _ share: Double, day: Int) { for bar in own { piece.plays[bar] = (piece.plays[bar] ?? []) + [Work.Play(share: share, day: day)] } }
check(piece.next == .firstReading, "begins with the first reading")
piece.way = Way(readings: [.init(day: 1, share: 0.6, slow: 3)])
check(piece.next == .secondReading, "then the second one")
piece.way!.readings.append(.init(day: 1, share: 0.8, slow: 1))
let first = piece.sections[0]
check(piece.next == .section(first) && piece.hold(first) == .new, "then the first section, not begun")
play(first, 0.8, day: 1)
check(piece.hold(first) == .begun, "one try: begun")
for _ in 0..<3 { play(first, 1, day: 1) }
check(piece.hold(first) == .firm, "three right times in a row: firm, on the same day not done")
play(first, 0.7, day: 2)
check(piece.hold(first) == .begun, "a wrong first try on the next day: not firm any more")
for _ in 0..<3 { play(first, 1, day: 2) }
play(first, 1, day: 4)
check(piece.hold(first) == .done, "right at the first try on a later day: done")
if piece.sections.count > 1 {
    let second = piece.sections[1]
    check(piece.next == .section(second), "then the second section")
    for _ in 0..<3 { play(second, 1, day: 4) }
    check(piece.next == .join(piece.joins[0]) || piece.hold(piece.joins[0]) >= .firm, "then the two are joined")
}
for _ in 0..<3 { play(bars, 1, day: 5) }
check(piece.next(on: 5) == .whole, "all firm: the whole piece with the beat")
piece.way!.wholes = [.init(day: 5, share: 0.97, slow: 0)]
check(piece.next(on: 6) == .free, "at last freely")
// It comes back.
check(!piece.isBack(on: 11) && piece.isBack(on: 12), "a week without it: it is back")
let hard = piece.spots
check(!hard.isEmpty && hard.count <= 3 && hard.allSatisfy { $0.count <= 4 } && hard.contains { $0.lowerBound == first.lowerBound }, "its hard spots are where it went wrong: \(hard)")
var back = piece
for spot in hard {
    check(back.next(on: 12) == .spot(spot), "first the hard spot \(spot)")
    for bar in spot { back.plays[bar]! += [Work.Play(share: 1, day: 12)] }
}
check(back.next(on: 12) == .whole, "then the whole piece")
for bar in bars { back.plays[bar]! += [Work.Play(share: 0.9, day: 12)] }
check(!back.isBack(on: 12) && !back.isBack(on: 18) && back.isBack(on: 19), "played as a whole: it rests for a week, however it went")
var stuck = piece
for _ in 0..<3 { for bar in hard[0] { stuck.plays[bar]! += [Work.Play(share: 0.5, day: 12)] } }
check(stuck.next(on: 12) != .spot(hard[0]), "three wrong tries are enough for a day")
var smooth = piece
smooth.plays = Dictionary(uniqueKeysWithValues: bars.map { ($0, [Work.Play(share: 1, day: 1)]) })
check(smooth.spots.isEmpty && smooth.next(on: 12) == .whole, "without a hard spot the whole piece comes at once")
piece.way!.begins = [0, 3, 3, 99]
check(piece.sections == [0..<3, 3..<piece.sheet.bars.count], "sections as the user sets them, wrong places left out")
var one = piece
one.sheet.bars = Array(one.sheet.bars.prefix(1))
one.way = nil
check(one.sections == [0..<1] && one.joins.isEmpty, "a piece of one bar")
print(failed == 0 ? "all right" : "\(failed) BAD")
exit(failed == 0 ? 0 : 1)
