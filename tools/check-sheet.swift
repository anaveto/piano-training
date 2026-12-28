// Reads whole pieces from MusicXML and shows every bar: with all its notes, in its own key and another one; played exactly, all right.
//   swiftc -O -swift-version 5 -I ../Verovio/include -L ../Verovio/macosx -o check-sheet check-sheet.swift(as main.swift) player.swift
//   no-passages.swift ../PianoTraining/{Sheet,SheetSigns,Signs,SheetEdit,SheetNotation,TechniqueNotation,Engraver,Passage,Swing,Expression,Bank,Music,Evenness,Push,Kept,Day,Shade,ChordTypes,ChordOrder,Technique,Leaps,TechniqueForms,Rhythm,Harmony,Styles,Voicing,Quiz,Finding,Theory,TheoryOrder,KeyOrder,Harmonising,Solo,SoloSong,Ideas,SameTune,Song,Lead,Transposing,Sparing,Others,OwnVerdict,Performing,Fingers,Fingering,FingerOrder,Wall,Ticks,NoteLog,Statistics,Scale,Accompaniment,Notices,OwnChords,Library,Recall,Shift,SkillMap,Course,EarRows,Areas,FirstSteps,Pieces,Placement,Repertoire,Practice,Books,WorkTime,Figures,OwnPlaying,Slips,Returning}.swift; check-sheet PART PARTS FILE.musicxml...
// beside a folder `data`, see Engraver.swift.
import Foundation
import os

let log = Logger(OSLog.disabled)

