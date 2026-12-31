// Of each score of a list: bars in which a voice is longer than the bar, notes that begin behind its end, and notes of the file that are not at their time.
//   tools/session/build.sh OUT tools/check-late.swift -O
//   check-late LIST PART PARTS     LIST: a file with one path to a MusicXML file on each line
import Foundation

func struck(_ root: Node) -> [[String]] {
    let all = root.all("part"), piano = all.first { $0.every("staves").contains { Int($0.text) == 2 } }, parts = piano.map { [$0] } ?? Array(all.prefix(2))
    var out: [[String]] = []
    for part in parts {
        var divisions = 1.0, sounds = 0
        for (number, bar) in part.all("measure").enumerated() {
            if out.count <= number { out.append([]) }
            var now = 0.0, last = 0.0
            for e in bar.children {
                let length = (Double(e.text("duration") ?? "") ?? 0) * 480 / divisions
                switch e.name {
                case "attributes":
                    if let own = Double(e.text("divisions") ?? "") { divisions = own }
                    if let own = e.first("transpose") { sounds = (own.number("chromatic") ?? 0) + 12 * (own.number("octave-change") ?? 0) }
                case "backup": now -= length
                case "forward": now += length
                case "note":
                    if e.attributes["print-object"] == "no" { if e.first("chord") == nil, e.first("grace") == nil { last = now; now += length }; break }
                    let isChord = e.first("chord") != nil, at = max(0, isChord ? last : now), isGrace = e.first("grace") != nil
                    if let step = e.text("pitch/step"), let octave = Int(e.text("pitch/octave") ?? ""), !isGrace {
                        out[number].append("\(Int((at / 4).rounded())):\(12 * (octave + 1) + [0, 2, 4, 5, 7, 9, 11][Music.letters.firstIndex(of: step)!] + (e.number("pitch/alter") ?? 0) + sounds)")
                    }
                    if !isChord, !isGrace { last = now; now += length }
                default: break
                }
            }
        }
    }
    return out
}
let paths = given(try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)).split(separator: "\n").map(String.init), part = given(Int(CommandLine.arguments[2]), "PART is no number"), parts = given(Int(CommandLine.arguments[3]), "PARTS is no number")
setvbuf(stdout, nil, _IOLBF, 0)
for (index, path) in paths.enumerated() where index % parts == part && path.hasSuffix("xml") {
    autoreleasepool {
        let name = path.split(separator: "/").suffix(2).joined(separator: "/")
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)), let sheet = try? Sheet(file: data), let root = Node.read(data) else { print("\(name)\t0\t0\t0\t0\t"); return }
        let truth = struck(root)
        var long: [Int] = [], behind = 0, wrong: [Int] = [], count = 0
        for (number, bar) in sheet.bars.enumerated() {
            let whole = sheet.ticks(of: number)
            var mine: [String] = [], isLong = false
            for voice in bar.voices {
                let starts = Sheet.starts(voice.events, bar: whole)
                if starts.last! > whole + 15 { isLong = true }
                for (event, start) in zip(voice.events, starts) where !event.isGrace && !event.pitches.isEmpty {
                    count += event.pitches.count
                    if start >= whole { behind += event.pitches.count }
                    mine += event.pitches.map { "\(Int((Double(start) / 4).rounded())):\($0.key)" }
                }
            }
            if isLong { long.append(number + 1) }
            if number < truth.count {
                // One quarter of a 64th more or less is rounding.
                let near = Set(mine.flatMap { own -> [String] in let p = own.split(separator: ":"), at = Int(p[0])!; return (-3...3).map { "\(at + $0):\(p[1])" } })
                if truth[number].contains(where: { !near.contains($0) }) { wrong.append(number + 1) }
            }
        }
        print("\(name)\t\(sheet.bars.count)\t\(count)\t\(long.count)\t\(behind)\t\(wrong.count)\t\(long.map(String.init).joined(separator: " "))\t\(wrong.map(String.init).joined(separator: " "))")
    }
}
