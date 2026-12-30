// The first steps of Sight reading: at every level in every key four full bars, each hand in its place on five notes, home at the end; engraved, and
// played exactly, each one is right. A beginner goes through all stages and comes out at the easiest extracts.
//   swiftc -O -swift-version 5 -I ../Verovio/include -L ../Verovio/macosx -o check-first check-first.swift(as main.swift) player.swift
//   ../PianoTraining/FirstSteps.swift and those of check-course.swift
// beside a folder `data`, see Engraver.swift; an empty folder as argument.
import Foundation
import os

let log = Logger(OSLog.disabled)
var bad = 0
func expect(_ name: String, _ ok: Bool, _ more: @autoclosure () -> String = "") { print(ok ? "ok  " : "BAD ", name, ok ? "" : more()); if !ok { bad += 1 } }

@MainActor func pieces() {
    let engraver = Engraver(fonts: URL(fileURLWithPath: "data"))!
    var wrong: [String] = [], count = 0, places: [FirstSteps.Stage: Set<Int>] = [:], times: Set<Int> = [], hands: [FirstSteps.Stage: Set<Int>] = [:], widest: [Int: (Int, Int)] = [:], seen: Set<String> = []
    var settings = Settings()
    settings.judgeRests = false
    for stage in FirstSteps.Stage.allCases {
        for key in (0..<30).map({ MusicKey(rawValue: $0) }) {
            for turn in 0..<12 {
                let level = (Double(stage.rawValue) + 0.5) / Double(FirstSteps.Stage.allCases.count), own = FirstSteps(level: level, key: key, seed: 1000 * key.rawValue + turn), sheet = own.sheet, name = "\(own.id) in \(key.name)"
                count += 1
                if own.stage != stage || own.sheet != sheet { wrong.append("\(name): not the same twice") }
                if sheet.bars.count != 4 || sheet.bars.indices.contains(where: { sheet.excess($0) != 0 }) { wrong.append("\(name): bars not full") }
                times.insert(sheet.bars[0].time!.beats)
                let scale = Set((key.isMinor ? [0, 2, 3, 5, 7] : [0, 2, 4, 5, 7]).map { ($0 + key.sharps * 7 + (key.isMinor ? 9 : 0) + 120) % 12 })
                var line: [Sheet.Pitch] = []
                for (number, bar) in sheet.bars.enumerated() {
                    for hand in 0...1 {
                        let notes = bar.voices[hand].events.flatMap(\.pitches)
                        if notes.isEmpty { continue }
                        hands[stage, default: []].insert(hand)
                        if hand == 0 || stage != .both { line += notes }
                        for note in notes {
                            if !scale.contains(note.key % 12) || abs(note.alter) > 1 && abs(key.sharps) < 6 { wrong.append("\(name): \(note.key)") }
                            let old = widest[hand] ?? (99, 0); widest[hand] = (min(old.0, note.key), max(old.1, note.key))
                        }
                    }
                    if stage == .both ? bar.voices.contains(where: { $0.events.allSatisfy { $0.pitches.isEmpty } }) : bar.voices.filter({ !$0.events.allSatisfy { $0.pitches.isEmpty } }).count != 1 { wrong.append("\(name): bar \(number + 1), hands") }
                }
                for hand in 0...1 {
                    let own = sheet.bars.flatMap { $0.voices[hand].events.flatMap(\.pitches) }.map(\.step)
                    if let low = own.min(), let high = own.max(), high - low > 4 { wrong.append("\(name): hand \(hand) leaves its place") }
                }
                // The hands stand an octave apart: between them the line goes by the letter alone.
                let steps = line.map { $0.step % 7 }, far = zip(steps, steps.dropFirst()).map { min(abs($0 - $1), 7 - abs($0 - $1)) }.max() ?? 0
                if far > stage.most { wrong.append("\(name): \(far) steps at once") }
                if zip(line, zip(line.dropFirst(), line.dropFirst(2))).contains(where: { $0.step % 7 == $1.0.step % 7 && $0.step % 7 == $1.1.step % 7 }) { wrong.append("\(name): three times the same") }
                if line.last!.key % 12 != ((key.sharps * 7 + (key.isMinor ? 9 : 0)) % 12 + 12) % 12 { wrong.append("\(name): ends on \(line.last!.key)") }
                places[stage, default: []].insert(Set(steps).count)
                seen.insert(line.map { "\($0.step)" }.joined(separator: " "))
                do {
                    let piece = try sheet.engraved(engraver).piece
                    if piece.key != key { wrong.append("\(name): signature of \(piece.key.name)") }
                    let passage = Passage(piece, settings, tempo: 60, extract: (own.id, FirstSteps.style, level))
                    passage.schedule(start: 100, tick: passage.pace)
                    let marks = perform(passage, score(passage)), result = passage.score
                    if result.points != Double(result.count) || result.count == 0 || marks[4] > 0 { wrong.append("\(name): played exactly \(result), \(marks)") }
                } catch { wrong.append("\(name): \(error)") }
            }
        }
    }
    expect("\(count) pieces, \(seen.count) lines, in \(times.sorted()) quarters; right hand \(widest[0]!), left hand \(widest[1]!)", wrong.isEmpty, "\(wrong.count), as \(wrong.prefix(6))")
    expect("notes and hands of each stage", places[.steps]!.max()! <= 3 && places[.five]!.contains(5) && hands.values.allSatisfy { $0 == [0, 1] }, "\(places) \(hands)")
    expect("three quarters only after the first stage", FirstSteps.Stage.allCases.allSatisfy { stage in (0..<60).contains { FirstSteps(level: (Double(stage.rawValue) + 0.5) / 5, key: MusicKey(rawValue: 7), seed: $0).sheet.bars[0].time!.beats == 3 } == (stage != .steps) })
}

