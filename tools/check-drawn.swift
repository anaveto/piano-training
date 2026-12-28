// Every score of a list, opened and drawn whole as the page of Pieces does it: which bars stay empty, which go over several lines.
//   check-drawn LIST PART PARTS     LIST: a file with one path to a MusicXML file on each line
// A line for each score: NAME, bars, the empty ones, why, those over several lines with their number, those that are not read back and why,
// the lines on which notes stand closer than their heads are wide, with the least distance in spaces, those with small notes left of the note before them,
// how many ticks the drawing is longer than the score, and what the file has more than the page: small notes, tremolos on one note and between two.
import Foundation
import os

let log = Logger(OSLog.disabled)
let engraver = Engraver(fonts: URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().appending(path: "data"))!
let paths = try! String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8).split(separator: "\n").map(String.init)
let part = Int(CommandLine.arguments[2])!, parts = Int(CommandLine.arguments[3])!
setvbuf(stdout, nil, _IOLBF, 0)

/// Those that are struck: one that is tied to the note before has no time of its own.
func struck(_ note: Piece.Note) -> Bool { note.touch != .grace && note.end > note.start }

/// The least distance between two notes of a staff that follow each other.
func least(_ line: Piece.Line, _ piece: Piece) -> Double {
    var least = Double.infinity
    for staff in 0...1 {
        let heads = Dictionary(grouping: line.heads.filter { piece.notes[$0.note].staff == staff && struck(piece.notes[$0.note]) }) { piece.notes[$0.note].start }.mapValues { $0.map(\.x).min()! }.sorted { $0.key < $1.key }
        for (a, b) in zip(heads, heads.dropFirst()) { least = min(least, Double(b.value - a.value) / Double(Engraver.space)) }
    }
    return least
}

/// How far right of the notes before it a small note stands, at least.
func small(_ line: Piece.Line, _ piece: Piece) -> Double {
    let heads = line.heads.map { (note: piece.notes[$0.note], x: $0.x) }, plain = heads.filter { struck($0.note) }
    return heads.filter { $0.note.touch == .grace }.compactMap { own in plain.filter { $0.note.staff == own.note.staff && $0.note.start < own.note.start }.map(\.x).max().map { Double(own.x - $0) / Double(Engraver.space) } }.min() ?? .infinity
}

/// Small notes and tremolos that the file prints and the page does not have; nothing where a file has more than one part.
func lost(_ data: Data, _ sheet: Sheet, _ made: Engraving) -> String {
    guard let root = (try? Zip.score(data)).flatMap(Node.read), root.all("part").count == 1 else { return "" }
    let notes = root.every("note").filter { $0.attributes["print-object"] != "no" && $0.first("pitch") != nil }
    func signs(_ type: String) -> Int { notes.filter { $0.all("notations/ornaments/tremolo").contains { ($0.attributes["type"] ?? "single") == type } }.count }
    let events = sheet.bars.flatMap(\.voices).map(\.events)
    let single = events.joined().filter { $0.marks.contains { $0.hasPrefix("tremolo-") && !$0.contains("to") } }.count
    let pairs = events.reduce(0) { sum, own in
        sum + zip(own, own.dropFirst()).filter { a, b in a.marks.contains { $0.hasPrefix("tremolo-to-") } && !a.isGrace && !a.pitches.isEmpty && a.length.type > 1 && !a.length.isTuplet && a.length == b.length && !b.isGrace && !b.pitches.isEmpty }.count
    }
    let left = [("small", notes.filter { $0.first("grace") != nil }.count - made.piece.notes.filter { $0.touch == .grace }.count), ("tremolo", signs("single") - single), ("tremolo to", signs("start") - pairs)]
    return left.filter { $0.1 != 0 }.map { "\($0.0) \($0.1)" }.joined(separator: ", ")
}

for (number, path) in paths.enumerated() where number % parts == part {
    let name = path.split(separator: "/").suffix(2).joined(separator: "/")
    autoreleasepool {
        do {
            let data = try Data(contentsOf: URL(fileURLWithPath: path)), sheet = try (path.hasSuffix(".json") ? JSONDecoder().decode(Work.self, from: data).sheet : Sheet(file: data)).fitted
            do {
                let made = try sheet.engraved(engraver, tolerant: true, flows: true)
                func list(_ all: [Int: String]) -> String { all.sorted { $0.key < $1.key }.map { "\($0.key + 1) \($0.value)" }.joined(separator: "; ") }
                let over = Dictionary(grouping: made.lines.map(\.lowerBound)) { $0 }.mapValues(\.count).filter { $0.value > 1 }
                func close(_ least: (Piece.Line, Piece) -> Double, _ bound: Double) -> String {
                    zip(made.lines, made.piece.lines).map { ($0, least($1, made.piece)) }.filter { $0.1 < bound }.map { "\($0.0.lowerBound + 1)-\($0.0.upperBound):\(String(format: "%.2f", $0.1))" }.joined(separator: " ")
                }
                print([name, "\(sheet.bars.count)", made.missing.sorted().map { String($0 + 1) }.joined(separator: " "), list(made.reasons), over.sorted { $0.key < $1.key }.map { "\($0.key + 1):\($0.value)" }.joined(separator: " "),
                       list(made.unread), close(least, 1), close(small, 0), made.piece.ticks == sheet.begins.last ? "" : "\(made.piece.ticks - (sheet.begins.last ?? 0))", lost(data, sheet, made)].joined(separator: "\t"))
            } catch { print("\(name)\t\(sheet.bars.count)\tnot shown\t\(error)") }
        } catch { print("\(name)\t0\tnot opened\t\(error)") }
    }
}
