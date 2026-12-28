// Checks Technique: the fingers against the usual tables, then exercises of every kind, each in one key after another:
// engraved with the keys that belong there, and played exactly, right all over.
//   swiftc -O -swift-version 5 -I ../Verovio/include -L ../Verovio/macosx -o check-technique check-technique.swift(as main.swift) player.swift
//   no-passages.swift ../PianoTraining/{Technique,Leaps,TechniqueForms,TechniqueNotation,SheetNotation,SheetEdit,SheetRepair,Engraver,Passage,Swing,Expression,Bank,Music,Evenness,Push,Kept,Day,Shade,ChordTypes,ChordOrder,Rhythm,Harmony,Styles,Voicing,Quiz,Finding,Theory,TheoryOrder,KeyOrder,Harmonising,Solo,SoloSong,Ideas,SameTune,Song,Sheet,SheetSigns,Signs,SheetPlayed,Lead,Transposing,Finds,Sparing,Others,OwnVerdict,Performing,Fingers,Fingering,FingerOrder,Wall,Ticks,NoteLog,Statistics,Scale,Accompaniment,Notices,OwnChords,Library,Recall,Shift,SkillMap,Course,EarRows,Areas,FirstSteps,Pieces,Placement,Repertoire,Practice,Books,WorkTime,Figures,OwnPlaying,Slips,Returning}.swift; check-technique PART PARTS
// beside a folder `data`, see Engraver.swift.
import Foundation
import os

let log = Logger(OSLog.disabled)

@MainActor func fingers() {
    func scales(_ text: String) -> [String] { text.split(separator: " ").map(String.init) }
    // From the tonic up, in the order of the signatures from seven flats to seven sharps; "Scales, Chords, Arpeggios and Cadences" and ABRSM.
    let tables = [("major", 0, "1231234 2341231 2312341 3412312 3123412 4123123 1234123 1231234 1231234 1231234 1231234 1231234 1231234 2341231 2312341"),
                  ("major", 1, "1321432 4321321 3214321 3214321 3214321 3214321 1432132 1432132 1432132 1432132 1432132 1432132 1321432 4321321 3214321"),
                  ("harmonic", 0, "3412312 3123412 4123123 1234123 1231234 1231234 1231234 1231234 1231234 1231234 3412312 3412312 3412312 3123412 4123123"),
                  ("harmonic", 1, "3214321 2143213 2132143 1432132 1432132 1432132 1432132 1432132 1432132 1321432 4321321 3214321 3214321 2143213 2132143")]
    for (material, staff, table) in tables {
        let drill = Drill("\(material):run")!
        for (key, usual) in zip(drill.keys, scales(table)) {
            let own = Drill.cycle(drill.hands(in: key)[staff].prefix(7).map { $0[0].key }, left: staff == 1).map(String.init).joined()
            say(own == usual, "\(drill.name) in \(key.name), \(staff == 0 ? "right" : "left") hand: \(own)\(own == usual ? "" : ", usual \(usual)")")
        }
    }
    let arpeggios = [("M:run", 0, 7, "1231235321321"), ("M:run", 1, 7, "5421421241245"), ("M:run", 1, 9, "5321321231235"), ("M:run", 0, 5, "2124124214212"), ("M:run", 1, 5, "3213213123123"), ("m:run", 1, 26, "2142142412412")]
    for (group, staff, key, usual) in arpeggios {
        let drill = Drill(group)!, key = MusicKey(rawValue: key), own = drill.fingers(staff, drill.hands(in: key)[staff]).map { "\($0[0])" }.joined()
        say(own == usual, "\(drill.name) in \(key.name), \(staff == 0 ? "right" : "left") hand: \(own), usual \(usual)")
    }
    for (group, staff, usual) in [("major:h1", 0, "1234543212345432"), ("major:h1", 1, "5432123454321234"), ("major:h2", 0, "1254343212543432"), ("major:p1235", 0, "12351235"), ("major:p1234", 1, "54325432"), ("M:full", 0, "123512451245"), ("M:full", 1, "542154215321"),
                                   ("major:heldOctaves", 0, "12515151515151515125151515"), ("major:heldOctaves", 1, "52151515151515151521515151")] {
        let drill = Drill(group)!, own = drill.fingers(staff, drill.hands(in: MusicKey(rawValue: 7))[staff]).joined().prefix(usual.count).map(String.init).joined()
        say(own == usual, "\(drill.name) in C, \(staff == 0 ? "right" : "left") hand: \(own), usual \(usual)")
    }
    for own in Pattern.ready { for staff in 0...1 {
        let drill = Drill("major:\(own.id)")!, line = drill.hands(in: MusicKey(rawValue: 7))[staff], all = drill.fingers(staff, line).map(\.first), size = own.up.count
        // Over more than five notes the hand moves: no fingers.
        if all.isEmpty { say(Set(own.up).count > 5, "\(own.name) has no fingers"); continue }
        let ok = all.prefix(size) == all[size..<2 * size] && zip(zip(all, all.dropFirst()), zip(line, line.dropFirst())).prefix(size - 1).allSatisfy { fingers, notes in
            guard let a = fingers.0, let b = fingers.1 else { return true }
            return a == b ? notes.0[0] == notes.1[0] : (b > a) == ((notes.1[0].key > notes.0[0].key) == (staff == 0))
        }
        if !ok { say(false, "\(own.name), \(staff == 0 ? "right" : "left") hand: \(all.prefix(size).map { $0 ?? 0 })") }
    } }
    // Locked hands: a sixth chord or a diminished one under each note, which the left hand has an octave lower.
    for group in ["sixthDiminished:locked", "minorSixthDiminished:locked"] {
        let drill = Drill(group)!
        for key in drill.keys {
            let hands = drill.hands(in: key), tonic = Drill.pitch(of: Drill.tonic(key.sharps, drill.source)), sixth = drill.source.isMinor ? [0, 3, 7, 9] : [0, 4, 7, 9]
            let ok = zip(hands[0], hands[1]).allSatisfy { chord, low in
                let keys = chord.map(\.key), own = Set(keys.map { ($0 - tonic + 120) % 12 })
                return keys.count == 4 && keys == keys.sorted() && keys[3] - keys[0] < 12 && low.map(\.key) == [keys[3] - 12] && (own == Set(sixth) || own == [2, 5, 8, 11])
            }
            say(ok && hands[0].count == hands[1].count && hands[0].count == 33, "\(drill.title(in: key))\(ok ? "" : ": \(hands[0].prefix(3))")")
        }
    }
    // No finger twice in a row.
    for material in Material.all where material.group != .changes {
        let drill = Drill("\(material.id):run")!
        for key in drill.keys { for staff in 0...1 {
            let line = drill.hands(in: key)[staff], own = drill.fingers(staff, line).map { $0[0] }
            let twice = zip(own, own.dropFirst()).contains { $0 == $1 }
            if twice { say(false, "\(drill.name) in \(key.name), \(staff == 0 ? "right" : "left") hand: the same finger twice \(own)") }
        } }
    }
}