/// Beginning in quarters and key of each note that is struck, bar by bar, straight from the file.
func struck(_ root: Node) -> [[String]] {
    let all = root.all("part"), piano = all.first { $0.every("staves").contains { Int($0.text) == 2 } }, parts = piano.map { [$0] } ?? Array(all.prefix(2))
    var out: [[String]] = []
    for part in parts {
        var divisions = 1.0
        for (number, bar) in part.all("measure").enumerated() {
            if out.count <= number { out.append([]) }
            var now = 0.0, last = 0.0
            for e in bar.children {
                let length = (Double(e.text("duration") ?? "") ?? 0) / divisions
                if let own = e.text("divisions"), e.name == "attributes" { divisions = Double(own)! }
                if e.name == "backup" { now -= length } else if e.name == "forward" { now += length }
                guard e.name == "note" else { continue }
                // A note that is not printed is silence, one before its bar stands at the bar's beginning.
                if e.first("cue") != nil || e.attributes["print-object"] == "no" { if e.first("chord") == nil, e.first("grace") == nil { (last, now) = (now, now + length) }; continue }
                let start = max(0, e.first("chord") != nil ? last : now)
                if e.first("chord") == nil, e.first("grace") == nil { (last, now) = (now, now + length) }
                guard let step = e.text("pitch/step"), e.first("grace") == nil, !e.all("tie").contains(where: { $0.attributes["type"] == "stop" }) else { continue }
                let key = 12 * (e.number("pitch/octave")! + 1) + ["C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11][step]! + (e.number("pitch/alter") ?? 0)
                out[number].append("\(Int((start * 120).rounded())):\(key)")
            }
        }
    }
    return out.map { $0.sorted() }
}

@MainActor func check(_ files: [String], _ part: Int, _ parts: Int) {
    let engraver = Engraver(fonts: URL(fileURLWithPath: "data"))!
    var bad: [String: [String]] = [:], pieces = 0, bars = 0, lines = 0, notes = 0, unread: [String] = [], time = 0.0, seconds: [Double] = []
    func expect(_ name: String, _ ok: Bool, _ what: @autoclosure () -> String) { if !ok { bad[name, default: []].append(what()) } }
    for (index, file) in files.enumerated() where index % parts == part {
        let name = String(URL(fileURLWithPath: file).lastPathComponent.prefix(40))
        guard let root = Node.read((try? Data(contentsOf: URL(fileURLWithPath: file))) ?? Data()) else { unread.append(name); continue }
        let sheet: Sheet
        do { sheet = try Sheet(root) } catch { unread.append("\(name): \(error)"); continue }
        pieces += 1
        expect("saved and read again", (try? JSONDecoder().decode(Sheet.self, from: JSONEncoder().encode(sheet))) == sheet, name)
        // Struck notes: those that no tie leads to.
        let truth = struck(root)
        for (number, bar) in sheet.bars.enumerated() where number < truth.count {
            let whole = sheet.ticks(of: number)
            var mine: [String] = []
            for voice in bar.voices { for (event, start) in zip(voice.events, Sheet.starts(voice.events, bar: whole)) where !event.isGrace { mine += event.pitches.map { "\(Int((Double(start) / 4).rounded())):\($0.key)" } } }
            // Up to 12 ticks beside it is the rounding of a file.
            let near = Set(mine.flatMap { own -> [String] in let own = own.split(separator: ":"); return (-3...3).map { "\(Int(own[0])! + $0):\(own[1])" } }), missing = truth[number].filter { !near.contains($0) }
            expect("every note of the file at its time", missing.isEmpty, "\(name) bar \(number + 1): \(missing.prefix(4)) of \(mine.prefix(12))")
        }
        // Four bars at a time, as a passage is, in the own key and in another one.
        for first in stride(from: 0, to: sheet.bars.count, by: 4) {
            let range = first..<min(sheet.bars.count, first + 4), passage = sheet.excerpt(range, after: true)
            for other in [false, true] {
                let sharps = other ? (index + first / 4) % 15 - 7 : passage.sharps(at: 0), began = ProcessInfo.processInfo.systemUptime
                do {
                    let moved = try passage.transposed(to: sharps), engraving = try moved.engraved(engraver), piece = engraving.piece
                    let took = ProcessInfo.processInfo.systemUptime - began
                    time += took
                    seconds.append(took)
                    bars += range.count
                    lines += engraving.lines.count
                    notes += piece.notes.count
                    expect("every note knows its place", piece.notes.indices.allSatisfy { i in
                        let spot = engraving.spots[i], event = moved.bars[spot.bar].voices[spot.voice].events[spot.event]
                        return spot.pitch.map { event.pitches[$0].key == piece.notes[i].key } ?? (piece.notes[i].key == 0)
                    }, "\(name) from \(first + 1)")
                    let own = Passage(piece, Settings(), tempo: 60)
                    own.schedule(start: 1000, tick: own.pace)
                    let mine = piece.notes.indices.filter { own.isPlayed($0) }.map { piece.notes[$0] }
                    let short = Set(mine.filter { note in note.touch == .staccato && !mine.contains { $0.key == note.key && $0.start == note.start && $0.touch != .staccato && $0.end >= note.end } }.map { [$0.key, Int(own.sounds($0.start).rounded())] })   // where it sounds: swung notes come later
                    let marks = perform(own, score(own).map { press in
                        short.contains([press.key, Int(((press.on - 1000) / own.tick).rounded())]) ? Press(key: press.key, on: press.on, off: (press.on + press.off) / 2) : press
                    })
                    let wrong = piece.notes.indices.filter { own.marks[$0] == .wrong || own.marks[$0] == .off }.prefix(3).map { "\(piece.notes[$0])" }
                    expect("played exactly: all right", marks[1...2] == [0, 0] && marks[4] == 0, "\(name) from \(first + 1) in \(sharps): \(marks) \(wrong)")
                } catch { expect("engraved", false, "\(name) from \(first + 1) in \(sharps): \(error)") }
            }
        }
    }
    seconds.sort()
    print("part \(part): \(pieces) pieces, \(bars) bars, \(lines) lines, \(notes) notes; \(unread.count) not read \(unread.prefix(6)); four bars in \(Int(1000 * time / Double(max(1, seconds.count)))) ms, the slowest \(Int(1000 * (seconds.last ?? 0)))")
    for (name, what) in bad.sorted(by: { $0.key < $1.key }) {
        say(false, "\(name): \(what.count)")
        // By what went wrong, with an example of each.
        for (kind, own) in Dictionary(grouping: what, by: { String($0.components(separatedBy: ": ").dropFirst().joined(separator: ": ").prefix(name == "engraved" ? 40 : 0)) }).sorted(by: { $0.value.count > $1.value.count }).prefix(12) { print("       \(own.count) \(kind) as \(own.prefix(name == "engraved" ? 60 : 3))") }
    }
}

let words = Array(CommandLine.arguments.dropFirst())
MainActor.assumeIsolated { check(Array(words.dropFirst(2)), Int(words[0])!, Int(words[1])!) }
