// Chords that come close to one another, in Progressions and Lead sheets: only the position with the least way from the chord before is right, as that was played. The user,
// 30 December 2026: "close chord left hand accepted G3B3D4 instead of B2D3G3".
//   tools/session/build.sh OUT tools/check-near.swift; HOMEDIR=(an empty folder) OUT, beside it the .scores, .leads and a folder `data`, see Engraver.swift
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
UserDefaults.standard.register(defaults: ["checkUp": false])
nonisolated(unsafe) var failed = 0
func expect(_ name: String, _ ok: Bool) { if !ok { failed += 1 }; print(ok ? "ok  " : "BAD ", name) }

/// The hands in which a way of playing moves as little as it can.
let near: [Voicing: Set<Int>] = [.close: [0], .guide: [0], .left: [1], .shell: [1], .rootless: [1], .fourths: [1], .open: [0, 1], .spread: [0, 1], .drop2: [0, 1], .upper: [0, 1]]
func moved(_ a: [Int], _ b: [Int]) -> Int { zip(a, b).map { abs($0 - $1) }.reduce(0, +) }
/// A close chord from each of its notes up, in every octave.
func turned(_ keys: [Int]) -> [[Int]] {
    var out: [[Int]] = [], own = keys.map { $0 - 36 }
    for _ in 0..<(6 * keys.count) { out.append(own); own = Array(own.dropFirst()) + [own[0] + 12] }
    return out.filter { $0[0] >= 24 && $0.last! <= 103 }
}
func names(_ keys: [Int]) -> String { keys.map { "\(["C", "D♭", "D", "E♭", "E", "F", "G♭", "G", "A♭", "A", "B♭", "B"][$0 % 12])\($0 / 12 - 1)" }.joined(separator: " ") }

@MainActor final class Bench {
    let reader: SightReader, settings: Settings
    init(_ change: (inout Settings) -> Void = { _ in }) {
        var own = Settings(); own.options.dynamics = .no; change(&own)
        settings = own; reader = session(.harmony, own).r; reader.settings = own
    }
    /// To engrave takes the longest: once for each.
    private var pieces: [String: (piece: Piece, exercise: HarmonyExercise)] = [:]
    private func passage(_ sheet: Sheet, _ make: (Passage.Tapping, Piece) -> Passage.Tapping) -> Passage {
        passage(try! sheet.engraved(theEngraver, flows: true).piece, make)
    }
    private func passage(_ piece: Piece, _ make: (Passage.Tapping, Piece) -> Passage.Tapping) -> Passage {
        let own = Passage(piece, reader.judged(settings), tempo: 60, extract: ("x", "", 1), tapping: make(.init(share: 100), piece))
        own.schedule(start: 100, tick: own.pace)
        return own
    }
    func progression(_ id: String, _ voicing: Voicing, _ key: Int, rounds: Int = 1, pattern: Harmony.Pattern = .held) -> Passage? {
        let name = "\(id) \(voicing) \(key) \(rounds) \(pattern)"
        if pieces[name] == nil {
            guard let exercise = HarmonyExercise(Progression.all.first { $0.id == id }!, voicing, in: MusicKey(rawValue: key), tempo: 60, rounds: rounds, pattern: pattern, own: nil, start: 0) else { return nil }
            pieces[name] = (try! exercise.sheet.engraved(theEngraver, flows: true).piece, exercise)
        }
        let (piece, exercise) = pieces[name]!
        return passage(piece) { tapping, piece in
            var tapping = tapping
            (tapping.secret, tapping.tensions) = (Set(piece.notes.indices), exercise.tensions)
            return reader.accompanied(tapping, exercise, true)
        }
    }
    func lead(_ tune: Tune, _ extract: Int, _ way: LeadWay, _ sharps: Int) -> Passage? {
        LeadExercise(tune, extract, way, sharps: sharps, tempo: 60, swings: nil, own: nil, start: 0).map { exercise in
            passage(exercise.sheet) { tapping, piece in
                var tapping = tapping
                tapping.tensions = exercise.tensions
                tapping = reader.accompanied(tapping, exercise, true)
                tapping.secret = Set(piece.notes.indices.filter { exercise.isChord(staff: piece.notes[$0].staff, start: piece.notes[$0].start, key: piece.notes[$0].key) })
                return tapping
            }
        }
    }
}
/// The chords of these hands as they stand on the page: when, and their keys.
@MainActor func chords(_ own: Passage, _ hands: Set<Int>) -> [(tick: Int, keys: [Int])] {
    let notes = own.piece.notes.indices.filter { own.isPlayed($0) && hands.contains(own.piece.notes[$0].staff) }.map { own.piece.notes[$0] }.filter { $0.key > 0 && $0.end > $0.start }
    return Dictionary(grouping: notes, by: \.start).sorted { $0.key < $1.key }.map { ($0.key, Set($0.value.map(\.key)).sorted()) }
}
/// Plays it with other keys for some chords, by their place, and says how many notes of each chord were right.
@MainActor func play(_ own: Passage, _ hands: Set<Int>, instead: [Int: [Int]], up: Int = 0) -> [Bool] {
    let all = chords(own, hands)
    var hits = exact(own).map { Hit(key: $0.key + up, on: $0.on, off: $0.off) }
    for (place, keys) in instead {
        let at = own.start + own.sounds(all[place].tick) * own.tick, old = hits.filter { abs($0.on - at) < 0.001 && all[place].keys.contains($0.key - up) }
        hits.removeAll { hit in abs(hit.on - at) < 0.001 && all[place].keys.contains(hit.key - up) }
        hits += keys.map { Hit(key: $0, on: at, off: old.map(\.off).max()! - 0.02) }
    }
    play(own, hits.sorted { ($0.on, $0.key) < ($1.on, $1.key) })
    return all.map { chord in own.piece.notes.indices.filter { own.piece.notes[$0].start == chord.tick && hands.contains(own.piece.notes[$0].staff) && own.piece.notes[$0].key > 0 && own.isPlayed($0) }.allSatisfy { own.marks[$0] == .right } }
}
@MainActor func percent(_ own: Passage) -> Int { Int((100 * own.score.points / Double(max(1, own.score.count))).rounded()) }