@MainActor func check(_ part: Int, _ parts: Int) {
    let engraver = Engraver(fonts: Bundle.main.url(forResource: "data", withExtension: nil)!)!
    var bad: [String: [String]] = [:], count = 0, number = 0, slowest = 0.0, total = 0.0
    func expect(_ name: String, _ ok: Bool, _ what: String) { if !ok { bad[name, default: []].append(what) } }
    let motions: [(Int, Drill.Motion)] = [(2, .octave), (0, .octave), (1, .octave), (2, .third), (2, .sixth), (2, .contrary), (2, .crossed), (2, .chord), (2, .cadence), (2, .behind)]
    for material in Material.all { for form in Drill.forms(material) { for (hands, motion) in form.isBass || form == .reach ? Array(motions.prefix(3)) : motions {
        for (octaves, figure) in form.isBass ? [(1, 2), (1, 4)] : [(1, 1), (2, 2), (2, 3), (2, 4), (4, 4), (1, 5), (3, 6), (2, 7), (4, 8), (1, 9)] {
            number += 1
            guard number % parts == part else { continue }
            var drill = Drill(material: material.id, form: form, hands: hands, motion: motion, octaves: octaves, start: form.isBass ? 0 : number / 5 % 3, figure: figure, touch: Drill.Touch.allCases[number % 5], accent: number % 5 == 0 ? 3 : 0)
            // The rest of the settings goes round at its own pace.
            let round = number / parts
            (drill.lengths, drill.repeats, drill.loudness) = (Drill.Lengths.allCases[round / 2 % Drill.Lengths.allCases.count], [1, 1, 2, 1, 3, 4][round % 6], Drill.Loudness.allCases[round / 3 % Drill.Loudness.allCases.count])
            (drill.leftTouch, drill.order, drill.pattern) = (round % 7 == 0 ? .staccato : nil, round % 24, Pattern.ready[round % Pattern.ready.count].id)
            drill.turned = round % 2 == 1
            (drill.leap, drill.seed) = (Leap.ready[round % Leap.ready.count], number)
            if form == .reach, drill.leap.kind.isFind { (drill.figure, drill.lengths) = (1, .even) }
            let key = drill.keys[number / parts % 15]
            drill = drill.fitted(in: key)
            let name = "\(drill.id) in \(key.name)", piece: Piece, began = ProcessInfo.processInfo.systemUptime
            do { piece = try drill.piece(in: key, engraver, fingers: Technique.Fingers.allCases[number % 3]) } catch { expect("engraved", false, "\(name) \(error)"); continue }
            let took = ProcessInfo.processInfo.systemUptime - began
            (slowest, total, count) = (max(slowest, took), total + took, count + 1)
            let lines = drill.hands(in: key), lengths = drill.lengths(in: key), thumbs = drill.thumbs(in: key)
            for staff in 0...1 {
                let written = Dictionary(grouping: piece.notes.filter { $0.staff == staff && $0.key > 0 }, by: \.start).sorted { $0.key < $1.key }
                // What is held begins with the first note of each bar; of octaves it is among the notes of that.
                let every = Drill.starts(lengths[staff]), played = lines[staff].indices.filter { !lines[staff][$0].isEmpty }, starts = played.map { every[$0] }, asked = played.map { index in (lines[staff][index] + (form == .held && every[index] % 1920 == 0 && every[index] / 1920 < thumbs[staff].count ? [thumbs[staff][every[index] / 1920]] : [])).map(\.key).sorted() }
                expect("the keys", written.map { $0.value.map(\.key).sorted() } == asked, "\(name) staff \(staff) \(written.map { $0.value.map(\.key).sorted() }.prefix(12)) \(asked.prefix(12))")
                expect("the times", written.map(\.key) == starts, "\(name) staff \(staff) \(written.map(\.key).prefix(20)) \(starts.prefix(20))")
                expect("no key twice at once", asked.allSatisfy { Set($0).count == $0.count }, name)
            }
            // Crossed hands may meet, and a scale in contrary motion begins with both thumbs on one key.
            if hands == 2, motion != .crossed, !(motion == .contrary && form == .run) { expect("no key for both hands at once", Dictionary(grouping: piece.notes.filter { $0.key > 0 }, by: \.start).values.allSatisfy { Set($0.map(\.key)).count == $0.count }, "\(name) \(motion)") }
            expect("the loudness", form.isPedalled || ([.free, .top, .bottom].contains(drill.loudness) || hands < 2 && [.right, .left].contains(drill.loudness)) == piece.signs.isEmpty, "\(name) \(piece.signs.count)")
            if drill.touch == .legato, hands != 1, !lines[0].isEmpty {
                let open = Set(piece.notes.filter { $0.staff == 0 && $0.key > 0 && $0.touch == .legato }.map(\.start)).count
                expect("legato on every line", open >= lines[0].filter { !$0.isEmpty }.count - 1, "\(name) \(open) of \(lines[0].count)")
            }
            expect("on the keyboard", lines.joined().joined().allSatisfy { (21...108).contains($0.key) }, name)
            let passage = Passage(piece, Settings(), tempo: 60, hand: hands < 2 ? hands : nil, extract: (drill.id, "", 1))
            passage.schedule(start: 1000, tick: passage.pace)
            let staccato = Set(piece.notes.filter { $0.touch == .staccato }.map { [$0.key, $0.start] })
            perform(passage, score(passage).map { press in
                staccato.contains([press.key, Int(((press.on - 1000) / passage.tick).rounded())]) ? Press(key: press.key, on: press.on, off: (press.on + press.off) / 2) : press
            })
            expect("played exactly: 100 %", passage.score.points == Double(passage.score.count) && passage.score.count > 0 && passage.extras.isEmpty, "\(name) \(passage.score) \(passage.extras.count)")
            let even = passage.evenness()
            expect("played exactly: even", even.time.map { $0 < 2 } ?? true && even.hands.map { $0 < 2 } ?? true, "\(name) \(even)")
        }
    } } }
    say(bad.isEmpty, "\(count) exercises; \(Int(1000 * total / Double(max(1, count)))) ms each, the slowest \(Int(1000 * slowest)) ms")
    for (name, all) in bad.sorted(by: { $0.key < $1.key }) { say(false, "\(name): \(all.count), as \(all.prefix(ProcessInfo.processInfo.environment["ALL"] == nil ? 4 : 999))") }
}

