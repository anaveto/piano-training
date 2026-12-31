// Engraves music in all 15 keys as the app does and reads it back (Engraver.swift). One line of MusicXML in, one line out: "ok"; "lines" where a key needs more than one
// line, on which every note stands at its time; "wide" where these are not enough; or what is wrong with it. make-extracts.py runs it for every extract. With "parts" after
// the folder also on three and four staves.
//   swiftc -O -swift-version 5 -I ../../Verovio/include -L ../../Verovio/macosx -o check-extracts check-extracts.swift(as main.swift) and the files of ../../PianoTraining that tools/check-library.swift names; check-extracts ../../Verovio/data
import Foundation
import os

let log = Logger(OSLog.disabled)

setvbuf(stdout, nil, _IOLBF, 0)
let layouts = CommandLine.arguments.contains("parts") ? Music.Layout.allCases : [.two]
let engraver = Engraver(fonts: URL(fileURLWithPath: CommandLine.arguments[1]))!
/// When each note begins, its key and its hand; those that a tie holds on, ornaments and small notes left out.
func struck(_ root: Node) -> Set<[Int]> {
    var out: Set<[Int]> = [], total = 0
    for bar in root.all("part/measure") {
        var now = 0, last = 0, longest = 0
        for e in bar.children {
            switch e.name {
            case "note":
                let length = e.number("duration") ?? 0, begin = e.first("chord") != nil ? last : now
                if e.first("chord") == nil { (last, now) = (now, now + length) }
                if length > 0, e.first("cue") == nil, !e.all("tie").contains(where: { $0.attributes["type"] == "stop" }), let key = e.attributes["key"].flatMap(Int.init) { out.insert([total + begin, key, (e.number("staff") ?? 1) - 1]) }
            case "backup": now -= e.number("duration")!
            case "forward": now += e.number("duration")!
            default: break
            }
            longest = max(longest, now)
        }
        total += longest
    }
    return out
}
while let line = readLine() {
    var answer = "ok"
    autoreleasepool {
        guard let root = Node.read(Data(line.utf8)) else { return answer = "not read" }
        do {
            // The widest signatures first.
            for sharps in [-7, 7, -6, 6, -5, 5, -4, 4, -3, 3, -2, 2, -1, 1, 0] {
                let music = try Music(root: root).transposed(to: sharps)
                for layout in layouts {
                    let piece = try Sheet.engraved(music, layout, engraver, key: MusicKey(rawValue: sharps + 7))
                    guard piece.lines.count > 1 else { continue }
                    answer = "lines"
                    let sounds = struck(music.folded.root), heard = Set(piece.notes.filter { $0.key > 0 && $0.end > $0.start && $0.touch != .grace }.map { [$0.start, $0.key, $0.staff] })
                    if heard != sounds { throw Music.Unfit("other notes on two lines") }
                }
            }
        } catch is Engraver.Wide { answer = "wide" } catch { answer = "\(error)" }
    }
    print(answer)
}
