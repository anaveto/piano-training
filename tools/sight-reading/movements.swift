// What the app makes of whole scores: one path of a MusicXML file a line in, one line of JSON out, in the same order. make-wholes.py runs it.
//   tools/session/build.sh OUT tools/sight-reading/movements.swift -O
//   movements < PATHS.txt > SCORES.jsonl
// Behind a path, after a tab, may stand tempos that the page does not show, {bar from 0: quarters a minute}: each holds from the beginning of its bar on, as a sign without words, and after the signs there.
// {"path", "bars", "movements": [...]} or {"path", "unread": why}. Of each movement (Sheet.movements): "first" bar from 0, "bars", "name"; "played" and "once": seconds at the written tempo
// with the repeats as they are printed (Sheet.order) and with each bar once; "order": how many bars are played; "tempo": quarters a minute at its beginning (Sheet.speed); "speeds": [bar, quarters a minute] where a sign says so or that changes; "signed": whether a
// sign of its own first bar says so; "words": what stands above that bar; "sharps", "minor", "beats", "unit", "changes" (the metre, inside), "swing" (0 to 3 as in a .scores file),
// "right" and "left": the lowest and the highest key of each hand, [127, 0] without notes.
import Foundation
import os

let log = Logger(OSLog.disabled)

setvbuf(stdout, nil, _IOLBF, 0)

/// The seconds of these bars, each at the tempo that holds at its beginning, as PieceTurns.swift reckons them.
func seconds(_ bars: [Int], _ sheet: Sheet, _ speeds: [Double]) -> Double { bars.reduce(0) { $0 + Double(sheet.ticks(of: $1)) / speeds[$1] } / 8 }

func look(_ line: String) -> [String: Any] {
    let asked = line.split(separator: "\t", maxSplits: 1).map(String.init), path = asked[0]
    guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else { return ["path": path, "unread": "no such file"] }
    var sheet: Sheet
    do { sheet = try Sheet(file: data) } catch { return ["path": path, "unread": "\(error)"] }
    if asked.count > 1 {
        for (bar, tempo) in (try? JSONDecoder().decode([String: Double].self, from: Data(asked[1].utf8))) ?? [:] {
            guard let bar = Int(bar), sheet.bars.indices.contains(bar) else { return ["path": path, "unread": "no bar \(bar) for a tempo"] }
            sheet.bars[bar].signs = (sheet.bars[bar].signs ?? []) + [Sheet.Sign(name: "tempo", number: Int(tempo.rounded()), staff: 0, tick: 0, text: "")]
        }
    }
    func says(_ bar: Int, _ at: (Int) -> Bool) -> Bool { (sheet.bars[bar].signs ?? []).contains { $0.speed != nil && at($0.tick) } }
    let speeds = sheet.bars.indices.map(sheet.speed(at:))
    let movements = sheet.movements.map { own -> [String: Any] in
        let order = sheet.order(own), first = sheet.bars[own.lowerBound], time = sheet.time(at: own.lowerBound), signs = (first.signs ?? []).filter { $0.tick == 0 }
        var hands = [(127, 0), (127, 0)], swings = Set<Int>()
        for bar in own {
            for voice in sheet.bars[bar].voices { for event in voice.events where !event.marks.contains("cue") { for pitch in event.pitches {
                let hand = pitch.isAcross ? 1 - voice.staff : voice.staff
                hands[hand] = (min(hands[hand].0, pitch.key), max(hands[hand].1, pitch.key))
            } } }
            swings.insert(sheet.swing(at: bar))
        }
        return ["first": own.lowerBound, "bars": own.count, "name": sheet.name(ofMovement: own) ?? "", "played": seconds(order, sheet, speeds), "once": seconds(Array(own), sheet, speeds), "order": order.count,
                "tempo": speeds[own.lowerBound], "speeds": own.filter { $0 == own.lowerBound || speeds[$0] != speeds[$0 - 1] || says($0) { $0 == 0 } || says($0 - 1) { $0 > 0 } }.map { [Double($0), speeds[$0]] }, "signed": signs.contains { $0.speed != nil }, "words": signs.filter { ["tempo", "words", "movement", "metronome"].contains($0.name) }.compactMap(\.text),
                "sharps": sheet.sharps(at: own.lowerBound), "minor": sheet.isMinor, "beats": time.beats, "unit": time.unit, "changes": own.contains { sheet.time(at: $0).ticks != time.ticks || sheet.time(at: $0).unit != time.unit },
                "swing": swings == [0] ? 0 : swings.count > 1 ? 3 : swings == [8] ? 1 : 2, "right": [hands[0].0, hands[0].1], "left": [hands[1].0, hands[1].1]]
    }
    return ["path": path, "bars": sheet.bars.count, "tempo": sheet.tempo, "movements": movements]
}

while let line = readLine() {
    autoreleasepool {
        let out = try! JSONSerialization.data(withJSONObject: look(line), options: [.sortedKeys, .withoutEscapingSlashes])
        print(String(decoding: out, as: UTF8.self))
    }
}
