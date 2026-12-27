// Progressions: every one with every voicing in every key has notes of its chords, in reach of the hands and near to each other; engraved,
// and played exactly, each one is right.
//   swiftc -O -swift-version 5 -I ../Verovio/include -L ../Verovio/macosx -o check-harmony check-harmony.swift(as main.swift) player.swift
//   ../PianoTraining/{Harmony,Voicing,Quiz,Theory,Harmonising,Solo,Sheet,SheetNotation,TechniqueNotation,Engraver,Passage,Expression,Bank,Music,Evenness,Push,Shade,ChordTypes,ChordOrder,Technique,Leaps,TechniqueForms,Rhythm,Lead}.swift; check-harmony PART PARTS
// beside a folder `data`, see Engraver.swift.
import Foundation
import os

let log = Logger(subsystem: "check", category: "harmony")
setvbuf(stdout, nil, _IOLBF, 0)
var bad = 0
func fail(_ text: String) { bad += 1; if bad < 30 { print("BAD ", text) } }

let part = CommandLine.arguments.count > 2 ? Int(CommandLine.arguments[1])! : 0, parts = CommandLine.arguments.count > 2 ? Int(CommandLine.arguments[2])! : 1
// Every chord that the app knows, alone, in every voicing: own progressions and tunes may have any of them.
if part == 0 {
    for type in ChordType.allCases {
        for key in (0..<30).map({ MusicKey(rawValue: $0) }) {
            let chord = Numeral(letter: 0, semitones: 0, type: type), root = chord.root(in: key), base = Sheet.Pitch(step: root.letter, alter: root.alter).key
            let tones = Set(type.intervals.map { ($0.semitones + base) % 12 })
            for voicing in Voicing.allCases {
                for mixed in [false, true] where !voicing.forms(type, mixed: mixed).isEmpty {
                    for under in [nil, [67]] {
                        guard let hands = voicing.voiced([chord], in: key, under: under, mixed: mixed)?.first else { if under == nil { fail("\(chord.symbol(in: key)) \(voicing): none") }; continue }
                        let all = hands.flatMap { $0 }
                        if all.isEmpty { fail("\(chord.symbol(in: key)) \(voicing): no notes") }
                        if [.root, .position, .close, .left].contains(voicing), let other = all.first(where: { !tones.contains($0.key % 12) }) { fail("\(chord.symbol(in: key)) \(voicing): \(other.key) is not of the chord") }
                        for hand in hands where hand.count > 1 && hand.last!.key - hand[0].key > 14 { fail("\(chord.symbol(in: key)) \(voicing): span \(hand.map(\.key))") }
                    }
                }
            }
        }
    }
    print("\(ChordType.allCases.count) chords in every voicing and key")
}
var count = 0, moves: [Voicing: [Int]] = [:], widest: [Voicing: (Int, Int, Int)] = [:]
for progression in Progression.all {
    for voicing in Voicing.allCases where voicing.suits(progression) {
        for key in progression.keys {
            for start in 0..<voicing.forms(progression.chords[0].type).count {
                guard let own = HarmonyExercise(progression, voicing, in: key, tempo: 60, start: start) else { fail("\(progression.title) \(voicing) \(key.name): none"); continue }
                count += 1
                let voiced = voicing.voiced(progression.chords, in: key, start: start)!
                for (chord, hands) in zip(progression.chords, voiced) {
                    let root = chord.root(in: key), base = Sheet.Pitch(step: root.letter, alter: root.alter).key
                    let tones = Set(chord.type.intervals.map { ($0.semitones + base) % 12 }), all = hands.flatMap { $0 }
                    // Rootless and fourths have the 9, 11 or 13 as well.
                    let more = [.rootless, .fourths, .spread].contains(voicing) ? Set([2, 5, 9, 1].map { ($0 + base) % 12 }) : voicing == .upper ? Set([2, 5, 6, 8, 9, 1, 3].map { ($0 + base) % 12 }) : []
                    for pitch in all where !tones.union(more).contains(pitch.key % 12) { fail("\(chord.symbol(in: key)) \(voicing): \(pitch.key)") }
                    for pitch in all where abs(pitch.alter) > 2 { fail("\(chord.symbol(in: key)) \(voicing): sign \(pitch.alter)") }
                    for hand in hands where hand.count > 1 && hand.last!.key - hand[0].key > 14 { fail("\(chord.symbol(in: key)) \(voicing): span \(hand.map(\.key))") }
                    let old = widest[voicing] ?? (99, 0, 0)
                    widest[voicing] = (min(old.0, all.map(\.key).min()!), max(old.1, all.map(\.key).max()!), max(old.2, hands.map { ($0.last?.key ?? 0) - ($0.first?.key ?? 0) }.max()!))
                }
                for (a, b) in zip(voiced, voiced.dropFirst()) {
                    let staff = a[0].isEmpty ? 1 : 0
                    moves[voicing, default: []].append(Voicing.movement(a[staff], b[staff]) / max(1, a[staff].count))
                }
                if own.sheet.bars.indices.contains(where: { own.sheet.excess($0) != 0 }) { fail("\(progression.title) \(voicing): bars not full") }
            }
        }
    }
}
if part == 0 {
    print("\(count) exercises, \(Progression.all.count) progressions, \(Harmony().items.count) items")
    for voicing in Voicing.allCases {
        let own = moves[voicing]!.sorted(), wide = widest[voicing]!
        print("\(voicing.name): keys \(wide.0) to \(wide.1), widest hand \(wide.2); a finger moves \(own[own.count / 2]) semitones, at most \(own.last!)")
    }
    for id in ["ii7-V7-Imaj7*2", "I-V-vi-IV"] { for voicing in Voicing.allCases where voicing.suits(Progression.named[id]!) {
        let key = MusicKey(rawValue: 7), all = voicing.voiced(Progression.named[id]!.chords, in: key)!
        print(id, voicing, all.map { $0.reversed().map { $0.map { "\(Music.letters[$0.step % 7])\($0.alter == 0 ? "" : $0.alter > 0 ? "♯" : "♭")\($0.step / 7)" }.joined(separator: " ") }.joined(separator: " | ") }.joined(separator: "   "))
    } }
    // Chosen by hand: each progression in all its keys, in every order.
    for order in Technique.Order.allCases {
        for own in Progression.all {
            var settings = Harmony()
            (settings.progressions, settings.order) = ([own.id], order)
            let keys = settings.list.map(\.key)
            if Set(keys) != Set(own.keys) || keys.count != 15 { fail("\(own.title) by hand, \(order): \(keys.count) keys") }
            if order == .fourths, keys.prefix(2).map(\.sharps) != (own.isMinor ? [-3, -4] : [0, -1]) { fail("\(own.title) by hand begins in \(keys[0].name)") }
        }
    }
    print(Harmony().items.prefix(40).map { Harmony.name($0)! }.joined(separator: "; "))
}

