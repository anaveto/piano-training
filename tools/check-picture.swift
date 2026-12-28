// What becomes of a picture after the reader: the sheet as the app shows it, for a comparison with the true text.
//   check-picture LIST FOLDER [plain]     LIST: lines of NAME, picture and what the reader wrote, with tabs between; FOLDER/NAME.json: the sheet.
//   plain: only as the reader's file gives it.     (Bravura.otf stands beside the program)
import Foundation
import ImageIO
import os

let log = Logger(subsystem: "check", category: "check")
setvbuf(stdout, nil, _IOLBF, 0)
let arguments = CommandLine.arguments, folder = URL(fileURLWithPath: arguments[2]), isPlain = arguments.count > 3
if ProcessInfo.processInfo.environment["TRACE"] != nil { ScanSigns.trace = { print("       ", $0) } }
for line in try String(contentsOfFile: arguments[1], encoding: .utf8).split(separator: "\n").map({ $0.components(separatedBy: "\t") }) {
    guard line.count == 3, let file = FileManager.default.contents(atPath: line[2]), var sheet = try? Sheet(file: file) else { print("BAD ", line[0], "is no sheet"); continue }
    let start = Date()
    if ProcessInfo.processInfo.environment["TURN"] != nil {
        guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: line[1]) as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { print("BAD ", line[0], "has no picture"); continue }
        print("ok  ", line[0], "turns for the picture as it is, and turned by 1, 2, 3:", (0...3).map { turns in String(ScanTurn.needed(turns == 0 ? image : ScanTurn.turned(image, turns)!)) }.joined(separator: " "), String(format: "%.2f s", Date().timeIntervalSince(start)))
        continue
    }
    if !isPlain {
        sheet.repairRhythm()
        guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: line[1]) as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { print("BAD ", line[0], "has no picture"); continue }
        sheet = ScanRepair.plain(sheet, file: file, picture: image).sheet
        let before = Date()
        if let ink = ScanInk(image) { print("     space", ink.space, "staves", ink.staves.map { "\(Int($0.middle)):\($0.clefs.map(\.sign).joined())" }.joined(separator: " ")); sheet = ScanSigns.added(to: sheet, ink: ink, picture: image) }
        print("     signs", String(format: "%.2f s", Date().timeIntervalSince(before)))
    }
    try JSONEncoder().encode(sheet).write(to: folder.appending(path: line[0] + ".json"))
    print("ok  ", line[0], sheet.bars.count, "bars", String(format: "%.2f s", Date().timeIntervalSince(start)))
}
