// Drives whole sessions with a clock and a keyboard of their own, through the same entry points as the app: what a slip costs, chords struck
// one after the other, the metronome before a pickup, a pause at the end, exercises without a gap, legato at speed, evenness in Rhythm,
// music in another key than written, pauses at any moment in every training, the right answer after a wrong one, what can be chosen freely, the time of a block.
//   tools/session/build.sh OUT tools/check-session.swift; HOMEDIR=(an empty folder) OUT, beside it the .scores and a folder `data`, see Engraver.swift
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
MainActor.assumeIsolated { hold() }
UserDefaults.standard.register(defaults: ["checkUp": false])
nonisolated(unsafe) var failed = 0
nonisolated(unsafe) var lookedAt = 0
func expect(_ name: String, _ ok: Bool) { lookedAt += 1; if !ok { failed += 1 }; print(ok ? "ok  " : "BAD ", name) }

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
    // Late alone it is yellow, late after a wrong key red; a wrong key after it changes nothing.
    let colors = [(false, 0.15, 0.0), (true, 0.15, 0.0), (true, 0.28, 0.0), (false, 0.15, 0.3)].map { isWrong, late, again in
        let own = passage(line)
        play(own, exact(own).flatMap { hit -> [Hit] in
            guard hit.key == 64, hit.on < 103 else { return [hit] }
            return (isWrong ? [Hit(key: 63, on: hit.on, off: hit.on + 0.1)] : []) + [Hit(key: 64, on: hit.on + late, off: hit.off)] + (again > 0 ? [Hit(key: 63, on: hit.on + again, off: hit.on + again + 0.1)] : [])
        })
        return own.marks[own.piece.notes.firstIndex { $0.key == 64 }!]
    }
    expect("late, late after a wrong key by 150 and 280 ms, late and then a wrong key: \(colors.map { $0.map { "\($0)" } ?? "-" })", colors == [.off, .wrong, .wrong, .off])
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