@MainActor func playedExactly(_ piece: Piece, _ settings: Settings) -> Double {
    let passage = Passage(piece, settings, tempo: 80, extract: ("check", "", 0), tapping: Passage.Tapping(share: 100, pulse: 480))
    passage.schedule(start: 100, tick: passage.pace)
    perform(passage, score(passage))
    let own = passage.score
    return own.count == 0 ? 0 : own.points / Double(own.count)
}

MainActor.assumeIsolated {
    let engraver = Engraver(fonts: URL(fileURLWithPath: "data"))!
    var settings = Settings(), played = 0
    settings.judgeRests = false
    let all = Harmony().items.enumerated().filter { $0.offset % parts == part }.map(\.element)
    for (index, item) in all.enumerated() {
        let (progression, voicing) = Harmony.split(item)!, pattern = Harmony.Pattern.allCases[index % 4]
        do {
            guard let own = HarmonyExercise(progression, voicing, in: Harmony.key(item)!, tempo: 80, pattern: pattern, start: index % 3) else { fail("\(item): none"); continue }
            let piece = try own.sheet.engraved(engraver, flows: true).piece
            if piece.ticks != own.symbols.last!.tick + 480 * 4 && progression.chords.last!.beats == 4 { fail("\(item): \(piece.ticks) ticks") }
            if piece.key != own.key { fail("\(item): key \(piece.key.name)") }
            let share = playedExactly(piece, settings)
            if share < 1 { fail("\(item) \(pattern): \(share)") }
            played += 1
        } catch { fail("\(item) \(pattern): \(error)") }
    }
    print("\(played) of \(all.count) items engraved and played")
}
print(bad == 0 ? "all checks passed" : "\(bad) bad")
exit(bad == 0 ? 0 : 1)
