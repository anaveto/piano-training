// Checks the plain corrections of a page that was read from a picture.
//   tools/session/build.sh OUT tools/check-scan.swift
//   check-scan LIST FOLDER     LIST: lines of NAME, picture and what the reader wrote, with tabs between; FOLDER/NAME.json: bar, place and key before
//   and after of every note, and the changes. LINES=1 prints the octave lines.     (Bravura.otf stands beside the program)
import Foundation
import ImageIO

var failed = 0
setvbuf(stdout, nil, _IOLBF, 0)
func check(_ right: Bool, _ what: String) {
    if !right { failed += 1 }
    print(right ? "ok  " : "BAD ", what)
}

func picture(_ path: String) -> CGImage? { CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) } }
func notes(_ sheet: Sheet) -> [(bar: Int, spot: CGPoint, key: Int)] {
    sheet.bars.enumerated().flatMap { bar, own in own.voices.flatMap { $0.events.flatMap { event in event.pitches.map { (bar, event.spot ?? .zero, $0.key) } } } }
}

let lines = given(try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)).split(separator: "\n").map { $0.components(separatedBy: "\t") }, folder = URL(fileURLWithPath: CommandLine.arguments[2])
var times: [Double] = [], count = 0, kinds: [String: Int] = [:]
for line in lines {
    guard line.count == 3, let image = picture(line[1]), let file = FileManager.default.contents(atPath: line[2]) else { check(false, "no files for \(line[0])"); continue }
    guard var sheet = try? Sheet(file: file) else { check(false, "\(line[0]) is no sheet"); continue }
    sheet.repairRhythm()
    let start = Date(), (new, changes, doubts) = ScanRepair.plain(sheet, file: file, picture: image)
    times.append(Date().timeIntervalSince(start))
    count += changes.count
    if ProcessInfo.processInfo.environment["LINES"] != nil, let ink = ScanInk(image) { for l in ScanRepair.octaveLines(ink) { print("       line from \(Int(l.from)) to \(Int(l.to)) at \(Int(l.y)), \(l.count) dots, \(l.octaves) \(l.isBelow ? "below" : "above")") } }
    for change in changes { kinds[change.kind.rawValue, default: 0] += 1 }
    // All taken back, in any order, is what it was; each one alone goes back and forth.
    let back = changes.reversed().reduce(new) { $1.undone(in: $0) }, mixed = changes.reduce(new) { $1.undone(in: $0) }
    if back != sheet { check(false, "\(line[0]): taken back, it is not what it was") }
    if notes(mixed).map(\.key) != notes(sheet).map(\.key) { print("    \(line[0]): the order in which they are taken back matters in \(zip(notes(mixed), notes(sheet)).count { $0.key != $1.key }) notes") }
    for change in changes where change.made(in: change.undone(in: new)) != new { check(false, "\(line[0]): \(change.words) does not come back alone") }
    // As a second page: 12 bars and 3000 points further.
    var second = sheet
    second.bars = Array(repeating: Sheet.Bar(), count: 12) + sheet.bars.map { bar in
        var bar = bar
        for voice in bar.voices.indices { for event in bar.voices[voice].events.indices { if let spot = bar.voices[voice].events[event].spot { bar.voices[voice].events[event].spot = CGPoint(x: spot.x, y: spot.y + 3000) } } }
        return bar
    }
    let later = changes.enumerated().map { $1.placed(after: 12, down: 3000, id: 100 + $0) }.reduce(second) { $1.made(in: $0) }
    if later.bars.dropFirst(12).map({ $0.voices.map { $0.events.map(\.pitches) } }) != new.bars.map({ $0.voices.map { $0.events.map(\.pitches) } }) { check(false, "\(line[0]): on a second page the changes are others") }
    if new.bars.count != sheet.bars.count || notes(new).count != notes(sheet).count { check(false, "\(line[0]): notes are lost") }
    if let low = notes(new).map(\.key).min(), let high = notes(new).map(\.key).max(), low < 21 || high > 108 { print("    \(line[0]): \(low) to \(high) is off the keyboard; as read \(notes(sheet).map(\.key).min()!) to \(notes(sheet).map(\.key).max()!)") }
    let out: [String: Any] = ["notes": zip(notes(sheet), notes(new)).map { [$0.bar, Int($0.spot.x), Int($0.spot.y), $0.key, $1.key] },
                              "changes": changes.map { ["kind": $0.kind.rawValue, "words": $0.words, "staff": $0.staff, "notes": $0.notes.map { [$0.bar, Int($0.spot.x), Int($0.spot.y), $0.rank] }] as [String: Any] },
                              "doubts": doubts.map { ["words": $0.words, "staff": $0.staff, "notes": $0.notes.map { [$0.bar, Int($0.spot.x), Int($0.spot.y), $0.rank] }] as [String: Any] }]
    given(try JSONSerialization.data(withJSONObject: out).write(to: folder.appending(path: line[0] + ".json")))
    print("    \(line[0]): \(changes.map(\.words).joined(separator: " ")) \(doubts.isEmpty ? "" : "Doubts: \(doubts.count)") \(String(format: "%.2f s", times.last!))")
}
check(!times.isEmpty, "\(times.count) pages, \(count) changes \(kinds.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }); seconds a page: \(times.sorted().dropFirst(times.count / 2).first.map { String(format: "%.2f", $0) } ?? "-"), at most \(String(format: "%.2f", times.max() ?? 0))")

// The smallest and what is no page.
func plain(_ width: Int, _ height: Int, _ gray: CGFloat) -> CGImage {
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
    context.setFillColor(gray: gray, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return context.makeImage()!
}
if let line = lines.first, let file = FileManager.default.contents(atPath: line[2]), let sheet = try? Sheet(file: file) {
    for (name, image) in [("1 x 1", plain(1, 1, 1)), ("white", plain(2000, 2600, 1)), ("black", plain(2000, 2600, 0)), ("a strip", plain(2600, 101, 1))] {
        let new = ScanRepair.plain(sheet, file: file, picture: image)
        check(new.sheet.bars.count == sheet.bars.count, "\(name): \(new.changes.count) changes, no crash")
    }
    check(ScanRepair.plain(sheet, file: Data("no music".utf8), picture: plain(500, 500, 1)).sheet == sheet, "a file that is none changes nothing")
}
print(failed == 0 ? "all right" : "\(failed) bad")
exit(failed == 0 ? 0 : 1)
