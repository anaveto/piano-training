// Drives whole sessions with a clock and a keyboard of their own, through the same entry points as the app: what a slip costs, chords struck
// one after the other, the metronome before a pickup, a pause at the end, exercises without a gap, legato at speed, evenness in Rhythm.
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
        var pairs = 0, joined = 0, wrong: [String] = [], songs = 0, sounds = 0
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
                let beat = next.tick * Double(next.beat), beats = (next.start - last.end) / beat, heard = player.clicks.filter { $0.at > last.end - 0.01 && $0.at < next.start - 0.01 }.count
                pairs += isSame ? 1 : 0
                // Without a wait another beat or tempo is counted off all the same, by two.
                let wanted = gap > 0 ? isSame ? same : gap : next.goesOn ? 0 : 2
                if next.goesOn { joined += 1 }
                if abs(beats - Double(wanted)) > 0.01 || heard != Int(beats.rounded()) { wrong.append("\(last.id) to \(next.id): \(beats) beats, \(heard) heard") }
                if next.goesOn, gap > 0 { wrong.append("\(next.id) has no heading") }
                if !next.goesOn, gap == 0, next.beat == last.beat, next.tempo == last.tempo { wrong.append("\(next.id) has a heading") }
                // The page says the same at the end of the row before.
                let row = reader.rows.last { $0.passage === last }!
                if reader.ending(of: row) != (next.goesOn ? .goesOn : .counted(wanted)) || reader.counted(after: row) != wanted { wrong.append("\(last.id): the sign at its end is \(String(describing: reader.ending(of: row))), \(reader.counted(after: row)) counted") }
            }
            songs += reader.passages.filter { !$0.piece.sung.isEmpty }.count; sounds += player.performed.count
            wrong += reader.passages.filter { $0.caption?.contains("singer") == true }.map { "\($0.id): \($0.caption!)" }
            reader.stop()
        }
        expect("the user's settings, waits \(gap) and \(same): \(pairs) pairs in one key, \(joined) joined without a count, \(songs) songs, \(sounds) sounds of the app, wrong \(wrong.count) \(wrong.prefix(3))", pairs > 3 && songs > 3 && sounds == 0 && wrong.isEmpty && (joined > 3) == (gap == 0))
    }
}

