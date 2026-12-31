// Checks the search for a piece by its notes against the program that it was measured with, and its limits.
//   tools/session/build.sh OUT tools/check-identify.swift -O
//   check-identify IDENTIFY.notes [QUERIES UNITS.json OUT.csv]     QUERIES: excerpts and that program's answers (work: scripts/identify/queries.py)
//   check-identify IDENTIFY.notes pages PAGES.json LIST FOLDER     PAGES: what that program found on pages; LIST: Repertoire.list; FOLDER: what the photo reader read of them, as MusicXML, and words.jsonl
import Foundation

var failed = 0
func check(_ right: Bool, _ what: String) {
    if !right { failed += 1 }
    print(right ? "ok  " : "BAD ", what)
}
func now() -> Double { Double(DispatchTime.now().uptimeNanoseconds) / 1e9 }
/// What the processor worked, whatever else the Mac does.
func worked() -> Double { Double(clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID)) / 1e9 }
func memory() -> Double {
    var info = task_vm_info_data_t(), count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / 4)
    _ = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) } }
    return Double(info.phys_footprint) / 1e6
}
func shown(_ values: [Double]) -> String { values.isEmpty ? "-" : "median \(String(format: "%.2f", values.sorted()[values.count / 2])), longest \(String(format: "%.2f", values.max()!)) s" }

setvbuf(stdout, nil, _IOLBF, 0)
/// Each one has to be there when it is asked for.
struct Files { let count = CommandLine.arguments.count - 1; subscript(_ place: Int) -> URL { URL(fileURLWithPath: CommandLine.arguments[place + 1]) } }
let files = Files()
var began = now()
guard let all = Identifier(files[0], cores: 1) else { stop("\(files[0].path) is no file of notes to identify by") }
print("read in \(String(format: "%.2f", worked())) s on one core; \(all.items.count) items, \(all.pieces.count) pieces; \(Int(memory())) MB")
began = now()
_ = Identifier(files[0], cores: 4)
print("read in \(String(format: "%.2f", now() - began)) s on four cores")
check(Identifier(nil) == nil && Identifier(URL(fileURLWithPath: "/nothing")) == nil, "without the file there is no search")

func note(_ time: Double, _ key: Int, _ length: Double = 0.3) -> Identifier.Note { .init(time: time, key: key, length: length) }
check(all.find([]).isEmpty, "silence finds nothing")
check(all.find([note(0, 60)]).isEmpty, "one note finds nothing")
check(all.find([note(0, 60), note(0.01, 64), note(0.02, 67)]).isEmpty, "a chord that is held finds nothing")
let same = (0..<40).map { note(Double($0) * 0.2, 60) }
check(Likelihood.likely(all.find(same), same, isPage: false) == 0, "the same key 40 times is nothing likely")
_ = all.find((0..<32).map { note(Double($0) * 0.2, $0 * 4) } + [note(7, 127)])
check(true, "keys from 0 to 127")

// Für Elise, as in the page test: one key after the other, the left hand between.
let elise = [[76], [75], [76], [75], [76], [71], [74], [72], [69, 45], [52], [57], [60], [64], [69], [71, 40], [52], [56], [64], [68], [71], [72, 45], [52], [57], [64], [76], [75], [76], [75], [76], [71], [74], [72], [69, 45], [52], [57], [60], [64], [69], [71, 40], [52], [56], [64], [72], [71], [69, 45], [52], [57]]
var heard = Heard()
heard.begin()
for (place, keys) in elise.enumerated() { for key in keys { heard.key(key, true, 100 + 0.4 * Double(place)); heard.key(key, false, 100.15 + 0.4 * Double(place)) } }
heard.end()
check(heard.notes.count == 53 && heard.notes[0].time == 0 && abs(heard.notes[1].time - 0.4) < 1e-6 && abs(heard.notes[1].length - 0.15) < 1e-6, "keys become notes, the first one at 0")
func isElise(_ match: Identifier.Match) -> Bool { all.pieces[match.piece].id == "beethoven-woo59" || all.pieces[match.piece].title.contains("Elise") }
var found = all.find(heard.notes)
print("     ", found.prefix(4).map { "\(String(format: "%.2f", $0.worth)) \(all.pieces[$0.piece].composer): \(all.pieces[$0.piece].title) (\(all.pieces[$0.piece].id ?? "-"), \(all.pieces[$0.piece].source))" }.joined(separator: " | "))
check(isElise(found[0]) && Likelihood.likely(found, heard.notes, isPage: false) > 0, "Für Elise comes first and is likely")
check(Set(found.map(\.piece)).count == found.count, "each piece once; \(found.count) of them")
check(zip(found, found.dropFirst()).allSatisfy { $0.worth >= $1.worth }, "the best first")
let passage = all.notes(found[0])
check(passage.count > 30 && passage[0].time == 0 && passage.allSatisfy { $0.length > 0 && (21...108).contains($0.key) }, "its passage can be heard: \(passage.count) notes")
heard.begin()
heard.key(76, true, 500); heard.key(76, false, 500.2); heard.key(75, true, 500.4)
heard.end()
check(heard.notes.count == 55 && heard.notes[53].time > heard.notes[52].time + 1 && heard.notes[53].time < heard.notes[52].time + 1.5, "more of it follows a second later")
let moved = elise.enumerated().flatMap { place, keys in keys.map { note(0.4 * Double(place), $0 + 3) } }
check(Likelihood.likely(all.find(moved), moved, isPage: false) == 0 || isElise(all.find(moved)[0]), "three half steps higher nothing wrong is likely")
check(isElise(all.find(moved, shifts: Array(-6...6))[0]), "in every key it is found")

