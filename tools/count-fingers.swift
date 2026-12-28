// What a choice of fingers has to deal with in the app's extracts, hand by hand (Fingering.swift): the first step of tools/make-fingers.py.
//   built as check-course.swift, in a folder with the app's .scores files but Masses.scores and Parts.scores, which are written for singers;
//   count-fingers PRINTED.json EVERY PART PARTS OUT.json PianoTraining/Fingers-v1.bin: every so manieth extract, and all with printed fingers (tools/printed-fingers.py: {extract id: [[tick, key, staff, finger], ...]});
//   one row for a passage: [id, piece, style, level 1 to 10, sharps, density, stage, hands (1 right, 2 left, 3 both), first bar, bars, moments, printed fingers "1230|", what it needs]
import Foundation
import os

let log = Logger(subsystem: "check", category: "fingers")
@MainActor func go() throws {
    let arguments = CommandLine.arguments, every = Int(arguments[2])!, part = Int(arguments[3])!, parts = Int(arguments[4])!, library = Library.shared
    let printed = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(filePath: arguments[1]))) as! [String: [[Int]]], fingering = Fingering()
    guard let model = Fingers.Model(try Data(contentsOf: URL(filePath: arguments[6]))) else { fatalError("no network") }
    var rows: [[Any]] = [], wrong = 0, read = 0, times: [Double] = []
    for index in library.extracts.indices where library.extracts[index].layout == .two && library.extracts[index].work % parts == part {
        let work = library.work(index), style = String(work.place.prefix { $0 != "/" }), id = library.id(index)
        if ["Hymns", "Four parts"].contains(style) || printed[id] == nil && index % every != 0 { continue }
        guard let sheet = try? Sheet(library.music(index).root), !sheet.bars.isEmpty else { wrong += 1; continue }
        read += 1
        let sharps = sheet.sharps(at: 0), level = library.level(index, sharps: sharps), begins = sheet.begins
        var met: Set<String> = []
        // Two bars at a time, one after the other; hard pieces whole.
        for (first, count) in (sheet.bars.count < 3 ? [(0, sheet.bars.count)] : (0...sheet.bars.count - 2).map { ($0, 2) }) + (level >= 6 && sheet.bars.count > 2 ? [(0, sheet.bars.count)] : []) {
            let own = sheet.excerpt(first..<first + count), whole = Fingering.Line(own, .page, source: id, title: "", level: level, hand: nil)
            guard whole.isFit else { continue }
            var needs: [Set<Fingering.Stage>] = [[], []], single: [Fingering.Stage?] = [nil, nil]
            let start = ProcessInfo.processInfo.systemUptime, strikes = [0, 1].map { hand -> [Fingers.Strike] in
                var number = -1
                return Fingers.strikes(whole.moments[hand].flatMap { moment in moment.keys.indices.map { place in number += 1; return (id: number, key: moment.keys[place], start: moment.tick, end: max(moment.tick + 1, moment.ends[place]), isLeft: hand == 1, voice: 1) } },
                                       seconds: 60 / Double(fingering.tempo(whole)) / 480, bar: own.ticks(of: 0))
            }
            for hand in whole.hands {
                let fingers = Fingers.solve(strikes[hand], .init(), model)
                var number = -1
                let numbers = whole.moments[hand].map { $0.keys.map { _ in number += 1; return fingers[number] ?? 0 } }
                needs[hand] = Fingering.needs(whole.moments[hand], numbers, hand).reduce(into: []) { $0.formUnion($1) }
                single[hand] = Fingering.stage(whole.moments[hand], numbers, hand)
            }
            times.append(ProcessInfo.processInfo.systemUptime - start)
            func numbers(_ hands: [Int]) -> String {
                guard let all = printed[id] else { return "" }
                let text = [0, 1].map { hand in
                    !hands.contains(hand) ? "" : whole.moments[hand].map { moment in moment.keys.map { key in all.first { $0[0] == moment.tick + begins[first] && $0[1] == key && $0[2] == hand }.map { "\($0[3])" } ?? "0" }.joined() }.joined()
                }.joined(separator: "|")
                return text.filter { $0 != "0" && $0 != "|" }.count > 2 ? text : ""
            }
            func add(_ stage: Fingering.Stage, _ hands: [Int], _ needs: Set<Fingering.Stage>) {
                let text = numbers(hands), name = "\(stage.rawValue)\(hands)"
                // One passage of an extract for a stage, one more where fingers are printed.
                guard met.insert(name).inserted || !text.isEmpty && met.insert(name + "printed").inserted else { return }
                let line = Fingering.Line(own, stage, source: id, title: "", level: level, hand: hands.count > 1 ? nil : hands[0])
                rows.append([id, work.id, style, level, sharps, Int(line.density.rounded(.up)), stage.rawValue, hands.count > 1 ? 3 : hands[0] + 1, first, count, line.moments.map(\.count).max()!, text, needs.map(\.rawValue).sorted()])
            }
            if count < 3 {
                for hand in whole.hands { if let stage = single[hand], (4...24).contains(whole.moments[hand].count) { add(stage, [hand], needs[hand]) } }
                // Both hands have something to decide.
                if whole.hands.count > 1, whole.hands.allSatisfy({ whole.moments[$0].count > 3 && !needs[$0].isDisjoint(with: [.near, .place, .turn, .chords, .held, .octaves]) }), whole.count <= 40 { add(.both, [0, 1], needs[0].union(needs[1])) }
            }
            if level >= 6, whole.count > 11, whole.count <= 90, sheet.bars.count < 3 || count > 2 { add(.page, whole.hands, needs[0].union(needs[1])) }
        }
    }
    try JSONSerialization.data(withJSONObject: rows).write(to: URL(filePath: arguments[5]))
    times.sort()
    print("part \(part) of \(parts): \(read) extracts, \(wrong) not read, \(rows.count) passages, \(rows.filter { !($0[11] as! String).isEmpty }.count) with printed fingers; both hands of two bars solved in \(times[times.count / 2] * 1000) ms, the slowest in \(times.last! * 1000) ms")
}
try MainActor.assumeIsolated { try go() }
