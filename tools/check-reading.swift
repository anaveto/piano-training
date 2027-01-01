// Plays every exercise in every key to the judge and compares the colours with what was played.
//   tools/session/build.sh OUT tools/check-reading.swift -O     with the keys of tools/player.swift
//   check-reading [BANKS GRADE...]     without them each grade of the banks beside it: a run that names none would check nothing
// Grade 1 is the piece with slurs and staccato in sight-reading/marks, made into a bank by make-bank.py.
import Foundation

// Without check-ups (tools/check-skills.swift has them).
UserDefaults.standard.register(defaults: ["checkUp": false])
/// The lengths by their percentage alone; what holds for long notes is in check-cursor.swift.
func percent() -> Settings {
    var settings = Settings()
    settings.longest = 100_000
    return settings
}

/// How long a plain note has to sound, in seconds, by the words of the rule and not by the app's code: longer than the next shorter length in the
/// exercise by 15 % of the difference, but at most 60 % of itself; into its last beat, at most 75 %; and no more than 1.2 s early. Before the same key it
/// may be let go 0.4 s ahead. In every case a fifth of it, and the last of tied notes, but for the 0.1 s before the same key. As short as one likes where the key
/// is struck before its end.
func asked(_ press: Press, _ piece: Piece, tick: Double, next: Double = 0.15, most: Double = 0.6, isAgain: Bool) -> Double {
    let notes = piece.notes.filter { $0.key == press.key && abs(1000 + Double($0.start) * tick - press.on) < 0.001 && $0.end > $0.start }
    // The other hand may strike the same key again before the note is over.
    let long = notes.max { $0.end < $1.end }!, length = press.off - press.on
    // Then any length is right, and so it is for a small note, an ornament or a tremolo that needs the key.
    if piece.notes.contains(where: { $0.touch == .grace ? $0.key == press.key && $0.end == $0.start && long.start < $0.start && $0.start <= long.end
        : $0.key == press.key && long.start < $0.start && $0.start < long.end || $0.ornament.map { $0.above.union($0.below).contains(press.key) } == true && $0.start < long.end && long.start < $0.end })
        || piece.extras.contains(where: { $0.keys.contains(press.key) && $0.start < long.end && long.start < $0.end }) { return 0 }
    let beat = Double(piece.isCompound ? 3 * piece.beat : Piece.quarter) * tick
    let shorter = piece.notes.filter { $0.key > 0 && $0.end > $0.start && $0.touch != .grace && $0.touch != .ornament }.map { Double($0.end - $0.start) * tick }.filter { $0 < length - 0.0001 }.max()
    var least = shorter.map { min($0 + next * (length - $0), most * length) } ?? 0
    if length > beat + 0.0001 { least = max(least, min(length - beat + next * beat, 0.75 * length)) }
    least = max(least, length - 1.2)
    if isAgain { least = min(least, length - 0.4) }
    let tied = long.last.map { length - Double($0 - long.start) * tick } ?? 0
    return max(least, 0.2 * length, tied > 0.0001 ? length - max((1 - next) * tied, isAgain ? 0.1 : 0) : 0)
}

/// Legato, staccato and plain notes held for each part of their length, at 60 beats a minute.
@MainActor func marks(_ piece: Piece, _ settings: Settings, _ meant: String) {
    var green: [String: [Double]] = [:]
    for part in stride(from: 5.5, through: 149.5, by: 1) {
        for touch in [Piece.Touch.plain, .legato, .staccato] {
            let passage = Passage(piece, settings)
            passage.schedule(start: 1000, tick: 1 / Double(Piece.quarter))
            func isMeant(_ press: Press) -> Bool {
                let notes = piece.notes.indices.filter { piece.notes[$0].key == press.key && abs(1000 + Double(piece.notes[$0].start) / Double(Piece.quarter) - press.on) < 0.001 && piece.notes[$0].end > piece.notes[$0].start }
                return piece.notes[notes[0]].touch == touch
            }
            // Staccato notes are played short, unless they are the ones tried.
            perform(passage, score(passage).map { press in
                let short = piece.notes.contains { $0.key == press.key && $0.touch == .staccato && abs(1000 + Double($0.start) / Double(Piece.quarter) - press.on) < 0.001 }
                return Press(key: press.key, on: press.on, off: press.on + (press.off - press.on) * (isMeant(press) ? part / 100 : short ? 0.4 : 1))
            })
            let tried = piece.notes.indices.filter { piece.notes[$0].touch == touch && piece.notes[$0].key > 0 && piece.notes[$0].end > piece.notes[$0].start }
            // The key that is struck again cannot be held on: up to 95 % there.
            let ok = tried.filter { passage.marks[$0] == .right }.count
            if ok == tried.count { green["\(touch)", default: []].append(part) }
        }
    }
    let text = green.sorted { $0.key < $1.key }.map { "\($0.key) \(Int($0.value.first!)) to \(Int($0.value.last!) + 1) %" }.joined(separator: ", ")
    say(text == meant, "all green when held: " + text)
}

