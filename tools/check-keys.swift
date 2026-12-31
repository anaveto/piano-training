// Moves music into all 15 keys and reads each page as a player does, first the signature, then the printed signs from bar to bar: the extracts,
// and whole pieces with their changes of key.
//   tools/session/build.sh OUT tools/check-keys.swift -O
//   check-keys FILE.scores... PART PARTS; beside it the files, also Own.pieces and Studies.pieces, and a folder `data`, see Engraver.swift.
import Foundation

var bad: [String: [String]] = [:], count: [String: Int] = [:]
func fault(_ what: String, _ place: @autoclosure () -> String) { bad[what, default: []].append(place()) }
let letters = ["F", "C", "G", "D", "A", "E", "B"], half = ["C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11]

struct Read { let key: Int, step: String, alter: Int, staff: String, bar: Int }

/// Every note by what is printed: by its own sign, else by the last one on its place in the bar, else by the signature. A tied note is the one before.
/// Two notes on one place at one moment, F and F♯, need a sign each, and the next one there, too; in its own key the music has the signs of its source.
func read(_ music: Music, _ name: String, isSource: Bool = false) -> [Read] {
    // `tied`: where each tie arrives.
    var out: [Read] = [], tied: [String: Set<Int>] = [:], begun = 0
    let sharps = music.root.first("part")!.every("fifths").first!.text, signs = Int(sharps)!
    var signature = Dictionary(uniqueKeysWithValues: letters.map { ($0, 0) })
    for i in 0..<abs(signs) { signature[signs > 0 ? letters[i] : letters[6 - i]] = signs > 0 ? 1 : -1 }
    for (number, bar) in music.root.first("part")!.all("measure").enumerated() {
        var time = 0, last = 0, longest = 0, row: [(at: Int, grace: Int, index: Int, note: Node)] = [], now: [String: Int] = [:], heads: [String: Set<Int>] = [:], open: Set<String> = []
        for e in bar.children {
            let length = e.number("duration") ?? 0
            if e.name == "backup" { time -= length } else if e.name == "forward" { time += length }
            longest = max(longest, time)
            guard e.name == "note" else { continue }
            let at = e.first("chord") != nil ? last : time
            if e.first("chord") == nil { (last, time) = (time, time + length) }
            longest = max(longest, time)
            if e.first("pitch") != nil {
                row.append((at, e.first("grace") != nil ? 0 : 1, row.count, e))
                heads["\(at) \(row.last!.grace) \(e.text("staff") ?? "1") \(e.text("pitch/step")!)\(e.text("pitch/octave")!)", default: []].insert(e.number("pitch/alter") ?? 0)
            }
        }
        for (at, grace, _, note) in row.sorted(by: { ($0.at, $0.grace, $0.index) < ($1.at, $1.grace, $1.index) }) {
            let step = note.text("pitch/step")!, octave = note.number("pitch/octave")!, alter = note.number("pitch/alter") ?? 0, staff = note.text("staff") ?? "1"
            let place = "\(staff) \(step)\(octave)", types = note.all("tie").compactMap { $0.attributes["type"] }
            let printed = note.text("accidental").flatMap { ["sharp": 1, "flat": -1, "natural": 0, "double-sharp": 2, "flat-flat": -2][$0] }
            let isTwo = heads["\(at) \(grace) \(place)"]!.count > 1, held = tied["\(begun + at) \(place)"].map { $0.contains(alter) ? alter : $0.first! }
            let read = types.contains("stop") ? printed ?? held ?? alter : printed ?? now[place] ?? signature[step]!
            if !isSource, printed == nil, !types.contains("stop"), isTwo || open.contains(place) { fault("a sign is missing beside another one", "\(name), bar \(number + 1): \(place) \(alter)") }
            if isTwo { open.insert(place) } else { open.remove(place) }
            if read != alter { fault("a sign is missing or wrong", "\(name), bar \(number + 1): \(place) \(alter), read as \(read)") }
            if printed != nil || !types.contains("stop") { now[place] = read }
            if types.contains("start") { tied["\(begun + at + (note.number("duration") ?? 0)) \(place)", default: []].insert(read) }
            out.append(Read(key: 12 * (octave + 1) + half[step]! + read, step: step, alter: alter, staff: staff, bar: number))
        }
        begun += longest
    }
    return out
}

/// Where a note stands on the line of fifths, from the tonic of its signature.
func place(_ step: String, _ alter: Int, _ sharps: Int) -> Int { letters.firstIndex(of: step)! + 7 * alter - sharps }
/// The same degree of the key, or, where that takes three signs, the same key of the keyboard by another letter.
func isSame(_ a: Int, _ b: Int, _ step: String, _ alter: Int, _ sharps: Int) -> Bool { a == b || abs(a - b) == 12 && !(-14...20).contains(a + sharps) }

/// Stems that are given where a staff has one voice: they belong to other places.
func stems(_ music: Music) -> Int {
    music.root.every("measure").reduce(0) { sum, bar in
        let notes = bar.all("note").filter { $0.attributes["print-object"] != "no" }
        let voices = Dictionary(grouping: notes) { $0.text("staff") ?? "1" }.mapValues { Set($0.map { $0.text("voice") ?? "1" }) }
        let staves = Dictionary(grouping: notes) { $0.text("voice") ?? "1" }.mapValues { Set($0.map { $0.text("staff") ?? "1" }) }
        return sum + notes.filter { $0.first("grace") == nil && ["up", "down"].contains($0.text("stem") ?? "") && voices[$0.text("staff") ?? "1"]!.count == 1 && staves[$0.text("voice") ?? "1"]!.count == 1 }.count
    }
}

func compare(_ music: Music, _ name: String) {
    let old = read(music, name + " as written", isSource: true), from = music.sharps
    for sharps in -7...7 where sharps != from {
        guard let new = try? music.transposed(to: sharps) else { fault("not moved", "\(name) in \(sharps)"); continue }
        let own = read(new, "\(name) in \(sharps)"), far = Set(zip(old, own).map { $1.key - $0.key })
        count["pages", default: 0] += 1
        count["notes", default: 0] += own.count
        if own.count != old.count || far.count != 1 || abs(far.first!) > 7 || (far.first! - 7 * (sharps - from)) % 12 != 0 { fault("not all by the same distance", "\(name) in \(sharps): \(far)") }
        for (a, b) in zip(old, own) where !isSame(place(a.step, a.alter, from) , place(b.step, b.alter, sharps), b.step, b.alter, sharps) { fault("another degree of the key", "\(name) in \(sharps), bar \(b.bar + 1): \(a.step)\(a.alter) as \(b.step)\(b.alter)"); break }
        if own.contains(where: { abs($0.alter) > 2 }) { fault("three signs", "\(name) in \(sharps)") }
        if own.contains(where: { !(21...108).contains($0.key) }) { fault("not on the keyboard", "\(name) in \(sharps)") }
        if new.root.every("fingering").count > 0 { fault("fingers of the written key", "\(name) in \(sharps)") }
        if stems(new) > 0 { fault("stems of the written key", "\(name) in \(sharps)") }
    }
}

let words = Array(CommandLine.arguments.dropFirst()), part = Int(words[words.count - 2])!, parts = Int(words.last!)!
let library = Library(words.dropLast(2).map { URL(fileURLWithPath: $0) })
for index in library.extracts.indices where index % parts == part {
    if let music = try? library.music(index) { compare(music, "extract \(index)"); count["extracts", default: 0] += 1 } else { fault("not read", "\(index)") }
}
// Whole pieces: every part of them that has a key of its own.
@MainActor func whole() {
    let pieces = Pieces(FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
    for shelf in pieces.shelves {
        for (number, entry) in shelf.entries.enumerated() where number % 8 == part % 8 {
            guard let sheet = try? pieces.open(entry, of: shelf).sheet else { fault("not read", entry.title); continue }
            let from = sheet.sharps(at: 0), range = sheet.range!
            count["pieces", default: 0] += 1
            if Set(sheet.bars.compactMap(\.sharps)).count > 1 { count["with another key inside", default: 0] += 1 }
            for sharps in -7...7 where sharps != from && sheet.fits(sharps, range) {
                guard let new = try? sheet.transposed(to: sharps) else { fault("not moved", "\(entry.title) in \(sharps)"); continue }
                var far: Set<Int> = []
                for bar in sheet.bars.indices {
                    let a = sheet.sharps(at: bar), b = new.sharps(at: bar)
                    if abs(b) > 7 { fault("signature", "\(entry.title) in \(sharps), bar \(bar + 1): \(b)") }
                    for (v, w) in zip(sheet.bars[bar].voices, new.bars[bar].voices) { for (e, f) in zip(v.events, w.events) { for (p, q) in zip(e.pitches, f.pitches) {
                        far.insert(q.key - p.key)
                        let (s, t) = (Music.letters[p.step % 7], Music.letters[q.step % 7])
                        if !isSame(place(s, p.alter, a), place(t, q.alter, b), t, q.alter, b) { fault("another degree of the key", "\(entry.title) in \(sharps), bar \(bar + 1): \(s)\(p.alter) of \(a) as \(t)\(q.alter) of \(b)") }
                    } } }
                }
                if far.count != 1 { fault("not all by the same distance", "\(entry.title) in \(sharps): \(far)") }
            }
        }
    }
}
MainActor.assumeIsolated { whole() }
// Cases that no piece in the app has: a part for a transposing instrument, and a change of key beyond seven signs, with the sign of an ornament.
if part == 0 {
    func bar(_ fifths: Int, _ transpose: String, _ notes: [(String, Int, Int, String)]) -> String {
        "<measure><attributes><divisions>1</divisions><key><fifths>\(fifths)</fifths></key><time><beats>4</beats><beat-type>4</beat-type></time>\(transpose)</attributes>" + notes.map {
            "<note><pitch><step>\($0.0)</step><alter>\($0.1)</alter><octave>\($0.2)</octave></pitch><duration>1</duration><voice>1</voice><type>quarter</type>\($0.3)</note>"
        }.joined() + "</measure>"
    }
    func sheet(_ bars: String) -> Sheet { try! Sheet(Node.read(Data("<score-partwise><part-list/><part id=\"P1\">\(bars)</part></score-partwise>".utf8))!) }
    func names(_ sheet: Sheet) -> [String] { sheet.bars.flatMap { $0.voices.flatMap { $0.events.flatMap { $0.pitches.map { "\(Music.letters[$0.step % 7])\($0.alter)/\($0.key)" } } } } }
    func expect(_ what: String, _ got: [String], _ want: [String]) { if got != want { fault(what, "\(got) and not \(want)") } }
    let clarinet = sheet(bar(2, "<transpose><diatonic>-1</diatonic><chromatic>-2</chromatic></transpose>", [("D", 0, 5, ""), ("F", 1, 5, ""), ("A", 0, 5, ""), ("C", 1, 6, "")]))
    expect("a clarinet in B flat", names(clarinet) + ["\(clarinet.sharps(at: 0))"], ["C0/72", "E0/76", "G0/79", "B0/83", "0"])
    let trill = "<notations><ornaments><trill-mark/><accidental-mark placement=\"above\">sharp</accidental-mark></ornaments></notations>"
    let far = try! sheet(bar(0, "", [("C", 0, 5, ""), ("E", 0, 5, trill), ("G", 0, 5, ""), ("B", -1, 5, "")]) + bar(4, "", [("E", 0, 5, ""), ("G", 1, 5, ""), ("B", 0, 5, ""), ("D", 2, 5, "")])).transposed(to: 5)
    expect("a change of key beyond seven signs", names(far) + ["\(far.sharps(at: 1))"], ["B0/71", "D1/75", "F1/78", "A0/81", "E-1/75", "G0/79", "B-1/82", "D1/75", "-3"])
    expect("the sign of an ornament", far.bars[0].voices[0].events[1].marks.sorted(), ["above sharp", "trill-mark"])
}
print(count.sorted { $0.key < $1.key }.map { "\($0.value) \($0.key)" }.joined(separator: ", "))
for (what, places) in bad.sorted(by: { $0.key < $1.key }) { print("BAD ", what, places.count, places.prefix(6)) }
print(bad.isEmpty ? "all passed" : "BAD")
exit(bad.isEmpty ? 0 : 1)
