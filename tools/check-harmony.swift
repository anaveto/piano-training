// Progressions: every one with every voicing in every key has notes of its chords, in reach of the hands and near to each other; engraved,
// and played exactly, each one is right.
//   swiftc -O -swift-version 5 -I ../Verovio/include -L ../Verovio/macosx -o check-harmony check-harmony.swift(as main.swift) player.swift
//   no-passages.swift ../PianoTraining/{Harmony,Styles,Voicing,Quiz,Finding,Theory,TheoryOrder,KeyOrder,Harmonising,Solo,SoloSong,Ideas,SameTune,Song,Sheet,SheetSigns,Signs,SheetEdit,SheetNotation,TechniqueNotation,Engraver,Passage,Swing,Expression,Bank,Music,Evenness,Push,Kept,Day,Shade,ChordTypes,ChordOrder,Technique,Leaps,TechniqueForms,Rhythm,Lead,Transposing,Sparing,Others,OwnVerdict,Performing,Fingers,Fingering,FingerOrder,Wall,Accompaniment,Ticks,NoteLog,Statistics,Scale,OwnChords,Notices,Library,Recall,Shift,SkillMap,Course,EarRows,Areas,FirstSteps,Pieces,Placement,Repertoire,Practice,Books,WorkTime,Figures,OwnPlaying,Slips,Returning}.swift; check-harmony PART PARTS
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
var shown: Set<String> = []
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
                // Where a chord has several forms, the small line under its symbol says which one is asked for.
                if own.symbols.contains(where: { $0.form.isEmpty == [.shell, .fourths, .upper].contains(voicing) }) { fail("\(progression.title) \(voicing) \(key.name): forms \(own.symbols.map(\.form))") }
                if [.shell, .fourths, .upper].contains(voicing) {
                    for (number, symbol) in own.symbols.enumerated() {
                        let hands = voiced[number % voiced.count], degrees = symbol.form.components(separatedBy: " ").last!.components(separatedBy: "–")
                        shown.insert("\(voicing) \(symbol.form)")
                        if number < voiced.count, degrees.count != hands[1].count { fail("\(progression.title) \(voicing): \(symbol.form) for \(hands[1].map(\.key))") }
                        if number < voiced.count, voicing == .upper, let root = hands[0].first(where: { root in [[0, 4, 7], [0, 3, 7], [0, 3, 6], [0, 4, 8]].contains(Set(hands[0].map { ($0.key - root.key + 24) % 12 }).sorted()) }) {
                            let name = Music.letters[root.step % 7] + (root.alter == 0 ? "" : String(repeating: root.alter > 0 ? "♯" : "♭", count: abs(root.alter)))
                            if !symbol.form.hasPrefix(name) { fail("\(symbol.name) \(voicing): \(symbol.form) for \(hands.map { $0.map(\.key) })") }
                        }
                    }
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
    print("\(count) exercises, \(Progression.all.count) progressions, \(Harmony().items().count) items")
    print("forms: " + shown.filter { !$0.hasPrefix("upper") }.sorted().joined(separator: ", ") + "; upper, " + shown.filter { $0.hasPrefix("upper") }.sorted().prefix(6).joined(separator: ", "))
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
    print(Harmony().items().prefix(40).map { Harmony.name($0)! }.joined(separator: "; "))
}

/// `more`: a further key with the first note from this tick on.
@MainActor func playedExactly(_ piece: Piece, _ settings: Settings, tensions: [(tick: Int, keys: Set<Int>)] = [], more: (tick: Int, key: Int)? = nil) -> Double {
    var tapping = Passage.Tapping(share: 100)
    tapping.tensions = tensions
    let passage = Passage(piece, settings, tempo: 80, extract: ("check", "", 0), tapping: tapping)
    passage.schedule(start: 100, tick: passage.pace)
    var presses = score(passage)
    if let more, let with = piece.notes.map(\.start).filter({ $0 >= more.tick }).min() {
        let on = passage.start + passage.sounds(with) * passage.tick
        presses.append(Press(key: more.key, on: on + 0.01, off: on + 0.4))
    }
    perform(passage, presses)
    let own = passage.score
    return own.count == 0 ? 0 : own.points / Double(own.count)
}

MainActor.assumeIsolated {
    let engraver = Engraver(fonts: URL(fileURLWithPath: "data"))!
    var settings = Settings(), played = 0, added = 0
    settings.judgeRests = false
    // The styles have a check of their own (check-styles.swift).
    let all = Harmony().items().filter { Harmony.style($0) == nil }.enumerated().filter { $0.offset % parts == part }.map(\.element)
    for (index, item) in all.enumerated() {
        let (progression, voicing) = Harmony.split(item)!, pattern = Harmony.Pattern.allCases[index % 4]
        do {
            guard let own = HarmonyExercise(progression, voicing, in: Harmony.key(item)!, tempo: 80, pattern: pattern, start: index % 3) else { fail("\(item): none"); continue }
            let piece = try own.sheet.engraved(engraver, flows: true).piece
            if piece.ticks != own.symbols.last!.tick + 480 * 4 && progression.chords.last!.beats == 4 { fail("\(item): \(piece.ticks) ticks") }
            if piece.key != own.key { fail("\(item): key \(piece.key.name)") }
            // What leads into another key ends there, all others on the first chord of their key.
            if progression.group == .moving, own.symbols.last!.name != progression.chords.last!.symbol(in: own.key) { fail("\(item): ends on \(own.symbols.last!.name)") }
            // A 9, 11 or 13 that the symbol names is in the hand over the root.
            if voicing == .close {
                for (place, tension) in own.tensions.enumerated() where !tension.keys.isEmpty {
                    let end = own.tensions.dropFirst(place + 1).first?.tick ?? .max, there = Set(piece.notes.filter { $0.start >= tension.tick && $0.start < end }.map { $0.key % 12 })
                    if there.count < 5 { fail("\(item), \(own.symbols[place].name): only \(there.sorted())") }
                }
            }
            let share = playedExactly(piece, settings)
            if share < 1 { fail("\(item) \(pattern): \(share)") }
            // The ninth of G7♭9 beside a form without it is no wrong key, and any other key is one.
            for (place, tension) in own.tensions.enumerated() where !tension.keys.isEmpty && place < 4 {
                let end = own.tensions.dropFirst(place + 1).first?.tick ?? .max, there = Set(piece.notes.filter { $0.start >= tension.tick && $0.start < end }.map { $0.key % 12 })
                guard let key = tension.keys.first(where: { !there.contains($0) }), let odd = (0..<12).first(where: { !there.contains($0) && !tension.keys.contains($0) }) else { continue }
                let with = playedExactly(piece, settings, tensions: own.tensions, more: (tension.tick, 84 + key)), without = playedExactly(piece, settings, tensions: own.tensions, more: (tension.tick, 84 + odd))
                if with < 1 || without >= 1 { fail("\(item), \(own.symbols[place].name) with \(key): \(with), with \(odd): \(without)") }
                added += 1
            }
            played += 1
        } catch { fail("\(item) \(pattern): \(error)") }
    }
    print("\(played) of \(all.count) items engraved and played, \(added) chords with a note of the symbol added")
}
print(bad == 0 ? "all checks passed" : "\(bad) bad")
exit(bad == 0 ? 0 : 1)