// What the user names.
let own = [60, 61, 73, 42, 90, 55, 37, 81, 66, 102, 48, 59, 71, 33, 64, 87, 45, 78, 52, 69, 94, 40, 75, 57, 83, 36, 62, 99, 50, 74, 43, 88, 65, 54, 79, 47, 91, 58, 70, 39].enumerated().map { note(0.4 * Double($0.offset), $0.element) }
check(Likelihood.likely(all.find(own), own, isPage: false) == 0, "keys without music are nothing likely")
let folder = FileManager.default.temporaryDirectory.appending(path: "check-identify-\(getpid())")
try Known.write([Known(id: "own-1", title: "Mine", composer: "", own)], folder)
let known = Known.read(folder)
found = all.find(own, known: known.map(\.score))
check(known.count == 1 && found[0].piece == -1 && found[0].worth > 0.95 && Likelihood.likely(found, own, isPage: false) == 1, "named, kept, read again and found")
check(all.notes(found[0], known: known.map(\.score)).map(\.key) == own.map(\.key), "and heard as it was played")
try FileManager.default.removeItem(at: folder)

// A long recording: a whole one of the collection.
if let long = all.items.indices.filter({ all.items[$0].notes > 4000 && all.items[$0].notes < 6000 }).last {
    let item = all.items[long], notes = all.notes(.init(piece: item.piece, score: 1, unevenness: 0, item: long, range: 0..<item.events, shift: 0)), start = worked()
    found = all.find(notes, cores: 1)
    check(found[0].piece == item.piece, "\(notes.count) notes find their piece, \(String(format: "%.1f", worked() - start)) s on one core")
}