/// Reads as well as `able` says, twenty per cent less right for each level above it; of the first steps as much for each stage of five.
@MainActor func readers(_ root: URL) {
    func share(_ level: Double, _ able: Double) -> Double { min(1, max(0.1, 0.85 - (level < 1 && able < 1 ? 0.5 : 0.2) * (level - able) + .random(in: -0.06...0.06))) }
    var day = 100
    for (able, gain) in [(0.1, 0.05), (0.5, 0.05), (1.5, 0), (5, 0)] {
        let course = Course(.keys, Settings(), root.appending(path: "reads-\(able)"))
        course.today = { day }
        course.begin()
        var asked = 0, stages: [Int] = [], own = able
        while course.isPlacing, asked < 50 {
            asked += 1
            let item = course.next()
            if let level = course.firstStep() { course.played(first: level, item, share: share(level, own)) } else {
                let level = max(1, course.level("Classical"))
                course.played(extract: "\(asked)", style: "Classical", level: level, item, share: share(level, own), staves: [1, 1], alone: false)
            }
        }
        let found = course.level("Classical")
        expect("reads \(able): the check-up says \((found * 10).rounded() / 10) after \(asked) exercises", abs(found - able) <= 0.7 && asked <= 10)
        guard gain > 0 else { continue }
        // Eight exercises a day; each that is not too easy makes the reader better.
        var first: Int?, rights: [Double] = []
        for turn in 0..<40 {
            day += 1
            for _ in 0..<8 {
                let item = course.next()
                guard let level = course.firstStep() else { first = first ?? turn; break }
                let right = share(level, own)
                rights.append(right)
                stages.append(FirstSteps(level: level, key: MusicKey(rawValue: 7), seed: 1).stage.rawValue)
                course.played(first: level, item, share: right)
                own += gain / 4
            }
            if first != nil { break }
        }
        expect("then the first extract comes on day \(first.map { "\($0 + 1)" } ?? "-"), stages \(Set(stages).sorted()), \(Int(100 * rights.reduce(0, +) / Double(max(1, rights.count)))) % right on average", first != nil && !stages.isEmpty)
    }
    var without = Settings()
    without.firstSteps = false
    let old = Course(.keys, without, root.appending(path: "without"))
    old.today = { day }
    old.begin()
    expect("switched off, the check-up begins with the easiest extracts", old.firstStep() == nil && old.placedLevel == 1)
}

MainActor.assumeIsolated { pieces(); readers(URL(fileURLWithPath: CommandLine.arguments[1])) }
print(bad == 0 ? "all checks passed" : "\(bad) bad")
exit(bad == 0 ? 0 : 1)
