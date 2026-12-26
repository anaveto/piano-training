// Plays every exercise in every key to the judge and compares the colours with what was played.
//   swiftc -O -o check-reading check-reading.swift(as main.swift) ../PianoTraining/{Bank,Passage,Music,ChordTypes,ChordOrder}.swift; check-reading BANKS GRADE...
// Grade 1 is the piece with slurs and staccato in sight-reading/marks, made into a bank by make-bank.py.
import Foundation
import os

let log = Logger(OSLog.disabled)
struct Press { let key: Int, on: Double, off: Double }

/// Plays keys as SightReader does, and returns the marks: green, yellow, red, none, wrong keys.
@MainActor @discardableResult func perform(_ passage: Passage, _ presses: [Press], until: Double = .infinity) -> [Int] {
    // A key has to come up before it goes down again.
    let presses = presses.map { press in
        let next = presses.filter { $0.key == press.key && $0.on > press.on }.map(\.on).min() ?? .infinity
        return Press(key: press.key, on: press.on, off: min(press.off, next - 0.03))
    }
    var events = presses.flatMap { [(time: $0.on, key: $0.key, down: true), (time: $0.off, key: $0.key, down: false)] }
    events.sort { ($0.time, $0.down ? 1 : 0) < ($1.time, $1.down ? 1 : 0) }
    var held: [Int: Int?] = [:]
    var clock = passage.start - 0.5
    for event in events where event.time < until {
        while clock + 0.05 < event.time { clock += 0.05; passage.advance(to: clock) }
        passage.advance(to: event.time)
        if !event.down {
            if let hold = held.removeValue(forKey: event.key) {
                if let due = hold { passage.release(due, at: event.time) }
            }
        } else if let match = passage.match(event.key, at: event.time) {
            passage.press(match.due, late: match.late); held[event.key] = .some(match.due)
        } else {
            passage.pressWrong(event.key, at: event.time); held[event.key] = .some(nil)
        }
    }
    while clock < min(until, passage.end + 2) - 0.05 { clock += 0.05; passage.advance(to: clock) }
    return [Mark.right, .off, .wrong].map { mark in passage.marks.filter { $0 == mark }.count } + [passage.marks.filter { $0 == nil }.count, passage.extras.count]
}

/// What a player presses: one key for the notes of all voices that begin on it together, until the last of them ends
/// or the key is due again.
@MainActor func score(_ passage: Passage) -> [Press] {
    let notes = passage.piece.notes.indices.filter { passage.isPlayed($0) }.map { passage.piece.notes[$0] }.filter { $0.key > 0 && $0.end > $0.start }
    return Dictionary(grouping: notes) { [$0.key, $0.start] }.map { place, group in
        let next = notes.filter { $0.key == place[0] && $0.start > place[1] }.map(\.start).min() ?? .max
        return Press(key: place[0], on: passage.start + Double(place[1]) * passage.tick,
                     off: passage.start + Double(min(group.map(\.end).max()!, next)) * passage.tick)
    }.sorted { ($0.on, $0.key) < ($1.on, $1.key) }
}

