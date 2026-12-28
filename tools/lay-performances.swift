// Lays every performance of a file on its score and says how well it fits: tools/performances/make.py leaves out what does not.
//   lay-performances PERFORMANCES.data REPERTOIRE.pieces [PREFIX] > shares.tsv     PREFIX: what stands before the names of a shelf, "own-"
import Foundation
import os

let log = Logger(subsystem: "lay", category: "lay")
let store = Performances(URL(fileURLWithPath: CommandLine.arguments[1])), file = try! Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]), options: .mappedIfSafe)
struct Entry: Decodable { let id: String, offset: Int, length: Int }
let length = Int(UInt32(littleEndian: file.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self) })), entries = Dictionary(uniqueKeysWithValues: try! JSONDecoder().decode([Entry].self, from: file[8..<8 + length]).map { ((CommandLine.arguments.count > 3 ? CommandLine.arguments[3] : "") + $0.id, $0) })
let lock = NSLock()
DispatchQueue.concurrentPerform(iterations: store.all.count) { index in
    let (piece, performances) = Array(store.all)[index]
    guard let entry = entries[piece], let text = try? (Data(file[entry.offset..<entry.offset + entry.length]) as NSData).decompressed(using: .lzma) as Data, let sheet = try? Sheet(file: text) else { print("\(piece)\t-\tno score"); return }
    let notes = Ground(sheet).notes
    for performance in performances {
        guard let strokes = try? store.strokes(performance) else { continue }
        let laid = Laid(strokes, on: notes)
        let all = laid.map { Double($0.pairs.count) / Double(max(1, notes.count)) } ?? 0, own = laid.map { Double($0.pairs.count) / Double(max(1, strokes.count)) } ?? 0
        lock.withLock { print("\(piece)\t\(performance.id)\t\(String(format: "%.3f\t%.3f\t%.3f\t%d\t%d", laid?.share ?? 0, all, own, notes.count, strokes.count))") }
    }
}