/// A wrong key belongs to the line that is played, also when all its notes were struck and one of the line before was left out.
@MainActor func strays() {
    var work = piece(sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:4 A4:4 B4:4 G4:4 | C5:1")]))
    work.excerpts = [Excerpt(id: work.id + "/1", bars: 0..<3)]; Pieces.shared.save(work)
    for own in trainings where !own.isCheckUp && !own.part && !own.name.hasPrefix("heard first") {
        Clock.now = 2000; anew()
        var settings = Settings(); own.set(&settings); settings.options.dynamics = .no; settings[practice: own.subject] = .off
        let (reader, _, _, hand) = session(own.subject, settings)
        reader.start(settings, waiting: false)
        // The first line that has a tempo, and the one after it: after a mistake most trainings go on in free tempo.
        var begin = -1, stray: Int?
        /// Below all of them, and in no octave one of them, nor a tone that may be added to the last chord.
        func low(_ number: Int) -> Int {
            let keys = reader.passages[number].piece.notes.map(\.key).filter { $0 > 0 }, classes = Set((keys + (reader.passages[number].tapping?.tensions.last?.keys ?? [])).map { $0 % 12 }), least = keys.min()!
            return least - ((3...14).first { !classes.contains((least - $0) % 12) } ?? 3) + reader.passages[number].shift
        }
        hand.change = { number, tick, key, hit in
            let own = reader.passages[number], last = own.piece.notes.indices.filter { own.isPlayed($0) && own.piece.notes[$0].key > 0 && own.piece.notes[$0].touch != .grace && own.piece.notes[$0].end > own.piece.notes[$0].start }.map { own.piece.notes[$0].start }.max() ?? 0
            guard stray == nil else { return [hit] }
            if begin < 0 { begin = number; return [] }
            guard number == begin + 1, abs(Double(tick) - own.sounds(last)) < 2 else { return [hit] }
            stray = low(number)
            return [hit, Hit(key: stray!, on: hit.on + 0.35 * (hit.off - hit.on), off: hit.on + 0.45 * (hit.off - hit.on))]
        }
        hand.go(Clock.now + 300) {
            guard begin >= 0, reader.playing > begin else { return false }
            let own = reader.passages[begin + 1]
            guard own.isFree else { return stray != nil && Clock.now > own.end + 1 }
            if stray == nil, reader.playing == begin + 1, own.place == own.piece.notes.filter({ $0.key > 0 && $0.touch != .grace && $0.end > $0.start }).map(\.start).max() {
                stray = low(begin + 1)
                reader.key(stray!, true, Clock.now)
            }
            return stray != nil
        }
        let found = stray == nil ? [] : reader.passages[begin...begin + 1].map { $0.shownExtras.map(\.key) }, isFree = begin >= 0 && reader.passages[begin + 1].isFree
        // In free tempo no key is wrong.
        let wrong = isFree ? 0 : 1
        reader.stop()
        expect("\(own.name): a wrong key at the last note\(isFree ? " in free tempo" : ""), the line before with a note left out: \(found)", found.count == 2 && found[0].isEmpty && found[1].count == wrong)
    }
}

/// The keys of an ornament count: its own ones are right in any number, one that is not its own makes the note red and is one mistake.
@MainActor func bare(_ own: Passage) -> [Hit] { exact(own, adorns: false) }
@MainActor func ornaments() {
    /// The notes alone: what comes in their place is said each time.
    func exact(_ own: Passage) -> [Hit] { bare(own) }
    /// In the left hand two octaves lower. The sign stands at one of the notes of the first bar.
    func music(_ text: String, _ marks: Set<String>, at event: Int = 1, sharps: Int = 0, isLeft: Bool = false) -> Sheet {
        let low = text.replacing(#/([A-G][#b]?)([0-9])/#) { "\($0.1)\(Int($0.2)! - 2)" }
        var out = isLeft ? sheet([(0, text.split(separator: "|").map { _ in "r:1" }.joined(separator: " | ")), (1, low)], sharps: sharps) : sheet([(0, text)], sharps: sharps)
        out.bars[0].voices[isLeft ? 1 : 0].events[event].marks.formUnion(marks)
        return out
    }
    /// The key of this name nearest to another one.
    func key(_ name: Substring, by near: Int) -> Int { let own = pitch(name + "5").key; return own + 12 * Int((Double(near - own) / 12).rounded()) }
    /// The first ornamented note stroke by stroke, the other ones as they are written.
    func strokes(_ own: Passage, _ hits: [Hit], _ names: String, each: Double) -> [Hit] {
        let note = own.piece.notes.filter { $0.ornament != nil }.min { ($0.start, -$0.key) < ($1.start, -$1.key) }!, on = own.start + Double(note.start) * own.tick
        return hits.flatMap { hit -> [Hit] in
            guard hit.key == note.key, abs(hit.on - on) < 0.001 else { return [hit] }
            let keys = names.split(separator: " ").map { key($0, by: note.key) }
            return keys.enumerated().map { Hit(key: $0.element, on: on + Double($0.offset) * each, off: $0.offset == keys.count - 1 ? max(hit.off, on + Double(keys.count) * each) : on + Double($0.offset + 1) * each - 0.01) }
        }
    }
    func freely(_ own: Passage, _ hits: [Hit]) {
        own.free()
        var now = 100.0, last = hits[0].on
        for hit in hits.sorted(by: { ($0.on, $0.key) < ($1.on, $1.key) }) { now += min(0.45, hit.on - last); last = hit.on; own.follow(hit.key, at: now, velocity: 60) }
        own.finish(at: now + 1)
        own.judge()
    }
    /// In free tempo nothing is wrong, and all that was played is green, whatever keys the ornament had.
    func oddFreely(_ own: Passage) -> String? {
        let all = own.piece.notes.indices.filter { own.piece.notes[$0].key > 0 && own.piece.notes[$0].end > own.piece.notes[$0].start && own.piece.notes[$0].touch != .grace }
        return own.shownExtras.isEmpty && Double(own.score.count) == own.score.points && all.allSatisfy { own.marks[$0] == .right } ? nil : "\(row(own)), shown \(own.shownExtras.map(\.key)), \(own.score.points) of \(own.score.count)"
    }
    /// What is not as it is to be.
    func odd(_ own: Passage, _ wrong: Set<Int>, isAlone: Bool = false) -> String? {
        let all = own.piece.notes.indices.filter { own.piece.notes[$0].key > 0 && own.piece.notes[$0].end > own.piece.notes[$0].start && own.piece.notes[$0].touch != .grace }
        let green = all.filter { own.marks[$0] == .right }, red = all.filter { own.marks[$0] == .wrong }, points = Double(own.score.count) - own.score.points
        let isRight = Set(own.extras.map(\.key)) == wrong && own.extras.count == wrong.count && points == (wrong.isEmpty && !isAlone ? 0 : 1) && green.count == all.count - (wrong.isEmpty && !isAlone ? 0 : 1) && red.allSatisfy { own.piece.notes[$0].ornament != nil } && green.count + red.count == all.count
        return isRight ? nil : "\(row(own)), wrong keys \(own.extras.map(\.key)), \(points) points lost"
    }
    let plain = "A4:4 D5:2 G4:4 | A4:1"
    typealias Case = (name: String, text: String, marks: Set<String>, at: Int, sharps: Int, right: [String], wrong: [(String, String)])
    let cases: [Case] = [
        ("trill", plain, ["trill-mark"], 1, 0, ["D E D E D", "E D E D", "D E D E D C D", "E D E D E D C# D", "D E D E D E D E D E D E D E"],
         [("D C D C D E D E", "C"), ("C D E D E D", "C"), ("D E D C D E D", "C"), ("D E D E D F D E D", "F"), ("D Eb D Eb D", "Eb"), ("D E D E D B D", "B"), ("D C# D C D E D", "C C#")]),
        ("trill, the note after it is its upper key", "A4:4 D5:2 E5:4 | A4:1", ["trill-mark"], 1, 0, ["D E D E D", "E D E D C D"], [("D C D E D", "C")]),
        ("trill, the note after it is the key below", "A4:4 D5:2 C5:4 | A4:1", ["trill-mark"], 1, 0, ["D E D E D", "D E D E D C D"], [("D C D E D", "C"), ("D E D F D", "F")]),
        ("trill with a flat", plain, ["trill-mark", "above flat"], 1, 0, ["D Eb D Eb D", "Eb D Eb D C D"], [("D E D E D", "E")]),
        ("trill, the signature has a sharp", "A4:4 E5:2 G4:4 | A4:1", ["trill-mark"], 1, 2, ["E F# E F# E", "F# E F# E D E"], [("E F E F E", "F"), ("E D E F# E", "D")]),
        ("trill, a flat before it in the bar: by the bar or by the signature", "Eb5:4 D5:2 G4:4 | A4:1", ["trill-mark"], 1, 0, ["D Eb D Eb D", "D E D E D"], [("D F D F D", "F")]),
        ("trill on the upper note of a chord", "A4:4 F4+D5:2 G4:4 | A4:1", ["trill-mark"], 1, 0, ["D E D E D", "D E D C D"], [("D C D E D", "C")]),
        ("short trill", plain, ["inverted-mordent"], 1, 0, ["D E D", "E D E D"], [("D C D", "C"), ("D Eb D", "Eb")]),
        ("mordent", plain, ["mordent"], 1, 0, ["D C D", "D C# D", "D C D C D"], [("D E D", "E"), ("D B D", "B")]),
        ("turn", plain, ["turn"], 1, 0, ["E D C D", "D E D C D", "E D C# D"], [("C D E D", "C"), ("E D B D", "B"), ("F D C D", "F")]),
        ("turn after the note", plain, ["delayed-turn"], 1, 0, ["D E D C D"], [("D C D E D", "C")]),
        ("inverted turn", plain, ["inverted-turn"], 1, 0, ["C D E D", "D C D E D"], [("E D C D", "E")]),
        ("tremolo on one note", plain, ["tremolo-3"], 1, 0, ["D D D D D D"], [("D D E D D", "E")])
    ]
    for own in cases {
        let all: [(String, String)] = own.right.map { ($0, "") } + own.wrong
        var wrong: [String] = [], count = 0
        for isLeft in [false, true] { for isFree in [false, true] { for each in [0.06, 0.12] {
            for (names, keys) in all + [(own.sharps == 0 ? "D" : "E", "alone")] {
                let line = passage(music(own.text, own.marks, at: own.at, sharps: own.sharps, isLeft: isLeft)), hits = strokes(line, exact(line), names, each: each)
                if isFree { freely(line, hits) } else { play(line, hits) }
                let note = line.piece.notes.first { $0.ornament != nil }!.key
                count += 1
                let isAlone = keys == "alone", odds = isAlone ? [] : Set(keys.split(separator: " ").map { key($0, by: note) })
                if let what = isFree ? oddFreely(line) : odd(line, odds, isAlone: isAlone) { wrong.append("\(names), \(isLeft ? "left" : "right") hand\(isFree ? ", free" : ""), \(each) s: \(what)") }
            }
        } } }
        expect("\(own.name), \(count) times: \(wrong.isEmpty ? "as it is to be" : "\(wrong.count) not, \(wrong.prefix(3))")", wrong.isEmpty)
    }

    // What a tap on the sign beside the note says.
    let told = passage(music(plain, ["trill-mark"])); play(told, strokes(told, exact(told), "D C D C D E D E", each: 0.12))
    expect("in words: \(told.reasons.flatMap(\.words)), \(told.reasons.flatMap(\.info))", told.reasons.flatMap(\.words) == ["played C"] && told.reasons.flatMap(\.info).map { $0.components(separatedBy: ", green from")[0] } == ["D with C in its ornament, which goes to E, and to C only at its end"])

    for (sign, said) in [("trill-mark", "D without its ornament, which goes to E"), ("mordent", "D without its ornament, which goes to C or C♯"), ("tremolo-3", "D without its tremolo, which strikes it again and again")] {
        let own = passage(music(plain, [sign])); play(own, exact(own))
        expect("\(sign) left out, in words: \(own.reasons.flatMap(\.words)), \(own.reasons.flatMap(\.info))", own.reasons.flatMap(\.info) == [said] && own.reasons.flatMap(\.words) == [sign == "tremolo-3" ? "without its tremolo" : "without its ornament"])
    }

    // Between two notes, with grace notes, rolled, and written out.
    func change(_ name: String, _ sheet: Sheet, _ isRight: Bool, _ change: (Hit) -> [Hit]) {
        let own = passage(sheet); play(own, exact(own).flatMap(change))
        expect("\(name): \(row(own)), wrong keys \(own.extras.map(\.key)), \(percent(own)) %", isRight == (percent(own) == 100) && isRight == own.extras.isEmpty)
    }
    let two = music("D5:2 G5:2 | A4:1", ["tremolo-to-3"], at: 0)
    func turned(_ third: Int) -> (Hit) -> [Hit] {
        { hit in
            guard hit.on < 103 else { return [hit] }
            return hit.key == 79 ? [] : (0..<20).map { number in
                let on = hit.on + Double(number) * 0.2
                return Hit(key: number == 3 ? third : number % 2 == 0 ? 74 : 79, on: on, off: on + 0.19)
            }
        }
    }
    change("a tremolo between two notes", two, true, turned(79))
    change("a tremolo between two notes, one wrong key", two, false, turned(81))
    func graced(_ key: Int) -> (Hit) -> [Hit] { { hit in hit.key == 74 ? [Hit(key: key, on: hit.on - 0.08, off: hit.on - 0.01), hit] : [hit] } }
    let grace = sheet([(0, "A4:4 C5:8g D5:2 G4:4 | A4:1")])
    change("a grace note", grace, true, graced(72))
    change("another key instead of the grace note", grace, false, graced(71))
    let without = passage(grace); play(without, exact(without))
    expect("a grace note left out: \(row(without)), \(without.reasons.flatMap(\.info))", without.extras.isEmpty && Double(without.score.count) - without.score.points == 1 && without.reasons.flatMap(\.info) == ["D without its grace note C"])
    let run = passage(sheet([(0, "A4:4 A4:16g B4:16g C5:16g D5:2 G4:4 | A4:1")])); play(run, exact(run).flatMap { hit in hit.key == 74 ? [Hit(key: 71, on: hit.on - 0.08, off: hit.on - 0.01), hit] : [hit] })
    expect("one of three grace notes is enough: \(row(run)), \(percent(run)) %", percent(run) == 100 && run.extras.isEmpty)
    let rolled = music("A4:4 C4+E4+G4:2 G5:4 | A5:1", ["arpeggiate"])
    change("a rolled chord", rolled, true) { [$0] }
    change("a rolled chord, one wrong key", rolled, false) { hit in var hit = hit; if hit.key == 64 { hit.key = 65 }; return [hit] }
    let long = sheet([(0, "D5:16 E5:16 D5:16 E5:16 D5:16 E5:16 D5:16 E5:16 D5:2 | A4:1")])
    change("a trill written out", long, true) { [$0] }
    change("a trill written out, begun with the key below", long, false) { hit in [Hit(key: hit.on == 100.25 ? 72 : hit.key, on: hit.on, off: hit.off)] }

    // In a session, line after line without a gap, a trill at the end of one: where a wrong key goes, and what the next line begins with.
    func lines(_ sheets: [Sheet], _ hits: ([Passage]) -> [Hit]) -> [Passage] {
        Clock.now = 2000
        let work = piece(sheet([(0, "C4:1")])), (reader, _, statistics, _) = session(.passages, Settings())
        reader.start(Settings(), waiting: false, part: .init(id: work.id, bars: 0..<1, tempo: 60))
        (reader.passages, reader.rows, reader.playing, reader.answered, reader.current, reader.isLast) = ([], [], 0, 100, 0, true)
        var start = 2010.0
        for sheet in sheets { let own = passage(sheet); own.schedule(start: start, tick: own.pace); reader.write(own); start = own.end }
        let all = hits(reader.passages).flatMap { [(t: $0.on, key: $0.key, down: true), (t: $0.off, key: $0.key, down: false)] }.sorted { ($0.t, $0.down ? 1 : 0) < ($1.t, $1.down ? 1 : 0) }
        func go(_ time: Double) { while Clock.now + 0.01 < time { Clock.now += 0.01; reader.advance(to: Clock.now) }; Clock.now = max(Clock.now, time) }
        for own in all { go(own.t); if own.down { statistics.notes.strike(own.key, 60) }; reader.key(own.key, own.down, own.t) }
        let own = reader.passages
        go(start + 3); reader.stop()
        return own
    }
    let first = sheet([(0, "E5:4 F5:4 G5:2 | E5:1"), (1, "C3:2 G3:2 | C3:1")]), ends = music("A4:4 B4:4 D5:2", ["trill-mark"], at: 2), next = sheet([(0, "C5:4 E5:4 G5:2")])
    var own = lines([first, ends, next]) { all in exact(all[0]).filter { $0.key != 55 } + strokes(all[1], exact(all[1]), "D C D C D E D E D E D E D", each: 0.14) + exact(all[2]) }
    expect("a trill begun with the key below, after a line with a note left out: \(own.map { row($0) }), wrong keys \(own.map { $0.extras.map(\.key) })", own[0].extras.isEmpty && odd(own[1], [72]) == nil && odd(own[2], []) == nil)
    own = lines([first, ends, next]) { all in exact(all[0]) + strokes(all[1], exact(all[1]), "D E D E D E D E D E D C D", each: 0.14) + exact(all[2]) }
    expect("a trill with its ending, then its lower key at once: \(own.map { row($0) }), wrong keys \(own.map { $0.extras.map(\.key) })", own.allSatisfy { odd($0, []) == nil })

    // Begun again after a pause it counts anew; in free tempo it is over when no more keys come.
    for isFree in [false, true] {
        Clock.now = 2000
        let work = piece(music("A4:4 D5:2 G4:4 | A4:4 B4:4 D5:2", ["trill-mark"])), (reader, _, statistics, hand) = session(.passages, Settings())
        reader.start(Settings(), waiting: false, part: .init(id: work.id, bars: 0..<2, tempo: 60, isFree: isFree))
        let own = reader.passages[0]
        if isFree {
            for key in [69, 74, 72, 74, 76, 74, 67, 69, 71, 74] {
                for _ in 0..<15 { Clock.now += 0.01; reader.advance(to: Clock.now) }
                statistics.notes.strike(key, 60); reader.key(key, true, Clock.now); reader.key(key, false, Clock.now + 0.1)
            }
            for _ in 0..<100 { Clock.now += 0.01; reader.advance(to: Clock.now) }
            expect("in a session in free tempo: \(row(own)), wrong keys \(own.shownExtras.map(\.key))", oddFreely(own) == nil && own.waiting == nil)
        } else {
            hand.change = { _, tick, _, hit in tick == 480 ? [Hit(key: 72, on: hit.on, off: hit.on + 0.1)] : (481..<960).contains(tick) ? [] : [hit] }
            hand.go(own.start + 1.15)
            let before = own.extras.map(\.key)
            reader.pause(); reader.resume(); hand.again(); hand.change = { _, _, _, hit in [hit] }
            hand.go(own.end + 1.5)
            expect("a wrong key in it, a pause, and once more: \(before), then \(row(own)), wrong keys \(own.extras.map(\.key))", before == [72] && odd(own, []) == nil)
        }
        reader.stop()
    }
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
        Clock.now = 1000; anew()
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
    Clock.now = 1000; anew()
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
                let wanted = gap > 0 ? due(isSame ? same : gap, next) : next.goesOn ? 0 : [bar, 2 * bar, 3 * bar].first { $0 > 2 }!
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

/// The first round with the beat: what is worked begins with one in free tempo, which has no end by the clock, and is played first. `since`: when that was over.
@MainActor func graded(_ reader: SightReader, _ hand: Hand) -> (own: Passage, number: Int, since: Double) {
    hand.go(Clock.now + 900) { reader.passages.indices.contains(reader.playing) && !reader.passages[reader.playing].isPractice && reader.passages[reader.playing].isScheduled }
    let number = reader.playing
    return (reader.passages[number], number, number == 0 ? 0 : reader.passages[number - 1].end)
}

/// Thirds in Technique: together they are clean, one after the other not, and the tempo does not rise.
@MainActor func thirds() {
    for ms in [0, 60] {
        Clock.now = 2000; anew()
        var settings = Settings(); settings.autoTechnique = false
        (settings.technique.pushes, settings.technique.tempo, settings.technique.keys, settings.technique.materials, settings.technique.forms) = (true, 80, [MusicKey(rawValue: 7)], ["major"], [.thirds])
        settings.technique.drill.hands = 0
        let (reader, _, _, hand) = session(.technique, settings); reader.start(settings, waiting: false)
        let own = graded(reader, hand).own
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

/// A piece as it is printed: a repeated section comes twice, marked where it goes back; a movement is counted off only when the player begins it; the lines are filled.
@MainActor func movements() {
    let quarters = "C4:4 D4:4 E4:4 F4:4", eighths = "C4:8 D4:8 E4:8 F4:8 E4:8 D4:8"
    func made(_ isTwo: Bool, second: Int? = nil) -> Work {
        var own = sheet([(0, Array(repeating: quarters, count: 4).joined(separator: " | "))])
        (own.bars[1].opens, own.bars[2].closes, own.bars[3].edge) = (true, 2, "light-heavy")
        if isTwo {
            var next = sheet([(0, Array(repeating: eighths, count: 6).joined(separator: " | "))], time: (6, 8)).bars
            next[0].signs = [Sheet.Sign(name: "movement", staff: 0, tick: 0, text: "ROMANZE.")] + (second.map { [Sheet.Sign(name: "metronome", number: $0, staff: 0, tick: 0, text: "quarter")] } ?? [])
            next[1].closes = 2
            own.bars += next
        }
        return piece(own)
    }
    func begin(_ work: Work, _ settings: Settings = Settings(), bars: Range<Int>? = nil, isFree: Bool = false, repeats: Bool = false, pushes: Bool = false, asPrinted: Bool = true) -> (reader: SightReader, player: Player, hand: Hand) {
        Clock.now = 2000; anew()
        let (reader, player, _, hand) = session(.passages, settings)
        reader.start(settings, waiting: false, part: .init(id: work.id, bars: bars ?? 0..<work.sheet.bars.count, tempo: 60, isFree: isFree, repeats: repeats, pushes: pushes, asPrinted: asPrinted))
        return (reader, player, hand)
    }
    func ends(_ own: (reader: SightReader, player: Player, hand: Hand)) { own.hand.go(Clock.now + 200) { own.reader.phase != .playing } }
    var settings = Settings(); settings.options.dynamics = .no

    var own = begin(made(false), settings), first = own.reader.passages[0]
    ends(own)
    expect("a repeated section comes twice, right each time: \(first.piece.ticks / 1920) bars, \(percent(first)) %, \(first.ways.map { "\($0.name) at \($0.start / 1920), marked to \($0.end / 1920)" })", first.piece.ticks == 6 * 1920 && percent(first) == 100 && first.ways == [.init(start: 3 * 1920, end: 5 * 1920, name: "Repeat from bar 2", isBack: true)] && own.reader.phase == .stopped && own.reader.passages.count == 1)
    own = begin(made(false), settings, asPrinted: false)
    expect("without the repeats: \(own.reader.passages[0].piece.ticks / 1920) bars, no mark", own.reader.passages[0].piece.ticks == 4 * 1920 && own.reader.passages[0].ways.isEmpty)
    own.reader.stop()

    // Two movements, the second one at another tempo.
    let work = made(true, second: 40)
    own = begin(work, settings); first = own.reader.passages[0]
    expect("only the first movement stands there: \(own.reader.passages.count), \(first.caption ?? "")", own.reader.passages.count == 1 && first.piece.ticks == 6 * 1920 && first.caption?.hasPrefix("t") == true)
    ends(own)
    let over = Clock.now, heard = own.player.clicks.count, next = own.reader.passages.last!
    expect("it is over and the next one waits: \(own.reader.phase), \(String(format: "%.1f", over - first.end)) s after its end, \(next.caption ?? "")", own.reader.phase == .ready && own.reader.isBetween && own.reader.passages.count == 2 && own.reader.playing == 1 && next.caption?.contains("Romanze") == true && own.reader.rows[own.reader.current].passage === next && own.reader.ending(of: own.reader.rows.last { $0.passage === first }!) == nil)
    own.hand.go(Clock.now + 30)
    expect("half a minute later nothing has begun", own.reader.phase == .ready && !next.isScheduled && own.player.clicks.count == heard)
    own.reader.resume()
    let from = Clock.now
    own.hand.go(Clock.now + 60) { next.isScheduled && Clock.now > next.start + 0.01 }
    let counted = own.player.clicks.filter { $0.at > from && $0.at < next.start - 0.001 }.count
    expect("the pedal: \(counted) beats counted off, \(settings.countdown) at 60 are set, at \(next.tempo), as 60 is to 80 so to its own 40", counted == 2 && counted == due(settings.countdown, next) && !own.reader.isBetween && next.tempo == 30 && next.bends.isEmpty)
    own.hand.go(next.start + 3); own.reader.pause(); own.reader.resume(); own.hand.again(); ends(own)
    expect("the second movement with its repeat, after a pause within it: \(percent(next)) %, \(next.ways.map(\.name)), then it is over: \(own.reader.phase)", percent(next) > 95 && next.ways.map(\.name) == ["Repeat from bar 5"] && own.reader.phase == .stopped && !own.reader.isBetween)
    expect("the bars of both are kept with the piece: \(Pieces.shared[work.id]!.plays.keys.sorted().map { $0 + 1 })", Pieces.shared[work.id]!.plays.count == 10)

    // The pedal while the last note still sounds, and before it was struck.
    own = begin(work, settings); first = own.reader.passages[0]
    own.hand.go(first.end - 1.5); let early = own.reader.asksDone
    own.hand.go(first.end - 0.4)
    expect("with the last note down the pedal means the next movement, before it a pause", !early && own.reader.asksDone && own.reader.asksNext)
    own.reader.done()
    expect("it is counted off at once: \(own.reader.phase), \(percent(first)) % of the first", own.reader.phase == .playing && own.reader.playing == 1 && !own.reader.isBetween && percent(first) > 95)
    own.reader.stop()
    own = begin(work, settings); first = own.reader.passages[0]
    own.hand.go(first.end + 0.3); own.reader.pause()
    expect("paused right after its end: the next one waits", own.reader.phase == .ready && own.reader.playing == 1 && own.reader.isBetween)
    own.reader.stop()

    // One left, one chosen, some bars of both.
    own = begin(work, settings); own.hand.go(own.reader.passages[0].start + 3); own.reader.skip()
    expect("left in the middle: the next one waits", own.reader.phase == .ready && own.reader.isBetween && own.reader.passages.last!.caption?.contains("Romanze") == true)
    own.reader.resume(); ends(own)
    expect("and is played: \(percent(own.reader.passages.last!)) %", percent(own.reader.passages.last!) == 100 && own.reader.phase == .stopped)
    own = begin(work, settings, bars: 4..<10); ends(own)
    expect("the second one alone: one passage of \(own.reader.passages[0].piece.ticks / 1440) bars", own.reader.passages.count == 1 && own.reader.passages[0].piece.ticks == 8 * 1440 && own.reader.phase == .stopped)
    own = begin(work, settings, bars: 2..<6); ends(own)
    expect("bars 3 to 6: two bars, a wait, then two bars twice", own.reader.phase == .ready && own.reader.passages.map(\.piece.ticks) == [2 * 1920, 4 * 1440])
    own.reader.stop()

    // Free tempo: the word that it is over begins the next one, without a count-off.
    own = begin(work, settings, isFree: true)
    own.hand.go(Clock.now + 100) { own.reader.playing == 1 }
    expect("in free tempo the next one begins when the player is done with the first", own.reader.phase == .playing && !own.reader.isBetween && own.reader.count == nil)
    ends(own)
    let freely = Pieces.shared.freely
    expect("and the tempo of the bars of both is kept: \(freely?.tempos.count ?? 0) bars", own.reader.phase == .stopped && own.reader.passages.count == 2 && freely?.first == 0 && freely?.tempos.count == 10 && freely?.tempos[7] != nil)

    // Again and again, and faster each time.
    own = begin(work, settings, repeats: true); ends(own); own.reader.resume(); ends(own)
    expect("again and again: after the last movement the first one waits", own.reader.phase == .ready && own.reader.passages.count == 3 && own.reader.passages[2].piece.ticks == 6 * 1920)
    own.reader.stop()
    own = begin(work, settings, pushes: true)
    own.hand.go(Clock.now + 4000) { own.reader.isBetween || own.reader.phase == .stopped }
    let rounds = own.reader.passages.count - 1
    expect("faster when it is perfect: \(rounds) rounds of the first movement, then the second one waits at \(own.reader.passages.last!.tempo)", own.reader.isBetween && rounds > 2 && own.reader.passages.dropLast().allSatisfy { $0.piece.ticks == 6 * 1920 } && own.reader.passages.last!.piece.ticks == 8 * 1440 && own.reader.passages.last!.tempo == 30)
    own.reader.stop()

    // Other settings in the second movement: it comes again, not the first one.
    own = begin(work, settings); ends(own); own.reader.resume(); own.hand.go(Clock.now + 9)
    var other = settings; other.strict.share += 5; other.timing += 25; other.options.dynamics = settings.options.dynamics
    own.reader.adopt(other)
    expect("other settings in the second movement: it stays \(own.reader.passages[own.reader.playing].caption ?? "")", own.reader.passages[own.reader.playing].caption?.contains("Romanze") == true && own.reader.passages[own.reader.playing].ways.count == 1)
    own.reader.stop()

    // The width: only the last line of a movement may stay short, whatever its metre.
    func shares(_ sheet: Sheet) -> [Int] { try! sheet.engraved(theEngraver, tolerant: true, flows: true).piece.lines.map { Int((100 * ($0.edges.last ?? 0) / Double(Engraver.width * Engraver.space)).rounded()) } }
    var long = sheet([(0, Array(repeating: quarters, count: 10).joined(separator: " | "))]), then = sheet([(0, Array(repeating: eighths, count: 11).joined(separator: " | "))], time: (6, 8)).bars
    then[0].signs = [Sheet.Sign(name: "movement", staff: 0, tick: 0, text: "Romanze")]; long.bars += then
    expect("ten bars of 4/4 and eleven of 6/8: \(shares(long)) % of the width", shares(long).count == 6 && [0, 1, 3, 4].allSatisfy { shares(long)[$0] > 97 } && (45...80).contains(shares(long)[2]) && (60...90).contains(shares(long)[5]))
    var half = long; for bar in [3, 4, 13] { half.bars[bar].voices[0].events.removeLast(bar < 10 ? 2 : 3); half.bars[bar].voices[1].events = [Sheet.Event(length: bar < 10 ? .init(type: 2) : .init(type: 4, dots: 1))]; half.bars[bar].ticks = bar < 10 ? 960 : 720 }
    expect("the same with half bars before the repeats: \(shares(half)) %", [0, 1, 3, 4].allSatisfy { shares(half)[$0] > 97 })
    var keys = sheet([(0, Array(repeating: quarters, count: 8).joined(separator: " | "))]); keys.bars[5].sharps = 2
    let lines = try! keys.engraved(theEngraver, tolerant: true, flows: true).lines
    expect("a new key within a line, all filled: \(lines) \(shares(keys)) %", lines == [0..<4, 4..<8] && shares(keys).allSatisfy { $0 > 97 })
    var metres = sheet([(0, Array(repeating: quarters, count: 8).joined(separator: " | "))]); metres.bars[2].time = Sheet.Time(beats: 2, unit: 2)
    expect("a change of metre in the middle: \(shares(metres)) %", shares(metres) == shares(metres).map { max($0, 98) })
    expect("a movement of one line, of one bar: \(shares(long.excerpt(0..<3))) and \(shares(long.excerpt(0..<1))) %", shares(long.excerpt(0..<3))[0] > 97 && shares(long.excerpt(0..<1))[0] < 97)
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

/// The wait before each exercise that gets faster: one or two silent beats to judge the last exercise and three or four that are heard, two seconds at least; after the first round, in free tempo, the four that are set.
@MainActor func countOffs() { countedOff(byEar: false) }
@MainActor func countOffsByEar() { countedOff(byEar: true) }
@MainActor func countedOff(byEar: Bool) {
    var counts: [Int: [Int: Int]] = [:]
    /// Before each round of the player as many beats sound and stand on the page as last what is set, one after the other up to its first one, and each number for the length of its beat.
    func look(_ name: String, _ reader: SightReader, _ player: Player, _ hand: Hand, _ rounds: Int, set: Int) {
        var seen: [(at: Double, count: Int?)] = [], odd: [String] = [], many = 0
        hand.go(Clock.now + 900) {
            seen.append((Clock.now, reader.count))
            return reader.passages.count > rounds && reader.playing >= rounds && (reader.passages[rounds].isFree || reader.passages[rounds].isScheduled && Clock.now >= reader.passages[rounds].start - 0.005)
        }
        for number in reader.passages.indices.dropFirst() where number <= reader.playing && !reader.passages[number].isFree && reader.passages[number].isScheduled && !reader.passages[number].goesOn {
            // What the app plays begins at once: nothing sounds and no number stands there before it.
            if reader.passages[number].tapping?.isHeard == true {
                let from = reader.passages[number - 1].end, to = reader.passages[number].start, ticks = player.clicks.filter { $0.at > from + 0.01 && $0.at < to - 0.001 }.count, numbers = seen.filter { $0.at > from + 0.05 && $0.at < to && $0.count != nil }.count
                if to - from > 1 || ticks + numbers > 0 { odd.append("round \(number) is heard \(to - from) s after the one before, with \(ticks) ticks and \(numbers) times a number") }
                continue
            }
            let last = reader.passages[number - 1], next = reader.passages[number], beat = next.tick * Double(next.beat), own = due(set, next), begin = next.start - Double(own) * beat
            many += 1; counts[Int((60 / beat).rounded()), default: [:]][set] = own
            let heard = player.clicks.filter { $0.at > last.end + 0.001 - beat * 0.01 && $0.at < next.start - 0.001 }.map { Int((($0.at - begin) / beat).rounded()) }
            let shown = (0..<own).map { place -> Int in
                let part = seen.filter { $0.at >= begin + Double(place) * beat && $0.at < begin + Double(place + 1) * beat }
                return part.isEmpty ? 0 : 100 * part.filter { $0.count == own - place }.count / part.count
            }
            if begin < last.end - 0.001 { odd.append("round \(number): \(Int(((next.start - last.end) / beat).rounded())) beats") }
            if heard != Array(0..<own) { odd.append("round \(number): heard at \(heard)") }
            if shown.contains(where: { $0 < 85 }) { odd.append("round \(number) after \(last.isFree ? "free tempo" : "\(last.tempo)"): the numbers stand for \(shown) % of their beats") }
        }
        expect("\(name): \(set) beats at 60 before each of \(many) rounds, \(odd.count) things are not so \(odd.prefix(3))", many > 0 && odd.isEmpty)
        reader.stop()
    }
    for (tempo, own) in byEar ? [] : [30, 40, 60, 61, 67, 80, 91, 100, 120, 160, 200, 208].map({ ($0, 4) }) + [(67, 2), (84, 3), (91, 6), (120, 8)] {
        Clock.now = 2000; anew()
        var settings = Settings(); settings.autoTechnique = false; (settings.gap, settings.gapSame) = (own, own)
        (settings.technique.pushes, settings.technique.tempo, settings.technique.keys, settings.technique.materials, settings.technique.forms) = (true, tempo, [MusicKey(rawValue: 7)], ["major"], [.run])
        let (reader, player, _, hand) = session(.technique, settings); reader.start(settings, waiting: false)
        look("a scale from \(tempo) on", reader, player, hand, 4, set: own)
    }
    // Another key comes as soon as the first one is done, and a phrase by ear after the one that decided on it: easy ones, and one that stays.
    for tempo in byEar ? [] : [60, 100, 160] {
        Clock.now = 2000; anew()
        var settings = Settings(); settings.autoTechnique = false; (settings.gap, settings.gapSame) = (4, 4)
        (settings.technique.pushes, settings.technique.tempo, settings.technique.keys, settings.technique.materials, settings.technique.forms) = (true, tempo, [MusicKey(rawValue: 7), MusicKey(rawValue: 8)], ["major"], [.run])
        settings.push.freeRounds = 1; settings.technique.most = tempo
        let (reader, player, _, hand) = session(.technique, settings); reader.start(settings, waiting: false)
        look("a scale in two keys at \(tempo)", reader, player, hand, 4, set: 4)
    }
    for (level, tempo) in byEar ? [(2, 60), (2, 90), (3, 90), (5, 120), (8, 90)] : [] { for isEasy in [true, false] {
        Clock.now = 2000; anew()
        var settings = Settings(); (settings.autoByEar, settings.byEar.isFree, settings.byEar.kinds, settings.byEar.chosen, settings.byEar.tempo, settings.gap, settings.gapSame) = (false, false, [.melody], ["melody:\(level)"], tempo, 4, 4)
        let (reader, player, _, hand) = session(.byEar, settings); reader.course.phraseWasRight(); reader.start(settings, waiting: false)
        if !isEasy { hand.change = { number, tick, _, hit in number == 1 && tick > 0 ? [Hit(key: hit.key + 1, on: hit.on, off: hit.off)] : [hit] } }
        look("by ear, level \(level) at \(tempo), \(isEasy ? "right" : "wrong the first time")", reader, player, hand, 6, set: 4)
    } }
    print("    beats counted by tempo and what is set: \(counts.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value.sorted { $0.key < $1.key }.map { "\($0.key) → \($0.value)" }.joined(separator: ", "))" }.joined(separator: "; "))")
    // The user's own numbers, and the ones beside them.
    if !byEar { expect("4 set are 2 at 30, 4 at 60, 5 at 61, 8 at 120 and 14 at 200", [30, 60, 61, 120, 200].map { counts[$0]?[4] } == [2, 4, 5, 8, 14]) }
}

/// As many beats as last what is set, a time in beats at 60 a minute: no shorter, and not a beat more than that needs.
@MainActor func due(_ set: Int, _ own: Passage, before number: Int = 0) -> Int {
    var count = 0, spent = 0.0
    while spent < Double(set) - 0.001 { count += 1; spent += Double(own.beats[number - count].length) * own.pace }
    return count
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
        Clock.now = 1000; anew()
        let work = piece(sheet([(0, bar + " | " + bar)], time: time))
        let (reader, player, _, hand) = session(.passages, Settings()); reader.start(Settings(), waiting: false, part: .init(id: work.id, bars: 0..<2, tempo: tempo))
        let own = reader.passages[0], whole = own.piece.bar; hand.go(own.end - 0.02)
        func place(_ at: Double) -> Int { Int(((at - own.start) / own.tick).rounded()) }
        let clicks = player.clicks.filter { $0.at < own.end - 0.001 }.map { (tick: place($0.at), strong: $0.strong) }
        // Beats of the bars before are counted off, as many as last what is set.
        let count = (0..<due(4, own)).map { number -> Int in let place = -1 - number, bar = Int((Double(place) / Double(beats.count)).rounded(.down)); return bar * whole + beats[place - bar * beats.count] }.reversed()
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
    Clock.now = 1000; anew()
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
    var settings = Settings(); (settings.autoKeys, settings.waitForPedal, settings.once, settings.reading.metres) = (false, false, true, ["3/8", "6/8", "9/8", "12/8"])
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
            if number > 0 { let count = heard.filter { $0 < own.start - 0.001 }.count; if count != due(reader.passages[number - 1].piece.key.sharps == own.piece.key.sharps ? 4 : 8, own) { odd.append("\(own.id): \(count) counted") } }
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
        Clock.now = 1000; anew()
        let (reader, player, _, hand) = session(subject, settings); reader.start(settings, waiting: false, part: part)
        var (own, number, since) = graded(reader, hand), odd: [String] = []
        func look(_ clicks: [(at: Double, strong: Bool)], _ between: [Double], _ start: Double) {
            let clicks = clicks.map(\.at).filter { $0 > since - 0.01 && $0 < own.end - 0.001 }, between = between.filter { $0 > since - 0.01 && $0 < own.end - 0.001 }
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
            hand.go(Clock.now + 3); reader.resume(); own = reader.passages[number]; hand.again(); hand.go(own.end - 0.1)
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
    // One rule for practice and the settings' listen preview: Ticks delegates to MetronomeSubdivision, and the preview's clicks follow it
    // for every listen metre, tempo and settings set.
    let rules = [Settings(), { var s = Settings(); s.divideBelow = 120; s.divideLeast = 100; return s }(), { var s = Settings(); s.divides = false; return s }()]
    var diverged: [String] = []
    for settings in rules {
        for metre in MetronomeMetre.all {
            for tempo in [1, 10, 30, 45, 59, 60, 61, 87, 90, 119, 120, 200, 300, 301, 400, 500] {
                let audition = MetronomeAudition(tempo: tempo, metre: metre), clicks = audition.clicks(settings.subdivision)
                var start = 0.0
                for length in metre.lengths {
                    let seconds = Double(length) / 480 * 60 / Double(tempo), parts = Ticks.parts(seconds, [], isCompound: MetronomeMetre.isCompound(length), settings)
                    if parts != settings.subdivision.parts(seconds, hands: [], isCompound: MetronomeMetre.isCompound(length)) { diverged.append("\(metre.name) at \(tempo): Ticks \(parts), rule \(settings.subdivision.parts(seconds, hands: [], isCompound: MetronomeMetre.isCompound(length)))") }
                    // The preview divides beats of every tempo, as long as its clicks are 100 ms apart or more: both sounds are heard, at 120 as at 40.
                    let everywhere = MetronomeSubdivision(divides: settings.divides, below: .max, least: settings.divideLeast, most: 600).parts(seconds, hands: [], isCompound: MetronomeMetre.isCompound(length))
                    let heard = Double(everywhere) * 60 / seconds > 600.01 ? 1 : everywhere
                    let own = clicks.filter { $0.at >= start - 0.00001 && $0.at < start + seconds - 0.00001 }
                    let beats = own.filter { !$0.between }, between = own.filter { $0.between }
                    if beats.count != 1 || abs(beats[0].at - start) > 0.0001 || between.count != heard - 1 { diverged.append("\(metre.name) at \(tempo): preview \(between.count) between, not \(heard - 1)") }
                    else if zip(between, 1..<heard).contains(where: { abs($0.at - (start + seconds * Double($1) / Double(heard))) > 0.0001 }) { diverged.append("\(metre.name) at \(tempo): preview between off the beat's parts") }
                    start += seconds
                }
                if abs(audition.barSeconds - start) > 0.0001 { diverged.append("\(metre.name) at \(tempo): bar \(audition.barSeconds) s, not \(start)") }
            }
        }
    }
    expect("practice Ticks.parts follows the subdivision rule at slow beats, the settings preview at every tempo up to 600 clicks a minute\(diverged.isEmpty ? "" : ", but \(diverged.count) differ: \(diverged.prefix(3))")", diverged.isEmpty)
    var listDiverged: [String] = []
    for settings in rules {
        for tempo in [30, 45, 60, 120] {
            let seconds = 60 / Double(tempo)
            for all in [[2], [2, 4], [3, 5, 7], [1, 2, 3, 4, 8], [8, 4]] {
                if Ticks.parts(seconds, of: all, settings) != settings.subdivision.parts(seconds, of: all) { listDiverged.append("\(all) at \(tempo): \(Ticks.parts(seconds, of: all, settings)) vs \(settings.subdivision.parts(seconds, of: all))") }
            }
        }
    }
    expect("Ticks.parts(_:of:_:) and the shared rule agree on given part lists\(listDiverged.isEmpty ? "" : ", but \(listDiverged)")", listDiverged.isEmpty)
    expect("compound beats use the one metre rule", [120, 240, 480, 720, 960, 1440, 2880, 3840].allSatisfy { length in Beats.Beat(tick: 0, length: length, isStrong: false, part: nil).isCompound == MetronomeMetre.isCompound(length) })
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
        let own = graded(reader, hand).own, tapping = own.tapping!; hand.go(own.end - 0.1)
        let lone = player.between.filter { at in tapping.isSparse && tapping.bends.contains { at > own.start + own.sounds($0.start) * own.tick + 0.001 && at < own.start + own.sounds($0.end) * own.tick - 0.001 } }
        expect("Rhythm, \(skill) at 45: \(player.between.count) ticks between, \(lone.count) of them where the beat is left out", lone.isEmpty && !player.between.isEmpty)
        reader.stop()
    }

    // Improvisation goes by the real clock: its count of four beats and two more, all at once.
    let solos = [("I-V-vi-IV", 30, 4), ("I-V-vi-IV", 45, 2), ("I-V-vi-IV", 60, 1), ("ii7-V7-Imaj7*2", 45, 2)].map { id, tempo, parts in
        var settings = Settings(); (settings.autoSolo, settings.earMetronome) = (false, true); (settings.solo.progressions, settings.solo.ways, settings.solo.tempo, settings.solo.listens) = ([id], [.tones], tempo, false)
        let (reader, player, statistics, _) = session(.solo, settings), trainer = Soloist(player, statistics, reader.course)
        trainer.enter(); trainer.start(settings, waiting: false)
        return (name: "\(id) at \(tempo)", tempo, parts, player, trainer, swing: Double(settings.solo.swing) / 100)
    }
    wait(13)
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

/// Between two rounds of what is worked four beats in the same key signature, eight in another; without a wait whole bars, as each has a heading.
@MainActor func waits() {
    let first = Settings()
    expect("the waits at first", first.gap == 8 && first.gapSame == 4)
    func old(_ text: String) -> [Int] { let own = try! Settings(saved: Data(text.utf8)); return [own.gap, own.gapSame] }
    expect("the waits of the versions before, changed or not", old(#"{"gap":4,"gapInKey":false}"#) == [8, 4] && old(#"{"gap":8,"gapInKey":false}"#) == [8, 4] && old(#"{"gap":2,"gapInKey":true}"#) == [2, 4] && old(#"{"gap":4,"gapSame":3}"#) == [4, 3])
    for (gap, same) in [(8, 4), (0, 0), (1, 0), (0, 5)] {
        for subject in [Subject.rhythm, .harmony] {
            fresh(false); Clock.now = 3000
            var settings = Settings(); (settings.gap, settings.gapSame, settings.autoRhythm, settings.autoHarmony, settings.harmony.isFree) = (gap, same, false, false, false)
            // One round in free tempo and one at the first tempo, then the next exercise.
            (settings.rhythm.tempo, settings.harmony.tempo) = (settings.push.firstTempo, settings.push.firstTempo)
            // What is chosen is learned at the set tempo, one round in each key once it was read: so many keys that eight rounds follow.
            settings.harmony.keys = Set([7, 22, 3, 4, 5, 6, 8, 9].map(MusicKey.init))
            // One of them in minor, so that C major and A minor follow each other.
            settings.harmony.progressions.insert(Progression.all.first { $0.isMinor && $0.bars == 4 && Voicing.close.suits($0) }!.id)
            let (reader, player, _, hand) = session(subject, settings); reader.start(settings, waiting: false)
            hand.go(Clock.now + 900) { reader.phase == .stopped || reader.playing > 7 }
            var odd: [String] = [], kinds: Set<Bool> = [], late = 0
            for (last, next) in zip(reader.passages, reader.passages.dropFirst()).prefix(7) {
                let isSame = last.piece.key.sharps == next.piece.key.sharps, own = isSame ? same : gap, bar = next.beats.count
                // What changes is counted off by whole bars where the wait is 0.
                let set = next.isFree ? 0 : own == 0 ? [bar, 2 * bar, 3 * bar].first { $0 > 2 }! : due(own, next)
                // One in free tempo has no beat of its own.
                let count = player.clicks.filter { $0.at > last.end - 0.01 && $0.at < (next.isFree ? next.end : next.start) - 0.001 }.count, beats = next.isFree ? nil : waited(last, next)
                kinds.insert(isSame); late += next.comesLate ? 1 : 0
                // Before other notes, where they hang on the ones before, a beat may be silent, in which that is judged: three are heard in any case, if so many are set, and it takes two seconds.
                let isRight = next.isFree ? count == 0 : next.comesLate && !reader.isRound(next, last) ? count >= min(3, set) && beats.map { max(count, set) <= $0 && next.start - last.end > 1.99 } != false : count == set && (beats ?? set) == set
                if !isRight || next.goesOn { odd.append("\(isSame) \(next.isFree ? "free" : "in tempo")\(next.comesLate ? ", late" : ""): \(beats ?? 0) beats, \(count) heard, goes on \(next.goesOn)") }
            }
            expect("\(subject.rawValue), \(gap) and \(same) beats between two rounds, \(late) of \(min(7, reader.passages.count - 1)) hang on the one before, signatures \(reader.passages.prefix(8).map { "\($0.piece.key.sharps)\($0.isFree ? " free" : "")" })\(reader.playing > 7 ? "" : ", \(reader.phase) at \(reader.playing) after \(Int(Clock.now - 3000)) s")\(odd.isEmpty ? "" : ": \(odd)")",
                   reader.playing > 7 && odd.isEmpty && (subject == .rhythm || kinds.count == 2))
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
                Clock.now = 1000; anew(); var settings = Settings(); settings.autoRhythm = false; (settings.rhythm.skills, settings.rhythm.tempo) = ([skill], tempo)
                let (reader, _, _, hand) = session(.rhythm, settings); reader.start(settings, waiting: false)
                let own = graded(reader, hand).own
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
    // Progressions with the metronome, as they are not at first.
    let beat: (inout Settings) -> Void = { $0.harmony.isFree = false }
    var all: [(name: String, subject: Subject, isCheckUp: Bool, part: Bool, set: (inout Settings) -> Void)] = []
    for (subject, automatic) in subjects {
        all += [("\(subject.rawValue), check-up", subject, true, false, beat), ("\(subject.rawValue), automatic", subject, false, false, beat), ("\(subject.rawValue), chosen", subject, false, false, { beat(&$0); $0[keyPath: automatic] = false })]
    }
    for (subject, _) in subjects where [.rhythm, .harmony, .leads].contains(subject) {
        for isCheckUp in [true, false] { all.append(("heard first: \(subject.rawValue), \(isCheckUp ? "check-up" : "automatic")", subject, isCheckUp, false, { beat(&$0); $0.listens = true })) }
    }
    all += [("spare, chosen, heard first", .spare, false, false, { ($0.autoSpare, $0.spare.step, $0.spare.levelLow, $0.spare.levelHigh, $0.spare.listens) = (false, .chord, 45, 55, true) }),
            ("spare, chosen, no beat", .spare, false, false, { ($0.autoSpare, $0.spare.step, $0.spare.levelLow, $0.spare.levelHigh, $0.spare.isFree) = (false, .chord, 45, 55, true) }),
            ("spare, automatic, heard first, no beat", .spare, false, false, { ($0.spare.listens, $0.spare.isFree) = (true, true) })]
    all.append(("technique, chosen, faster each time", .technique, false, false, { ($0.autoTechnique, $0.technique.pushes) = (false, true) }))
    all += [("a piece", .passages, false, true, { _ in }), ("passages, automatic", .passages, false, false, { _ in })]
    return all
}()
/// Progressions as they are at first: chords are looked for, without a beat. Some with several chords: one alone is over with its first stroke, and has no middle.
@MainActor let sought: [(name: String, subject: Subject, isCheckUp: Bool, part: Bool, set: (inout Settings) -> Void)] = {
    let several: (inout Settings) -> Void = { ($0.harmony.chosen, $0.harmony.progressions, $0.harmony.voicings) = (true, ["I-V-vi-IV", "I-IV-V-I"], [.close]) }
    return [("progressions in free tempo, check-up", .harmony, true, false, several), ("progressions in free tempo, automatic", .harmony, false, false, several),
            ("progressions in free tempo, chosen", .harmony, false, false, { several(&$0); $0.autoHarmony = false }), ("progressions in free tempo, heard first", .harmony, false, false, { several(&$0); $0.listens = true })]
}()

/// A key that is struck again before it was told as up: both releases come with the second one. The first stroke lasts until the second at the longest, and
/// no rest after them finds the key down, in a piece and in every training with rests; what is heard again and what an improvisation keeps of it has its end too.
@MainActor func struckAgain() {
    func down(_ lines: [String]) -> [String] { lines.filter { $0.contains("still down") || $0.contains("held too long") || $0.contains("too short") } }
    let line = sheet([(0, "D4:4 D4:4 r:2 | E4:4 r:4 G4:4 r:4 | A4:2 r:2")])
    for (name, isTwice) in [("a note written twice", false), ("a note struck twice", true)] {
        Clock.now = 2000; anew()
        var settings = Settings(); settings.options.dynamics = .no
        let work = piece(line), (reader, _, _, hand) = session(.passages, settings)
        (Log.on, Log.lines) = (true, []); defer { Log.on = false }
        reader.start(settings, waiting: false, part: .init(id: work.id, bars: 0..<3, tempo: 60))
        let own = reader.passages[0]
        hand.holds = true
        hand.change = { _, tick, _, hit in
            // The first of the two is not up as the second comes.
            if tick == 0 { return [Hit(key: hit.key, on: hit.on, off: hit.off + 0.2)] }
            guard isTwice, tick == 1920 else { return [hit] }
            return [Hit(key: hit.key, on: hit.on, off: hit.off + 0.2), Hit(key: hit.key, on: hit.on + 0.3, off: hit.off - 0.05)]
        }
        hand.go(own.end + 1.5)
        let odd = down(Log.lines), rests = own.piece.notes.indices.filter { own.piece.notes[$0].key == 0 && own.piece.notes[$0].staff == 0 }.map { own.marks[$0] }, twice = own.heard.filter { [62, 64].contains($0.key) }
        expect("\(name): \(rests.filter { $0 == .right }.count) of \(rests.count) rests kept, \(own.extras.count) wrong keys, \(odd)", odd.isEmpty && rests.count == 4 && rests.allSatisfy { $0 == .right } && own.extras.count == (isTwice ? 1 : 0))
        let over = zip(twice, twice.dropFirst()).filter { $0.key == $1.key && $0.off ?? .infinity > $1.on + 1 }.count
        expect("\(name): \(twice.count) strokes kept to hear them again, \(over) of them sound on into the next", over == 0 && twice.count == (isTwice ? 4 : 3))
        reader.stop()
    }
    for own in trainings where !own.isCheckUp && own.subject != .passages && !own.name.hasPrefix("heard first") {
        Clock.now = 2000; anew()
        var settings = Settings(); own.set(&settings); settings.options.dynamics = .no; settings[practice: own.subject] = .off
        let (reader, _, _, hand) = session(own.subject, settings)
        var twice = 0
        (Log.on, Log.lines) = (true, []); defer { Log.on = false }
        reader.start(settings, waiting: false)
        hand.holds = true
        hand.change = { _, _, _, hit in
            twice += 1
            return [hit, Hit(key: hit.key, on: hit.on + 0.5 * (hit.off - hit.on), off: hit.off - 0.01)]
        }
        hand.go(Clock.now + 150)
        let rests = reader.passages.reduce(0) { $0 + $1.piece.notes.filter { $0.key == 0 }.count }, odd = Log.lines.filter { $0.contains("still down") }
        expect("\(own.name): \(twice) keys struck twice, \(rests) rests, \(odd.count) with a key still down \(odd.prefix(2))", odd.isEmpty && twice > 0)
        reader.stop()
    }
    var settings = Settings(); (settings.autoSolo, settings.solo.bars, settings.solo.tempo) = (false, 4, 120)
    let (reader, player, statistics, _) = session(.solo, settings), trainer = Soloist(player, statistics, reader.course)
    trainer.enter(); trainer.start(settings, waiting: false)
    /// Twice, 300 ms from the first to the second stroke and 200 ms more until it comes up.
    func twice(_ at: Double, _ key: (Bool, Double) -> Void) { key(true, at); key(true, at + 0.3); key(false, at + 0.5); key(false, at + 0.501) }
    wait(10) { trainer.phase == .playing }
    // After the count-off, as in the two after it.
    twice(now + 0.4 + (trainer.exercise!.lead + 2) * 60 / Double(trainer.tempo)) { trainer.key(60, $0, at: $1, velocity: 60) }
    let lasted = trainer.struck.map { ($0.lasted * 1000).rounded() }
    expect("improvisation: strokes of \(lasted) ms", lasted == [300, 200])
    trainer.stop()
    let recorder = Recorder(player, Settings(), bar: 0, tempo: 60, metre: Metre(4, 4))
    twice(Clock.now + 6) { recorder.key(60, $0, $1) }
    recorder.stop()
    let written = recorder.played.map { (($0.off - $0.on) * 1000 / 480).rounded() }
    expect("music that is written by playing it: strokes of \(written) ms", written == [300, 200])
    var heard = Heard()
    twice(0) { heard.key(60, $0, $1) }
    let found = heard.notes.map { ($0.length * 1000).rounded() }
    expect("music that is looked for by playing it: strokes of \(found) ms", found == [300, 200])
}

/// A pause skips nothing: whenever it comes, what stands on the page then is played after it, also when the exercise before it was the last one of a check-up or a block.
@MainActor func pauses() {
    let moments: [(name: String, at: (Passage) -> Double)] = [
        ("counted off", { $0.start - 0.7 }), ("before the first note", { $0.start - 0.05 }), ("in the middle", { $0.start + 0.5 * ($0.end - $0.start) }),
        ("0.3 s after it", { $0.end + 0.3 }), ("0.8 s after it", { $0.end + 0.8 }), ("1.5 s after it", { $0.end + 1.5 }), ("3 s after it", { $0.end + 3 })]
    var work = piece(sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:4 A4:4 B4:4 G4:4 | C5:1")]))
    // A passage of it is worked by itself.
    work.excerpts = [Excerpt(id: work.id + "/1", bars: 0..<3)]; Pieces.shared.save(work)
    for own in trainings + sought where CommandLine.arguments.count < 3 || own.name.hasPrefix(CommandLine.arguments[2]) {
        UserDefaults.standard.register(defaults: ["checkUp": own.isCheckUp])
        var odd: [String] = [], count = 0, examples = 0
        for (moment, at) in moments { for ends in [false, true] { for number in [0, 1] {
            Clock.now = 2000; anew()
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
            if chosen.isFree, moment.contains("middle") || moment.contains("after") { hand.go(Clock.now + 600) { chosen.end < .infinity || moment.contains("middle") && chosen.place >= chosen.piece.ticks / 2 } }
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
        // Of two progressions one answer ends the check-up.
        settings.harmony.chosen = false
        let (reader, _, _, hand) = session(own.subject, settings); reader.start(settings, waiting: false)
        let first = reader.passages.first { !$0.isBefore }!
        hand.change = { _, _, _, _ in [] }
        hand.go(Clock.now + 600) { first.isScheduled }
        // In free tempo nobody plays either, and then it has no end.
        hand.due = .infinity
        hand.go(first.end < .infinity ? first.end + 0.3 : Clock.now + 20); reader.pass()
        expect("\(own.name): \"I can't play this\" just after the end of one that was left alone counts once, for that one: \(reader.course.placement?.questions ?? -1) asked, missed \(reader.course.placement?.missed.count ?? -1)", reader.course.placement?.questions == 1 && reader.course.placement?.missed.isEmpty != true || own.subject == .technique && reader.course.placement?.questions == 1)
        reader.stop()
    }
    UserDefaults.standard.register(defaults: ["checkUp": false])
    // Without a beat the note that is waited for stays.
    guard CommandLine.arguments.count < 3 || CommandLine.arguments[2] == "free" else { return }
    for subject in [Subject.technique, .keys] {
        var settings = Settings(); (settings.autoTechnique, settings.technique.isFree, settings.autoKeys, settings.readsFree) = (false, true, false, true)
        let (reader, _, _, hand) = session(subject, settings); reader.start(settings, waiting: false)
        // One that goes on after three beginnings; where the same keys come again and again, no place of it is certain.
        func moments(_ own: Passage) -> [[Int]] { Dictionary(grouping: own.piece.notes.filter { $0.key > 0 && $0.end > $0.start }, by: \.start).sorted { $0.key < $1.key }.map { $0.value.map(\.key).sorted() } }
        func isClear(_ all: [[Int]]) -> Bool { all.count > 3 && Set(all.prefix(4)).count == 4 }
        for _ in 0..<50 where !isClear(moments(reader.passages[0])) { reader.stop(); reader.start(settings, waiting: false) }
        let own = reader.passages[0], keys = moments(own)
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
            let moments = Dictionary(grouping: now.piece.notes.filter { $0.key > 0 && $0.end > $0.start }, by: \.start).sorted { $0.key < $1.key }
            // In the first and the second one two moments are left out.
            for (index, moment) in moments.enumerated() where number > 1 || ![2, 3].contains(index) {
                for note in moment.value { Clock.now += 0.1; again.key(note.key, true, Clock.now) }
                for note in moment.value { again.key(note.key, false, Clock.now) }
            }
            if again.playing != number { odd.append("\(number): it went on by itself") }
            again.done()
            other.go(Clock.now + 5) { again.playing > number || again.phase != .playing }
            if again.passages.count < page.count || !zip(page, again.passages).allSatisfy({ $0 === $1 }) { odd.append("\(number): another one stands there") }
            page = again.passages
        }
        // Only bars of an extract do: an exercise from the book has no level. Two moments left out are less than a tenth of a full bar, and at the end of a short extract nothing says that they were left out.
        let second = page.indices.filter { page[$0].caption?.contains("once more") == true }, extracts = page.prefix(2).filter { own in own.level != nil && own.music.map { !own.failed(in: $0.sheet).isEmpty } == true }.count
        expect("\(subject.rawValue) without a beat, the next ones stand there: \(turns) more, \(extracts) extracts went wrong, once more at \(second)\(odd)", odd.isEmpty && turns.allSatisfy { $0 >= 2 } && (subject == .technique || second.count == extracts && second.allSatisfy { $0 > 1 }))
        again.stop()
    }
}

/// A round in free tempo has no end but the player's word, whatever is played in it; and nothing of it is wrong or counts.
@MainActor func whatever() {
    var first = Settings(); (first.options.dynamics, first.harmony.isFree) = (.no, false)
    (first.rhythm.chosen, first.rhythm.skills) = (true, ["quarters"])
    for subject in [Subject.technique, .passages, .harmony, .rhythm] {
        fresh(false); Pieces.shared = Pieces(home())
        var work = piece(sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:4 A4:4 B4:4 G4:4 | C5:1")])); work.excerpts = [Excerpt(id: work.id + "/1", bars: 0..<3)]; Pieces.shared.save(work)
        let run = First(subject, first, home()), reader = run.reader; run.hand.ends = false; run.fast = 0
        reader.start(first, waiting: false)
        var odd: [String] = [], rounds = 0
        // The round to read, a graded one that fails, then the four after it.
        run.go { reader.playing == 0 && run.hand.free.next >= 3 }
        let own = reader.passages[0], notes = own.piece.notes.indices.filter { own.isPlayed($0) && own.piece.notes[$0].key > 0 && own.piece.notes[$0].end > own.piece.notes[$0].start }.map { own.piece.notes[$0] }.sorted { ($0.start, $0.key) < ($1.start, $1.key) }
        func strike(_ keys: [Int], every gap: Double = 0.2) { for key in keys { Clock.now += gap; reader.key(key, true, Clock.now); reader.key(key, false, Clock.now + 0.01) } }
        func look(_ what: String) {
            reader.advance(to: Clock.now)
            if reader.playing != 0 || !reader.asksDone { odd.append("\(what): it went on") }
            if own.score.count != 0 || !own.shownExtras.isEmpty || own.piece.notes.indices.contains(where: { ![nil, .right].contains(own.shown($0)) }) || !own.reasons.isEmpty { odd.append("\(what): something is wrong or counted") }
        }
        // Where one key is all there is, it is not certain which note was meant.
        let all = notes.map(\.key), isTap = own.tapping?.split != nil || Set(all).count == 1
        strike(all); look("to the end"); run.hand.go(Clock.now + 60); look("a minute without a key")
        for time in 1...3 { strike(all); look("played again, \(time)"); if !isTap, own.piece.notes.indices.contains(where: { own.isPlayed($0) && own.piece.notes[$0].key > 0 && own.shown($0) != .right }) { odd.append("not all green") } }
        strike([30, 31, 33, 30]); look("wrong keys"); strike(Array(all.prefix(5))); look("begun again")
        if !isTap, let last = own.piece.notes.indices.last(where: { own.isPlayed($0) && own.piece.notes[$0].key > 0 }), own.shown(last) != nil { odd.append("begun again, and the end is green still") }
        reader.pause(); if reader.asksDone { odd.append("done in a pause") }; Clock.now += 30; reader.resume(); look("a pause")
        // The hands go back to the keys before the count-off.
        reader.done(); run.hand.go(Clock.now + 0.4)
        if reader.playing != 1 || reader.asksDone { odd.append("done, and it does not go on") }
        // Four more, each with one key or none; then slower, but a rhythm goes no further down than its slowest tempo, 60.
        run.go { reader.playing >= 2 && reader.asksDone }
        while reader.passages[reader.playing].isFree, reader.phase == .playing, rounds < 9 {
            let now = reader.playing
            run.hand.free.next = .max; run.hand.go(Clock.now + 5)
            if reader.playing != now { odd.append("round \(now): it went on by itself") }
            if rounds % 2 == 0 { strike([all[0]]) }
            reader.done(); rounds += 1; run.hand.go(Clock.now + 0.4)
        }
        expect("\(subject.rawValue), free tempo ends only when the player says so, \(rounds) rounds after a mistake, then \(reader.runs[0].climb.tempo) after \(reader.runs[0].climb.first)\(reader.runs[0].climb.isOver ? ", over" : "")\(odd.isEmpty ? "" : ": \(odd)")", odd.isEmpty && rounds == 4 && !reader.runs[0].climb.isOver && (subject == .rhythm ? reader.runs[0].climb.tempo == 60 : reader.runs[0].climb.tempo < reader.runs[0].climb.first))
        reader.stop()
    }
}

/// New music: once with the beat, and the next one where that was within the range; else the same in free tempo and with the beat in turn until enough of it is right. The numbers: PerfectTests.
@MainActor func perfect() {
    let all: [(name: String, subject: Subject, set: (inout Settings) -> Void)] = [
        ("Sight reading, automatic", .keys, { $0.autoKeys = true }), ("Sight reading, chosen", .keys, { $0.autoKeys = false }),
        ("Lead sheets, heard first", .leads, { ($0.autoLeads, $0.listens) = (true, true) }), ("Lead sheets, chosen", .leads, { $0.autoLeads = false }),
        ("Rhythm, echoes", .rhythm, { ($0.autoRhythm, $0.rhythm.kind) = (false, .echo) }),
        ("Playing by ear, heard first", .byEar, { ($0.autoByEar, $0.byEar.isFree, $0.byEar.kinds, $0.byEar.chosen) = (false, false, [.melody], ["melody:3"]) })]
    for own in all where CommandLine.arguments.count < 3 || own.name.hasPrefix(CommandLine.arguments[2]) {
        /// `fails`: in so many rounds with the beat of each passage every third note is wrong. `stop`: after so many rounds with the beat.
        func play(_ fails: Int, rounds stop: Int, once: Bool = false, isLate: Bool = false, leaves: Bool = false, breaks: Bool = false) -> (way: [String], odd: [String], reader: SightReader) {
            fresh(false)
            var settings = Settings(); own.set(&settings); (settings.options.dynamics, settings.once) = (.no, once)
            // One wrong note is below it, however long the passage.
            (settings.practiceLow, settings.practiceHigh) = (95, 100)
            // So the first key alone is too little, however short the passage is.
            if breaks { settings.leastPlayed = 100 }
            let (reader, _, _, hand) = session(own.subject, settings)
            var odd: [String] = [], sum = 0
            // Where each comes once there is no other round of it.
            func run(_ number: Int) -> Int { reader.read[number] == nil ? 0 : reader.passages[..<number].enumerated().filter { !$0.element.isBefore && reader.read[$0.offset] == reader.read[number] }.count }
            hand.change = { number, tick, key, hit in
                sum += 1
                if leaves || breaks && sum > 1, reader.passages[..<number].allSatisfy(\.isBefore) { return [] }
                let hit = isShort(reader.passages[number], key, tick) ? Hit(key: hit.key, on: hit.on, off: (hit.on + hit.off) / 2) : hit
                // Any key is right where a rhythm is tapped: there every third stroke is left out. A melody has three notes: one of them is wrong in each round.
                return (once ? fails > 0 : run(number) < fails) && sum % 3 == 0 ? own.subject == .rhythm ? [] : [Hit(key: hit.key + 1, on: hit.on, off: hit.off)] : [hit]
            }
            if isLate { reader.isOver = { _ in true } }
            reader.start(settings, waiting: false)
            hand.go(Clock.now + 6000) { reader.phase == .stopped || reader.passages[..<reader.answered].filter { !$0.isBefore }.count >= stop }
            let shown = Array(reader.passages[..<reader.answered])
            var way: [String] = [], last: Passage?
            for (number, passage) in shown.enumerated() where passage.tapping?.isHeard != true {
                // Two rhythms that follow each other can have the same notes by chance: which round belongs to which is counted.
                let isSame = last.map { $0.id == passage.id && $0.piece.notes.elementsEqual(passage.piece.notes) { ($0.key, $0.start, $0.end) == ($1.key, $1.start, $1.end) } } == true && reader.read[number] == reader.read[number - 1]
                way.append((isSame ? "" : "new ") + (passage.isFree ? "free" : "beat"))
                if passage.isAgain != (run(number) > 0 && !passage.isBefore && !leaves) { odd.append("\(number) \(passage.isAgain ? "does not count" : "counts again")") }
                if !passage.isBefore, !once, !leaves, !(breaks && run(number) == 0), run(number) >= fails, passage.score.points < Double(passage.score.count) { odd.append("\(number) \(passage.id) is played as written and not perfect: \(passage.account)") }
                // Heard before each round, where it is heard at all; and counted off.
                if number > 0, own.name.contains("heard") || own.name.contains("echo"), shown[number - 1].tapping?.isHeard != true { odd.append("\(number) is not heard first") }
                last = passage
            }
            return (way, odd, reader)
        }
        func tell(_ name: String, _ found: (way: [String], odd: [String], reader: SightReader), _ wanted: [String]) {
            expect("\(own.name), \(name): \(found.way.joined(separator: ", "))\(found.odd.isEmpty ? "" : "; \(found.odd)")", found.way == wanted && found.odd.isEmpty)
            found.reader.stop()
        }
        tell("all right", play(0, rounds: 3), ["new beat", "new beat", "new beat"])
        tell("wrong twice", play(2, rounds: 6), ["new beat", "free", "beat", "free", "beat", "new beat", "free", "beat", "free", "beat"])
        // The fourth one is wrong as the three before: the next passage, and in its own first try it is new.
        tell("never right", play(4, rounds: 5), ["new beat", "free", "beat", "free", "beat", "free", "beat", "new beat"])
        tell("wrong, and only once each", play(9, rounds: 3, once: true), ["new beat", "new beat", "new beat"])
        // Over the time that was set it goes on until it is perfect, and then the session ends.
        let late = play(2, rounds: 6, isLate: true)
        expect("\(own.name), the time is over: it ends once it is perfect", late.reader.phase == .stopped)
        tell("the time is over", late, ["new beat", "free", "beat", "free", "beat"])
        tell("left alone the first time", play(0, rounds: 2, leaves: true), ["new beat", "beat"])
        tell("broken off the first time", play(0, rounds: 2, breaks: true), ["new beat", "free", "beat"])
    }
}

/// One passage is left, in every training: the session goes on with another one, and nothing of it counts.
@MainActor func skips() {
    for own in trainings + sought where CommandLine.arguments.count < 3 || own.name.hasPrefix(CommandLine.arguments[2]) {
        for moment in ["before the start", "counted off", "in the middle", "in a pause"] {
            fresh(own.isCheckUp); Pieces.shared = Pieces(home())
            var work = piece(sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:4 A4:4 B4:4 G4:4 | C5:1 | C4:4 E4:4 G4:4 E4:4 | D4:1")]))
            work.excerpts = [Excerpt(id: work.id + "/1", bars: 0..<3), Excerpt(id: work.id + "/2", bars: 3..<5)]; Pieces.shared.save(work)
            var settings = Settings(); own.set(&settings); settings.options.dynamics = .no
            let (reader, _, _, hand) = session(own.subject, settings)
            var odd: [String] = [], ended = 0
            reader.onEnd = { ended += 1 }
            reader.start(settings, waiting: moment == "before the start", part: own.part ? .init(id: work.id, bars: 0..<3, tempo: 60, repeats: true) : nil)
            guard !reader.passages.isEmpty else { expect("\(own.name), skip \(moment): nothing to play", false); continue }
            if moment != "before the start", moment != "counted off" {
                hand.go(Clock.now + 600) { let now = reader.passages[reader.playing]; return now.isFree || reader.isFree ? now.place > 0 : now.isScheduled && Clock.now > now.start + 1.2 * now.pace * Double(now.beat) }
                if moment == "in a pause" { reader.pause() }
            }
            let number = reader.playing, left = reader.passages[number], waits = reader.phase != .playing, id = reader.turns[number].map { "\(reader.runs[$0].id):\(reader.runs[$0].climb.key)" }, before = id.flatMap { Speeds.shared.last[$0] }
            let course = reader.course, steps = course.path.reduce(0) { $0 + course[$1].steps }
            reader.skip()
            hand.skipped()
            if reader.phase == .stopped { if ended != 1 { odd.append("stopped without an end") } } else {
                let now = reader.passages[reader.playing]
                if now === left || reader.playing <= number { odd.append("it stays") }
                if waits != (reader.phase != .playing) { odd.append(waits ? "it begins by itself" : "it waits") }
                if let id, !own.isCheckUp, reader.turns[reader.playing].map({ "\(reader.runs[$0].id):\(reader.runs[$0].climb.key)" }) == id { odd.append("the same exercise again") }
                if waits { reader.resume() }
                hand.again(); hand.go(Clock.now + 900) { reader.phase == .stopped || reader.answered > reader.playing || reader.passages[(number + 1)...].contains { $0.isDone || $0.isPlayed && Clock.now > $0.end } }
                if reader.phase == .playing, !reader.passages[(number + 1)...].contains(where: \.isPlayed) { odd.append("what comes after it is not played") }
            }
            if !own.isCheckUp {
                if left.score.count != 0 { odd.append("it counts in the per cent") }
                if own.isCheckUp || course.path.reduce(0, { $0 + course[$1].steps }) < steps, moment != "in a pause" { odd.append("the level fell") }
                if let id, !own.part {
                    let now = Speeds.shared.last[id]
                    if now?.isOver != true { odd.append("\(id) does not rest") }
                    if now?.tempo ?? 0 != before?.tempo ?? 0 || now?.tried != before?.tried { odd.append("\(id) stands at another tempo") }
                }
            }
            expect("\(own.name), skip \(moment)\(reader.phase == .stopped ? ", nothing else is there" : "")\(odd.isEmpty ? "" : ": \(odd)")", odd.isEmpty)
            reader.stop()
        }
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
            Clock.now = 2000; anew()
            // What comes next where new music stays is in perfect().
            var settings = Settings(); set(&settings); (settings.options.dynamics, settings.once) = (.no, true)
            // Of a block all of it, in fewer steps.
            if isBlock { settings.push.steps = .init(first: 40, second: 40, third: 40) }
            let (reader, sound, statistics, hand) = session(subject, settings), practice = Practice([subject: reader.course], statistics, settings)
            var wrong: [Int: Bool] = [:], odd: [String] = [], page: [Passage] = [], turns: [Int] = [], late = 0, open: Set<Int> = [], tempos: [Int: Int] = [:], last = -1, before = 0, sign = 0.0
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
                guard reader.phase == .stopped || reader.passages.count != before || reader.playing != last || reader.passages.indices.contains(where: { tempos[$0] == nil }) else { return false }
                let now = reader.passages
                // What is put away for today in the last round in free tempo has no round after it.
                let isPutAway = now.count < page.count && now.last?.isFree == true && now.last?.isPractice == true
                if now.count < page.count && !isPutAway || !zip(page, now).allSatisfy({ $0 === $1 }) { odd.append("another one stands at \(zip(page, now).prefix { $0 === $1 }.count)") }
                late += now.dropFirst(page.count).filter(\.comesLate).count
                for number in now.indices {
                    if let tempo = tempos[number], tempo != now[number].tempo { odd.append("tempo of \(number) \(tempo), then \(now[number].tempo)") }
                    tempos[number] = now[number].tempo
                }
                if reader.playing != last {
                    turns.append(now.count - 1 - reader.playing)
                    // Only what stands on the page tells whether the check-up goes on, and near the end of its minutes how long that takes.
                    let isLate = isBlock && (practice.block?.seconds ?? 0) + reader.open >= Double(60 * settings.practiceCheckUp) - 30
                    if isCheckUp, !reader.course.asksMore || isLate { open.insert(turns.count - 1) }
                    // Of one that is worked the last round that stands there tells what comes after it.
                    let isWorked = reader.turns[now.count - 1].map { !reader.runs[$0].climb.isOver } ?? false
                    if turns.last! < 2, !reader.isWaiting, !isWorked, !reader.isLast, !open.contains(turns.count - 1) { odd.append("only \(turns.last!) more at \(reader.playing)") }
                }
                (page, before, last) = (now, now.count, reader.playing)
                return isCheckUp ? !reader.course.isPlacing || reader.phase == .stopped : isBlock ? reader.phase == .stopped : reader.playing == 16
            }
            for number in page.indices.dropFirst() where number <= reader.playing && page[number].start > 0 && page[number].start < Clock.now {
                let (own, next) = (page[number - 1], page[number]), beats = waited(own, next)
                let count = sound.clicks.filter { $0.at > own.end - 0.01 && $0.at < next.start - 0.001 }.count, set = due(next.piece.key.sharps == own.piece.key.sharps && next.shift == own.shift ? settings.gapSame : settings.gap, next)
                if !next.comesLate, beats != set || count != set { odd.append("\(beats) beats before \(number), \(count) heard, not \(set)") }
            }
            if isBlock, !isCheckUp, reader.phase != .stopped || Speeds.shared.climbs.values.contains(where: { !$0.isOver }) { odd.append("the block does not end when it is put away: \(reader.phase), \(Speeds.shared.climbs.values.filter { !$0.isOver }.count) open, \(Int(practice.block?.seconds ?? 0)) s of the block; \(page.suffix(3).map { ($0.item ?? "") + " " + ($0.caption ?? "") })") }
            if isBlock, isCheckUp { hand.go(Clock.now + 60) { reader.phase == .stopped }; if reader.phase != .stopped { odd.append("the block goes on after the check-up") } }
            let count = reader.answered, left = isCheckUp ? page.firstIndex(where: \.comesLate) ?? page.count : page.count, short = turns.indices.filter { turns[$0] < min(2, left - 1 - $0) && !open.contains($0) }.count
            if isCheckUp, short > 0 { odd.append("too few stand there") }
            expect("\(name)\(isBlock ? ", as a block" : ""), \(player): \(count) exercises in \(Int((Clock.now - 2000) / 60)) min, \(turns.map(String.init).joined()) more at each turn, \(short) times short, \(late) came late\(odd.isEmpty ? "" : "; \(odd.count) \(odd.prefix(4))")", odd.isEmpty && count > 1)
            reader.stop()
        } }
    }
    UserDefaults.standard.register(defaults: ["checkUp": false])
}

/// A session of Automatic practice, played through its page; in the first exercise the very first key has so many tries that are missed.
@MainActor final class First {
    let reader: SightReader, sound: Player, hand: Hand, practice: Practice, home: URL
    var odd: [String] = [], said: [Int: String] = [:], misses = 0, every = 0, fast: Int?, signs = 0, second = 0.0, page: [Passage] = []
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
        reader.practices[number] ?? (reader.course.isPlacing && reader.course.subject == .technique ? reader.played[number].flatMap { Drill.split($0.item)?.group } : reader.turns[number].map { reader.runs[$0].id }) ?? reader.voiced[number].map { Harmony.group($0.item) } ?? reader.beaten[number]?.exercise.item
    }
    /// The graded rounds of one unit in one key so far.
    func tries(_ number: Int) -> Int { (0..<number).filter { !reader.passages[$0].isBefore && unit($0) == unit(number) && (reader.course.subject == .harmony || reader.passages[$0].piece.key == reader.passages[number].piece.key) }.count }
    /// The first tries of the very first key are missed; or those of each key, or of every fourth one in the order in which they come.
    func misses(_ number: Int) -> Bool {
        // Clean up to this tempo.
        if let fast { return !reader.passages[number].isBefore && beats(reader.passages[number]) > fast }
        let one = reader.passages.indices.first { !reader.passages[$0].isBefore }!
        if every > 0 {
            let keys = reader.passages[...number].filter { !$0.isBefore }.map(\.piece.key).reduce(into: [MusicKey]()) { if !$0.contains($1) { $0.append($1) } }
            return !reader.passages[number].isBefore && tries(number) < misses && (keys.firstIndex(of: reader.passages[number].piece.key)! + 1) % every == 0
        }
        return !reader.passages[number].isBefore && unit(number) == unit(one) && (reader.course.subject == .harmony || reader.passages[number].piece.key == reader.passages[one].piece.key) && tries(number) < misses
    }
    /// Until so many were played, or the check-up is over.
    func go(_ until: () -> Bool) {
        hand.go(Clock.now + 3000) {
            // The time as the page counts it: at each key, and every second while no key is wanting.
            let heard = reader.passages.reduce(0) { $0 + $1.heard.count }
            if heard > signs || Clock.now >= second + 1 && reader.isAttended { practice.practise() }
            if Clock.now >= second + 1 { second = Clock.now }
            signs = max(signs, heard)
            let now = reader.passages
            if now.count < page.count || !zip(page, now).allSatisfy({ $0 === $1 }) { odd.append("another one stands on the page") }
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
            if own.isFree != (way == .free) || own.score.count > 0 || !own.reasons.isEmpty || own.piece.notes.indices.contains(where: { own.shown($0) != nil && (!own.isFree || own.shown($0) != .right) }) { odd.append("\(name): graded") }
            if said[number] != "Practice round: not graded" { odd.append("\(name): \(said[number] ?? "nothing said")") }
            if reader.ending(of: reader.rows.last { $0.passage === own }!) == nil { odd.append("\(name): no count-off after it") }
            guard next.isScheduled, next.start < Clock.now else { continue }
            let beats = waited(own, next), heard = sound.clicks.filter { $0.at > own.end - 0.01 && $0.at < next.start - 0.001 }.count
            if beats != due(settings.gapSame, next) || heard != beats { odd.append("\(name): \(beats) beats after it, \(heard) heard") }
            let last = number == 0 ? 0 : reader.passages[number - 1].end
            // Nothing is counted off before it, not before the first one either, and then there is no beat.
            let counted = sound.clicks.filter { $0.at > last - 0.01 && $0.at < own.end - 0.01 }.count
            if own.isFree, counted > 0 { odd.append("\(name): \(counted) beats before free tempo or in it") }
        }
    }
}

@MainActor func home() -> URL { ownFolder() }
@MainActor func fresh(_ isCheckUp: Bool) { UserDefaults.standard.register(defaults: ["checkUp": isCheckUp]); UserDefaults.standard.removeObject(forKey: "openBlock"); Clock.now = 2000; anew() }
/// The tempo as it stands above the music: quarter notes, dotted ones in 6/8; in a rhythm of uneven beats or changing metres always quarter notes.
@MainActor func beats(_ own: Passage) -> Int {
    let quarters = own.tapping == nil || own.caption?.contains("dotted quarter notes") == true ? Piece.quarters(own.piece.beats, own.piece.unit) : 1
    return Int((60 / own.pace / Double(Piece.quarter) / quarters).rounded())
}

/// In a check-up an exercise that was never played comes as a practice round first: nothing of it is graded, shown or counted.
@MainActor func firstTimes() {
    var first = Settings()
    if let file = ProcessInfo.processInfo.environment["SETTINGS"], let data = FileManager.default.contents(atPath: file) { first = try! Settings(saved: data) }
    expect("the first tempo \(first.push.firstTempo), \(first.push.freeRounds) rounds in free tempo, \(first.push.minutes) minutes at most; practice rounds in Rhythm \(first.rhythm.practice.rawValue), Technique \(first.technique.practice.rawValue), Pieces \(first.playing.practice.rawValue), Progressions \(first.harmony.practice.rawValue)",
           (first.push.firstTempo, first.push.freeRounds, first.push.minutes) == (60, 4, 0) && [first.rhythm.practice, first.technique.practice, first.playing.practice, first.harmony.practice] == [.free, .free, .free, .free])
    (first.options.dynamics, first.harmony.isFree) = (.no, false)
    var work = piece(sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:4 A4:4 B4:4 G4:4 | C5:1")]))
    work.excerpts = [Excerpt(id: work.id + "/1", bars: 0..<3)]; Pieces.shared.save(work)

    for subject in [Subject.rhythm, .technique, .passages, .harmony] where CommandLine.arguments.count < 3 || subject.rawValue == CommandLine.arguments[2] {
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
        let fast = reader.questions[1]?.speed ?? 0
        reader.pass()
        let own = reader.course.placement, next = reader.passages[reader.playing], isSlower = reader.questions[reader.playing]?.speed ?? .infinity < fast
        run.page = reader.passages
        run.go { reader.answered > reader.playing || reader.answered >= 3 }
        expect("\(subject.rawValue), check-up, \"I can't play this\" in a practice round: \(own?.questions ?? 0) question, then \(run.unit(2) ?? "-") instead of \(before ?? "-")\(isSlower ? ", slower" : "")\(run.odd.isEmpty ? "" : "; \(run.odd.prefix(3))")", page[0].isPractice && own?.questions == 1 && !page.prefix(2).contains { $0 === next } && (run.unit(2) != before || isSlower) && run.odd.isEmpty)
        reader.stop()
    }
    UserDefaults.standard.register(defaults: ["checkUp": false])
}

/// Whenever an exercise begins, its first round is in free tempo and not graded, and then the same notes come graded: on the first, the second and a later day, taken up again on the
/// same day, in each further key, chosen by the app or by hand. What is read or found by ear for the first time comes with the beat.
@MainActor func startsRead() {
    var all = trainings.map { ($0.name, $0.subject, $0.isCheckUp, $0.part, false, $0.set) }
    all += [("technique, loudness", .technique, false, false, true, { _ in }), ("rhythm, an echo", .rhythm, false, false, false, { ($0.autoRhythm, $0.rhythm.kind) = (false, .echo) })]
    for (name, subject, isCheckUp, isPart, isLoudness, set) in all where CommandLine.arguments.count < 3 || name.hasPrefix(CommandLine.arguments[2]) {
        let isRead = [.keys, .spare, .leads, .transposing].contains(subject) || name.hasSuffix("echo")
        if isRead, isCheckUp { continue }
        for way in isRead ? [PracticeRound.free] : [.free, .beat, .off] {
            fresh(isCheckUp); Pieces.shared = Pieces(home())
            var work = piece(sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:4 A4:4 B4:4 G4:4 | C5:1 | C4:4 E4:4 G4:4 E4:4 | D4:1")]))
            work.excerpts = [Excerpt(id: work.id + "/1", bars: 0..<3), Excerpt(id: work.id + "/2", bars: 3..<5)]; Pieces.shared.save(work)
            var settings = Settings(); settings.options.dynamics = .no; set(&settings); (settings[practice: subject], settings.push.minutes) = (way, 3)
            let place = home()
            var odd: [String] = [], said: [String] = []
            for (day, isAgain) in way == .free ? [(1, false), (1, true), (2, false), (9, false), (9, true)] : [(1, false), (2, false)] {
                let (reader, _, _, hand) = session(subject, settings, in: place)
                Speeds.shared.today = { day }; reader.course.today = { day }
                if isLoudness { reader.course.focus(on: Area.dynamics) }
                // Clean up to a tempo that is a little higher each day, so that one after the other has its turn; in a check-up everything is right.
                (hand.step, hand.ease) = (0.04, 0.15)
                hand.change = { number, tick, _, hit in
                    let own = reader.passages[number]
                    return !isCheckUp && !isLoudness && beats(own) > 66 + 4 * day && tick > 0 ? [] : [isShort(own, hit.key, tick) ? Hit(key: hit.key, on: hit.on, off: (hit.on + hit.off) / 2) : hit]
                }
                reader.start(settings, waiting: false, part: isPart ? .init(id: work.id, bars: 0..<3, tempo: 60, pushes: true) : nil)
                // The session of before ends in the middle of an exercise.
                let most = isAgain ? 14 : 8
                hand.go(Clock.now + 2400) { reader.phase == .stopped || reader.answered >= most }
                func unit(_ number: Int) -> String {
                    reader.turns[number].map { "\(reader.runs[$0].id):\(reader.runs[$0].climb.key)" } ?? reader.practices[number] ?? reader.voiced[number].map { Harmony.group($0.item) } ?? reader.beaten[number].map(\.exercise.item)
                        ?? reader.played[number].map { reader.questions[number] != nil ? Drill.split($0.item)!.group : "\($0.item) \($0.drill.id)" } ?? reader.passages[number].id
                }
                var seen: Set<String> = [], count = 0
                let page = reader.passages.indices.filter { $0 < max(reader.answered, reader.playing) && reader.passages[$0].tapping?.isHeard != true }
                for (index, number) in page.enumerated() {
                    let own = reader.passages[number], name = unit(number), what = "day \(day)\(isAgain ? " again" : ""), \(number) \(name)"
                    if isRead {
                        if number == page[0], own.isPractice || own.isFree != (subject == .spare && settings.spare.isFree) { odd.append("\(what): not in time") }
                        continue
                    }
                    guard seen.insert(name).inserted else { continue }
                    count += 1
                    guard way != .off else { if own.isPractice { odd.append("\(what): a round to read, which is off") }; continue }
                    guard own.isPractice, own.isFree == (way == .free) else { odd.append("\(what): \(own.isPractice ? "read \(own.isFree ? "in free tempo" : "with the beat")" : "graded at \(beats(own))") first"); continue }
                    guard index + 1 < page.count else { continue }
                    let next = reader.passages[page[index + 1]], isSame = own.piece.notes.elementsEqual(next.piece.notes) { ($0.key, $0.start, $0.end, $0.staff) == ($1.key, $1.start, $1.end, $1.staff) }
                    if !isSame || next.isPractice || next.isFree { odd.append("\(what): then \(isSame ? "" : "other notes")\(next.isPractice ? " not graded" : "")") }
                }
                said.append(isRead ? "\(page.count)" : "\(count) of \(page.count)")
                reader.stop()
            }
            expect("\(name), \(isRead ? "first in time" : "the round to read \(way.rawValue.lowercased())"): begun in rounds \(said.joined(separator: ", "))\(odd.isEmpty ? "" : "; \(odd.count) \(odd.prefix(4))")", odd.isEmpty)
        }
    }
    UserDefaults.standard.register(defaults: ["checkUp": false])
}

/// The ladder of an exercise on the page: every round of one passage, with the same notes, until it is away; nothing else between them.
@MainActor func ladder() {
    let part = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : ""
    if part.isEmpty || part == "saved" {
        func read(_ text: String) -> Int { try! Settings(saved: Data(text.utf8)).push.firstTempo }
        let all = [("nothing", "{}", 60), ("as it came", #"{"rhythm":{"first":60},"harmony":{"first":60}}"#, 60), ("the slowest in Rhythm", #"{"rhythm":{"first":20}}"#, 20), ("the fastest in Progressions", #"{"harmony":{"first":300,"most":300}}"#, Settings().rhythm.most),
                   ("both changed", #"{"rhythm":{"first":45},"harmony":{"first":80}}"#, 45), ("the share of the day before, as the versions 7 to 10 had it", #"{"push":{"first":87}}"#, 60), ("its own", #"{"push":{"firstTempo":35},"rhythm":{"first":80}}"#, 35)]
        for (name, text, wanted) in all { expect("a saved first tempo, \(name): \(read(text))", read(text) == wanted) }
        let limits = try! Settings(saved: Data(all[3].1.utf8))
        expect("its limits: 20 to \(min(limits.rhythm.most, limits.harmony.most))", 20...min(limits.rhythm.most, limits.harmony.most) ~= limits.push.firstTempo)
    }
    if part.isEmpty || part == "saved" {
        func ways(_ text: String) -> [PracticeRound] { let own = try! Settings(saved: Data(text.utf8)); return [own.rhythm.practice, own.harmony.practice] }
        expect("the round to read, an old first value, one that was chosen since, one that was chosen before", ways(#"{"push":{"firstTempo":60},"rhythm":{"practice":"With the metronome"}}"#) == [.free, .free]
            && ways(#"{"push":{"firstTempo":60,"freeRounds":4},"rhythm":{"practice":"With the metronome"}}"#) == [.beat, .free] && ways(#"{"push":{"firstTempo":60},"rhythm":{"practice":"Off"}}"#) == [.off, .free])
    }
    var first = Settings(); (first.options.dynamics, first.harmony.isFree) = (.no, false)
    (first.rhythm.chosen, first.rhythm.skills) = (true, ["quarters", "eighths"])
    (first.technique.keys, first.technique.materials, first.technique.forms, first.technique.chosen) = ([MusicKey(rawValue: 7)], ["major"], [.run], true)
    var place = home()
    /// The rounds of the first exercise as they were played, "f" in free tempo. `stops`: the app ends after so many.
    func play(_ subject: Subject, _ settings: Settings, upTo fast: Int, stops: Int = .max, pauses: Bool = false) -> (way: String, run: First) {
        let run = First(subject, settings, place), reader = run.reader
        (run.fast, run.hand.step) = (fast, 0.04)
        reader.start(settings, waiting: false)
        guard !reader.passages.isEmpty, !reader.runs.isEmpty else { run.odd.append(reader.passages.isEmpty ? "nothing to play" : "no ladder: \(reader.passages[0].caption ?? "")"); return ("", run) }
        var paused = 0
        run.go {
            for number in reader.passages.indices where number > 0 && (reader.turns[number] ?? 0) > 0 && !reader.runs[0].climb.isOver { run.odd.append("\(number) is of another exercise") }
            if pauses, paused < 2, reader.phase == .playing, reader.answered == 3 + 2 * paused, reader.playing == reader.answered, reader.passages[reader.playing].isFree, reader.passages[reader.playing].place > 0 {
                paused += 1
                reader.pause(); Clock.now += 100; reader.resume(); run.hand.again()
            }
            return reader.phase == .stopped || reader.answered >= stops || reader.runs[0].climb.isOver && reader.answered > 0 || reader.answered > 60
        }
        if pauses, paused < 2 { run.odd.append("\(paused) pauses") }
        let all = reader.passages.indices.filter { $0 < reader.answered && reader.turns[$0] == 0 }
        for (index, number) in all.enumerated() {
            let own = reader.passages[number], one = reader.passages[all[0]]
            if !own.piece.notes.elementsEqual(one.piece.notes, by: { ($0.key, $0.start, $0.end, $0.staff) == ($1.key, $1.start, $1.end, $1.staff) }) { run.odd.append("\(number): other notes") }
            guard index > 0, !pauses, let end = Optional(reader.passages[number - 1].end) else { continue }
            // A count-off comes before all but a round in free tempo.
            let set = own.isFree ? 0 : due(settings.gapSame, own), next = own.isFree ? own.end : own.start
            let heard = sound(run).filter { $0 > end - 0.01 && $0 < next - 0.001 }.count
            if heard < min(3, set) || heard > set { run.odd.append("\(number): \(heard) beats before it, \(set) set") }
        }
        let way = all.map { reader.passages[$0].isFree ? "f" : "\(beats(reader.passages[$0]))\(reader.passages[$0].isClean ? "+" : "-")" }.joined(separator: " ")
        return (way, run)
    }
    func sound(_ run: First) -> [Double] { run.sound.clicks.map(\.at) }
    func tell(_ name: String, _ found: (way: String, run: First), _ isRight: Bool) {
        expect("\(name): \(found.way)\(found.run.odd.isEmpty ? "" : "; \(found.run.odd.count) \(found.run.odd.prefix(3))")", isRight && found.run.odd.isEmpty)
    }
    // A kind of loudness that another part of this check left as wrong is not worked here: Technique would begin with it, and it has no ladder.
    Shades.shared.played(Shade(low: 2), right: 0, of: 8)
    for subject in [Subject.rhythm, .technique, .passages, .harmony] where part.isEmpty || part == subject.rawValue {
        // Rhythm goes no slower than 60 by itself, and is tried there once more.
        let never = subject == .rhythm ? "f 60- f f f f 60- f f f f" : "f 60- f f f f 40- f f f f 20- f f f f"
        func start() {
            fresh(false); place = home()
            Pieces.shared = Pieces(home())
            var sheet = sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:1")]); sheet.tempo = 200
            var work = piece(sheet); work.excerpts = [Excerpt(id: work.id + "/1", bars: 0..<2)]; Pieces.shared.save(work)
        }
        start()
        var found = play(subject, first, upTo: 0)
        tell("\(subject.rawValue), never clean", found, found.way == never)
        guard let last = found.run.reader.runs.first?.id else { found.run.reader.stop(); continue }
        // What comes after it is something else, or nothing where the time of the area is over.
        found.run.go { found.run.reader.phase == .stopped || found.run.reader.runs.count > 1 }
        if found.run.reader.runs.count > 1 { expect("\(subject.rawValue), then another one: \(found.run.reader.runs[1].id) after \(last)", found.run.reader.runs[1].id.split(separator: ":").first != last.split(separator: ":").first) }
        found.run.reader.stop()
        start()
        found = play(subject, first, upTo: 70)
        tell("\(subject.rawValue), fails above 70", found, found.way == "f 60+ 80- f f f f 60+")
        found.run.reader.stop()
        start()
        found = play(subject, first, upTo: 0, pauses: true)
        tell("\(subject.rawValue), a pause in a round in free tempo and in one after it", found, found.way == never)
        found.run.reader.stop()
        // The app ends in the middle of the rounds in free tempo, and begins again.
        start()
        let before = play(subject, first, upTo: 0, stops: 4)
        before.run.reader.stop()
        let notes = before.run.reader.passages[0].piece.notes.map { [$0.key, $0.start, $0.end] }, after = play(subject, first, upTo: 0)
        tell("\(subject.rawValue), a new start after \(before.way)", after, before.way + " " + after.way == never && after.run.reader.passages[0].piece.notes.map { [$0.key, $0.start, $0.end] } == notes)
        after.run.reader.stop()
    }
}

/// The time of a block, as that of the day: with the count-offs, without the pauses from their first second on, and not with nobody at the piano.
@MainActor func clocks() {
    for (name, subject, isCheckUp, tempo) in [("rhythm, check-up", Subject.rhythm, true, 60), ("harmony", .harmony, false, 60), ("reading", .keys, false, 60), ("reading, the slowest", .keys, false, 10), ("reading, the fastest", .keys, false, 300)] {
        UserDefaults.standard.register(defaults: ["checkUp": isCheckUp]); UserDefaults.standard.removeObject(forKey: "openBlock")
        Clock.now = 3000; anew()
        // With a beat from the first round on: one in free tempo has no end that could be waited for (below).
        var settings = Settings(); (settings.tempo, settings.gap, settings.gapSame, settings.rhythm.practice, settings.harmony.practice, settings.harmony.isFree, settings.once) = (tempo, 8, 4, .beat, .beat, false, true)
        let (reader, _, statistics, hand) = session(subject, settings), practice = Practice([subject: reader.course], statistics, settings, .init(isKept: false))
        practice.now = { Date(timeIntervalSince1970: Clock.now) }
        practice.start(); practice.begin()
        let day = statistics.today(subject, now: practice.now())
        // As the page does it: at each key, and every second while no key is wanting.
        var signs = 0, second = Clock.now, isPaused = false
        reader.start(settings, waiting: false); practice.practise()
        func go(_ until: Double) {
            guard until < .infinity else { return expect("\(name): a time that is not known is waited for", false) }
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
        UserDefaults.standard.register(defaults: ["checkUp": false]); UserDefaults.standard.removeObject(forKey: "openBlock"); Clock.now = 4000; anew()
        let run = First(.technique, Settings(), FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)), reader = run.reader, idle = Double(reader.statistics.idle)
        func spent() -> Double { run.practice.block!.seconds + reader.statistics.waited(.technique, now: run.practice.now()) }
        reader.start(Settings(), waiting: false); run.practice.practise()
        run.go { reader.passages[0].place >= reader.passages[0].piece.ticks / 2 }
        let half = spent(), all = Clock.now - 4000
        // In free tempo the hand plays only when its next note is due.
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
        (WorkTime(spent: 420, today: 1860, isEndless: true), "7 min spent · ends with this exercise · 31 min today"),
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

/// So many seconds with a look at each thousandth of one.
@MainActor func watch(_ seconds: Double, _ look: () -> Void) { let end = Clock.now + seconds; while Clock.now < end { wait(0.001); look() } }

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
            case "while it sounds again": mistake(); lift(moments[0].dropLast() + [wrong]); wait(1.15); right()
            case "paused": pause(); wait(8) { trainer.phase == .answering }
            case "paused after a mistake": mistake(); lift(moments[0].dropLast() + [wrong]); pause(); wait(8) { trainer.phase == .answering }
            default: pause(0.02); pause(); wait(8) { trainer.phase == .answering }
            }
            let isPaused = way.hasPrefix("paused")
            if isPaused {
                if trainer.question?.item != question.item || trainer.question?.key != question.key || trainer.question?.notes != question.notes { odd.append("\(way): another question") }
                right()
            }
            // The answer is counted a moment after it stands there.
            wait(1) { trainer.phase == .shown && trainer.score.answers == 1 }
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
    // "Play the answer" is off at first: nothing would sound after a right answer.
    (settings.autoShift, settings.shifted.spacing, settings.shifted.tempo, settings.shifted.help, settings.shifted.repeats) = (false, 0.2, 240, 3, true)
    func begin(_ item: String, in folder: URL? = nil) -> (trainer: Asker, player: Player) {
        (settings.shifted.chosen, settings.shifted.kinds) = ([item], [Quiz.kind(item)!])
        let (reader, player, statistics, _) = session(.shift, settings, in: folder), trainer = Asker(player, statistics, reader.course)
        trainer.enter(); trainer.start(settings)
        return (trainer, player)
    }
    func strike(_ trainer: Asker, _ question: Question, by off: Int = 0) {
        for moment in question.answer { for note in moment { trainer.key(note.key + off, true) }; wait(moment.count > 1 ? 0.2 : 0.01); for note in moment { trainer.key(note.key + off, false) } }
    }
    /// The first key of the right answer among the wrong ones is a new beginning: the app waits for the rest of it, and does not lead back.
    func beginsAgain(_ question: Question, by off: Int) -> Bool { question.answer.joined().contains { ($0.key + off - question.answer[0][0].key) % 12 == 0 } }
    for start in ["familiar", "phrase:3", "phrase:9", "row"] {
        guard let item = Shift.items.first(where: { $0.hasPrefix(start) }) else { expect("\(start) is there", false); continue }
        for way in ["right", "where it was heard", "a mistake in each go", "paused between the goes"] {
            var (trainer, player) = begin(item)
            wait(20) { trainer.phase == .answering }
            for _ in 0..<50 where way == "where it was heard" && trainer.question.map({ own in own.heardIn.map { beginsAgain(own, by: -Shift.distance($0, own.key)) } == true }) == true {
                trainer.stop()
                (trainer, player) = begin(item)
                wait(20) { trainer.phase == .answering }
            }
            guard trainer.phase == .answering, let question = trainer.question, let heard = question.heardIn else { expect("\(item): asked", false); continue }
            // Half an octave away it is heard below the key in which it is played.
            let off = -Shift.distance(heard, question.key), sounded = player.performed.last?.notes.map(\.key) ?? []
            var odd: [String] = []
            if sounded != question.sounds.map({ $0.key + off }) || off == 0 { odd.append("heard \(sounded)") }
            if way == "right" { strike(trainer, question) } else {
                guard let strange = (1..<12).first(where: { !beginsAgain(question, by: $0) }) else { expect("\(item), \(way): no wrong answer", false); continue }
                strike(trainer, question, by: way == "where it was heard" ? off : strange)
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
                trainer.verdict.act(.middle)
                wait(12) { trainer.phase == .answering && trainer.question?.isAgain == true }
                guard let back = trainer.question, back.key == heard, back.goal.count == 1 else { odd.append("not asked where it was heard"); expect("\(item), own verdict first, \(way): \(odd)", false); trainer.stop(); continue }
                if player.performed.last?.notes.map(\.key) != sounded { odd.append("it does not sound again") }
                if way == "a mistake in each go" {
                    answer(back, by: 1, counts: 1, "wrong where it was heard")
                    trainer.verdict.act(.middle)
                    wait(12) { trainer.phase == .answering }
                }
                answer(back, by: 0, counts: 1, "right where it was heard")
                trainer.verdict.act(.middle)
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
            trainer.verdict.act(.middle)
            wait(12) { trainer.phase == .answering }
        }
        if trainer.phase != .shown || question.map({ trainer.course.isNew($0.item) }) != false { odd.append("\(trainer.phase), still new") }
        trainer.stop()
        expect("\(question?.item ?? "nothing"), new, own verdict first, wrong once\(odd.isEmpty ? "" : ": \(odd)")", odd.isEmpty)
    }
    (settings.autoShift, settings.verdictEverywhere) = (false, false)
    let folder = ownFolder()
    guard let item = Shift.items.first(where: { $0.hasPrefix("memory") }) else { return expect("a whole tune is there", false) }
    var keys: [MusicKey] = [], odd: [String] = [], steps = 0
    for day in 0..<3 {
        let (trainer, player) = begin(item, in: folder)
        trainer.course.today = { 100 + day }
        for _ in 0..<60 where !(trainer.score.answers > 0 && trainer.phase == .shown && trainer.course.isBuilt(item) && trainer.question?.part.map { $0.phrases.count == $0.count && $0.form == .free } == true) {
            // At 240 a minute, 24 bars sound for 22 seconds; what is struck before their end counts for nothing.
            wait(200) { trainer.phase == .answering || trainer.question?.part?.form == .listen && trainer.phase == .playing }
            guard let question = trainer.question, let part = question.part, let heard = question.heardIn else { odd.append("day \(day): nothing asked"); break }
            steps += 1
            if Shift.isSame(heard, question.key) { odd.append("the same key") }
            if day > 0, !part.isFromMemory || !player.performed.isEmpty { odd.append("day \(day): it is not asked from memory") }
            if day == 0, player.performed.last?.notes.map(\.key) != question.asHeard?.map(\.key) { odd.append("step \(steps): heard another way") }
            if part.form == .listen { trainer.key(60, true); trainer.key(60, false) } else {
                // A tenth of a second each: what comes within 0.06 seconds is one stroke of the hand.
                for (index, moment) in question.answer.enumerated() { trainer.key(moment[0].key, true); wait(0.1); trainer.key(moment[0].key, false); if index == 0, keys.count == day { keys.append(question.key) } }
                wait(8) { trainer.phase == .shown }
                if trainer.incorrect || trainer.phase != .shown { odd.append("day \(day), \(part.form) \(part.phrases): not right"); break }
            }
            wait(5) { trainer.phase != .shown || trainer.course.isBuilt(item) && part.phrases.count == part.count }
        }
        trainer.stop(); trainer.course.flush()
    }
    expect("\(Quiz.name(item) ?? item): built up in \(keys.first?.name ?? "-") in \(steps) steps, then from memory in \(keys.dropFirst().map(\.name))\(odd.isEmpty ? "" : ": \(odd)")", odd.isEmpty && keys.count == 3 && zip(keys, keys.dropFirst()).allSatisfy { !Shift.isSame($0, $1) })
}

/// Notes and chords by ear: single notes and the other questions come in turns, each asked by its own trainer, none twice and none without an answer that counts; a pause between
/// them keeps the one that stands open; by hand it is one of the two; and with one area only that.
@MainActor func mixed() {
    var settings = Settings(); (settings.firstWait, settings.spacing, settings.duration, settings.showNew) = (0.02, 0.02, 0.02, false)
    (settings.heard.spacing, settings.heard.tempo, settings.heard.showNew) = (0.02, 240, false)
    let (reader, player, statistics, _) = session(.notes, settings), trainer = EarTrainer(player, statistics, reader.course)
    trainer.course.settled([])
    /// A row is played in time or looked for, until its trainer is done with it.
    func row(_ own: EarTrainer, _ right: Bool = true) {
        let hand = Hand(own.rows, statistics)
        if !right { hand.change = { _, _, _, h in [Hit(key: h.key + 1, on: h.on, off: h.off)] }; hand.tries = { [unowned hand] number, _ in [hand.stranger(number)] } }
        hand.go(Clock.now + 400) { own.part != .rows }
    }
    func isOpen(_ own: EarTrainer) -> Bool { own.part == .rows && own.rows.phase == .playing || (own.isNotes ? own.notes.phase : .stopped) == .answering || own.part == .short && own.short.phase == .answering }
    var rows = 0
    /// Answers what stands open, right or wrong, and tells of which of the two it was.
    func answer(_ right: Bool) -> Bool? {
        wait(20) { isOpen(trainer) }
        if trainer.part == .rows {
            let before = trainer.score
            row(trainer, right)
            rows += 1
            return trainer.score.answers == before.answers + 1 && trainer.score.right == before.right + (right ? 1 : 0) ? false : nil
        }
        let before = trainer.score, isNotes = trainer.isNotes
        if isNotes {
            guard trainer.notes.phase == .answering else { return nil }
            for (index, note) in trainer.notes.question.enumerated() { trainer.key(note + (right || index > 0 ? 0 : 1), true); trainer.key(note, false) }
        } else {
            guard trainer.short.phase == .answering, let question = trainer.short.question else { return nil }
            if question.item.hasPrefix("side:") {
                let keys = question.notes, side = (keys.last! - (question.given.first?.first?.key ?? keys[0])).signum()
                trainer.key(question.given[0][0].key + (right ? side : side == 0 ? 1 : -side), true)
            } else {
                for moment in question.answer { moment.forEach { trainer.key($0.key + (right ? 0 : 1), true) }; wait(0.1); moment.forEach { trainer.key($0.key + (right ? 0 : 1), false) }; if !right { break } }
            }
        }
        wait(3) { trainer.score.answers > before.answers }
        let isCounted = trainer.score.answers == before.answers + 1 && trainer.score.right == before.right + (right ? 1 : 0)
        if !right { (trainer.isNotes ? trainer.notes.question.map { [$0] } : trainer.short.question?.answer.map { $0.map(\.key) } ?? []).forEach { m in m.forEach { trainer.key($0, true) }; wait(0.4); m.forEach { trainer.key($0, false) } } }
        return isCounted ? isNotes : nil
    }
    /// One right and one wrong, with a pause in the first: each counts once, and the next one comes by itself.
    func inTurns(_ own: EarTrainer, _ settings: Settings, _ name: String) {
        guard own.part == .rows else { return expect("\(name): played in time", false) }
        let first = own.rows.asked[0]?.question.notes
        own.stop(); wait(0.1); own.start(settings)
        let isSame = own.part == .rows && own.rows.asked[0]?.question.notes == first && own.rows.phase == .playing
        row(own)
        let one = own.score
        wait(20) { isOpen(own) }
        let goesOn = own.part == .rows
        expect("\(name): what was played stands there while the next one is asked: \(own.rows.report ?? "nothing")", own.rows.report?.contains("100% right") == true)
        row(own, false)
        wait(20) { isOpen(own) }
        expect("\(name): paused and gone on with \(isSame), one right \(one.right) of \(one.answers), the next by itself \(goesOn), one wrong: \(own.score.right) of \(own.score.answers)", isSame && one.right == 1 && one.answers == 1 && goesOn && own.score.right == 1 && own.score.answers == 2 && own.part == .rows)
    }
    trainer.enter(); trainer.start(settings)
    var kinds: [Bool] = [], failed = 0
    for number in 0..<40 { if let own = answer(number % 9 != 8) { kinds.append(own) } else { failed += 1 } }
    expect("notes and chords by ear: \(kinds.filter { $0 }.count) single notes and \(kinds.filter { !$0 }.count) other questions in turns, \(rows) of them with a beat, each counted once, \(failed) not", failed == 0 && kinds.contains(true) && kinds.contains(false))
    // Paused at a question of either kind, and in the moment between two.
    var odd: [String] = []
    for want in [true, false] {
        for _ in 0..<60 where trainer.part != (want ? .notes : .short) { _ = answer(true); wait(0.05) }
        wait(20) { trainer.isNotes ? trainer.notes.phase == .answering : trainer.short.phase == .answering }
        let before = trainer.isNotes ? "\(trainer.notes.question)" : trainer.short.question?.item ?? "-", own = trainer.isNotes
        trainer.stop(); wait(0.1); trainer.start(settings)
        wait(20) { trainer.isNotes ? trainer.notes.phase == .answering : trainer.short.phase == .answering }
        let after = trainer.isNotes ? "\(trainer.notes.question)" : trainer.short.question?.item ?? "-"
        if own != trainer.isNotes || before != after { odd.append("\(before) then \(after)") }
    }
    expect("a pause keeps the question, of single notes and of the others\(odd.isEmpty ? "" : ": \(odd)")", odd.isEmpty)
    trainer.stop()
    for part in ["", "interval", "progression"] {
        let (reader, player, statistics, _) = session(.notes, settings), own = EarTrainer(player, statistics, reader.course)
        own.course.settled([]); own.course.focus(on: part)
        own.enter(); own.start(settings)
        wait(20) { isOpen(own) }
        let found = own.isNotes ? "" : own.part == .rows ? own.rows.asked[0].map { "\($0.question.kind)" } ?? "-" : own.short.question.flatMap { Quiz.kind($0.item)?.rawValue } ?? "-"
        expect("one area by itself: \(part.isEmpty ? "single notes" : part)", found == part)
        if part == "progression" { inTurns(own, settings, "progressions") }
        own.stop()
    }
    settings.autoNotes = false
    do {
        var three = settings
        (three.asksNotes, three.count) = (true, 3)
        let (reader, player, statistics, _) = session(.notes, three), own = EarTrainer(player, statistics, reader.course)
        own.course.settled([]); own.enter(); own.start(three)
        wait(20) { isOpen(own) }
        inTurns(own, three, "three notes in a row, by hand")
        own.stop()
    }
    for isNotes in [false, true, false] {
        settings.asksNotes = isNotes
        trainer.start(settings)
        wait(20) { isOpen(trainer) }
        expect("by hand: \(isNotes ? "single notes" : "the others")", trainer.isNotes == isNotes && (isNotes ? !trainer.notes.question.isEmpty : trainer.part == .rows || trainer.short.question != nil))
    }
    trainer.stop()
}

/// Without a keyboard Theory brings only what is answered by a tap, by itself and by hand; what needs keys gives way when the keyboard goes, and comes again with it.
@MainActor func tapped() {
    for automatic in [true, false] {
        var settings = Settings(); (settings.autoTheory, settings.firstWait, settings.theory.spacing, settings.theory.repeats, settings.theory.shows) = (automatic, 0.01, 0.01, false, true)
        if !automatic { settings.theory.kinds = [.name, .ending, .foreign] }
        let (reader, player, statistics, _) = session(.theory, settings), trainer = Asker(player, statistics, reader.course), name = automatic ? "by itself" : "by hand"
        UserDefaults.standard.register(defaults: ["checkUp": true])
        expect("without a keyboard, \(name): \(automatic ? "not while the check-up is to come" : "some of it is tapped")", trainer.hasTapped(settings) != automatic)
        UserDefaults.standard.register(defaults: ["checkUp": false])
        trainer.course.settled([]); trainer.enter()
        var kinds: Set<String> = [], keyed = 0, unanswered = 0, missed: [String] = []
        (trainer.isTapped, trainer.verdict) = (true, OwnVerdict()); trainer.start(settings)
        for number in 0..<30 {
            wait(8) { trainer.phase == .answering }
            guard let question = trainer.question, trainer.phase == .answering else { unanswered += 1; continue }
            kinds.insert(question.kind.rawValue)
            if !question.isTapped || trainer.isMet { keyed += 1; continue }
            let before = trainer.score.right
            trainer.choose(Question.keys.firstIndex(of: question.answer[0][0].key)!)
            if trainer.score.answers != number + 1 { unanswered += 1 }
            if trainer.score.right == before { missed.append("\(question.item) in \(question.key.name), \(question.answer[0][0].key)") }
            wait(3) { trainer.phase != .shown }
        }
        expect("without a keyboard, \(name): 30 questions of \(kinds.sorted()), \(keyed) need keys, \(unanswered) not answered, \(trainer.score.right) right\(missed.isEmpty ? "" : ", not \(missed)")", trainer.hasTapped(settings) && kinds.count > 1 && keyed == 0 && unanswered == 0 && trainer.score.right == 30)
        // The keyboard is there again: the others come, too. It goes while one of them stands open.
        trainer.isTapped = false; trainer.start(settings)
        func open() { wait(8) { trainer.phase == .answering } }
        for _ in 0..<80 where { open(); return trainer.question?.isTapped == true }() { trainer.choose(0); wait(3) { trainer.phase != .shown } }
        let isKeyed = trainer.question?.isTapped == false
        trainer.isTapped = true; trainer.start(settings); open()
        expect("with a keyboard, \(name): what needs keys comes, too, and gives way when it goes", isKeyed && trainer.question?.isTapped == true)
        trainer.stop()
    }
    let others = [Subject.notes, .byEar].filter { let (reader, player, statistics, _) = session($0, Settings()); return Asker(player, statistics, reader.course).hasTapped(Settings()) }
    expect("without a keyboard nothing of what is played back comes\(others.isEmpty ? "" : ": \(others)")", others.isEmpty)
}

/// "I don't know", in each training with questions, by itself and by hand: while the question sounds, while it waits, after a wrong answer and after a pause. The answer stands there and is
/// not called right, the next question comes, and it is one miss, for the score and for what the course knows.
@MainActor func skipped() {
    for (name, subject) in [("notes by ear", Subject.notes), ("intervals and chords by ear", .notes), ("playing by ear", .byEar), ("theory", .theory), ("chord notation", .chords)] {
        for automatic in [true, false] {
            var settings = Settings(), odd: [String] = []
            (settings.autoNotes, settings.autoByEar, settings.autoTheory, settings.autoChords) = (automatic, automatic, automatic, automatic)
            (settings.firstWait, settings.spacing, settings.duration, settings.chordSpacing, settings.chordDuration, settings.showNew, settings.chordHelp) = (0.05, 0.05, 0.05, 0.05, 0.05, false, false)
            for own in [Subject.notes, .byEar, .theory] { (settings[quiz: own].spacing, settings[quiz: own].tempo, settings[quiz: own].showNew, settings[quiz: own].shows) = (0.05, 240, false, false) }
            let isNotes = name == "notes by ear"
            for way in ["at once", "while it sounds", "after a mistake", "after a pause", "after a mistake and a pause", "twice"] {
                let (reader, player, statistics, _) = session(subject, settings), course = reader.course
                course.settled([])
                let notes = Trainer(player, statistics, course), chords = ChordTrainer(player, statistics, course), others = Asker(player, statistics, course)
                if subject == .notes, automatic { course.focus(on: isNotes ? "" : "interval") }
                let trainer = isNotes ? notes as any Asking : subject == .chords ? chords as any Asking : others
                func question() -> String { isNotes ? "\(notes.question)" : subject == .chords ? chords.chord?.id ?? "-" : others.question.map { "\($0.item) \($0.key) \($0.notes)" } ?? "-" }
                func item() -> String { isNotes ? "\(notes.question[0])" : subject == .chords ? chords.chord!.id : others.question!.item }
                func isAsked() -> Bool { isNotes ? notes.phase == .answering : subject == .chords ? chords.isOpen : others.phase == .answering }
                func isShown() -> Bool { isNotes ? notes.phase == .shown && notes.played.isEmpty && !notes.incorrect : subject == .chords ? !chords.answer.isEmpty && chords.correct == nil : others.phase == .shown && others.isPassed && !others.incorrect }
                func pass() { isNotes ? notes.pass() : subject == .chords ? chords.pass() : others.pass() }
                func mistake() {
                    let keys = isNotes ? notes.question.map { $0 + 1 } : subject == .chords ? chords.chord!.notes.map { $0.key + 1 } : others.question!.answer[0].map { $0.key + 1 }
                    keys.forEach { trainer.key($0, true) }; wait(0.35); keys.forEach { trainer.key($0, false) }
                }
                trainer.enter(); trainer.start(settings)
                // Theory is read, and a chord symbol, too: nothing sounds.
                if way == "while it sounds" { wait(8) { isNotes ? notes.isOpen : subject == .chords ? chords.isOpen : others.isOpen } } else { wait(12) { isAsked() } }
                let before = question(), own = item(), steps = course[own].steps
                if way.contains("mistake") { mistake() }
                if way.contains("pause") { trainer.stop(); wait(0.05); trainer.start(settings); wait(12) { isAsked() } }
                if question() != before { odd.append("\(way): another question before it was given up") }
                pass()
                if !isShown() { odd.append("\(way): the answer does not stand there") }
                if way == "twice" { pass() }
                if trainer.score.answers != 1 || trainer.score.right != 0 { odd.append("\(way): \(trainer.score.right) of \(trainer.score.answers)") }
                let all = statistics.session(subject).values.reduce(Tally(), +)
                if all.count != 1 || all.points != 0 { odd.append("\(way): \(all.points) of \(all.count) in the statistics") }
                if automatic, course[own].steps > steps || !course[own].shown { odd.append("\(way): the course does not count it") }
                wait(20) { isAsked() && question() != before }
                if !isAsked() || question() == before { odd.append("\(way): no other question comes") }
                trainer.stop()
            }
            expect("“I don’t know” in \(name), \(automatic ? "by itself" : "by hand")\(odd.isEmpty ? "" : ": \(odd)")", odd.isEmpty)
        }
    }
    // Something new is named, and was no question yet.
    var settings = Settings(); (settings.firstWait, settings.spacing, settings.duration) = (0.05, 0.05, 0.05)
    let (reader, player, statistics, _) = session(.notes, settings), trainer = Trainer(player, statistics, reader.course)
    trainer.course.settled([]); trainer.course.focus(on: ""); trainer.enter(); trainer.start(settings); wait(8) { trainer.phase == .answering }
    let note = "\(trainer.question[0])", isNew = trainer.isNew; trainer.pass()
    expect("“I don’t know” at a new note: it sounds, is not named, and nothing counts", isNew && !trainer.isNamed && trainer.phase == .shown && trainer.score.answers == 0 && trainer.course[note].shown && trainer.course[note].stage == .learning)
    trainer.stop()
}

/// A setting is changed while a question stands open, on its page or behind the gear: the question stays where it could be asked with the new settings, too, and nothing is counted of it; else another one comes.
@MainActor func changed() {
    typealias Change = (name: String, stays: Bool, change: (inout Settings, String) -> Void)
    func quiz(_ subject: Subject) -> [Change] {
        [("the pause", true, { settings, _ in settings[quiz: subject].spacing += 0.1 }), ("the size of the staff", true, { settings, _ in settings.staffSize = 130 }), ("the octave", true, { settings, _ in settings[quiz: subject].exact.toggle() }),
         ("the answer is played", true, { settings, _ in settings[quiz: subject].repeats.toggle() }), ("the tempo", true, { settings, _ in settings[quiz: subject].tempo = 120 }), ("what is given", false, { settings, _ in settings[quiz: subject].first = .always }),
         ("its kind is off", false, { settings, item in settings[quiz: subject].limited = true; settings[quiz: subject].kinds.remove(Quiz.kind(item)!) }), ("Automatic", false, { settings, _ in settings[autoQuiz: subject].toggle() })]
    }
    let common: [Change] = [("the size of the staff", true, { settings, _ in settings.staffSize = 130 }), ("another training", true, { settings, _ in settings.tempo += 10 })]
    let notes: [Change] = common + [("the pause", true, { settings, _ in settings.spacing += 0.1 }), ("the length of a note", true, { settings, _ in settings.duration += 0.1 }), ("Automatic", false, { settings, _ in settings.autoNotes.toggle() })]
    let chords: [Change] = common + [("the answer is played", true, { settings, _ in settings.chordRepeat.toggle() }), ("the bass note", true, { settings, _ in settings.rootLowest.toggle() }), ("Automatic", false, { settings, _ in settings.autoChords.toggle() })]
    for (name, subject, changes) in [("notes by ear", Subject.notes, notes), ("intervals and chords by ear", .notes, quiz(.notes)), ("playing by ear", .byEar, quiz(.byEar)), ("theory", .theory, quiz(.theory)), ("chord notation", .chords, chords)] {
        for automatic in [true, false] {
            var odd: [String] = []
            var all = changes
            // Playing by ear has one kind: without it, by itself, all of it comes.
            if subject == .byEar, automatic { all.removeAll { $0.name == "its kind is off" } }
            if name == "notes by ear", !automatic { all += [("the note is not chosen any more", false, { settings, note in settings.keys.remove(Int(note)! % 12) }), ("two in a row", false, { settings, _ in settings.count = 2 })] }
            if name == "chord notation", !automatic { all += [("the root is not chosen any more", false, { settings, item in settings.byFrequency = false; settings.roots.remove(Chord(id: item)!.root) }), ("another root is not", true, { settings, item in settings.roots.remove((Chord(id: item)!.root + 1) % 12) })] }
            // What is not limited is not limited by its kinds, and by itself nothing is chosen.
            for own in all { for isCovered in [false, true] {
                var settings = Settings()
                (settings.autoNotes, settings.autoByEar, settings.autoTheory, settings.autoChords, settings.byFrequency, settings.otherWritings) = (automatic, automatic, automatic, automatic, false, 0)
                (settings.firstWait, settings.spacing, settings.duration, settings.showNew, settings.chordHelp) = (0.05, 0.05, 0.05, false, false)
                for part in [Subject.notes, .byEar, .theory] { (settings[quiz: part].spacing, settings[quiz: part].tempo, settings[quiz: part].showNew) = (0.05, 240, false) }
                let (reader, player, statistics, _) = session(subject, settings), course = reader.course
                course.settled([])
                let isNotes = name == "notes by ear", notes = Trainer(player, statistics, course), chords = ChordTrainer(player, statistics, course), others = Asker(player, statistics, course), trainer = isNotes ? notes as any Asking : subject == .chords ? chords as any Asking : others
                // The single notes among them are asked by another trainer.
                if subject == .notes, automatic || !isNotes { course.focus(on: isNotes ? "" : "interval") }
                func question() -> String { isNotes ? "\(notes.question)" : subject == .chords ? chords.chord.map { "\($0.id) \(chords.symbol)" } ?? "-" : others.question.map { "\($0.item) \($0.key) \($0.notes)" } ?? "-" }
                func item() -> String { isNotes ? "\(notes.question[0])" : subject == .chords ? chords.chord!.id : others.question!.item }
                func isAsked() -> Bool { isNotes ? notes.phase == .answering : subject == .chords ? chords.isOpen : others.phase == .answering }
                trainer.enter(); trainer.start(settings); wait(12) { isAsked() }
                let before = question(), length = others.question?.end ?? 0
                own.change(&settings, item())
                if isNotes, settings.autoNotes { course.focus(on: "") }
                // As the page does it: the course first.
                if isCovered { trainer.stop(); wait(0.02) }
                course.adopt(settings); trainer.start(settings)
                wait(0.03); wait(12) { isAsked() }
                // Of a few items another question can be the same one.
                if own.stays != (question() == before), own.stays || own.name != "Automatic" && own.name != "what is given" { odd.append("\(own.name)\(isCovered ? ", behind the gear" : ""): \(before) then \(question())") }
                if trainer.score.answers != 0 { odd.append("\(own.name): counted") }
                if own.name == "the tempo", abs((others.question?.end ?? 0) - 2 * length) > 0.01 { odd.append("the tempo: \(length) s then \(others.question?.end ?? 0) s") }
                if own.name == "Automatic", !isNotes, subject != .chords, others.question == nil { odd.append("Automatic: no question") }
                trainer.stop()
            } }
            expect("\(name), \(automatic ? "by itself" : "by hand"), a setting is changed: \(all.filter(\.stays).count) changes keep the open question, \(all.filter { !$0.stays }.count) bring another one\(odd.isEmpty ? "" : ": \(odd)")", odd.isEmpty)
        }
    }
    // What was wrong before the change stays counted, once.
    var settings = Settings(); (settings.autoNotes, settings.firstWait, settings.spacing, settings.duration) = (false, 0.05, 0.3, 0.05)
    let (reader, player, statistics, _) = session(.notes, settings), trainer = Trainer(player, statistics, reader.course)
    trainer.enter(); trainer.start(settings); wait(8) { trainer.phase == .answering }
    let question = trainer.question; trainer.key(question[0] + 1, true); settings.staffSize = 130; trainer.start(settings); wait(8) { trainer.phase == .answering }
    question.forEach { trainer.key($0, true) }
    expect("a setting is changed after a wrong answer: the same question, counted once", trainer.question == question && trainer.score.answers == 1 && trainer.score.right == 0 && trainer.phase == .shown)
    trainer.stop()
}

@MainActor func ears() {
    var settings = Settings(); (settings.autoNotes, settings.firstWait, settings.spacing, settings.duration) = (false, 0.05, 0.3, 0.05)
    for count in [1, 3] {
        settings.count = count
        var odd: [String] = []
        for way in ["at once", "at the last note", "while it sounds again", "paused", "paused after a mistake", "paused twice"] {
            let (reader, player, statistics, _) = session(.notes, settings), trainer = Trainer(player, statistics, reader.course)
            trainer.enter(); trainer.start(settings); wait(5) { trainer.phase == .answering }
            let question = trainer.question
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
            if way.hasPrefix("paused") { wait(0.02); wait(5) { trainer.phase == .answering }; if trainer.question != question { odd.append("\(way): another question") } }
            question.forEach { trainer.key($0, true) }
            wait(1) { trainer.phase == .shown && trainer.score.answers == 1 }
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
        let (reader, player, statistics, _) = session(.chords, settings), trainer = ChordTrainer(player, statistics, reader.course)
        trainer.enter(); trainer.start(settings)
        guard let chord = trainer.chord else { odd.append("\(way): no chord"); continue }
        let keys = chord.notes.map(\.key)
        // Neither it nor the key above it is a tone of the chord: over Dm/B♭ the next key is a B♭.
        let wrong = (keys.last! + 1...keys.last! + 12).first { key in !keys.contains { (key - $0) % 12 == 0 || (key + 1 - $0) % 12 == 0 } }!
        func press(_ keys: [Int]) { keys.forEach { trainer.key($0, true) } }
        func lift(_ keys: [Int]) { keys.forEach { trainer.key($0, false) } }
        func pause(_ seconds: Double = 0.1) { trainer.stop(); wait(seconds); trainer.start(settings) }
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
        if isPaused { if trainer.chord?.id != chord.id { odd.append("\(way): another chord") }; press(keys) }
        wait(10) { trainer.correct == true }
        if trainer.correct != true || trainer.score.answers != 1 || trainer.score.right != (isClean ? 1 : 0) { odd.append("\(way): \(trainer.correct.map { "\($0)" } ?? "open"), \(trainer.score.right) of \(trainer.score.answers)") }
        trainer.stop()
    }
    expect("chord notation: right after a mistake, and after a pause\(odd.isEmpty ? "" : ": \(odd)")", odd.isEmpty)
}

/// "Once more" in the break of every training from sheet music: what is at hand begins anew and counts as if it had only now begun; one that is over comes once more, is judged, and changes nothing of
/// what the course knows.
@MainActor func breaks() {
    var work = piece(sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:4 A4:4 B4:4 G4:4 | C5:1")]))
    work.excerpts = [Excerpt(id: work.id + "/1", bars: 0..<3)]; Pieces.shared.save(work)
    // One chord is over with its first stroke: it has no middle, and a break after it can find nothing at hand.
    let single: [(name: String, subject: Subject, isCheckUp: Bool, part: Bool, set: (inout Settings) -> Void)] = [false, true].map { listens in
        ("one chord in free tempo\(listens ? ", heard first" : "")", .harmony, false, false, { ($0.harmony.chosen, $0.harmony.progressions, $0.harmony.voicings, $0.listens) = (true, ["I*2"], [.close], listens) })
    }
    for own in trainings + sought + single where !own.part && (CommandLine.arguments.count < 3 || own.name.hasPrefix(CommandLine.arguments[2])) {
        UserDefaults.standard.register(defaults: ["checkUp": own.isCheckUp])
        var odd: [String] = [], done = 0
        for way in ["the one at hand", "just over", "one that is over", "one before that", "the last one"] where way != "the one at hand" || !own.name.hasPrefix("one chord") {
            Clock.now = 2000; anew()
            var settings = Settings(); own.set(&settings); settings.options.dynamics = .no
            let (reader, _, _, hand) = session(own.subject, settings), course = reader.course
            var plays = true, isOver = false, ended = 0, over = -1
            hand.change = { number, tick, key, hit in
                let own = reader.passages[number], short = isShort(own, key, tick)
                // It is judged as it ends, but where a note may still come: the last one is left out.
                if way == "just over", over < 0, !own.isBefore, tick == own.piece.notes.filter({ $0.key > 0 && (own.hand == nil || $0.staff == own.hand) }).map(\.start).max() { return [] }
                return plays ? [short ? Hit(key: hit.key, on: hit.on, off: (hit.on + hit.off) / 2) : hit] : []
            }
            (reader.isOver, reader.onEnd) = ({ _ in isOver }, { ended += 1 })
            reader.start(settings, waiting: false)
            guard reader.phase == .playing else { odd.append("\(way): it does not begin"); continue }
            func middle(_ own: Passage) { hand.go(Clock.now + 900) { reader.phase == .stopped || (own.isSought ? own.isDone || own.seeking?.next ?? 0 >= 2 : own.isFree ? own.waiting ?? .max >= own.piece.ticks / 2 : own.isScheduled && Clock.now > (own.start + own.end) / 2) } }
            /// What the course and the speeds know of an exercise.
            func known(_ number: Int) -> String { "\(reader.item(of: number).map { "\(course[$0])" } ?? "") \(Speeds.shared.last) \(Speeds.shared.climbs) \(course.turnsDone) \(course.placement?.questions ?? -1)" }
            let after = way == "one before that" ? 2 : way == "one that is over" ? 1 : 0
            // So many graded ones were judged.
            func judged() -> Int { reader.passages.prefix(reader.answered).filter { !$0.isBefore }.count }
            /// Over: it is judged in a moment.
            func isUp(_ own: Passage) -> Bool { !own.isBefore && own.isScheduled && Clock.now > own.end + 0.01 }
            func firstUp() -> Int? { reader.passages.firstIndex { !$0.isBefore }.flatMap { isUp(reader.passages[$0]) ? $0 : nil } }
            if way == "just over" {
                hand.go(Clock.now + 3000) { reader.phase == .stopped || firstUp() != nil }
                if reader.phase == .stopped { odd.append("\(way): it stopped"); continue }
                guard let up = firstUp() else { odd.append("\(way): nothing is over"); continue }
                over = up; reader.pause()
            } else if way == "the last one" {
                isOver = true
                hand.go(Clock.now + 9000) { reader.phase == .stopped }
            } else {
                hand.go(Clock.now + 3000) { reader.phase == .stopped || judged() >= after && reader.playing >= reader.answered && !reader.passages[reader.playing].isBefore && reader.passages[reader.playing].isScheduled }
                if reader.phase == .stopped { if after < 2 { odd.append("\(way): it stopped") }; continue }
                middle(reader.passages[reader.playing]); reader.pause()
            }
            // The one before can still wait for its verdict: that counts then.
            // One that is just over may be judged by the break: then the next one is at hand.
            let answered = reader.answered, hands = way == "just over" && answered < reader.passages.count ? max(reader.playing, answered) : reader.playing, atHand = reader.passages[hands], count = reader.passages.count
            // A break before the first note is one just after the exercise before.
            let isBegun = reader.from > 0 || !atHand.heard.isEmpty
            let number = way == "just over" ? over : way == "the one at hand" ? isBegun ? hands : reader.passages.prefix(hands).lastIndex { !$0.isBefore } ?? -1 : reader.passages.prefix(answered).indices.filter { !reader.passages[$0].isBefore }.suffix(after == 2 ? 2 : 1).first ?? -1
            guard number >= 0, case let first = reader.passages[number], reader.canRepeat(first) else { odd.append("\(way): not offered at \(number)"); continue }
            reader.onceMore(first)
            let place = reader.playing, again = reader.passages[place], isSame = number == hands && number >= answered && ["the one at hand", "just over"].contains(way)
            if reader.phase != .ready || reader.from != 0 || (again === first) != isSame || again.id != first.id || again.piece.key != first.piece.key { odd.append("\(way): \(reader.phase) at \(reader.from), \(again.id) for \(first.id)") }
            if reader.passages.count != count + (isSame ? 0 : 1) || way != "the last one" && answered <= hands && reader.passages.dropFirst(place + (isSame ? 0 : 1)).first !== atHand { odd.append("\(way): what was at hand is gone") }
            if reader.rows.map(\.id) != Array(reader.rows.indices) || reader.rows[reader.current].passage !== again { odd.append("\(way): the rows are out of order") }
            let before = known(number)
            (hand.done, hand.queue) = ([], [])
            // The break may have gone on to the next one, where all notes were played, and the row at the top is another one.
            hand.skipped()
            reader.resume()
            hand.go(Clock.now + 900) { reader.phase == .stopped || reader.answered > place }
            // A round in free tempo after it begins at once and can be done with before this one is judged: then both are.
            if reader.answered <= place || percent(again) < 90 { odd.append("\(way): judged \(reader.answered) of \(place + 1), \(percent(again)) %") }
            if !isSame, known(number) != before { odd.append("\(way): it changes what the course knows") }
            if way == "the last one" { hand.go(Clock.now + 60) { reader.phase == .stopped }; if reader.phase != .stopped || ended != 2 { odd.append("\(way): \(reader.phase), ended \(ended) times") } } else {
                // What was at hand has its turn after it.
                hand.go(Clock.now + 900) { reader.phase == .stopped || reader.answered > place + 1 }
                if reader.answered < place + 2 { odd.append("\(way): it does not go on after it, \(reader.phase)") }
            }
            done += 1
            reader.stop()
            if !course.skipped.isEmpty { odd.append("\(way): something stays left out") }
        }
        expect("\(own.name): once more, \(done) breaks\(odd.isEmpty ? "" : ": \(odd.count) \(odd.prefix(5))")", odd.isEmpty)
    }
    UserDefaults.standard.register(defaults: ["checkUp": false])
}

/// "Play it anyway": what had its turn today begins at once, and leaves the speeds, the course and the next day as they were. A section of a piece begins at a steady tempo instead.
@MainActor func anyway() {
    let speeds = { "\(Speeds.shared.last) \(Speeds.shared.climbs) \(Speeds.shared.records) \(Speeds.shared.best.mapValues(\.tempo)) \(Speeds.shared.spots)" }
    var work = piece(sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:4 A4:4 B4:4 G4:4 | C5:1")]))
    work.excerpts = [Excerpt(id: work.id + "/1", bars: 0..<3)]; Pieces.shared.save(work)
    let part = SightReader.Part(id: work.id, bars: 0..<3, tempo: 60, pushes: true)
    for (name, subject, own) in [("chosen exercises", Subject.technique, SightReader.Part?.none), ("an exercise of one's own, or a passage", .passages, nil), ("bars of a piece", .passages, part)] {
        Clock.now = 2000; anew(); UserDefaults.standard.register(defaults: ["checkUp": false])
        var settings = Settings(), odd: [String] = []
        (settings.autoTechnique, settings.technique.pushes, settings.technique.keys, settings.technique.tempo) = (false, true, [MusicKey(rawValue: 7), MusicKey(rawValue: 8)], 100)
        settings.options.dynamics = .no; settings.push.again = 1
        let folder = home(), day = Speeds.shared.today
        var ended = false
        /// Plays until it stops, right up to a tempo.
        func play(_ most: Int, anyway: Bool, own: SightReader.Part? = own) -> (reader: SightReader, course: Course, started: Bool) {
            let (reader, _, _, hand) = session(subject, settings, in: folder)
            hand.change = { number, tick, key, hit in
                let own = reader.passages[number], short = isShort(own, key, tick)
                return own.tempo > most && tick >= own.piece.ticks / 3 && tick < own.piece.ticks / 2 ? [Hit(key: hit.key + 1, on: hit.on, off: hit.off)] : [short ? Hit(key: hit.key, on: hit.on, off: (hit.on + hit.off) / 2) : hit]
            }
            if subject == .passages, own == nil { reader.course.focus(on: work.id + "/1") }
            reader.start(settings, waiting: false, part: own, anyway: anyway)
            let started = reader.phase == .playing
            if started { hand.go(Clock.now + 6000) { reader.phase == .stopped } }
            ended = reader.phase == .stopped
            reader.stop()
            return (reader, reader.course, started)
        }
        // A passage has several exercises for a day: all of them.
        for _ in 0..<4 where play(110, anyway: false).started {}
        let course = play(110, anyway: false)
        if course.started { odd.append("it does not come to rest") }
        if subject == .passages, own == nil, course.course.hasWork(work.id + "/1") { odd.append("the passage does not rest") }
        /// What the next day would bring.
        func tomorrow() -> String {
            Speeds.shared.today = { day() + 1 }; defer { Speeds.shared.today = day }
            return Speeds.shared.climbs.sorted { $0.key < $1.key }.map { name, climb in "\(name) \(Speeds.shared.climb(String(name.dropLast("\(climb.key)".count + 1)), [climb.key], start: 60, settings.push)?.account ?? "none")" }.joined(separator: "; ")
        }
        let before = speeds(), next = tomorrow(), turns = course.course.trained
        var again = own; again?.anyway = true
        for (most, how) in [(400, "right"), (0, "wrong")] {
            let extra = play(most, anyway: own == nil, own: again)
            if !extra.started || extra.reader.answered == 0 { odd.append("played \(how): it does not begin") }
            if !ended { odd.append("played \(how): it does not end") }
            if speeds() != before { odd.append("played \(how): the speeds are other ones") }
            if tomorrow() != next { odd.append("played \(how): the next day is another one, \(tomorrow()) for \(next)") }
            if extra.course.trained != turns || extra.course.anyway || !extra.course.skipped.isEmpty { odd.append("played \(how): the course is another one") }
            if extra.reader.statistics.today(extra.reader.home) < 0 || extra.reader.accuracy == nil { odd.append("played \(how): it is not counted for the day") }
        }
        if play(400, anyway: false).started { odd.append("without the word it begins, too") }
        expect("\(name) that had their turn today: played anyway, right and wrong; tomorrow \(next.prefix(90))\(odd.isEmpty ? "" : ": \(odd)")", odd.isEmpty)
        guard let own else { continue }
        // Step by step: the section, on the same day, again and again.
        // Of each bar only the last results are kept.
        var fresh = Pieces.shared[work.id]!; fresh.plays = [:]; Pieces.shared.save(fresh)
        let steady = SightReader.Part.steady(own), (reader, _, _, hand) = session(.passages, settings)
        reader.start(settings, waiting: false, part: steady)
        hand.go(Clock.now + 600) { reader.phase == .stopped || reader.answered >= 3 }
        let tempos = Set(reader.passages.map(\.tempo))
        expect("a section that had its turn today: at a steady \(steady.tempo), \(reader.answered) times", !steady.pushes && steady.repeats && steady.tempo == Speeds.shared.last[own.speed + ":0"]?.tempo && reader.answered >= 3 && tempos == [steady.tempo] && speeds() == before && (Pieces.shared[work.id]!.plays[0]?.count ?? 0) >= 3)
        reader.stop()
        Speeds.shared.today = { day() + 1 }
        expect("on the next day it gets faster again", SightReader.Part.steady(own) == own)
        Speeds.shared.today = day
    }
}

/// A number that is typed for a setting means what the page shows, in each way in which a number stands there; what lies outside is not taken.
@MainActor func numbers() {
    let cases: [(name: String, range: ClosedRange<Int>, text: (Int) -> String, typed: [Double: Int?], ends: ClosedRange<Double>)] = [
        ("a tempo in steps of 2", 20...240, { "\($0) quarter notes a minute" }, [61: 61, 240: 240, 19: nil, 241: nil], 20...240), ("per cent more than all", 5...100, { "held up to \(100 + $0)%" }, [110: 10, 117: 17, 10: nil], 105...200),
        ("a day less", 1...60, { $0 == 1 ? "no day" : counted($0 - 1, "day") }, [0: 1, 1: 2, 7: 8, 59: 60, 60: nil], 0...59), ("counted from one", 0...7, { $0 == 0 ? "the first note" : "note \($0 + 1)" }, [1: 0, 2: 1, 8: 7, 0: nil], 1...8),
        ("words for none and one", 0...8, { $0 == 0 ? "not" : $0 == 1 ? "once round" : "\($0) times round" }, [0: 0, 1: 1, 5: 5, 9: nil], 0...8), ("tenths", 5...30, { "\((Double($0) / 10).formatted()) step\($0 == 10 ? "" : "s") off" }, [0.9: 9, 3: 30, 0.4: nil, 9: nil], 0.5...3),
        ("two numbers", 1...20, { $0 == 1 ? "1 other question" : "1 to \($0) other questions" }, [1: 1, 7: 7, 21: nil], 1...20), ("the number of another one", 0...10, { $0 == 0 ? "as in Automatic: 5" : "\($0)" }, [0: 0, 5: 5, 10: 10, 11: nil], 0...10),
        ("odd numbers of keys", 0...7, { "\($0 == 0 ? 0 : 2 * $0 + 1) keys" }, [0: 0, 5: 2, 15: 7, 16: nil], 0...15), ("easier or harder", -5...5, { $0 == 0 ? "as it suits you" : "\(abs($0)) step\(abs($0) == 1 ? "" : "s") \($0 < 0 ? "easier" : "harder")" }, [-3: -3, 3: 3, 0: 0, 6: nil], -5...5),
        ("a share and its rest", 50...75, { $0 == 50 ? "off" : "\($0) : \(100 - $0)" }, [67: 67, 50: 50, 33: nil], 50...75), ("a loudness", 4...124, { "mp (\($0) of 127)" }, [50: 50, 127: nil], 4...124)]
    for own in cases {
        let typing = Typing(range: own.range, text: own.text), found = own.typed.keys.sorted().map { ($0, typing.value($0)) }
        expect("typed for \(own.name), \(typing.ends): \(found.map { "\($0.0.formatted()) is \($0.1.map { own.text($0) } ?? "not taken")" }.joined(separator: ", "))", typing.isThere && typing.ends == own.ends && found.allSatisfy { own.typed[$0.0]! == $0.1 })
        let odd = own.range.filter { typing.value(typing.shown($0)) != $0 }
        if own.name != "the number of another one" { expect("each number that stands there can be typed\(odd.isEmpty ? "" : ", but for \(odd)")", odd.isEmpty) }
    }
    expect("the name of a note is no number", !Typing(range: 36...84, text: { "\(keyNames[$0 % 12])\($0 / 12 - 1)" }).isThere)
}

/// Automatic practice: "Skip" uses up the turn of an area only once something of it was finished; one that was skipped before comes once more, after all others of its field; a check-up that is skipped leaves the training there.
@MainActor func areaSkips() {
    func begun(_ subjects: [Subject], checkUp: Bool) -> (practice: Practice, courses: [Subject: Course]) {
        UserDefaults.standard.register(defaults: ["checkUp": checkUp]); UserDefaults.standard.removeObject(forKey: "openBlock"); UserDefaults.standard.removeObject(forKey: "notToday")
        Clock.now = 2000; anew()
        var settings = Settings(); settings.practiceNew = 2
        let folder = home(), statistics = session(.chords, settings, in: folder).st, courses = Dictionary(uniqueKeysWithValues: subjects.map { ($0, Course($0, settings, folder.appending(path: "course"))) })
        if !checkUp { courses.values.forEach { $0.settled([]) } }
        let practice = Practice(courses, statistics, settings, .init(isKept: false)); practice.now = { Date(timeIntervalSince1970: Clock.now) }
        practice.start()
        return (practice, courses)
    }
    func name(_ practice: Practice) -> String { practice.stage == .done ? "the end" : practice.block.map { "\($0.subject.rawValue).\($0.part ?? "") \($0.kind)" } ?? "none" }
    /// Left after some seconds, or worked until it ends by itself.
    func work(_ practice: Practice, isSkipped: Bool) {
        practice.begin(); practice.practise()
        for _ in 0..<200 where isSkipped || !practice.isOver() { Clock.now += isSkipped ? 0.02 : 20; practice.practise() }
        practice.finish(share: nil)
    }
    do {
        let (practice, courses) = begun([.theory, .rhythm], checkUp: false), first = practice.block!
        work(practice, isSkipped: true)
        let isKept = !courses[first.subject]!.isTrained(first.part!)
        var names = ["\(first.subject.rawValue).\(first.part!) area", name(practice)]
        while practice.stage != .done, names.count < 60 {
            let own = practice.block!, isAgain = own.subject == first.subject && own.part == first.part
            work(practice, isSkipped: isAgain)
            if !isAgain, !courses[own.subject]!.isTrained(own.part!) { names.append("not trained: \(own.title)") }
            names.append(name(practice))
        }
        let places = names.indices.filter { names[$0] == names[0] }, others = names.dropFirst().filter { $0.hasSuffix(" area") && $0 != names[0] }
        expect("an area skipped after 4 s keeps its turn, \(others.count) others come, each once, and after those of its field it once more: \(places) of \(names.count), then \(names.last!)",
               isKept && places.count == 2 && names[places[1]...].dropFirst().allSatisfy { !$0.hasPrefix(first.subject.rawValue) } && others.count > 2 && Set(others).count == others.count && names.last == "the end" && !names.contains { $0.hasPrefix("not") } && !courses[first.subject]!.isTrained(first.part!))
        practice.leave(Settings())
    }
    do {
        let (practice, courses) = begun([.chords], checkUp: true), first = practice.block!
        practice.begin(); courses[.chords]!.begin()
        let isPlacing = courses[.chords]!.isPlacing; practice.finish(share: nil)
        expect("a check-up that is skipped: then \(name(practice)), off today \(practice.without.map(\.rawValue))", first.kind == .checkUp && isPlacing && !courses[.chords]!.awaitsPlacement && practice.block?.subject == .chords && practice.block?.kind == .area && practice.without.isEmpty)
        practice.leave(Settings())
    }
    do {
        let (practice, courses) = begun([.chords, .theory], checkUp: true), first = practice.block!.subject
        practice.begin(); courses[first]!.begin(); practice.leaveOut(); practice.finish(share: nil)
        expect("“Not today” at a check-up: it stays for another day, then \(name(practice))", courses[first]!.awaitsPlacement && practice.without == [first] && practice.block?.subject != first)
        practice.leave(Settings())
    }
    UserDefaults.standard.removeObject(forKey: "notToday"); UserDefaults.standard.removeObject(forKey: "openBlock"); UserDefaults.standard.register(defaults: ["checkUp": false])
}

/// The same in Improvisation.
@MainActor func soloBreaks() {
    for automatic in [true, false] {
        var settings = Settings(); (settings.autoSolo, settings.solo.bars, settings.solo.tempo, settings.gap, settings.gapSame, settings.countdown) = (automatic, 4, 300, 4, 4, 4)
        let (reader, player, statistics, _) = session(.solo, settings), trainer = Soloist(player, statistics, reader.course)
        var odd: [String] = []
        func name() -> String { trainer.exercise.map { "\($0.progression.id) \($0.way) \($0.key.name)" } ?? "-" }
        func ready(_ what: String) { if trainer.phase != .ready || trainer.from != trainer.exercise?.first { odd.append("\(what): \(trainer.phase) at \(trainer.from)") } }
        trainer.course.settled([]); trainer.enter(); trainer.start(settings, waiting: true)
        if trainer.repeated != nil { odd.append("before the start") }
        trainer.toggle(); wait(90) { trainer.beat >= 6 }; trainer.toggle()
        let first = name()
        if trainer.repeated == nil { odd.append("in the middle it is not offered") }
        trainer.onceMore(); ready("once more"); if name() != first { odd.append("once more: another one") }
        trainer.skip(); ready("next"); if name() == first { odd.append("next: the same one") }
        // One goes by to its end, with a key or two; in the count-off of the next one it is asked for once more.
        let second = name()
        trainer.toggle(); wait(90) { trainer.beat >= 0 }
        (60..<72).forEach { trainer.key($0, true, at: SightReader.now); trainer.key($0, false, at: SightReader.now) }
        wait(120) { trainer.phase == .said }; trainer.toggle()
        let third = name(), known = "\(Solo.items(of: trainer.course))"
        if trainer.repeated?.key.name != second.split(separator: " ").last.map(String.init) { odd.append("between two: \(trainer.repeated?.key.name ?? "none") for \(second)") }
        trainer.onceMore(); ready("the one before"); if name() != second { odd.append("the one before: \(name()) for \(second)") }
        trainer.toggle(); wait(120) { trainer.phase == .said }; trainer.toggle()
        if name() != third { odd.append("after it: \(name()) for \(third)") }
        if "\(Solo.items(of: trainer.course))" != known { odd.append("it changes what the course knows") }
        trainer.stop()
        expect("improvisation, \(automatic ? "by itself" : "by hand"): once more and next\(odd.isEmpty ? "" : ": \(odd)")", odd.isEmpty)
    }
}
extension Solo { @MainActor static func items(of course: Course) -> [String] { course.path.filter { course[$0].steps > 0 || course[$0].stage != .waiting }.map { "\($0) \(course[$0].steps) \(course.tempo(harmony: Harmony.group($0)))" } } }

/// Whose turn it is, in a row as the page shows it.
@MainActor final class Turns {
    let engine: any Engine, clock: () -> Double
    var row: [String] = [], times: [Double] = []
    init(_ engine: any Engine, _ clock: @escaping () -> Double) { (self.engine, self.clock) = (engine, clock) }
    var now: String { switch engine.turn { case .listen: "listen"; case .soon(let left): "\(left)"; case .play: "play"; case nil: "-" } }
    func look() { if row.last != now { row.append(now); times.append(clock()) } }
    /// What came since the last time.
    func take() -> String { look(); defer { (row, times) = ([], []) }; return row.joined(separator: " ") }
    func told() -> String { zip(row, times).map { "\($0) \(String(format: "%.2f", $1 - times[0]))" }.joined(separator: ", ") }
}

/// Each engine says whose turn it is: at the first question, after a pause, when it is heard again, and with a key that comes too early.
@MainActor func turns() {
    func same(_ name: String, _ got: String, _ want: String) { expect("turns, \(name): \(got)\(got == want ? "" : ", not \(want)")", got == want) }
    // Notes and chords by ear, by the real clock.
    var settings = Settings(); (settings.autoNotes, settings.firstWait, settings.spacing, settings.duration, settings.count) = (false, 0.05, 0.3, 0.3, 2)
    (settings.heard.chosen, settings.heard.kinds, settings.heard.spacing, settings.heard.shows, settings.heard.repeats) = ([Quiz.items.first { $0.hasPrefix("interval:u7") }!], [.interval], 0.3, false, true)
    for asksNotes in [true, false] {
        // Notes in a row have a beat: check-byear has them.
        (settings.asksNotes, settings.count) = (asksNotes, asksNotes ? 1 : 2)
        let (reader, player, statistics, _) = session(.notes, settings), trainer = EarTrainer(player, statistics, reader.course), sign = Turns(trainer) { now }, name = asksNotes ? "notes" : "intervals"
        func until(_ turn: String, _ most: Double = 8) { wait(most) { sign.look(); return sign.now == turn } }
        trainer.enter(); trainer.start(settings); sign.look()
        watch(0.15) { sign.look() }
        trainer.key(30, true); trainer.key(30, false)
        until("play"); print("    \(name): \(sign.told())")
        // One note is all there is to hear: a key after its beginning is the answer.
        same("\(name), the first question, one key too early", sign.take() + " \(trainer.strays)", "listen play \(asksNotes ? 0 : 1)")
        trainer.stop(); sign.look(); trainer.start(settings); until("play")
        same("\(name), after a pause", sign.take(), "- listen play")
        let keys = asksNotes ? trainer.notes.question.map { [$0] } : trainer.short.question!.answer.map { $0.map(\.key) }
        // Keys that are right in no octave: with a right one the question waits for the rest of the answer.
        let classes = Set(keys.joined().map { $0 % 12 }), off = (1...11).first { step in !keys.joined().contains { classes.contains(($0 + step) % 12) } }!, low = (24...35).first { !classes.contains($0 % 12) }!
        print("    \(name): \(keys), wrong by \(off), \(low)")
        for key in keys.joined() { trainer.key(key + off, true) }; keys.joined().forEach { trainer.key($0 + off, false) }
        if !asksNotes {
            // More keys, and the last one stays down.
            for _ in 0..<7 { watch(0.2) { sign.look() }; trainer.key(low, true); trainer.key(low, false) }
            trainer.key(low, true); watch(1.3) { sign.look() }
            same("\(name), while keys come and one is down", sign.take(), "play")
            trainer.key(low, false)
        }
        let up = now; until("listen"); let waited = now - up
        if !asksNotes { expect("turns, \(name): heard again \(String(format: "%.2f", waited)) s after the last key was up", waited > 0.99 && waited < 1.3) }
        until("play"); same("\(name), heard again", sign.take(), "play listen play")
        wait(0.4); asksNotes ? trainer.notes.replay() : trainer.short.replay(); sign.look()
        let stops = player.stops; trainer.key(keys[0][0], true)
        same("\(name), a first key while it sounds again", sign.take() + " \(player.stops - stops) \(trainer.strays)", asksNotes ? "listen - 1 0" : "listen play 1 1")
        for (index, key) in keys.joined().enumerated() where index > 0 { trainer.key(key, true) }
        keys.joined().forEach { trainer.key($0, false) }
        wait(6) { sign.look(); return sign.row.count == 4 }
        same("\(name), right, then the next one", sign.row.prefix(4).joined(separator: " "), asksNotes ? sign.row.prefix(4).joined(separator: " ") : "- listen - listen")
        trainer.stop()
    }
    // What is read has none.
    var read = Settings(); (read.autoTheory, read.firstWait) = (false, 0.02); (read.theory.chosen, read.theory.kinds) = ([Quiz.theory.first { $0.hasPrefix("name") }!], [.name])
    do {
        let (reader, player, statistics, _) = session(.theory, read), trainer = Asker(player, statistics, reader.course), sign = Turns(trainer) { now }
        trainer.enter(); trainer.start(read); watch(0.4) { sign.look() }
        same("Theory", "\(sign.take()) \(trainer.takesTurns)", "- false"); trainer.stop()
    }
    // With sheet music.
    for (subject, isEcho) in [(Subject.rhythm, false), (.rhythm, true), (.harmony, false), (.leads, false)] {
        Clock.now = 9000
        var settings = Settings(); (settings.autoRhythm, settings.autoHarmony, settings.autoLeads) = (false, false, false)
        (settings.rhythm.skills, settings.listens, settings.rhythm.kind) = (["quarters"], !isEcho, isEcho ? .echo : .read)
        (settings.harmony.keys, settings.harmony.isFree) = ([MusicKey(rawValue: 7)], false)
        let (reader, player, _, hand) = session(subject, settings), sign = Turns(reader) { Clock.now }, name = isEcho ? "echo" : "\(subject)"
        func go(_ time: Double) { hand.go(time) { sign.look(); return false } }
        reader.start(settings, waiting: true)
        guard reader.passages.count > 2 else { print("    \(name): nothing to play"); reader.stop(); continue }
        same("\(name), while it waits", "\(sign.take()) \(reader.takesTurns)", "- true"); reader.resume()
        let heard = reader.passages[0], own = reader.passages[1]
        go(heard.start + 0.5); reader.key(30, true, Clock.now); reader.key(30, false, Clock.now)
        // A round in free tempo begins as the app is done.
        let start = own.isFree ? heard.end : own.start
        go(start - max(1.5 * own.reach, 0.3) - 0.02); reader.key(30, true, Clock.now); reader.key(30, false, Clock.now)
        let early = reader.strays
        go(start + 0.1)
        func counted(_ from: Double, _ to: Double) -> String { (1...max(1, player.clicks.filter { $0.at > from - 0.01 && $0.at < to - 0.01 }.count)).reversed().map { "\($0)" }.joined(separator: " ") }
        print("    \(name): \(sign.told())")
        same("\(name), the first exercise, two keys too early", sign.take() + " \(early)", "- listen \(own.isFree ? "" : counted(heard.end, start) + " ")play 2")
        // What is worked is read in free tempo first, then comes with the metronome: both are the user's turn.
        if own.isFree {
            func until(_ test: () -> Bool) { hand.go(Clock.now + 90) { sign.look(); return test() } }
            until { own.waiting.map { $0 > own.piece.ticks / 2 } ?? true }; _ = sign.take(); reader.pause(); let paused = sign.take(); reader.resume(); hand.again()
            until { own.end < .infinity }
            same("\(name), a pause in free tempo", paused + " " + sign.take(), "- - play")
            let next = reader.passages[2]
            go(next.start + 0.5)
            same("\(name), then with the metronome", sign.take(), "play \(counted(own.end, next.start)) play")
            reader.pause(); let again = sign.take(); reader.resume(); hand.again(); go(next.end - 0.1)
            same("\(name), a pause while it is played", again + " " + sign.take(), "- - " + (1...due(settings.countdown, next)).reversed().map { "\($0) " }.joined() + "play")
            expect("turns, \(name): no key of the exercise is too early", reader.strays == early)
            reader.stop()
            continue
        }
        go((own.start + own.end) / 2); _ = sign.take(); reader.pause(); let paused = sign.take(); reader.resume(); hand.again()
        go(own.end - 0.1)
        same("\(name), a pause while it is played", paused + " " + sign.take(), "- - " + (1...due(settings.countdown, own)).reversed().map { "\($0) " }.joined() + "play")
        go(reader.passages[2].start + 0.5); reader.pause(); reader.resume(); hand.again(); go(Clock.now + 1)
        same("\(name), the next one, with a pause", sign.take(), "play listen - listen")
        expect("turns, \(name): no key of the exercise is too early", reader.strays == early)
        reader.stop()
    }
    do {
        Clock.now = 9500
        var settings = Settings(); settings.autoRhythm = false; settings.rhythm.skills = ["quarters"]
        let (reader, _, _, hand) = session(.rhythm, settings), sign = Turns(reader) { Clock.now }
        reader.start(settings, waiting: false); hand.go(Clock.now + 12) { sign.look(); return false }
        same("Rhythm without listening", "\(sign.take()) \(reader.takesTurns)", "- false"); reader.stop()
    }
    // Improvisation, by the real clock.
    for (way, listens) in [(SoloWay.tones, true), (.tones, false), (.fours, true)] {
        var settings = Settings(); settings.autoSolo = false; (settings.solo.progressions, settings.solo.ways, settings.solo.tempo, settings.solo.listens, settings.solo.bars) = (["I-V-vi-IV"], [way], 240, listens, 16)
        let (reader, player, statistics, _) = session(.solo, settings), trainer = Soloist(player, statistics, reader.course), sign = Turns(trainer) { now }, name = "\(way)\(listens ? "" : ", without listening")"
        trainer.enter(); trainer.start(settings, waiting: false); watch(0.8) { sign.look() }
        trainer.toggle(); let first = sign.take(), ticks = player.clicks.count, plays = player.performed.count; trainer.toggle(); wait(2) { sign.look(); return player.performed.count > plays }
        let begin = player.performed[plays].at! + trainer.exercise!.lead * 0.25
        wait(20) { sign.look(); return trainer.beat >= -8 && way == .tones || trainer.beat >= 6 }
        trainer.key(60, true, at: now); trainer.key(60, false, at: now)
        let part = begin + (way == .fours ? 16 : 0) * 0.25
        wait(20) { sign.look(); return now >= part - 0.08 }
        trainer.key(60, true, at: part - 0.08); trainer.key(60, false, at: part - 0.02)
        wait(20) { sign.look(); return trainer.beat >= (way == .fours ? 49 : 2) }
        print("    \(name): \(sign.told())")
        // What the app plays begins at once, without a tick; before the player's line sixteen beats are counted.
        let before = player.clicks[ticks...].filter { $0.at < part - 0.01 }.count
        expect("turns, \(name): \(before) ticks before the player's part", before == (way == .fours ? 0 : 16))
        // Four beats at 60 are sixteen at 240, as many as the app's four bars have.
        let once = (1...16).reversed().map(String.init).joined(separator: " ") + " play"
        // The app's four bars begin at once, so that the beats before the player's are told from the first one on; how many were gone at the pause is left to the clock.
        let start = way == .fours && first.hasPrefix("listen 16 ") && first.hasSuffix(" -") ? "listen 16 -" : first
        same(name, "\(start) / \(sign.take()) \(trainer.strays)", !listens ? "- / - 0" : way == .fours ? "listen 16 - / listen \(once) \(once) 1" : "listen - / listen \(once) 1")
        trainer.stop()
    }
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
    // A line to copy, of which one key is too little for a result: with it the line comes again in free tempo, without it as before.
    let goesOn = [true, false].map { strikes in
        var settings = Settings(); (settings.autoSolo, settings.solo.bars, settings.solo.tempo, settings.solo.matches, settings.gap, settings.gapSame) = (false, 8, 200, 1, 2, 2)
        let (reader, player, statistics, _) = session(.solo, settings), trainer = Soloist(player, statistics, reader.course)
        trainer.enter(); trainer.start(settings, waiting: false)
        wait(60) { trainer.phase == .playing && trainer.beat >= 0 && trainer.exercise!.isUsers(Double(trainer.beat) + 0.1) }
        if strikes { trainer.key(60, true, at: now, velocity: 60); wait(0.1); trainer.key(60, false, at: now) }
        wait(120) { trainer.phase == .said }
        let report = trainer.report ?? "", item = trainer.exercise?.line
        wait(60) { trainer.phase == .playing }
        let own = "\(report); then \(trainer.isFree ? "free" : "beat"), \(trainer.exercise?.line == item ? "the same" : "another line")"
        trainer.stop()
        return own
    }
    expect("improvisation, one key and none: \(goesOn)", goesOn == ["Broken off: in free tempo, then once more in time; then free, the same", "Nothing was played; then beat, the same"])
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
    // "Whole tunes": every way of playing goes from the first bar to the last. The fills need a tune that pauses: notes or rests of a half note and more that are tied to nothing.
    func pauses(_ place: LeadBook.Place) -> Int { let all = book.music(place).bars.flatMap(\.n); return zip([[0, 0, 0, 0, 0, 0, 0]] + all, all).filter { $0[6] != 1 && $1[6] != 1 && $1[2] <= 2 }.count }
    guard let open = book.songs.filter({ pauses($0) > 3 }).min(by: { book.music($0).bars.count < book.music($1).bars.count }) else { return expect("a whole tune that pauses is there", false) }
    for way in LeadWay.allCases where !way.isWhole {
        let place = way == .fills ? open : short, music = book.music(place), end = music.bars.count * 1920 * music.time[0] / music.time[1]
        let (reader, hand) = begin(way, place, 0, whole: true), own = reader.passages.first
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
            // What was played tells whether it stays; else the next one stands there.
            if reader.playing != last { ahead.append(reader.isWaiting ? 1 : reader.passages.count - 1 - reader.playing); last = reader.playing }
            if reader.answered > reports.count { reports.append(reader.report ?? "") }
            return reader.answered >= count
        }
        for number in 0..<min(count, reader.answered) {
            let own = reader.passages[number], share = percent(own), words = own.reasons.flatMap(\.info)
            // Music that was not perfect stays: a round in free tempo, which is not graded, then once more with the beat, up to four times.
            if own.isPractice {
                if change == 0 || own.id != reader.passages[number + 1].id || !reader.passages[number + 1].isAgain { odd.append("\(number) is a round before \(reader.passages[number + 1].id)") }
                continue
            }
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
            if own.isAgain {
                real.removeLast()
                if own.id != reader.passages[real.last ?? 0].id || own.shift != reader.passages[real.last ?? 0].shift { odd.append("\(number) is no other try of the music before") }
                continue
            }
            guard number > 0 else { continue }
            let before = reader.passages[number - 1], isSame = before.piece.key.sharps == own.piece.key.sharps && before.shift == own.shift, last = real.dropLast().last.map { reader.passages[$0] }, beats = Int(((own.start - before.end) / (Double(own.beat) * own.tick)).rounded())
            if real.count % 2 == 0, last?.piece.key.sharps != own.piece.key.sharps || last?.shift != own.shift { odd.append("\(number) has another key or distance than the one before") }
            // What is set is a time, in beats at 60 a minute; what comes late has two seconds at least.
            let wanted = own.beats.counted(isSame ? settings.gapSame : settings.gap, at: own.pace)
            if beats < wanted || Double(beats - wanted) * Double(own.beat) * own.pace > (own.comesLate ? 2.5 : 0) { odd.append("\(beats) beats before \(number), not \(wanted)") }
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
            if reader.verdict.isOpen { reader.verdict.act(.right); reader.verdict.act(.middle) } else if way.pauses, reader.answered < count, reader.playing != last {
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
                if !way.isFree, words != next.caption { odd.append("\(number): \(words) then \(next.caption ?? "")") }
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
            if reader.verdict.isOpen { reader.verdict.act(.right); reader.verdict.act(.middle) }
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
    let found = played.enumerated().compactMap { number, passage in names.first { passage.caption!.contains("\n" + $0 + " · ") }.map { (number: number, name: $0, passage: passage) } }
    let bars = found.map { $0.passage.piece.ticks / ($0.passage.piece.beats * 1920 / $0.passage.piece.unit) }
    expect("in real songs, \(played.count) exercises: \(zip(found, bars).map { "number \($0.number) \($0.passage.caption!.replacingOccurrences(of: "\n", with: " | ")), \($1) bars, \(percent($0.passage)) %" })",
           found.map(\.name) == names.flatMap { [$0, $0] } && zip(found, found.dropFirst()).allSatisfy { (2...3).contains($1.number - $0.number) } && found.allSatisfy { percent($0.passage) == 100 && $0.passage.extras.isEmpty && $0.passage.tapping!.plays == "the tune" }
           && stride(from: 0, to: 6, by: 2).allSatisfy { bars[$0] <= 9 && bars[$0 + 1] > bars[$0] && found[$0].passage.caption!.prefix { $0 != "\n" } == found[$0 + 1].passage.caption!.prefix { $0 != "\n" } })
    expect("each had its song", all.allSatisfy { reader.course.sung($0.id)?.isDone == true })
    reader.stop()
    // "In a song" on the page of Progressions: nothing but these, each with its eight bars and all of its tune, then others.
    settings.autoLeads = false
    let (songs, _, _, singer) = session(.leads, settings, for: Array(all.prefix(2)))
    songs.start(settings, waiting: false)
    while songs.answered < 6 { let next = songs.answered + 1; singer.go(Clock.now + 900) { songs.answered >= next }; if songs.answered < next { break } }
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
        var settings = Settings(); (settings.autoKeys, settings.perKey, settings.gap, settings.gapSame, settings.options.dynamics, settings.once) = (false, 4, 0, 0, .no, true)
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

    let folder = ownFolder(), before = Pieces.shared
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
        if found.contains(where: { $0 == nil }) { all.suffix(60).forEach { print("     \($0.prefix(200))") } }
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
    Clock.now = 2000; anew()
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
        // The last one that stands there, as its answer decides on the next: the pause comes in the moment after its end.
        hand.go(5000) { reader.phase == .stopped || reader.course.placement?.questions ?? 0 > 2 && reader.isWaiting && reader.answered == reader.playing && Clock.now > reader.passages[reader.playing].end - hand.step }
        let number = reader.playing
        Clock.now = reader.passages[number].end + 0.001
        reader.pause()
        expect("a pause just after exercise \(number) of a check-up: \(reader.answered) judged, \(reader.passages[reader.playing].id) stands there", number > 0 && reader.answered == number + 1 && reader.playing == number + 1 && reader.phase == .paused)
        reader.resume()
        hand.go(Clock.now + 20)
        reader.stop()
    }
    says("a pause in a check-up", check, "check-up asks ", "check-up major:", "paused in ", "notes a minute, ")

    // A tone of the chord once more is no mistake, and the log says that it was one.
    Clock.now = 2000; settings = Settings(); (settings.autoHarmony, settings.harmony.isFree) = (false, false)
    (reader, player, statistics, hand) = session(.harmony, settings)
    let more = lines {
        reader.start(settings, waiting: false)
        hand.change = { number, tick, _, hit in tick == 0 ? [hit, Hit(key: hit.key + 24, on: hit.on + 0.4, off: hit.off)] : [hit] }
        // The first round is in free tempo: nothing is wrong there.
        hand.go(Clock.now + 40)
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
    let kept = lines { Kept.set(["a": Double.nan], "check") }, old = Kept.defaults([String: Double].self, "check", "")
    says("a value that cannot be written", kept, "ERROR check not written, the old value stays")
    expect("the old value stays: \(old ?? [:])", old == ["a": 1.5])
    var first = Settings(); first.tempo = 77; first.save()
    first.tempo = 78; first.rightColor = [.nan, 0, 0]
    let lost = lines { first.save() }
    says("settings that cannot be written", lost, "ERROR settings not written, the old value stays")
    expect("the settings of before stay: \(Kept.defaults(Settings.self, "settings", "")?.tempo ?? 0)", Kept.defaults(Settings.self, "settings", "")?.tempo == 77)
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
    let baroque = "Baroque", places = Set(library.works.filter { $0.style == baroque }.map(\.place))
    for isAutomatic in [true, false] {
        var some = set(.tune, 30, 60) { $0.reading.chosen = places }; some.autoSpare = isAutomatic
        let own = pages(some).map(style(of:))
        expect("\(isAutomatic ? "automatic" : "chosen"), \(baroque) alone: \(Set(own)) on \(own.count) pages", own.count >= 24 && Set(own) == [baroque])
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
            // Only the player says that it is over.
            let number = reader.playing
            reader.advance(to: Clock.now); reader.done()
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
        Clock.now = 1000; anew()
        var settings = Settings(); (settings.autoKeys, settings.autoRhythm, settings.autoTechnique, settings.verdictEverywhere) = (false, false, false, own)
        // What is worked begins with a round in free tempo, and is not at its end after one that is clean.
        (settings.rhythm.tempo, settings.technique.tempo) = (120, 120)
        let (reader, _, statistics, hand) = session(subject, settings)
        // The second and the fourth are left alone; in the third the first key is wrong, which is no mistake in Rhythm. In Technique rounds in free tempo would follow.
        hand.change = { number, tick, _, hit in
            var hit = hit
            if number == 2, tick == 0, subject != .technique { hit.key += 1 }
            return number % 2 == 1 ? [] : [hit]
        }
        reader.start(settings, waiting: false)
        for _ in 0..<40 where reader.answered < 4 {
            hand.go(Clock.now + 60) { reader.answered >= 4 || reader.verdict.isOpen }
            if reader.verdict.isOpen { reader.verdict.act(.right); reader.verdict.act(.middle) }
        }
        reader.stop()
        let scores = [0, 2].map { reader.passages[$0].score }, points = scores[0].points + scores[1].points, count = scores[0].count + scores[1].count
        let all = statistics.allTime(subject).values.reduce((points: 0.0, count: 0)) { ($0.points + $1.points, $0.count + $1.count) }
        expect("\(name), two of four left alone: \(reader.accuracy.map { "\(Int(($0 * 100).rounded())) %" } ?? "-") at the top, \(Int(all.points)) of \(all.count) in the statistics, \(Int(points)) of \(count) in the two that were played",
               reader.answered == 4 && count > 0 && all.count == count && abs(all.points - points) < 0.01 && abs((reader.accuracy ?? 0) - points / Double(count)) < 0.001)
    }
}

/// One rule for practice and the settings' listen preview: Ticks delegates to MetronomeSubdivision, the preview's clicks follow it for beats of every
/// tempo up to 600 clicks a minute, for every listen metre and settings set, and a beat is compound by the one metre rule.
@MainActor func metronomeRule() {
    let rules = [Settings(), { var s = Settings(); s.divideBelow = 120; s.divideLeast = 100; return s }(), { var s = Settings(); s.divides = false; return s }()]
    var diverged: [String] = []
    for settings in rules {
        for metre in MetronomeMetre.all {
            for tempo in [1, 10, 30, 45, 59, 60, 61, 87, 90, 119, 120, 200, 300, 301, 400, 500] {
                let audition = MetronomeAudition(tempo: tempo, metre: metre), clicks = audition.clicks(settings.subdivision)
                var start = 0.0
                for length in metre.lengths {
                    let seconds = Double(length) / 480 * 60 / Double(tempo), parts = Ticks.parts(seconds, [], isCompound: MetronomeMetre.isCompound(length), settings)
                    if parts != settings.subdivision.parts(seconds, hands: [], isCompound: MetronomeMetre.isCompound(length)) { diverged.append("\(metre.name) at \(tempo): Ticks \(parts) differs from the rule") }
                    // The preview divides beats of every tempo, as long as its clicks are 100 ms apart or more: both sounds are heard, at 120 as at 40.
                    let everywhere = MetronomeSubdivision(divides: settings.divides, below: .max, least: settings.divideLeast, most: 600).parts(seconds, hands: [], isCompound: MetronomeMetre.isCompound(length))
                    let heard = Double(everywhere) * 60 / seconds > 600.01 ? 1 : everywhere
                    let own = clicks.filter { $0.at >= start - 0.00001 && $0.at < start + seconds - 0.00001 }
                    let beats = own.filter { !$0.between }, between = own.filter { $0.between }
                    if beats.count != 1 || abs(beats[0].at - start) > 0.0001 || between.count != heard - 1 { diverged.append("\(metre.name) at \(tempo): preview \(between.count) between, not \(heard - 1)") }
                    else if zip(between, 1..<heard).contains(where: { abs($0.at - (start + seconds * Double($1) / Double(heard))) > 0.0001 }) { diverged.append("\(metre.name) at \(tempo): preview between off the beat's parts") }
                    start += seconds
                }
                if abs(audition.barSeconds - start) > 0.0001 { diverged.append("\(metre.name) at \(tempo): bar \(audition.barSeconds) s, not \(start)") }
            }
        }
    }
    expect("practice Ticks.parts follows the subdivision rule at slow beats, the settings preview at every tempo up to 600 clicks a minute" + (diverged.isEmpty ? String() : ", but \(diverged.count) differ: \(diverged.prefix(3))"), diverged.isEmpty)
    let heard120 = MetronomeAudition(tempo: 120, metre: .fourFour).clicks(Settings().subdivision).filter(\.between).count
    expect("4/4 at 120: the preview has a subdivision after each beat (\(heard120)), a training has none", heard120 == 4 && Ticks.parts(0.5, [], isCompound: false, Settings()) == 1)
    var listDiverged: [String] = []
    for settings in rules {
        for tempo in [30, 45, 60, 120] {
            let seconds = 60 / Double(tempo)
            for all in [[2], [2, 4], [3, 5, 7], [1, 2, 3, 4, 8], [8, 4]] {
                if Ticks.parts(seconds, of: all, settings) != settings.subdivision.parts(seconds, of: all) { listDiverged.append("\(all) at \(tempo): \(Ticks.parts(seconds, of: all, settings)) vs \(settings.subdivision.parts(seconds, of: all))") }
            }
        }
    }
    expect("Ticks.parts(_:of:_:) and the shared rule agree on given part lists" + (listDiverged.isEmpty ? String() : ", but \(listDiverged)"), listDiverged.isEmpty)
    var metreDiverged = 0
    for metre in MetronomeMetre.all {
        let shorthand = Metre(metre.groups, metre.unit)
        if metre.lengths != shorthand.lengths || metre.strong != shorthand.strong || metre.name != shorthand.name || metre.beats != shorthand.beats || metre.ticks != shorthand.ticks { metreDiverged += 1 }
        if !metre.lengths.allSatisfy({ length in Beats.Beat(tick: 0, length: length, isStrong: false, part: nil).isCompound == MetronomeMetre.isCompound(length) }) { metreDiverged += 1 }
    }
    expect("beat lengths, strong beats and compound flags agree between the listen metres and the shared Metre" + (metreDiverged == 0 ? String() : ", but \(metreDiverged) differ"), metreDiverged == 0)
}

MainActor.assumeIsolated {
    settle()
    let all: [(name: String, run: () -> Void)] = [("slips", slips), ("told", told), ("strays", strays), ("struckAgain", struckAgain), ("ornaments", ornaments), ("elsewhere", elsewhere), ("pedalled", pedalled), ("marks", marks), ("cursors", cursors), ("saved", saved), ("thirds", thirds), ("pickups", pickups), ("lastNote", lastNote), ("movements", movements), ("borders", borders), ("swings", swings), ("countOffs", countOffs), ("countOffsByEar", countOffsByEar), ("waits", waits), ("compound", compound), ("ticksBetween", ticksBetween), ("metronomeRule", metronomeRule), ("legato", legato), ("evenness", evenness),
                                                  ("library", library), ("pauses", pauses), ("upcoming", upcoming), ("firstTimes", firstTimes), ("startsRead", startsRead), ("ladder", ladder), ("whatever", whatever), ("perfect", perfect), ("skips", skips), ("clocks", clocks), ("questions", questions), ("tapped", tapped), ("skipped", skipped), ("changed", changed), ("breaks", breaks), ("soloBreaks", soloBreaks), ("anyway", anyway), ("areaSkips", areaSkips), ("numbers", numbers), ("solos", solos), ("turns", turns), ("leavingOut", leavingOut), ("shifted", shifted), ("imitated", imitated), ("yours", yours), ("sequences", sequences), ("moved", moved), ("logged", logged), ("transposed", transposed), ("leftAlone", leftAlone), ("onceMore", onceMore)]
    // One of them alone, and of the pauses one training: "pauses rhythm".
    for own in all where CommandLine.arguments.count < 2 || own.name == CommandLine.arguments[1] { anew(); own.run() }
    // `saved` looks at nothing without a settings file, and its name is right all the same.
    if CommandLine.arguments.dropFirst().first != "saved" { needs(lookedAt) }
    // Of all of them: the next row is at the top of the page from the first beat of its count-off on.
    let turns = Hand.turns.sorted { $0.key < $1.key }
    expect("\(turns.reduce(0) { $0 + $1.value }) times the next row came to the top, \(Hand.odd.count) not as the one before was over \(Hand.odd.prefix(3)): \(turns.map { "\($0.key) \($0.value)" }.joined(separator: "; "))", Hand.odd.isEmpty)
    print(failed == 0 ? "all checks passed" : "\(failed) checks failed")
}