/// Legato, staccato and plain notes held for each part of their length, at 60 beats a minute.
@MainActor func marks(_ piece: Piece, _ settings: Settings, _ meant: String) {
    var green: [String: [Double]] = [:]
    for part in stride(from: 5.5, through: 149.5, by: 1) {
        for touch in [Piece.Touch.plain, .legato, .staccato] {
            let passage = Passage(piece, settings)
            passage.schedule(start: 1000, tick: 1 / 48)
            func isMeant(_ press: Press) -> Bool {
                let notes = piece.notes.indices.filter { piece.notes[$0].key == press.key && abs(1000 + Double(piece.notes[$0].start) / 48 - press.on) < 0.001 && piece.notes[$0].end > piece.notes[$0].start }
                return piece.notes[notes[0]].touch == touch
            }
            // Staccato notes are played short, unless they are the ones tried.
            perform(passage, score(passage).map { press in
                let short = piece.notes.contains { $0.key == press.key && $0.touch == .staccato && abs(1000 + Double($0.start) / 48 - press.on) < 0.001 }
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

func say(_ ok: Bool, _ text: String) { print(ok ? "ok  " : "BAD ", text) }

@MainActor func check(_ grade: Int) throws {
    let bank = try Bank(URL(fileURLWithPath: CommandLine.arguments[1] + "/Bach-\(grade).bank"))
    var bad: [String: Int] = [:], pieces = 0, marked = 0, repeats = 0, apart = 0, pressedInRests = 0, tried = 0, generator = SystemRandomNumberGenerator()
    func expect(_ name: String, _ ok: Bool) { if !ok { bad[name, default: 0] += 1 } }
    for (index, entry) in bank.entries.enumerated() where index % 4 == grade / 2 % 4 {
        let piece = bank.piece(entry), all = piece.notes.count, passage = Passage(piece, Settings())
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
            expect("held 102 to 123 %", play { Press(key: $1.key, on: $1.on, off: $1.on + ($1.off - $1.on) * over) } == [all, 0, 0, 0, 0])
            _ = play { $1 }
            expect("score of exact playing: 100 %", passage.score.points == Double(passage.score.count) && passage.score.count == score(passage).count + piece.notes.filter { $0.key == 0 }.count)
            let silent = play { _, _ in nil }, rests = piece.notes.filter { $0.key == 0 }.count
            expect("score of nothing played: the rests", passage.score.points == Double(rests) && passage.score.count == score(passage).count + rests)
            expect("nothing played", silent == [rests, 0, all - rests, 0, 0] && !passage.isPlayed)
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
        func fault(_ change: (Press) -> [Press]) -> [Int] {
            passage.schedule(start: 1000, tick: passage.tick)
            return perform(passage, keys.enumerated().flatMap { $0 == at ? change($1) : [$1] })
        }
        expect("0.2 s late: yellow", fault { [Press(key: $0.key, on: $0.on + 0.2, off: $0.off)] } == [all - heads, heads, 0, 0, 0])
        expect("0.2 s early: yellow", fault { [Press(key: $0.key, on: $0.on - 0.2, off: $0.off)] } == [all - heads, heads, 0, 0, 0])
        // The user's own strictness: each number does what its name says.
        do {
        func with(_ change: (inout Settings) -> Void, _ press: @escaping (Press) -> [Press]) -> (marks: [Int], passage: Passage) {
            var settings = Settings(); change(&settings)
            let own = Passage(piece, settings); own.schedule(start: 1000, tick: passage.tick)
            return (perform(own, keys.enumerated().flatMap { $0 == at ? press($1) : [$1] }), own)
        }
        let late = { (press: Press) in [Press(key: press.key, on: press.on + 0.2, off: press.off)] }
        expect("reach 100 ms: 0.2 s late is red", with({ $0.reach = 100 }, late).marks[2] == heads)
        expect("reach 500 ms: 0.4 s late is yellow", with({ $0.reach = 500 }) { [Press(key: $0.key, on: $0.on + 0.4, off: $0.off + 0.2)] }.marks == [all - heads, heads, 0, 0, 0])
        for (yellow, lost) in [(0, 1.0), (50, 0.5), (100, 0)] {
            let score = with({ $0.yellow = yellow }, late).passage.score
            expect("yellow counts \(yellow) %", abs(Double(score.count) - score.points - lost) < 1e-9)
        }
        let other = with({ $0.mistakeBeats = 0 }) { [Press(key: 21, on: $0.on + 0.05, off: $0.off)] }.passage.score, whole = with({ _ in }) { [Press(key: 21, on: $0.on + 0.05, off: $0.off)] }.passage.score
        expect("wrong key for a note: one mistake, or two with 0 beats", Double(whole.count) - whole.points == 1 && Double(other.count) - other.points == 2)
        var most = Settings(); most.leastPlayed = 60
        let half = Passage(piece, most); half.schedule(start: 1000, tick: passage.tick)
        perform(half, keys.enumerated().filter { $0.offset % 3 == 0 }.map(\.element))
        expect("counts from 60 %: a third is not enough", !half.isPlayed)
        if let twice = keys.indices.first(where: { i in keys[i].off - keys[i].on > 0.9 && keys.contains { $0.key == keys[i].key && abs($0.on - keys[i].off) < 0.001 } }) {
            func lifted(_ change: (inout Settings) -> Void) -> Int {
                var settings = Settings(); change(&settings)
                let own = Passage(piece, settings); own.schedule(start: 1000, tick: passage.tick)
                return perform(own, keys.enumerated().map { $0 == twice ? Press(key: $1.key, on: $1.on, off: $1.on + 0.52 * ($1.off - $1.on)) : $1 })[1]
            }
            tried += 1
            expect("same note again: 52 % is right from 50 %, not from 90 %", lifted { _ in } == 0 && lifted { $0.repeatShare = 90; $0.repeatLift = 0 } > 0)
            expect("same note again: lifted up to 1 s ahead", 0.48 * (keys[twice].off - keys[twice].on) > 0.99 || lifted { $0.repeatShare = 100; $0.repeatLift = 1000 } == 0)
        }
        }
        expect("released at half: yellow", fault { [Press(key: $0.key, on: $0.on, off: ($0.on + $0.off) / 2)] } == [all - heads, heads, 0, 0, 0])
        expect("held 70 %: yellow", fault { [Press(key: $0.key, on: $0.on, off: $0.on + 0.7 * ($0.off - $0.on))] } == [all - heads, heads, 0, 0, 0])
        let again = keys.filter { $0.key == keys[at].key && $0.on > keys[at].on }.map(\.on).min() ?? .infinity
        expect("held 130 %: yellow", again < keys[at].on + 1.35 * (keys[at].off - keys[at].on) || fault { [Press(key: $0.key, on: $0.on, off: $0.on + 1.3 * ($0.off - $0.on))] }[1] == heads)
        // The switches: what is off is not judged, the rest still is.
        func with(_ change: (inout Settings) -> Void, _ fault: (Press) -> [Press]) -> [Int] {
            var settings = Settings()
            change(&settings)
            let passage = Passage(piece, settings)
            passage.schedule(start: 1000, tick: 60 / 54 / Double(piece.beat))
            return perform(passage, keys.enumerated().flatMap { $0 == at ? fault($1) : [$1] })
        }
        let late = { (p: Press) in [Press(key: p.key, on: p.on + 0.2, off: p.off)] }, short = { (p: Press) in [Press(key: p.key, on: p.on, off: p.on + 0.3)] }
        expect("timing off: late is green, short yellow", with({ $0.judgeTiming = false }, late) == [all, 0, 0, 0, 0] && with({ $0.judgeTiming = false }, short) == [all - heads, heads, 0, 0, 0])
        expect("length off: short is green, late yellow", with({ $0.judgeLength = false }, short) == [all, 0, 0, 0, 0] && with({ $0.judgeLength = false }, late) == [all - heads, heads, 0, 0, 0])
        expect("timing within 200 ms", with({ $0.timing = 225 }, late) == [all, 0, 0, 0, 0])
        expect("length within 75 %", with({ $0.length = 75 }, short) == [all, 0, 0, 0, 0] || keys[at].off - keys[at].on > 1.19)
        expect("0.5 s late: red", fault { [Press(key: $0.key, on: $0.on + 0.5, off: $0.off)] } == [all - heads, 0, heads, 0, 0])
        let used = Set(keys.map(\.key)), other = ((keys[at].key + 1)...).first { !used.contains($0) }!
        let wrong = fault { [Press(key: other, on: $0.on, off: $0.off)] }
        expect("wrong key: red, and marked", wrong[2] >= heads && wrong[1] == 0 && wrong[4] == 1)
        // A wrong key for a note counts as the note not played, once.
        func counted(_ change: (Press) -> [Press]) -> [Double] { _ = fault(change); return [passage.score.points, Double(passage.score.count)] }
        let full = Double(keys.count + piece.notes.filter { $0.key == 0 }.count), left = counted { _ in [] }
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
            expect("a key in a rest: one mistake", passage.score == (full - 1, Int(full)))
        }
        // Lifted to play the same note again.
        let repeated = keys.indices.filter { i in keys.contains { $0.key == keys[i].key && abs($0.on - keys[i].off) < 0.01 } }
        func lifted(_ part: Double) -> [Int] {
            passage.schedule(start: 1000, tick: passage.tick)
            return perform(passage, keys.enumerated().map { i, key in repeated.contains(i) ? Press(key: key.key, on: key.on, off: key.on + part * (key.off - key.on)) : key })
        }
        repeats += repeated.count
        expect("lifted at 52 % before the same note: green", lifted(0.52) == [all, 0, 0, 0, 0])
        expect("lifted at 15 %: yellow", !repeated.contains { keys[$0].off - keys[$0].on > 0.8 } || lifted(0.15)[1] > 0)
        // One hand alone: the other staff has no colour and does not count.
        for hand in 0..<2 {
            let one = Passage(piece, Settings(), tempo: 54, hand: hand)
            one.schedule(start: 1000, tick: passage.tick)
            let mine = piece.notes.filter { $0.staff == hand }.count, marks = perform(one, score(one))
            expect("one hand alone: its staff green, the other not judged", marks == [mine, 0, 0, all - mine, 0] && one.score.points == Double(one.score.count) && one.score(of: 1 - hand).count == 0)
            passage.schedule(start: 1000, tick: passage.tick)
            perform(passage, score(one))
            let shares = (0..<2).map { passage.score(of: $0) }
            // A key that both staves have within a beat is played for both.
            let shared = keys.contains { key in (0..<2).allSatisfy { staff in piece.notes.contains { $0.key == key.key && $0.staff == staff } } }
            if !shared { apart += 1 }
            expect("one staff played of two: right and wrong by staff", shared || shares[hand].points == Double(shares[hand].count) && shares[1 - hand].points == Double(piece.notes.filter { $0.key == 0 && $0.staff != hand }.count))
        }
        let unasked = with({ $0.judgeWrongKeys = false }, { [$0, Press(key: other, on: $0.on + 0.35, off: $0.off - 0.1)] })
        expect("wrong keys off: none marked", unasked == [all, 0, 0, 0, 0])
        if let rest = piece.notes.first(where: { $0.key == 0 }),
           let before = keys.lastIndex(where: { key in abs(key.off - 1000 - Double(rest.start) * passage.tick) < 0.001
               && piece.notes.contains { $0.key == key.key && $0.voice == rest.voice && $0.staff == rest.staff && $0.end == rest.start } }) {
            passage.schedule(start: 1000, tick: passage.tick)
            let marks = perform(passage, keys.enumerated().map { $0 == before ? Press(key: $1.key, on: $1.on, off: $1.off + 0.8) : $1 })
            let length = keys[before].off - keys[before].on, spread = 0.25 * max(0.6, length, Double(rest.end - rest.start) * passage.tick)
            if spread < 0.75 { expect("held into a rest: note yellow, rest red", marks[2] == 1 && marks[1] >= 1 && marks[3] == 0) }
            passage.schedule(start: 1000, tick: passage.tick)
            expect("held 120 % into a rest: all green", perform(passage, keys.enumerated().map { $0 == before ? Press(key: $1.key, on: $1.on, off: $1.on + 1.2 * length) : $1 }) == [all, 0, 0, 0, 0])
            var loose = Settings()
            loose.judgeRests = false
            let unjudged = Passage(piece, loose)
            unjudged.schedule(start: 1000, tick: passage.tick)
            let open = perform(unjudged, keys.enumerated().map { $0 == before ? Press(key: $1.key, on: $1.on, off: $1.off + 0.8) : $1 })
            expect("rests off: no colour", open[2] == 0 && open[3] == piece.notes.filter { $0.key == 0 }.count && unjudged.score.count == keys.count)
        }
    }
    if grade == 1 {
        var own = Settings()
        (own.legato, own.staccato) = (100, 100)
        return bank.entries.forEach {
            marks(bank.piece($0), Settings(), "legato 80 to 120 %, plain 75 to 125 %, staccato 5 to 75 %")
            marks(bank.piece($0), own, "legato 75 to 125 %, plain 75 to 125 %, staccato 5 to 125 %")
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
    say(bad.isEmpty, "grade \(grade): \(pieces) pieces, \(repeats) notes repeated at once, staves apart \(apart) times, \(pressedInRests) keys in rests, \(tried) repeats by own settings \(bad)")
}
for grade in CommandLine.arguments.dropFirst(2).map({ Int($0)! }) { try MainActor.assumeIsolated { try check(grade) } }
let names = (0..<30).map { MusicKey(rawValue: $0).name }.joined(separator: " ")
say(names == "C♭ G♭ D♭ A♭ E♭ B♭ F C G D A E B F♯ C♯ A♭m E♭m B♭m Fm Cm Gm Dm Am Em Bm F♯m C♯m G♯m D♯m A♯m", names)
var spelled = true
for key in 21...108 { for signature in 0..<30 { spelled = spelled && MusicKey(rawValue: signature).written(key).note.key == key } }
say(spelled, "wrong keys are written at their own pitch in every signature")
