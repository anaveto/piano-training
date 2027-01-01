// Checks how pieces are learned in cycles (PieceTurns.swift) on all scores and over long times: their sections, that no note is cut, and which piece comes when. What a single case shows stands in
// RuleTests/PieceTurnsTests.swift. Then the scores as they are printed: repeats, jumps and movements.
//   tools/session/build.sh OUT tools/check-learning.swift -O
//   check-learning REPERTOIRE.pieces [LIST]     LIST: Repertoire.list; with it also 60 days of three hours
import Foundation

var failed = 0
setvbuf(stdout, nil, _IOLBF, 0)
func check(_ right: Bool, _ what: String) {
    if !right { failed += 1 }
    if !right || !what.hasPrefix("·") { print(right ? "ok  " : "BAD ", what) }
}

struct Entry: Decodable { let id: String, title: String, composer: String, offset: Int, length: Int }
func scores(_ file: String) throws -> [(String, Sheet, String)] {
    let data = try Data(contentsOf: URL(fileURLWithPath: file), options: .mappedIfSafe)
    guard data.count > 8 else { throw CocoaError(.fileReadCorruptFile) }
    let length = Int(UInt32(littleEndian: data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self) }))
    guard length <= data.count - 8 else { throw CocoaError(.fileReadCorruptFile) }
    var bad: [String] = []
    let out = try JSONDecoder().decode([Entry].self, from: data[8..<8 + length]).compactMap { entry -> (String, Sheet, String)? in
        guard entry.offset >= 0, entry.length >= 0, entry.offset + entry.length <= data.count else { bad.append("\(entry.id) is cut off"); return nil }
        do { return ("\(entry.composer): \(entry.title)", try Sheet(file: (Data(data[entry.offset..<entry.offset + entry.length]) as NSData).decompressed(using: .lzma) as Data), entry.id) } catch { bad.append("\(entry.id): \(error)"); return nil }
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
var lengths: [Int: Int] = [:], edges: [String: Int] = [:]
for (name, sheet, _) in all {
    let sections = Work(id: "x", sheet: sheet, source: .own).sections(of: 4), parts = sheet.movements
    check(sections.first?.lowerBound == 0 && sections.last?.upperBound == sheet.bars.count && zip(sections, sections.dropFirst()).allSatisfy { $0.upperBound == $1.lowerBound } && sections.allSatisfy { !$0.isEmpty }, "· \(name): \(sections)")
    check(parts.allSatisfy { part in
        let own = sections.filter { part.contains($0.lowerBound) }, lead = part.count > 1 && sheet.ticks(of: part.lowerBound) < sheet.time(at: part.lowerBound).ticks ? 1 : 0
        return own.first?.lowerBound == part.lowerBound && own.last?.upperBound == part.upperBound && own.enumerated().allSatisfy { number, one in let bars = one.count - (number == 0 ? lead : 0); return bars == 4 || number == own.count - 1 && (bars == 5 || bars < 4 && (bars > 1 || own.count == 1)) }
    }, "· \(name): four bars each, one left over with the last four: \(sections)")
    for section in sections {
        lengths[section.count, default: 0] += 1
        let edge = sheet.overlap(section, 50), own = sheet.excerpt(section, from: edge.from, to: edge.to), first = edge.from == nil ? 0 : 1, bars = own.bars.indices
        let part = parts.first { $0.contains(section.lowerBound) }!
        for (side, isThere, hasMusic) in [("before", edge.from != nil, section.lowerBound > part.lowerBound), ("after", edge.to != nil, section.upperBound < part.upperBound)] { edges[side + (isThere ? "" : hasMusic ? ": nothing begins there" : ": no music"), default: 0] += 1 }
        /// Notes by their beginning in the piece, each with its keys and its length: those that begin there, with the ones that they are tied to.
        func notes(_ sheet: Sheet, _ bar: Int, plus shift: Int = 0) -> [String] {
            sheet.bars[bar].voices.enumerated().flatMap { voice, own -> [String] in
                let starts = Sheet.starts(own.events, bar: sheet.ticks(of: bar))
                return own.events.indices.filter { !own.events[$0].pitches.isEmpty }.map { "\(voice) \(starts[$0] + shift) \(own.events[$0].isGrace) \(own.events[$0].pitches.map(\.key).sorted()) \(own.events[$0].length)" }
            }
        }
        check(section.allSatisfy { bar in own.bars[first + bar - section.lowerBound].notes == sheet.bars[bar].notes && own.ticks(of: first + bar - section.lowerBound) == sheet.ticks(of: bar) }, "· \(name), \(section): its own bars stay")
        check(section.lowerBound == part.lowerBound || own.sharps(at: 0) == sheet.sharps(at: section.lowerBound - first) && own.time(at: 0).ticks == sheet.time(at: section.lowerBound - first).ticks, "· \(name), \(section): key and metre")
        if let from = edge.from {
            let bar = section.lowerBound - 1, there = notes(sheet, bar), here = notes(own, 0, plus: from)
            // One of a chord may have begun before, and is left out of it.
            let whole = here.filter { there.contains($0) }.count
            check(!here.isEmpty && here.allSatisfy { Int($0.split(separator: " ")[1])! >= from } && own.ticks(of: 0) == sheet.ticks(of: bar) - from && (whole == here.count || sheet.bars[bar].voices.contains { $0.events.contains { $0.pitches.contains(where: \.isTied) } } || bar > 0 && sheet.bars[bar - 1].voices.contains { $0.events.last?.pitches.contains(where: \.isTied) == true }),
                  "· \(name), \(section): from tick \(from) of the bar before: \(here) of \(there)")
        }
        if let to = edge.to {
            let bar = section.upperBound, there = notes(sheet, bar), here = notes(own, bars.last!), begun = there.filter { Int($0.split(separator: " ")[1])! < to }
            check(begun.allSatisfy(here.contains) && here.count >= begun.count && own.ticks(of: bars.last!) <= sheet.ticks(of: bar), "· \(name), \(section): up to tick \(to) of the bar after: \(here) of \(there)")
        }
        for bar in [bars.first!, bars.last!] where own.excess(bar) > 0 { check(sheet.excess(bar == 0 ? section.lowerBound - first : section.upperBound) > 0, "· \(name), \(section): bar \(bar) is too long by \(own.excess(bar))") }
        check(own.slurs.allSatisfy { slur in [slur.from, slur.to].allSatisfy { !own.bars[$0.bar].voices[$0.voice].events[$0.event].pitches.isEmpty } }, "· \(name), \(section): each slur from note to note")
    }
}
print("sections by their length:", lengths.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }.joined(separator: ", "))
print("half a bar more:", edges.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))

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
for (name, sheet, _) in all {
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

// MARK: - Which piece comes, over many days

/// A made-up player: pieces by days, each session of about five minutes as automatic practice has them.
@MainActor final class Learner {
    let turns = PieceTurns(isKept: false), settings = Settings()
    var day = 100, practised = 0.0, returned = 0.0, level = 2.2, cycles: [(day: Int, id: String, cycle: Int)] = [], ended: [String: [Int]] = [:], news: [Int] = [], came: [String: [Int]] = [:], bad: [String] = [], idle = 0
    /// By the piece, its cycle and its sections: the part that is right with the metronome, the bars with errors, and the tempo in free tempo.
    var brings: (_ id: String, _ cycle: Int, _ sections: [Range<Int>]) -> (share: Double, errors: Set<Int>, pace: Double) = { _, cycle, sections in
        (cycle > 2 ? 0.97 : 0.9, Set((cycle > 2 ? Array(sections.prefix(1)) : stride(from: 0, to: sections.count, by: 2).map { sections[$0] }).map(\.lowerBound)), min(0.9, 0.35 + 0.15 * Double(cycle)))
    }

    init(_ offers: @escaping () -> [PieceTurns.Offer]) {
        settle()
        (PieceTurns.shared, Returning.shared) = (turns, Returning(isKept: false))
        turns.offers = offers
        turns.rules = { PieceRules() }
        turns.today = { [unowned self] in day }; Speeds.shared.today = turns.today
    }

    private func play(_ step: PieceTurns.Step) {
        let isNew = turns.turns[step.id] == nil, part = turns.part(of: step, settings), work = Pieces.shared[step.id]
        guard let part, let work else { return bad.append("\(step.id) does not open") }
        if part.hand != nil || part.sharps != nil { bad.append("a step for one hand") }
        let was = turns.turn(work), sections = work.sections(of: 4), own = brings(step.id, step.cycle, sections), tempo = Int(work.sheet.speed(at: 0).rounded())
        if isNew { news.append(day) }
        if !was.isBegun {
            if cycles.last?.id == step.id { bad.append("two cycles of \(step.id) in a row on day \(day)") }
            if was.due.map({ $0 > day }) ?? false { bad.append("\(step.id) comes back too early") }
            cycles.append((day, step.id, step.cycle))
        }
        if step.kind == .metronome, 2 * step.tempo < tempo - 1 || step.tempo > tempo || abs(Double(step.tempo) / Double(tempo) - min(1, max(0.5, was.pace ?? 0))) > 0.02 { bad.append("with the metronome at \(step.tempo) of \(tempo), free at \(was.pace ?? 0)") }
        if step.seconds < 1 || step.seconds > 7200 { bad.append("\(step.id) \(step.kind) takes \(step.seconds) s") }
        let name = "\(step.id) \(step.kind.bars.map { "\($0)" } ?? "\(step.kind)")"
        if came[name]?.last == day { bad.append("\(name) twice on day \(day)") }
        if step.kind.bars != nil, came[name]?.last == day - 1 { bad.append("\(name) on two days in a row") }
        came[name, default: []].append(day)
        turns.count(step, .init(share: step.kind == .metronome ? own.share : 1, errors: step.kind == .metronome ? own.errors : [], tempos: step.kind == .free ? work.sheet.bars.indices.map { own.pace * work.sheet.speed(at: $0) } : [], clean: step.kind.bars == nil ? nil : own.share > 0.95 ? step.tempo : step.tempo * 4 / 5))
        if turns.turns[step.id]!.cycle > step.cycle, step.cycle > 1 || !turns.turns[step.id]!.isBegun { ended[step.id, default: []].append(day) }
        spend(step.seconds, isBack: was.returns > 0)
    }

    private func spend(_ seconds: Double, isBack: Bool) {
        practised += seconds
        if isBack { returned += seconds }
        Returning.shared.practised(seconds, day: "\(day)")
        Returning.shared.count(isBack: isBack)
    }

    /// A session goes on while the next step brings it nearer to five minutes; other areas take the rest of the time.
    func session(others: Double) {
        var steps: [PieceTurns.Step] = [], spent = 0.0
        while let step = turns.next(after: steps, level: level, settings), steps.isEmpty || abs(spent + step.seconds - 300) < abs(spent - 300) {
            play(step)
            steps.append(step); spent += step.seconds
        }
        if steps.isEmpty { idle += 1 }
        spend(others, isBack: false)
    }
}

/// Quarter notes in both hands.
@MainActor func made(_ id: String, _ bars: Int, _ time: (Int, Int) = (4, 4), upbeat: Bool = false) -> Work {
    func all(_ key: String) -> String { ((upbeat ? ["\(key):\(time.1)"] : []) + Array(repeating: Array(repeating: "\(key):\(time.1)", count: time.0).joined(separator: " "), count: bars)).joined(separator: " | ") }
    return Work(id: id, sheet: sheet([(0, all("C4")), (1, all("C3"))], time: time, pickup: upbeat ? 1920 / time.1 : nil, title: id), source: .own)
}
@MainActor func offer(_ work: Work, _ level: Double, isOwn: Bool = false) -> PieceTurns.Offer { .init(id: work.id, isOwn: isOwn, read: level, play: level, bars: work.sheet.bars.count, work: { work }, open: { Pieces.shared.save(work) }) }

@MainActor func turns() {
    // Pieces of all lengths and metres, with none, some and all sections failing, for a player who gets each over 95 % and one who gets none.
    let shapes = [3, 5, 16, 17, 18, 40].flatMap { bars in [(2, 4), (3, 4), (4, 4), (6, 8)].flatMap { time in [false, true].map { (bars: bars, time: time, upbeat: $0) } } }
    let works = shapes.enumerated().map { made("m\($0)", $1.bars, $1.time, upbeat: $1.upbeat) }
    for (what, failing) in [("no section", 0), ("every third section", 3), ("every section", 1)] {
        for isStuck in [false, true] {
            let own = Learner { works.enumerated().map { offer($1, 1 + Double($0) / 100) } }
            own.brings = { _, cycle, sections in (isStuck || cycle < 3 ? 0.95 : 0.96, Set(failing == 0 ? [] : stride(from: 0, to: sections.count, by: failing).map { sections[$0].lowerBound }), 0.4 + 0.1 * Double(cycle)) }
            for _ in 0..<120 { for _ in 0..<3 { own.session(others: 1200) }; own.day += 1 }
            let away = own.turns.turns.values.filter { $0.returns > 0 }.count, begun = own.turns.turns.count
            check(own.bad.isEmpty && begun == works.count && (isStuck ? away == 0 : away > begun / 2), "\(what) failing, \(isStuck ? "95" : "96") % at last: \(begun) of \(works.count) pieces begun in 120 days, \(away) put away, \(own.cycles.count) cycles; broken: \(Set(own.bad).sorted().prefix(5))")
        }
    }
    // One that never gets over 95 % among new ones: how many cycles of others come between, and new ones go on coming.
    do {
        let hard = made("hard", 16), others = (0..<400).map { made("n\($0)", 8) }, own = Learner { [offer(hard, 2.2)] + others.enumerated().map { offer($1, 2 - Double($0) / 1000) } }
        own.brings = { id, _, sections in (id == "hard" ? 0.9 : 0.97, [], 0.7) }
        for _ in 0..<200 { for _ in 0..<2 { own.session(others: 1200) }; own.day += 1 }
        let at = own.cycles.indices.filter { own.cycles[$0].id == "hard" }, between = zip(at, at.dropFirst()).map { $1 - $0 - 1 }
        check(own.bad.isEmpty && between.count >= 5 && zip(between, [1, 2, 4, 8, 16]).allSatisfy { $0 >= $1 } && between.prefix(3).elementsEqual([1, 2, 4]) { $0 <= $1 + 2 }, "never over 95 %: \(between) cycles of others between; broken: \(Set(own.bad).sorted().prefix(5))")
        let gaps = zip([100] + own.news, own.news + [own.day]).map { $1 - $0 }.max()!
        check(gaps <= 14, "\(own.news.count) new pieces in 200 days beside it, \(gaps) days between two at most")
        let back = own.ended["n0"] ?? []
        check(own.turns.turns["n0"]!.returns > 3, "put away it comes back again and again: cycles over on days \(back)")
    }
    // The first reading at 40, 50 and 100 % of the tempo.
    for (pace, isBack) in [(0.4, true), (0.5, false), (1, false)] {
        for isOwn in [false, true] {
            let own = Learner { (0..<40).map { offer(made("f\($0)", 16), 1 + Double($0) / 20, isOwn: isOwn && $0 == 30) } }
            own.brings = { _, cycle, _ in (0.97, [], cycle == 1 ? pace : 0.8) }
            for _ in 0..<10 { own.session(others: 600); own.day += 1 }
            let read = own.turns.turns.filter { $0.value.read != nil }, back = read.filter(\.value.isBack)
            check(own.bad.isEmpty && (isBack ? back.count == read.count - (isOwn ? 1 : 0) : back.isEmpty) && (!isOwn || own.cycles[0].id == "f30" && own.turns.turns["f30"]?.isBack == false),
                  "first readings at \(Int(100 * pace)) %\(isOwn ? ", one chosen by the player" : ""): \(back.count) of \(read.count) put back; broken: \(Set(own.bad).sorted().prefix(5))")
        }
    }
}

@MainActor func list(_ file: String) {
    // Three hours a day for 60 days on the app's own list, for a player who reads at 2.2; then with every piece of up to 40 bars at this level read before.
    let list = PieceList(URL(fileURLWithPath: file)), scores = Dictionary(all.map { ($0.2, $0.1) }) { a, _ in a }, typed = list.works.filter { $0.isTyped && $0.read != nil && $0.bars != nil && scores[$0.id] != nil }
    check(typed.count > 100, "\(typed.count) pieces of the list have a score and a level")
    for (what, isRead) in [("60 days of three hours", { (_: ListedPiece) in false }), ("the same, with all of up to 40 bars at the level read", { $0.read! <= 2.2 && $0.bars! <= 40 })] {
        let own = Learner { typed.filter { !isRead($0) }.map { work in .init(id: work.id, isOwn: false, read: work.read!, play: work.play ?? work.read!, bars: work.bars!, work: { Work(id: work.id, sheet: scores[work.id]!, source: .own) }, open: { Pieces.shared.save(Work(id: work.id, sheet: scores[work.id]!, source: .own)) }) } }
        for _ in 0..<60 { for _ in 0..<10 { own.session(others: 780) }; own.day += 1 }
        let read = own.turns.turns.keys.compactMap { list[$0] }, open = own.turns.turns.values.filter { $0.due == nil && !$0.isBack }.count
        check(own.bad.isEmpty && own.idle == 0 && 100 * own.returned <= 15 * own.practised + 60_000, "\(what): \(own.news.count) new pieces, to read \(read.compactMap(\.read).min() ?? 0) to \(read.compactMap(\.read).max() ?? 0), up to \(read.compactMap(\.bars).max() ?? 0) bars; \(open) not put away, \(own.cycles.count) cycles, \(Int(100 * own.returned / own.practised)) % of the time for what came back, \(own.idle) sessions without a step; broken: \(Set(own.bad).sorted().prefix(5))")
    }
}
MainActor.assumeIsolated {
    turns()
    if CommandLine.arguments.count > 2 { list(CommandLine.arguments[2]) }
}
print(failed == 0 ? "all right" : "\(failed) BAD")
exit(failed == 0 ? 0 : 1)