let part = CommandLine.arguments.dropFirst().first ?? ""

/// What the user played, and the same for the right hand, for both and in another key.
@MainActor func reported() {
    let bench = Bench()
    // The place of the chord in the passage, and the keys pressed for it.
    let all: [(name: String, id: String, voicing: Voicing, key: Int, place: Int, keys: [Int])] = [
        ("left hand", "I*2-V*2", .left, 7, 2, [55, 59, 62]), ("left hand, in E♭", "I*2-V*2", .left, 4, 2, [58, 62, 65]), ("right hand", "I-IV-V7/7-I/3", .close, 7, 1, [72, 77, 81]), ("both hands", "I-V-ii-IV", .open, 7, 1, [43, 50, 59, 67]),
    ]
    for (name, id, voicing, key, place, keys) in all {
        guard let own = bench.progression(id, voicing, key) else { expect("\(name): \(id) is there", false); continue }
        let written = chords(own, near[voicing]!), place = min(place, written.count - 1), last = place == 2 && written[1].keys != written[0].keys ? 1 : place
        let right = play(own, near[voicing]!, instead: [last: keys]), said = own.reasons.flatMap(\.info).filter { $0.contains("position nearest") }
        expect("\(name): \(names(written[last - 1].keys)), then \(names(keys)) for \(names(written[last].keys)) is wrong: \(right), \(percent(own)) %, \(said)", !right[last] && right[0] && said.count == 1 && percent(own) < 100)
        let exactly = bench.progression(id, voicing, key)!
        expect("\(name): as it is nearest it is right", play(exactly, near[voicing]!, instead: [:]).allSatisfy { $0 } && percent(exactly) == 100)
    }
}

