// Lead sheets: every tune with every way of playing in every key has chords of its symbols, under the tune and in reach of the hand; engraved,
// and played exactly, each one is right.
//   swiftc -O -swift-version 5 -I ../Verovio/include -L ../Verovio/macosx -o check-leads check-leads.swift(as main.swift) player.swift
//   no-passages.swift ../PianoTraining/{Lead,Harmony,Voicing,Quiz,Theory,TheoryOrder,KeyOrder,Harmonising,Solo,Sheet,SheetNotation,TechniqueNotation,Engraver,Passage,Swing,Expression,Bank,Music,Evenness,Push,Kept,Day,Shade,ChordTypes,ChordOrder,Technique,Leaps,TechniqueForms,Rhythm,Fingers,Fingering,FingerOrder,Wall}.swift; check-leads FILE.leads PART PARTS
// beside a folder `data`, see Engraver.swift.
import Foundation
import os

let log = Logger(subsystem: "check", category: "leads")
setvbuf(stdout, nil, _IOLBF, 0)
var bad: [String: Int] = [:]
func fail(_ kind: String, _ text: String) { bad[kind, default: 0] += 1; if bad[kind]! < 6 { print("BAD ", kind, text) } }

let part = Int(CommandLine.arguments[2])!, parts = Int(CommandLine.arguments[3])!
let book = LeadBook([URL(fileURLWithPath: CommandLine.arguments[1])])
if part == 0 { print("\(book.tunes.count) tunes, \(book.all.count) extracts, styles \(book.styles)") }
if part == 0 {
    // The whole songs: full bars, phrases that hold all notes, and each eight bars of one can be played.
    var songs = 0, lengths: [Int] = [], sizes: [Int] = [], ends = 0, unbuilt = 0, pieces = 0
    for tune in book.tunes {
        guard let song = tune.song else { continue }
        songs += 1; lengths.append(song.count)
        for (number, bar) in song.bars.enumerated() {
            let ticks = bar.n.map { $0[2] == 0 ? Double(song.whole) : 1920 / Double($0[2]) * (2 - pow(0.5, Double($0[3]))) * Double($0[5]) / Double($0[4]) }.reduce(0, +)
            if abs(ticks - Double(song.whole)) > 1 { fail("a bar of a song is not full", "\(tune.title) \(number): \(ticks) of \(song.whole)") }
        }
        let line = song.line, held = song.parts.map { part in line.filter { part.contains($0.start) }.count }
        sizes += held
        if held.reduce(0, +) != line.count || held.contains(where: { $0 < 3 }) { fail("phrases", "\(tune.title): \(held) of \(line.count)") }
        if song.changes.isEmpty || song.changes.contains(where: { $0.to <= $0.from }) { fail("chords of a song", tune.title) }
        if line.last!.end > song.count * song.whole { ends += 1 }
        for from in stride(from: 0, to: song.count, by: 8) {
            pieces += 1
            let own = song.extract(from..<min(song.count, from + 8), level: tune.level)
            if LeadExercise(tune, own, .left, sharps: song.sharps, tempo: 80) == nil { unbuilt += 1 }
        }
    }
    print("\(songs) whole songs of \(lengths.min()!) to \(lengths.max()!) bars; \(sizes.count) phrases of \(sizes.min()!) to \(sizes.max()!) notes, \(sizes.sorted()[sizes.count / 2]) in the middle; \(unbuilt) of \(pieces) parts of eight bars without a chord at their beginning, or without a left hand")
    if ends > 0 { fail("a song goes on after its last bar", "\(ends)") }
}
var built = 0, none: [LeadWay: Int] = [:], moves: [LeadWay: [Int]] = [:], lows: [LeadWay: (Int, Int)] = [:], some: [(Tune, Int, LeadWay, Int)] = []
for index in book.all.indices where index % parts == part {
    let (tune, extract) = (book.tunes[book.all[index].tune], book.all[index].extract), own = tune.extracts[extract], whole = 1920 * own.time[0] / own.time[1]
    // A bass note that the symbol names is the right key, and as many letters from the root as it is written.
    for change in own.bars.flatMap(\.c) {
        guard let bass = change.bass else { continue }
        let chord = Numeral(letter: change.letter, semitones: change.semitones, type: change.type)
        for sharps in -7...7 {
            let key = MusicKey(rawValue: sharps + (tune.minor ? 22 : 7)), low = chord.low(bass.letter, bass.semitones, in: key), root = chord.root(in: key)
            let home = 7 * sharps + (tune.minor ? 9 : 0), sound = Sheet.Pitch(step: low.letter, alter: low.alter).key
            if (sound - home - bass.semitones) % 12 != 0 { fail("bass of a symbol", "\(tune.title) \(sharps): \(Numeral.name(low))") }
            if (low.letter - root.letter - bass.letter + change.letter) % 7 != 0 { fail("letter of a bass", "\(tune.title) \(sharps): \(Numeral.name(root))/\(Numeral.name(low))") }
        }
    }
    for way in LeadWay.allCases {
        for sharps in -7...7 {
            guard let it = LeadExercise(tune, extract, way, sharps: sharps, tempo: 80) else { none[way, default: 0] += 1; continue }
            built += 1
            if it.sheet.bars.indices.contains(where: { it.sheet.excess($0) != 0 }) { fail("bars not full", "\(tune.title) \(way) \(sharps)") }
            // Each left hand over the time that it is held against the tune, and against its chord.
            var before: [Int] = []
            for (number, bar) in it.sheet.bars.enumerated() {
                let left = bar.voices.last!, begins = Sheet.starts(left.events, bar: whole)
                for (event, begin) in zip(left.events, begins) where !event.pitches.isEmpty {
                    let keys = event.pitches.map(\.key)
                    if keys.last! - keys[0] > 14 { fail("span", "\(tune.title) \(way) \(sharps): \(keys)") }
                    if event.pitches.contains(where: { abs($0.alter) > 2 }) { fail("sign", "\(tune.title) \(way) \(sharps)") }
                    let old = lows[way] ?? (99, 0); lows[way] = (min(old.0, keys[0]), max(old.1, keys.last!))
                    if !before.isEmpty, before.count == keys.count { moves[way, default: []].append(zip(before, keys).map { abs($0 - $1) }.reduce(0, +) / keys.count) }
                    before = keys
                    if way.group != .accompany {
                        let tune = bar.voices[0], from = Sheet.starts(tune.events, bar: whole), end = begin + Int(event.length.ticks)
                        for (other, at) in zip(tune.events, from) where at < end && at + Int(other.length.ticks) > begin {
                            // A line in the bass is struck anew at each beat, and what fills a gap belongs to its own chord.
                            if let low = other.pitches.first?.key, low <= keys.last! { fail("hands cross", "\(it.tune.title) bar \(number + 1) \(way) \(sharps): \(keys) under \(low)") }
                        }
                    }
                }
            }
            if (index / parts + sharps + 7 + LeadWay.allCases.firstIndex(of: way)! * 4) % 29 == 0 { some.append((tune, extract, way, sharps)) }
        }
    }
}
// The written lines: the walking bass has the root on each chord and comes to the next one by a step; what fills the gaps is of the chord and under the note that is held.
func bass(of symbol: String) -> Int? {
    let name = symbol.split(separator: "/").last.map(String.init) ?? symbol, own = name.first.map { "CDEFGAB".contains($0) } == true ? name : symbol
    guard let letter = own.first, let base = ["C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11][letter] else { return nil }
    return (base + own.dropFirst().prefix { $0 == "♯" || $0 == "♭" }.map { $0 == "♯" ? 1 : -1 }.reduce(0, +) + 12) % 12
}
var stroked = 0, cramped = 0, walked = 0, roots = 0, near = 0, filled = 0
for index in book.all.indices where index % (parts * 5) == part {
    let (tune, extract) = (book.tunes[book.all[index].tune], book.all[index].extract), whole = 1920 * tune.extracts[extract].time[0] / tune.extracts[extract].time[1]
    if let it = LeadExercise(tune, extract, .walking, sharps: 0, tempo: 80) {
        let line = it.sheet.bars.enumerated().flatMap { number, bar in zip(bar.voices.last!.events, Sheet.starts(bar.voices.last!.events, bar: whole)).map { (at: number * whole + $1, key: $0.pitches.first?.key ?? 0) } }
        for symbol in it.symbols {
            guard let place = line.firstIndex(where: { $0.at == symbol.tick }) else { fail("no bass", "\(tune.title): \(symbol.name)"); continue }
            walked += 1
            let bass = bass(of: symbol.name)
            if bass == nil || bass! == line[place].key % 12 { roots += 1 } else { fail("root", "\(tune.title) \(symbol.name): \(line[place].key)") }
            if place > 0, abs(line[place].key - line[place - 1].key) <= 2 { near += 1 }
        }
    }
    // The note behind a stroke is the left hand's lowest one, alone or with the chord over it, which stays under the tune.
    for way in [LeadWay.block, .guide, .left, .shell, .fills] {
        guard let it = LeadExercise(tune, extract, way, sharps: 0, tempo: 80) else { continue }
        let low = it.sheet.bars.enumerated().flatMap { number, bar in bar.voices.filter { $0.staff == 1 }.flatMap { voice in zip(voice.events, Sheet.starts(voice.events, bar: whole)).map { (at: number * whole + $1, key: $0.pitches.first?.key) } } }
        for symbol in it.symbols where symbol.name.contains("/") && !symbol.name.hasSuffix("6/9") {
            guard let place = low.first(where: { $0.at == symbol.tick && $0.key != nil }), let bass = bass(of: symbol.name) else { continue }
            stroked += 1
            if place.key! % 12 != bass {
                // Where no place under a low tune is left, the chord stays as it was.
                if [.left, .shell, .fills].contains(way) { cramped += 1 } else { fail("the note behind the stroke", "\(tune.title) \(way) \(symbol.name): \(place.key!)") }
            }
        }
    }
    if let plain = LeadExercise(tune, extract, .left, sharps: 0, tempo: 80), let it = LeadExercise(tune, extract, .fills, sharps: 0, tempo: 80) {
        // Notes that fill a gap do not repeat each other.
        let old = plain.sheet.bars.map { $0.voices[0].events.filter { !$0.pitches.isEmpty }.count }
        for (number, bar) in it.sheet.bars.enumerated() where bar.voices[0].events.filter({ !$0.pitches.isEmpty }).count > old[number] {
            let line = bar.voices[0].events.filter { $0.length.type == 8 }.compactMap(\.pitches.first?.key)
            if Set(line).count < 2 { fail("a gap filled with one note", "\(tune.title) bar \(number + 1): \(line)") }
        }
        filled += it.sheet.bars.map { $0.voices[0].events.filter { !$0.pitches.isEmpty }.count }.reduce(0, +) - plain.sheet.bars.map { $0.voices[0].events.filter { !$0.pitches.isEmpty }.count }.reduce(0, +)
    }
}
print("walking bass: \(roots) of \(walked) chords begin on their root, \(near) come by a step; \(filled) notes fill gaps; \(stroked) notes behind strokes, \(cramped) without room under the tune")
print("\(built) exercises; none for \(none.map { "\($0.key): \($0.value)" }.sorted())")
for way in LeadWay.allCases { let own = (moves[way] ?? [0]).sorted(); print("\(way.name): left hand on keys \(lows[way]!.0) to \(lows[way]!.1), a finger moves \(own[own.count / 2]) semitones, one of ten times more than \(own[own.count * 9 / 10])") }

/// `secret`: the notes of the chords are hidden, and are played an octave lower.
@MainActor func playedExactly(_ piece: Piece, _ settings: Settings, secret: Set<Int> = []) -> (Double, Int) {
    var tapping = Passage.Tapping(share: 100, pulse: 480)
    (tapping.secret, tapping.isAnywhere) = (secret, !secret.isEmpty)
    let passage = Passage(piece, settings, tempo: 80, extract: ("check", "", 0), tapping: tapping)
    passage.schedule(start: 100, tick: passage.pace)
    if secret.contains(where: passage.isSeen) { fail("hidden", "a chord is seen before it is played") }
    let chords = Set(secret.map { [piece.notes[$0].key, piece.notes[$0].start] })
    perform(passage, score(passage).map { press in
        let tick = Int(((press.on - passage.start) / passage.tick).rounded())
        return chords.contains([press.key, tick]) ? Press(key: press.key - 12, on: press.on, off: press.off) : press
    })
    passage.score(at: passage.end + 1)
    if !secret.allSatisfy(passage.isSeen) { fail("hidden", "a chord is hidden after it was played") }
    let own = passage.score
    return (own.count == 0 ? 0 : own.points / Double(own.count), passage.extras.count)
}

MainActor.assumeIsolated {
    let engraver = Engraver(fonts: URL(fileURLWithPath: "data"))!
    var settings = Settings(), played = 0, widest = 0, ledgers = 0
    settings.judgeRests = false
    for (tune, extract, way, sharps) in some {
        do {
            let own = LeadExercise(tune, extract, way, sharps: sharps, tempo: 80)!, piece = try own.sheet.engraved(engraver, flows: true).piece
            if piece.key != own.key { fail("key", "\(tune.title) \(way) \(sharps): \(piece.key.name)") }
            let chords = piece.notes.filter { own.isChord(staff: $0.staff, start: $0.start, key: $0.key) }.count
            if chords == 0, way != .walking { fail("no chord notes", "\(tune.title) \(way) \(sharps)") }
            let (share, extras) = playedExactly(piece, settings)
            if share < 1 || extras > 0 { fail("not right", "\(tune.title)/\(extract + 1) \(way) \(sharps): \(share), \(extras) wrong keys") }
            let secret = Set(piece.notes.indices.filter { own.isChord(staff: piece.notes[$0].staff, start: piece.notes[$0].start, key: piece.notes[$0].key) })
            // No ledger line stays where only hidden notes stand.
            for line in piece.lines {
                let heads = line.heads, seen = heads.filter { !secret.contains($0.note) }, seenBy = { (stroke: Piece.Stroke) in seen.contains { $0.x + 180 > min(stroke.x1, stroke.x2) && $0.x < max(stroke.x1, stroke.x2) } }
                // Half the bracket of a triplet may stand at the height of a ledger line; its number is next to it.
                let numbers = line.glyphs.filter { (0xE880...0xE889).contains($0.code) }
                for stroke in line.strokes where line.isLedger(stroke) && !numbers.contains(where: { abs($0.y - stroke.y1) < 180 && ($0.x > stroke.x1 - 400 && $0.x < stroke.x2 + 400) }) {
                    widest = max(widest, abs(stroke.x2 - stroke.x1)); ledgers += 1
                    if piece.hidden(under: stroke, in: line, heads, secret) == nil, !seenBy(stroke) {
                        fail("ledger line of a hidden note", "\(tune.title)/\(extract + 1) \(way) \(sharps): \(stroke), staves \(line.staves)")
                    }
                }
            }
            let hidden = playedExactly(piece, settings, secret: secret)
            if hidden.0 < 1 || hidden.1 > 0 { fail("octave lower not right", "\(tune.title)/\(extract + 1) \(way) \(sharps): \(hidden.0), \(hidden.1) wrong keys") }
            played += 1
        } catch { fail("engraving", "\(tune.title)/\(extract + 1) \(way) \(sharps): \(error)") }
    }
    print("\(played) of \(some.count) engraved and played; \(ledgers) ledger lines, the widest \(widest) of 180 a space")
}
print(bad.isEmpty ? "all checks passed" : "bad: \(bad)")
exit(bad.isEmpty ? 0 : 1)
