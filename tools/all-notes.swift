// The notes of every score of the app, for tools/performances/match.py: one line for each with its name and ON:KEY in quarter notes.
//   all-notes REPERTOIRE.pieces > notes.tsv     built with the files that tools/lay-performances.swift needs
import Foundation
import os
let log = Logger(subsystem: "allnotes", category: "allnotes")
let file = try! Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]), options: .mappedIfSafe)
struct Entry: Decodable { let id: String, offset: Int, length: Int }
let length = Int(UInt32(littleEndian: file.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self) }))
for entry in try! JSONDecoder().decode([Entry].self, from: file[8..<8 + length]) {
    guard let text = try? (Data(file[entry.offset..<entry.offset + entry.length]) as NSData).decompressed(using: .lzma) as Data, let sheet = try? Sheet(file: text) else { FileHandle.standardError.write("no score \(entry.id)\n".data(using: .utf8)!); continue }
    print(entry.id, Ground(sheet).notes.map { String(format: "%.3f:%d", $0.on, $0.key) }.joined(separator: " "), separator: "\t")
}
