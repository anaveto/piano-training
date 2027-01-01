// Checks the way in which a piece is learned: its sections, how firm they are, and what comes next.
//   tools/session/build.sh OUT tools/check-learning.swift
//   check-learning REPERTOIRE.pieces     or MusicXML files
import Foundation

var failed = 0
setvbuf(stdout, nil, _IOLBF, 0)
func check(_ right: Bool, _ what: String) {
    if !right { failed += 1 }
    if !right || !what.hasPrefix("·") { print(right ? "ok  " : "BAD ", what) }
}

struct Entry: Decodable { let id: String, title: String, composer: String, offset: Int, length: Int }
func scores(_ file: String) throws -> [(String, Sheet)] {
    let data = try Data(contentsOf: URL(fileURLWithPath: file), options: .mappedIfSafe)
    guard data.count > 8 else { throw CocoaError(.fileReadCorruptFile) }
    let length = Int(UInt32(littleEndian: data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self) }))
    guard length <= data.count - 8 else { throw CocoaError(.fileReadCorruptFile) }
    var bad: [String] = []
    let out = try JSONDecoder().decode([Entry].self, from: data[8..<8 + length]).compactMap { entry -> (String, Sheet)? in
        guard entry.offset >= 0, entry.length >= 0, entry.offset + entry.length <= data.count else { bad.append("\(entry.id) is cut off"); return nil }
        do { return ("\(entry.composer): \(entry.title)", try Sheet(file: (Data(data[entry.offset..<entry.offset + entry.length]) as NSData).decompressed(using: .lzma) as Data)) } catch { bad.append("\(entry.id): \(error)"); return nil }
    }
    check(bad.isEmpty, "\(out.count) scores open, \(bad.count) do not: \(bad.prefix(8))")
    return out
}

let all = reading(CommandLine.arguments[1]) { try scores(CommandLine.arguments[1]) }
// Each score that is long enough gets a level from its notes, by the numbers that the app brings.
if let file = Bundle.main.url(forResource: "Levels", withExtension: "list"), let notes = try JSONDecoder().decode(LevelGuess.self, from: (Data(contentsOf: file) as NSData).decompressed(using: .lzma) as Data).notes {
    let none = all.filter { LevelNotes.counts($0.1) != nil && notes.level($0.1) == nil }, short = all.count { LevelNotes.counts($0.1) == nil }
    check(none.isEmpty, "a level from the notes: \(none.count) scores without one, as \(none.prefix(3).map(\.0)); \(short) are too short")
}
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
var several: [String] = [], repeated = 0, bent = 0, longest = (0.0, "")
for (name, sheet) in all {
    let (written, order, ways) = sheet.writtenOut, bends = sheet.bends(order), parts = sheet.movements
    repeated += sheet.hasRepeats ? 1 : 0
    bent += bends.isEmpty ? 0 : 1
    let share = Double(order.count) / Double(sheet.bars.count)
    if share > longest.0 { longest = (share, name) }
    check(written.bars.count == order.count && zip(written.bars, order).allSatisfy { new, bar in new.voices.map { $0.events.map { $0.pitches.map(\.key) } } == sheet.bars[bar].voices.map { $0.events.map { $0.pitches.map(\.key) } } }, "· \(name): written out, the notes of each bar stay")
    check(order.indices.allSatisfy { written.ticks(of: $0) == sheet.ticks(of: order[$0]) && written.sharps(at: $0) == sheet.sharps(at: order[$0]) && written.time(at: $0).beats == sheet.time(at: order[$0]).beats && written.time(at: $0).unit == sheet.time(at: order[$0]).unit }, "· \(name): written out, each bar keeps its length, key and metre")
    check(order.first == 0 && order.last! == sheet.bars.count - 1 || sheet.bars.contains { $0.signs?.contains { $0.name == "jump" } == true } || sheet.bars.contains { $0.ending != nil }, "· \(name): begins and ends where the page does")
    check(parts.allSatisfy { part in let own = part == parts[0] && parts.count == 1 ? (sheet: written, bars: order, ways: ways) : sheet.writtenOut(part); return own.ways.map(\.at) == own.bars.indices.dropFirst().filter { own.bars[$0] != own.bars[$0 - 1] + 1 } }, "· \(name): each place where the next bar is not the next one on the page is marked, and no other")
    check(parts.first?.lowerBound == 0 && parts.last?.upperBound == sheet.bars.count && zip(parts, parts.dropFirst()).allSatisfy { $0.upperBound == $1.lowerBound } && parts.flatMap { sheet.order($0) } == order, "· \(name): its movements follow each other, each in its own order")
    if parts.count > 1 { several.append("\(name): " + parts.map { "\($0.lowerBound + 1)–\($0.upperBound) \(sheet.name(ofMovement: $0) ?? "")" }.joined(separator: ", ")) }
    check(zip(bends, bends.dropFirst()).allSatisfy { $0.end <= $1.start } && bends.allSatisfy { $0.start < $0.end }, "· \(name): places in another tempo follow each other")
}
print("\(repeated) of \(all.count) with repeats or jumps, \(bent) with changes of tempo; written out the longest is \(longest.0) times its page: \(longest.1)")
print("\(several.count) with several movements:", several.joined(separator: "\n     "))

