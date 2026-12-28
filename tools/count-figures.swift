// Which patterns of Scales and exercises the app's extracts have, hand by hand (Finds.swift, Figures.swift): the first step of tools/make-figures.py.
//   built as check-course.swift, in a folder with the app's .scores files but Masses.scores and Parts.scores, which are written for singers;
//   count-figures FOLDER PART PARTS OUT.json: the pieces of one part; one row for an extract:
//   [id, piece, style, level 1 to 10, sharps, notes of one hand in a beat at most, {"major:run": hands that have it (1 right, 2 left)}]
import Foundation
import os

let log = Logger(subsystem: "check", category: "figures")
@MainActor func go() throws {
    let arguments = CommandLine.arguments, part = Int(arguments[2])!, parts = Int(arguments[3])!, library = Library.shared
    var rows: [[Any]] = [], wrong = 0
    for index in library.extracts.indices where library.extracts[index].layout == .two && library.extracts[index].work % parts == part {
        let work = library.work(index), style = String(work.place.prefix { $0 != "/" })
        if ["Hymns", "Four parts"].contains(style) { continue }
        guard var sheet = try? Sheet(library.music(index).root), !sheet.bars.isEmpty else { wrong += 1; continue }
        sheet.isMinor = library.extracts[index].isMinor
        var hands: [String: Int] = [:]
        for staff in 0...1 { for name in sheet.figures(staff: staff) { hands[name, default: 0] |= 1 << staff } }
        let sharps = sheet.sharps(at: 0)
        rows.append([library.id(index), work.id, style, library.level(index, sharps: sharps), sharps, sheet.density, hands])
    }
    try JSONSerialization.data(withJSONObject: rows).write(to: URL(filePath: arguments[4]))
    print("part \(part) of \(parts): \(rows.count) extracts, \(wrong) not read, \(rows.filter { !($0[6] as! [String: Int]).isEmpty }.count) with a pattern")
}
try MainActor.assumeIsolated { try go() }
