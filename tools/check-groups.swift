// Checks the groups (triplets and the like) of pages that were read from pictures against their typed scores.
//   tools/draw-groups.py FOLDER; a picture of each page, and what the photo reader writes of it (tools/photo-reader)
//   tools/session/build.sh OUT tools/check-groups.swift
//   check-groups LIST [RIGHT]     LIST: lines of NAME, picture, what the reader wrote and typed score, with tabs between; RIGHT: so many of a hundred
//   groups at least are read with their number and the length of every note. LINES=1 prints each group that is not.     (Bravura.otf stands beside the program)
import Foundation
import ImageIO
import os
let log = Logger(subsystem: "check", category: "check")
setvbuf(stdout, nil, _IOLBF, 0)
var failed = 0
func check(_ right: Bool, _ what: String) {
    if !right { failed += 1 }
    print(right ? "ok  " : "BAD ", what)
}

/// The notes and rests of a bar that are in groups of this number, by staff.
struct Group: Hashable { let staff: Int, number: Int, lengths: [Sheet.Length] }
func groups(_ bar: Sheet.Bar) -> Set<Group> {
    var out = Set<Group>()
    for voice in bar.voices { for (number, own) in Dictionary(grouping: voice.events.filter { $0.gap == nil && !$0.isGrace && $0.length.isTuplet }, by: \.length.actual) { out.insert(Group(staff: voice.staff, number: number, lengths: own.map(\.length))) } }
    return out
}

let arguments = CommandLine.arguments, least = arguments.count > 2 ? Double(arguments[2])! : 0
var printed = 0, right = 0, named = 0, more = 0, off = 0, bars = 0
for line in try String(contentsOfFile: arguments[1], encoding: .utf8).split(separator: "\n").map({ $0.components(separatedBy: "\t") }) {
    guard line.count == 4, let image = CGImageSourceCreateWithURL(URL(fileURLWithPath: line[1]) as CFURL, nil).flatMap({ CGImageSourceCreateImageAtIndex($0, 0, nil) }), let ink = ScanInk(image),
          let file = FileManager.default.contents(atPath: line[2]), var sheet = try? Sheet(file: file), let typed = FileManager.default.contents(atPath: line[3]).flatMap({ try? Sheet(file: $0) }) else { check(false, "no files for \(line[0])"); continue }
    sheet.repairRhythm { ScanSigns.groups(in: &$0, ink: ink, picture: image).groups }
    let pairs = KnownPiece.bars(sheet, typed).pairs, own = (printed, right, more)
    check(pairs.count == typed.bars.count, "\(line[0]): \(pairs.count) of \(typed.bars.count) bars found again")
    for (read, bar) in pairs.sorted(by: { $0.key < $1.key }) {
        let found = groups(sheet.bars[read]), wanted = groups(typed.bars[bar])
        (bars, printed, right, more) = (bars + 1, printed + wanted.count, right + wanted.intersection(found).count, more + found.subtracting(wanted).count { one in !wanted.contains { $0.staff == one.staff && $0.number == one.number } })
        named += wanted.count { one in found.contains { $0.staff == one.staff && $0.number == one.number } }
        if abs(sheet.excess(read)) > 1 { off += 1 }
        if ProcessInfo.processInfo.environment["LINES"] != nil { for one in wanted.subtracting(found) { print("       bar \(bar + 1), staff \(one.staff): \(one.lengths.count) in a group of \(one.number); read:", found.filter { $0.staff == one.staff }.map { "\($0.lengths.count) in \($0.number)" }.joined(separator: ", ")) } }
    }
    print("     \(line[0]): \(right - own.1) of \(printed - own.0) groups, \(more - own.2) that are not printed")
}
print("\(bars) bars, \(printed) groups: \(right) right, \(named) with their number, \(more) that are not printed, \(off) bars that do not add up")
check(Double(right) >= least / 100 * Double(printed) && printed > 0, "\(right) of \(printed) groups are right")
print(failed == 0 ? "all right" : "\(failed) BAD")
exit(failed == 0 ? 0 : 1)
