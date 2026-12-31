// Lays every performance of a file on its score and says how well it fits: tools/performances/make.py leaves out what does not.
//   lay-performances PERFORMANCES.data REPERTOIRE.pieces [PREFIX] > shares.tsv     PREFIX: what stands before the names of a shelf, "own-"
//   tools/session/build.sh lay-performances tools/lay-performances.swift -O
import Foundation
import os

let log = Logger(subsystem: "lay", category: "lay")
let store = Performances(URL(fileURLWithPath: CommandLine.arguments[1])), file = try! Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]), options: .mappedIfSafe)
struct Entry: Decodable { let id: String, offset: Int, length: Int }
let length = Int(UInt32(littleEndian: file.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self) })), entries = Dictionary(uniqueKeysWithValues: try! JSONDecoder().decode([Entry].self, from: file[8..<8 + length]).map { ((CommandLine.arguments.count > 3 ? CommandLine.arguments[3] : "") + $0.id, $0) })
let lock = NSLock()
/// The other numbers of the same set: a source may have two of them the wrong way round.
func others(_ piece: String) -> [String] {
    guard !piece.hasPrefix("own-"), let end = piece.range(of: "-m?[0-9]+$", options: .regularExpression) else { return [] }
    let set = String(piece[..<end.lowerBound])
    return entries.keys.filter { name in name != piece && name.range(of: "-m?[0-9]+$", options: .regularExpression).map { String(name[..<$0.lowerBound]) == set } == true }.sorted()
}
func ground(_ piece: String) -> Ground? {
    guard let entry = entries[piece], let text = try? (Data(file[entry.offset..<entry.offset + entry.length]) as NSData).decompressed(using: .lzma) as Data else { return nil }
    return (try? Sheet(file: text)).map(Ground.init)
}
DispatchQueue.concurrentPerform(iterations: store.all.count) { index in
    let (piece, performances) = Array(store.all)[index]
    guard let own = ground(piece) else { lock.withLock { print("\(piece)\t-\tno score") }; return }
    var misfits: [Performance] = []
    func lay(_ performance: Performance, _ piece: String, _ notes: [Sheet.Sounding], onlyIfFits: Bool = false) {
        guard let strokes = try? store.strokes(performance) else { return }
        let laid = Laid(strokes, on: notes)
        let all = laid.map { Double($0.pairs.count) / Double(max(1, notes.count)) } ?? 0, own = laid.map { Double($0.pairs.count) / Double(max(1, strokes.count)) } ?? 0
        if onlyIfFits { guard laid?.share ?? 0 >= 0.85, all >= 0.6 else { return } } else if laid?.share ?? 0 < 0.5 { misfits.append(performance) }
        lock.withLock { print("\(piece)\t\(performance.id)\t\(String(format: "%.3f\t%.3f\t%.3f\t%d\t%d\t%.2f\t%.2f", laid?.share ?? 0, all, own, notes.count, strokes.count, laid.map { $0.time(at: $0.range.lowerBound) } ?? 0, laid.map { $0.time(at: $0.range.upperBound) } ?? 0))") }
    }
    for performance in performances { lay(performance, piece, own.notes) }
    if !misfits.isEmpty { for other in others(piece) { if let ground = ground(other) { for performance in misfits { lay(performance, other, ground.notes, onlyIfFits: true) } } } }
}
/// Without a score: on the recording that takes its place, which may be the only one.
let solos = store.solos.filter { $0.key.hasPrefix("classical/") }.sorted { $0.key < $1.key }
DispatchQueue.concurrentPerform(iterations: solos.count) { index in
    let (piece, performances) = solos[index]
    guard let lead = performances.first(where: { $0.ground == nil }), let notes = (try? store.strokes(lead)).map(Ground.init)?.notes else { return }
    lock.withLock { print("\(piece)\t\(lead.id)\t1.000\t1.000\t1.000\t\(notes.count)\t\(notes.count)\t0\t\(notes.last!.on)") }
    for performance in performances where performance.ground == lead.id {
        guard let strokes = try? store.strokes(performance), let laid = Laid(strokes, on: notes) else { continue }
        lock.withLock { print("\(piece)\t\(performance.id)\t\(String(format: "%.3f\t%.3f\t%.3f\t%d\t%d\t%.2f\t%.2f", min(0.999, laid.share), Double(laid.pairs.count) / Double(max(1, notes.count)), Double(laid.pairs.count) / Double(max(1, strokes.count)), notes.count, strokes.count, laid.time(at: laid.range.lowerBound), laid.time(at: laid.range.upperBound)))") }
    }
}