/// Leaps: as far as they are meant to go, in the hand's reach and field, without crossing; all starts, ways and relations of the hands come.
@MainActor func leaps() {
    func middle(_ tones: [Drill.Tone]) -> Double { Double(tones[0].key + tones.last!.key) / 2 }
    for leap in Leap.ready {
        var bad: [String] = [], first: Set<Int> = [], all: Set<Int> = [], ways = [0, 0], relations = [0, 0, 0], far: [Double] = [], drawn: Set<[[[Drill.Tone]]]> = [], number = 0
        for key in 0..<15 { for hands in 0...2 { for seed in 0..<8 {
            var drill = Drill("major:\(leap.id)")!
            (drill.hands, drill.figure, drill.seed) = (hands, 1, 1000 * key + 100 * hands + seed)
            let key = MusicKey(rawValue: key), lines = drill.hands(in: key), scale = Set((0..<7).map { Drill.pitch(of: Drill.tonic(key.sharps, drill.source)) + [0, 2, 4, 5, 7, 9, 11][$0] }.map { $0 % 12 })
            number += 1
            drawn.insert(lines)
            if drill.group != "major:\(leap.id)" || Drill(drill.group)?.leap != leap { bad.append("its name \(drill.group)") }
            if drill.hands(in: key) != lines { bad.append("the same number, other leaps") }
            for (staff, line) in lines.enumerated() where hands == 2 || hands == staff {
                let own = line.filter { !$0.isEmpty }
                if own.count != (leap.kind.isFind ? hands == 2 && leap.isApart ? 2 : 4 : hands == 2 && leap.isApart ? 4 : 8) || line.count != 8 { bad.append("\(own.count) of \(line.count)") }
                for tones in own {
                    let keys = tones.map(\.key)
                    if keys != keys.sorted() || Set(keys).count != keys.count || keys.last! - keys[0] > 12 { bad.append("no hand takes \(keys)") }
                    if !leap.fields[staff].contains(keys[0]) || !leap.fields[staff].contains(keys.last!) || !keys.allSatisfy({ scale.contains($0 % 12) }) { bad.append("\(keys) in \(key.name), staff \(staff)") }
                    all.insert(keys[0] % 12)
                }
                first.insert(own[0][0].key % 12)
                for (a, b) in zip(own, own.dropFirst()) {
                    let way = middle(b) - middle(a)
                    if way == 0 || !leap.kind.isFind && abs(way) > Double(leap.reach) { bad.append("\(a.map(\.key)) to \(b.map(\.key))") }
                    far.append(abs(way))
                    ways[way > 0 ? 0 : 1] += 1
                }
            }
            for (right, left) in zip(lines[0], lines[1]) where !right.isEmpty && !left.isEmpty { if right[0].key <= left.last!.key { bad.append("crossed \(right) \(left)") } }
            if hands == 2, !leap.isApart, !leap.kind.isFind {
                for index in 1..<lines[0].count {
                    let right = middle(lines[0][index]) - middle(lines[0][index - 1]), left = middle(lines[1][index]) - middle(lines[1][index - 1])
                    relations[abs(right - left) < 1.01 ? 0 : right * left > 0 ? 1 : 2] += 1
                }
            }
        } } }
        let mean = far.reduce(0, +) / Double(max(1, far.count))
        let ok = bad.isEmpty && first.count == 12 && all.count == 12 && drawn.count > number * 98 / 100 && ways.min()! * 3 > ways.max()! && (relations.reduce(0, +) == 0 || relations[1] + relations[0] > 50 && relations[2] > 50)
        say(ok, "\(leap.id) \(leap.name): \(number) drawn, \(drawn.count) different; begins on \(first.count) of 12 keys; up \(ways[0]), down \(ways[1]); on average \(String(format: "%.1f", mean)) half steps, at most \(far.max() ?? 0); both the same \(relations[0]), the same way \(relations[1]), opposite \(relations[2])\(bad.isEmpty ? "" : "; \(bad.count) wrong, as \(bad.prefix(3))")")
    }
}

