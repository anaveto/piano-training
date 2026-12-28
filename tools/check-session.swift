// Drives whole sessions with a clock and a keyboard of their own, through the same entry points as the app: what a slip costs, chords struck
// one after the other, the metronome before a pickup, a pause at the end, exercises without a gap, legato at speed, evenness in Rhythm,
// music in another key than written, pauses at any moment in every training, the right answer after a wrong one, what can be chosen freely, the time of a block.
//   tools/session/build.sh OUT tools/check-session.swift; HOMEDIR=(an empty folder) OUT, beside it the .scores and a folder `data`, see Engraver.swift
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
UserDefaults.standard.register(defaults: ["checkUp": false])
nonisolated(unsafe) var failed = 0
func expect(_ name: String, _ ok: Bool) { if !ok { failed += 1 }; print(ok ? "ok  " : "BAD ", name) }

@MainActor func piece(_ sheet: Sheet) -> Work { let own = Work(id: Pieces.newID(), sheet: sheet, source: .hand); Pieces.shared.save(own); return own }
@MainActor func passage(_ sheet: Sheet, tempo: Int = 60) -> Passage {
    let own = Passage(try! sheet.engraved(theEngraver, tolerant: true).piece, Settings(), tempo: tempo, extract: ("x", "", 1))
    own.bars = sheet.begins; own.schedule(start: 100, tick: own.pace)
    return own
}
@MainActor func percent(_ own: Passage) -> Int { Int((100 * own.score.points / Double(max(1, own.score.count))).rounded()) }
struct Dice: RandomNumberGenerator { var state: UInt64 = 7; mutating func next() -> UInt64 { state ^= state << 13; state ^= state >> 7; state ^= state << 17; return state } }

/// One wrong key in twelve notes costs as much as a note left out, whenever the right one follows.
@MainActor func slips() {
    let line = sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:4 F4:4 E4:4 D4:4 | C4:1")])
    func played(_ change: (Hit) -> [Hit]) -> Int { let own = passage(line); play(own, exact(own).flatMap { $0.key == 64 && $0.on < 103 ? change($0) : [$0] }); return percent(own) }
    let without = played { _ in [] }
    expect("a note left out: \(without) %, exactly: \(played { [$0] }) %", without < 100 && played { [$0] } == 100)
    let after = [80, 120, 150, 200, 280, 350, 500].map { ms in
        played { [Hit(key: 63, on: $0.on, off: $0.on + Double(ms) / 1000 - 0.01), Hit(key: 64, on: $0.on + Double(ms) / 1000, off: $0.off)] }
    }
    expect("the key beside it, corrected after 80 to 500 ms: \(after) %", after.allSatisfy { $0 >= without && $0 < 100 })
}

/// What a tap on the sign beside a note says: with the numbers of what was played.
@MainActor func told() {
    let own = passage(sheet([(0, "Bb4:4 C5:8 D5:8 C5:4 A4:4 | F4:2 r:2")], sharps: -1), tempo: 40)
    play(own, exact(own).flatMap { hit -> [Hit] in
        var hit = hit
        switch hit.on - 100 {
        case 0: hit.key += 1
        case 1.5: hit.on += 0.12
        case 3: hit.off = hit.on + 0.8
        case 4.5: return []
        case 6: hit.off += 2
        default: break
        }
        return [hit]
    })
    let said = own.reasons.sorted { $0.tick < $1.tick }.flatMap(\.info).map { $0.components(separatedBy: ", green from")[0] }
    expect("the signs in words: \(said.joined(separator: "; "))", said == ["B♮ played instead of B♭", "C late by 120 ms", "C short, held 0.8 of 1.5 s, an eighth is 0.75 s", "A missed", "A key is still down in the rest"])
}

/// Played in another key than written, a wrong key has the name of the key that was pressed, in the key that is played; its note stands on the page as it is written.
@MainActor func elsewhere() {
    // In C, played a whole step up: the E is to be an F sharp, and a G or an F is pressed.
    for (pressed, name, drawn) in [(67, "G", 65), (65, "F♮", 63)] {
        var settings = Settings(); (settings.options.transposes, settings.options.shift) = (true, 2)
        let music = sheet([(0, "C4:4 E4:4 G4:2 | C4:1")]), own = Passage(try! music.engraved(theEngraver, tolerant: true).piece, settings, tempo: 60, extract: ("x", "", 1))
        own.bars = music.begins; own.schedule(start: 100, tick: own.pace)
        play(own, exact(own).map { var hit = $0; if hit.key == 66 { hit.key = pressed }; return hit })
        let words = own.reasons.flatMap(\.words), info = own.reasons.flatMap(\.info)
        expect("a whole step up, \(name) pressed: \(words + info)", words == ["played \(name)"] && info == ["\(name) played instead of F♯ (written E)"] && own.extras.map(\.key) == [drawn])
    }
}

/// What the hands have to leave sounds on in the pedal: how long it sounds is judged, not how long the keys are down.
@MainActor func pedalled() {
    // Left hand a whole note, right hand a half note and a half rest; the next bar is far away.
    let rest = sheet([(0, "E4+G4+C5:2 r:2 | C6+E6+G6:1"), (1, "C3+G3:1 | F1+F2:1")]), far = sheet([(0, "C4+E4+G4:1 | A5+C6+F6:1"), (1, "C3+E3+G3:1 | F4+A4:1")])
    func played(_ sheet: Sheet, right: Double, left: Double, _ pedal: [(Double, Bool)], byHand: Bool = false) -> [String] {
        let own = Passage(try! sheet.engraved(theEngraver, tolerant: true).piece, Settings(), tempo: 60, extract: ("x", "", 1), isByHand: byHand)
        own.bars = sheet.begins; own.schedule(start: 100, tick: own.pace)
        play(own, exact(own).map { hit in
            var hit = hit
            if hit.on < 101 { hit.off = 100 + (own.piece.notes.contains { $0.key == hit.key && $0.staff == 0 && $0.start == 0 } ? right : left) }
            return hit
        }, pedal: pedal.map { (100 + $0.0, $0.1) })
        return own.reasons.map { "\($0.staff == 0 ? "right" : "left")\(own.piece.notes[$0.note ?? 0].key == 0 ? " rest" : "") \($0.words.joined(separator: ", "))" }.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }.sorted()
    }
    func want(_ name: String, _ found: [String], _ wanted: [String]) { expect("\(name): \(found.isEmpty ? "all green" : found.joined(separator: "; "))", found == wanted) }
    let changed = [(0.05, true), (2.1, false), (2.35, true), (4.15, false)]
    want("pedal changed at the rest, the left hand leaves after 2.9 of 4 beats", played(rest, right: 2, left: 2.9, changed), [])
    want("the same without the pedal", played(rest, right: 2, left: 2.9, []), ["left short"])
    want("the pedal not changed at the rest", played(rest, right: 2, left: 2.9, [(0.05, true), (4.15, false)]), ["right rest pedal up late"])
    want("the pedal down after the keys came up", played(rest, right: 2, left: 2.9, [(0.05, true), (2.1, false), (3.0, true), (4.15, false)]), ["left pedal down late"])
    want("the pedal up too soon, after 2.8 of 4 beats", played(rest, right: 2, left: 2.6, [(0.05, true), (2.1, false), (2.35, true), (2.8, false)]), ["left pedal up early"])
    want("the pedal still down in the next bar", played(rest, right: 2, left: 2.9, [(0.05, true), (2.1, false), (2.35, true), (6, false)]), ["left pedal up late"])
    want("whole chords, both hands leave after 2.8 beats", played(far, right: 2.8, left: 2.8, [(0.2, true), (4.1, false)]), [])
    want("the same without the pedal", played(far, right: 2.8, left: 2.8, []), ["left short", "right short"])
    want("the same in Technique: the hands have to go far", played(far, right: 2.8, left: 2.8, [(0.2, true), (4.1, false)], byHand: true), [])
    let near = sheet([(0, "C4+E4+G4:1 | C4+F4+A4:1"), (1, "C3+E3+G3:1 | F3+A3:1")])
    want("Technique, the next chord in reach: the fingers hold", played(near, right: 2.8, left: 2.8, [(0.2, true), (4.1, false)], byHand: true), ["left short", "right short"])

    // The same in either hand, with other values, with several changes in a bar, slow and fast. The keys come up after a share of their value, the
    // pedal goes down at the start and is changed at the beats named.
    func pedals(_ sheet: Sheet, _ tempo: Int, _ share: [Double], changes: [Double], isDown: Bool = true) -> [String] {
        let own = Passage(try! sheet.engraved(theEngraver, tolerant: true).piece, Settings(), tempo: tempo, extract: ("x", "", 1)), beat = 60 / Double(tempo)
        var moves: [(at: Double, down: Bool)] = []
        if isDown {
            moves.append((100 + 0.05 * beat, true))
            for change in changes { moves += [(100 + (change + 0.1) * beat, false), (100 + (change + 0.35) * beat, true)] }
            moves.append((100 + 12.1 * beat, false))
        }
        own.bars = sheet.begins; own.schedule(start: 100, tick: own.pace)
        play(own, exact(own).map { hit in
            var hit = hit
            let note = own.piece.notes.first { $0.key == hit.key && abs(Double($0.start) * own.pace + 100 - hit.on) < 0.01 }
            hit.off = hit.on + (hit.off - hit.on) * share[note?.staff ?? 0]
            return hit
        }, pedal: moves)
        return own.reasons.map { "\($0.staff == 0 ? "right" : "left")\(own.piece.notes[$0.note ?? 0].key == 0 ? " rest" : "") \($0.words.joined(separator: ", "))" }.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }.sorted()
    }
    typealias Case = (name: String, sheet: Sheet, share: [Double], changes: [Double], bare: [String])
    var cases: [Case] = []
    cases.append(("a rest in the right hand, the left one lets go early", sheet([(0, "E4+G4+C5:2 r:2 | C6+E6+G6:1"), (1, "C3+G3:1 | F1+F2:1")]), [1, 0.72], [2, 4], ["left short"]))
    cases.append(("a rest in the left hand, the right one lets go early", sheet([(0, "E5+G5+C6:1 | E3+G3+C4:1"), (1, "C2+G2:2 r:2 | F1+F2:1")]), [0.72, 1], [2, 4], ["right short"]))
    cases.append(("a rest of one beat at the end of the bar", sheet([(0, "E5+G5+C6:1 | E3+G3+C4:1"), (1, "C2+G2:2. r:4 | F1+F2:1")]), [0.86, 1], [3, 4], []))
    cases.append(("two changes in a bar", sheet([(0, "E4+G4+C5:2 A5+C6+F6:2 | D4+G4+B4:2 C6+E6+G6:2"), (1, "C3+G3:2 F1+F2:2 | G3+D4:2 C1+C2:2")]), [0.5, 0.5], [2, 4, 6], ["left short", "right short"]))
    cases.append(("four changes in a bar", sheet([(0, "E4+G4+C5:4 A5+C6+F6:4 D4+G4+B4:4 C6+E6+G6:4 | E4+G4+C5:1"), (1, "C3+G3:4 F1+F2:4 G3+D4:4 C1+C2:4 | C3+G3:1")]), [0.5, 0.5], [1, 2, 3, 4], ["left short", "right short"]))
    for own in cases { for tempo in [30, 60, 120, 200] {
        want("\(own.name), at \(tempo)", pedals(own.sheet, tempo, own.share, changes: own.changes), [])
        want("\(own.name), at \(tempo), without the pedal", pedals(own.sheet, tempo, own.share, changes: [], isDown: false), own.bare)
    } }
}

/// Marks that say how a note is played: how long, how loud, and where the beat waits.
@MainActor func marks() {
    // Every note held for a part of its length.
    func words(_ bars: String, _ part: Double) -> String {
        let own = passage(sheet([(0, bars)])); play(own, exact(own).map { var hit = $0; hit.off = hit.on + part * (hit.off - hit.on); return hit })
        return Set(own.reasons.filter { $0.tick < 1440 }.flatMap(\.words)).sorted().joined(separator: ", ")
    }
    for (name, bars, wanted) in [
        ("quarters without a mark", "C5:4 D5:4 E5:4 F5:4 | G5:1", ["short", "", "", "", "", "long"]), ("with a tenuto line", "C5:4- D5:4- E5:4- F5:4- | G5:1", ["short", "short", "short", "", "", "long"]),
        ("dots under a slur", "C5:4'( D5:4' E5:4' F5:4') | G5:1", ["short", "", "", "", "", "long"]), ("the same beside eighths", "C5:4'( D5:4' E5:4' F5:4') | G5:8 A5:8 G5:2.", ["short", "", "", "", "", "long"]),
        ("a line and a dot", "C5:4'- D5:4'- E5:4'- F5:4'- | G5:1", ["short", "", "", "", "", "long"]), ("under a slur", "C5:4( D5:4 E5:4 F5:4) | G5:1", ["short", "short", "short", "short", "", "long"]), ("with a dot", "C5:4' D5:4' E5:4' F5:4' | G5:1", ["", "", "", "", "long", "long"]),
    ] {
        let said = [0.15, 0.3, 0.5, 0.65, 1, 1.6].map { words(bars, $0) }
        expect("\(name), held for 15, 30, 50, 65, 100 and 160 %: \(said)", said == wanted)
    }
    expect("portato that reaches into the next note by a tenth: \(words("C5:4'( D5:4' E5:4' F5:4') | G5:1", 1.1)), a note without a mark: \(words("C5:4 D5:4 E5:4 F5:4 | G5:1", 1.1))", words("C5:4'( D5:4' E5:4' F5:4') | G5:1", 1.1) == "long" && words("C5:4 D5:4 E5:4 F5:4 | G5:1", 1.1) == "")
    // Accents are told, and change no colour.
    for (more, text) in [(12, "accents 12 louder"), (0, "accents as loud as the rest"), (-5, "accents 5 softer")] {
        let own = passage(sheet([(0, "C5:4 D5:4 E5:4> F5:4 | G5:4 F5:4 E5:4> D5:4")]))
        play(own, exact(own).map { var hit = $0; if [2, 6].contains(Int((hit.on - 100).rounded())) { hit.vel += more }; return hit })
        let said = own.express(touch: 0).text; expect("accents struck \(more) harder: \(said ?? "nothing"), \(percent(own)) %", said == text && percent(own) == 100)
    }
    let strict = Settings().strict
    for (name, bars, wanted) in [("without an accent", "C5:4 D5:4 E5:4 F5:4 | G5:4 F5:4 E5:4 D5:4 | C5:1", ["loud"]), ("with one", "C5:4 D5:4 E5:4 F5:4 | G5:4> F5:4 E5:4 D5:4 | C5:1", [])] {
        let own = Passage(try! sheet([(0, bars)]).engraved(theEngraver, tolerant: true).piece, Settings(), tempo: 60, extract: ("x", "", 1), strict: strict); own.schedule(start: 100, tick: own.pace)
        play(own, exact(own).map { var hit = $0; if Int((hit.on - 100).rounded()) == 4 { hit.vel += 40 }; return hit })
        let said = own.reasons.flatMap(\.words); expect("in Pieces a note 40 steps louder \(name): \(said)", said == wanted)
    }
    // A fermata on the last note of the second bar, with and without a rest after it: the next key comes later than written.
    let plain = "C5:4 D5:4 E5:4 F5:4 | G5:4 F5:4 E5:4 D5:4^ | C5:4 D5:4 E5:4 F5:4 | G5:1", rest = "C5:4 D5:4 E5:4 F5:4 | G5:4 F5:4 E5:4^ r:4 | C5:4 D5:4 E5:4 F5:4 | G5:1"
    for (name, bars, isOn, wait, lasts) in [("goes on in time", plain, true, 0.0, 0.0), ("waits for 2.3 s", plain, true, 2.3, 2.3), ("waits for 2.3 s before a rest", rest, true, 2.3, 2.3), ("waits, with the setting off", plain, false, 2.3, 0), ("comes 60 ms late", plain, true, 0.06, 0.06), ("does not go on", plain, true, 60, 5)] {
        Clock.now = 1000; Speeds.shared = Speeds(isKept: false)
        var settings = Settings(); settings.fermatas = isOn
        let work = piece(sheet([(0, bars)])), (reader, player, _, hand) = session(.passages, settings); reader.start(settings, waiting: false, part: .init(id: work.id, bars: 0..<4, tempo: 60, repeats: true))
        let own = reader.passages[0], next = 3840, begun = own.start, apart = reader.passages[1].start - own.end
        hand.change = { number, tick, _, hit in
            var hit = hit; guard number == 0 else { return [hit] }
            if tick == next { hit.on += wait; hit.off += wait } else if tick == (bars == rest ? 2880 : 3360) { hit.off += wait }
            return [hit]
        }
        hand.go(begun + 8 + min(wait, 6) + 7.9)
        let moved = own.start - begun, came = begun + 8 + lasts, clicks = player.clicks.map(\.at).filter { $0 > begun - 0.001 && $0 < own.end - 0.001 }
        let wanted = (0..<8).map { begun + Double($0) } + (0..<8).map { came + Double($0) }, words = Set(own.reasons.flatMap(\.words)).sorted()
        let isRight = abs(moved - lasts) < 0.03 && clicks.count == wanted.count && zip(clicks, wanted).allSatisfy { abs($0 - $1) < 0.03 } && !player.between.contains { $0 > begun + 8 && $0 < came - 0.001 }
        let follows = reader.passages[1].start - own.end
        expect("a fermata, the player \(name): the beat waits \((moved * 100).rounded() / 100) s, \(words.isEmpty ? "all green" : words.joined(separator: ", ")), the next one \((follows * 100).rounded() / 100) s after its end", isRight && (wait == lasts ? words.isEmpty : !words.isEmpty) && follows > 0 && abs(follows - apart) < 1e-6)
        reader.stop()
    }
    // A pause while the beat waits: after the count the music goes on with the same note.
    Clock.now = 1000; Speeds.shared = Speeds(isKept: false)
    let work = piece(sheet([(0, plain)])), (reader, player, _, hand) = session(.passages, Settings()); reader.start(Settings(), waiting: false, part: .init(id: work.id, bars: 0..<4, tempo: 60))
    var isLate = true
    hand.change = { _, tick, _, hit in var hit = hit; if tick == 3840, isLate { hit.on += 60; hit.off += 60 }; return [hit] }
    hand.go(reader.passages[0].start + 9.5); let stood = player.clicks.count; reader.pause(); isLate = false
    hand.go(Clock.now + 3); reader.resume(); hand.again(); let own = reader.passages[0]; hand.go(own.end - 0.02)
    let clicks = player.clicks[stood...].map { Int((($0.at - own.start) / own.tick).rounded()) }, words = own.reasons.flatMap(\.words)
    expect("a pause at a fermata: beats at \(clicks), \(words.isEmpty ? "all green" : words.joined(separator: ", "))", words.isEmpty && clicks == (4..<16).map { $0 * 480 })
    reader.stop()
}

/// With settings that the app saved before, in the file that SETTINGS names: a count-off between two extracts in one key, no singer in songs, and
/// without a wait one piece on the page.
@MainActor func saved() {
    guard let file = ProcessInfo.processInfo.environment["SETTINGS"], let data = FileManager.default.contents(atPath: file), let own = try? Settings(saved: data) else { return print("    no settings to try: SETTINGS names none") }
    expect("saved settings: the singer is off, the waits \(own.gap) and \(own.gapSame) beats", !own.options.sings && (own.gap, own.gapSame) == (8, 4))
    var chosen = own; chosen.options.sings = true
    expect("turned on it stays on", (try? Settings(saved: JSONEncoder().encode(chosen)))?.options.sings == true)
    for (gap, same) in [(8, 4), (0, 0)] {
        var settings = own; (settings.gap, settings.gapSame, settings.waitForPedal) = (gap, same, false)
        var pairs = 0, joined = 0, alike = 0, open = 0, inRow = 0, wrong: [String] = [], songs = 0, sounds = 0
        for round in 0..<6 {
            Clock.now = 5000 + 1000 * Double(round)
            // Songs alone, so that each has a singer.
            if round > 2 { settings.autoKeys = false; settings.reading.kinds = ["Accompaniment"] }
            let (reader, player, _, hand) = session(.keys, settings); reader.start(settings, waiting: false)
            for number in 0..<5 {
                let end = reader.passages[number].end
                hand.go(end + 0.9)
                guard reader.passages.count > number + 1 else { wrong.append("no exercise after \(number)"); break }
                let last = reader.passages[number], next = reader.passages[number + 1], isSame = last.piece.key.sharps == next.piece.key.sharps
                hand.go(next.start - 0.01)
                let beats = waited(last, next), isWhole = abs(Double(next.beats.span(beats)) * next.tick - (next.start - last.end)) < 0.01, heard = player.clicks.filter { $0.at > last.end - 0.01 && $0.at < next.start - 0.01 }.count
                pairs += isSame ? 1 : 0
                // Played through only with the same key signature, metre and tempo, and where the bar goes on. All else is counted off, by whole bars where the wait is 0.
                let isAlike = isSame && last.piece.beats == next.piece.beats && last.piece.unit == next.piece.unit && last.pace == next.pace && last.piece.lastSwing == next.piece.swings.first?.unit ?? 0
                let fits = (last.piece.ticks - last.piece.upbeat + next.piece.upbeat) % next.piece.bar == 0, bar = next.beats.count
                if next.piece.key == last.piece.key { inRow += 1; alike += isAlike ? 1 : 0; open += isAlike && !fits ? 1 : 0 }
                if next.goesOn, !isAlike || !fits { wrong.append("\(last.id) to \(next.id): played through") }
                let wanted = gap > 0 ? isSame ? same : gap : next.goesOn ? 0 : [bar, 2 * bar, 3 * bar].first { $0 > 2 }!
                if next.goesOn { joined += 1 }
                if beats != wanted || !isWhole || heard != beats { wrong.append("\(last.id) to \(next.id): \(beats) beats, \(heard) heard") }
                if next.goesOn, gap > 0 { wrong.append("\(next.id) has no heading") }
                if !next.goesOn, gap == 0, isAlike, fits, next.hand == last.hand { wrong.append("\(next.id) has a heading") }
                // The page says the same at the end of the row before.
                let row = reader.rows.last { $0.passage === last }!
                if reader.ending(of: row) != (next.goesOn ? .goesOn : .counted(wanted)) || reader.counted(after: row) != wanted { wrong.append("\(last.id): the sign at its end is \(String(describing: reader.ending(of: row))), \(reader.counted(after: row)) counted") }
            }
            songs += reader.passages.filter { !$0.piece.sung.isEmpty }.count; sounds += player.performed.count
            wrong += reader.passages.filter { $0.caption?.contains("singer") == true }.map { "\($0.id): \($0.caption!)" }
            reader.stop()
        }
        expect("the user's settings, waits \(gap) and \(same): \(pairs) pairs in one key, \(joined) joined without a count, \(alike) of \(inRow) in the same key alike in metre and tempo (\(open) of them with a bar left open), \(songs) songs, \(sounds) sounds of the app, wrong \(wrong.count) \(wrong.prefix(3))", pairs > 3 && songs > 3 && sounds == 0 && wrong.isEmpty && (joined > 3) == (gap == 0))
    }
}

/// Note by note the cursor moves on every beat, through rests and held notes, and on each note between two beats.
@MainActor func steps(_ name: String, _ bar: String, _ time: (Int, Int), _ wanted: [Int]) {
    let own = sheet([(0, bar)], time: time), piece = try! own.engraved(theEngraver, flows: true).piece, line = piece.lines[0], edges = line.edges, beats = Beats(piece)
    var last = -1.0, moves: [Int] = []
    for now in 0..<piece.bar {
        let x = line.cursor(Double(now), .notes, beat: beats[beats.number(at: Double(now))].tick, bars: own.begins, edges: edges)
        if x > last + 1 { moves.append(now) }
        last = x
    }
    expect("note by note, \(name): moves at \(moves)", moves == wanted)
}
@MainActor func cursors() {
    steps("a whole note", "C5:1 | C5:1", (4, 4), [0, 480, 960, 1440])
    steps("rests", "C5:4 r:4 r:2 | C5:1", (4, 4), [0, 480, 960, 1440])
    steps("sixteenths and a half note", "C5:16 D5:16 E5:16 F5:16 G5:4 E5:2 | C5:1", (4, 4), [0, 120, 240, 360, 480, 960, 1440])
    steps("a syncopation", "C5:8 D5:4 E5:8 G5:2 | C5:1", (4, 4), [0, 240, 480, 720, 960, 1440])
    steps("6/8", "C5:4. G5:8 E5:8 C5:8 | C5:2.", (6, 8), [0, 720, 960, 1200])
}

/// Thirds in Technique: together they are clean, one after the other not, and the tempo does not rise.
@MainActor func thirds() {
    for ms in [0, 60] {
        Clock.now = 2000; Speeds.shared = Speeds(isKept: false)
        var settings = Settings(); settings.autoTechnique = false
        (settings.technique.pushes, settings.technique.tempo, settings.technique.keys, settings.technique.materials, settings.technique.forms) = (true, 80, [MusicKey(rawValue: 7)], ["major"], [.thirds])
        settings.technique.drill.hands = 0
        let (reader, _, _, hand) = session(.technique, settings); reader.start(settings, waiting: false)
        let own = reader.passages[0]
        hand.change = { _, tick, key, hit in
            let isLow = own.piece.notes.filter { $0.start == tick && $0.key > 0 && $0.end > $0.start }.map(\.key).min() == key
            return [Hit(key: hit.key, on: hit.on + (isLow ? 0 : Double(ms) / 1000), off: hit.off)]
        }
        hand.go(own.end + 1.5)
        let report = reader.report ?? ""
        expect("thirds, the upper note \(ms) ms after the lower one: \(report)", report.contains("not clean") == (ms > 0) && !report.isEmpty)
        reader.stop()
    }
}

/// The metronome keeps to the beats of the bars, with half a beat before the first one, too, and after a pause.
@MainActor func pickups() {
    let all = [("half a beat", sheet([(0, "G4:8 | C5:4 E5:4 G5:4 E5:4 | C5:2 r:2")], pickup: 240)), ("a beat", sheet([(0, "G4:4 | C5:4 E5:4 G5:4 E5:4 | C5:2 r:2")], pickup: 480)),
               ("nothing", sheet([(0, "C5:4 E5:4 G5:4 E5:4 | C5:2 r:2")]))]
    for (name, sheet) in all {
        let work = piece(sheet); Clock.now = 1000
        let (reader, player, _, hand) = session(.passages, Settings()); reader.start(Settings(), waiting: false, part: .init(id: work.id, bars: 0..<work.sheet.bars.count, tempo: 60))
        let own = reader.passages[0], first = own.start
        hand.go(own.start + 2.7); reader.pause()
        let before = player.clicks.count
        hand.go(Clock.now + 3); reader.resume(); hand.again(); hand.go(own.end + 1)
        func ticks(_ clicks: ArraySlice<(at: Double, strong: Bool)>, _ start: Double) -> [Int] { clicks.map { Int((($0.at - start) / own.tick).rounded()) - own.piece.upbeat } }
        let one = ticks(player.clicks[..<before], first), two = ticks(player.clicks[before...], own.start)
        expect("\(name) before the first bar: ticks on the beat, also after a pause, and \(percent(own)) %", (one + two).allSatisfy { $0 % 480 == 0 } && !two.isEmpty && percent(own) == 100)
        reader.stop()
    }
}