/// Every progression in every such way: as it stands, in another octave, and one chord an octave away.
@MainActor func every() {
    let bench = Bench()
    var count = 0, odd: [String] = [], far = 0, accepted: [String] = []
    for (number, progression) in Progression.all.enumerated() { for (voicing, hands) in near where voicing.suits(progression) {
        do {
            let key = progression.keys[(5 * number + voicing.rawValue.count) % progression.keys.count]
            let pattern = Harmony.Pattern.allCases[number % Harmony.Pattern.allCases.count], name = "\(progression.id):\(voicing.rawValue):\(key.rawValue) \(pattern)"
            guard let own = bench.progression(progression.id, voicing, key.rawValue, rounds: 1 + number / 4 % 2, pattern: pattern) else { odd.append("\(name): none"); continue }
            count += 1
            _ = play(own, hands, instead: [:])
            if percent(own) < 100 { odd.append("\(name): \(percent(own)) % as it stands, \(own.reasons.flatMap(\.info).prefix(2))") }
            guard let up = bench.progression(progression.id, voicing, key.rawValue, rounds: 1 + number / 4 % 2, pattern: pattern), pattern != .broken, let one = bench.progression(progression.id, voicing, key.rawValue, rounds: 1 + number / 4 % 2, pattern: pattern) else { continue }
            let written = chords(up, hands)
            if written.flatMap(\.keys).max()! <= 90, hands.count == 2 || voicing != .guide && voicing != .close {
                _ = play(up, hands, instead: [:], up: 12)
                if percent(up) < 100 { odd.append("\(name): \(percent(up)) % an octave higher, \(up.reasons.flatMap(\.info).prefix(2))") }
            }
            // The second chord an octave away from its place.
            guard let place = written.indices.dropFirst().first(where: { written[$0].keys != written[$0 - 1].keys }), written[place].keys.max()! < 96 else { continue }
            far += 1
            if play(one, hands, instead: [place: written[place].keys.map { $0 + 12 }])[place] { accepted.append(name) }
        }
    } }
    expect("\(count) passages as they stand, and an octave higher\(odd.isEmpty ? "" : ": \(odd.count) \(odd.prefix(5))")", odd.isEmpty)
    expect("\(far) with one chord an octave away: wrong\(accepted.isEmpty ? "" : ", but \(accepted.count) were taken, as \(accepted.prefix(3))")", accepted.isEmpty)
}

/// Of close chords every position there is: right where no other one is nearer, else wrong.
@MainActor func positions() {
    let bench = Bench()
    var count = 0, odd: [String] = []
    for progression in Progression.all where progression.chords.allSatisfy({ ["", "m"].contains($0.type.rawValue) }) && progression.chords.count > 1 { for voicing in [Voicing.left, .close] where voicing.suits(progression) { for key in [[7, 2, 11][progression.chords.count % 3]] {
        guard progression.keys.contains(MusicKey(rawValue: key)), let first = bench.progression(progression.id, voicing, key) else { continue }
        let hands = near[voicing]!, written = chords(first, hands)
        guard let place = written.indices.dropFirst().first(where: { written[$0].keys.map { $0 % 12 }.sorted() != written[$0 - 1].keys.map { $0 % 12 }.sorted() }) else { continue }
        let before = written[place - 1].keys, all = turned(written[place].keys), least = all.map { moved(before, $0) }.min()!
        for keys in all where abs(keys[0] - before[0]) < 20 && (voicing == .left ? keys.last! < 72 : keys[0] > 55) {
            let own = bench.progression(progression.id, voicing, key)!, isRight = play(own, hands, instead: [place: keys])[place], wanted = moved(before, keys) == least || keys == written[place].keys
            count += 1
            if isRight != wanted { odd.append("\(progression.id):\(voicing.rawValue):\(key) \(names(before)), then \(names(keys)): \(moved(before, keys)) half steps, \(least) is the least; taken as \(isRight ? "right" : "wrong")") }
        }
    } } }
    expect("\(count) positions\(odd.isEmpty ? "" : ": \(odd.count) \(odd.prefix(4))")", odd.isEmpty && count > 50)
}

