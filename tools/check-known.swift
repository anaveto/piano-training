// Checks what is known of a piece against pages that were read from pictures: the name, and the notes that it decides.
//   tools/session/build.sh OUT tools/check-known.swift
//   check-known LIST FOLDER [Identify.notes Repertoire.list]     LIST: lines of NAME, picture, what the reader wrote and the typed score, with tabs between;
//   FOLDER/NAME.json: the notes before and after, and the changes. WORDS=FILE: the lines of text of each page (work: scripts/identify/ocr.swift). (Bravura.otf stands beside the program)
import Foundation
import ImageIO

var failed = 0
setvbuf(stdout, nil, _IOLBF, 0)
func check(_ right: Bool, _ what: String) {
    if !right { failed += 1 }
    print(right ? "ok  " : "BAD ", what)
}
func worked() -> Double { Double(clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID)) / 1e9 }
func picture(_ path: String) -> CGImage? { CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) } }
/// Bar by bar: beginning, key, hand, length, step, alteration of each note.
func shown(_ sheet: Sheet) -> [[String: Any]] {
    sheet.bars.indices.map { bar in
        let own = sheet.bars[bar], whole = sheet.ticks(of: bar)
        return ["whole": whole, "excess": sheet.excess(bar), "odd": KnownPiece.isOdd(sheet, bar), "notes": own.voices.flatMap { voice -> [[Int]] in
            let starts = Sheet.starts(voice.events, bar: whole)
            return voice.events.enumerated().flatMap { place, event in event.pitches.map { [starts[place], $0.key, $0.isAcross ? 1 - voice.staff : voice.staff, event.isGrace ? 0 : starts[place + 1] - starts[place], $0.step, $0.alter, $0.isTied ? 1 : 0] } }
        }]
    }
}