/// The left hand's patterns: notes of the chords, and what leads to the next root a half step below it.
@MainActor func basses() {
    var bad: [String] = []
    // Those for the pedal are in `pedal`.
    for material in Material.all where material.group == .changes { for form in Drill.forms(material) where !form.isPedalled { for key in Drill("\(material.id):\(form.short)")!.keys {
        let drill = Drill("\(material.id):\(form.short)")!, both = drill.bass(in: key), changes = Changes.named[material.id]!, tonic = Drill.pitch(of: Drill.tonic(key.sharps, material))
        let major = [0, 2, 4, 5, 7, 9, 11], size = both[1].count / changes.chords.count
        for (index, chord) in changes.chords.enumerated() {
            let root = tonic + major[chord.root.step] + chord.root.alter, tones = Set(chord.tones.map { (root + major[$0.step] + $0.alter + 24) % 12 })
            let left = both[1][index * size..<(index + 1) * size].flatMap { $0.tones.map(\.key) }, right = both[0][index].tones.map(\.key)
            let own = form == .walking ? Array(left.prefix(3)) : left
            if form != .boogie, !own.allSatisfy({ tones.contains($0 % 12) }) { bad.append("\(drill.title(in: key)) bar \(index + 1): \(left)") }
            if !right.allSatisfy({ tones.contains($0 % 12) }) || !right.contains(where: { $0 % 12 == (root + 24) % 12 }) { bad.append("\(drill.title(in: key)) chord \(index + 1): \(right)") }
            if form != .alberti, left[0] % 12 != (root + 24) % 12, !(form == .waltz && index % 2 == 1) { bad.append("\(drill.title(in: key)) bar \(index + 1) begins on \(left[0])") }
            if left.min()! < 28 || left.max()! > 67 || right.min()! < 57 || right.max()! > 84 { bad.append("\(drill.title(in: key)) bar \(index + 1) lies at \(left.min()!) to \(left.max()!), \(right)") }
            if form == .walking {
                let next = index + 1 < changes.chords.count ? both[1][(index + 1) * size].tones[0].key : both[1].last!.tones[0].key
                if (next - left[3] + 24) % 12 != 1 { bad.append("\(drill.title(in: key)) bar \(index + 1): \(left), then \(next)") }
            }
        }
    } } }
    say(bad.isEmpty, "left-hand patterns \(bad.count) \(bad.prefix(6))")
    // However many notes to a beat are set: under each chord the left hand's notes last as long as the chord.
    var apart: [String] = [], count = 0
    for material in Material.all where material.group == .changes { for form in Drill.forms(material) where !form.isPedalled { for figure in 1...9 {
        var drill = Drill("\(material.id):\(form.short)")!; drill.figure = figure
        let both = drill.bass(in: drill.keys[7]), length = { (hand: [Drill.Strike]) in hand.map { $0.length.ticks }.reduce(0, +) }
        var starts: [[Double]] = both.map { hand in hand.reduce(into: [0]) { $0.append($0.last! + $1.length.ticks) } }
        starts[1] = starts[1].map { $0.rounded() }
        count += 1
        if abs(length(both[0]) - length(both[1])) > 1 { apart.append("\(material.id) \(form.rawValue) \(figure): \(length(both[0])) and \(length(both[1]))") }
        if let lost = starts[0].first(where: { !starts[1].contains($0.rounded()) }) { apart.append("\(material.id) \(form.rawValue) \(figure): no left hand at \(lost)") }
    } } }
    say(apart.isEmpty, "left-hand patterns with 1 to 9 notes to a beat, both hands of one length: \(count), apart \(apart.count) \(apart.prefix(4))")
}

/// Played unevenly by known amounts, the numbers under the sheet music come out.
@MainActor func evenness() {
    let engraver = Engraver(fonts: Bundle.main.url(forResource: "data", withExtension: nil)!)!
    var drill = Drill("major:run")!; drill.octaves = 4; drill.figure = 4
    let passage = Passage(try! drill.piece(in: MusicKey(rawValue: 7), engraver), Settings(), tempo: 60, extract: ("", "", 1))
    passage.schedule(start: 1000, tick: passage.pace)
    // The left hand 20 ms after the right one, both 15 ms to and fro, every other note 10 louder.
    for (index, press) in score(passage).enumerated() {
        let beat = index / 2, left = index % 2 == 0, late = (left ? 0.02 : 0) + (beat % 2 == 0 ? 0.015 : -0.015)
        passage.advance(to: press.on + late)
        if let match = passage.match(press.key, at: press.on + late) { passage.press(match.due, late: match.late, velocity: beat % 2 == 0 ? 60 : 70) }
    }
    let even = passage.evenness()
    say(abs(even.time! - 21) < 2 && abs(even.hands! - 20) < 2 && abs(even.loudness! - 7) < 1, "15 ms to and fro, the hands 20 ms apart, 10 louder and softer: \(even)")
}

