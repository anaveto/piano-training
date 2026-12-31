// What becomes of a picture after the reader: the sheet as the app shows it, for a comparison with the true text.
//   tools/session/build.sh OUT tools/check-picture.swift
//   check-picture LIST FOLDER [plain]     LIST: lines of NAME, picture and what the reader wrote, with tabs between; FOLDER/NAME.json: the sheet.
//   plain: only as the reader's file gives it.     (Bravura.otf stands beside the program)
import Foundation
import ImageIO

setvbuf(stdout, nil, _IOLBF, 0)
let arguments = CommandLine.arguments, folder = URL(fileURLWithPath: arguments[2]), isPlain = arguments.count > 3
if ProcessInfo.processInfo.environment["TRACE"] != nil { ScanSigns.traced = { print("       ", $0) } }
for line in given(try String(contentsOfFile: arguments[1], encoding: .utf8)).split(separator: "\n").map({ $0.components(separatedBy: "\t") }) {
    guard line.count == 3, let file = FileManager.default.contents(atPath: line[2]), var sheet = try? Sheet(file: file) else { print("BAD ", line[0], "is no sheet"); continue }
    let start = Date()
    if ProcessInfo.processInfo.environment["TURN"] != nil {
        guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: line[1]) as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { print("BAD ", line[0], "has no picture"); continue }
        print("     ", ScanTurn.needed(image).look)
        print("ok  ", line[0], "turns for the picture as it is, and turned by 1, 2, 3:", (0...3).map { turns in String(ScanTurn.needed(turns == 0 ? image : ScanTurn.turned(image, turns)!).turns) }.joined(separator: " "), String(format: "%.2f s", Date().timeIntervalSince(start)))
        continue
    }
    var read: Sheet?
    if !isPlain {
        sheet.repairRhythm()
        read = sheet
        guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: line[1]) as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { print("BAD ", line[0], "has no picture"); continue }
        // Computing time of each part, which does not depend on what else the Mac does.
        var last = clock()
        func took(_ part: String) { let now = clock(); if ProcessInfo.processInfo.environment["CPU"] != nil { print("     cpu", part, String(format: "%.2f", Double(now - last) / Double(CLOCKS_PER_SEC))) }; last = now }
        if ProcessInfo.processInfo.environment["CPU"] != nil { _ = ScanTurn.needed(image); took("turn") }
        let ink = ScanInk(image)
        took("ink")
        sheet = ScanRepair.plain(sheet, file: file, picture: image, ink: ink).sheet
        took("repair")
        let before = Date()
        if let ink { print("     space", ink.space, "staves", ink.staves.map { "\(Int($0.middle)):\($0.clefs.map(\.sign).joined())" }.joined(separator: " ")); let signs = ScanSigns.added(to: sheet, ink: ink, picture: image); sheet = signs.sheet; print("     pale", ink.isPale); signs.said.forEach { print("     said", $0) } }
        print("     signs", String(format: "%.2f s", Date().timeIntervalSince(before)))
    }
    if let read, ProcessInfo.processInfo.environment["SCORE"] != nil {
        // Bar, place and key of every note before and after, as check-scan writes them.
        func notes(_ sheet: Sheet) -> [(id: String, bar: Int, spot: CGPoint, key: Int)] {
            sheet.bars.enumerated().flatMap { bar, own in own.voices.enumerated().flatMap { v, voice in voice.events.flatMap { event in event.pitches.enumerated().map { ("\(bar) \(v) \(event.spot ?? .zero) \(event.isGrace) \($0.offset)", bar, event.spot ?? .zero, $0.element.key) } } } }
        }
        let after = Dictionary(notes(sheet).map { ($0.id, $0.key) }, uniquingKeysWith: { a, _ in a }), old = notes(read), known = Set(old.map(\.id))
        let out: [String: Any] = ["notes": old.map { [$0.bar, Int($0.spot.x), Int($0.spot.y), $0.key, after[$0.id] ?? -1] }, "changes": [], "added": notes(sheet).filter { !known.contains($0.id) }.map { [$0.bar, Int($0.spot.x), Int($0.spot.y), $0.key] }]
        given(try JSONSerialization.data(withJSONObject: out).write(to: folder.appending(path: line[0] + ".json")))
        print("ok  ", line[0], sheet.bars.count, "bars", old.count { after[$0.id] == nil }, "lost", (out["added"] as! [Any]).count, "added", String(format: "%.2f s", Date().timeIntervalSince(start)))
        given(try JSONEncoder().encode(sheet).write(to: folder.appending(path: line[0] + ".sheet")))
        continue
    }
    given(try JSONEncoder().encode(sheet).write(to: folder.appending(path: line[0] + ".json")))
    print("ok  ", line[0], sheet.bars.count, "bars", String(format: "%.2f s", Date().timeIntervalSince(start)))
}