let files = CommandLine.arguments, folder = URL(fileURLWithPath: files[2]), identifier = files.count > 4 ? Identifier(URL(fileURLWithPath: files[3])) : nil, list = PieceList(files.count > 4 ? URL(fileURLWithPath: files[4]) : nil)
var words: [String: [KnownPiece.Line]] = [:]
if let file = ProcessInfo.processInfo.environment["WORDS"] {
    for line in given(try String(contentsOfFile: file, encoding: .utf8)).split(separator: "\n") {
        guard let own = given(try JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any], let path = own["file"] as? String, let lines = own["lines"] as? [[String: Any]] else { continue }
        words[URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent] = lines.map { .init(text: $0["text"] as? String ?? "", x: $0["x"] as? Double ?? 0, y: $0["y"] as? Double ?? 0, height: $0["h"] as? Double ?? 0) }
    }
}
var pages = 0, changed = 0
for line in given(try String(contentsOfFile: files[1], encoding: .utf8)).split(separator: "\n").map({ $0.components(separatedBy: "\t") }) {
    guard let image = picture(line[1]), let file = FileManager.default.contents(atPath: line[2]), var sheet = try? Sheet(file: file) else { check(false, "\(line[0]) is not there"); continue }
    sheet.repairRhythm()
    let own = ScanRepair.plain(sheet, file: file, picture: image)
    let fixes = ScanFixes(own.changes, own.doubts, in: &sheet)
    // As the app reads: signs from the ink. NOSIGNS=1: without them.
    var unclear: [Sheet.Place] = []
    if ProcessInfo.processInfo.environment["NOSIGNS"] == nil, let ink = ScanInk(image) {
        let signs = ScanSigns.added(to: sheet, ink: ink, picture: image)
        (sheet, unclear) = (signs.sheet, signs.unclear)
        // A change that is made or taken back puts the signs of its bar in order.
        for bar in sheet.bars.indices { sheet.bars[bar].sortSigns() }
    }
    let typed = line.count > 3 ? FileManager.default.contents(atPath: line[3]).flatMap { try? Sheet(file: $0) } : nil
    var found = KnownPiece.Found(sheet: sheet, fixes: fixes), start = worked()
    if identifier != nil { found = KnownPiece.look(sheet, fixes, unclear, words: words[line[0]] ?? [], pictures: [], identifier: identifier, list: list) { _ in nil } }
    let named = worked() - start
    start = worked()
    if let typed {
        // NOTES=1: as if only the notes were known, without hands and lengths.
        let eyes = [KnownPiece.Eye(image)].compactMap { $0 }, own: (changes: [ScanRepair.Change], doubts: [ScanRepair.Change])
        if ProcessInfo.processInfo.environment["NOTES"] == nil { own = KnownPiece.compared(sheet, with: typed, eyes, first: 1000) } else {
            let notes = typed.sounding(tempo: 60).map { Identifier.Note(time: $0.on, key: $0.key, length: $0.off - $0.on) }
            own = KnownPiece.compared(sheet, with: KnownPiece.bars(sheet, notes: notes).sheet, eyes, first: 1000, hasLengths: false)
        }
        found.fixes.add(own.changes, to: &found.sheet)
        found.fixes.add(doubts: own.doubts)
    }
    if let typed, !unclear.isEmpty {
        let new = KnownPiece.strokes(sheet, unclear, known: typed, tops: [0], isBaroque: false), usual = [false, true].map { KnownPiece.strokes(sheet, unclear, known: Sheet(), tops: [0], isBaroque: $0) }
        func has(_ sheet: Sheet) -> String { unclear.map { sheet.bars[$0.bar].voices[$0.voice].events[$0.event].marks.contains("slash") ? "1" : "0" }.joined() }
        print("      strokes not clear in bars \(unclear.map { $0.bar + 1 }): read \(has(sheet)), by the score \(has(new)), without a score \(has(usual[0])), Baroque \(has(usual[1]))")
    }
    let compared = worked() - start, known = found.fixes.items.filter { $0.change.kind == .known && !$0.isDoubt }, marks = found.fixes.items.filter { $0.change.kind == .known && $0.isDoubt }
    (pages, changed) = (pages + 1, changed + known.count)
    print("PAGE \(line[0]): \(found.names.prefix(3).map { "\($0.composer): \($0.title)" }.joined(separator: " | ")) \(String(format: "%.1f s, %.1f s", named, compared))")
    for item in known { print("     ", item.words(in: found.sheet)) }
    for item in marks { print("      mark:", item.words(in: found.sheet)) }
    // Each taken back alone, and all of them, is what it was.
    var back = found
    for index in back.fixes.items.indices where back.fixes.items[index].change.kind == .known && back.fixes.items[index].isMade { back.fixes.toggle(index, in: &back.sheet) }
    if back.sheet.bars != sheet.bars { check(false, "\(line[0]): taken back, it is not what it was") }
    for index in found.fixes.items.indices where found.fixes.items[index].change.kind == .known && found.fixes.items[index].isMade {
        var one = found
        one.fixes.toggle(index, in: &one.sheet)
        let bar = found.fixes.items[index].change.bars.lowerBound
        if one.sheet.bars[bar] != sheet.bars[bar] || one.sheet.bars.indices.contains(where: { $0 != bar && one.sheet.bars[$0] != found.sheet.bars[$0] }) { check(false, "\(line[0]): bar \(bar + 1) does not go back alone") }
        one.fixes.toggle(index, in: &one.sheet)
        if one.sheet != found.sheet { check(false, "\(line[0]): bar \(bar + 1) does not come again") }
    }
    // Every mark taken by a tap.
    var tapped = found
    for index in tapped.fixes.items.indices where tapped.fixes.items[index].change.kind == .known && tapped.fixes.items[index].isDoubt { tapped.fixes.toggle(index, in: &tapped.sheet) }
    let out: [String: Any] = ["before": shown(sheet), "after": shown(found.sheet), "tapped": shown(tapped.sheet), "known": known.map { ["bar": $0.change.bars.lowerBound, "words": $0.change.words] as [String: Any] }]
    given(try JSONSerialization.data(withJSONObject: out).write(to: folder.appending(path: line[0] + ".json")))
}
check(pages > 0, "\(pages) pages, \(changed) bars changed")
print(failed == 0 ? "all right" : "\(failed) bad")
exit(failed == 0 ? 0 : 1)