/// Every loudness that the app asks for: its signs are read back as they are meant; who plays it so is right and clean, who plays all the
/// same or changes too little is not.
@MainActor func loudness() {
    let engraver = Engraver(fonts: Bundle.main.url(forResource: "data", withExtension: nil)!)!
    var bad: [String] = [], count = 0, even = 0
    for shade in Shades.all where !shade.shape.isVoice { for (group, figure, octaves) in [("major:run", 4, 2), ("major:run", 2, 2), ("M:solid", 1, 2), ("major:h1", 4, 1), ("chromatic:thirds", 2, 1)] {
        var drill = Drill(group)!; (drill.figure, drill.octaves, drill.shade) = (figure, octaves, shade)
        let piece = try! drill.piece(in: MusicKey(rawValue: 7), engraver), last = piece.notes.filter { $0.key > 0 }.map(\.start).max()!
        guard shade.fits(piece.ticks, notesPerBeat: Double(figure), hands: 2, chords: piece.hasChords) else { continue }
        count += 1
        if ![.right, .left].contains(shade.shape) {
            let read = Expression.stretches(piece.signs, piece.ticks), meant = shade.stretches(piece.ticks, last: last, bar: piece.bar)
            if read != meant { bad.append("\(drill.name) \(shade.name): read as \(read.map { "\($0.start)-\($0.end) \($0.from)>\($0.to)" }), meant \(meant.map { "\($0.start)-\($0.end) \($0.from)>\($0.to)" })") }
        }
        let asked = Expression.asked(piece.signs, ticks: piece.ticks)
        func play(_ part: Double) -> (Passage, Expression.Result) {
            let passage = Passage(piece, Settings(), tempo: 100, extract: ("", "", 1), strict: Strict(), shade: shade)
            passage.schedule(start: 1000, tick: passage.pace)
            let levels = piece.notes.filter { $0.key > 0 }.compactMap { asked($0.staff, $0.start) }, middle = (levels.min()! + levels.max()!) / 2
            for press in score(passage) {
                passage.advance(to: press.on)
                let note = piece.notes.first { $0.key == press.key && abs(Double($0.start) * passage.pace + 1000 - press.on) < 0.01 }!
                let level = middle + part * (asked(note.staff, note.start)! - middle)
                if let match = passage.match(press.key, at: press.on) { passage.press(match.due, late: match.late, velocity: Int(level.rounded()) + (part == 1 ? Int.random(in: -3...3) : 0)); passage.release(match.due, at: press.off) }
            }
            passage.advance(to: passage.end + 1)
            passage.judge()
            _ = passage.express(touch: 0)
            return (passage, passage.loudness)
        }
        let (right, result) = play(1), flat = play(0).1, small = play(0.3).1
        if result.right != result.count || result.count == 0 { bad.append("\(drill.name) \(shade.name): as asked \(result.text)") }
        if !right.isClean { bad.append("\(drill.name) \(shade.name): as asked, not clean: \(right.score) \(right.evenly?.problems ?? [])") }
        guard shade.shape != .level else { continue }
        even += 1
        if flat.right == flat.count { bad.append("\(drill.name) \(shade.name): all the same passes") }
        // A change of one level is hardly smaller than the least that is heard.
        if shade.high - shade.low > 1, ![.right, .left].contains(shade.shape), small.right == small.count { bad.append("\(drill.name) \(shade.name): a third of the change passes") }
    } }
    bad.prefix(12).forEach { print("     ", $0) }
    say(bad.isEmpty, "\(Shades.all.count) ways of shading in \(count) exercises, \(even) of them also played all the same: \(bad.count) wrong")
    // The next one: in order, a few at a time, what went wrong first, what went well after some days.
    let shades = Shades(isKept: false)
    var day = 0, seen: [String] = [], wrong = 0
    shades.today = { day }
    for _ in 0..<120 { for _ in 0..<8 {
        let next = shades.next { _ in true }!
        if seen.last == next.id { wrong += 1 }
        seen.append(next.id)
        shades.played(next, right: Double.random(in: 0..<1) < 0.85 ? 1 : 0, of: 1)
    }; day += 1 }
    let counts = Dictionary(grouping: seen) { $0 }.mapValues(\.count)
    say(wrong == 0 && Set(seen).count == Shades.all.count && Set(seen.prefix(8)).count >= 3, "eight a day for 120 days: all \(Set(seen).count) come, \(counts.values.min()!) to \(counts.values.max()!) times, none twice in a row; on the first day \(Set(seen.prefix(8)).count)")
}

/// The exercises with given fingers, each in every key it has, for each hand and both: engraved, no finger twice in a row, only those given.
@MainActor func given() {
    let engraver = Engraver(fonts: Bundle.main.url(forResource: "data", withExtension: nil)!)!
    var bad: [String] = [], count = 0, names: Set<String> = []
    for source in ["major", "harmonic"] { for own in Drill.fingered {
        guard let drill = Drill("\(source):\(own.id)") else { bad.append("no \(source):\(own.id)"); continue }
        if drill.group != "\(source):\(own.id)" { bad.append("\(own.id) is named \(drill.group)") }
        names.insert(drill.name)
        if !Drill.versions("\(source):\(own.form.short)").contains(drill.group) { bad.append("\(own.id) does not come by itself") }
        for hands in 0...2 { for key in drill.keys {
            var drill = drill; drill.hands = hands
            drill = drill.fitted(in: key); count += 1
            guard let piece = try? drill.piece(in: key, engraver, fingers: .all) else { bad.append("\(own.id) in \(key.name) not engraved"); continue }
            let sounding = piece.notes.filter { $0.key > 0 }
            if sounding.isEmpty { bad.append("\(own.id) in \(key.name) is empty") }
            for (staff, line) in drill.hands(in: key).enumerated() where !line.isEmpty && own.form != .held {
                let all = drill.fingers(staff, line).flatMap { $0 }
                if all.count != line.count || !Set(all).isSubset(of: Set(own.given.compactMap(\.wholeNumberValue))) { bad.append("\(own.id) in \(key.name), staff \(staff): fingers \(all.prefix(10))") }
                if let at = all.indices.dropFirst().first(where: { all[$0] == all[$0 - 1] }) { bad.append("\(own.id) in \(key.name), staff \(staff): finger \(all[at]) twice at \(at) of \(all.count)") }
            }
            if own.form == .held {
                // One key stays down through each bar while the others move, none of them on it.
                for staff in 0...1 where hands == 2 || hands == staff {
                    let notes = sounding.filter { $0.staff == staff }, long = notes.filter { $0.end - $0.start >= 1440 }
                    if long.isEmpty || long.contains(where: { held in notes.contains { $0.key == held.key && $0.start > held.start && $0.start < held.end } }) { bad.append("\(own.id) in \(key.name), staff \(staff): \(long.count) held") }
                }
            }
            if hands == 2, Dictionary(grouping: sounding, by: \.start).values.contains(where: { Set($0.map(\.key)).count < $0.count }) { bad.append("\(own.id) in \(key.name): one key for both hands") }
        } }
    } }
    say(names.count == 2 * Drill.fingered.count, "each has a name of its own: \(names.sorted().prefix(4))")
    say(bad.isEmpty, "\(count) exercises with given fingers, wrong \(bad.count) \(bad.prefix(8))")
}