@MainActor func check(_ grade: Int) throws {
    let bank = reading("Bach-\(grade).bank") { try Bank(URL(fileURLWithPath: (CommandLine.arguments.dropFirst().first ?? ".") + "/Bach-\(grade).bank")) }
    var bad: [String: Int] = [:], pieces = 0, marked = 0, repeats = 0, worded = 0, apart = 0, pressedInRests = 0, tried = 0, generator = Chance()
    func expect(_ name: String, _ ok: Bool) { if !ok { bad[name, default: 0] += 1 } }
    for (index, entry) in bank.entries.enumerated() where index % 4 == grade / 2 % 4 {
        let piece = bank.piece(entry), all = piece.notes.count, passage = Passage(piece, percent())
        pieces += 1
        marked += piece.notes.filter { $0.touch != .plain }.count
        if grade == 1 { continue }
        for tempo in [54.0, 120.0] {
            let start = 1000.0, tick = 60 / tempo / Double(piece.beat)
            func play(_ change: (Int, Press) -> Press?) -> [Int] {
                passage.schedule(start: start, tick: tick)
                return perform(passage, score(passage).enumerated().compactMap { change($0, $1) })
            }
            expect("exact", play { $1 } == [all, 0, 0, 0, 0])
            expect("human: up to 60 ms off, released up to 15 % early",
                   play { let l = $1.off - $1.on, s = Double.random(in: -0.06...0.06, using: &generator) * min(1, l * 3)
                          return Press(key: $1.key, on: $1.on + s, off: $1.off - l * Double.random(in: 0.05...0.15, using: &generator)) } == [all, 0, 0, 0, 0])
            // 75 to 125 % of the length is good.
            let part = Double.random(in: 0.77...0.98, using: &generator), over = Double.random(in: 1.02...1.23, using: &generator)
            // Nearer to its note than to the next one, also for repeated sixteenths.
            let shortest = Double(piece.notes.map { $0.end - $0.start }.filter { $0 > 0 }.min()!) * tick
            let off = min(0.09, 0.4 * shortest) * (Bool.random(using: &generator) ? 1 : -1)
            expect("held 77 to 98 %, 90 ms early or late", play { let l = $1.off - $1.on; return Press(key: $1.key, on: $1.on + off, off: $1.on + off + l * part) } == [all, 0, 0, 0, 0])
            // Of a rest after it at least half is heard.
            func room(_ press: Press) -> Double {
                func at(_ place: Int) -> Double { start + Double(place) * tick }
                let ends = piece.notes.filter { $0.key == press.key && $0.end > $0.start && abs(at($0.end) - press.off) < 0.001 }
                return piece.notes.filter { rest in rest.key == 0 && ends.contains { $0.end == rest.start && $0.staff == rest.staff && $0.voice == rest.voice } }.map { Double($0.end - $0.start) * tick / 2 - 0.001 }.min() ?? .infinity
            }
            expect("held 102 to 123 %, a long one less than half a second on", play { Press(key: $1.key, on: $1.on, off: $1.off + min(0.45, ($1.off - $1.on) * (over - 1), room($1))) } == [all, 0, 0, 0, 0])
            _ = play { $1 }
            expect("words: nothing after exact playing", passage.loss == nil)
            expect("score of exact playing: 100 %", passage.score.points == Double(passage.score.count) && passage.score.count == score(passage).count)
            let silent = play { _, _ in nil }, rests = piece.notes.filter { $0.key == 0 }.count
            expect("score of nothing played: 0 %", passage.score.points == 0 && passage.score.count == score(passage).count)
            expect("words: every note wrong", passage.loss == "\(passage.score.count) wrong note\(passage.score.count == 1 ? "" : "s")")
            expect("nothing played", silent == [rests, 0, all - rests, 0, 0] && !passage.isPlayed)
            if shortest > 0.5 {
                // All late, all early, all let go at once.
                _ = play { Press(key: $1.key, on: $1.on + 0.14, off: $1.off + 0.14) }
                expect("words: late", passage.loss?.hasSuffix(" late") == true)
                _ = play { Press(key: $1.key, on: $1.on - 0.14, off: $1.off - 0.14) }
                expect("words: early", passage.loss?.hasSuffix(" early") == true)
                let keysNow = score(passage)
                _ = play { Press(key: $1.key, on: $1.on, off: $1.on + ($1.off - $1.on) * 0.4) }
                let isShort = keysNow.contains { key in 0.4 * (key.off - key.on) < asked(key, piece, tick: tick, isAgain: keysNow.contains { $0.key == key.key && abs($0.on - key.off) < 0.001 }) - 0.001 }
                expect("words: too short", (passage.loss?.hasSuffix(" let go too soon") == true) == isShort)
                worded += 1
            }
            _ = play { $0 % 3 == 0 ? $1 : nil }
            expect("a third played", passage.isPlayed)
        }
        // A break at any moment, also with a chord half played; then on from the next note, by a player who may start
        // with the keys of the beat before it.
        for again in [false, true] {
            passage.schedule(start: 1000, tick: 60 / 60 / Double(piece.beat))
            let stop = Double.random(in: 1000..<passage.end, using: &generator)
            perform(passage, score(passage).filter { $0.on < stop && ($0.on < stop - 0.25 || Bool.random(using: &generator)) }, until: stop)
            passage.advance(to: stop)
            guard let next = passage.next else { continue }
            let from = next - next % piece.beat, before = piece.notes.indices.filter { piece.notes[$0].start < next }.map { passage.marks[$0] }
            passage.leave()
            passage.resume(at: next, from: from, start: 2000)
            expect("break: what was played stays as judged", zip(piece.notes.indices.filter { piece.notes[$0].start < next }, before).allSatisfy { $1 == nil || passage.marks[$0] == $1 })
            let first = passage.start + Double(again ? from : next) * passage.tick - 0.001
            let marks = perform(passage, score(passage).filter { $0.on > first })
            let missed = before.filter { $0 == .wrong }.count
            expect("break: the rest green, no wrong key", marks[2] == missed && marks[3] == 0 && marks[4] == 0 && marks[1] == before.filter { $0 == .off }.count)
        }
        // One fault at 54 beats a minute, at a note that has the room for it.
        passage.schedule(start: 1000, tick: 60 / 54 / Double(piece.beat))
        let keys = score(passage)
        func alone(_ i: Int) -> Bool { !keys.enumerated().contains { $0 != i && $1.key == keys[i].key && (abs($1.on - keys[i].on) < 1.2 || abs($1.on - keys[i].off) < 0.01) } }
        guard let at = keys.indices.filter({ keys[$0].off - keys[$0].on > 1 && alone($0) }).randomElement() else { continue }
        let heads = piece.notes.filter { $0.key == keys[at].key && abs(1000 + Double($0.start) * passage.tick - keys[at].on) < 0.001 }.count
        func least(_ i: Int, next: Double = 0.15, most: Double = 0.6) -> Double {
            asked(keys[i], piece, tick: passage.tick, next: next, most: most, isAgain: keys.contains { $0.key == keys[i].key && abs($0.on - keys[i].off) < 0.001 })
        }
        let length = keys[at].off - keys[at].on, yellow = [all - heads, heads, 0, 0, 0], green = [all, 0, 0, 0, 0]
        func fault(_ change: (Press) -> [Press]) -> [Int] {
            passage.schedule(start: 1000, tick: passage.tick)
            return perform(passage, keys.enumerated().flatMap { $0 == at ? change($1) : [$1] })
        }
        expect("0.2 s late: yellow", fault { [Press(key: $0.key, on: $0.on + 0.2, off: $0.off)] } == [all - heads, heads, 0, 0, 0])
        expect("0.2 s early: yellow", fault { [Press(key: $0.key, on: $0.on - 0.2, off: $0.off)] } == [all - heads, heads, 0, 0, 0])
        // The user's own strictness: each number does what its name says.
        do {
        func with(_ change: (inout Settings) -> Void, _ press: @escaping (Press) -> [Press]) -> (marks: [Int], passage: Passage) {
            var settings = percent(); change(&settings)
            let own = Passage(piece, settings); own.schedule(start: 1000, tick: passage.tick)
            return (perform(own, keys.enumerated().flatMap { $0 == at ? press($1) : [$1] }), own)
        }
        let late = { (press: Press) in [Press(key: press.key, on: press.on + 0.2, off: press.off)] }
        expect("reach 100 ms: 0.2 s late is red", with({ $0.reach = 100 }, late).marks[2] == heads)
        expect("reach 500 ms: 0.4 s late is yellow", with({ $0.reach = 500 }) { [Press(key: $0.key, on: $0.on + 0.4, off: $0.off + 0.2)] }.marks == [all - heads, heads, 0, 0, 0])
        for (worth, lost) in [(0, 1.0), (50, 0.5), (100, 0)] {
            let score = with({ $0.yellow = worth }, late).passage.score
            expect("yellow counts \(worth) %", abs(Double(score.count) - score.points - lost) < 1e-9)
        }
        let other = with({ $0.mistakeBeats = 0 }) { [Press(key: 21, on: $0.on + 0.05, off: $0.off)] }.passage.score, whole = with({ _ in }) { [Press(key: 21, on: $0.on + 0.05, off: $0.off)] }.passage.score
        expect("wrong key for a note: one mistake, or two with 0 beats", Double(whole.count) - whole.points == 1 && Double(other.count) - other.points == 2)
        var most = percent(); most.leastPlayed = 60
        let half = Passage(piece, most); half.schedule(start: 1000, tick: passage.tick)
        perform(half, keys.enumerated().filter { $0.offset % 3 == 0 }.map(\.element))
        expect("counts from 60 %: a third is not enough", !half.isPlayed)
        if let twice = keys.indices.first(where: { i in keys[i].off - keys[i].on > 0.9 && keys.contains { $0.key == keys[i].key && abs($0.on - keys[i].off) < 0.001 } }) {
            let length = keys[twice].off - keys[twice].on
            func lifted(_ part: Double, _ change: (inout Settings) -> Void) -> Int {
                var settings = percent(); change(&settings)
                let own = Passage(piece, settings); own.schedule(start: 1000, tick: passage.tick)
                return perform(own, keys.enumerated().map { $0 == twice ? Press(key: $1.key, on: $1.on, off: $1.on + part * ($1.off - $1.on)) : $1 })[1]
            }
            tried += 1
            expect("same note again: 52 % is short as the rule says", (lifted(0.52) { _ in } > 0) == (0.52 * length < least(twice)))
            expect("same note again: let go 380 ms ahead", lifted(1 - 0.38 / length) { _ in } == 0)
            expect("the limits can be set", (lifted(0.52) { $0.nextShare = 0; $0.leastShare = 30 } > 0) == (0.52 * length < least(twice, next: 0, most: 0.3)))
        }
        }
        for part in [0.3, 0.5, 0.7, 0.9] {
            expect("held \(Int(part * 100)) %: as the rule says", fault { [Press(key: $0.key, on: $0.on, off: $0.on + part * length)] } == (part * length < least(at) ? yellow : green))
        }
        expect("held a little less than asked: yellow", fault { [Press(key: $0.key, on: $0.on, off: $0.on + least(at) - 0.02)] } == yellow)
        expect("held a little more than asked: right", fault { [Press(key: $0.key, on: $0.on, off: $0.on + least(at) + 0.02)] } == green)
        let again = keys.filter { $0.key == keys[at].key && $0.on > keys[at].on }.map(\.on).min() ?? .infinity
        let isLast = keys[at].off >= 1000 + Double(piece.ticks) * passage.tick - 0.001
        if isLast { expect("the last note: held 130 %", fault { [Press(key: $0.key, on: $0.on, off: $0.on + 1.3 * length)] } == green) }
        expect("held 130 %: yellow, into a rest the rest red", isLast || again < keys[at].on + 1.35 * (keys[at].off - keys[at].on) || { $0[1] == heads || $0[1] == 0 && $0[2] == 1 }(fault { [Press(key: $0.key, on: $0.on, off: $0.on + 1.3 * ($0.off - $0.on))] }))
        // The switches: what is off is not judged, the rest still is.
        func with(_ change: (inout Settings) -> Void, _ fault: (Press) -> [Press]) -> [Int] {
            var settings = percent()
            change(&settings)
            let passage = Passage(piece, settings)
            passage.schedule(start: 1000, tick: 60 / 54 / Double(piece.beat))
            return perform(passage, keys.enumerated().flatMap { $0 == at ? fault($1) : [$1] })
        }
        let late = { (p: Press) in [Press(key: p.key, on: p.on + 0.2, off: p.off)] }, short = { (p: Press) in [Press(key: p.key, on: p.on, off: p.on + 0.3)] }
        expect("timing off: late is green, short yellow", with({ $0.judgeTiming = false }, late) == [all, 0, 0, 0, 0] && with({ $0.judgeTiming = false }, short) == (0.3 < least(at) ? yellow : green))
        expect("length off: short is green, late yellow", with({ $0.judgeLength = false }, short) == [all, 0, 0, 0, 0] && with({ $0.judgeLength = false }, late) == [all - heads, heads, 0, 0, 0])
        // Never more than half of the way to the next note of the hand.
        let isApart = !keys.contains { abs($0.on - keys[at].on) > 0.001 && abs($0.on - keys[at].on) < 0.45 }
        expect("timing within 200 ms", !isApart || with({ $0.timing = 225 }, late) == [all, 0, 0, 0, 0])
        expect("length up to 75 % over", again < keys[at].on + 1.35 * length || with({ $0.length = 75 }) { [Press(key: $0.key, on: $0.on, off: $0.on + 1.3 * length)] }[1] == 0)
        expect("0.5 s late: red", fault { [Press(key: $0.key, on: $0.on + 0.5, off: $0.off)] } == [all - heads, 0, heads, 0, 0])
        let used = Set(keys.map(\.key)), other = ((keys[at].key + 1)...).first { !used.contains($0) }!
        let wrong = fault { [Press(key: other, on: $0.on, off: $0.off)] }
        expect("wrong key: red, and marked", wrong[2] >= heads && wrong[1] == 0 && wrong[4] == 1)
        // A wrong key for a note counts as the note not played, once.
        func counted(_ change: (Press) -> [Press]) -> [Double] { _ = fault(change); return [passage.score.points, Double(passage.score.count)] }
        let full = Double(keys.count), left = counted { _ in [] }
        expect("note left out: one mistake", left == [full - 1, full])
        for late in [-0.25, -0.05, 0, 0.1, 0.35, 0.8] {
            let instead = counted { [Press(key: other, on: $0.on + late, off: $0.off)] }
            expect("another key instead, \(late) s late: the same", instead == left)
        }
        expect("another key as well: one mistake", counted { [$0, Press(key: other, on: $0.on + 0.02, off: $0.off)] } == [full, full + 1])
        expect("two other keys instead: two", counted { [Press(key: other, on: $0.on, off: $0.on + 0.2), Press(key: other, on: $0.on + 0.4, off: $0.off)] } == [full - 1, full + 1]
               || piece.notes.contains { $0.key == 0 })
        if let rest = piece.notes.first(where: { $0.key == 0 && Double($0.end - $0.start) * passage.tick > 0.8 }) {
            let edge = rest.staff == 0 ? keys.map(\.key).max()! + 1 : keys.map(\.key).min()! - 1, on = 1000 + Double(rest.start) * passage.tick + 0.4
            passage.schedule(start: 1000, tick: passage.tick)
            perform(passage, keys + [Press(key: edge, on: on, off: on + 0.2)])
            pressedInRests += 1
            expect("a key in a rest: one mistake", passage.score == (full, Int(full) + 1))
        }
        // Lifted to play the same note again.
        let repeated = keys.indices.filter { i in keys.contains { $0.key == keys[i].key && abs($0.on - keys[i].off) < 0.01 } }
        func lifted(_ part: Double) -> [Int] {
            passage.schedule(start: 1000, tick: passage.tick)
            return perform(passage, keys.enumerated().map { i, key in repeated.contains(i) ? Press(key: key.key, on: key.on, off: key.on + part * (key.off - key.on)) : key })
        }
        repeats += repeated.count
        func isSoon(_ part: Double) -> Bool { repeated.contains { part * (keys[$0].off - keys[$0].on) < least($0) - 0.0001 } }
        for part in [0.15, 0.52, 0.65, 0.8] { expect("lifted at \(Int(part * 100)) % before the same note: as the rule says", (lifted(part)[1] > 0) == isSoon(part) && (isSoon(part) || lifted(part) == green)) }
        // One hand alone: the other staff has no colour and does not count.
        for hand in 0..<2 {
            let one = Passage(piece, percent(), tempo: 54, hand: hand)
            one.schedule(start: 1000, tick: passage.tick)
            let mine = piece.notes.filter { $0.staff == hand }.count, marks = perform(one, score(one))
            expect("one hand alone: its staff green, the other not judged", marks == [mine, 0, 0, all - mine, 0] && one.score.points == Double(one.score.count) && one.score(of: 1 - hand).count == 0)
            passage.schedule(start: 1000, tick: passage.tick)
            perform(passage, score(one))
            let shares = (0..<2).map { passage.score(of: $0) }
            // A key that both staves have within a beat is played for both.
            let shared = keys.contains { key in (0..<2).allSatisfy { staff in piece.notes.contains { $0.key == key.key && $0.staff == staff } } }
            if !shared { apart += 1 }
            expect("one staff played of two: right and wrong by staff", shared || shares[hand].points == Double(shares[hand].count) && shares[1 - hand].points == 0)
        }
        let unasked = with({ $0.judgeWrongKeys = false }, { [$0, Press(key: other, on: $0.on + 0.35, off: $0.off - 0.1)] })
        expect("wrong keys off: none marked", unasked == [all, 0, 0, 0, 0])
        if let rest = piece.notes.first(where: { $0.key == 0 }),
           let before = keys.lastIndex(where: { key in abs(key.off - 1000 - Double(rest.start) * passage.tick) < 0.001
               && piece.notes.contains { $0.key == key.key && $0.voice == rest.voice && $0.staff == rest.staff && $0.end == rest.start } }) {
            passage.schedule(start: 1000, tick: passage.tick)
            let marks = perform(passage, keys.enumerated().map { $0 == before ? Press(key: $1.key, on: $1.on, off: $1.off + 0.8) : $1 })
            let length = keys[before].off - keys[before].on, spread = 0.25 * max(0.6, length, Double(rest.end - rest.start) * passage.tick)
            if spread < 0.75 { expect("held into a rest: only the rest red", marks[2] == 1 && marks[1] == 0 && marks[3] == 0) }
            passage.schedule(start: 1000, tick: passage.tick)
            expect("held 120 % into a rest: all green", perform(passage, keys.enumerated().map { $0 == before ? Press(key: $1.key, on: $1.on, off: $1.on + 1.2 * length) : $1 }) == [all, 0, 0, 0, 0])
            var loose = percent()
            loose.judgeRests = false
            let unjudged = Passage(piece, loose)
            unjudged.schedule(start: 1000, tick: passage.tick)
            let open = perform(unjudged, keys.enumerated().map { $0 == before ? Press(key: $1.key, on: $1.on, off: $1.off + 0.8) : $1 })
            expect("rests off: no colour", open[2] == 0 && open[3] == piece.notes.filter { $0.key == 0 }.count && unjudged.score.count == keys.count && passage.score.points == Double(keys.count))
        }
    }
    if grade == 1 {
        var own = percent()
        (own.legato, own.staccatoMost) = (100, 100)
        return bank.entries.forEach {
            marks(bank.piece($0), percent(), "legato 80 to 120 %, plain 75 to 125 %, staccato 5 to 75 %")
            marks(bank.piece($0), own, "legato 75 to 125 %, plain 75 to 125 %, staccato 5 to 100 %")
        }
    }
    // The stack: every exercise once before any comes again, in runs of one key.
    for keys in [MusicKey.major.union(MusicKey.minor), MusicKey.major, MusicKey.minor, [MusicKey(rawValue: 7)], [MusicKey(rawValue: 7), MusicKey(rawValue: 9), MusicKey(rawValue: 22)]] {
        let pool = bank.entries.filter { keys.contains($0.key) }, exercises = Set(pool.map(\.exercise))
        for perKey in [1, 2, 3, 7] {
            var stack = Stack(bank, keys: keys, perKey: perKey)
            let drawn = (0..<exercises.count * 15).map { _ in stack.pop()! }
            let runs = stride(from: 0, to: drawn.count, by: perKey).map { drawn[$0..<min($0 + perKey, drawn.count)].map(\.key) }
            expect("stack: \(perKey) in one key", runs.allSatisfy { Set($0).count == 1 })
            // With one minor key, the last of a round are all in it.
            expect("stack: then another key", keys.count < 15 || zip(runs, runs.dropFirst()).allSatisfy { $0[0] != $1[0] })
            expect("stack: only chosen keys", drawn.allSatisfy { keys.contains($0.key) })
            expect("stack: none twice in a row", zip(drawn, drawn.dropFirst()).allSatisfy { $0.exercise != $1.exercise })
            // Major and minor exercises are apart: the one kind may begin its next round while the other still has some.
            for minor in [false, true] {
                let kind = drawn.filter { $0.key.isMinor == minor }.map(\.exercise), size = Set(kind).count
                guard size > 0 else { continue }
                let rounds = stride(from: 0, to: kind.count - size, by: size).map { kind[$0..<$0 + size] }
                expect("stack: each exercise once a round", rounds.allSatisfy { Set($0).count == size })
                expect("stack: a new order each round", size < 9 || rounds.count < 2 || Array(rounds[0]) != Array(rounds[1]))
            }
            let early = drawn.prefix(3 * exercises.count)
            expect("stack: another key each time, but for the last of a round", keys.count < 15 || Set(early.map(\.offset)).count * 100 > 97 * early.count)
            if keys.count == 30, perKey == 2 { print("     grade \(grade): \(exercises.count) exercises a round, first eight: " + drawn.prefix(8).map { "\($0.exercise) \($0.key.name)" }.joined(separator: ", ")) }
        }
    }
    if grade != 1 { bad["notes with legato or staccato"] = marked == 0 ? nil : marked }
    say(bad.isEmpty, "grade \(grade): \(pieces) pieces, \(repeats) notes repeated at once, staves apart \(apart) times, \(pressedInRests) keys in rests, \(tried) repeats by own settings, \(worded) with words \(bad)")
}
/// Extracts that change their metre, played exactly, and a little uneven and shorter.
@MainActor func changing() {
    let library = Library.shared, all = library.extracts.indices.filter { library.extracts[$0].changes }
    var odd: [String] = []
    for index in all {
        guard let piece = try? library.piece(index, in: MusicKey(rawValue: library.extracts[index].isMinor ? 22 : 7)) else { odd.append("\(library.id(index)) not drawn"); continue }
        let passage = Passage(piece, percent(), tempo: 60, extract: (library.id(index), "", library.level(index, sharps: 0)))
        for isExact in [true, false] {
            passage.schedule(start: 1000, tick: passage.pace)
            perform(passage, score(passage).map { press in
                let length = press.off - press.on, late = isExact ? 0 : 0.02 * sin(100 * press.on + Double(press.key)) * min(1, length * 3)
                return Press(key: press.key, on: press.on + late, off: press.off - (isExact ? 0 : 0.05 * length))
            })
            if passage.score.count == 0 || passage.score.points < Double(passage.score.count) { odd.append("\(library.id(index)) \(isExact ? "exact" : "as people play") \(passage.loss ?? "")") }
        }
    }
    say(!all.isEmpty && odd.isEmpty, "\(all.count) extracts that change their metre are right when they are played right; not \(odd.count) \(odd.prefix(5))")
}
for grade in CommandLine.arguments.count > 2 ? CommandLine.arguments.dropFirst(2).map({ Int($0) ?? stop("“\($0)” is no grade") }) : [2, 4, 6, 8, 10] { try MainActor.assumeIsolated { try check(grade) } }
MainActor.assumeIsolated { changing() }
let names = (0..<30).map { MusicKey(rawValue: $0).name }.joined(separator: " ")
say(names == "C♭ G♭ D♭ A♭ E♭ B♭ F C G D A E B F♯ C♯ A♭m E♭m B♭m Fm Cm Gm Dm Am Em Bm F♯m C♯m G♯m D♯m A♯m", names)
var spelled = true
for key in 21...108 { for signature in 0..<30 { spelled = spelled && MusicKey(rawValue: signature).written(key).note.key == key } }
say(spelled, "wrong keys are written at their own pitch in every signature")