// The movements of a work, the order inside each one, and what is said where the music goes back.
do {
    /// "movement:Romanze", "jump:D.C.", "words:2. Rondo"; "|:" and ":|", "1." and "2." for the endings, "||" for a final bar line, "1" where the numbers begin anew.
    func made(_ bars: [String], _ title: String = "Sonatina") -> Sheet {
        var sheet = Sheet()
        (sheet.title, sheet.bars) = (title, bars.map { text in
            var own = Sheet.Bar()
            own.voices[0].events = [Sheet.Event(pitches: [Sheet.Pitch(step: 35, alter: 0)], length: .init(type: 1))]
            for word in text.components(separatedBy: "; ") where !word.isEmpty {
                switch word {
                case "|:": own.opens = true
                case ":|": own.closes = 2
                case "||": own.edge = "light-heavy"
                case "1.", "2.": own.ending = String(word.prefix(1))
                case "1": own.isFirst = true
                case "segno", "coda": own.signs = (own.signs ?? []) + [Sheet.Sign(name: word, staff: 0, tick: 0)]
                default: let parts = word.components(separatedBy: ":"); own.signs = (own.signs ?? []) + [Sheet.Sign(name: parts[0], staff: 0, tick: 0, text: parts[1])]
                }
            }
            return own
        })
        sheet.bars[0].time = Sheet.Time(); sheet.bars[0].sharps = 0
        return sheet
    }
    for (what, bars, title, count, second) in [
        ("a name", ["", "||", "movement:ROMANZE.", ""], "Sonatina", 2, "Romanze"), ("a number and a name after a repeat", ["|:", ":|", "words:2. Rondo", ""], "Sonatina", 2, "2. Rondo"),
        ("a number and a name in the middle", ["", "", "words:2. Rondo", ""], "Sonatina", 1, nil), ("numbers that begin anew", ["", "||", "1; tempo:Allegro", ""], "Sonatina", 2, "Allegro"), ("a final bar line alone", ["", "||", "", ""], "Sonatina", 1, nil),
        ("a trio", ["", "||", "movement:Trio", "jump:D.C."], "Minuet", 1, nil), ("a second minuet, and back", ["movement:Menuetto I", "||", "movement:Menuetto II", "jump:Menuetto I da capo"], "Suite", 1, nil),
        ("a variation", ["", "||", "movement:VAR. II", ""], "Theme", 1, nil), ("back to a Fine before the heading", ["jump:Fine", "||", "movement:Musette", "jump:D.C. al Fine"], "Gavotte", 1, nil),
        ("a D.C. of its own", ["", "||", "movement:Menuetto", "jump:Fine", "jump:D.C. al Fine"], "Sonata", 2, "Menuetto"), ("1. Tempo", ["", "||", "words:I. Tempo", ""], "Waltz", 1, nil),
        ("variations without names", ["", "||", "1", "||", "1", ""], "6 Variations in G", 1, nil)] as [(String, [String], String, Int, String?)] {
        let sheet = made(bars, title), parts = sheet.movements
        check(parts.count == count && (count == 1 || sheet.name(ofMovement: parts[1]) == second), "\(what): \(parts.count) movement\(parts.count == 1 ? "" : "s")\(count == 1 ? "" : ", the second is \(sheet.name(ofMovement: parts[1]) ?? "without a name")")")
        check((try? Sheet(file: sheet.file()))?.movements == parts, "\(what): the same after it was kept as a file")
    }
    // The second movement's first section has no sign at its beginning; the first one's stands in the middle.
    let two = made(["", "|:", ":|", "||", "movement:Romanze", ":|", "|:", "1.; :|", "2.", ""])
    for (chosen, order, names) in [(0..<10, [0, 1, 2, 1, 2, 3, 4, 5, 4, 5, 6, 7, 6, 8, 9], ["Repeat from bar 2", "Repeat from bar 5", "Repeat from bar 7", "Ending 2: bar 9"]), (4..<10, [4, 5, 4, 5, 6, 7, 6, 8, 9], ["Repeat from bar 5", "Repeat from bar 7", "Ending 2: bar 9"]),
                                   (1..<3, [1, 2, 1, 2], ["Repeat from bar 2"]), (0..<3, [0, 1, 2, 1, 2], ["Repeat from bar 2"]), (2..<4, [2, 3], []), (1..<2, [1], []), (5..<8, [5, 6, 7, 6], ["Repeat from bar 7"]), (7..<10, [7, 8, 9], []), (3..<6, [3, 4, 5, 4, 5], ["Repeat from bar 5"])] {
        let own = two.writtenOut(chosen)
        check(own.bars == order && own.ways.map(\.name) == names && two.hasRepeats(chosen) == !names.isEmpty, "\(two.name(chosen)): \(own.bars.map { $0 + 1 }), \(own.ways.map(\.name))")
    }
    let out = two.writtenOut.sheet
    check(out.movements.count == 2 && out.bars.map { $0.closes != nil } == [2, 7, 11].reduce(into: Array(repeating: false, count: 15)) { $0[$1] = true } && out.bars.map { $0.opens == true } == [1, 10].reduce(into: Array(repeating: false, count: 15)) { $0[$1] = true }, "the repeat signs stand only where the music goes back, and a movement's name once")
    for (what, bars, order, names) in [("da capo al Fine", ["", "jump:Fine", "", "jump:D.C. al Fine"], [0, 1, 2, 3, 0, 1], ["Da capo: back to bar 1"]), ("dal segno al Fine", ["", "segno", "jump:Fine", "jump:D.S. al Fine"], [0, 1, 2, 3, 1, 2], ["Dal segno: back to bar 2"]),
                                       ("da capo al Coda", ["", "jump:To Coda", "jump:D.C. al Coda", "coda"], [0, 1, 2, 0, 1, 3], ["Da capo: back to bar 1", "Coda: bar 4"]), ("one bar", ["", "|:; :|", ""], [0, 1, 1, 2], ["Repeat from bar 2"]),
                                       ("da capo in a second movement", ["", "||", "movement:Menuetto", "jump:Fine", "jump:D.C. al Fine"], [0, 1, 2, 3, 4, 2, 3], ["Da capo: back to bar 3"]), ("the whole of it", ["", "", ":|"], [0, 1, 2, 0, 1, 2], ["Repeat from bar 1"])] as [(String, [String], [Int], [String])] {
        let own = made(bars).writtenOut
        check(own.bars == order && own.ways.map(\.name) == names, "\(what): \(own.bars.map { $0 + 1 }), \(own.ways.map(\.name))")
    }
}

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
