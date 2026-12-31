// Whether the places that differ are found where they are: a pianist's playing is changed in known bars and laid beside itself, and two pianists beside each other.
//   check-alike PERFORMANCES.data REPERTOIRE.pieces [PIECES]     built by: tools/session/build.sh check-alike tools/check-alike.swift -O
import Foundation
import os

let log = Logger(subsystem: "alike", category: "alike")
let store = Performances(URL(fileURLWithPath: CommandLine.arguments[1])), file = try! Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]), options: .mappedIfSafe)
struct Entry: Decodable { let id: String, offset: Int, length: Int }
let length = Int(UInt32(littleEndian: file.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self) })), entries = Dictionary(uniqueKeysWithValues: try! JSONDecoder().decode([Entry].self, from: file[8..<8 + length]).map { ($0.id, $0) })

/// The playing with these bars slower, louder, or with other lengths of notes; what comes after moves along. Lengths count from 0.35 to 2 of the written ones: notes that sound long are made shorter, short ones longer.
func changed(_ take: Take, _ ground: Ground, _ bars: Range<Int>, _ side: Shaping.Side) -> [Stroke] {
    let from = take.laid.time(at: ground.begins[bars.lowerBound]), to = take.laid.time(at: ground.begins[bars.upperBound])
    func moved(_ time: Double) -> Double { time <= from ? time : time < to ? from + (time - from) * 1.35 : time + (to - from) * 0.35 }
    let long = ground.bars.indices.filter { bars.contains(ground.bars[$0]) }.compactMap { take.shape[.length][$0] }.sorted(), factor = long.isEmpty || long[long.count / 2] > 0.85 ? 0.4 : 2.5
    return take.strokes.map { stroke in
        var new = stroke
        let isIn = stroke.on >= from - 0.02 && stroke.on < to - 0.02
        switch side {
        case .tempo: (new.on, new.off) = (moved(stroke.on), moved(stroke.off))
        case .loudness: if isIn { new.velocity = min(127, stroke.velocity + 18) }
        case .length: if isIn { new.off = stroke.on + (stroke.off - stroke.on) * factor }
        case .tune: break
        }
        return new
    }
}

var found: [Shaping.Side: (Int, Int)] = [:], behind = 0, selfs = 0, own = 0, pairs: [Int] = [], sides: [Shaping.Side: Int] = [:], part = (0, 0), times: [Double] = [], values: [Shaping.Side: [Double]] = [:]
let most = CommandLine.arguments.count > 3 ? Int(CommandLine.arguments[3])! : 40, names = store.order, chosen = stride(from: 0, to: names.count, by: max(1, names.count / most)).map { names[$0] }
for piece in chosen {
    guard let entry = entries[piece], let text = try? (Data(file[entry.offset..<entry.offset + entry.length]) as NSData).decompressed(using: .lzma) as Data, let sheet = try? Sheet(file: text) else { continue }
    let ground = Ground(sheet), all = (store.all[piece] ?? []).prefix(4).compactMap { one -> Take? in
        let begin = Date(); defer { times.append(-begin.timeIntervalSinceNow) }
        return (try? store.strokes(one)).flatMap { Take($0, on: ground, lengths: one.pedal != false) }
    }
    if let last = ground.notes.last?.on, last > ground.begins.last! { behind += 1; print("  \(piece): notes behind its last bar") }
    guard let first = all.first, first.laid.share > 0.85, sheet.bars.count > 11 else { continue }
    own += 1
    if !Difference.find(first, first, on: ground).isEmpty { selfs += 1 }
    // In the middle of what the recording holds: some are only a part of the piece.
    let whole = first.bars(ground), middle = (whole.lowerBound + whole.upperBound) / 2, bars = middle..<min(middle + 2, whole.upperBound)
    for side in [Shaping.Side.tempo, .loudness, .length] {
        guard let new = Take(changed(first, ground, bars, side), on: ground) else { continue }
        let list = Difference.find(new, first, on: ground), old = found[side] ?? (0, 0)
        let isFound = list.first.map { $0.side == side && $0.bars.overlaps(bars) } ?? false
        if !isFound { print("  \(piece) \(side) bars \(bars.lowerBound + 1)-\(bars.upperBound) not first:", list.prefix(3).map { "\($0.bars.lowerBound + 1)-\($0.bars.upperBound) \($0.side) \(String(format: "%.2f", $0.amount))" }) }
        found[side] = (old.0 + (isFound ? 1 : 0), old.1 + 1)
    }
    // Only a passage of it, as somebody plays who practises: found at its place.
    let third = whole.lowerBound + whole.count / 3, cut = third..<min(third + 4, whole.upperBound), some = first.passage(cut, ground).strokes.map { Stroke(key: $0.key, on: $0.on, off: $0.off, velocity: $0.velocity ?? 64) }
    if let take = Take(some, on: ground) {
        let there = take.bars(ground), isFound = abs(there.lowerBound - cut.lowerBound) < 2
        // The same notes stand there as well: a repeated passage.
        func keys(_ bars: Range<Int>) -> [Int] { ground.notes.filter { $0.on >= ground.begins[bars.lowerBound] - 0.01 && $0.on < ground.begins[bars.upperBound] - 0.01 }.map(\.key) }
        let same = !isFound && Set(keys(there)).symmetricDifference(keys(cut)).count < 4
        if !isFound { print("  \(piece) bars \(cut.lowerBound + 1)-\(cut.upperBound) found at \(there.lowerBound + 1)-\(there.upperBound)\(same ? ", the same notes" : ""), share \(String(format: "%.2f", take.laid.share))") }
        part = (part.0 + (isFound || same ? 1 : 0), part.1 + 1)
    } else { print("  \(piece) bars \(cut) not found"); part.1 += 1 }
    for second in all.dropFirst() where second.laid.share > 0.85 {
        let list = Difference.find(first, second, on: ground)
        pairs.append(list.count); for one in list { sides[one.side, default: 0] += 1 }
        for side in Shaping.Side.allCases {
            let each = Difference.byBar(side, first.shape, second.shape, bars: ground.bars).values.sorted(); if each.count > 3 { let middle = each[each.count / 2]; values[side, default: []] += each.map { abs($0 - middle) } }
        }
    }
}
print("pieces \(own); a playing beside itself has a place in \(selfs); notes behind the last bar in \(behind)")
for (side, count) in found.sorted(by: { $0.key.rawValue < $1.key.rawValue }) { print("two bars changed in \(side): first on the list in \(count.0) of \(count.1)") }
print("four bars alone are found at their place in \(part.0) of \(part.1)")
print("two pianists: places in the middle \(pairs.sorted()[pairs.count / 2]) of \(pairs.count) pairs, by side \(sides)")
for (side, all) in values { let s = all.sorted(); print("bar by bar two pianists differ in \(side): half \(String(format: "%.2f", s[s.count / 2])), a quarter more than \(String(format: "%.2f", s[s.count * 3 / 4])), a tenth more than \(String(format: "%.2f", s[s.count * 9 / 10]))") }
print("laying one playing takes \(String(format: "%.2f", times.sorted()[times.count / 2])) s in the middle, \(String(format: "%.2f", times.max() ?? 0)) s at most")