/// A pause while the last note sounds leaves what was played as it was.
@MainActor func lastNote() {
    let work = piece(sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:4 A4:4 B4:4 G4:4 | C5:1")])); Clock.now = 2000
    let (reader, _, _, hand) = session(.passages, Settings()); reader.start(Settings(), waiting: false, part: .init(id: work.id, bars: 0..<3, tempo: 60))
    let own = reader.passages[0]
    hand.go(own.end - 2); reader.pause(); hand.go(Clock.now + 5); reader.resume(); hand.queue = []
    hand.go(own.end + 3)
    expect("paused in the last note, nothing more played: \(percent(own)) %", percent(own) == 100 && own.score.count > 8)
    reader.stop()
}

/// Without a gap a wrong first note counts once, however early it comes.
@MainActor func borders() {
    for early in [0, 0.04, 0.15] {
        Clock.now = 1000; var settings = Settings(); settings.options.dynamics = .no; (settings.gap, settings.gapSame) = (0, 0)
        let work = piece(sheet([(0, "C4:4 D4:4 E4:4 G4:4")])), (reader, _, _, hand) = session(.passages, settings)
        reader.start(settings, waiting: false, part: .init(id: work.id, bars: 0..<1, tempo: 60, repeats: true))
        hand.change = { number, tick, _, hit in number == 1 && tick == 0 ? [Hit(key: hit.key - 1, on: hit.on - early, off: hit.off)] : [hit] }
        hand.go(reader.passages[0].start + 9)
        let (one, two) = (reader.passages[0].score, reader.passages[1].score)
        expect("the first note of the second exercise wrong, \(Int(1000 * early)) ms early: \(one.points) of \(one.count), \(two.points) of \(two.count)", one.points == Double(one.count) && Double(two.count) - two.points == 1)
        reader.stop()
    }
}

/// The wait before each exercise that gets faster: the four beats that are set, a silent one of them to judge the last exercise; at speed two seconds at least.
@MainActor func countOffs() {
    // In a round through the keys the tempo of the next one is known; of one key alone it hangs on the one before, which is judged in the first beat.
    for keys in [[7, 8], [7]] { for tempo in [60, 80, 100, 120, 160] {
        Clock.now = 2000; Speeds.shared = Speeds(isKept: false)
        var settings = Settings(); settings.autoTechnique = false; (settings.gap, settings.gapSame) = (4, 4)
        (settings.technique.pushes, settings.technique.tempo, settings.technique.keys, settings.technique.materials, settings.technique.forms) = (true, tempo, Set(keys.map(MusicKey.init)), ["major"], [.run])
        let (reader, player, _, hand) = session(.technique, settings); reader.start(settings, waiting: false)
        let own = reader.passages[0]
        hand.go(own.end + 0.7)
        while reader.passages.count < 2 || Clock.now < reader.passages[1].start - 0.005 { hand.go(Clock.now + 0.004) }
        let next = reader.passages[1], count = player.clicks.filter { $0.at > own.end - 0.01 && $0.at < next.start - 0.001 }.count
        let beats = Int(((next.start - own.end) * Double(next.tempo) / 60).rounded())
        expect("\(beats) beats between two exercises at \(tempo) and \(next.tempo), \(count) of them heard", (beats, count) == (4, keys.count == 1 ? 3 : 4) && (next.tempo > tempo) == (keys.count == 1))
        reader.stop()
    } }
}

/// How many beats are counted between two exercises.
@MainActor func waited(_ last: Passage, _ next: Passage) -> Int { -next.beats.number(at: (last.end - next.start) / next.tick + Double(next.beats[0].tick) + 1) }

/// The metronome beats what a musician counts: for its ticks, the count-off, the moving bar and the tempo above the music, which goes as fast as in quarters. `beats`:
/// where they are in a bar; `words`: at 60 quarter notes a minute.
@MainActor func compound() {
    func all(_ note: String, _ count: Int) -> String { Array(repeating: "C5:\(note)", count: count).joined(separator: " ") }
    let metres: [(name: String, time: (Int, Int), bar: String, beats: [Int], strong: Set<Int>, words: String)] = [
        ("4/4", (4, 4), all("4", 4), [0, 480, 960, 1440], [0], "60 quarter"), ("3/4", (3, 4), all("4", 3), [0, 480, 960], [0], "60 quarter"), ("2/4", (2, 4), all("4", 2), [0, 480], [0], "60 quarter"), ("1/4", (1, 4), "C5:4", [0], [0], "60 quarter"),
        ("2/2", (2, 2), all("4", 4), [0, 960], [0], "30 half"), ("3/2", (3, 2), all("4", 6), [0, 960, 1920], [0], "30 half"), ("4/2", (4, 2), all("2", 4), [0, 960, 1920, 2880], [0], "30 half"), ("1/2", (1, 2), "C5:2", [0], [0], "30 half"),
        ("5/2", (5, 2), all("2", 5), [0, 960, 1920, 2880, 3840], [0], "30 half"), ("8/2", (8, 2), all("1", 4), Array(stride(from: 0, to: 7680, by: 960)), [0], "30 half"),
        ("6/4", (6, 4), all("4", 6), [0, 1440], [0], "20 dotted half"), ("6/4 as three halves", (6, 4), "C5:2 D5:2 E5:2", [0, 960, 1920], [0], "30 half"), ("9/4", (9, 4), all("4", 9), [0, 1440, 2880], [0], "20 dotted half"),
        ("5/4", (5, 4), all("4", 5), [0, 480, 960, 1440, 1920], [0], "60 quarter"), ("5/4 as 3+2", (5, 4), "C5:2. D5:2", [0, 480, 960, 1440, 1920], [0, 1440], "60 quarter"), ("5/4 as 2+3", (5, 4), "C5:2 D5:2.", [0, 480, 960, 1440, 1920], [0, 960], "60 quarter"),
        ("7/4 as 2+2+3", (7, 4), "C5:2 D5:2 E5:2.", Array(stride(from: 0, to: 3360, by: 480)), [0, 960, 1920], "60 quarter"), ("8/4", (8, 4), all("4", 8), Array(stride(from: 0, to: 3840, by: 480)), [0], "60 quarter"),
        ("3/8", (3, 8), all("8", 3), [0], [0], "40 dotted quarter"), ("6/8", (6, 8), all("8", 6), [0, 720], [0], "40 dotted quarter"), ("6/8 across its beats", (6, 8), "C5:4 D5:4 E5:4", [0, 720], [0], "40 dotted quarter"),
        ("9/8", (9, 8), all("8", 9), [0, 720, 1440], [0], "40 dotted quarter"), ("9/8 as 2+2+2+3", (9, 8), "C5:4 D5:4 E5:4 F5:4.", [0, 480, 960, 1440], [0], "120 eighth"), ("12/8", (12, 8), all("8", 12), [0, 720, 1440, 2160], [0], "40 dotted quarter"),
        ("15/8", (15, 8), all("8", 15), [0, 720, 1440, 2160, 2880], [0], "40 dotted quarter"), ("5/8", (5, 8), all("8", 5), [0, 720], [0], "120 eighth"), ("5/8 as 2+3", (5, 8), "C5:4 D5:4.", [0, 480], [0], "120 eighth"),
        ("7/8", (7, 8), all("8", 7), [0, 480, 960], [0], "120 eighth"), ("7/8 as 3+2+2", (7, 8), "C5:4. D5:4 E5:4", [0, 720, 1200], [0], "120 eighth"), ("8/8", (8, 8), all("8", 8), [0, 720, 1440], [0], "120 eighth"),
        ("10/8", (10, 8), all("8", 10), [0, 720, 1200, 1920], [0], "120 eighth"), ("11/8", (11, 8), all("8", 11), [0, 720, 1440, 2160], [0], "120 eighth"), ("13/8", (13, 8), all("8", 13), [0, 720, 1440, 2160, 2640], [0], "120 eighth"),
        ("2/8", (2, 8), all("8", 2), [0, 240], [0], "120 eighth"), ("4/8", (4, 8), all("8", 4), [0, 240, 480, 720], [0], "120 eighth"), ("4/16", (4, 16), all("16", 4), [0, 240], [0], "120 eighth"), ("16/16", (16, 16), all("16", 16), [0, 480, 960, 1440], [0], "60 quarter"),
        ("6/16", (6, 16), all("16", 6), [0, 360], [0], "80 dotted eighth"), ("9/16", (9, 16), all("16", 9), [0, 360, 720], [0], "80 dotted eighth"), ("12/16", (12, 16), all("16", 12), [0, 360, 720, 1080], [0], "80 dotted eighth"),
        ("7/16", (7, 16), all("16", 7), [0, 240, 480], [0], "240 sixteenth"), ("10/16", (10, 16), all("16", 10), [0, 360, 600, 960], [0], "240 sixteenth"), ("16/32", (16, 32), all("32", 16), [0, 240, 480, 720], [0], "120 eighth"), ("12/32", (12, 32), all("32", 12), [0, 180, 360, 540], [0], "160 dotted sixteenth")]
    for (name, time, bar, beats, strong, words) in metres { for tempo in [10, 60, 300] {
        Clock.now = 1000; Speeds.shared = Speeds(isKept: false)
        let work = piece(sheet([(0, bar + " | " + bar)], time: time))
        let (reader, player, _, hand) = session(.passages, Settings()); reader.start(Settings(), waiting: false, part: .init(id: work.id, bars: 0..<2, tempo: tempo))
        let own = reader.passages[0], whole = own.piece.bar; hand.go(own.end - 0.02)
        func place(_ at: Double) -> Int { Int(((at - own.start) / own.tick).rounded()) }
        let clicks = player.clicks.filter { $0.at < own.end - 0.001 }.map { (tick: place($0.at), strong: $0.strong) }
        // Four beats of the bar before are counted off.
        let count = (0..<4).map { number -> Int in let place = -1 - number, bar = Int((Double(place) / Double(beats.count)).rounded(.down)); return bar * whole + beats[place - bar * beats.count] }.reversed()
        let wanted = count + beats + beats.map { $0 + whole }
        var odd: [String] = []
        if clicks.map(\.tick) != wanted { odd.append("beats at \(clicks.map(\.tick)), not \(wanted)") }
        if clicks.contains(where: { $0.strong != strong.contains((($0.tick % whole) + whole) % whole) }) { odd.append("strong at \(clicks.filter(\.strong).map(\.tick))") }
        let line = own.piece.lines[0]
        var moves: [Int] = [], last = -1.0
        for now in 0..<whole { let x = line.cursor(Double(now), .beats, beat: own.beats[own.beats.number(at: Double(now))].tick, bars: own.bars, edges: line.edges); if x > last + 1 { moves.append(now); last = x } }
        if moves != beats { odd.append("the bar moves at \(moves)") }
        let heading = own.caption!.components(separatedBy: " · ").last!, number = Double(words.prefix { $0 != " " })! * Double(tempo) / 60
        if heading != "\(Int(number.rounded())) \(words.drop { $0 != " " }.dropFirst()) notes a minute" { odd.append(heading) }
        if abs(own.tick - 60 / Double(tempo) / 480) > 1e-9 { odd.append("another speed") }
        let sounds = (clicks.map(\.tick) + player.between.filter { $0 < own.end - 0.001 }.map(place)).sorted(), gaps = zip(sounds, sounds.dropFirst()).map { Double($1 - $0) * own.tick }
        if gaps.max()! > 1.001 { odd.append("\(gaps.max()!) s without a tick") }
        if player.between.count > 0, gaps.min()! < 0.199 { odd.append("\(gaps.min()!) s between two ticks") }
        expect("\(name) at \(tempo): \(heading), beats \(beats), ticks \(((gaps.min()! * 100).rounded()) / 100) to \(((gaps.max()! * 100).rounded()) / 100) s apart\(odd.isEmpty ? "" : ": \(odd)")", odd.isEmpty)
        reader.stop()
    } }
    // A few notes across the beat are no other metre: 3 of 105 in 9/8, and none at all in 12/8.
    func groups(_ beats: Int, _ plain: Int, _ across: Int) -> [Int] { Metre(beats, 8, notes: Array(repeating: 0..<240, count: plain) + Array(repeating: 480..<960, count: across)).groups }
    let found = [groups(9, 102, 3), groups(9, 97, 4), groups(9, 78, 9), groups(12, 13, 5), groups(9, 0, 0)]
    expect("notes across the beat, 3 of 105, 4 of 101, 9 of 87 in 9/8, 5 of 18 in 12/8: \(found)", found == [[3, 3, 3], [3, 3, 3], [2, 2, 2, 3], [3, 3, 3, 3], [3, 3, 3]])
    // A piece that changes its metre: the beat changes with it, and eighths tick where beats of two lengths meet.
    Clock.now = 1000; Speeds.shared = Speeds(isKept: false)
    var mixed = sheet([(0, "C5:4 D5:4 E5:4 F5:4 | C5:4 D5:4 E5:4 F5:4 | C5:4. D5:4. | C5:4. D5:4. | C5:2 D5:2")])
    (mixed.bars[2].time, mixed.bars[4].time) = (Sheet.Time(beats: 6, unit: 8), Sheet.Time(beats: 2, unit: 2))
    let work = piece(mixed), (reader, player, _, hand) = session(.passages, Settings()); reader.start(Settings(), waiting: false, part: .init(id: work.id, bars: 0..<5, tempo: 60))
    let own = reader.passages[0]; hand.go(own.end - 0.02)
    func places(_ all: [Double]) -> [Int] { all.map { Int((($0 - own.start) / own.tick).rounded()) }.filter { (0..<own.piece.ticks).contains($0) } }
    let beats = places(player.clicks.map(\.at)), between = places(player.between)
    expect("4/4, 6/8, 2/2 in one piece: beats at \(beats), between them \(between.count), strong \(places(player.clicks.filter(\.strong).map(\.at)))",
           beats == [0, 480, 960, 1440, 1920, 2400, 2880, 3360, 3840, 4560, 5280, 6000, 6720, 7680] && places(player.clicks.filter(\.strong).map(\.at)) == [0, 1920, 3840, 5280, 6720] && between.filter { $0 < 1920 }.isEmpty && between.filter { (1920..<3840).contains($0) } == [2160, 2640, 3120, 3600])
    reader.stop()
    // Every other bar without the metronome, whatever its length.
    Clock.now = 2000; var silent = Settings(); (silent.playing.options.clickBars, silent.playing.options.silentBars) = (1, 1)
    let (other, clicker, _, fingers) = session(.passages, silent); other.start(silent, waiting: false, part: .init(id: work.id, bars: 0..<5, tempo: 60))
    let same = other.passages[0]; fingers.go(same.end - 0.02)
    let left = clicker.clicks.map { Int((($0.at - same.start) / same.tick).rounded()) }.filter { (0..<same.piece.ticks).contains($0) }
    expect("every other bar of it silent: beats at \(left)", left == [0, 480, 960, 1440, 3840, 4560, 6720, 7680])
    other.stop()
    // What the page says goes before the rule: groups, the sign for halves, a tempo mark that names halves or eighths.
    func read(_ time: String, _ mark: String = "") -> String {
        let text = "<score-partwise><part-list><score-part id='P1'><part-name/></score-part></part-list><part id='P1'><measure number='1'><attributes><divisions>2</divisions>\(time)</attributes>\(mark)<note><pitch><step>C</step><octave>5</octave></pitch><duration>8</duration><type>whole</type></note></measure></part></score-partwise>"
        let own = try! Sheet(Node.read(Data(text.utf8))!).metres[0]; return "\(own.groups.map(String.init).joined(separator: "+"))/\(own.unit) \(own.tempo(60))"
    }
    func time(_ beats: String, _ unit: Int, _ sign: String = "") -> String { "<time\(sign)><beats>\(beats)</beats><beat-type>\(unit)</beat-type></time>" }
    func mark(_ note: String, _ speed: String = "<per-minute>80</per-minute>") -> String { "<direction><direction-type><metronome><beat-unit>\(note)</beat-unit>\(speed)</metronome></direction-type></direction>" }
    let said = [read(time("3+2+2", 8)), read(time("4", 4, " symbol='cut'")), read(time("4", 4, " symbol='common'")), read(time("4", 4), mark("half")), read(time("4", 4), mark("half", "<beat-unit>quarter</beat-unit>")), read(time("2", 2), mark("quarter")), read(time("6", 8), mark("eighth")), read(time("6", 8), mark("quarter"))]
    expect("what the page says: \(said)", said == ["3+2+2/8 120 eighth notes a minute", "2+2/4 30 half notes a minute", "4/4 60 quarter notes a minute", "2+2/4 30 half notes a minute", "4/4 60 quarter notes a minute", "2/2 30 half notes a minute", "6/8 120 eighth notes a minute", "3+3/8 40 dotted quarter notes a minute"])
    var settings = Settings(); (settings.autoKeys, settings.waitForPedal, settings.reading.metres) = (false, false, ["3/8", "6/8", "9/8", "12/8"])
    var seen: [String: Int] = [:], odd: [String] = [], others: [String] = []
    for round in 0..<4 {
        Clock.now = 3000 + 2000 * Double(round)
        let (reader, player, _, hand) = session(.keys, settings); reader.start(settings, waiting: false)
        for number in 0..<5 {
            guard reader.passages.count > number else { break }
            let own = reader.passages[number], start = number == 0 ? own.start : reader.passages[number - 1].end; hand.go(own.end + 1.2)
            guard own.piece.isCompound else { continue }
            // Where the notes lie in other groups these are counted, as in Blue Rondo a la Turk: 32 of 12,393 such extracts.
            guard own.piece.metre.lengths.allSatisfy({ $0 * own.piece.unit == 5760 }) else { others.append("\(own.id) \(own.piece.metre.groups)"); continue }
            seen["\(own.piece.beats)/\(own.piece.unit)", default: 0] += 1
            let beat = 720.0 * 8 / Double(own.piece.unit) * own.tick, heard = player.clicks.map(\.at).filter { $0 > start - 0.001 && $0 < own.end - 0.001 }
            if zip(heard, heard.dropFirst()).contains(where: { abs($1 - $0 - beat) > 0.002 }) { odd.append("\(own.id): clicks \(heard.prefix(5).map { ($0 - own.start) / beat })") }
            if number > 0 { let count = heard.filter { $0 < own.start - 0.001 }.count; if count != (reader.passages[number - 1].piece.key.sharps == own.piece.key.sharps ? 4 : 8) { odd.append("\(own.id): \(count) counted") } }
            if !own.caption!.contains("dotted \(own.piece.unit == 8 ? "quarter" : "eighth") notes a minute") { odd.append(own.caption!) }
            // As fast as before: the tempo is that of quarter notes.
            if abs(own.tick - 60 / Double(own.tempo) / Double(Piece.quarter)) > 1e-9 { odd.append("\(own.id): another speed") }
        }
        reader.stop()
    }
    expect("extracts: \(seen.sorted { $0.key < $1.key }.map { "\($0.value) in \($0.key)" }.joined(separator: ", ")), in other groups \(others), odd \(odd.count) \(odd.prefix(3))", odd.isEmpty && !seen.isEmpty && others.count < 3)
}

/// Between slow beats the metronome ticks too, in the count and after a pause as well: at places where the written notes have their own, and never where a hand divides the beat otherwise.
@MainActor func ticksBetween() {
    /// `parts`: the ticks of each beat, that of the beat itself among them.
    func check(_ name: String, _ subject: Subject, _ settings: Settings, _ part: SightReader.Part?, _ parts: Int, pauses: Bool) {
        Clock.now = 1000; Speeds.shared = Speeds(isKept: false)
        let (reader, player, _, hand) = session(subject, settings); reader.start(settings, waiting: false, part: part)
        var own = reader.passages[0], odd: [String] = []
        func look(_ clicks: [(at: Double, strong: Bool)], _ between: [Double], _ start: Double) {
            let clicks = clicks.map(\.at).filter { $0 < own.end - 0.001 }, between = between.filter { $0 < own.end - 0.001 }
            if !clicks.contains(where: { $0 < start - 0.001 }) { odd.append("no count") }
            var count = 0
            for at in clicks {
                let tick = Int(((at - own.start) / own.tick).rounded()), isPlain = (own.tapping?.bends ?? []).isEmpty && own.swing == 0.5
                let from = isPlain ? tick : (own.piece.upbeat % own.beat - 20 * own.beat..<own.piece.ticks).first { abs(own.sounds($0) * own.tick + own.start - at) < 0.0005 } ?? tick
                let places = (1..<parts).map { from + $0 * own.beat / parts }.filter { $0 < own.piece.ticks }.map { own.start + own.sounds($0) * own.tick }
                let end = own.start + own.sounds(from + own.beat) * own.tick, heard = between.filter { $0 > at + 0.001 && $0 < end - 0.001 }
                count += heard.count
                if heard.count != places.count || zip(heard, places).contains(where: { abs($0 - $1) > 0.002 }) { odd.append("beat \(Double(from) / Double(own.beat)): \(heard.map { Int((1000 * ($0 - at)).rounded()) }) ms, not \(places.map { Int((1000 * ($0 - at)).rounded()) })") }
            }
            if count != between.count { odd.append("\(between.count - count) ticks without a beat") }
            let all = (clicks + between).sorted()
            if let least = zip(all, all.dropFirst()).map({ $1 - $0 }).min(), least < min(0.2, Double(own.beat) * own.tick / Double(parts)) - 0.003 { odd.append("\(Int(1000 * least)) ms between two") }
        }
        if pauses {
            hand.go(own.start + 2.2 * Double(own.beat) * own.tick); reader.pause()
            let (clicks, between) = (player.clicks.count, player.between.count)
            hand.go(Clock.now + 3); reader.resume(); own = reader.passages[0]; hand.again(); hand.go(own.end - 0.1)
            look(Array(player.clicks[clicks...]), Array(player.between[between...]), own.start + own.sounds(reader.from) * own.tick)
        } else {
            hand.go(own.end - 0.1)
            look(player.clicks, player.between, own.start)
        }
        expect("\(name): \(parts) ticks to a beat\(odd.isEmpty ? "" : ", but \(odd.count) times not: \(odd.prefix(3))")", odd.isEmpty)
        reader.stop()
    }
    let plain = piece(sheet([(0, "C4:4 D4:8 E4:8 F4:4 G4:4 | C5:2 G4:4 E4:4 | C4:1")])), eighths = piece(sheet([(0, "C4:8 D4:8 E4:8 F4:4 G4:8 | C5:4. G4:4.")], time: (6, 8)))
    let threes = piece(sheet([(0, "C4:8t D4:8t E4:8t F4:4 G4:8t F4:8t E4:8t D4:4 | C4:1"), (1, "C3:4 G3:4 C3:4 G3:4 | C3:1")]))
    let against = piece(sheet([(0, "C4:8t D4:8t E4:8t C4:8t D4:8t E4:8t G4:8t F4:8t E4:8t G4:8t F4:8t E4:8t"), (1, "C3:8 G3:8 C3:8 G3:8 C3:8 G3:8 C3:8 G3:8")]))
    func read(_ name: String, _ work: Work, _ tempo: Int, _ parts: Int, pauses: Bool = false, with settings: Settings = Settings()) {
        check("\(name) at \(tempo)\(pauses ? " after a pause" : "")", .passages, settings, .init(id: work.id, bars: 0..<work.sheet.bars.count, tempo: tempo), parts, pauses: pauses)
    }
    for (tempo, parts) in [(30, 4), (39, 4), (45, 2), (59, 2), (60, 1), (90, 1)] { read("4/4", plain, tempo, parts) }
    // The beat is a dotted quarter: 40 of them a minute at 60.
    for (tempo, parts) in [(30, 6), (45, 3), (60, 3), (87, 3), (90, 1), (120, 1)] { read("6/8", eighths, tempo, parts, pauses: tempo == 60) }
    // Six to a beat would be too fast from 51 on: the ticks go with the hand in eighths.
    for (tempo, parts) in [(30, 6), (45, 6), (55, 2), (60, 1)] { read("three against two", against, tempo, parts) }
    // Seven and nine to a beat, whose times are rounded: seven tick below 60, too, where they are closer than 0.2 s.
    let sevens = piece(sheet([(0, "C4:16s D4:16s E4:16s F4:16s G4:16s F4:16s E4:16s D4:4 C4:16s D4:16s E4:16s F4:16s G4:16s F4:16s E4:16s D4:4 | C4:1"), (1, "C3:4 G3:4 C3:4 G3:4 | C3:1")]))
    for (tempo, parts) in [(12, 7), (30, 7), (42, 7), (43, 7), (50, 7), (59, 7), (60, 1)] { read("seven to a beat", sevens, tempo, parts, pauses: tempo == 50) }
    expect("the parts of rounded times: \([7, 9, 11, 13, 14].map { all in Ticks.parts(Set((1..<all).map { Int((Double($0) * 480 / Double(all)).rounded()) }), of: 480) })", [5, 7, 8, 9, 11, 13, 14, 16, 32].allSatisfy { all in
        [240, 480, 720, 960, 1440].allSatisfy { beat in beat / all < 15 || Ticks.parts(Set((1..<all).map { Int((Double($0 * beat) / Double(all)).rounded()) }), of: beat) == all }
    })
    // From the slowest tempo there is up to 59, whatever the hands divide the beat into: no more than a second without a tick, and none closer than 0.2 s
    // but where the hands have no slower division.
    let all: [(hands: [Int], isCompound: Bool)] = [([], false), ([2], false), ([3], false), ([4], false), ([5], false), ([6], false), ([7], false), ([8], false), ([9], false), ([11], false), ([13], false), ([14], false), ([5, 7], false), ([7, 11], false), ([2, 3], false), ([3, 4], false), ([2, 5], false),
                                                   ([], true), ([3], true), ([6], true), ([2], true), ([4], true), ([2, 3], true), ([3, 4], true), ([5], true), ([7], true), ([11], true)]
    var silent: [String] = []
    for (hands, isCompound) in all {
        for tempo in 10..<60 {
            let seconds = 60 / Double(tempo) * (isCompound ? 1.5 : 1), parts = Ticks.parts(seconds, hands, isCompound: isCompound, Settings()), gap = seconds / Double(parts)
            let slowest = hands.map { hand in (2...hand).first { hand % $0 == 0 }! }.min() ?? 2
            if parts < 2 || gap > 1.001 || gap < 0.199 && parts != slowest { silent.append("\(hands)\(isCompound ? " in 6/8" : "") at \(tempo): \(parts), \((100 * gap).rounded() / 100) s") }
        }
    }
    expect("ticks from 10 to 59: \(silent.isEmpty ? "all" : "but \(silent)")", silent.isEmpty)
    expect("seven to a beat from 43 to 59: seven", (43...59).allSatisfy { Ticks.parts(60 / Double($0), [7], Settings()) == 7 })
    var few = Settings(); few.divideMost = 100
    expect("no more than 100 a minute set: from 10 to 59 no beat without ticks", all.allSatisfy { own in (10..<60).allSatisfy { Ticks.parts(60 / Double($0) * (own.isCompound ? 1.5 : 1), own.hands, isCompound: own.isCompound, few) > 1 || Double($0) / (own.isCompound ? 1.5 : 1) >= 60 } })
    expect("as written", [Ticks.parts(6, [2], Settings()), Ticks.parts(6, [3], Settings()), Ticks.parts(9, [3], isCompound: true, Settings()), Ticks.parts(2, [3, 4], Settings()), Ticks.parts(60.0 / 59, [2, 3], Settings())] == [8, 12, 12, 4, 2])
    for tempo in [30, 45] { read("4/4", plain, tempo, tempo == 30 ? 4 : 2, pauses: true); read("three against two", against, tempo, 6, pauses: true) }
    var off = Settings(); off.divides = false
    read("switched off, 4/4", plain, 30, 1, with: off)
    var some = Settings(); (some.playing.options.clickBars, some.playing.options.silentBars) = (1, 1)
    read("every other bar silent, 4/4", plain, 45, 2, with: some)
    func tap(_ name: String, _ tempo: Int, _ parts: Int, pauses: Bool = false, _ change: (inout Rhythm) -> Void) {
        var settings = Settings(); settings.autoRhythm = false; settings.rhythm.tempo = tempo; change(&settings.rhythm)
        check("Rhythm, \(name) at \(tempo)\(pauses ? " after a pause" : "")", .rhythm, settings, nil, parts, pauses: pauses)
    }
    for (tempo, parts) in [(39, 4), (45, 2), (60, 1)] { tap("syncopated eighths, the beat in the other hand", tempo, parts) { ($0.skills, $0.hands) = (["syncopes"], .beatLeft) } }
    for (tempo, parts) in [(20, 6), (30, 3), (45, 3), (60, 1)] { tap("three to a beat", tempo, parts, pauses: tempo == 30) { ($0.skills, $0.metres) = (["compound"], [Metre([3, 3], 8)]) } }
    for (tempo, parts) in [(45, 2), (60, 1)] { tap("swing", tempo, parts) { $0.skills = ["swing"] } }
    for (tempo, parts) in [(45, 6), (60, 1)] { tap("three against two", tempo, parts) { ($0.kind, $0.ratio) = (.against, Ratio()) } }
    tap("five against four", 30, 4) { ($0.kind, $0.ratio) = (.against, Ratio(right: 5, left: 4)) }

    let old = try! Settings(saved: Data(#"{"weakBeat":50}"#.utf8))
    expect("the settings of the versions before have the ticks between", old.weakBeat == 50 && old.divides && (old.divideBelow, old.divideLeast, old.divideMost, old.betweenBeat) == (60, 80, 300, 60))

    // Where a piece has threes in some beats only, each beat ticks as its own notes do.
    Clock.now = 1000
    let (reader, player, _, hand) = session(.passages, Settings()); reader.start(Settings(), waiting: false, part: .init(id: threes.id, bars: 0..<2, tempo: 45))
    let own = reader.passages[0]; hand.go(own.end - 0.1)
    let places = player.between.map { Int((($0 - own.start) / own.tick).rounded()) }.filter { (0..<1920).contains($0) }
    expect("threes in the first and the third beat at 45: \(places)", places.filter { $0 < 480 } == [160, 320] && places.filter { (960..<1440).contains($0) } == [1120, 1280])
    reader.stop()

    // While the beat is the player's own, nothing ticks between; waves of the tempo take the ticks along.
    for skill in ["alone", "waves"] where Skill.all.contains(where: { $0.id == skill }) {
        Clock.now = 1000
        var settings = Settings(); settings.autoRhythm = false; (settings.rhythm.tempo, settings.rhythm.skills) = (45, [skill])
        let (reader, player, _, hand) = session(.rhythm, settings); reader.start(settings, waiting: false)
        let own = reader.passages[0], tapping = own.tapping!; hand.go(own.end - 0.1)
        let lone = player.between.filter { at in tapping.isSparse && tapping.bends.contains { at > own.start + own.sounds($0.start) * own.tick + 0.001 && at < own.start + own.sounds($0.end) * own.tick - 0.001 } }
        expect("Rhythm, \(skill) at 45: \(player.between.count) ticks between, \(lone.count) of them where the beat is left out", lone.isEmpty && !player.between.isEmpty)
        reader.stop()
    }

    // Improvisation goes by the real clock: its count of four beats and two more, all at once.
    let solos = [("I-V-vi-IV", 30, 4), ("I-V-vi-IV", 45, 2), ("I-V-vi-IV", 60, 1), ("ii7-V7-Imaj7*2", 45, 2)].map { id, tempo, parts in
        var settings = Settings(); settings.autoSolo = false; (settings.solo.progressions, settings.solo.ways, settings.solo.tempo, settings.solo.listens) = ([id], [.tones], tempo, false)
        let (reader, player, statistics, _) = session(.solo, settings), trainer = Soloist(player, statistics, reader.course)
        trainer.enter(); trainer.start(settings, waiting: false)
        return (name: "\(id) at \(tempo)", tempo, parts, player, trainer, swing: Double(settings.solo.swing) / 100)
    }
    let end = Date.now + 13
    while Date.now < end { RunLoop.main.run(mode: .default, before: min(end, .now + 0.005)) }
    for (name, tempo, parts, player, trainer, swing) in solos {
        let all = (player.clicks.map(\.at) + player.between).sorted(), beat = 60 / Double(tempo), isSwung = trainer.exercise!.isSwung
        // Each click as a part of its beat.
        let odd = all.map { at in let part = (at - all[0]) / beat; return part - (part + 0.001).rounded(.down) }.enumerated().filter { number, part in
            let straight = Double(number % parts) / Double(parts)
            return abs(part - (isSwung && straight == 0.5 ? swing : straight)) > 0.005
        }
        let loud = player.clicks.map { Int((($0.at - all[0]) / beat).rounded()) }
        expect("Improvisation, \(name)\(isSwung ? ", swung" : ""): \(parts) ticks to a beat, \(all.count) in all, the beats \(loud)\(odd.isEmpty ? "" : ", but \(odd)")", odd.isEmpty && all.count >= 6 * parts && loud.prefix(4) == [0, 1, 2, 3] && (isSwung && parts == 1 ? loud.dropFirst(4).allSatisfy { $0 % 2 == 1 } : loud == Array(loud.indices)))
        trainer.stop()
    }
}

/// Between two exercises four beats in the same key signature, eight in another; without a wait they are one piece on the page, and what has a heading is counted off.
@MainActor func waits() {
    let first = Settings()
    expect("the waits at first", first.gap == 8 && first.gapSame == 4)
    func old(_ text: String) -> [Int] { let own = try! Settings(saved: Data(text.utf8)); return [own.gap, own.gapSame] }
    expect("the waits of the versions before, changed or not", old(#"{"gap":4,"gapInKey":false}"#) == [8, 4] && old(#"{"gap":8,"gapInKey":false}"#) == [8, 4] && old(#"{"gap":2,"gapInKey":true}"#) == [2, 4] && old(#"{"gap":4,"gapSame":3}"#) == [4, 3])
    for (gap, same) in [(8, 4), (0, 0), (1, 0), (0, 5)] {
        for subject in [Subject.rhythm, .harmony] {
            Clock.now = 3000
            var settings = Settings(); (settings.gap, settings.gapSame, settings.autoRhythm, settings.autoHarmony) = (gap, same, false, false)
            settings.harmony.keys = [MusicKey(rawValue: 7), MusicKey(rawValue: 22), MusicKey(rawValue: 4)]
            // One of them in minor, so that C major and A minor follow each other.
            settings.harmony.progressions.insert(Progression.all.first { $0.isMinor && $0.bars == 4 && Voicing.close.suits($0) }!.id)
            let (reader, player, _, hand) = session(subject, settings); reader.start(settings, waiting: false)
            while reader.passages.count < 9 { hand.go(reader.passages.last!.end + 0.1) }
            // More exercises may stand ready than were played.
            hand.go(max(Clock.now, reader.passages[7].start + 0.1))
            var odd: [String] = [], kinds: Set<Bool> = []
            for (last, next) in zip(reader.passages, reader.passages.dropFirst()).prefix(7) {
                let isSame = last.piece.key.sharps == next.piece.key.sharps, beats = waited(last, next), own = isSame ? same : gap
                let count = player.clicks.filter { $0.at > last.end - 0.01 && $0.at < next.start - 0.001 }.count
                kinds.insert(isSame)
                let bar = next.beats.count, isAlike = isSame && (last.piece.beats, last.piece.unit) == (next.piece.beats, next.piece.unit)
                // What changes is counted off by whole bars where the wait is 0.
                if beats != (next.goesOn ? 0 : own == 0 ? [bar, 2 * bar, 3 * bar].first { $0 > 2 }! : own) || count != beats || next.goesOn && (own != 0 || !isAlike) { odd.append("\(isSame) \(beats) beats, \(count) heard, goes on \(next.goesOn)") }
            }
            expect("\(subject.rawValue), \(gap) and \(same) beats between two exercises, signatures \(reader.passages.prefix(8).map(\.piece.key.sharps))\(odd.isEmpty ? "" : ": \(odd)")", odd.isEmpty && (subject == .rhythm || kinds.count == 2))
            if gap == 0, same == 0, subject == .rhythm { expect("without a wait a rhythm goes on without a heading in the same metre", zip(reader.passages, reader.passages.dropFirst()).prefix(7).allSatisfy { $1.goesOn == ($0.piece.beats == $1.piece.beats && $0.piece.unit == $1.piece.unit) }) }
            reader.stop()
        }
    }
}

/// Legato: the keys joined, not short ones, at any speed.
@MainActor func legato() {
    for (tempo, figure) in [(60, 1), (60, 2), (60, 4), (120, 2), (120, 4)] {
        let clean = [25, 50, 60, 90, 100].filter { part in
            var drill = Drill("major:run", speed: Double(tempo * figure), hand: 0, variation: nil)
            (drill.figure, drill.octaves, drill.hands, drill.touch) = (figure, 1, 0, .legato)
            let settings = Settings(), own = Passage(try! drill.piece(in: MusicKey(rawValue: 7), theEngraver), settings, tempo: tempo, hand: 0, extract: ("d", "", 1), strict: settings.strict)
            own.schedule(start: 100, tick: own.pace)
            play(own, exact(own).map { Hit(key: $0.key, on: $0.on, off: $0.on + 60.0 / Double(tempo * figure) * Double(part) / 100) })
            return own.isClean
        }
        expect("legato, \(60000 / tempo / figure) ms a note: clean with each key held \(clean) %", clean == [90, 100])
    }
}

/// Rhythm: long and short in turns is not even; what a steady hand scatters is.
@MainActor func evenness() {
    var dice = Dice()
    func bell(_ width: Double) -> Double { (-2 * Foundation.log(Double.random(in: 1e-9..<1, using: &dice))).squareRoot() * cos(2 * .pi * Double.random(in: 0..<1, using: &dice)) * width }
    for (skill, tempo) in [("sixteenths", 60), ("sixteenths", 90)] {
        func played(_ swing: Double, _ width: Double) -> Int {
            var sum = 0.0
            for _ in 0..<12 {
                Clock.now = 1000; var settings = Settings(); settings.autoRhythm = false; (settings.rhythm.skills, settings.rhythm.tempo) = ([skill], tempo)
                let (reader, _, _, hand) = session(.rhythm, settings); reader.start(settings, waiting: false)
                let own = reader.passages[0]
                hand.change = { _, tick, _, hit in let off = (tick / 120 % 2 == 1 ? swing : 0) + bell(width); return [Hit(key: hit.key, on: hit.on + off, off: hit.off + off)] }
                hand.go(own.end + 1.3); sum += own.score.points / Double(own.score.count) / 12; reader.stop()
            }
            return Int((100 * sum).rounded())
        }
        let swung = played(0.06, 0), steady = played(0, 0.006)
        expect("\(skill) at \(tempo): long and short by 60 ms \(swung) %, steady \(steady) %", swung < 97 && steady >= 97)
    }
}

/// Extracts of all files, played as written, are right all over.
@MainActor func library() {
    let library = Library.shared
    var count = 0, wrong: [String] = []
    for index in stride(from: 5, to: library.extracts.count, by: 401) {
        guard let own = try? Sheet(library.music(index).root), let music = try? library.piece(index, in: MusicKey(rawValue: own.sharps(at: 0) + 7 + (library.extracts[index].isMinor ? 15 : 0))) else { continue }
        let passage = Passage(music, Settings(), tempo: 60, extract: ("x", "", 1)); passage.schedule(start: 100, tick: passage.pace)
        play(passage, exact(passage).map { hit in
            let short = isShort(passage, hit.key, Int(((hit.on - 100) / passage.tick).rounded()))
            return short ? Hit(key: hit.key, on: hit.on, off: (hit.on + hit.off) / 2) : hit
        })
        count += 1; if passage.score.points < Double(passage.score.count) { wrong.append(library.id(index)) }
    }
    expect("\(count) extracts of the library exactly played, below 100 %: \(wrong.count) \(wrong.prefix(4))", count > 0 && wrong.isEmpty)
}

/// A training as it is set, and whether it begins with a check-up.
@MainActor let trainings: [(name: String, subject: Subject, isCheckUp: Bool, part: Bool, set: (inout Settings) -> Void)] = {
    let subjects: [(Subject, WritableKeyPath<Settings, Bool>)] = [(.rhythm, \.autoRhythm), (.technique, \.autoTechnique), (.harmony, \.autoHarmony), (.leads, \.autoLeads), (.keys, \.autoKeys), (.spare, \.autoSpare), (.transposing, \.autoTransposing)]
    var all: [(name: String, subject: Subject, isCheckUp: Bool, part: Bool, set: (inout Settings) -> Void)] = []
    for (subject, automatic) in subjects {
        all += [("\(subject.rawValue), check-up", subject, true, false, { _ in }), ("\(subject.rawValue), automatic", subject, false, false, { _ in }), ("\(subject.rawValue), chosen", subject, false, false, { $0[keyPath: automatic] = false })]
    }
    for (subject, _) in subjects where [.rhythm, .harmony, .leads].contains(subject) {
        for isCheckUp in [true, false] { all.append(("heard first: \(subject.rawValue), \(isCheckUp ? "check-up" : "automatic")", subject, isCheckUp, false, { $0.listens = true })) }
    }
    all += [("spare, chosen, heard first", .spare, false, false, { ($0.autoSpare, $0.spare.step, $0.spare.levelLow, $0.spare.levelHigh, $0.spare.listens) = (false, .chord, 45, 55, true) }),
            ("spare, chosen, no beat", .spare, false, false, { ($0.autoSpare, $0.spare.step, $0.spare.levelLow, $0.spare.levelHigh, $0.spare.isFree) = (false, .chord, 45, 55, true) }),
            ("spare, automatic, heard first, no beat", .spare, false, false, { ($0.spare.listens, $0.spare.isFree) = (true, true) })]
    all.append(("technique, chosen, faster each time", .technique, false, false, { ($0.autoTechnique, $0.technique.pushes) = (false, true) }))
    all += [("a piece", .passages, false, true, { _ in }), ("passages, automatic", .passages, false, false, { _ in })]
    return all
}()

/// A pause skips nothing: whenever it comes, what stands on the page then is played after it, also when the exercise before it was the last one of a check-up or a block.
@MainActor func pauses() {
    let moments: [(name: String, at: (Passage) -> Double)] = [
        ("counted off", { $0.start - 0.7 }), ("before the first note", { $0.start - 0.05 }), ("in the middle", { $0.start + 0.5 * ($0.end - $0.start) }),
        ("0.3 s after it", { $0.end + 0.3 }), ("0.8 s after it", { $0.end + 0.8 }), ("1.5 s after it", { $0.end + 1.5 }), ("3 s after it", { $0.end + 3 })]
    var work = piece(sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:4 A4:4 B4:4 G4:4 | C5:1")]))
    // A passage of it is worked by itself.
    work.excerpts = [Excerpt(id: work.id + "/1", bars: 0..<3)]; Pieces.shared.save(work)
    for own in trainings where CommandLine.arguments.count < 3 || own.name.hasPrefix(CommandLine.arguments[2]) {
        UserDefaults.standard.register(defaults: ["checkUp": own.isCheckUp])
        var odd: [String] = [], count = 0, examples = 0
        for (moment, at) in moments { for ends in [false, true] { for number in [0, 1] {
            Clock.now = 2000; Speeds.shared = Speeds(isKept: false)
            var settings = Settings(); own.set(&settings); settings.options.dynamics = .no
            let (reader, _, _, hand) = session(own.subject, settings), name = "\(moment) of \(number + 1)\(ends ? ", the last one" : "")"
            hand.change = { number, tick, key, hit in
                let own = reader.passages[number], short = isShort(own, key, tick)
                return [short ? Hit(key: hit.key, on: hit.on, off: (hit.on + hit.off) / 2) : hit]
            }
            var isOver = false, ended = 0
            (reader.isOver, reader.onEnd) = ({ _ in isOver }, { ended += 1 })
            reader.start(settings, waiting: false, part: own.part ? .init(id: work.id, bars: 0..<3, tempo: 60, repeats: true) : nil)
            guard reader.phase == .playing, reader.course.isPlacing == own.isCheckUp else { odd.append("\(name): it does not begin so"); continue }
            // What comes after a practice round in free tempo has its time when that is over; such a one has its middle where half of it was played.
            hand.go(Clock.now + 600) { reader.passages.count > number && reader.passages[number].isScheduled }
            let chosen = reader.passages[number]
            if chosen.isFree, moment.contains("middle") || moment.contains("after") { hand.go(Clock.now + 600) { chosen.end < .infinity || moment.contains("middle") && chosen.waiting ?? .max >= chosen.piece.ticks / 2 } }
            if at(chosen) < .infinity { hand.go(at(chosen)) }
            isOver = ends
            let before = reader.passages
            reader.pause()
            // The exercise that was open or is next, and all that stands behind it.
            let own = reader.playing, page = reader.passages, isExample = page[own].tapping?.isHeard == true
            let wanted = (before.indices.first { before[$0].end > Clock.now }) ?? before.count
            hand.go(Clock.now + 60); reader.resume(); hand.again()
            let isSame = reader.playing == own && zip(reader.passages, page).allSatisfy { $0 === $1 } && reader.passages.count >= page.count && zip(before, page).allSatisfy { $0 === $1 } && page.count >= before.count
            // At the end of a block an exercise of Technique still goes through all its keys up to its goal.
            hand.go(Clock.now + (ends ? 9000 : 900)) { reader.phase == .stopped || !ends && reader.answered >= page.count }
            let left = page.indices.filter { $0 >= min(own, wanted) && page[$0].tapping?.isHeard != true && (!page[$0].isPlayed || !page[$0].isPractice && percent(page[$0]) < 90) }
            (count, examples) = (count + 1, examples + (isExample ? 1 : 0))
            // One whose notes were all played goes on with the next.
            if own > wanted, wanted < page.count, left.contains(wanted) || page[wanted].tapping?.isHeard == true { odd.append("\(name): \(own - wanted) skipped") }
            if !isSame { odd.append("\(name): another one stands there") }
            if !left.isEmpty { odd.append("\(name): not played \(left) of \(page.count), \(left.map { "\(percent(page[$0])) % \(page[$0].id)" })") }
            if reader.answered < page.count || ends != (reader.phase == .stopped) || ended != (ends ? 1 : 0) { odd.append("\(name): judged \(reader.answered) of \(page.count), \(reader.phase), ended \(ended)") }
            reader.stop()
        } } }
        expect("\(own.name): \(count) pauses\(examples > 0 ? ", \(examples) in an example" : ""), nothing skipped\(odd.isEmpty ? "" : ": \(odd.count) \(odd.prefix(6))")", count == 4 * moments.count && odd.isEmpty)
        // "I can't play this" a moment after the end is one answer, not two.
        guard own.isCheckUp else { continue }
        Clock.now = 2000
        var settings = Settings(); own.set(&settings)
        let (reader, _, _, hand) = session(own.subject, settings); reader.start(settings, waiting: false)
        let first = reader.passages.first { !$0.isBefore }!
        hand.change = { _, _, _, _ in [] }
        hand.go(Clock.now + 600) { first.isScheduled }
        hand.go(first.end + 0.3); reader.pass()
        expect("\(own.name): \"I can't play this\" just after the end of one that was left alone counts once, for that one", reader.course.placement?.questions == 1 && reader.course.placement?.missed.isEmpty != true || own.subject == .technique && reader.course.placement?.questions == 1)
        reader.stop()
    }
    UserDefaults.standard.register(defaults: ["checkUp": false])
    // Without a beat the note that is waited for stays.
    guard CommandLine.arguments.count < 3 || CommandLine.arguments[2] == "free" else { return }
    for subject in [Subject.technique, .keys] {
        var settings = Settings(); (settings.autoTechnique, settings.technique.isFree, settings.autoKeys, settings.readsFree) = (false, true, false, true)
        let (reader, _, _, hand) = session(subject, settings); reader.start(settings, waiting: false)
        let own = reader.passages[0], keys = Dictionary(grouping: own.piece.notes.filter { $0.key > 0 && $0.end > $0.start }, by: \.start).sorted { $0.key < $1.key }.map { $0.value.map(\.key) }
        for moment in keys.prefix(3) { for key in moment { Clock.now += 0.1; reader.key(key, true, Clock.now) }; for key in moment { reader.key(key, false, Clock.now) } }
        let waiting = own.waiting
        reader.pause(); hand.go(Clock.now + 50); reader.resume()
        expect("\(subject.rawValue) without a beat: the same note after a pause", waiting != nil && waiting! > 0 && reader.passages[reader.playing] === own && own.waiting == waiting)
        reader.stop()
        // The next exercises stand there all the time; the bars that went wrong come once more after them, and nothing that stood there goes.
        let (again, _, _, other) = session(subject, settings); again.start(settings, waiting: false)
        var odd: [String] = [], page = again.passages, turns: [Int] = []
        for number in 0..<8 {
            guard again.phase == .playing, again.playing == number else { odd.append("\(number): it stopped or stayed"); break }
            let now = again.passages[number]
            turns.append(again.passages.count - number - 1)
            while let tick = now.waiting {
                let due = now.piece.notes.filter { $0.start == tick && $0.key > 0 && $0.end > $0.start }
                // In the first and the second one a key too low, then the right one.
                if number < 2 { Clock.now += 0.1; again.key(due[0].key - 1, true, Clock.now); again.key(due[0].key - 1, false, Clock.now) }
                for note in due { Clock.now += 0.1; again.key(note.key, true, Clock.now) }
                for note in due { again.key(note.key, false, Clock.now) }
                if now.waiting == tick { odd.append("\(number): it stays at \(tick)"); break }
            }
            other.go(Clock.now + 5) { again.playing > number || again.phase != .playing }
            if again.passages.count < page.count || !zip(page, again.passages).allSatisfy({ $0 === $1 }) { odd.append("\(number): another one stands there") }
            page = again.passages
        }
        let second = page.indices.filter { page[$0].caption?.contains("once more") == true }
        expect("\(subject.rawValue) without a beat, the next ones stand there: \(turns) more, once more at \(second)\(odd)", odd.isEmpty && turns.allSatisfy { $0 >= 2 } && (subject == .technique || !second.isEmpty && second.allSatisfy { $0 > 1 }))
        again.stop()
    }
}

/// In check-ups and in exercises that get faster the next ones stand there, too: nothing that stood there goes or changes, a tempo that is not known yet has its
/// place empty until the one before is judged, and the count-off is as long as it is set. `turns`: with how many more to come each one began; short: fewer than two, and
/// others came after all, as where only the last time through an exercise tells whether it is put away.
@MainActor func upcoming() {
    var work = piece(sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:4 A4:4 B4:4 G4:4 | C5:1")]))
    work.excerpts = [Excerpt(id: work.id + "/1", bars: 0..<3)]; Pieces.shared.save(work)
    var all = trainings.filter { $0.isCheckUp || $0.name.hasSuffix("automatic") && [.rhythm, .technique, .passages].contains($0.subject) || $0.name.hasSuffix("each time") }.map { ($0.name, $0.subject, $0.isCheckUp, false, $0.set) }
    all.append(("a piece that gets faster", .passages, false, true, { _ in }))
    for (name, subject, isCheckUp, isPart, set) in all where CommandLine.arguments.count < 3 || name.hasPrefix(CommandLine.arguments[2]) {
        for (player, share) in [("all right", 0.0), ("one in four wrong", 0.25), ("nothing right", 1)] { for isBlock in [false, true] where !isBlock || !isPart && !name.hasSuffix("each time") {
            UserDefaults.standard.register(defaults: ["checkUp": isCheckUp]); UserDefaults.standard.removeObject(forKey: "openBlock")
            Clock.now = 2000; Speeds.shared = Speeds(isKept: false)
            var settings = Settings(); set(&settings); settings.options.dynamics = .no
            // Of a block all of it, in fewer steps.
            if isBlock { settings.push.faster = 25 }
            let (reader, sound, statistics, hand) = session(subject, settings), practice = Practice([subject: reader.course], statistics, settings)
            var wrong: [Int: Bool] = [:], odd: [String] = [], page: [Passage] = [], turns: [Int] = [], late = 0, taken = 0, open: Set<Int> = [], tempos: [Int: Int] = [:], last = -1, before = 0, sign = 0.0
            hand.step = 0.02
            hand.change = { number, tick, key, hit in
                if wrong[number] == nil { wrong[number] = Double.random(in: 0..<1) < share }
                let own = reader.passages[number], short = isShort(own, key, tick)
                let hit = short ? Hit(key: hit.key, on: hit.on, off: (hit.on + hit.off) / 2) : hit
                // One half of the notes is wrong, the other missing.
                return !wrong[number]! ? [hit] : tick / 120 % 2 == 0 ? [Hit(key: hit.key + 1, on: hit.on, off: hit.off)] : []
            }
            if isBlock {
                practice.now = { Date(timeIntervalSince1970: Clock.now) }; practice.start(); practice.begin()
                reader.isOver = { practice.isOver(after: $0) }
            }
            reader.start(settings, waiting: false, part: isPart ? .init(id: work.id, bars: 0..<3, tempo: 60, pushes: true) : nil)
            guard reader.phase == .playing, reader.course.isPlacing == isCheckUp else { odd.append("it does not begin so"); expect("\(name): \(odd)", false); continue }
            // The check-up, or so many exercises. A block in which nothing is right is long: each key falls to the slowest tempo.
            hand.go(Clock.now + 24_000) {
                if isBlock, Clock.now >= sign + 1 { sign = Clock.now; practice.practise() }
                guard reader.phase == .stopped || reader.passages.count != before || !zip(page, reader.passages).allSatisfy({ $0 === $1 }) || reader.playing != last || reader.passages.indices.contains(where: { tempos[$0] == nil && reader.passages[$0].hasTempo }) else { return false }
                let now = reader.passages
                // Only a new key that did not go as was thought brings another row, before the music is there and with time to read it.
                let same = zip(page, now).prefix { $0 === $1 }.count
                if same < page.count {
                    if now.count > same, same >= reader.playing, reader.turns[same].map({ reader.runs[$0.run].climb.opens == true }) == true, now[same].start - Clock.now >= 3 { taken += 1; for number in tempos.keys where number >= same { tempos[number] = nil } } else { odd.append("another one stands at \(same)\(now.count > same ? " while \(reader.playing) is played, \(now[same].start - Clock.now) s before it" : "")") }
                }
                late += now[min(same, now.count)...].filter(\.comesLate).count
                for number in now.indices where now[number].hasTempo {
                    if let tempo = tempos[number], tempo != now[number].tempo { odd.append("tempo of \(number) \(tempo), then \(now[number].tempo)") }
                    tempos[number] = now[number].tempo
                }
                for (number, own) in now.enumerated() where (own.caption ?? "").contains("\u{2007}") == own.hasTempo { odd.append("the heading of \(number): \(own.caption ?? "")") }
                if reader.playing != last {
                    turns.append(now.count - 1 - reader.playing)
                    // Only what stands on the page tells whether the check-up goes on.
                    if isCheckUp, !reader.course.asksMore { open.insert(turns.count - 1) }
                    if turns.last! < 2, !reader.isWaiting, !reader.isLast, !open.contains(turns.count - 1) { odd.append("only \(turns.last!) more at \(reader.playing)") }
                }
                (page, before, last) = (now, now.count, reader.playing)
                return isCheckUp ? !reader.course.isPlacing : isBlock ? reader.phase == .stopped : reader.playing == 16
            }
            for number in page.indices.dropFirst() where number <= reader.playing && page[number].start > 0 && page[number].start < Clock.now {
                let (own, next) = (page[number - 1], page[number]), beats = waited(own, next)
                let count = sound.clicks.filter { $0.at > own.end - 0.01 && $0.at < next.start - 0.001 }.count, set = next.piece.key.sharps == own.piece.key.sharps && next.shift == own.shift ? settings.gapSame : settings.gap
                if !next.comesLate, beats != set || count != (next.waits ? set - 1 : set) { odd.append("\(beats) beats before \(number), \(count) heard, not \(set)") }
            }
            if isBlock, !isCheckUp, reader.phase != .stopped || Speeds.shared.climbs.values.contains(where: { !$0.isOver }) { odd.append("the block does not end when it is put away: \(reader.phase), \(Speeds.shared.climbs.values.filter { !$0.isOver }.count) open, \(Int(practice.block?.seconds ?? 0)) s of the block; \(page.suffix(3).map { ($0.item ?? "") + " " + ($0.caption ?? "") })") }
            if isBlock, isCheckUp { hand.go(Clock.now + 60) { reader.phase == .stopped }; if reader.phase != .stopped { odd.append("the block goes on after the check-up") } }
            let count = reader.answered, left = isCheckUp ? page.firstIndex(where: \.comesLate) ?? page.count : page.count, short = turns.indices.filter { turns[$0] < min(2, left - 1 - $0) && !open.contains($0) }.count
            if isCheckUp, short > 0 { odd.append("too few stand there") }
            expect("\(name)\(isBlock ? ", as a block" : ""), \(player): \(count) exercises in \(Int((Clock.now - 2000) / 60)) min, \(turns.map(String.init).joined()) more at each turn, \(short) times short, \(late) came late\(taken > 0 ? ", \(taken) rows took the place of another" : "")\(odd.isEmpty ? "" : "; \(odd.count) \(odd.prefix(4))")", odd.isEmpty && count > 1)
            reader.stop()
        } }
    }
    UserDefaults.standard.register(defaults: ["checkUp": false])
}

/// The first key of a new exercise is right, wrong once or twice, or left alone, for one who is expected to play it and for one who is not; with a pause just after it, too. The session
/// goes on, the row that comes stood there or has its time to be read, and it is the right one.
@MainActor func newKeys() {
    var least = 99.0, taken = 0, count = 0
    for (name, speed) in [("expected to play it", 90.0), ("not expected to", 40)] { for (player, misses) in [("right", 0), ("wrong once", 1), ("wrong twice", 2), ("left alone once", -1)] { for rest in [nil, 0.1, 0.7, 1.5, 3] as [Double?] {
        var settings = Settings(); settings.options.dynamics = .no
        (settings.technique.chosen, settings.technique.materials, settings.technique.forms) = (true, ["major"], [.run])
        fresh(false)
        // Both begin at 60.
        let run = First(.technique, settings, home()), reader = run.reader, folder = "\(name), \(player)\(rest.map { ", a pause \($0) s after it" } ?? "")"
        reader.course.reach("major:run", speed)
        run.misses = abs(misses)
        if misses < 0 { let change = run.hand.change; run.hand.change = { number, tick, key, hit in number == 0 ? [] : change(number, tick, key, hit) } }
        reader.start(settings, waiting: false)
        guard reader.phase == .playing else { expect("new keys, \(folder): it begins", false); continue }
        // Known from others of its kind, it comes without a practice round. Six exercises, or it stands still.
        func isThere() -> Bool { reader.phase == .stopped || reader.answered >= 6 }
        run.go(for: 600) { if let rest, Clock.now >= reader.passages[0].end + rest { return true } else { return isThere() } }
        if rest != nil {
            reader.pause(); run.go(for: 20) { false }; reader.resume(); run.hand.again()
            if reader.phase == .paused { run.odd.append("it does not go on") }
            run.go(for: 600, isThere)
        }
        let names = reader.passages.prefix(6).map(\.piece.key.name), wrong = abs(misses)
        let wanted = misses == 2 ? Array(repeating: "C", count: 6) : Array(repeating: "C", count: 1 + wrong) + ["G", "F", "D", "E♭", "B♭"].prefix(5 - wrong)
        if reader.answered < 6 { run.odd.append("it stands still after \(reader.answered), \(reader.phase)") }
        if names != wanted { run.odd.append("not \(wanted.joined(separator: " "))") }
        let tempo = beats(reader.passages[0]); if tempo != 60 { run.odd.append("begins at \(tempo)") }
        (count, taken, least) = (count + 1, taken + run.taken.count, min(least, run.taken.min() ?? 99))
        expect("new keys, \(folder): \(names.joined(separator: " "))\(run.taken.isEmpty ? "" : ", \(run.taken.count) took the place of another, \(run.taken.map { ($0 * 10).rounded() / 10 }) s to read it")\(run.odd.isEmpty ? "" : "; \(run.odd.prefix(3))")", run.odd.isEmpty)
        reader.stop()
    } } }
    expect("\(count) sessions, \(taken) rows took the place of another, \((10 * least).rounded() / 10) s to read at least", taken > 0 && least >= 3)
}

/// A session of Automatic practice, played through its page; in the first exercise the very first key has so many tries that are missed.
@MainActor final class First {
    let reader: SightReader, sound: Player, hand: Hand, practice: Practice, home: URL
    var odd: [String] = [], said: [Int: String] = [:], misses = 0, every = 0, signs = 0, second = 0.0, page: [Passage] = []
    /// Rows that took the place of another one, since a new key did not go as was thought: so many seconds there were to read each.
    var taken: [Double] = []
    /// After each exercise: the tempo of the next one like it that is not on the page. Of a climb it is found while it stands there; a progression takes it when it is written.
    var next: [Int: Int] = [:]
    init(_ subject: Subject, _ settings: Settings, _ home: URL) {
        let statistics: Statistics
        (reader, sound, statistics, hand) = session(subject, settings, in: home)
        (practice, self.home) = (Practice([subject: reader.course], statistics, settings), home)
        practice.now = { Date(timeIntervalSince1970: Clock.now) }
        practice.start(); practice.begin()
        reader.isOver = { [practice] in practice.isOver(after: $0) }
        hand.step = 0.02
        hand.change = { [unowned self] number, tick, key, hit in
            let own = reader.passages[number], short = isShort(own, key, tick)
            if misses(number) { return missed(own, tick, hit) }
            return [short ? Hit(key: hit.key, on: hit.on, off: (hit.on + hit.off) / 2) : hit]
        }
    }
    /// With mistakes: one moment in three is left out; where there is but one, another key is struck.
    func missed(_ own: Passage, _ tick: Int, _ hit: Hit) -> [Hit] {
        let all = Set(own.piece.notes.indices.filter { own.isPlayed($0) && own.piece.notes[$0].key > 0 }.map { own.piece.notes[$0].start }).sorted()
        return all.count < 2 ? [Hit(key: hit.key + 1, on: hit.on, off: hit.off)] : all.indices.min { abs(all[$0] - tick) < abs(all[$1] - tick) }! % 3 == 0 ? [] : [hit]
    }
    /// What an exercise belongs to, as the course names it.
    func unit(_ number: Int) -> String? { name(number).map { $0.hasPrefix("rhythm/") ? String($0.dropFirst(7)) : $0 } }
    private func name(_ number: Int) -> String? {
        reader.practices[number] ?? (reader.course.isPlacing && reader.course.subject == .technique ? reader.played[number].flatMap { Drill.split($0.item)?.group } : reader.turns[number].map { reader.runs[$0.run].id }) ?? reader.voiced[number].map { Harmony.group($0.item) } ?? reader.beaten[number]?.exercise.item
    }
    /// The graded rounds of one unit in one key so far.
    func tries(_ number: Int) -> Int { (0..<number).filter { !reader.passages[$0].isBefore && unit($0) == unit(number) && (reader.course.subject == .harmony || reader.passages[$0].piece.key == reader.passages[number].piece.key) }.count }
    /// The first tries of the very first key are missed; or those of each key, or of every fourth one in the order in which they come.
    func misses(_ number: Int) -> Bool {
        let one = reader.passages.indices.first { !reader.passages[$0].isBefore }!
        if every > 0 {
            let keys = reader.passages[...number].filter { !$0.isBefore }.map(\.piece.key).reduce(into: [MusicKey]()) { if !$0.contains($1) { $0.append($1) } }
            return !reader.passages[number].isBefore && tries(number) < misses && (keys.firstIndex(of: reader.passages[number].piece.key)! + 1) % every == 0
        }
        return !reader.passages[number].isBefore && unit(number) == unit(one) && (reader.course.subject == .harmony || reader.passages[number].piece.key == reader.passages[one].piece.key) && tries(number) < misses
    }
    /// Until so many were played, or the check-up is over.
    func go(for seconds: Double = 3000, _ until: () -> Bool) {
        hand.go(Clock.now + seconds) {
            // The time as the page counts it: at each key, and every second while no key is wanting.
            let heard = reader.passages.reduce(0) { $0 + $1.heard.count }
            if heard > signs || Clock.now >= second + 1 && reader.isAttended { practice.practise() }
            if Clock.now >= second + 1 { second = Clock.now }
            signs = max(signs, heard)
            let now = reader.passages
            let same = zip(page, now).prefix { $0 === $1 }.count
            if same < page.count {
                if now.count > same, same >= reader.playing, reader.turns[same].map({ reader.runs[$0.run].climb.opens == true }) == true, now[same].isScheduled, now[same].start - Clock.now >= 3 { taken.append(now[same].start - Clock.now) } else { odd.append("another one stands on the page at \(same)\(now.count > same ? ", \(now[same].start - Clock.now) s before it" : "")") }
            }
            page = now
            if reader.answered > 0, said[reader.answered - 1] == nil { said[reader.answered - 1] = reader.report ?? ""; if let own = reader.voiced[reader.answered - 1] { next[reader.answered - 1] = Int(reader.course.tempo(harmony: Harmony.group(own.item)).rounded()) } }
            return until()
        }
    }
    /// Each practice round: once, just before the same music that is graded, without a mark or a point, and as it is set.
    func look(_ way: PracticeRound, _ settings: Settings) {
        var units: Set<String> = []
        for (number, own) in reader.passages.enumerated() where number < reader.answered && own.isPractice {
            let name = "round \(number)", next = reader.passages[number + 1]
            let isSame = own.piece.notes.elementsEqual(next.piece.notes) { ($0.key, $0.start, $0.end, $0.staff) == ($1.key, $1.start, $1.end, $1.staff) }
            if !isSame || next.isPractice || own.shift != next.shift || own.swing != next.swing || own.caption?.contains("swing · swing") == true || !units.insert(unit(number)!).inserted { odd.append("\(name): the same does not follow, or it came before") }
            if settings.push.tries > 1, reader.course.subject != .harmony, next.caption?.contains("check-up") != true, next.caption?.contains(", in real pieces") != true, next.caption?.contains("try 1 of \(settings.push.tries)") != true || own.caption?.contains("try") == true { odd.append("\(name): \(next.caption ?? "")") }
            if own.isFree != (way == .free) || own.score.count > 0 || !own.reasons.isEmpty || own.piece.notes.indices.contains(where: { own.shown($0) != nil }) { odd.append("\(name): graded") }
            if said[number] != "Practice round: not graded" { odd.append("\(name): \(said[number] ?? "nothing said")") }
            if reader.ending(of: reader.rows.last { $0.passage === own }!) == nil { odd.append("\(name): no count-off after it") }
            if number > 0, own.isFree, reader.ending(of: reader.rows.last { $0.passage === reader.passages[number - 1] }!) != nil { odd.append("\(name): a count-off before it") }
            guard next.isScheduled, next.start < Clock.now else { continue }
            let beats = waited(own, next), heard = sound.clicks.filter { $0.at > own.end - 0.01 && $0.at < next.start - 0.001 }.count
            if beats != settings.gapSame || heard != beats - (next.waits ? 1 : 0) { odd.append("\(name): \(beats) beats after it, \(heard) heard") }
            let last = number == 0 ? 0 : reader.passages[number - 1].end
            if own.isFree, sound.clicks.contains(where: { $0.at > last + 0.01 && $0.at < own.end - 0.01 }) { odd.append("\(name): the metronome in free tempo") }
        }
    }
}

@MainActor func home() -> URL { URL(fileURLWithPath: ProcessInfo.processInfo.environment["HOMEDIR"]!).appending(path: UUID().uuidString) }
@MainActor func fresh(_ isCheckUp: Bool) { UserDefaults.standard.register(defaults: ["checkUp": isCheckUp]); UserDefaults.standard.removeObject(forKey: "openBlock"); Clock.now = 2000; Speeds.shared = Speeds(isKept: false) }
/// The tempo as it stands above the music: quarter notes, dotted ones in 6/8; in a rhythm of uneven beats or changing metres always quarter notes.
@MainActor func beats(_ own: Passage) -> Int {
    let quarters = own.tapping == nil || own.caption?.contains("dotted quarter notes") == true ? Piece.quarters(own.piece.beats, own.piece.unit) : 1
    return Int((60 / own.pace / Double(Piece.quarter) / quarters).rounded())
}

/// An exercise that was never played comes as a practice round first: nothing of it is graded, shown or counted. Then it is graded from the first tempo on, and a
/// first try there that is not clean changes nothing. By the settings that SETTINGS names, in Automatic practice.
@MainActor func firstTimes() {
    var first = Settings()
    if let file = ProcessInfo.processInfo.environment["SETTINGS"], let data = FileManager.default.contents(atPath: file) { first = try! Settings(saved: data) }
    expect("the first tempo \(first.push.firstTempo), \(first.push.tries) tries; practice rounds in Rhythm \(first.rhythm.practice.rawValue), Technique \(first.technique.practice.rawValue), Pieces \(first.playing.practice.rawValue), Progressions \(first.harmony.practice.rawValue)",
           (first.push.firstTempo, first.push.tries) == (60, 2) && [first.rhythm.practice, first.technique.practice, first.playing.practice, first.harmony.practice] == [.beat, .free, .free, .beat])
    first.options.dynamics = .no
    var work = piece(sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:4 A4:4 B4:4 G4:4 | C5:1")]))
    work.excerpts = [Excerpt(id: work.id + "/1", bars: 0..<3)]; Pieces.shared.save(work)

    for subject in [Subject.rhythm, .technique, .passages, .harmony] where CommandLine.arguments.count < 3 || subject.rawValue == CommandLine.arguments[2] {
        for way in [first[practice: subject], .off, first[practice: subject] == .free ? .beat : .free] {
            var settings = first; settings[practice: subject] = way
            for misses in 0...2 where misses == 0 || way == first[practice: subject] || way == .off && misses == 2 {
                fresh(false)
                let run = First(subject, settings, home()), reader = run.reader
                run.misses = misses
                reader.start(settings, waiting: false)
                run.go { reader.phase == .stopped || reader.answered >= 24 }
                run.look(way, settings)
                let one = reader.passages.indices.first { !reader.passages[$0].isBefore }!, own = reader.passages[one]
                let same = reader.passages.indices.filter { $0 < reader.answered && !reader.passages[$0].isBefore && run.unit($0) == run.unit(one) && (subject == .harmony || reader.passages[$0].piece.key == own.piece.key) }
                let played = same.map { beats(reader.passages[$0]) }, tempos = subject == .harmony ? [played[0]] + same.compactMap { run.next[$0] } : played, count = reader.passages.prefix(reader.answered).filter(\.isPractice).count
                if one != (way == .off ? 0 : 1) || (count == 0) != (way == .off) { run.odd.append("\(count) practice rounds, the first graded one is \(one)") }
                if subject == .harmony, played.prefix(2).contains(where: { $0 != 60 }) { run.odd.append("not at 60 on the page") }
                if tempos.count <= misses { run.odd.append("only \(tempos.count) tries") } else {
                    if tempos.prefix(min(misses + 1, 2)).contains(where: { $0 != 60 }) { run.odd.append("not at 60") }
                    if misses < 2 ? tempos[misses...].count > 1 && tempos[misses + 1] <= 60 : tempos[2] >= 60 { run.odd.append("the tempo after it") }
                }
                if misses > 0, !(run.said[one] ?? "").contains("once more at") { run.odd.append("said: \(run.said[one] ?? "nothing")") }
                expect("\(subject.rawValue), practice round \(way.rawValue.lowercased()), \(["all clean", "the first try missed", "two tries missed"][misses]): \(count) practice rounds in \(reader.answered), \(run.unit(one)!) in \(subject == .harmony ? "all keys" : own.piece.key.name) at \(tempos.prefix(6))\(run.odd.isEmpty ? "" : "; \(run.odd.count) \(run.odd.prefix(4))")", run.odd.isEmpty)
                reader.stop()
            }
            guard way != .off else { continue }

            // Broken off before it is through, it comes again; after it, it does not.
            for isThrough in [false, true] {
                fresh(false)
                let place = home(), run = First(subject, settings, place), reader = run.reader
                reader.start(settings, waiting: false)
                run.go { reader.phase == .playing && (isThrough ? reader.playing == 1 || reader.passages[0].isFree && reader.passages[0].waiting == nil && reader.passages[0].isScheduled : reader.passages[0].next.map { $0 > 0 && $0 < reader.passages[0].piece.ticks } == true) }
                let (id, notes) = (reader.practices[0], reader.passages[0].piece.notes.map(\.key))
                reader.stop(); run.practice.leave(settings)
                func again(_ next: First, _ name: String) {
                    next.reader.start(settings, waiting: false)
                    let isPractice = next.reader.passages[0].isPractice, isSame = next.unit(0) == id
                    expect("\(subject.rawValue), practice round \(way.rawValue.lowercased()), ended \(isThrough ? "after" : "in the middle of") it, \(name): \(isPractice ? "the practice round" : "graded at \(beats(next.reader.passages[0]))")\(isSame ? "" : ", another exercise: \(next.unit(0) ?? "-"), not \(id ?? "-")")", isPractice == !isThrough && isSame && !notes.isEmpty && (isPractice || beats(next.reader.passages[0]) == 60))
                    next.reader.stop()
                }
                again(run, "begun again")
                UserDefaults.standard.removeObject(forKey: "openBlock")
                again(First(subject, settings, place), "in a new start of the app")
            }

            // A pause in it.
            fresh(false)
            let run = First(subject, settings, home()), reader = run.reader
            reader.start(settings, waiting: false)
            run.go { reader.phase == .playing && reader.passages[0].next.map { $0 > 0 && $0 < reader.passages[0].piece.ticks } == true }
            let own = reader.passages[0], next = own.next, page = reader.passages
            reader.pause(); run.hand.go(Clock.now + 30)
            let stood = own.next
            reader.resume(); run.hand.again()
            let after = own.next
            run.go { reader.answered == 2 }
            expect("\(subject.rawValue), practice round \(way.rawValue.lowercased()), a pause at \(next ?? -1): it goes on there, \(percent(reader.passages[1])) % in the graded one after it", next == stood && stood == after && own.isPlayed && zip(page, reader.passages).allSatisfy { $0 === $1 } && percent(reader.passages[1]) >= 99 && run.said[0] == "Practice round: not graded")
            reader.stop()
        }

        // A check-up: each one that was never played has its practice round, which is no question of it.
        guard subject != .passages else { continue }
        for share in [0.0, 0.3] {
            fresh(true)
            let run = First(subject, first, home()), reader = run.reader, change = run.hand.change
            var wrong: [Int: Bool] = [:], questions = 0, answered = 0
            run.hand.change = { number, tick, key, hit in
                if wrong[number] == nil { wrong[number] = Double.random(in: 0..<1) < share }
                return wrong[number]! ? run.missed(reader.passages[number], tick, hit) : change(number, tick, key, hit)
            }
            reader.start(first, waiting: false)
            run.go {
                if let own = reader.course.placement { (questions, answered) = (own.questions, reader.passages.prefix(reader.answered).filter { !$0.isBefore }.count) }
                return !reader.course.isPlacing
            }
            // Its count-offs are those of what is asked.
            run.look(first[practice: subject], first)
            let all = reader.passages.prefix(reader.answered), count = all.filter(\.isPractice).count
            func earlier(_ number: Int) -> Bool { (0..<number).contains { run.unit($0) == run.unit(number) } }
            let lone = all.indices.filter { !all[$0].isBefore && ($0 == 0 || !all[$0 - 1].isPractice) && !earlier($0) }
            expect("\(subject.rawValue), check-up, \(share == 0 ? "all right" : "one in three wrong"): \(count) practice rounds in \(all.count), \(questions) questions of \(answered) that were graded, \(lone.count) new without one\(run.odd.isEmpty ? "" : "; \(run.odd.count) \(run.odd.prefix(4))")", run.odd.isEmpty && count > 0 && questions >= answered - 1 && questions <= answered && lone.isEmpty)
            reader.stop()
        }
        // "I can't play this" in a practice round is the answer to what comes after it.
        fresh(true)
        let run = First(subject, first, home()), reader = run.reader
        reader.start(first, waiting: false)
        run.go { reader.phase == .playing && reader.passages[0].next.map { $0 > 0 } == true }
        let page = reader.passages, before = run.unit(0)
        reader.pass()
        let own = reader.course.placement, next = reader.passages[reader.playing]
        run.page = reader.passages
        run.go { reader.answered > reader.playing || reader.answered >= 3 }
        expect("\(subject.rawValue), check-up, \"I can't play this\" in a practice round: \(own?.questions ?? 0) question, then \(run.unit(2) ?? "-") instead of \(before ?? "-")", page[0].isPractice && own?.questions == 1 && !page.prefix(2).contains { $0 === next } && run.unit(2) != before && run.odd.isEmpty)
        reader.stop()
    }
    UserDefaults.standard.register(defaults: ["checkUp": false])
}

/// The same at both ends of what can be set, in each training: the first tempo at 20 and at the fastest, one try and five, one key and fifteen, each kind of rhythm,
/// passages of one bar and of 24, in each metre, and of a piece whose own tempo is slower than the first.
@MainActor func firstEnds() {
    let part = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : ""
    if part.isEmpty || part == "saved" {
        func read(_ text: String) -> Int { try! Settings(saved: Data(text.utf8)).push.firstTempo }
        let all = [("nothing", "{}", 60), ("as it came", #"{"rhythm":{"first":60},"harmony":{"first":60}}"#, 60), ("the slowest in Rhythm", #"{"rhythm":{"first":20}}"#, 20), ("the fastest in Progressions", #"{"harmony":{"first":300,"most":300}}"#, Settings().rhythm.most),
                   ("both changed", #"{"rhythm":{"first":45},"harmony":{"first":80}}"#, 45), ("the share of the day before, as the versions 7 to 10 had it", #"{"push":{"first":87}}"#, 60), ("its own", #"{"push":{"firstTempo":35},"rhythm":{"first":80}}"#, 35)]
        for (name, text, wanted) in all { expect("a saved first tempo, \(name): \(read(text))", read(text) == wanted) }
        let limits = try! Settings(saved: Data(all[3].1.utf8))
        expect("its limits: 20 to \(min(limits.rhythm.most, limits.harmony.most))", 20...min(limits.rhythm.most, limits.harmony.most) ~= limits.push.firstTempo)
    }
    var first = Settings(); first.options.dynamics = .no
    /// `misses`: of the first key; `count`: so many graded rounds of the first exercise in that key.
    func play(_ subject: Subject, _ settings: Settings, misses: Int, count: Int, step: Double = 0.02) -> (tempos: [Int], climbs: [Int], run: First) {
        fresh(false)
        let run = First(subject, settings, home()), reader = run.reader
        (run.misses, run.hand.step) = (misses, step)
        reader.start(settings, waiting: false)
        guard let one = reader.passages.indices.first(where: { !reader.passages[$0].isBefore }) else { run.odd.append("nothing to play"); return ([], [], run) }
        func same() -> [Int] { reader.passages.indices.filter { $0 < reader.answered && !reader.passages[$0].isBefore && run.unit($0) == run.unit(one) && (subject == .harmony || reader.passages[$0].piece.key == reader.passages[one].piece.key) } }
        var next = 0
        run.go {
            guard reader.answered != next else { return reader.phase == .stopped }
            next = reader.answered
            return reader.phase == .stopped || same().count >= count || reader.turns[one].map { reader.runs[$0.run].climb.isOver } == true || next > 60
        }
        run.look(settings[practice: subject], settings)
        let practices = reader.passages.prefix(reader.answered).indices.filter { reader.practices[$0] == reader.practices[0] && reader.passages[$0].isPractice }.count
        if practices != 1 || one != 1 { run.odd.append("\(practices) practice rounds, the first graded one is \(one)") }
        // Of a progression: at which tempo the first one stood, and where each took it.
        let tempos = subject == .harmony ? Array(([beats(reader.passages[one])] + same().compactMap { run.next[$0] }).prefix(count)) : same().map { beats(reader.passages[$0]) }, climbs = same().compactMap { reader.turns[$0]?.tempo }
        reader.stop()
        return (tempos, climbs, run)
    }
    func tell(_ name: String, _ found: (tempos: [Int], climbs: [Int], run: First), _ isRight: Bool) {
        expect("\(name): \(found.tempos.count > 12 ? "\(found.tempos.prefix(9)) to \(found.tempos.last!)" : "\(found.tempos)")\(found.run.odd.isEmpty ? "" : "; \(found.run.odd.count) \(found.run.odd.prefix(3))")", isRight && found.run.odd.isEmpty)
    }
    func passage(_ bars: String, _ time: (Int, Int), tempo: Int) {
        // Only this one stands there.
        Pieces.shared = Pieces(home())
        var sheet = sheet([(0, bars)], time: time); sheet.tempo = tempo
        var work = piece(sheet); work.excerpts = [Excerpt(id: work.id + "/1", bars: 0..<sheet.bars.count)]; Pieces.shared.save(work)
    }
    let subjects = [Subject.rhythm, .technique, .passages, .harmony], most = min(first.rhythm.most, first.harmony.most)

    // The first tempo and the tries, with a player who is clean, who misses all but the last try, all tries, and everything.
    for subject in subjects where part.isEmpty || part == subject.rawValue {
        passage("C4:4 D4:4 E4:4 F4:4 | G4:1", (4, 4), tempo: 200)
        for tempo in [20, 60, most] { for tries in [1, 2, 5] { for way in [PracticeRound.beat, .free] where way == first[practice: subject] || tries == 2 {
            var settings = first; (settings.push.firstTempo, settings.push.tries, settings[practice: subject]) = (tempo, tries, way)
            let name = "\(subject.rawValue), first tempo \(tempo), \(tries) tries, \(way.rawValue.lowercased())"
            let clean = play(subject, settings, misses: 0, count: 2)
            // What is done at less begins there.
            let start = clean.tempos.first ?? 0
            tell("\(name), all clean", clean, (subject == .harmony || subject == .rhythm ? start == tempo : start <= tempo) && (start == tempo || clean.climbs[0] == Speeds.shared.climbs.values.first?.most) && (clean.tempos.count < 2 || clean.tempos[1] > start))
            let last = play(subject, settings, misses: tries - 1, count: tries + 1)
            tell("\(name), only the last try clean", last, last.tempos.prefix(tries).allSatisfy { $0 == start } && (last.tempos.count == tries || last.tempos[tries] > start))
            let none = play(subject, settings, misses: tries, count: tries + 1), after = none.tempos.dropFirst(tries).first
            tell("\(name), each try missed", none, none.tempos.count >= tries && none.tempos.prefix(tries).allSatisfy { $0 == start } && after.map { $0 < start || none.climbs.first == Climb.slowest || start == 20 } ?? (none.climbs.first == Climb.slowest))
        } } }
        // Down to the slowest that there is, and no farther.
        let never = play(subject, first, misses: .max, count: 60)
        tell("\(subject.rawValue), never clean", never, never.tempos.count > 5 && zip(never.tempos, never.tempos.dropFirst()).allSatisfy { $1 <= $0 } && (subject == .harmony ? never.tempos.last! == 20 : never.climbs.last! == Climb.slowest))
    }

    // One key and all fifteen: one practice round, and each key has its own two tries. All keys a day: until three keys have failed and fewer were clean. As it goes: until the first one
    // failed, none of the others. Then nothing comes at 60 any more.
    if part.isEmpty || part == "keys" {
        for keys in [1, 2, 3, 12, 15] { for every in keys < 4 ? [1] : [1, 4] { for way in [KeysADay.all, KeysADay.asItGoes] {
            var settings = first; settings.technique.keysADay = way; (settings.technique.keys, settings.technique.materials, settings.technique.forms, settings.technique.chosen) = (Set((0..<keys).map { MusicKey(rawValue: $0) }), ["major"], [.run], true)
            fresh(false)
            let run = First(.technique, settings, home()), reader = run.reader
            (run.every, run.misses) = (every, 2)
            reader.start(settings, waiting: false)
            run.go { reader.phase == .stopped || reader.answered > 0 && reader.turns[1].map { reader.runs[$0.run].climb.isOver } == true || reader.answered > 200 }
            run.look(first.technique.practice, settings)
            let graded = reader.passages.indices.filter { $0 < reader.answered && !reader.passages[$0].isBefore }, own = Dictionary(grouping: graded) { reader.passages[$0].piece.key }, count = reader.passages.prefix(reader.answered).filter(\.isPractice).count
            let at = graded.filter { beats(reader.passages[$0]) == 60 }, failed = own.values.filter { $0.count > 1 && at.contains($0[1]) && run.misses($0[1]) }.map { $0[1] }.sorted(), opens = way == KeysADay.asItGoes && keys > 1, wanted = opens ? 1 : every > 1 ? keys / every : min(3, keys)
            let isRight = failed.count == wanted && (opens ? every > 1 ? own.count == 4 : own.count == 1 && at.count == 2
                                                         : every > 1 ? at.count == keys + wanted : !at.contains { $0 > failed.last ?? 0 })
            expect("\(keys) keys, \(KeysADay.name(way)), \(every > 1 ? "every fourth one" : "each") missed twice: \(count) practice round, \(own.count) keys in \(graded.count) rounds, \(at.count) of them at 60, where \(failed.count) failed, the last one in round \((failed.last ?? 0) + 1 - count), then \(graded.first { $0 > at.last ?? 0 }.map { beats(reader.passages[$0]) } ?? 0)\(run.odd.isEmpty ? "" : "; \(run.odd.prefix(3))")", count == 1 && (opens || own.count == keys) && isRight && run.odd.isEmpty)
            reader.stop()
        } } }
    }

    // Each kind of rhythm: its beat is that of the metronome, a dotted quarter in 6/8.
    if part.isEmpty || part == "kinds" {
        var odd: [String] = [], metres: Set<String> = [], count = 0, slower: [String] = []
        for skill in Skill.all { for tempo in [20, most] {
            var settings = first; (settings.push.firstTempo, settings.rhythm.chosen, settings.rhythm.skills) = (tempo, true, [skill.id])
            let found = play(.rhythm, settings, misses: 1, count: 2, step: 0.04), piece = found.run.reader.passages[0].piece, goal = found.run.reader.course.goal(rhythm: found.run.unit(1) ?? "")
            count += 1; metres.insert("\(piece.beats)/\(piece.unit)")
            if goal < tempo { slower.append("\(skill.id) \(goal)") }
            if found.tempos != [min(tempo, goal), min(tempo, goal)] || !found.run.odd.isEmpty { odd.append("\(skill.id) in \(piece.beats)/\(piece.unit) at \(tempo): \(found.tempos) \(found.run.odd.prefix(2))") }
        } }
        expect("\(count) first times with a rhythm, at 20 and at \(most), in \(metres.sorted()); done at less and begun there: \(slower); wrong \(odd.count) \(odd.prefix(4))", odd.isEmpty && count == 2 * Skill.all.count)
    }

    // Passages: the shortest and a long one, each metre, and a piece that is slower than the first tempo when it is finished.
    if part.isEmpty || part == "metres" {
        let metres: [(name: String, time: (Int, Int), bar: String)] = [("4/4", (4, 4), "C5:1"), ("2/4", (2, 4), "C5:4 D5:4"), ("3/4", (3, 4), "C5:2."), ("5/4", (5, 4), "C5:4 D5:4 E5:4 F5:4 G5:4"), ("2/2", (2, 2), "C5:2 D5:2"), ("3/8", (3, 8), "C5:4."), ("6/8", (6, 8), "C5:4. D5:4."),
                                                                     ("9/8", (9, 8), "C5:4. D5:4. E5:4."), ("12/8", (12, 8), "C5:4. D5:4. E5:4. F5:4."), ("6/16", (6, 16), "C5:8. D5:8."), ("5/8", (5, 8), "C5:8 D5:8 E5:8 F5:8 G5:8"), ("7/8", (7, 8), "C5:8 D5:8 E5:8 F5:8 G5:8 A5:8 B5:8")]
        for (name, time, bar) in metres { for bars in name == "4/4" || name == "6/8" ? [1, 24] : [1] { for (tempo, own) in [(20, 200), (60, 200), (most, 200), (60, 40), (20, 20)] { for way in [PracticeRound.free, .beat] where bars < 24 || tempo == 60 {
            passage(Array(repeating: bar, count: bars).joined(separator: " | "), time, tempo: own)
            var settings = first; (settings.push.firstTempo, settings.playing.practice) = (tempo, way)
            let found = play(.passages, settings, misses: 1, count: 2, step: 0.04), quarters = Piece.quarters(time.0, time.1), wanted = Int((Double(min(own, max(Climb.slowest, Int((Double(tempo) * quarters).rounded())))) / quarters).rounded())
            tell("\(bars) bar\(bars > 1 ? "s" : "") of \(name), first tempo \(tempo), the piece at \(Int((Double(own) / quarters).rounded())), \(way.rawValue.lowercased())", found, found.tempos == [wanted, wanted])
        } } } }
    }
}

/// The time of a block, as that of the day: with the count-offs, without the pauses from their first second on, and not with nobody at the piano.
@MainActor func clocks() {
    for (name, subject, isCheckUp, tempo) in [("rhythm, check-up", Subject.rhythm, true, 60), ("harmony", .harmony, false, 60), ("reading", .keys, false, 60), ("reading, the slowest", .keys, false, 10), ("reading, the fastest", .keys, false, 300)] {
        UserDefaults.standard.register(defaults: ["checkUp": isCheckUp]); UserDefaults.standard.removeObject(forKey: "openBlock")
        Clock.now = 3000; Speeds.shared = Speeds(isKept: false)
        var settings = Settings(); (settings.tempo, settings.gap, settings.gapSame) = (tempo, 8, 4)
        let (reader, _, statistics, hand) = session(subject, settings), practice = Practice([subject: reader.course], statistics, settings)
        practice.now = { Date(timeIntervalSince1970: Clock.now) }
        practice.start(); practice.begin()
        let day = statistics.today(subject, now: practice.now())
        // As the page does it: at each key, and every second while no key is wanting.
        var signs = 0, second = Clock.now, isPaused = false
        reader.start(settings, waiting: false); practice.practise()
        func go(_ until: Double) {
            hand.go(until) {
                let heard = reader.passages.reduce(0) { $0 + $1.heard.count }
                // A key that was struck just before the pause does not end it.
                if heard > signs { signs = heard; if !isPaused { practice.practise() } }
                if Clock.now >= second + 1 { second = Clock.now; if !isPaused, reader.isAttended { practice.practise() } }
                return false
            }
        }
        func spent() -> Double { practice.block!.seconds + statistics.waited(subject, now: practice.now()) }
        func agree(_ what: String, _ wanted: Double, _ off: Double = 0.1) {
            let own = spent(), today = statistics.today(subject, now: practice.now()) - day
            expect("\(name), \(what): \((own * 10).rounded() / 10) s, \((today * 10).rounded() / 10) s of the day, \((wanted * 10).rounded() / 10) s wanted", abs(own - wanted) <= off && abs(own - today) < 0.01)
        }
        go(reader.passages[0].start - 0.1)
        agree("the count-off", Clock.now - 3000)
        while reader.passages.count < 3 { go(Clock.now + 0.5) }
        // A fast one is over in less than three seconds. The pause comes before its last key, or the next one would come after it.
        let own = reader.passages[2], last = own.piece.notes.indices.filter { own.isPlayed($0) && own.piece.notes[$0].key > 0 && own.piece.notes[$0].end > own.piece.notes[$0].start }.map { own.piece.notes[$0].start }.max()!
        go(own.start + min(3, own.sounds(last) * own.tick / 2))
        agree("two exercises and the count-offs", Clock.now - 3000)
        let before = Clock.now - 3000
        reader.pause(); isPaused = true; practice.rest(); go(Clock.now + 5); agree("a pause of 5 s", before)
        go(Clock.now + 200); reader.resume(); hand.again(); isPaused = false; practice.practise()
        let on = Clock.now
        go(reader.passages[2].end - 0.1)
        agree("after the pause, its count-off too", before + Clock.now - on)
        // Gone without a pause: up to the first note that is not played, or to the last key.
        go(reader.passages[2].end + 0.1)
        let gone = spent(); hand.change = { _, _, _, _ in [] }
        go(reader.passages[2].end + 0.2); while reader.playing < 3, reader.phase == .playing { go(Clock.now + 0.2) }
        let first = reader.passages.indices.contains(3) ? reader.passages[3].start - reader.passages[2].end : 0, left = Clock.now
        go(Clock.now + 1200)
        practice.practise()
        let more = practice.block!.seconds - gone, beat = 60 / Double(tempo)
        expect("\(name), gone without a pause for \(Int(Clock.now - left)) s: \((more * 10).rounded() / 10) s count, the count-off is \((first * 10).rounded() / 10) s", more <= first + 4 * beat + 2 && more >= first - 1)
        reader.stop(); practice.leave(settings)
    }
    // A practice round in free tempo: from key to key, and with nobody at the piano no longer than without a key. No loudness was asked before:
    // the area Dynamics would come first, with an exercise that needs no practice round.
    do {
        UserDefaults.standard.register(defaults: ["checkUp": false]); UserDefaults.standard.removeObject(forKey: "openBlock"); Clock.now = 4000; Speeds.shared = Speeds(isKept: false); Shades.shared = Shades(isKept: false)
        let run = First(.technique, Settings(), FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)), reader = run.reader, idle = Double(reader.statistics.idle)
        func spent() -> Double { run.practice.block!.seconds + reader.statistics.waited(.technique, now: run.practice.now()) }
        reader.start(Settings(), waiting: false); run.practice.practise()
        run.go { reader.passages[0].next.map { $0 >= reader.passages[0].piece.ticks / 2 } ?? true }
        let half = spent(), all = Clock.now - 4000
        // Where the music waits, the hand asks only when its next note is due.
        (run.hand.change, run.hand.due) = ({ _, _, _, _ in [] }, .infinity)
        let left = Clock.now
        run.go { Clock.now >= left + 600 }
        let gone = spent() - half
        expect("technique, half of a practice round in free tempo: \((half * 10).rounded() / 10) of \((all * 10).rounded() / 10) s; nobody at the piano for 600 s then: \((gone * 10).rounded() / 10) s more, \(Int(idle)) s without a key at the most", reader.passages[0].isFree && !reader.isAttended && abs(half - all) < 0.5 && gone <= idle && reader.playing == 0)
        reader.stop()
    }
    // A question: as long as the limit without a key.
    UserDefaults.standard.register(defaults: ["checkUp": false]); UserDefaults.standard.removeObject(forKey: "openBlock"); Clock.now = 5000
    let settings = Settings(), (reader, _, statistics, _) = session(.notes, settings), practice = Practice([.notes: reader.course], statistics, settings)
    practice.now = { Date(timeIntervalSince1970: Clock.now) }; practice.start(); practice.begin()
    func passes(_ seconds: Double, _ then: () -> Void) -> Int { Clock.now += seconds; then(); return Int(practice.block!.seconds.rounded()) }
    let limit = Double(statistics.idle)
    var all = [passes(2) { practice.practise() }, passes(5) { practice.practise() }, passes(limit - 1) { practice.practise() }, passes(limit + 5) { practice.practise() }]
    all += [passes(4) { practice.rest() }, passes(20) { practice.practise() }, passes(6) { practice.practise() }]
    expect("questions, seconds of the block: \(all)", all == [0, 5, 34, 34, 38, 38, 44])
    // The line at the top of the page.
    let lines: [(WorkTime, String)] = [
        (WorkTime.block(130, limit: 300, word: "at most ", today: 1200), "2 min spent · at most 3 min left · 43% done · 20 min today"),
        (WorkTime.block(360, limit: 900, word: "at most ", share: 0.6, today: 360), "6 min spent · about 4 min left · 60% done · 6 min today"),
        (WorkTime.block(20, limit: 900, word: "at most ", share: 0, today: 20), "< 1 min spent · at most 15 min left · 0% done · < 1 min today"),
        (WorkTime(spent: 420, today: 1860, isEndless: true), "7 min spent · no time limit · 31 min today"),
        (WorkTime.alone(720, today: 2220, target: nil), "12 min spent · 37 min today"),
        (WorkTime.alone(240, today: 240, target: 600), "4 min spent · 6 min left · 40% done · 4 min today"),
        (WorkTime.alone(240, today: 840, target: 600), "4 min spent · 100% done · 14 min today")]
    for (own, words) in lines { expect("the line of time: \(own.words)", own.words == words) }
    let odd = (30..<570).filter { second in
        let parts = WorkTime.block(Double(second), limit: 600, word: "", today: 0).words.components(separatedBy: " · ").prefix(2).map { Int($0.prefix { $0.isNumber }) ?? -99 }
        return parts.reduce(0, +) != 10
    }
    expect("what is spent and what is left are 10 minutes together, at every second; not at \(odd.prefix(5))", odd.isEmpty)
}

@MainActor func wait(_ seconds: Double, until isDone: () -> Bool = { false }) {
    let end = Date.now + seconds
    while Date.now < end, !isDone() { RunLoop.main.run(mode: .default, before: min(end, .now + 0.005)) }
}

/// Playing by ear, Theory, Ear and Chord notation after a wrong answer: the right one counts as it is played, at once, with keys still down and while the question sounds again; and a pause keeps the question.
@MainActor func questions() {
    RunLoop.main.add(Port(), forMode: .default)
    var settings = Settings(); settings.firstWait = 0.05
    let items = [(Subject.notes, ["interval:u7", "chord:m:0", "mode:major", "progression:ii7-V7-Imaj7", "degree:major4"]), (.theory, ["name", "scale", "cadence", "numeral", "signature"])]
    for (subject, starts) in items { for start in starts {
        guard let item = Quiz.items.first(where: { $0.hasPrefix(start) }) ?? Quiz.theory.first(where: { $0.hasPrefix(start) }) else { expect("\(start) is there", false); continue }
        (settings[autoQuiz: subject], settings[quiz: subject].chosen, settings[quiz: subject].kinds) = (false, [item], [Quiz.kind(item)!])
        (settings[quiz: subject].spacing, settings[quiz: subject].help, settings[quiz: subject].shows) = (0.3, 2, false)
        var odd: [String] = []
        for way in ["at once", "a key still down", "from the middle", "slowly", "one key after the other", "wrong twice", "while it sounds again", "paused", "paused after a mistake", "paused twice", "paused while it sounds"] {
            let (reader, player, statistics, _) = session(subject, settings), trainer = Asker(player, statistics, reader.course)
            trainer.enter(); trainer.start(settings)
            if way == "paused while it sounds" { wait(2) { trainer.question != nil } } else { wait(8) { trainer.phase == .answering } }
            guard let question = trainer.question else { odd.append("\(way): no question"); continue }
            let moments = question.answer.map { $0.map(\.key) }
            func press(_ keys: [Int]) { keys.forEach { trainer.key($0, true) } }
            func lift(_ keys: [Int]) { keys.forEach { trainer.key($0, false) } }
            func mistake() { let last = moments[0].last!; press(moments[0].dropLast() + [last + 1]) }
            func right() { for moment in moments { press(moment); wait(0.01); if moments.count > 1 { lift(moment) } } }
            func pause(_ seconds: Double = 0.2) { trainer.stop(); wait(seconds); trainer.start(settings) }
            let wrong = moments[0].last! + 1
            switch way {
            case "at once": mistake(); lift(moments[0].dropLast() + [wrong]); right()
            case "a key still down":
                mistake()
                // Of a chord only the wrong key goes up; the last key of a line stays until the next one is down.
                if moments[0].count > 1 { lift([wrong]); press([moments[0].last!]); wait(0.35); lift(moments[0]); moments.dropFirst().forEach { press($0); wait(0.2); lift($0) } } else { press(moments[0]); lift([wrong]); moments.dropFirst().forEach { press($0); wait(0.01); lift($0) } }
            case "from the middle":
                guard moments.count > 2, moments.allSatisfy({ $0.count == 1 }) else { continue }
                for moment in moments.prefix(2) { press(moment); lift(moment) }
                press([moments[2][0] + 1]); lift([moments[2][0] + 1]); right()
            case "slowly": mistake(); lift(moments[0].dropLast() + [wrong]); for moment in moments { press(moment); wait(0.5) { trainer.phase == .shown }; lift(moment) }
            case "one key after the other": mistake(); lift(moments[0].dropLast() + [wrong]); for moment in moments { for key in moment { press([key]); wait(0.4) { trainer.phase == .shown } }; lift(moment) }
            case "wrong twice": mistake(); lift(moments[0].dropLast() + [wrong]); mistake(); lift(moments[0].dropLast() + [wrong]); right()
            case "while it sounds again": mistake(); lift(moments[0].dropLast() + [wrong]); wait(0.4); right()
            case "paused": pause(); wait(8) { trainer.phase == .answering }
            case "paused after a mistake": mistake(); lift(moments[0].dropLast() + [wrong]); pause(); wait(8) { trainer.phase == .answering }
            default: pause(0.02); pause(); wait(8) { trainer.phase == .answering }
            }
            let isPaused = way.hasPrefix("paused")
            if isPaused {
                if trainer.question?.item != question.item || trainer.question?.key != question.key || trainer.question?.notes != question.notes { odd.append("\(way): another question") }
                right()
            }
            wait(0.5) { trainer.phase == .shown }
            let isClean = isPaused && way != "paused after a mistake"
            if trainer.phase != .shown || trainer.score.answers != 1 || trainer.score.right != (isClean ? 1 : 0) || trainer.helps { odd.append("\(way): \(trainer.phase), \(trainer.score.right) of \(trainer.score.answers), helps \(trainer.helps)") }
            trainer.stop()
        }
        expect("\(subject.rawValue) \(item): right after a mistake, and after a pause\(odd.isEmpty ? "" : ": \(odd)")", odd.isEmpty)
    } }
    ears(); mixed(); chords()
}

/// Transposing by ear: what sounds is in the one key and what is right in the other; after a mistake it is asked where it was heard, then in the new key, and counts once; and a whole tune
/// is built up in a new key and comes from memory in another one. With the player's own verdict first it goes the same way, and nothing is told or counted before that verdict.
@MainActor func shifted() {
    var settings = Settings(); settings.firstWait = 0.02
    (settings.autoShift, settings.shifted.spacing, settings.shifted.tempo, settings.shifted.help) = (false, 0.2, 240, 3)
    func begin(_ item: String, in folder: URL? = nil) -> (trainer: Asker, player: Player) {
        (settings.shifted.chosen, settings.shifted.kinds) = ([item], [Quiz.kind(item)!])
        let (reader, player, statistics, _) = session(.shift, settings, in: folder), trainer = Asker(player, statistics, reader.course)
        trainer.enter(); trainer.start(settings)
        return (trainer, player)
    }
    func strike(_ trainer: Asker, _ question: Question, by off: Int = 0) {
        for moment in question.answer { for note in moment { trainer.key(note.key + off, true) }; wait(moment.count > 1 ? 0.2 : 0.01); for note in moment { trainer.key(note.key + off, false) } }
    }
    for start in ["familiar", "phrase:3", "phrase:9", "row"] {
        guard let item = Shift.items.first(where: { $0.hasPrefix(start) }) else { expect("\(start) is there", false); continue }
        for way in ["right", "where it was heard", "a mistake in each go", "paused between the goes"] {
            let (trainer, player) = begin(item)
            wait(20) { trainer.phase == .answering }
            guard trainer.phase == .answering, let question = trainer.question, let heard = question.heardIn else { expect("\(item): asked", false); continue }
            let off = Shift.distance(question.key, heard), sounded = player.performed.last?.notes.map(\.key) ?? []
            var odd: [String] = []
            if sounded != question.sounds.map({ $0.key + off }) || off == 0 { odd.append("heard \(sounded)") }
            if way == "right" { strike(trainer, question) } else {
                strike(trainer, question, by: way == "where it was heard" ? off : 1)
                if trainer.score.answers != 1 || trainer.score.right != 0 { odd.append("not wrong") }
                wait(12) { trainer.question?.isAgain == true }
                if way == "paused between the goes" { trainer.stop(); wait(0.1); trainer.start(settings); wait(12) { trainer.phase == .answering } }
                guard let back = trainer.question, back.key == heard, back.goal.count == 1, trainer.phase == .answering else { odd.append("not asked where it was heard"); expect("\(item), \(way): \(odd)", false); trainer.stop(); continue }
                if way != "paused between the goes", player.performed.last?.notes.map(\.key) != sounded { odd.append("it does not sound again") }
                if way == "a mistake in each go" { trainer.key(back.answer[0][0].key + 1, true); trainer.key(back.answer[0][0].key + 1, false); wait(0.4) }
                strike(trainer, back)
                wait(12) { trainer.phase == .answering && trainer.question?.key == question.key }
                guard let goal = trainer.question, goal.key == question.key, goal.notes == question.notes else { odd.append("not asked in the new key"); expect("\(item), \(way): \(odd)", false); trainer.stop(); continue }
                strike(trainer, goal)
            }
            wait(1) { trainer.phase == .shown }
            if trainer.phase != .shown || trainer.score.answers != 1 || trainer.score.right != (way == "right" ? 1 : 0) || trainer.helps { odd.append("\(trainer.phase), \(trainer.score.right) of \(trainer.score.answers), helps \(trainer.helps)") }
            wait(1) { player.performed.last?.notes.map(\.key) == question.sounds.map(\.key) }
            if player.performed.last?.notes.map(\.key) != question.sounds.map(\.key) { odd.append("the answer does not sound in the new key") }
            trainer.stop()
            expect("\(item), \(way)\(odd.isEmpty ? "" : ": \(odd)")", odd.isEmpty)
        }
    }
    settings.verdictEverywhere = true
    for start in ["familiar", "phrase:3", "phrase:9", "row"] {
        guard let item = Shift.items.first(where: { $0.hasPrefix(start) }) else { continue }
        for way in ["right", "wrong once", "a mistake in each go"] {
            let (trainer, player) = begin(item)
            wait(20) { trainer.phase == .answering }
            guard let question = trainer.question, let heard = question.heardIn else { expect("\(item): asked, own verdict first", false); continue }
            let sounded = player.performed.last?.notes.map(\.key) ?? []
            var odd: [String] = []
            /// The player plays, says rightly how it went, and goes on.
            func answer(_ own: Question, by off: Int, counts answers: Int, _ name: String) {
                let before = trainer.score.answers
                strike(trainer, own, by: off)
                wait(8) { trainer.verdict.isOpen }
                if trainer.verdict.stage != .asked || trainer.score.answers != before || trainer.incorrect { odd.append("\(name): not asked for the verdict first") }
                trainer.verdict.act(off == 0 ? .right : .left)
                if trainer.verdict.stage == .marking { trainer.verdict.act(.right) }
                if trainer.verdict.judged?.isCorrect != (off == 0) || trainer.score.answers != answers || trainer.helps { odd.append("\(name): \(trainer.verdict.said ?? "nothing said"), \(trainer.score.answers) counted, helps \(trainer.helps)") }
            }
            if way != "right" {
                answer(question, by: 1, counts: 1, "wrong in the new key")
                trainer.verdict.act(.confirm)
                wait(12) { trainer.phase == .answering && trainer.question?.isAgain == true }
                guard let back = trainer.question, back.key == heard, back.goal.count == 1 else { odd.append("not asked where it was heard"); expect("\(item), own verdict first, \(way): \(odd)", false); trainer.stop(); continue }
                if player.performed.last?.notes.map(\.key) != sounded { odd.append("it does not sound again") }
                if way == "a mistake in each go" {
                    answer(back, by: 1, counts: 1, "wrong where it was heard")
                    trainer.verdict.act(.confirm)
                    wait(12) { trainer.phase == .answering }
                }
                answer(back, by: 0, counts: 1, "right where it was heard")
                trainer.verdict.act(.confirm)
                wait(12) { trainer.phase == .answering && trainer.question?.key == question.key }
                guard let goal = trainer.question, goal.key == question.key, goal.notes == question.notes else { odd.append("not asked in the new key"); expect("\(item), own verdict first, \(way): \(odd)", false); trainer.stop(); continue }
            }
            answer(trainer.question!, by: 0, counts: 1, "right in the new key")
            if trainer.phase != .shown || trainer.score.right != (way == "right" ? 1 : 0) { odd.append("\(trainer.phase), \(trainer.score.right) of \(trainer.score.answers)") }
            trainer.stop()
            expect("\(item), own verdict first, \(way)\(odd.isEmpty ? "" : ": \(odd)")", odd.isEmpty)
        }
    }
    // What is new stays in its new key after a mistake, sounds again where it was heard, and is not counted.
    settings.autoShift = true
    do {
        let (reader, player, statistics, _) = session(.shift, settings), trainer = Asker(player, statistics, reader.course)
        trainer.enter(); trainer.start(settings)
        wait(20) { trainer.phase == .answering }
        let question = trainer.question, isNew = trainer.isNew, sounded = player.performed.last?.notes.map(\.key) ?? []
        var odd = isNew ? [] : ["it is not new"]
        for off in [1, 0] {
            guard let own = trainer.question, own.key == question?.key, own.heardIn == question?.heardIn, player.performed.last?.notes.map(\.key) == sounded else { odd.append("asked another way"); break }
            strike(trainer, own, by: off)
            wait(8) { trainer.verdict.isOpen }
            trainer.verdict.act(off == 0 ? .right : .left)
            if trainer.verdict.stage == .marking { trainer.verdict.act(.right) }
            if trainer.verdict.judged?.isCorrect != (off == 0) || trainer.score.answers != 0 { odd.append("\(trainer.verdict.said ?? "nothing said"), \(trainer.score.answers) counted") }
            if off == 0 { break }
            trainer.verdict.act(.confirm)
            wait(12) { trainer.phase == .answering }
        }
        if trainer.phase != .shown || question.map({ trainer.course.isNew($0.item) }) != false { odd.append("\(trainer.phase), still new") }
        trainer.stop()
        expect("\(question?.item ?? "nothing"), new, own verdict first, wrong once\(odd.isEmpty ? "" : ": \(odd)")", odd.isEmpty)
    }
    (settings.autoShift, settings.verdictEverywhere) = (false, false)
    let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["HOMEDIR"]!).appending(path: UUID().uuidString)
    guard let item = Shift.items.first(where: { $0.hasPrefix("memory") }) else { return expect("a whole tune is there", false) }
    var keys: [MusicKey] = [], odd: [String] = [], steps = 0
    for day in 0..<3 {
        let (trainer, player) = begin(item, in: folder)
        trainer.course.today = { 100 + day }
        for _ in 0..<60 where !(trainer.score.answers > 0 && trainer.phase == .shown && trainer.course.isBuilt(item) && trainer.question?.part.map { $0.phrases.count == $0.count && $0.form == .free } == true) {
            wait(20) { trainer.phase == .answering || trainer.question?.part?.form == .listen && trainer.phase == .playing }
            guard let question = trainer.question, let part = question.part, let heard = question.heardIn else { odd.append("day \(day): nothing asked"); break }
            steps += 1
            if Shift.isSame(heard, question.key) { odd.append("the same key") }
            if day > 0, !part.isFromMemory || !player.performed.isEmpty { odd.append("day \(day): it is not asked from memory") }
            if day == 0, player.performed.last?.notes.map(\.key) != question.asHeard?.map(\.key) { odd.append("step \(steps): heard another way") }
            if part.form == .listen { trainer.key(60, true); trainer.key(60, false) } else {
                for (index, moment) in question.answer.enumerated() { trainer.key(moment[0].key, true); wait(0.01); trainer.key(moment[0].key, false); if index == 0, keys.count == day { keys.append(question.key) } }
                wait(8) { trainer.phase == .shown }
                if trainer.incorrect || trainer.phase != .shown { odd.append("day \(day), \(part.form) \(part.phrases): not right"); break }
            }
            wait(5) { trainer.phase != .shown || trainer.course.isBuilt(item) && part.phrases.count == part.count }
        }
        trainer.stop(); trainer.course.flush()
    }
    expect("\(Quiz.name(item) ?? item): built up in \(keys.first?.name ?? "-") in \(steps) steps, then from memory in \(keys.dropFirst().map(\.name))\(odd.isEmpty ? "" : ": \(odd)")", odd.isEmpty && keys.count == 3 && zip(keys, keys.dropFirst()).allSatisfy { !Shift.isSame($0, $1) })
}

/// Notes and chords by ear: single notes and the other questions come in turns, none twice and none without an answer that counts; a pause between
/// them keeps the one that stands open; by hand it is one of the two; and with one area only that.
@MainActor func mixed() {
    var settings = Settings(); (settings.firstWait, settings.spacing, settings.duration, settings.showNew) = (0.02, 0.02, 0.02, false)
    (settings.heard.spacing, settings.heard.tempo, settings.heard.showNew) = (0.02, 240, false)
    let (reader, player, statistics, _) = session(.notes, settings), trainer = Asker(player, statistics, reader.course)
    trainer.course.settled([])
    /// Answers what stands open, right or wrong, and tells of which of the two it was.
    func answer(_ right: Bool) -> Bool? {
        wait(20) { trainer.phase == .answering }
        let before = trainer.score, isNotes = trainer.question?.row != nil
        guard trainer.phase == .answering, let question = trainer.question else { return nil }
        if isNotes {
            for (index, note) in question.notes.enumerated() { trainer.key(note + (right || index > 0 ? 0 : 1), true); trainer.key(note, false) }
        } else {
            if question.item.hasPrefix("side:") {
                let keys = question.notes, side = (keys.last! - (question.given.first?.first?.key ?? keys[0])).signum()
                trainer.key(question.given[0][0].key + (right ? side : side == 0 ? 1 : -side), true)
            } else {
                for moment in question.answer { moment.forEach { trainer.key($0.key + (right ? 0 : 1), true) }; wait(0.1); moment.forEach { trainer.key($0.key + (right ? 0 : 1), false) }; if !right { break } }
            }
        }
        wait(3) { trainer.score.answers > before.answers }
        let isCounted = trainer.score.answers == before.answers + 1 && trainer.score.right == before.right + (right ? 1 : 0)
        if !right { (trainer.question?.answer.map { $0.map(\.key) } ?? []).forEach { m in m.forEach { trainer.key($0, true) }; wait(0.4); m.forEach { trainer.key($0, false) } } }
        return isCounted ? isNotes : nil
    }
    trainer.enter(); trainer.start(settings)
    var kinds: [Bool] = [], failed = 0
    for number in 0..<40 { if let own = answer(number % 9 != 8) { kinds.append(own) } else { failed += 1 } }
    expect("notes and chords by ear: \(kinds.filter { $0 }.count) single notes and \(kinds.filter { !$0 }.count) other questions in turns, each counted once, \(failed) not", failed == 0 && kinds.contains(true) && kinds.contains(false))
    // Paused at a question of either kind, and in the moment between two.
    var odd: [String] = []
    for want in [true, false] {
        for _ in 0..<60 where (trainer.question?.row != nil) != want { _ = answer(true); wait(0.05) }
        wait(20) { trainer.phase == .answering }
        let before = "\(trainer.question?.item ?? "-") \(trainer.question?.notes ?? [])"
        trainer.stop(); wait(0.1); trainer.start(settings)
        wait(20) { trainer.phase == .answering }
        let after = "\(trainer.question?.item ?? "-") \(trainer.question?.notes ?? [])"
        if before != after { odd.append("\(before) then \(after)") }
    }
    expect("a pause keeps the question, of single notes and of the others\(odd.isEmpty ? "" : ": \(odd)")", odd.isEmpty)
    trainer.stop()
    for part in ["", "interval", "progression"] {
        let (reader, player, statistics, _) = session(.notes, settings), own = Asker(player, statistics, reader.course)
        own.course.settled([]); own.course.focus(on: part)
        own.enter(); own.start(settings)
        wait(20) { own.phase == .answering }
        let found = own.question?.row != nil ? "" : own.question.flatMap { Quiz.kind($0.item)?.rawValue } ?? "-"
        expect("one area by itself: \(part.isEmpty ? "single notes" : part)", found == part)
        own.stop()
    }
    settings.autoNotes = false
    for isNotes in [false, true, false] {
        settings.asksNotes = isNotes
        trainer.start(settings)
        wait(20) { trainer.phase == .answering }
        expect("by hand: \(isNotes ? "single notes" : "the others")", trainer.question != nil && (trainer.question?.row != nil) == isNotes)
    }
    trainer.stop()
}

@MainActor func ears() {
    var settings = Settings(); (settings.autoNotes, settings.firstWait, settings.spacing, settings.duration) = (false, 0.05, 0.3, 0.05)
    for count in [1, 3] {
        settings.count = count
        var odd: [String] = []
        for way in ["at once", "at the last note", "while it sounds again", "paused", "paused after a mistake", "paused twice"] {
            let (reader, player, statistics, _) = session(.notes, settings), trainer = Asker(player, statistics, reader.course)
            trainer.enter(); trainer.start(settings); wait(5) { trainer.phase == .answering }
            let question = trainer.question?.notes ?? []
            func pause(_ seconds: Double = 0.2) { trainer.stop(); wait(seconds); trainer.start(settings) }
            func mistake() { question.dropLast().forEach { trainer.key($0, true) }; trainer.key(question.last! + 1, true) }
            let isClean = way == "paused" || way == "paused twice"
            switch way {
            case "at once": trainer.key(question[0] + 1, true); question.dropFirst().forEach { trainer.key($0, true) }
            case "paused": pause()
            case "paused twice": pause(0.02); wait(0.02); pause()
            default: mistake()
            }
            if way == "while it sounds again" { wait(0.4) }
            if way == "paused after a mistake" { pause() }
            if way.hasPrefix("paused") { wait(0.02); wait(5) { trainer.phase == .answering }; if trainer.question?.notes != question { odd.append("\(way): another question") } }
            question.forEach { trainer.key($0, true) }
            if trainer.phase != .shown || trainer.score.answers != 1 || trainer.score.right != (isClean ? 1 : 0) { odd.append("\(way): \(trainer.phase), \(trainer.score.right) of \(trainer.score.answers)") }
            trainer.stop()
        }
        expect("ear, \(count) notes: right after a mistake, and after a pause\(odd.isEmpty ? "" : ": \(odd)")", odd.isEmpty)
    }
}

@MainActor func chords() {
    var settings = Settings(); (settings.autoChords, settings.byFrequency, settings.chords, settings.otherWritings, settings.chordSpacing) = (false, false, [.init(rawValue: "m")!], 0, 5)
    var odd: [String] = []
    for way in ["at once", "the wrong key lifted", "the wrong key slides", "wrong twice", "paused", "paused after a mistake", "paused twice"] {
        let (reader, player, statistics, _) = session(.chords, settings), trainer = Asker(player, statistics, reader.course)
        func begin() { trainer.start(settings); wait(5) { trainer.phase == .answering } }
        trainer.enter(); begin()
        guard let chord = trainer.question?.sign?.chord else { odd.append("\(way): no chord"); continue }
        let keys = chord.notes.map(\.key), wrong = keys.last! + 1
        func press(_ keys: [Int]) { keys.forEach { trainer.key($0, true) } }
        func lift(_ keys: [Int]) { keys.forEach { trainer.key($0, false) } }
        func pause(_ seconds: Double = 0.1) { trainer.stop(); wait(seconds); begin() }
        func mistake() { press(keys.dropLast() + [wrong]) }
        switch way {
        case "at once": mistake(); lift(keys.dropLast() + [wrong]); press(keys)
        case "the wrong key lifted": press(keys + [wrong]); lift([wrong])
        case "the wrong key slides": mistake(); press([keys.last!]); lift([wrong])
        case "wrong twice": mistake(); lift([wrong]); press([wrong + 1]); lift([wrong + 1]); press([keys.last!])
        case "paused": pause()
        case "paused after a mistake": mistake(); lift(keys.dropLast() + [wrong]); pause()
        default: pause(0.02); pause()
        }
        let isPaused = way.hasPrefix("paused"), isClean = isPaused && way != "paused after a mistake"
        if isPaused { if trainer.question?.item != chord.id { odd.append("\(way): another chord") }; press(keys) }
        wait(0.5) { trainer.correct == true }
        if trainer.correct != true || trainer.score.answers != 1 || trainer.score.right != (isClean ? 1 : 0) { odd.append("\(way): \(trainer.correct.map { "\($0)" } ?? "open"), \(trainer.score.right) of \(trainer.score.answers)") }
        trainer.stop()
    }
    expect("chord notation: right after a mistake, and after a pause\(odd.isEmpty ? "" : ": \(odd)")", odd.isEmpty)
}

/// Improvisation: after a pause the same key and progression begin anew, and between two of them the one that stands there.
@MainActor func solos() {
    for isCheckUp in [false, true] {
        UserDefaults.standard.register(defaults: ["checkUp": isCheckUp])
        var settings = Settings(); (settings.autoSolo, settings.solo.bars, settings.solo.tempo, settings.gap, settings.gapSame) = (isCheckUp, 4, 200, 8, 8)
        let (reader, player, statistics, _) = session(.solo, settings), trainer = Soloist(player, statistics, reader.course)
        var odd: [String] = [], said = 0
        trainer.enter(); trainer.start(settings, waiting: false)
        func pause(_ moment: String) {
            let own = trainer.exercise.map { "\($0.progression.id) \($0.way) \($0.key)" }
            if Bool.random() { trainer.toggle(); wait(0.1); trainer.toggle() } else { trainer.stop(); wait(0.1); trainer.start(settings, waiting: false) }
            if trainer.phase != .playing || own != trainer.exercise.map({ "\($0.progression.id) \($0.way) \($0.key)" }) { odd.append(moment) }
        }
        wait(0.3); pause("counted off")
        wait(60) { trainer.beat >= 2 }; if trainer.isAttended { odd.append("the time runs without a key") }; pause("in the middle"); if !trainer.isAttended { odd.append("the count-off does not count") }
        wait(120) { trainer.phase == .said }; said = trainer.phase == .said ? 1 : 0; pause("between two")
        trainer.stop()
        expect("improvisation\(isCheckUp ? ", check-up" : ""): the same after a pause\(odd.isEmpty ? "" : ": \(odd)")", odd.isEmpty && said == 1 && trainer.course.isPlacing == isCheckUp)
    }
    UserDefaults.standard.register(defaults: ["checkUp": false])
}

/// What the player chooses for the automatic mode holds there: whether a key waits for the first one, whether an idea sounds first, what is done with it, and in which keys songs come.
@MainActor func imitated() {
    UserDefaults.standard.register(defaults: ["checkUp": false])
    let first = Progression.named["I-V-vi-IV"]!
    for subject in [Subject.harmony, .leads, .solo] {
        /// One thing in all keys: how many of them may come, and are learned at the start.
        func open(_ isOn: Bool) -> (all: Int, may: Int, learned: Int) {
            var settings = Settings()
            (settings.harmony.chosen, settings.harmony.progressions, settings.harmony.voicings, settings.harmony.oneKey) = (true, [first.id], [.close], isOn)
            (settings.leads.chosen, settings.leads.ways, settings.leads.oneKey) = (true, [.roots], isOn)
            (settings.solo.chosen, settings.solo.progressions, settings.solo.ways, settings.solo.oneKey) = (true, [first.id], [.tones], isOn)
            let course = session(subject, settings).r.course
            return (course.path.count, course.path.filter(course.hasKey).count, course.learning.count)
        }
        let on = open(true), off = open(false)
        expect("\(subject), One key first: \(on.may) of \(on.all) keys may come and \(on.learned) is learned; off: \(off.may) and \(off.learned)", on.all > 9 && on.may == 1 && on.learned == 1 && off.may == off.all && off.learned > 1)
    }
    func trainer(_ change: (inout Settings) -> Void) -> (own: Soloist, course: Course) {
        var settings = Settings()
        (settings.solo.chosen, settings.solo.progressions, settings.solo.ways) = (true, [first.id], [.scale])
        change(&settings)
        let (reader, player, statistics, _) = session(.solo, settings), own = Soloist(player, statistics, reader.course)
        own.enter(); own.start(settings, waiting: true)
        return (own, reader.course)
    }
    var odd: [String] = []
    for listens in [true, false] { for writes in [true, false] {
        let own = trainer { ($0.solo.listens, $0.solo.writes, $0.solo.along) = (listens, writes, false) }.own.exercise!
        if own.step != .copy || (own.listened > 0) != (listens || !writes) { odd.append("listens \(listens), written \(writes): \(own.listened) beats") }
    } }
    expect("Listen first holds, and where the line is neither written nor played along it sounds all the same\(odd.isEmpty ? "" : ": \(odd)")", odd.isEmpty)
    for always in [nil] + SoloStep.allCases.map(Optional.some) {
        let (own, course) = trainer { $0.solo.always = always }, item = course.path[0]
        let before = course.step(solo: item)
        course.keep(item, isKnown: true, steps: 0, due: 999)
        expect("an idea, \(always?.name ?? "as it goes"): \(own.exercise!.step), once it is known \(course.step(solo: item))", own.exercise!.step == always ?? .copy && before == always ?? .copy && course.step(solo: item) == always ?? .own)
    }
    guard let song = Songs.all.first(where: \.varies) else { return print("    no whole songs") }
    let keys = [-3, 0, 2], (own, course) = trainer { ($0.solo.progressions, $0.solo.ways, $0.solo.songs, $0.solo.songKeys) = ([], Set(SoloWay.onSongs), [song.id], Set(keys)) }
    let raws = Set(course.path.compactMap { Harmony.key($0)?.sharps }), played = own.exercise!, item = course.path.first { Songs.split($0)?.way == played.way && Harmony.key($0) == played.key } ?? "none"
    expect("\(song.title) in three keys: \(course.path.count) items, the first \(Solo.name(item) ?? item), \(played.key.name)", course.path.count == 9 && raws == Set(keys) && item != "none" && played.tune?.id == song.id)
    Songs.arrange([.solo: course], isStrict: true)
    // A key that is known opens the next one, and with the second half changed there all of the tune.
    let group = Harmony.group(item), others = course.path.filter { $0 != item && Harmony.group($0) == group }
    expect("its other keys wait for the first one", others.count == 2 && !others.contains(where: course.hasKey) && course.later.isEmpty)
    let half = course.path.first { Songs.split($0)?.way == .half }!, all = course.path.filter { Songs.split($0)?.way == .varied }
    course.keep(half, isKnown: true, steps: 0, due: 999)
    expect("all of the tune is changed in the key in which its second half was", all.filter { !course.isTooSoon($0) } == all.filter { Harmony.key($0) == Harmony.key(half) } && all.count == 3)
}

/// Lead sheets with a free left hand, through the reader: a whole tune after an upbeat without a chord, right, with a wrong bass note to each symbol, broken over
/// the pedal, and stopped in the middle; a short one from memory until all of it is hidden; and as the automatic mode brings them.
@MainActor func yours() {
    let book = LeadBook.shared
    guard let long = book.songs.first(where: { place in let own = book.music(place); return own.bars.count == 33 && own.bars[0].c.isEmpty && own.time == [4, 4] }),
          let short = book.songs.min(by: { book.music($0).bars.count < book.music($1).bars.count }) else { return print("    no whole tunes to play") }
    func begin(_ way: LeadWay, _ place: LeadBook.Place, _ sharps: Int, whole: Bool = false) -> (r: SightReader, hand: Hand) {
        Clock.now = 2000
        var settings = Settings(); (settings.autoLeads, settings.options.dynamics, settings.gap, settings.gapSame) = (false, .no, 0, 0)
        (settings.leads.ways, settings.leads.keys, settings.leads.tunes, settings.leads.tempo) = ([way], [sharps], [book.tunes[place.tune].id], 120)
        settings.leads.whole = whole
        let (reader, _, _, hand) = session(.leads, settings); reader.start(settings, waiting: false)
        return (reader, hand)
    }
    /// The chord notes that are seen though their time is not over and nothing was judged.
    func told(_ own: Passage) -> Int { own.piece.notes.indices.filter { own.piece.notes[$0].staff == 1 && own.piece.notes[$0].key > 0 && own.marks[$0] == nil && own.isSeen($0) }.count }
    func lowest(_ own: Passage, _ tick: Int, _ key: Int) -> Bool { own.piece.notes.filter { $0.staff == 1 && $0.start == tick && $0.key > 0 }.map(\.key).min() == key }
    for (name, pages) in [("right", 100), ("a wrong bass note to each symbol", 0), ("broken, over the pedal", 100), ("paused in the middle", 100)] {
        let (reader, hand) = begin(.whole, long, 3), own = reader.passages[0], unders = own.tapping!.unders
        var early = told(own), downs = 0
        hand.change = { number, tick, key, hit in
            guard number == 0, own.piece.notes.contains(where: { $0.staff == 1 && $0.start == tick && $0.key == key }) else { return [hit] }
            let isLow = lowest(own, tick, key)
            if pages == 0 { return [Hit(key: isLow ? key - 1 : key, on: hit.on, off: hit.off)] }
            guard name.hasPrefix("broken") else { return [hit] }
            return [Hit(key: key, on: hit.on + (isLow ? 0 : 0.25), off: hit.on + (isLow ? 0.2 : 0.45))]
        }
        // A new pedal just after each symbol, while its bass note is still held.
        if name.hasPrefix("broken") {
            for under in unders {
                hand.go(own.start + Double(under.from) * own.tick + 0.02); reader.pedal(false, Clock.now)
                hand.go(Clock.now + 0.1); reader.pedal(true, Clock.now); (downs, early) = (downs + 1, early + told(own))
            }
        }
        for part in 1...8 where downs == 0 {
            let until = own.start + Double(part) / 8 * (own.end - own.start)
            hand.go(until); early += told(own)
            if name.hasPrefix("paused"), part == 4 { reader.pause(); hand.go(Clock.now + 20); reader.resume(); hand.again() }
        }
        hand.go(own.end + 1.5) { reader.answered > 0 }
        // The key beside it was struck instead of each bass note, and that is what the sign says.
        let words = own.reasons.filter { $0.staff == 1 && $0.info.contains { $0.contains("instead of") || $0.contains("before the next symbol") } }.count, right = percent(own)
        let told = own.reasons.prefix(3).flatMap(\.info)
        expect("a whole tune, \(own.piece.lines.count) lines, first symbol at tick \(unders[0].from), \(name): \(right) %, \(own.extras.count) wrong keys, \(words) of \(unders.count) bass notes missing, \(early) told too early\(downs > 0 ? ", \(downs) pedals" : ""), \(told)",
               early == 0 && (pages == 100 ? own.extras.isEmpty && words == 0 : right < 100 && words == unders.count)
               // The tune is judged as in every other way: what the pedal holds past its end is yellow. The left hand is right.
               && (downs > 0 ? own.reasons.allSatisfy { $0.staff == 0 && $0.info.allSatisfy { $0.contains("the pedal holds it on") } } : pages == 0 || right == 100))
        reader.stop()
    }
    // "Whole tunes": every way of playing goes from the first bar to the last.
    let music = book.music(short), end = music.bars.count * 1920 * music.time[0] / music.time[1]
    for way in LeadWay.allCases where !way.isWhole {
        let (reader, hand) = begin(way, short, 0, whole: true), own = reader.passages.first
        if let own { hand.go(own.end + 1.5) { reader.answered > 0 } }
        expect("whole tunes, \(way.name): to tick \(own?.piece.lines.last?.end ?? 0) of \(end), \(own.map(percent) ?? 0) %", own.map { $0.piece.lines.last?.end == end && percent($0) == 100 && $0.extras.isEmpty } == true)
        reader.stop()
    }
    // From memory: the same tune again and again.
    let (reader, hand) = begin(.heart, short, 0)
    hand.go(Clock.now + 900) { reader.answered >= 6 }
    let all = reader.passages.prefix(6), shares = all.map { own in own.caption!.components(separatedBy: " · ").first { $0.contains("hidden") } ?? "nothing" }
    expect("from memory: \(shares), \(all.map(percent)) %", shares == ["25% hidden", "50% hidden", "75% hidden", "all of it hidden", "all of it hidden", "all of it hidden"] && all.allSatisfy { percent($0) == 100 && $0.extras.isEmpty })
    reader.stop()
    // The automatic mode, from the first eight bars to a tune from memory.
    Clock.now = 2000
    var settings = Settings(); (settings.options.dynamics, settings.gap, settings.gapSame, settings.leads.chosen, settings.leads.ways) = (.no, 0, 0, true, [.yours, .whole, .heart])
    let (own, _, _, other) = session(.leads, settings); own.start(settings, waiting: false)
    var day = 0
    while own.answered < 60 { let next = own.answered + 6; other.go(Clock.now + 3000) { own.answered >= next }; if own.answered < next { break }; day += 1; let now = day; own.course.today = { 1000 + now } }
    let ways = own.passages.prefix(own.answered).map { passage in LeadWay.allCases.last { passage.caption!.contains($0.name.prefix(1).lowercased() + $0.name.dropFirst()) && $0.group == .yours }! }
    // This hand lets a key go 5 ms before it strikes it again, too short for a sixteenth of a fast tune.
    let bad = own.passages.prefix(own.answered).filter { !$0.extras.isEmpty || $0.reasons.contains { $0.staff == 1 || $0.info.contains { !$0.contains(" short, held ") } } }, firsts = [LeadWay.yours, .whole, .heart].map { ways.firstIndex(of: $0) ?? -1 }
    expect("automatic: \(own.answered) exercises, eight bars, whole tunes and from memory first as number \(firsts), \(bad.count) not right \(bad.prefix(3).map { "\(percent($0)) % \($0.caption!) \($0.reasons.prefix(3).flatMap(\.info)) \($0.extras.prefix(3).map(\.key))" })", own.answered >= 60 && bad.isEmpty && firsts[0] == 0 && firsts[1] > 0 && firsts[2] > firsts[1])
    own.stop()
}

/// Transposition: two in a row keep key and distance, then both change with a longer count-off; what is right counts for the step, a wrong key is named as it is
/// played, a key as written is wrong, and the next ones stand there.
@MainActor func transposed() {
    let first = Transposing.steps[0], known = LeadBook.shared.takes(first).map(LeadBook.shared.id)
    for (name, automatic, change) in [("automatic", true, 0), ("automatic, tunes that are known", true, 0), ("by hand", false, 0), ("one wrong key in each", true, 1), ("played as it is written", true, 2)] {
        Clock.now = 2000
        var settings = Settings(); settings.autoTransposing = automatic
        UserDefaults.standard.set(name.hasSuffix("known") ? known : [], forKey: "knownTunes")
        let (reader, _, statistics, hand) = session(.transposing, settings), count = 9
        // One that was not known is played as it is written first: those here, and the ones that count.
        var written: [Int] = [], real: [Int] = []
        var odd: [String] = [], ahead: [Int] = [], reports: [String] = [], asked: [String: Int] = [:], last = 0
        hand.change = { number, tick, key, hit in
            let own = reader.passages[number]
            var hit = isShort(own, key, tick) ? Hit(key: hit.key, on: hit.on, off: (hit.on + hit.off) / 2) : hit
            // The last note, at the time at which it sounds: with swing that is not the time at which it is written.
            if change == 1, let last = own.piece.notes.filter({ $0.key > 0 && (own.hand == nil || $0.staff == own.hand) }).map(\.start).max(), tick == Int(own.sounds(last).rounded()) { hit.key += 1 }
            if change == 2 { hit.key -= own.shift }
            return [hit]
        }
        reader.start(settings, waiting: false)
        guard reader.phase == .playing, !reader.course.isPlacing else { expect("Transposition, \(name): it does not begin", false); continue }
        hand.go(Clock.now + 1500) {
            if reader.playing != last { ahead.append(reader.passages.count - 1 - reader.playing); last = reader.playing }
            if reader.answered > reports.count { reports.append(reader.report ?? "") }
            return reader.answered >= count
        }
        for number in 0..<min(count, reader.answered) {
            let own = reader.passages[number], share = percent(own), words = own.reasons.flatMap(\.info)
            if own.shift == 0 {
                written.append(number)
                let music = own.id.split(separator: ":").last!, next = reader.passages[number + 1]
                if own.item != "five:1" || own.target != nil || next.shift == 0 || next.id.split(separator: ":").last! != music { odd.append("\(number) is as it is written, and after it comes \(next.id)") }
                if change != 1, share < 100 || !LeadBook.known.contains(String(music)) { odd.append("\(number) as it is written: \(share) %, or not known after it") }
                continue
            }
            asked[own.item ?? "", default: 0] += 1; real.append(number)
            guard let target = own.target else { odd.append("\(number) is not transposed"); continue }
            if own.caption?.contains(own.piece.key.name) != true || !reports[number].contains("in \(target.name)") { odd.append("\(number): \(own.caption ?? "") · \(reports[number])") }
            if change == 0 && share < 100 || change == 1 && !(50..<100).contains(share) || change == 2 && share > 60 { odd.append("\(number) \(own.id): \(share) %") }
            if change == 1, !words.contains(where: { $0.contains(" played instead of ") && $0.contains("(written ") }) { odd.append("\(number): the wrong key is not named: \(words.prefix(3))") }
            guard number > 0 else { continue }
            let before = reader.passages[number - 1], isSame = before.piece.key.sharps == own.piece.key.sharps && before.shift == own.shift, last = real.dropLast().last.map { reader.passages[$0] }, beats = Int(((own.start - before.end) / (Double(own.beat) * own.tick)).rounded())
            if real.count % 2 == 0, last?.piece.key.sharps != own.piece.key.sharps || last?.shift != own.shift { odd.append("\(number) has another key or distance than the one before") }
            if beats != (isSame ? settings.gapSame : settings.gap) { odd.append("\(beats) beats before \(number)") }
            if own.id == last?.id { odd.append("\(number) is the same music") }
        }
        if automatic ? name.hasSuffix("known") ? !written.isEmpty : written.count < 2 : !written.isEmpty { odd.append("as they are written: \(written)") }
        // In the automatic mode it counts for the step, by hand for none.
        let items = asked.keys.filter { reader.course[$0].shown }
        if automatic ? items.count != asked.count : !items.isEmpty { odd.append("counted for \(items) of \(asked)") }
        if ahead.contains(where: { $0 < 1 }) { odd.append("nothing stands behind: \(ahead)") }
        if statistics.allTime(.transposing).isEmpty { odd.append("nothing in the statistics") }
        expect("Transposition, \(name): \(reader.answered) exercises, \(asked.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ")), \(written.count) more as they are written, \(ahead.map(String.init).joined()) more at each turn\(odd.isEmpty ? "" : "; \(odd.count) \(odd.prefix(5))")", reader.answered == count && odd.isEmpty)
        reader.stop()
    }
    UserDefaults.standard.removeObject(forKey: "knownTunes")
}

/// Transposing at sight as it can be set: heard first in the key to play in, in free tempo, at a tempo that stays; each together with the others, with the player's own verdict, and
/// paused in the middle.
@MainActor func moved() {
    struct Way { let name: String, automatic: Bool, listens: Bool, isFree: Bool, fixed: Int; var own = false, pauses = false, kinds = Set(Transposing.Kind.allCases) }
    let ways = [Way(name: "heard first", automatic: true, listens: true, isFree: false, fixed: 0), Way(name: "free tempo", automatic: true, listens: false, isFree: true, fixed: 0),
                Way(name: "heard first, in free tempo", automatic: true, listens: true, isFree: true, fixed: 0), Way(name: "always at 95", automatic: true, listens: false, isFree: false, fixed: 95),
                Way(name: "by hand, heard first", automatic: false, listens: true, isFree: false, fixed: 0), Way(name: "by hand, free tempo", automatic: false, listens: false, isFree: true, fixed: 0),
                Way(name: "by hand, heard first, in free tempo, own verdict first", automatic: false, listens: true, isFree: true, fixed: 0, own: true),
                Way(name: "by hand, heard first, paused", automatic: false, listens: true, isFree: false, fixed: 0, pauses: true), Way(name: "by hand, free tempo, paused", automatic: false, listens: false, isFree: true, fixed: 0, pauses: true),
                Way(name: "by hand, lead sheets and tunes over chords, heard first", automatic: false, listens: true, isFree: false, fixed: 0, kinds: [.leads, .chords]),
                Way(name: "by hand, lead sheets and tunes over chords, free tempo", automatic: false, listens: false, isFree: true, fixed: 0, kinds: [.leads, .chords])]
    for way in ways {
        Clock.now = 2000
        var settings = Settings(); (settings.autoTransposing, settings.verdictEverywhere) = (way.automatic, way.own)
        (settings.transposing.listens, settings.transposing.isFree, settings.transposing.fixed, settings.transposing.music, settings.transposing.levelHigh) = (way.listens, way.isFree, way.fixed, way.kinds, 30)
        UserDefaults.standard.set(LeadBook.shared.takes(Transposing.steps[0]).map(LeadBook.shared.id), forKey: "knownTunes")
        let (reader, player, _, hand) = session(.transposing, settings), count = way.listens ? 12 : 6
        hand.change = { number, tick, key, hit in [isShort(reader.passages[number], key, tick) ? Hit(key: hit.key, on: hit.on, off: (hit.on + hit.off) / 2) : hit] }
        reader.start(settings, waiting: false)
        guard reader.phase == .playing else { expect("Transposition, \(way.name): it does not begin", false); continue }
        let item = reader.passages.first?.item ?? "", tempo = reader.course.tempo(harmony: item)
        var odd: [String] = [], paused = 0, last = -1, reports: [Int: String] = [:]
        for _ in 0..<200 where reader.answered < count {
            hand.go(Clock.now + 90) {
                if reader.answered > 0 { reports[reader.answered - 1] = reader.report ?? "" }
                return reader.answered >= count || reader.verdict.isOpen || way.pauses && reader.playing != last && Clock.now > reader.passages[reader.playing].start + 2 && (reader.passages[reader.playing].isFree || reader.passages[reader.playing].start > 0)
            }
            if reader.verdict.isOpen { reader.verdict.act(.right); reader.verdict.act(.confirm) } else if way.pauses, reader.answered < count, reader.playing != last {
                (last, paused) = (reader.playing, paused + 1)
                let own = reader.passages[reader.playing]
                reader.pause(); Clock.now += 5
                if reader.passages[reader.playing] !== own, reader.passages[reader.playing].next == nil { odd.append("a pause in \(last) goes to \(reader.playing)") }
                reader.resume(); hand.again()
            }
        }
        for number in 0..<min(count, reader.answered) {
            let own = reader.passages[number], isModel = own.tapping?.isHeard == true, words = own.caption ?? ""
            if way.listens, isModel != (number % 2 == 0) { odd.append("\(number) is \(isModel ? "" : "not ")played by the app"); continue }
            if isModel {
                let next = reader.passages[number + 1], wanted = Set(own.piece.notes.indices.filter { own.isPlayed($0) && own.piece.notes[$0].key > 0 && own.piece.notes[$0].end > own.piece.notes[$0].start && own.piece.notes[$0].touch != .grace }.map { own.piece.notes[$0].key + own.shift })
                if next.id != own.id || next.target != own.target || next.shift != own.shift || own.target == nil { odd.append("\(number): what comes after it is \(next.id)") }
                if !words.hasPrefix("Listen: ") || next.caption?.hasPrefix("Your turn: ") != true { odd.append("\(number): \(words) then \(next.caption ?? "")") }
                if own.score.points > 0 || !own.secret.isEmpty { odd.append("\(number): counted, or something is hidden") }
                if !player.performed.contains(where: { wanted.isSubset(of: $0.notes.map(\.key)) }) { odd.append("\(number): \(own.id) does not sound in \(own.target?.name ?? "-")") }
                continue
            }
            if percent(own) < 100 || !own.isPlayed { odd.append("\(number) \(own.id): \(percent(own)) %, \(own.reasons.prefix(2).flatMap(\.info))") }
            if own.isFree != way.isFree || way.isFree != words.contains("in free tempo") { odd.append("\(number): \(words)") }
            if way.isFree {
                if player.clicks.contains(where: { $0.at > own.start + 0.01 && $0.at < own.end - 0.01 && own.start > 0 }) { odd.append("\(number): the metronome in free tempo") }
                if own.ownTempo.map({ reports[number]?.contains(own.piece.tempo($0)) == true }) == false { odd.append("\(number): \(reports[number] ?? "nothing said")") }
            }
            if way.fixed > 0, own.tempo != way.fixed { odd.append("\(number) at \(own.tempo)") }
        }
        // All was right: as it goes the course gets faster, at a tempo of the player's own it stays; in any case it counts.
        if way.automatic {
            let now = reader.course.tempo(harmony: item), stays = way.isFree || way.fixed > 0
            if stays ? now != tempo : now <= tempo { odd.append("the tempo of the course \(tempo), then \(now)") }
            if !reader.course[item].shown { odd.append("it does not count for \(item)") }
        }
        if way.pauses, paused < 4 { odd.append("only \(paused) pauses") }
        // When the time is over the one that is played is the last.
        reader.isOver = { _ in true }
        for _ in 0..<20 where reader.phase != .stopped {
            hand.go(Clock.now + 60) { reader.phase == .stopped || reader.verdict.isOpen }
            if reader.verdict.isOpen { reader.verdict.act(.right); reader.verdict.act(.confirm) }
        }
        if reader.phase != .stopped { odd.append("it does not end") }
        expect("Transposition, \(way.name): \(reader.answered) of \(reader.passages.count) exercises\(odd.isEmpty ? "" : "; \(odd.count) \(odd.prefix(5))")", reader.answered >= count && odd.isEmpty)
        reader.stop()
    }
    UserDefaults.standard.removeObject(forKey: "knownTunes")
}

/// A progression that is firm, in a real song: eight bars under the tune that the app plays, then all of it, in turns with the others; the page says which one it is.
@MainActor func sequences() {
    Clock.now = 2000
    var settings = Settings(); (settings.options.dynamics, settings.gap, settings.gapSame) = (.no, 0, 0)
    let (reader, _, _, hand) = session(.leads, settings), all = [("I-V-vi-IV", 8), ("ii7-V7-Imaj7*2", 7), ("i-iv-V-i", 22)].map { Together.Sequence(progression: Progression.named[$0]!, key: MusicKey(rawValue: $1), way: .position) }
    reader.course.sequences = { all }
    reader.start(settings, waiting: false)
    while reader.answered < 20 { let next = reader.answered + 1; hand.go(Clock.now + 900) { reader.answered >= next }; if reader.answered < next { break } }
    let played = reader.passages.prefix(reader.answered), names = all.map { $0.name(numbers: false) }
    let own = played.enumerated().compactMap { number, passage in names.first { passage.caption!.contains("\n" + $0 + " · ") }.map { (number: number, name: $0, passage: passage) } }
    let bars = own.map { $0.passage.piece.ticks / ($0.passage.piece.beats * 1920 / $0.passage.piece.unit) }
    expect("in real songs, \(played.count) exercises: \(zip(own, bars).map { "number \($0.number) \($0.passage.caption!.replacingOccurrences(of: "\n", with: " | ")), \($1) bars, \(percent($0.passage)) %" })",
           own.map(\.name) == names.flatMap { [$0, $0] } && zip(own, own.dropFirst()).allSatisfy { (2...3).contains($1.number - $0.number) } && own.allSatisfy { percent($0.passage) == 100 && $0.passage.extras.isEmpty && $0.passage.tapping!.plays == "the tune" }
           && stride(from: 0, to: 6, by: 2).allSatisfy { bars[$0] <= 9 && bars[$0 + 1] > bars[$0] && own[$0].passage.caption!.prefix { $0 != "\n" } == own[$0 + 1].passage.caption!.prefix { $0 != "\n" } })
    expect("each had its song", all.allSatisfy { reader.course.sung($0.id)?.isDone == true })
    reader.stop()
    // "In a song" on the page of Progressions: nothing but these, each with its eight bars and all of its tune, then others.
    settings.autoLeads = false
    let (songs, _, _, own) = session(.leads, settings, for: Array(all.prefix(2)))
    songs.start(settings, waiting: false)
    while songs.answered < 6 { let next = songs.answered + 1; own.go(Clock.now + 900) { songs.answered >= next }; if songs.answered < next { break } }
    let sung = songs.passages.prefix(songs.answered), titles = sung.map { String($0.caption!.prefix { $0 != "\n" }) }
    expect("in a song: \(sung.map { "\($0.caption!.replacingOccurrences(of: "\n", with: " | ")), \(percent($0)) %" })", sung.count == 6 && zip(sung, [0, 0, 1, 1, 0, 0]).allSatisfy { $0.caption!.contains("\n" + names[$1] + " · ") && percent($0) == 100 }
           && titles[0] == titles[1] && titles[2] == titles[3] && titles[4] == titles[5] && titles[0] != titles[4])
    songs.stop()
}

/// Music that says that it is swung: the exercises in a row in one key are all swung alike or all straight, and only those are played through; the ticks
/// between slow beats go along; a piece from the shelf has its word, also one that was opened before the app read it.
@MainActor func swings() {
    let old = try? Settings(saved: Data(#"{"options":{"swing":67,"swingsAll":true,"look":5},"playing":{"options":{"swing":60}},"leads":{"swing":62,"tempo":92}}"#.utf8))
    expect("settings with a share for swing are read", old?.options.look == 5 && old?.leads.tempo == 92)
    let jazz = Set(Library.shared.works.filter { $0.style == "Jazz and blues" }.map(\.place))
    guard !jazz.isEmpty else { return print("    no jazz to read") }
    for (name, places, high, most) in [("everything", Optional<Set<String>>.none, 20, 0.02), ("jazz to level 2", jazz, 20, 0.2), ("jazz to level 5", jazz, 50, 0.05)] {
        var settings = Settings(); (settings.autoKeys, settings.perKey, settings.gap, settings.gapSame, settings.options.dynamics) = (false, 4, 0, 0, .no)
        (settings.reading.chosen, settings.levelHigh) = (places, high)
        var rows = 0, metres = 0, swung = 0, straight = 0, joined = 0, mixed: [String] = [], wrong: [String] = []
        for round in 0..<16 {
            Clock.now = 5000 + 1000 * Double(round)
            let (reader, _, _, hand) = session(.keys, settings); reader.start(settings, waiting: false)
            // The first of each row; another row can come in the same key, where the one chosen has nothing at this level.
            var first: Set<Int> = [0]
            while reader.passages.count < 9 {
                let count = reader.passages.count
                hand.go(reader.passages.last!.end + 0.5) { reader.passages.count > count }
                if reader.passages.count > count + 1 { wrong.append("two at once") }
                if reader.series.left == settings.perKey - 1 { first.insert(count) }
            }
            for (number, (last, next)) in zip(reader.passages, reader.passages.dropFirst()).enumerated() {
                let units = (last.piece.lastSwing, next.piece.swings.first?.unit ?? 0), isAlike = units.0 == units.1
                if next.goesOn { joined += 1; if !isAlike { wrong.append("\(last.id) to \(next.id): played through") } }
                guard !first.contains(number + 1) else { continue }
                rows += 1; metres += (next.piece.beats, next.piece.unit) == (last.piece.beats, last.piece.unit) ? 0 : 1
                if !isAlike { mixed.append("\(last.piece.key.name) to \(next.piece.key.name) \(last.piece.beats)/\(last.piece.unit) and \(next.piece.beats)/\(next.piece.unit): \(units)") } else if units.0 > 0 { swung += 1 } else { straight += 1 }
            }
            reader.stop()
        }
        expect("\(name), in a row: \(rows) pairs, \(swung) swung, \(straight) straight, \(joined) played through, \(metres) in another metre, \(mixed.count) with another swing and counted off \(mixed.prefix(6)), wrong \(wrong.prefix(3))",
               wrong.isEmpty && Double(mixed.count) <= most * Double(rows) && joined > 0 && (places == nil || swung > 0))
    }

    let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["HOMEDIR"]!).appending(path: UUID().uuidString), before = Pieces.shared
    Pieces.shared = Pieces(folder); defer { Pieces.shared = before }
    guard let shelf = Pieces.shared.shelves.first(where: { $0.id == "Own" }), let entry = shelf.entries.first(where: { $0.title.hasPrefix("Fly Me to the Moon") }) else { return print("    no such piece") }
    var work = try! Pieces.shared.open(entry, of: shelf)
    let marks = work.sheet.bars.map(\.swing)
    for bar in work.sheet.bars.indices { work.sheet.bars[bar].swing = nil }
    work.readsSwing = nil
    Pieces.shared.save(work); Pieces.shared.flush()
    Pieces.shared = Pieces(folder)
    expect("a piece with its word, also one from before: \(marks.compactMap { $0 })", marks.contains(8) && Pieces.shared[work.id]!.sheet.bars.map(\.swing) == marks)
    // The switch at a piece, and back; saved, and with a bar put in before.
    do {
        let read = Pieces.shared[work.id]!, old = read.sheet.bars.map(\.swing); defer { Pieces.shared.save(read); Pieces.shared.flush() }
        var off = read; off.turnSwing()
        Pieces.shared.save(off); Pieces.shared.flush()
        let kept = Pieces(folder)[work.id]!
        var back = kept; back.turnSwing()
        var plain = read; for bar in plain.sheet.bars.indices { plain.sheet.bars[bar].swing = nil }
        var on = plain; on.turnSwing()
        var again = on; again.turnSwing()
        var moved = kept, longer = moved.sheet; longer.bars.insert(Sheet.Bar(voices: [Sheet.Voice(staff: 0, events: [Sheet.Event(length: Sheet.Length(type: 1))])]), at: 0)
        moved.take(longer); moved.turnSwing()
        expect("the switch at a piece: \(old.compactMap { $0 }), off \(kept.sheet.bars.compactMap(\.swing)), back \(back.sheet.bars.compactMap(\.swing)); one without a word: on \(on.sheet.bars.compactMap(\.swing)), back \(again.sheet.bars.compactMap(\.swing))",
               read.isSwung && kept.canSwing && !kept.isSwung && back == read && !plain.isSwung && on.sheet.bars[0].swing == 8 && again == plain && moved.sheet.bars.dropFirst().map(\.swing) == old)
    }
    for (tempo, isEven) in [(10, false), (10, true), (30, false), (50, false), (100, false), (100, true), (180, false), (180, true), (300, false), (300, true)] {
        Clock.now = 2000; var settings = Settings(); settings.options.dynamics = .no; settings.divides = true; settings.playing.isStrict = false
        let (reader, player, _, hand) = session(.passages, settings); reader.start(settings, waiting: false, part: .init(id: work.id, bars: 0..<min(8, marks.count), tempo: tempo))
        let own = reader.passages[0]
        hand.change = { _, tick, _, hit in
            let late = isEven ? (Double(tick) - own.written(Double(tick))) * own.tick : 0
            // Staccato is played short.
            let short = isShort(own, hit.key, tick)
            return [Hit(key: hit.key, on: hit.on - late, off: (short ? (hit.on + hit.off) / 2 : hit.off) - late)]
        }
        hand.go(own.end + 1.5)
        let told = own.reasons.filter { $0.words.contains(Passage.Slip.even.words) }.count, share = Piece.Swing.share(Double(tempo)), ticks = player.between.filter { $0 > own.start && $0 < own.end }
        let places = Set(ticks.map { let part = (($0 - own.start) / own.tick - Double(own.piece.upbeat)) / 480; return Int((100 * (part - part.rounded(.down))).rounded()) })
        expect("\(tempo), \(isEven ? "even" : "swung"): \(percent(own)) %, \(told) even and not swung, share \(share), ticks between the beats at \(places.sorted()) %, \(own.reasons.filter { !$0.words.contains(Passage.Slip.even.words) }.prefix(4).map { "\($0.note.map { "\(own.piece.notes[$0])" } ?? "") \($0.words)" })",
               (isEven && tempo <= 100 ? told > 0 && percent(own) < 100 : told == 0 && percent(own) == 100) && places == (tempo == 10 ? Set((1..<12).map { Int((100 * Double($0) / 12).rounded()) }) : tempo == 30 ? [33, 67] : tempo == 50 ? [67] : []))
        reader.stop()
    }
}

/// Faults that were reported, played once more: the log alone has to say what went in, what was found and why it ended so.
@MainActor func logged() {
    func lines(_ run: () -> Void) -> [String] {
        (Log.on, Log.lines) = (true, []); defer { Log.on = false }
        run()
        return Log.lines.map { String($0.drop { $0 != " " }.dropFirst()) }
    }
    func says(_ name: String, _ all: [String], _ parts: String...) {
        let found = parts.map { part in all.first { $0.contains(part) } }
        expect("\(name): \(found.map { $0.map { String($0.prefix(420)) } ?? "nothing" }.joined(separator: " | "))", found.allSatisfy { $0 != nil })
    }
    func played(_ music: Sheet, _ settings: Settings = Settings(), isFree: Bool = false, _ change: @escaping (Hit) -> [Hit]) -> [String] {
        Clock.now = 2000
        let work = piece(music), (reader, _, _, hand) = session(.passages, settings)
        return lines {
            reader.start(settings, waiting: false, part: .init(id: work.id, bars: 0..<music.bars.count, tempo: 60, isFree: isFree))
            hand.change = { _, _, _, hit in change(hit) }
            hand.go(isFree ? 2030 : reader.passages[0].end + 1.5)
            reader.stop()
        }
    }
    let line = sheet([(0, "C4:4 D4:4 E4:4 F4:8 G4:8 | A4:2 r:2")])

    let short = played(line) { hit in [Hit(key: hit.key, on: hit.key == 62 ? hit.on + 0.05 : hit.on, off: hit.key == 62 ? hit.on + 0.45 : hit.off)] }
    says("a quarter held for an eighth", short, "ms at 480 staff 0, green, 100 ms allowed", "released 62 after 400 of 1000 ms", "too short 62 at 480 staff 0: the key came up after 400 ms", "yellow at 480 staff 0: D short")
    let wrong = played(line) { hit in hit.key == 64 ? [Hit(key: 66, on: hit.on, off: hit.off)] : hit.key == 69 ? [] : [hit] }
    says("a wrong key and one left out", wrong, "wrong 66 at 960; the nearest open note is 64 at 960 staff 0", "missed 69 at 1920 staff 0, waited", "red at 960 staff 0: F♯ played instead of E", "red at 1920 staff 0: A missed", "2 wrong")
    let rest = played(line) { hit in [hit.key == 69 ? Hit(key: 69, on: hit.on, off: hit.off + 1.5) : hit] }
    says("a key held into a rest", rest, "rest not kept at 2880 staff 0: [69] still down")
    let free = played(line, isFree: true) { [$0] }
    says("in free tempo", free, "hit 60 at 0 staff 0, no beat", "judged")

    // Rhythm: the tempo falls, as its rounds are not clean.
    Clock.now = 2000; Speeds.shared = Speeds(isKept: false)
    var settings = Settings(); settings.autoRhythm = true
    var (reader, player, statistics, hand) = session(.rhythm, settings)
    let fall = lines {
        reader.start(settings, waiting: false)
        hand.change = { number, tick, _, hit in [Hit(key: hit.key, on: hit.on + (tick == 0 ? 0.3 : 0), off: hit.off)] }
        hand.go(Clock.now + 90)
        reader.stop()
    }
    says("a tempo that falls", fall, "climb ", " mistake: ", "red of", ", the last was", "beats counted before", "ready in")

    // A check-up: a pause just after an exercise judges it.
    UserDefaults.standard.register(defaults: ["checkUp": true]); defer { UserDefaults.standard.register(defaults: ["checkUp": false]) }
    Clock.now = 2000; settings = Settings(); settings.autoTechnique = true
    (reader, player, statistics, hand) = session(.technique, settings)
    let check = lines {
        reader.start(settings, waiting: false)
        hand.go(2400) { reader.isWaiting && reader.answered == reader.playing && Clock.now > reader.passages[reader.playing].end + 0.01 }
        reader.pause()
        reader.resume()
        hand.go(Clock.now + 20)
        reader.stop()
    }
    says("a pause in a check-up", check, "check-up asks ", "judged now, as it was over before the pause", "paused; next", "notes a minute, ")

    // A tone of the chord once more is no mistake, and the log says that it was one.
    Clock.now = 2000; settings = Settings(); settings.autoHarmony = false
    (reader, player, statistics, hand) = session(.harmony, settings)
    let more = lines {
        reader.start(settings, waiting: false)
        hand.change = { number, tick, _, hit in tick == 0 ? [hit, Hit(key: hit.key + 24, on: hit.on + 0.4, off: hit.off)] : [hit] }
        hand.go(Clock.now + 12)
        reader.stop()
    }
    says("a key that is left without a mark", more, "a tone of the chord in another octave")

    // Questions: what stands on the page, a key at the wrong moment, one that nobody hears of.
    RunLoop.main.add(Port(), forMode: .default)
    UserDefaults.standard.register(defaults: ["checkUp": false])
    settings = Settings(); (settings.autoTheory, settings.firstWait, settings.theory.showNew) = (true, 0.05, true)
    (reader, player, statistics, hand) = session(.theory, settings)
    let asker = Asker(player, statistics, reader.course)
    let tonic = lines {
        asker.enter(); asker.start(settings)
        asker.key(60, true); asker.key(60, false)
        wait(8) { asker.phase == .answering }
        asker.stop()
    }
    says("a question that gives its answer away", tonic, "next ", "on the page: ", "the answer, as it is new; the answer is ")
    says("a key while no answer is awaited", tonic, "no effect 60: theory is playing")

    // The same one again: which rule named it.
    let course = Course(.notes, Settings(), home())
    let again = lines { for _ in 0..<12 { let item = course.next(); course.answer([Int(item) ?? 60], [Int(item) ?? 60], seconds: 1.5) } }
    says("what comes next", again, "being learned have their turn", "answer after 1.5 s")

    // A block that was open, of a training that is off today.
    UserDefaults.standard.set(Data(#"{"day":"2026-01-01","subject":"rhythm","isFree":false,"isCheckUp":false,"seconds":120}"#.utf8), forKey: "openBlock")
    let open = lines { Practice([.notes: course], statistics, Settings()).start() }
    says("a block that does not go on", open, "the block that was open does not go on")
    UserDefaults.standard.removeObject(forKey: "openBlock")

    // What cannot be written leaves the old value.
    Kept.set(["a": 1.5], "check")
    let kept = lines { Kept.set(["a": Double.nan], "check") }, old = Kept.defaults([String: Double].self, "check")
    says("a value that cannot be written", kept, "ERROR check not written, the old value stays")
    expect("the old value stays: \(old ?? [:])", old == ["a": 1.5])
    var first = Settings(); first.tempo = 77; first.save()
    first.tempo = 78; first.rightColor = [.nan, 0, 0]
    let lost = lines { first.save() }
    says("settings that cannot be written", lost, "ERROR settings not written, the old value stays")
    expect("the settings of before stay: \(Kept.defaults(Settings.self, "settings")?.tempo ?? 0)", Kept.defaults(Settings.self, "settings")?.tempo == 77)
    ["check", "settings"].forEach { UserDefaults.standard.removeObject(forKey: $0) }
}

/// Playing with others: the next piece at once, and in the pause the one that is just over once more. Nobody is at the keys.
@MainActor func onceMore() {
    var settings = Settings()
    (settings.autoOthers, settings.others.step, settings.others.bars, settings.others.share) = (false, .strict, 4, 120)
    let (reader, player, statistics, _) = session(.others, settings), trainer = Duettist(player, statistics, reader.course)
    trainer.start(settings, waiting: true)
    guard let first = trainer.exercise else { return expect("music to play with others, beside the check", false) }
    trainer.next()
    let second = trainer.exercise
    expect("“Next” before the first note: \(first.mark), then \(second?.mark ?? "none")", trainer.phase == .playing && second != nil && second!.mark != first.mark)
    trainer.again()
    expect("“Once more” while it is played begins it again", trainer.phase == .playing && trainer.exercise?.mark == second?.mark)
    wait(90) { trainer.phase != .playing }
    let third = trainer.exercise
    expect("in the pause another one is there: \(third?.mark ?? "none")", trainer.phase == .said && third?.mark != second?.mark)
    trainer.again()
    expect("“Once more” in the pause brings back the last one", trainer.phase == .playing && trainer.exercise?.mark == second?.mark)
    trainer.stop()
    trainer.again()
    expect("neither of them after the end", trainer.phase == .stopped && !trainer.isOpen)
}

/// Leaving notes out as it is set: the keys, the music and the hand; heard first, without a beat, in another key than written; and what comes after a stop.
@MainActor func leavingOut() {
    let library = Library.shared
    func set(_ step: SpareStep, _ low: Int, _ high: Int, _ change: (inout Sparing) -> Void = { _ in }) -> Settings {
        var settings = Settings(); (settings.autoSpare, settings.spare.step, settings.spare.levelLow, settings.spare.levelHigh) = (false, step, low, high); change(&settings.spare)
        return settings
    }
    func pages(_ settings: Settings, _ count: Int = 24) -> [Passage] {
        Clock.now = 2000
        let (reader, _, _, _) = session(.spare, settings); reader.start(settings, waiting: false)
        defer { reader.stop() }
        while reader.passages.count < count, reader.more() {}
        return reader.passages
    }
    let styles = Dictionary(library.extracts.indices.map { (library.id($0), library.work($0).style) }) { first, _ in first }
    func style(of page: Passage) -> String { styles[String(page.id.drop { $0 != ":" }.dropFirst())] ?? "" }

    // The key.
    let two: Set<MusicKey> = [MusicKey(rawValue: 9), MusicKey(rawValue: 17)]
    for isAutomatic in [true, false] {
        var some = set(.tune, 30, 60) { $0.keys = two }, every = set(.tune, 30, 60)
        (some.autoSpare, every.autoSpare) = (isAutomatic, isAutomatic)
        let own = Set(pages(some).map(\.piece.key)), all = Set(pages(every, 60).map(\.piece.key))
        expect("\(isAutomatic ? "automatic" : "chosen"), two keys chosen: \(own.map(\.name).sorted()); all chosen: \(all.count) of 30", own == two && all.count > 15)
    }

    // What to read, and with which hand.
    let style = "Baroque", places = Set(library.works.filter { $0.style == style }.map(\.place))
    for isAutomatic in [true, false] {
        var some = set(.tune, 30, 60) { $0.reading.chosen = places }; some.autoSpare = isAutomatic
        let own = pages(some).map(style(of:))
        expect("\(isAutomatic ? "automatic" : "chosen"), \(style) alone: \(Set(own)) on \(own.count) pages", own.count >= 24 && Set(own) == [style])
    }
    let four = pages(set(.choir, 30, 60) { $0.reading.chosen = Set(library.works.filter { $0.style == "Ragtime" }.map(\.place)) }, 6)
    expect("Ragtime alone has nothing for a choir: \(four.count) pages of \(Set(four.map(style(of:))).sorted())", four.count >= 6 && !four.contains { style(of: $0) == "Ragtime" })
    let hands: [(SpareStep, Int, Int?)] = [(.chord, 0, 0), (.chord, 1, 1), (.choir, 1, 1), (.strong, 0, nil)]
    for (step, hand, staff) in hands {
        let own = pages(set(step, 40, 60) { $0.options.hands = hand }, 8)
        expect("\(step.name), \(hand == 0 ? "right" : "left") hand: \(own.count) pages, played \(staff == nil ? "as they are, the bass alone is of the left" : "with it alone")",
               own.count >= 8 && own.allSatisfy { page in page.hand == staff && !page.played.isEmpty && page.played.allSatisfy { staff == nil || $0[2] == staff } })
    }

    // Played in time and without a beat, after it was heard or not, on one line or on four, as written or in another key.
    for step in [SpareStep.strong, .chord, .own, .singer, .stage] { for listens in [false, true] { for isFree in [false, true] { for transposes in [false, true] {
        Clock.now = 2000
        let settings = set(step, 45, 65) { ($0.listens, $0.isFree, $0.options.transposes) = (listens, isFree, transposes) }
        let (reader, _, _, hand) = session(.spare, settings)
        hand.step = 0.01
        reader.start(settings, waiting: false)
        var odd: [String] = [], reports: [String] = []
        hand.go(Clock.now + 4000) {
            if let own = reader.report, reports.last != own { reports.append(own) }
            return reader.answered >= 12 || reader.phase != .playing
        }
        let done = Array(reader.passages.prefix(reader.answered)), own = done.filter { $0.tapping == nil }, heard = done.filter { $0.tapping?.isHeard == true }
        if reader.answered < 12 { odd.append("only \(reader.answered) lines, \(reader.phase)") }
        if heard.isEmpty == listens || listens && !zip(heard, own).allSatisfy({ $0.id == $1.id && $0.shift == $1.shift && $0.piece.key == $1.piece.key }) { odd.append("not heard first") }
        if own.contains(where: { $0.isFree != isFree }) { odd.append("free tempo is not as set") }
        if own.contains(where: { ($0.shift != 0) != transposes }) { odd.append("not transposed as set") }
        // The lines of a page keep their distance and follow without a wait.
        for (last, next) in zip(done, done.dropFirst()) where next.follows && (last.shift != next.shift || !isFree && abs(next.start - last.end) > 0.001) { odd.append("a page falls apart") }
        let bad = own.filter { $0.spared!.points < 0.95 * Double($0.spared!.count) || $0.spared!.wrong > 0 }
        if !bad.isEmpty { odd.append("\(bad.count) not right: \(bad.prefix(3).map { "\($0.id) \($0.spared!.words)" })") }
        if own.contains(where: { isFree ? !$0.spared!.beats.isEmpty : $0.spared!.isStopped }) { odd.append("the beat") }
        if reports.isEmpty || reports.contains(where: { $0.hasPrefix("Good page") == isFree }) { odd.append("said: \(reports.prefix(2))") }
        expect("\(step.name)\(listens ? ", heard first" : "")\(isFree ? ", no beat" : "")\(transposes ? ", in another key" : ""): \(own.count) lines\(odd.isEmpty ? ", \(reports.last ?? "")" : " \(odd)")", odd.isEmpty)
        reader.stop()
    } } } }

    // Without a beat what counts alone is enough, in any octave but the tune; what is grey costs nothing, and a wrong key is one.
    for (change, name) in ["only what counts, the bass an octave lower", "every grey note too", "a wrong key each time"].enumerated() {
        Clock.now = 2000
        let settings = set(.chord, 45, 55) { $0.isFree = true }, (reader, _, _, _) = session(.spare, settings)
        reader.start(settings, waiting: false)
        var odd: [String] = [], more = 0
        for _ in 0..<6 {
            let own = reader.passages[reader.playing], notes = own.piece.notes, spare = own.spare!
            let struck = notes.indices.filter { notes[$0].key > 0 && notes[$0].end > notes[$0].start && notes[$0].touch != .grace && (change == 1 || spare.counts($0)) }.sorted { (notes[$0].start, notes[$0].key) < (notes[$1].start, notes[$1].key) }
            let ticks = Set(notes.indices.filter(spare.counts).map { notes[$0].start }).sorted()
            var pressed: Set<String> = [], count = 0
            for note in struck where pressed.insert("\(notes[note].start) \(notes[note].key)").inserted {
                Clock.now += 0.1; reader.advance(to: Clock.now)
                guard reader.passages[reader.playing] === own, own.waiting != nil else { break }
                let key = notes[note].key
                if change == 2, count < 3, let off = (1..<12).first(where: { step in
                    [ticks.last { $0 < notes[note].start } ?? 0, notes[note].start].allSatisfy { !spare.isThere(key + step, at: Double($0)) } && !notes.contains { $0.key > 0 && ($0.key - key - step) % 12 == 0 }
                }) {
                    reader.key(key + off, true, Clock.now); reader.key(key + off, false, Clock.now); count += 1
                }
                let low = change == 0 && spare.parts[note] == .bass && key > 33 ? key - 12 : key
                reader.key(low, true, Clock.now); reader.key(low, false, Clock.now)
            }
            let result = own.spared!
            if own.waiting != nil { odd.append("it waits at \(own.waiting!)") }
            if result.share < 1 { odd.append(result.words) }
            if result.wrong != count { odd.append("\(result.wrong) wrong for \(count)") }
            more += result.more
            let number = reader.playing
            for _ in 0..<400 where reader.playing == number { Clock.now += 0.01; reader.advance(to: Clock.now) }
            if reader.playing == number { odd.append("it does not go on"); break }
        }
        if (more > 0) != (change == 1) { odd.append("\(more) more") }
        expect("no beat, \(name): six pages, \(more) grey notes played\(odd.isEmpty ? "" : " \(odd.prefix(4))")", odd.isEmpty)
        reader.stop()
    }

    // Without a beat no page counts for its step, and in a check-up there is one.
    var free = Settings(); free.spare.isFree = true
    Clock.now = 2000
    let (reader, _, _, hand) = session(.spare, free); hand.step = 0.01; reader.start(free, waiting: false)
    let item = reader.passages[0].item!
    hand.go(Clock.now + 2000) { reader.answered >= 6 }
    expect("automatic, no beat: \(reader.answered) pages of \(item), none counts, \(reader.course.seen.count) seen", reader.answered >= 6 && !reader.course[item].shown && reader.course.seen.count >= 6)
    reader.stop()
    UserDefaults.standard.register(defaults: ["checkUp": true])
    let (placing, _, _, _) = session(.spare, free); placing.start(free, waiting: false)
    expect("the check-up keeps its beat", placing.course.isPlacing && placing.passages.allSatisfy { !$0.isFree })
    placing.stop()
    UserDefaults.standard.register(defaults: ["checkUp": false])

    // The options: what the app plays of the other hand, any key, bars that disappear, signs that are told and counted.
    Clock.now = 2000
    var options = set(.chord, 45, 55) { ($0.options.hands, $0.options.accompanied, $0.options.hidesPlayed, $0.options.dynamics, $0.options.shaded, $0.options.look) = (0, true, true, .shown, 100, 5) }
    let (with, _, _, other) = session(.spare, options); other.step = 0.01; with.start(options, waiting: false)
    var hidden = 0, said = ""
    let looked = with.passages[0].start - Clock.now
    other.go(Clock.now + 600) { hidden = max(hidden, with.hidden); if let own = with.report { said = own }; return with.answered >= 3 }
    expect("the right hand alone: \(with.passages[0].plays ?? "-"), \(hidden > 0 ? "bars disappear" : "nothing disappears"), \(Int(looked)) s to look, \(said)",
           with.passages[0].plays == "The app plays the left hand" && hidden > 0 && looked > 5 && said.contains(" · ") && with.passages[0].piece.hasLevels)
    with.stop()
    options.spare.options = Sparing().options
    options.spare.options.rhythmOnly = true
    Clock.now = 2000
    let (loose, _, _, one) = session(.spare, options); one.step = 0.01; var struck: Set<String> = []
    // One key for all that begins together.
    one.change = { number, tick, _, hit in struck.insert("\(number) \(tick)").inserted ? [Hit(key: 60, on: hit.on, off: hit.off)] : [] }
    loose.start(options, waiting: false); one.go(Clock.now + 600) { loose.answered >= 3 }
    expect("any key counts: \(loose.passages.prefix(3).map { $0.spared!.words })", loose.answered >= 3 && loose.passages.prefix(3).allSatisfy { $0.spared!.share > 0.95 && $0.spared!.wrong == 0 })
    loose.stop()

    // After a stop: an easier page with the strong beats, or the same step.
    for easier in [true, false] {
        Clock.now = 2000
        var settings = Settings(); settings.spare.easier = easier
        let (reader, _, _, hand) = session(.spare, settings), course = reader.course
        // The first two steps are known.
        for item in ["first", "strong"] { for _ in 0..<6 { course.played(spare: item, ids: [UUID().uuidString], .init(beats: Array(repeating: true, count: 8), points: 20, count: 20, keys: 20), isLow: false) } }
        hand.step = 0.01
        hand.change = { number, _, _, hit in number == 0 ? hit.on < reader.passages[0].start + 0.5 ? [hit] : [] : [hit] }
        settings.leastPlayed = 1
        reader.start(settings, waiting: false)
        let first = reader.passages[0].item!, level = course.pageLevel(SpareStep(rawValue: first)!)
        hand.go(Clock.now + 900) { reader.answered >= 1 }
        let now = course.pageLevel(SpareStep(rawValue: first)!)
        hand.go(Clock.now + 900) { reader.pages.values.contains(where: \.isLow) || reader.answered >= 8 }
        let low = reader.pages.values.contains(where: \.isLow)
        expect("\(easier ? "easier" : "the same") after a stop in \(first): \(reader.passages[0].spared!.isStopped ? "stopped" : "not stopped"), level \(level) to \(now), \(low ? "a page of strong beats" : "no page of strong beats alone")",
               SpareStep(rawValue: first)!.hasTune && reader.passages[0].spared!.isStopped && low == easier && (easier ? level - now > 0.7 : level - now < 0.3))
        reader.stop()
    }
}

/// An exercise that is left alone is left out of the percentage and of the statistics, in the middle and as the last one before the page is left; what was
/// played of the others counts as before.
@MainActor func leftAlone() {
    for (name, subject, own) in [("sight reading", Subject.keys, false), ("sight reading with the player's own verdict", .keys, true), ("rhythm", .rhythm, false), ("technique", .technique, false)] {
        Clock.now = 1000
        var settings = Settings(); (settings.autoKeys, settings.autoRhythm, settings.autoTechnique, settings.verdictEverywhere) = (false, false, false, own)
        let (reader, _, statistics, hand) = session(subject, settings)
        // The second and the fourth are left alone; in the third the first key is wrong, which is no mistake in Rhythm.
        hand.change = { number, tick, _, hit in
            var hit = hit
            if number == 2, tick == 0 { hit.key += 1 }
            return number % 2 == 1 ? [] : [hit]
        }
        reader.start(settings, waiting: false)
        for _ in 0..<40 where reader.answered < 4 {
            hand.go(Clock.now + 60) { reader.answered >= 4 || reader.verdict.isOpen }
            if reader.verdict.isOpen { reader.verdict.act(.right); reader.verdict.act(.confirm) }
        }
        reader.stop()
        let scores = [0, 2].map { reader.passages[$0].score }, points = scores[0].points + scores[1].points, count = scores[0].count + scores[1].count
        let all = statistics.allTime(subject).values.reduce((points: 0.0, count: 0)) { ($0.points + $1.points, $0.count + $1.count) }
        expect("\(name), two of four left alone: \(reader.accuracy.map { "\(Int(($0 * 100).rounded())) %" } ?? "-") at the top, \(Int(all.points)) of \(all.count) in the statistics, \(Int(points)) of \(count) in the two that were played",
               reader.answered == 4 && count > 0 && all.count == count && abs(all.points - points) < 0.01 && abs((reader.accuracy ?? 0) - points / Double(count)) < 0.001)
    }
}

/// What can be set freely where questions are asked: every question can be skipped; whole tunes begin with any step and stay in no key that is not chosen; the key in which something is heard and
/// how far it moves; the way after a mistake; rows with several notes at once by hand; and every chord that is ticked.
@MainActor func choices() {
    var settings = Settings(); (settings.firstWait, settings.duration, settings.spacing, settings.chordSpacing) = (0.02, 0.02, 0.05, 0.05)
    for subject in [Subject.notes, .byEar, .shift, .theory] { (settings[quiz: subject].spacing, settings[quiz: subject].tempo) = (0.05, 240) }
    func trainer(_ subject: Subject, _ settings: Settings, in folder: URL? = nil) -> (own: Asker, player: Player, statistics: Statistics) {
        let (reader, player, statistics, _) = session(subject, settings, in: folder), own = Asker(player, statistics, reader.course)
        own.course.settled([]); own.enter(); own.start(settings)
        return (own, player, statistics)
    }
    func counted(_ statistics: Statistics, _ subject: Subject) -> Int { statistics.allTime(subject).values.reduce(0) { $0 + $1.count } }

    // Every question can be skipped, by hand and in the automatic mode: its answer stands there, it is one miss, and another one comes.
    for (name, subject, isNotes) in [("single notes", Subject.notes, true), ("notes and chords by ear", .notes, false), ("playing by ear", .byEar, false), ("transposing by ear", .shift, false), ("theory", .theory, false), ("chord notation", .chords, false)] {
        for isAutomatic in [false, true] {
            var settings = settings; (settings[autoQuiz: subject], settings.asksNotes) = (isAutomatic, isNotes)
            let (own, _, statistics) = trainer(subject, settings)
            if own.course.isPlacing { expect("\(name): no check-up", false) }
            var odd: [String] = [], misses = 0
            for number in 0..<6 {
                wait(30) { own.phase == .answering }
                guard own.phase == .answering, let question = own.question else { odd.append("question \(number): \(own.phase)"); break }
                // A question that was begun can be skipped, too, and one that is new is met with it.
                if number % 2 == 1, let first = question.answer.first?.first, question.want == nil { own.key(first.key, true); own.key(first.key, false); wait(0.4) }
                guard own.phase == .answering, own.question?.item == question.item else { continue }
                let before = own.score, isFirst = own.isNew || own.isMet
                own.pass()
                misses += own.score.answers - before.answers
                if own.phase != .shown || own.done != question.answer.count || own.score.right != before.right { odd.append("\(question.item): \(own.phase), \(own.done) of \(question.answer.count), \(own.score.right) right") }
                if own.score.answers != before.answers + (isFirst || own.helps ? 0 : 1) { odd.append("\(question.item): counted \(own.score.answers - before.answers)") }
                if isFirst, own.course.isNew(question.item) { odd.append("\(question.item): still new") }
                wait(30) { own.phase != .shown }
            }
            if misses == 0, !isAutomatic || subject == .byEar { odd.append("no miss counted") }
            if own.score.answers > 0, counted(statistics, subject) == 0 { odd.append("nothing in the statistics") }
            own.stop()
            expect("\(name), \(isAutomatic ? "automatic" : "by hand"): skipped, \(misses) misses\(odd.isEmpty ? "" : ": \(odd)")", odd.isEmpty)
        }
    }
    for isAutomatic in [false, true] {
        var settings = settings; (settings.autoFinding, settings.finding.showNew, settings.finding.spacing, settings.finding.fix) = (isAutomatic, false, 0.05, 0)
        let (reader, player, statistics, _) = session(.mistakes, settings), finder = Finder(player, statistics, reader.course)
        finder.course.settled([]); finder.enter(); finder.start(settings)
        wait(30) { finder.phase == .asking && finder.question != nil }
        let first = finder.question?.id
        finder.pass()
        let isShown = finder.phase == .shown && finder.isCorrect == false && finder.score.answers == 1 && finder.score.right == 0
        wait(60) { finder.phase == .asking && finder.question?.id != first }
        expect("finding mistakes, \(isAutomatic ? "automatic" : "by hand"): skipped, \(finder.score.answers) miss", first != nil && isShown && counted(statistics, .mistakes) == 1 && finder.phase == .asking)
        finder.stop()
    }

    // A whole tune begins with the step that is chosen, goes on from there, and leaves where it was built up to as it was.
    for (subject, kind) in [(Subject.byEar, Quiz.Kind.whole), (.byEar, .roots), (.shift, .memory), (.shift, .bassed)] {
        guard let item = settings[quiz: subject].all.first(where: { Quiz.kind($0) == kind }) else { expect("\(kind) is there", false); continue }
        var odd: [String] = []
        for begin in Quiz.Begin.allCases where begin != .listen || kind != .roots {
            var settings = settings; settings[autoQuiz: subject] = false
            (settings[quiz: subject].kinds, settings[quiz: subject].chosen, settings[quiz: subject].begins) = ([kind], [item], [kind.rawValue: begin])
            let folder = home(), key = MusicKey(rawValue: (Shift.tune(item)?.minor == true ? 22 : 7) + (Shift.song(item)?.sharps == 1 ? 3 : 1))
            let (reader, _, _, _) = session(subject, settings, in: folder)
            reader.course.walk(item, .init(key: key.rawValue, step: 2)); reader.course.flush()
            let (own, _, _) = trainer(subject, settings, in: folder)
            wait(30) { own.question?.part != nil }
            guard let part = own.question?.part else { odd.append("\(begin.rawValue): nothing asked"); own.stop(); continue }
            let isAll = part.phrases.count == part.count
            let fits = switch begin { case .left: part.form != .listen; case .listen: part.form == .listen; case .phrase: part.form != .listen && part.phrases == 0..<1; case .more: part.form == .free && part.phrases.count > 1; case .all: part.form == .free && isAll }
            if !fits { odd.append("\(begin.rawValue): \(part.form) \(part.phrases) of \(part.count)") }
            own.pass()
            if !isAll { wait(30) { own.phase != .shown && own.question?.part.map { $0.phrases != part.phrases || $0.form != part.form } != false } }
            if !isAll, own.question?.part.map({ $0.phrases == part.phrases && $0.form == part.form }) != false { odd.append("\(begin.rawValue): it does not go on") }
            if own.course.walk(item) != Course.Walk(key: key.rawValue, step: begin == .left ? 3 : 2) { odd.append("\(begin.rawValue): kept at \(own.course.walk(item).map { "\($0)" } ?? "nothing")") }
            own.stop()
        }
        expect("\(kind.title): begins with any step\(odd.isEmpty ? "" : ": \(odd)")", odd.isEmpty)
    }

    // The key in which a tune was begun goes once it is not among the chosen ones, and stays as long as it is.
    for (subject, kind) in [(Subject.byEar, Quiz.Kind.whole), (.byEar, .backed), (.shift, .memory)] {
        guard let item = settings[quiz: subject].all.first(where: { Quiz.kind($0) == kind }) else { expect("\(kind) is there", false); continue }
        // A tune is not played in the key in which it is heard.
        let first = Shift.tune(item)?.minor == true ? 15 : 0, all = MusicKey.major.union(MusicKey.minor), song = MusicKey(rawValue: first + 7 + (Shift.song(item)?.sharps ?? 0))
        let others = (first..<first + 15).filter { !Shift.isSame(MusicKey(rawValue: $0), song) }
        var settings = settings, odd: [String] = []; settings[autoQuiz: subject] = false
        (settings[quiz: subject].kinds, settings[quiz: subject].chosen) = ([kind], [item])
        let (own, _, _) = trainer(subject, settings)
        for (name, keys) in [("two keys", [others[9], others[4]]), ("one key", [others[5]]), ("all keys", all.map(\.rawValue)), ("another one", [others[8]])] {
            let before = own.question?.key
            settings[quiz: subject].keys = Set(keys.map(MusicKey.init))
            own.start(settings)
            wait(30) { own.question?.part != nil }
            guard let key = own.question?.key else { odd.append("\(name): nothing asked"); continue }
            if !settings[quiz: subject].keys.contains(key) { odd.append("\(name): \(key.name)") }
            if name == "all keys", key != before { odd.append("\(name): \(before?.name ?? "-") went to \(key.name)") }
        }
        own.stop()
        expect("\(kind.title): the chosen keys\(odd.isEmpty ? "" : ": \(odd)")", odd.isEmpty)
    }

    // The first note stands there, or not.
    for (subject, start) in [(Subject.notes, "interval"), (.byEar, "melody"), (.shift, "phrase"), (.shift, "row")] {
        for isGiven in [true, false] {
            var settings = settings; (settings[autoQuiz: subject], settings.asksNotes, settings[quiz: subject].given) = (false, false, isGiven)
            (settings[quiz: subject].kinds, settings[quiz: subject].chosen) = ([Quiz.kind(start + ":")!], [])
            let (own, _, _) = trainer(subject, settings)
            wait(30) { own.phase == .answering }
            expect("\(start): the first note \(isGiven ? "stands there" : "is not shown")", own.question.map { $0.given.joined().isEmpty != isGiven } == true)
            own.stop()
        }
    }

    // Transposing by ear: heard in the chosen keys, so many half steps away, of every kind and in both modes.
    var wrong: [String] = [], pairs = 0
    for isAutomatic in [false, true] {
        for kind in Quiz.Kind.all(in: .shift) {
            guard let item = Shift.items.first(where: { Quiz.kind($0) == kind }) else { wrong.append("\(kind) is not there"); continue }
            let isMinor = kind == .row ? Progression.named[Quiz.rest(item)]?.isMinor == true : Shift.tune(item)?.minor == true, first = isMinor ? 15 : 0
            for far in [[], [1], [2], [3], [4], [5], [6], [2, 5]] as [Set<Int>] {
                for heard in [[], [first + 7], [first + 8, first + 3]] as [[Int]] {
                    for keys in [Set(0..<30), [first + 7], [first + 7, first + 9]] as [Set<Int>] {
                        var settings = settings; (settings.autoShift, settings.shifted.limited, settings.shifted.far, settings.shifted.heardKeys, settings.shifted.keys) = (isAutomatic, true, far, Set(heard.map(MusicKey.init)), Set(keys.map(MusicKey.init)))
                        let course = Course(.shift, settings, home()), open = settings.shifted.keys(for: item, all: false)
                        var deck = KeyDeck()
                        for _ in 0..<4 {
                            guard let (key, from) = course.keys(shifted: item, among: open, &deck, isAutomatic: isAutomatic) else { wrong.append("\(item): no keys"); break }
                            pairs += 1
                            let isFar = far.isEmpty || far.contains(abs(Shift.distance(from, key))), name = "\(kind) heard \(from.name), played \(key.name), far \(far.sorted()), heard \(heard), keys \(keys.count)"
                            if Shift.isSame(from, key) { wrong.append("\(name): the same key") }
                            // With one key for both nothing fits: then it goes on as without a choice.
                            let couples = Shift.pairs(heard.map(MusicKey.init), open, far), isPossible = heard.isEmpty || !couples.isEmpty, hasHeard = heard.isEmpty || !Shift.pairs(heard.map(MusicKey.init), open, []).isEmpty
                            if isPossible, !isFar { wrong.append("\(name): the distance") }
                            if !heard.isEmpty, hasHeard, !heard.contains(from.rawValue) { wrong.append("\(name): the key in which it is heard") }
                            if hasHeard, !(far.isEmpty && heard.isEmpty), !open.contains(key) { wrong.append("\(name): the key in which it is played") }
                        }
                    }
                }
            }
        }
    }
    expect("transposing by ear: \(pairs) pairs of keys as they are chosen\(wrong.isEmpty ? "" : ": \(wrong.count) not, \(wrong.prefix(6))")", wrong.isEmpty && pairs > 1000)

    // After a mistake: first where it was heard, or in the new key at once.
    for goesBack in [true, false] {
        var settings = settings, odd: [String] = []; (settings.autoShift, settings.shifted.goesBack, settings.shifted.kinds, settings.shifted.chosen) = (false, goesBack, [.phrase], ["phrase:3"])
        let (own, player, _) = trainer(.shift, settings)
        wait(30) { own.phase == .answering }
        if let question = own.question {
            let sounds = player.performed.count
            own.key(question.answer[0][0].key + 1, true); own.key(question.answer[0][0].key + 1, false)
            wait(12) { player.performed.count > sounds }
            if (own.question?.isAgain == true) != goesBack || (own.question?.key == question.key) == goesBack { odd.append("asked in \(own.question?.key.name ?? "-") after \(question.key.name)") }
            if !goesBack {
                for note in question.notes { own.key(note, true); wait(0.01); own.key(note, false) }
                wait(2) { own.phase == .shown }
                if own.phase != .shown || own.score.answers != 1 || own.score.right != 0 { odd.append("\(own.phase), \(own.score.right) of \(own.score.answers)") }
            }
        } else { odd.append("nothing asked") }
        own.stop()
        expect("transposing by ear, after a mistake \(goesBack ? "first where it was heard" : "in the new key at once")\(odd.isEmpty ? "" : ": \(odd)")", odd.isEmpty)
    }

    // Rows with several notes at once by hand, from one moment to many, as far as the range has room.
    EarMusic.shared.prepare(pieces: true)
    wait(20) { EarMusic.shared.library != nil }
    for (low, high) in [(60, 71), (48, 71), (36, 84), (21, 108)] {
        for kind in ["p", "m", "b", "r"] {
            var lacks: [String] = [], found: Set<String> = [], longest = 0.0
            for count in kind == "r" ? [1, 2, 3, 4, 6, 8] : [1, 2, 3, 4, 5, 6, 8, 12, 20] {
                var settings = settings; (settings.autoNotes, settings.low, settings.high, settings.rowKinds, settings.count, settings.rowBars) = (false, low, high, [kind], count, count)
                let course = Course(.notes, settings, home())
                var made = 0
                for _ in 0..<10 {
                    let began = Date.now, row = course.row(after: [])
                    longest = max(longest, Date.now.timeIntervalSince(began))
                    if row.item.hasPrefix(kind) { made += 1; found.insert(row.item) }
                    if !row.notes.allSatisfy(settings.notes.contains) { lacks.append("\(count): notes out of the range") }
                    if kind != "r", row.item.hasPrefix(kind), row.moments.count != count { lacks.append("\(count): \(row.moments.count) moments") }
                    if !row.item.hasPrefix(kind), row.moments.count != count { lacks.append("\(count): not even a row") }
                }
                if made < 10 { lacks.append("\(count): \(made) of 10") }
            }
            let isWide = high - low >= (kind == "r" ? 48 : kind == "b" ? 23 : 11)
            print("     rows by hand, \(EarRow.together[kind]!), \(low) to \(high): \(found.count) kinds, at most \((longest * 1000).rounded()) ms\(lacks.isEmpty ? "" : "; \(lacks)")")
            expect("rows by hand, \(EarRow.together[kind]!), \(low) to \(high)", !isWide || lacks.isEmpty)
        }
    }
    do {
        var settings = settings; (settings.autoNotes, settings.asksNotes, settings.low, settings.high, settings.count, settings.rowKinds) = (false, true, 36, 84, 3, ["x", "p", "m", "b", "r"])
        let (own, _, statistics) = trainer(.notes, settings)
        var kinds: [String: Int] = [:], odd: [String] = []
        for number in 0..<40 {
            wait(20) { own.phase == .answering }
            guard own.phase == .answering, let row = own.question?.row else { odd.append("question \(number): \(own.phase)"); break }
            kinds[row.item.isEmpty ? "x" : String(row.item.prefix(1)), default: 0] += 1
            for moment in row.moments { moment.forEach { own.key($0.key, true) }; wait(0.01); moment.forEach { own.key($0.key, false) } }
            wait(3) { own.phase == .shown }
            if own.phase != .shown || own.score.right != number + 1 { odd.append("\(row.item): \(own.phase), \(own.score.right) of \(own.score.answers)") }
        }
        own.stop()
        expect("rows by hand, all kinds chosen: \(kinds), \(own.score.right) right, \(counted(statistics, .notes)) notes in the statistics\(odd.isEmpty ? "" : ": \(odd.prefix(4))")", odd.isEmpty && kinds.count == 5)
    }

    // Chord notation: every chord that is ticked comes, however rare it is, and the number of frequent ones holds the others.
    for (name, types, roots) in [("the rarest kind", [ChordType.allCases.last!], Set(0..<12)), ("one chord", [ChordType(rawValue: "13♯11")!], [6]), ("all kinds", ChordType.allCases, Set(0..<12))] {
        var settings = settings; (settings.autoChords, settings.autoChosen, settings.autoFrequent, settings.chords, settings.roots) = (true, true, 5, Set(types), roots)
        let path = Course(.chords, settings, home()).path, missing = types.flatMap { type in roots.map { Chord(root: $0, type: type).id } }.filter { !path.contains($0) }
        let odd = path.filter { id in Chord(id: id).map { types.contains($0.type) && roots.contains($0.root) } != true }
        expect("chosen chords, \(name): \(path.count) in the path, \(missing.count) of the ticked ones missing, \(odd.count) others", missing.isEmpty && odd.isEmpty && Set(path).count == path.count)
        settings.autoChosen = false
        expect("chosen chords off: the \(settings.autoFrequent) most frequent", Course(.chords, settings, home()).path.count == 5)
    }
}

MainActor.assumeIsolated {
    settle()
    let all: [(name: String, run: () -> Void)] = [("slips", slips), ("told", told), ("elsewhere", elsewhere), ("pedalled", pedalled), ("marks", marks), ("cursors", cursors), ("saved", saved), ("thirds", thirds), ("pickups", pickups), ("lastNote", lastNote), ("borders", borders), ("swings", swings), ("countOffs", countOffs), ("waits", waits), ("compound", compound), ("ticksBetween", ticksBetween), ("legato", legato), ("evenness", evenness),
                                                  ("library", library), ("pauses", pauses), ("upcoming", upcoming), ("firstTimes", firstTimes), ("newKeys", newKeys), ("firstEnds", firstEnds), ("clocks", clocks), ("questions", questions), ("shifted", shifted), ("solos", solos), ("yours", yours), ("logged", logged), ("transposed", transposed), ("moved", moved), ("leftAlone", leftAlone), ("onceMore", onceMore), ("sequences", sequences), ("choices", choices), ("leavingOut", leavingOut), ("imitated", imitated)]
    // One of them alone, and of the pauses one training: "pauses rhythm".
    for own in all where CommandLine.arguments.count < 2 || own.name == CommandLine.arguments[1] { own.run() }
    print(failed == 0 ? "all checks passed" : "\(failed) checks failed")
}