/// Note by note the cursor moves on every beat, through rests and held notes, and on each note between two beats.
@MainActor func steps(_ name: String, _ bar: String, _ time: (Int, Int), _ wanted: [Int]) {
    let own = sheet([(0, bar)], time: time), piece = try! own.engraved(theEngraver, flows: true).piece, line = piece.lines[0], edges = line.edges
    var last = -1.0, moves: [Int] = []
    for now in 0..<piece.bar {
        let x = line.cursor(Double(now), .notes, beat: piece.beat, bars: own.begins, edges: edges)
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
    steps("6/8", "C5:4. G5:8 E5:8 C5:8 | C5:2.", (6, 8), [0, 240, 480, 720, 960, 1200])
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
    for tempo in [60, 80, 100, 120, 160] {
        Clock.now = 2000; Speeds.shared = Speeds(isKept: false)
        var settings = Settings(); settings.autoTechnique = false; (settings.gap, settings.gapSame) = (4, 4)
        (settings.technique.pushes, settings.technique.tempo, settings.technique.keys, settings.technique.materials, settings.technique.forms) = (true, tempo, [MusicKey(rawValue: 7), MusicKey(rawValue: 8)], ["major"], [.run])
        let (reader, player, _, hand) = session(.technique, settings); reader.start(settings, waiting: false)
        let own = reader.passages[0]
        hand.go(own.end + 0.7)
        while reader.passages.count < 2 || Clock.now < reader.passages[1].start - 0.005 { hand.go(Clock.now + 0.004) }
        let next = reader.passages[1], count = player.clicks.filter { $0.at > own.end - 0.01 && $0.at < next.start - 0.001 }.count
        let beats = Int(((next.start - own.end) * Double(tempo) / 60).rounded())
        expect("\(beats) beats between two exercises at \(tempo), \(count) of them heard", (beats, count) == (tempo <= 80 ? 4 : tempo <= 120 ? 5 : 6, tempo == 160 ? 4 : 3))
        reader.stop()
    }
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
            if let least = zip(all, all.dropFirst()).map({ $1 - $0 }).min(), least < 0.199 { odd.append("\(Int(1000 * least)) ms between two") }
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
    // Here the metronome counts eighths: 60 of them a minute at 30.
    for (tempo, parts) in [(25, 2), (30, 1), (45, 1)] { read("6/8 in eighths", eighths, tempo, parts) }
    for (tempo, parts) in [(30, 6), (45, 6), (55, 1), (60, 1)] { read("three against two", against, tempo, parts) }
    for tempo in [30, 45] { read("4/4", plain, tempo, tempo == 30 ? 4 : 2, pauses: true); read("three against two", against, tempo, 6, pauses: true) }
    var off = Settings(); off.divides = false
    read("switched off, 4/4", plain, 30, 1, with: off)
    var some = Settings(); (some.options.clickBars, some.options.silentBars) = (1, 1)
    read("every other bar silent, 4/4", plain, 45, 2, with: some)
    func tap(_ name: String, _ tempo: Int, _ parts: Int, pauses: Bool = false, _ change: (inout Rhythm) -> Void) {
        var settings = Settings(); settings.autoRhythm = false; settings.rhythm.tempo = tempo; change(&settings.rhythm)
        check("Rhythm, \(name) at \(tempo)\(pauses ? " after a pause" : "")", .rhythm, settings, nil, parts, pauses: pauses)
    }
    for (tempo, parts) in [(39, 4), (45, 2), (60, 1)] { tap("syncopated eighths, the beat in the other hand", tempo, parts) { ($0.skills, $0.hands) = (["syncopes"], .beatLeft) } }
    for (tempo, parts) in [(20, 6), (30, 3), (45, 3), (60, 1)] { tap("three to a beat", tempo, parts, pauses: tempo == 30) { ($0.skills, $0.metres) = (["compound"], [Metre([3, 3], 8)]) } }
    for (tempo, parts) in [(45, 2), (60, 1)] { tap("swing", tempo, parts) { $0.skills = ["swing"] } }
    for (tempo, parts) in [(45, 6), (60, 1)] { tap("three against two", tempo, parts) { ($0.kind, $0.ratio) = (.against, Ratio()) } }
    tap("five against four", 30, 1) { ($0.kind, $0.ratio) = (.against, Ratio(right: 5, left: 4)) }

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
        expect("Improvisation, \(name)\(isSwung ? ", swung" : ""): \(parts) ticks to a beat, \(all.count) in all, the beats \(loud)\(odd.isEmpty ? "" : ", but \(odd)")", odd.isEmpty && all.count >= 6 * parts && loud.prefix(4) == [0, 1, 2, 3] && (isSwung ? loud.dropFirst(4).allSatisfy { $0 % 2 == 1 } : loud == Array(loud.indices)))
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
            let (reader, player, _, hand) = session(subject, settings); reader.start(settings, waiting: false)
            while reader.passages.count < 9 { hand.go(reader.passages.last!.end + 0.1) }
            var odd: [String] = [], kinds: Set<Bool> = []
            for (last, next) in zip(reader.passages, reader.passages.dropFirst()).prefix(7) {
                let isSame = last.piece.key.sharps == next.piece.key.sharps, beats = Int(((next.start - last.end) / next.tick / Double(next.beat)).rounded()), own = isSame ? same : gap
                let count = player.clicks.filter { $0.at > last.end - 0.01 && $0.at < next.start - 0.001 }.count
                kinds.insert(isSame)
                if beats != (next.goesOn ? 0 : own == 0 ? 2 : own) || count != beats || next.goesOn && own != 0 { odd.append("\(isSame) \(beats) beats, \(count) heard, goes on \(next.goesOn)") }
            }
            expect("\(subject.rawValue), \(gap) and \(same) beats between two exercises\(odd.isEmpty ? "" : ": \(odd)")", odd.isEmpty && (subject == .rhythm || kinds.count == 2))
            if gap == 0, same == 0, subject == .rhythm { expect("without a wait a rhythm goes on without a heading", reader.passages.dropFirst().prefix(7).allSatisfy(\.goesOn)) }
            reader.stop()
        }
    }
}

/// Where any key counts, a second key that the same hand strikes with a note makes that note wrong; later it is a wrong key by itself. Both cost one note.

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
            for _ in 0..<3 {
                Clock.now = 1000; var settings = Settings(); settings.autoRhythm = false; (settings.rhythm.skills, settings.rhythm.tempo) = ([skill], tempo)
                let (reader, _, _, hand) = session(.rhythm, settings); reader.start(settings, waiting: false)
                let own = reader.passages[0]
                hand.change = { _, tick, _, hit in let off = (tick / 120 % 2 == 1 ? swing : 0) + bell(width); return [Hit(key: hit.key, on: hit.on + off, off: hit.off + off)] }
                hand.go(own.end + 1.3); sum += own.score.points / Double(own.score.count) / 3; reader.stop()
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
            let isShort = music.notes.contains { $0.touch == .staccato && $0.key == hit.key && abs(100 + Double($0.start) * passage.tick - hit.on) < 0.002 }
            return isShort ? Hit(key: hit.key, on: hit.on, off: (hit.on + hit.off) / 2) : hit
        })
        count += 1; if passage.score.points < Double(passage.score.count) { wrong.append(library.id(index)) }
    }
    expect("\(count) extracts of the library exactly played, below 100 %: \(wrong.count) \(wrong.prefix(4))", count > 0 && wrong.isEmpty)
}

MainActor.assumeIsolated {
    settle()
    // One part by its name alone.
    if CommandLine.arguments.dropFirst().first == "page" { pedalled(); cursors(); saved(); exit(failed == 0 ? 0 : 1) }
    slips(); pedalled(); cursors(); saved(); thirds(); pickups(); lastNote(); borders(); countOffs(); waits(); ticksBetween(); legato(); evenness(); library()
    print(failed == 0 ? "all checks passed" : "\(failed) checks failed")
}
