// Compares what the reader of pictures read with the notes that were printed, bar by bar.
//   tools/session/build.sh OUT tools/check-photo.swift
//   check-photo LIST.json FOLDER     LIST: [name, MusicXML, first bar, end, ...]; FOLDER/NAME.read.musicxml: what was read.
// Prints how many bars are right (every key at its time), and how many of the wrong ones the app marks.
import Foundation


func notes(_ sheet: Sheet, _ bar: Int) -> Set<[Int]> {
    var out: Set<[Int]> = []
    let held = bar > 0 ? sheet.bars[bar - 1].voices.flatMap { voice in voice.events.last.map { $0.pitches.filter(\.isTied).map(\.key) } ?? [] } : []
    for voice in sheet.bars[bar].voices {
        let starts = Sheet.starts(voice.events, bar: sheet.ticks(of: bar))
        for (index, event) in voice.events.enumerated() where !event.isGrace {
            for pitch in event.pitches where !(starts[index] == 0 && held.contains(pitch.key)) { out.insert([Int((Double(starts[index]) / 20).rounded()), pitch.key]) }
        }
    }
    return out
}

let list = given(try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))) as? [[Any]], "LIST is no list of lists"), folder = CommandLine.arguments[2]
var sums: [String: [Int]] = [:]
for (number, entry) in list.enumerated() {
    guard entry.count > 4, let name = entry[0] as? String, let score = entry[1] as? String, let first = entry[2] as? Int, let end = entry[3] as? Int, let hasTriplets = entry[4] as? Bool else { refuse("entry \(number) of LIST is not name, MusicXML, first bar, end, triplets") }
    guard let data = FileManager.default.contents(atPath: "\(folder)/\(name).read.musicxml"), data.count > 200, let whole = try? Sheet(file: Data(contentsOf: URL(fileURLWithPath: score))) else { continue }
    let truth = whole.excerpt(first..<end)
    guard var plain = try? Sheet(file: data) else { print(name, "not read"); continue }
    for bar in plain.bars.indices { plain.bars[bar].ticks = nil }
    var repaired = plain
    repaired.repairRhythm()
    let wanted = truth.bars.indices.map { notes(truth, $0) }
    var line = name + (hasTriplets ? " triplets" : ""), marks: [String] = []
    for (kind, sheet) in [("before", plain), ("after", repaired)] {
        let read = sheet.bars.indices.map { notes(sheet, $0) }
        // Which bar read is which bar printed: the way with the most keys in common.
        func alike(_ a: Set<[Int]>, _ b: Set<[Int]>) -> Double { let x = Set(a.map { $0[1] }), y = Set(b.map { $0[1] }); return x.isEmpty && y.isEmpty ? 1 : Double(x.intersection(y).count) / Double(max(1, x.union(y).count)) }
        var best = Array(repeating: Array(repeating: 0.0, count: read.count + 1), count: wanted.count + 1)
        for i in wanted.indices { for j in read.indices { best[i + 1][j + 1] = max(best[i][j + 1], best[i + 1][j], best[i][j] + 0.01 + alike(wanted[i], read[j])) } }
        var pairs: [Int: Int] = [:], i = wanted.count, j = read.count
        while i > 0, j > 0 { if best[i][j] == best[i - 1][j] { i -= 1 } else if best[i][j] == best[i][j - 1] { j -= 1 } else { i -= 1; j -= 1; pairs[i] = j } }
        var right = 0, keysRight = 0, marked = 0, wrongUnmarked = 0, rightMarked = 0
        for i in wanted.indices {
            guard let j = pairs[i] else { wrongUnmarked += 1; continue }
            let isRight = wanted[i] == read[j], isMarked = sheet.excess(j) != 0 || sheet.bars[j].isRepaired
            right += isRight ? 1 : 0; marked += isMarked ? 1 : 0; wrongUnmarked += !isRight && !isMarked ? 1 : 0; rightMarked += isRight && isMarked ? 1 : 0
            keysRight += wanted[i].map { $0[1] }.sorted() == read[j].map { $0[1] }.sorted() ? 1 : 0
            if kind == "after", CommandLine.arguments.count > 3, isMarked || !isRight {
                func words(_ sheet: Sheet, _ bar: Int) -> String {
                    "\(sheet.time(at: bar).beats)/\(sheet.time(at: bar).unit) " + sheet.bars[bar].voices.map { voice in "[\(voice.staff)] " + voice.events.map { "\($0.gap.map { "gap\($0)" } ?? "\($0.length.type)\($0.length.dots > 0 ? "." : "")\($0.length.isTuplet ? "t" : "")")\($0.isGrace ? "g" : "")\($0.pitches.isEmpty ? "r" : ":" + $0.pitches.map { "\($0.key)" }.joined(separator: "+"))" }.joined(separator: " ") }.joined(separator: " | ")
                }
                print("\(isRight ? "right, marked" : isMarked ? "wrong, marked" : "WRONG, not marked") \(name) bar \(i + 1) excess \(sheet.excess(j))\n   printed \(words(truth, i))\n   read    \(words(sheet, j))")
            }
            if kind == "after" { marks.append(isRight ? (isMarked ? "o" : ".") : isMarked ? "x" : "?") }
        }
        line += "  \(kind): \(right) of \(wanted.count) right, marked \(marked)"
        for group in ["all", number % 2 == 1 ? "photographs" : "screenshots", hasTriplets ? "with triplets" : "without triplets"] {
            sums["\(group) \(kind)", default: [0, 0, 0, 0, 0, 0]] = zip(sums["\(group) \(kind)"] ?? [0, 0, 0, 0, 0, 0], [wanted.count, right, keysRight, marked, wrongUnmarked, rightMarked]).map(+)
        }
    }
    print(line, marks.joined())
}
for (name, sum) in sums.sorted(by: { $0.key < $1.key }) {
    print("\(name): of \(sum[0]) bars \(sum[1]) right (\(100 * sum[1] / sum[0]) %), all keys right in \(sum[2]); marked \(sum[3]), wrong and not marked \(sum[4]), right and marked \(sum[5])")
}