/// Octaves over held notes, in every key, for each hand and both, from slow to fast: a note inside them lasts the whole bar. Who holds it is right and
/// clean, with octaves as short as a wrist makes them; let go in the middle of the bar it alone is yellow, and the exercise is not clean; left out it alone is red.
@MainActor func heldOctaves() {
    let engraver = Engraver(fonts: Bundle.main.url(forResource: "data", withExtension: nil)!)!
    var bad: [String] = [], count = 0
    for group in ["major:heldOctaves", "harmonic:heldOctaves"] { for key in Drill(group)!.keys { for hands in 0...2 { for figure in [1, 2, 4] {
        var drill = Drill(group)!; (drill.hands, drill.figure) = (hands, figure)
        drill = drill.fitted(in: key)
        let name = "\(drill.title(in: key)), hands \(hands), \(figure) to a beat", piece = try! drill.piece(in: key, engraver, fingers: .all), last = piece.ticks - piece.bar
        let notes = piece.notes.indices.filter { piece.notes[$0].key > 0 }, held = notes.filter { piece.notes[$0].start < last && piece.notes[$0].end - piece.notes[$0].start == piece.bar }
        for staff in 0...1 where hands == 2 || hands == staff { for bar in stride(from: 0, through: last, by: piece.bar) {
            let own = notes.map { piece.notes[$0] }.filter { $0.staff == staff && $0.start >= bar && $0.start < bar + piece.bar }, inner = own.filter { $0.end - $0.start == piece.bar }.map(\.key), moments = Dictionary(grouping: own.filter { $0.end - $0.start < piece.bar }, by: \.start)
            if bar == last { if own.count != 3 || !moments.isEmpty { bad.append("\(name), staff \(staff): it ends with \(own.map(\.key))") }; continue }
            if inner.count != 1 || moments.count != 4 * figure || !moments.values.allSatisfy({ $0.count == 2 && abs($0[0].key - $0[1].key) == 12 && inner.allSatisfy(($0.map(\.key).min()! + 1..<$0.map(\.key).max()!).contains) }) { bad.append("\(name), staff \(staff), bar \(bar / piece.bar + 1): \(inner) held, \(moments.count) octaves") }
        } }
        /// `octave`, `inner`: the part of its length for which each is held; an inner one is left out with nothing.
        func play(_ tempo: Int, octave: Double = 1, inner: Double = 1) -> (marks: [Int], passage: Passage) {
            let passage = Passage(piece, Settings(), tempo: tempo, hand: hands < 2 ? hands : nil, extract: (drill.id, "", 1), strict: Strict(), isByHand: true)
            passage.schedule(start: 1000, tick: passage.pace)
            let long = Set(held.map { [piece.notes[$0].key, piece.notes[$0].start] })
            let presses = score(passage).compactMap { press -> Press? in
                let start = Int(((press.on - 1000) / passage.pace).rounded()), isInner = long.contains([press.key, start])
                return isInner && inner == 0 ? nil : Press(key: press.key, on: press.on, off: press.on + (press.off - press.on) * (isInner ? inner : start < last ? octave : 1))
            }
            // Without the notes that have no mark: the rests of a hand that does not play.
            var marks = perform(passage, presses)
            marks.remove(at: 3)
            passage.judge()
            return (marks, passage)
        }
        for tempo in [30, 45, 60, 90, 120] {
            count += 1
            for octave in [1, 0.6] { let own = play(tempo, octave: octave); if own.marks != [notes.count, 0, 0, 0] || !own.passage.isClean { bad.append("\(name) at \(tempo), octaves held \(octave): \(own.marks) of \(notes.count), \(own.passage.evenly?.problems ?? [])") } }
            for part in [0.25, 0.5, 0.7] { let own = play(tempo, octave: 0.6, inner: part); if own.marks != [notes.count - held.count, held.count, 0, 0] || !held.allSatisfy({ own.passage.marks[$0] == .off }) || own.passage.isClean { bad.append("\(name) at \(tempo), let go after \(part): \(own.marks), \(held.count) held") } }
            let without = play(tempo, inner: 0)
            if without.marks != [notes.count - held.count, 0, held.count, 0] || !held.allSatisfy({ without.passage.marks[$0] == .wrong }) { bad.append("\(name) at \(tempo), without it: \(without.marks), \(held.count) held") }
        }
    } } } }
    say(bad.isEmpty, "octaves over held notes, \(count) times in all keys at 30 to 120: wrong \(bad.count) \(bad.prefix(8))")
}

/// Over chord changes the pedal is asked for with each chord. Who changes it a moment after the new keys is right and clean in every key; too early, too
/// late, held throughout, left out for one chord, or never used is not.
@MainActor func pedal() {
    let engraver = Engraver(fonts: Bundle.main.url(forResource: "data", withExtension: nil)!)!
    var bad: [String] = [], count = 0
    for material in Material.all where material.group == .changes { for form in [Drill.Form.joined, .spread, .sunk] { for variation in [nil, "staccato"] {
        let group = "\(material.id):\(form.short)"
        for key in Drill(group)!.keys {
            let drill = Drill(group, speed: 60, hand: nil, variation: variation).fitted(in: key), piece = try! drill.piece(in: key, engraver, fingers: .all), chords = Changes.named[material.id]!.chords.count
            count += 1
            let name = "\(drill.title(in: key))\(variation.map { ", " + $0 } ?? "")", downs = piece.signs.filter { $0.kind == .down }.map(\.start), ups = piece.signs.filter { $0.kind == .up }.map(\.start)
            let step = form == .joined ? 960 : 1920, all = (0...(form == .joined ? 2 * chords : chords)).map { $0 * step }
            if downs != all || ups != Array(all.dropFirst()) + [all.last! + 960] { bad.append("\(name): pedal down at \(downs.prefix(5)), up at \(ups.prefix(5))") }
            // In each hand's own room, and every chord whole in the pedal.
            for (_, own) in Dictionary(grouping: piece.notes.filter { $0.key > 0 }, by: \.start) where Set(own.map(\.key)).count != own.count { bad.append("\(name): one key for both hands"); break }
            let right = played(piece, first: true) { _ in 0.1 }
            if !right.isClean { bad.append("\(name): as asked, not clean: \(right.score) \(right.expressed.text) \(right.evenly?.problems ?? [])") }
            guard key.sharps == 0, variation == nil else { continue }
            for (what, own) in [("0.2 s too early", played(piece, first: true) { _ in -0.2 }), ("0.45 s late", played(piece, first: true) { _ in 0.45 }), ("one change left out", played(piece, first: true) { $0 == 1 ? nil : 0.1 }),
                                ("held throughout", played(piece, first: true) { _ in nil }), ("no pedal", played(piece, first: false) { _ in nil })] where own.isClean { bad.append("\(name): \(what) is clean, \(own.expressed)") }
        }
    } } }
    bad.prefix(12).forEach { print("     ", $0) }
    say(bad.isEmpty, "the pedal over chord changes, \(count) exercises in all keys, right only when it changes with the chord: \(bad.count) wrong")
}