if files.count == 4 {
    struct Answer: Decodable { let i: Int, src: String, kind: String, n: Int, `where`: String, name: String, a: [[Double]], b: [[Double]], right: [Int] }
    let raw = try Data(contentsOf: files[1].appendingPathExtension("bin")), answers = try JSONDecoder().decode([Answer].self, from: Data(contentsOf: files[1].appendingPathExtension("json")))
    let units = try JSONSerialization.jsonObject(with: Data(contentsOf: files[2])) as! [[Any]], original = units.map { ($0[0] as! NSNumber).intValue }
    var at = 0
    func number() -> Int { defer { at += 4 }; return Int(raw.withUnsafeBytes { Int32(littleEndian: $0.loadUnaligned(fromByteOffset: at, as: Int32.self)) }) }
    struct Sum { var count = 0, first = [0, 0], five = [0, 0], same = 0, apart: [Double] = [], times: [Double] = [] }
    var sums: [Int: Sum] = [:], table = "n,kind,src,where,name,notes,rank,right,wrong,second,piece,id,source,rightPiece\n"
    for answer in answers {
        let count = number(), times = (0..<count).map { _ in number() }, keys = (0..<count).map { _ in number() }, lengths = (0..<count).map { _ in number() }
        let notes = (0..<count).map { note(Double(times[$0]) / 1000, keys[$0], Double(lengths[$0]) / 1000) }, right = Set(answer.right)
        let start = worked(), found = all.raw(notes, cores: 1), took = worked() - start
        let theirs = (answer.a + answer.b).map { ($0[0] - 0.15 * $0[1], $0[2] > 0) }.sorted { $0.0 > $1.0 }
        var sum = sums[answer.n] ?? Sum()
        let places = [theirs.firstIndex { $0.1 }, found.firstIndex { right.contains(original[$0.item]) }]
        sum.count += 1
        for side in 0..<2 { if places[side] == 0 { sum.first[side] += 1 }; if places[side].map({ $0 < 5 }) ?? false { sum.five[side] += 1 } }
        if let mine = found.first, let their = theirs.first { sum.apart.append(abs(mine.worth - their.0)); if abs(mine.worth - their.0) < 0.01 { sum.same += 1 } }
        sum.times.append(took)
        sums[answer.n] = sum
        // By pieces, as the app shows them.
        let own = Identifier.once(found), rightPieces = Set(found.filter { right.contains(original[$0.item]) }.map(\.piece)), rank = own.firstIndex { rightPieces.contains($0.piece) }, wrong = own.filter { !rightPieces.contains($0.piece) }
        let first = own.first.map { all.pieces[$0.piece] }
        table += "\(answer.n),\(answer.kind),\(answer.src),\(answer.where),\(answer.name.replacingOccurrences(of: ",", with: ";")),\(count),\(rank.map { $0 + 1 } ?? 0),\(rank.map { String(own[$0].worth) } ?? ""),\(wrong.first.map { String($0.worth) } ?? ""),\(wrong.dropFirst().first.map { String($0.worth) } ?? ""),\(own.first.map { String($0.piece) } ?? ""),\(first?.id ?? ""),\(first?.source.rawValue ?? 0),\(rightPieces.count)\n"
    }
    print("notes: first, among five (that program / this one), the same answer, mean distance, time on one core")
    for (n, sum) in sums.sorted(by: { $0.key < $1.key }) {
        func share(_ part: Int) -> String { String(format: "%.1f", 100 * Double(part) / Double(sum.count)) }
        print(String(format: "%4d", n), "\(sum.count):", "\(share(sum.first[0])) / \(share(sum.first[1]))", " \(share(sum.five[0])) / \(share(sum.five[1]))", " \(share(sum.same)) %", String(format: "%.4f", sum.apart.reduce(0, +) / Double(max(1, sum.apart.count))), shown(sum.times))
        check(abs(sum.first[0] - sum.first[1]) * 100 <= max(100, sum.count), "\(n) notes: within 1 % of that program")
    }
    try table.write(to: files[3], atomically: true, encoding: .utf8)
}
if files.count > 4, files[1].lastPathComponent == "pages" {
    struct Page: Decodable { let page: String, scores: [[Piece]]?, aria: [[Piece]]? }
    enum Piece: Decodable { case number(Double), text(String)
        init(from decoder: Decoder) throws { let one = try decoder.singleValueContainer(); if let value = try? one.decode(Double.self) { self = .number(value) } else { self = .text(try one.decode(String.self)) } } }
    let list = CommandLine.pieces(4), pages = try JSONDecoder().decode([Page].self, from: Data(contentsOf: files[2]))
    var near = 0, count = 0, times: [Double] = []
    for page in pages {
        guard let data = try? Data(contentsOf: files[4].appending(path: page.page + ".musicxml")), let sheet = try? Sheet(file: data) else { print("not opened: \(page.page)"); continue }
        let notes = sheet.sounding(tempo: 60, .plain).map { note($0.on, $0.key, $0.off - $0.on) }, start = worked(), found = all.find(notes, isPage: true, cores: 1)
        times.append(worked() - start)
        let theirs = ((page.scores ?? []) + (page.aria ?? [])).compactMap { one -> Double? in if case .number(let value) = one[0] { return value }; return nil }.max() ?? 0, mine = found.first?.worth ?? 0
        count += 1
        if abs(theirs - mine) < 0.03 { near += 1 }
        let names = found.prefix(3).map { match in "\(String(format: "%.2f", match.worth)) \(all.pieces[match.piece].id ?? all.pieces[match.piece].composer + ": " + all.pieces[match.piece].title.prefix(40))\(all.pieces[match.piece].source == .unsure ? " ?" : "")" }
        print("PAGE \(page.page) \(notes.count) notes, that program \(theirs):", names.joined(separator: " | "), Likelihood.likely(found, notes, isPage: true) > 0 ? "LIKELY" : "")
    }
    print("\(count) pages, \(near) as near as 0.03 to that program;", shown(times))
    for line in try String(contentsOf: files[4].appending(path: "words.jsonl"), encoding: .utf8).split(separator: "\n") {
        guard let own = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any], let lines = own["lines"] as? [[String: Any]] else { continue }
        let words = lines.filter { ($0["y"] as? Double ?? 1) < 0.4 }.compactMap { $0["text"] as? String }
        if let work = Heading(words).work(in: list) { print("WORDS \((own["file"] as? String ?? "").split(separator: "/").last ?? ""): \(list.composer(work)), \(work.title)   <- \(words.joined(separator: " / ").prefix(150))") }
    }
}
print("\(Int(memory())) MB at the end;", failed == 0 ? "all right" : "\(failed) BAD")
exit(failed == 0 ? 0 : 1)
