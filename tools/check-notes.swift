// Whether the notes that the app writes down from sound are those that were played.
//   check-notes Transcriber.mlpackage SOUND NOTES.txt ...     NOTES.txt: a line "seconds key velocity" for each note, SOUND: any sound file
//   d=$(mktemp -d); cp tools/check-notes.swift $d/main.swift; { print 'import Foundation'; grep '^struct Stroke' PianoTraining/Alike.swift; } > $d/stroke.swift
//   swiftc -O -swift-version 5 -o check-notes $d/*.swift PianoTraining/NoteWriter.swift
import CoreML
import Foundation
import os

let log = Logger(subsystem: "notes", category: "notes")
let compiled = try! MLModel.compileModel(at: URL(fileURLWithPath: CommandLine.arguments[1])), writer = NoteWriter(compiled)!
for index in stride(from: 2, to: CommandLine.arguments.count - 1, by: 2) {
    let begin = Date(), sound = try! await NoteWriter.sound(URL(fileURLWithPath: CommandLine.arguments[index])), found = try! await writer.strokes(sound), took = -begin.timeIntervalSinceNow
    let played = try! String(contentsOfFile: CommandLine.arguments[index + 1], encoding: .utf8).split(separator: "\n").map { line -> (on: Double, key: Int, velocity: Double) in let x = line.split(separator: " ").compactMap { Double($0) }; return (x[0], Int(x[1]), x[2]) }
    // The two may begin at another second: the shift under which most notes agree.
    var shifts: [Int: Int] = [:]
    for a in played.prefix(60) { for b in found where b.key == a.key && abs(b.on - a.on) < 20 { shifts[Int(((b.on - a.on) * 20).rounded()), default: 0] += 1 } }
    let shift = Double(shifts.max { $0.value < $1.value }?.key ?? 0) / 20
    var used = Set<Int>(), pairs: [(Double, Double)] = [], late: [Double] = []
    for a in played {
        guard let hit = found.indices.filter({ !used.contains($0) && found[$0].key == a.key && abs(found[$0].on - shift - a.on) < 0.1 }).min(by: { abs(found[$0].on - shift - a.on) < abs(found[$1].on - shift - a.on) }) else { continue }
        used.insert(hit); pairs.append((a.velocity, Double(found[hit].velocity))); late.append(found[hit].on - shift - a.on)
    }
    let n = Double(pairs.count), (mx, my) = (pairs.map(\.0).reduce(0, +) / n, pairs.map(\.1).reduce(0, +) / n)
    let along = pairs.map { ($0.0 - mx) * ($0.1 - my) }.reduce(0, +) / sqrt(pairs.map { pow($0.0 - mx, 2) }.reduce(0, +) * pairs.map { pow($0.1 - my, 2) }.reduce(0, +)), middle = late.sorted()[late.count / 2]
    print(String(format: "%@: %.0f %% of %d notes found, %d too many, loudness goes along %.2f, time off by %.0f ms, %.0f s of sound in %.1f s", (CommandLine.arguments[index] as NSString).lastPathComponent, 100 * n / Double(played.count), played.count, found.count - used.count, along,
                 1000 * late.map { abs($0 - middle) }.sorted()[late.count / 2], Double(sound.count) / 16000, took))
}