/// The piece exactly in time, the pedal by its signs so many seconds after each; `first`: it is down from the first chord on.
@MainActor private func played(_ piece: Piece, first: Bool, _ lag: (Int) -> Double?) -> Passage {
    var settings = Settings()
    settings.options.pedal = .counted
    let passage = Passage(piece, settings, tempo: 60, extract: ("", "", 1), strict: Strict()), ups = piece.signs.filter { $0.kind == .up }.map(\.start)
    passage.schedule(start: 1000, tick: passage.pace)
    if first { passage.keep(pedal: true, at: 1000.1) }
    for (place, tick) in ups.enumerated() {
        guard let lag = lag(place) else { continue }
        let time = 1000 + Double(tick) * passage.pace
        passage.keep(pedal: false, at: time + (place == ups.count - 1 ? 0 : lag))
        if place < ups.count - 1 { passage.keep(pedal: true, at: time + lag + 0.15) }
    }
    for press in score(passage) {
        passage.advance(to: press.on)
        if let match = passage.match(press.key, at: press.on) { passage.press(match.due, late: match.late, velocity: 60); passage.release(match.due, at: press.off) }
    }
    passage.advance(to: passage.end + 1)
    passage.judge()
    _ = passage.express(touch: 0)
    return passage
}

/// One voice of the chords in each hand louder: right only for the voice that is asked for.
@MainActor func voices() {
    let engraver = Engraver(fonts: Bundle.main.url(forResource: "data", withExtension: nil)!)!
    var bad: [String] = [], count = 0
    for shape in [Drill.Loudness.top, .bottom] { for group in ["M:solid", "m7:solid", "M:full", "major:octaves", "major:thirds", "M:outer", "cadence:joined", "major:run", "M:broken"] {
        var drill = Drill(group, speed: 60, hand: nil, variation: nil)
        let shade = Shade(shape: shape)
        drill.shade = shade
        let piece = try! drill.piece(in: MusicKey(rawValue: 7), engraver), fits = shade.fits(piece.ticks, notesPerBeat: 1, hands: 2, chords: piece.hasChords)
        if fits == ["major:run", "M:broken"].contains(group) { bad.append("\(drill.name): \(fits ? "asked for without chords" : "not asked for")") }
        guard fits else { continue }
        count += 1
        func play(_ more: (_ isTop: Bool, _ isBottom: Bool) -> Int) -> Passage {
            var strict = Strict(); strict.hands = Strict.lead
            let passage = Passage(piece, Settings(), tempo: 60, extract: ("", "", 1), strict: strict, shade: shade)
            passage.schedule(start: 1000, tick: passage.pace)
            let all = Dictionary(grouping: piece.notes.filter { $0.key > 0 }, by: { "\($0.staff) \($0.start)" }).mapValues { $0.map(\.key) }
            for press in score(passage) {
                passage.advance(to: press.on)
                let note = piece.notes.first { $0.key == press.key && abs(Double($0.start) * passage.pace + 1000 - press.on) < 0.01 }!, own = all["\(note.staff) \(note.start)"]!
                if let match = passage.match(press.key, at: press.on) {
                    passage.press(match.due, late: match.late, velocity: 55 + more(note.key == own.max(), note.key == own.min()) + Int.random(in: -2...2)); passage.release(match.due, at: press.off)
                }
            }
            passage.advance(to: passage.end + 1)
            passage.judge()
            _ = passage.express(touch: 0)
            return passage
        }
        let isTop = shape == .top, right = play { top, bottom in (isTop ? top : bottom) ? 16 : 0 }
        if !right.isClean { bad.append("\(drill.name) \(shade.name): as asked, not clean: \(right.expressed.text) \(right.evenly?.problems ?? [])") }
        for (what, own) in [("all the same", play { _, _ in 0 }), ("the other voice", play { top, bottom in (isTop ? bottom : top) ? 16 : 0 }), ("5 more", play { top, bottom in (isTop ? top : bottom) ? 5 : 0 })] where own.isClean {
            bad.append("\(drill.name) \(shade.name): \(what) is clean, \(own.expressed.text)")
        }
    } }
    bad.prefix(12).forEach { print("     ", $0) }
    say(bad.isEmpty, "the highest or the lowest note of each chord louder, \(count) exercises: \(bad.count) wrong")
}