/// After a chord that was wrong, one that comes again, a note more and a note less.
@MainActor func after() {
    let bench = Bench()
    func run(_ name: String, _ instead: [Int: [Int]], _ wanted: [Bool]) {
        let own = bench.progression("I-V-vi-IV", .left, 7)!, right = play(own, [1], instead: instead)
        expect("\(name): \(chords(own, [1]).enumerated().map { names(instead[$0.offset] ?? $0.element.keys) }.joined(separator: ", ")) \(right)", right == wanted)
    }
    let page = chords(bench.progression("I-V-vi-IV", .left, 7)!, [1]).map(\.keys)
    func root(_ keys: [Int], _ low: Int) -> [Int] { turned(keys).first { $0[0] % 12 == low % 12 && $0[0] >= low }! }
    // C; G far away, from its root; then A minor near to that, and F near to it.
    let g = root(page[1], 55), a = turned(page[2]).min { moved(g, $0) < moved(g, $1) }!, f = turned(page[3]).min { moved(a, $0) < moved(a, $1) }!
    let c = turned(page[0]).min { moved(f, $0) < moved(f, $1) }!
    run("one is far, the next ones near to it", [1: g, 2: a, 3: f, 4: c], [true, false, true, true, true])
    run("the hands went on elsewhere: there what the page writes is far", [1: g, 2: a, 3: f], [true, false, true, true, false])
    run("one is far, the next one as on the page", [1: g], [true, false, true, true, true])
    run("each from its root, up and up", [0: root(page[0], 48), 1: root(page[1], 55), 2: root(page[2], 57), 3: root(page[3], 65)], [true, false, moved(g, root(page[2], 57)) == moved(g, a), false, true])
    // Wrong tones are wrong as before, and say nothing of the position.
    let wrong = bench.progression("I-V-vi-IV", .left, 7)!; _ = play(wrong, [1], instead: [1: page[1].map { $0 + 1 }])
    expect("wrong tones are told as such: \(wrong.reasons.flatMap(\.info).prefix(3))", !wrong.reasons.flatMap(\.info).contains { $0.contains("position nearest") } && percent(wrong) < 100)
    let scattered = bench.progression("I-V-vi-IV", .left, 7)!, all = play(scattered, [1], instead: [0: [36, 52, 67]])
    expect("a first chord that lies in no one position begins as before: \(all)", all[0])
    let more = bench.progression("I-V-vi-IV", .left, 7)!
    _ = play(more, [1], instead: [1: page[1] + [page[1][0] + 12]])
    expect("a note doubled in the octave stays right: \(percent(more)) %", percent(more) == 100)
    let less = bench.progression("I-V-vi-IV", .left, 7)!, right = play(less, [1], instead: [1: Array(page[1].dropLast())])
    expect("a note left out is that one alone: \(right), \(less.reasons.flatMap(\.info))", less.reasons.count == 1 && right[2] && right[3] && !less.reasons.flatMap(\.info).contains { $0.contains("position nearest") })
}

/// Through the page's own way: Automatic practice with one progression, in free tempo and with the beat, in a check-up and not.
@MainActor func onThePage() {
    for isCheckUp in [false, true] {
        UserDefaults.standard.register(defaults: ["checkUp": isCheckUp]); defer { UserDefaults.standard.register(defaults: ["checkUp": false]) }
        Clock.now = 2000; settle()
        var settings = Settings(); settings.options.dynamics = .no
        (settings.harmony.chosen, settings.harmony.progressions, settings.harmony.voicings, settings.harmony.keys) = (true, ["I*2-V*2"], [.left], [MusicKey(rawValue: 7)])
        let (reader, _, _, hand) = session(.harmony, settings)
        reader.start(settings, waiting: false)
        let free = reader.passages[0], page = chords(free, [1]).map(\.keys), near = page.first { $0 != page[0] }!
        // The position of the second chord that is farthest away, but no more than an octave.
        let away = turned(near).filter { abs($0[0] - near[0]) <= 12 }.max { moved(page[0], $0) < moved(page[0], $1) }!
        let far = Set(chords(free, [1]).filter { $0.keys == near }.map(\.tick))
        hand.change = { _, tick, key, hit in [Hit(key: far.contains(tick) ? away[near.firstIndex(of: key)!] : key, on: hit.on, off: hit.off)] }
        expect("\(isCheckUp ? "check-up" : "practice"): \(names(page[0])), then \(names(away)) for \(names(near)), in free tempo first", free.isFree && away != near)
        // The first chord comes twice where it is held over two bars and struck again.
        hand.go(Clock.now + 30) { reader.asksDone }
        func strike(_ keys: [Int]) { for key in keys { reader.key(key, true, Clock.now) }; hand.go(Clock.now + 0.4); for key in keys { reader.key(key, false, Clock.now) }; hand.go(Clock.now + 0.1) }
        hand.due = .infinity
        for keys in page { strike(keys == near ? away : keys) }
        let notes = free.piece.notes.indices.filter { far.contains(free.piece.notes[$0].start) && near.contains(free.piece.notes[$0].key) }
        expect("  in free tempo the far position has no colour\(isCheckUp ? "" : ", and its place is shown")", !notes.isEmpty && notes.allSatisfy { free.shown($0) == nil && free.isSeen($0) != isCheckUp })
        hand.due = 0; reader.done()
        hand.go(Clock.now + 60) { reader.answered > 1 }
        let graded = reader.passages[1]
        expect("  with the beat: \(percent(graded)) %, \(graded.reasons.flatMap(\.info).first ?? "nothing said")", percent(graded) < 80 && graded.reasons.flatMap(\.info).first?.contains("position nearest") == true)
        reader.stop()
    }
}

