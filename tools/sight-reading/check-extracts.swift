// Engraves music in all 15 keys as the app does and reads it back (Engraver.swift). One line of MusicXML in, one line out: "ok", "wide", or
// what is wrong with it. make-extracts.py runs it for every extract. With "parts" after the folder also on three and four staves.
//   swiftc -O -swift-version 5 -I ../../Verovio/include -L ../../Verovio/macosx -o check-extracts check-extracts.swift(as main.swift) ../../PianoTraining/{Engraver,Bank,Music,Performing,ChordTypes,ChordOrder,Technique,Rhythm,Harmony,Voicing,Lead,Sheet,Finding}.swift; check-extracts ../../Verovio/data
import Foundation
import os

let log = Logger(OSLog.disabled)

setvbuf(stdout, nil, _IOLBF, 0)
let layouts = CommandLine.arguments.contains("parts") ? Music.Layout.allCases : [.two]
let engraver = Engraver(fonts: URL(fileURLWithPath: CommandLine.arguments[1]))!
while let line = readLine() {
    var answer = "ok"
    autoreleasepool {
        guard let root = Node.read(Data(line.utf8)) else { return answer = "not read" }
        do {
            // The widest signatures first.
            for sharps in [-7, 7, -6, 6, -5, 5, -4, 4, -3, 3, -2, 2, -1, 1, 0] {
                let music = try Music(root: root).transposed(to: sharps)
                for layout in layouts { _ = try engraver.engrave(music.opened(layout), exercise: 0, key: MusicKey(rawValue: sharps + 7)) }
            }
        } catch is Engraver.Wide { answer = "wide" } catch { answer = "\(error)" }
    }
    print(answer)
}