/// What an exercise trains is found in it, so a passage like it leads there.
@MainActor func found() {
    for (group, repeats, name) in [("major:run", 1, "Scale run"), ("major:run", 4, "Repeated notes"), ("M:run", 1, "Arpeggio"), ("M:solid", 1, "Block chords"), ("major:octaves", 1, "Octaves"), ("major:brokenOctaves", 1, "Broken octaves"), ("major:heldOctaves", 1, "Octaves with held notes inside"), ("chromatic:run", 1, "Chromatic run"),
                                   ("major:thirds", 1, "Thirds in one hand"), ("major:sixths", 1, "Sixths in one hand"), ("major:trills", 1, "Trill"), ("major:doubleTrills", 1, "Trill in thirds"), ("M:tremolo", 1, "Tremolo"), ("major:leaps", 1, "Leaps"),
                                   ("cadence:alberti", 1, "Alberti bass"), ("cadence:tenths", 1, "Broken tenths")] {
        var drill = Drill(group)!; (drill.figure, drill.repeats, drill.octaves) = (group == "major:octaves" || group == "M:solid" ? 1 : 4, repeats, 2)
        let all = [0, 5, 10, 14, 20, 29].map { key -> [String] in
            let key = MusicKey(rawValue: key)
            guard drill.keys.contains(where: { $0.sharps == key.sharps }) else { return [name] }
            let sheet = drill.sheet(in: drill.keys.first { $0.sharps == key.sharps }!)
            return sheet.finds(0..<sheet.bars.count).map(\.name)
        }
        say(all.allSatisfy { $0.contains(name) }, "\(drill.name)\(repeats > 1 ? ", each \(repeats) times" : ""): \(all[0])")
    }
}

/// The notes around one of an exercise, three times, with the fingers that they have in the whole.
@MainActor func cuts() throws {
    let engraver = Engraver(fonts: Bundle.main.url(forResource: "data", withExtension: nil)!)!
    var count = 0, wrong: [String] = [], without: Set<String> = []
    for group in ["major:run", "harmonic:run", "M:run", "7:run", "M:solid", "m:broken", "major:octaves", "major:brokenOctaves", "major:thirds", "major:sixths", "major:leaps", "major:h1", "M:tremolo", "major:trills", "major:held", "major:heldOctaves", "cadence:alberti"] {
        for (key, speed) in [(0, 60.0), (3, 120), (7, 200), (12, 330), (14, 600)] {
            var drill = Drill(group, speed: speed, hand: key == 3 ? 0 : nil, variation: nil)
            let own = drill.keys[key], whole = drill.hands(in: own), lengths = drill.lengths(in: own)
            guard let cut = drill.around(whole.map(\.count).max()! / 2, in: own) else { without.insert(group); continue }
            let numbers = (0...1).map { staff in Dictionary(uniqueKeysWithValues: drill.numbers(staff, whole[staff], .all)) }
            drill.cut = cut
            let piece = try drill.piece(in: own, engraver, fingers: .all)
            for staff in 0...1 where !whole[staff].isEmpty {
                let starts = Dictionary(grouping: piece.notes.filter { $0.staff == staff && $0.key > 0 && $0.end > $0.start }, by: \.start).sorted { $0.key < $1.key }.map { $0.value.map(\.key).sorted() }
                let wanted = whole[staff][cut].map { $0.map(\.key).sorted() }
                if starts != wanted + wanted + wanted { wrong.append("\(group) in \(own.name) staff \(staff): \(starts.count) of \(3 * wanted.count)") }
                let shown = piece.lines.flatMap(\.glyphs).filter { (0xED11...0xED15).contains($0.code) }.count, due = 3 * (0...1).flatMap { staff in cut.flatMap { numbers[staff][$0] ?? [] } }.count
                if shown != due { wrong.append("\(group) in \(own.name): \(shown) fingers of \(due)") }
            }
            let middle = drill.place(at: Drill.starts(lengths.max { $0.count < $1.count }!)[cut.lowerBound], whole[0].isEmpty ? 1 : 0, in: own)
            if middle != cut.lowerBound { wrong.append("\(group): place \(middle ?? -1) for \(cut.lowerBound)") }
            count += 1
        }
    }
    say(wrong.isEmpty && count > 40, "\(count) parts of exercises, three times each, with their fingers; none of \(without.sorted())\(wrong.isEmpty ? "" : ": \(wrong.prefix(6))")")
}

@MainActor func orders() {
    var own = Technique()
    own.materials = ["major", "dorian"]; own.forms = [.run, .solid]; own.times = 2
    say(own.list.count == 2 * 2 * 15 * 2, "two scales, two forms, 15 keys, twice each: \(own.list.count)")
    own.keys = [MusicKey(rawValue: 7), MusicKey(rawValue: 22)]
    say(own.list.count == 8 && Set(own.list.map { $0.drill.title(in: $0.key).prefix(2) }) == ["C ", "A "], "C and Am alone: \(own.list.map { $0.drill.title(in: $0.key) })")
    say(Technique().items.count == Set(Technique().items).count, "\(Technique().items.count) items of the automatic mode, none twice")
    for material in Material.all {
        let drill = Drill("\(material.id):run")!
        say(Technique.Order.allCases.allSatisfy { Set($0.sorted(drill.keys, material)).count == 15 } && drill.keys(for: MusicKey.major.union(MusicKey.minor)).count == 15, "\(drill.name): every order has all 15 signatures: \(Technique.Order.fourths.sorted(drill.keys, material).map { drill.title(in: $0).components(separatedBy: " ")[0] })")
    }
    say(Drill("dorian:run")!.keys(for: [MusicKey(rawValue: 25)]).map { Drill("dorian:run")!.title(in: $0) + " \($0.sharps)" } == ["F♯ Dorian scale 4"], "F♯m chosen: F♯ Dorian with four sharps")
}

MainActor.assumeIsolated {
    let part = Int(CommandLine.arguments[1])!, parts = Int(CommandLine.arguments[2])!
    if part == 0 { fingers(); evenness(); orders(); basses(); leaps(); loudness(); found(); try! cuts() }
    if part == 0 || parts == 0 { voices(); pedal(); given(); heldOctaves() }
    if parts > 0 { check(part, parts) }
}