/// Tunes with chord symbols, each such way as it stands and in another octave.
@MainActor func tunes() {
    let bench = Bench { $0.autoLeads = true }, book = LeadBook.shared
    var count = 0, odd: [String] = [], far = 0, accepted: [String] = [], dice = Dice()
    let ways: [(LeadWay, Set<Int>)] = [(.left, [1]), (.shell, [1]), (.rootless, [1]), (.block, [0]), (.guide, [0]), (.spread, [0, 1]), (.fills, [1])]
    for (way, hands) in ways { for _ in 0..<15 {
        let index = Int.random(in: 0..<book.all.count, using: &dice), tune = book.tunes[book.all[index].tune], sharps = Int.random(in: -7...7, using: &dice), name = "\(way.rawValue) \(book.id(index)) \(sharps)"
        guard let own = bench.lead(tune, book.all[index].extract, way, sharps) else { continue }
        count += 1
        _ = play(own, hands, instead: [:])
        if percent(own) < 100 { odd.append("\(name): \(percent(own)) %, \(own.reasons.flatMap(\.info).prefix(2))") }
        guard way != .spread, way != .fills, let one = bench.lead(tune, book.all[index].extract, way, sharps) else { continue }
        let written = chords(one, hands), low = way == .block || way == .guide ? 12 : -12
        guard let place = written.indices.dropFirst().first(where: { written[$0].keys.map { $0 % 12 } != written[$0 - 1].keys.map { $0 % 12 } && written[$0].keys.count > 1 }), 24...100 ~= written[place].keys[0] + low else { continue }
        far += 1
        if play(one, hands, instead: [place: written[place].keys.map { $0 + low }])[place] { accepted.append("\(name): \(names(written[place - 1].keys)), then \(names(written[place].keys.map { $0 + low }))") }
    } }
    expect("\(count) tunes as they stand\(odd.isEmpty ? "" : ": \(odd.count) \(odd.prefix(4))")", odd.isEmpty && count > 70)
    expect("\(far) with one chord an octave away: wrong\(accepted.isEmpty ? "" : ", but \(accepted.count) were taken, as \(accepted.prefix(3))")", accepted.isEmpty && far > 25)
}
struct Dice: RandomNumberGenerator { var state: UInt64 = 7; mutating func next() -> UInt64 { state ^= state << 13; state ^= state >> 7; state ^= state << 17; return state } }

MainActor.assumeIsolated {
    settle()
    for (name, run) in [("reported", reported), ("every", every), ("positions", positions), ("after", after), ("page", onThePage), ("tunes", tunes)] as [(String, @MainActor () -> Void)] where part.isEmpty || part == name { print(name); run() }
}
print(failed == 0 ? "all right" : "\(failed) BAD")
exit(failed == 0 ? 0 : 1)
