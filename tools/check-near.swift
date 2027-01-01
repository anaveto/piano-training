// Chords that come close to one another, in Progressions and Lead sheets: only the position with the least way from the chord before is right, as that was played; what decides between two stands at `Positions.right`. The user,
// 30 December 2026: "close chord left hand accepted G3B3D4 instead of B2D3G3". All progressions and many tunes; the single cases are in RuleTests/NearTests.swift.
//   tools/session/build.sh OUT tools/check-near.swift; HOMEDIR=(an empty folder) OUT, beside it the .scores, .leads and a folder `data`, see Engraver.swift
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
UserDefaults.standard.register(defaults: ["checkUp": false])
nonisolated(unsafe) var failed = 0
func expect(_ name: String, _ ok: Bool) { if !ok { failed += 1 }; print(ok ? "ok  " : "BAD ", name) }

/// The hands in which a way of playing moves as little as it can.
let near: [Voicing: Set<Int>] = [.close: [0], .guide: [0], .left: [1], .shell: [1], .rootless: [1], .fourths: [1], .open: [0, 1], .spread: [0, 1], .drop2: [0, 1], .upper: [0, 1]]
func moved(_ a: [Int], _ b: [Int]) -> Int { zip(a, b).map { abs($0 - $1) }.reduce(0, +) }
/// The same where one chord has more notes than the other.
func steps(_ a: [Int], _ b: [Int]) -> Int { a.count == b.count ? moved(a, b) : Positions.movement(a, b) }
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

/// The page itself goes the shortest way, in every key. Chords in fourths have one form: in a few long rows of them the hand would leave the keyboard's middle, and turns back
/// where the nearest place lies beyond the keys from E2 to F5.
@MainActor func page() {
    var all: [Voicing: (count: Int, far: Int, turned: Int)] = [:], some: [Voicing: String] = [:]
    for progression in Progression.all { for voicing in near.keys where voicing.suits(progression) { for key in progression.keys {
        guard let own = HarmonyExercise(progression, voicing, in: key, tempo: 60, rounds: 1, pattern: .held, own: nil, start: 0) else { continue }
        let page = own.positions.map { place in place.staves.sorted(by: >).flatMap { staff in own.sheet.bars[place.tick / 1920].voices.filter { $0.staff == staff }.flatMap { voice -> [Int] in
            var at = place.tick / 1920 * 1920
            for event in voice.events { if at == place.tick { return event.pitches.map(\.key) }; at += Int(event.length.ticks) }
            return []
        } }.sorted() }
        for index in page.indices.dropFirst() where own.positions[index].forms != own.positions[index - 1].forms && !page[index].isEmpty && !page[index - 1].isEmpty {
            let places = own.positions[index].forms.flatMap { form in (-5...5).map { octave in form.map { $0 + 12 * octave } } }.filter { $0[0] >= 21 }
            let right = Positions.right(places, after: page[index - 1], own.positions[index].way), isFar = !right.contains(page[index])
            if isFar, voicing == .fourths, right.allSatisfy({ $0[0] < 40 || $0.last! > 77 }) { all[voicing, default: (0, 0, 0)].count += 1; all[voicing]!.turned += 1; continue }
            all[voicing, default: (0, 0, 0)].count += 1; all[voicing]!.far += isFar ? 1 : 0
            if isFar { some[voicing] = "\(progression.id) in \(key.name), chord \(index + 1): \(names(page[index - 1])), then \(names(page[index])), \(steps(page[index - 1], page[index])) half steps, not \(right.map(names).joined(separator: " or "))" }
        }
    } } }
    for (voicing, own) in all.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
        expect("\(voicing.rawValue): \(own.far) of \(own.count) chords on the page are not the nearest\(own.turned > 0 ? ", \(own.turned) turn back at the edge" : "")\(some[voicing].map { ", \($0)" } ?? "")", own.far == 0 && 100 * own.turned <= 3 * own.count)
    }
}

/// Every progression in every such way: as it stands, in another octave, and one chord an octave away.
@MainActor func every() {
    let bench = Bench()
    var count = 0, odd: [String] = [], less: [String] = [], far = 0, accepted: [String] = []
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
                if up.reasons.flatMap(\.info).contains(where: { $0.contains("position nearest") }) { odd.append("\(name): far, an octave higher, \(up.reasons.flatMap(\.info).prefix(2))") }
                if percent(up) < 100 { less.append("\(name): \(percent(up)) %, \(up.reasons.flatMap(\.words).prefix(3))") }
            }
            // The second chord an octave away from its place.
            guard let place = written.indices.dropFirst().first(where: { written[$0].keys != written[$0 - 1].keys }), written[place].keys.max()! < 96 else { continue }
            far += 1
            if play(one, hands, instead: [place: written[place].keys.map { $0 + 12 }])[place] { accepted.append(name) }
        }
    } }
    expect("\(count) passages as they stand, and an octave higher\(odd.isEmpty ? "" : ": \(odd.count) \(odd.prefix(5))")", odd.isEmpty)
    expect("an octave higher each key counts for its own hand\(less.isEmpty ? "" : ": \(less.count) below 100 %, \(less.prefix(5))")", less.isEmpty)
    expect("\(far) with one chord an octave away: wrong\(accepted.isEmpty ? "" : ", but \(accepted.count) were taken, as \(accepted.prefix(3))")", accepted.isEmpty)
}

/// Of close chords every position there is: right where `Positions.right` has it, else wrong. What that is for single chords is written out in RuleTests/NearTests.swift, from the books.
@MainActor func positions() {
    let bench = Bench()
    var count = 0, odd: [String] = []
    for progression in Progression.all where progression.chords.allSatisfy({ ["", "m"].contains($0.type.rawValue) }) && progression.chords.count > 1 { for voicing in [Voicing.left, .close] where voicing.suits(progression) { for key in [[7, 2, 11][progression.chords.count % 3]] {
        guard progression.keys.contains(MusicKey(rawValue: key)), let first = bench.progression(progression.id, voicing, key) else { continue }
        let hands = near[voicing]!, written = chords(first, hands)
        guard let place = written.indices.dropFirst().first(where: { written[$0].keys.map { $0 % 12 }.sorted() != written[$0 - 1].keys.map { $0 % 12 }.sorted() }) else { continue }
        let before = written[place - 1].keys, all = turned(written[place].keys), right = Positions.right(all, after: before, first.tapping!.positions.first { $0.tick == written[place].tick }!.way)
        for keys in all where abs(keys[0] - before[0]) < 20 && (voicing == .left ? keys.last! < 72 : keys[0] > 55) {
            let own = bench.progression(progression.id, voicing, key)!, isRight = play(own, hands, instead: [place: keys])[place], wanted = right.contains(keys) || keys == written[place].keys
            count += 1
            if isRight != wanted { odd.append("\(progression.id):\(voicing.rawValue):\(key) \(names(before)), then \(names(keys)): \(moved(before, keys)) half steps, not \(right.map(names)); taken as \(isRight ? "right" : "wrong")") }
        }
    } } }
    expect("\(count) positions\(odd.isEmpty ? "" : ": \(odd.count) \(odd.prefix(4))")", odd.isEmpty && count > 50)
}

/// Tunes with chord symbols, each such way as it stands and in another octave.
@MainActor func tunes() {
    let bench = Bench { $0.autoLeads = true }, book = LeadBook.shared
    var count = 0, odd: [String] = [], far = 0, accepted: [String] = [], dice = Dice()
    let ways: [(LeadWay, Set<Int>)] = [(.left, [1]), (.shell, [1]), (.rootless, [1]), (.block, [0]), (.guide, [0]), (.spread, [0, 1]), (.fills, [1])]
    for (way, hands) in ways { for _ in 0..<15 {
        let index = Int.random(in: 0..<book.all.count, using: &dice), tune = book.tunes[book.all[index].tune], sharps = Int.random(in: -7...7, using: &dice), name = "\(way.rawValue) \(book.id(book.all[index])) \(sharps)"
        guard let own = bench.lead(tune, book.all[index].extract!, way, sharps) else { continue }
        count += 1
        _ = play(own, hands, instead: [:])
        if percent(own) < 100 { odd.append("\(name): \(percent(own)) %, \(own.reasons.flatMap(\.info).prefix(2))") }
        guard way != .spread, way != .fills, let one = bench.lead(tune, book.all[index].extract!, way, sharps) else { continue }
        let written = chords(one, hands), low = way == .block || way == .guide ? 12 : -12
        guard let place = written.indices.dropFirst().first(where: { written[$0].keys.map { $0 % 12 } != written[$0 - 1].keys.map { $0 % 12 } && written[$0].keys.count > 1 }), 24...100 ~= written[place].keys[0] + low,
              // For its range the page may have turned back: where the other octave is nearer, that is right.
              case let before = written[place - 1].keys, steps(before, written[place].keys.map { $0 + low }) > steps(before, written[place].keys) else { continue }
        far += 1
        if play(one, hands, instead: [place: written[place].keys.map { $0 + low }])[place] { accepted.append("\(name): \(names(written[place - 1].keys)), then \(names(written[place].keys.map { $0 + low }))") }
    } }
    expect("\(count) tunes as they stand\(odd.isEmpty ? "" : ": \(odd.count) \(odd.prefix(4))")", odd.isEmpty && count > 70)
    expect("\(far) with one chord an octave away: wrong\(accepted.isEmpty ? "" : ", but \(accepted.count) were taken, as \(accepted.prefix(3))")", accepted.isEmpty && far > 25)
}
struct Dice: RandomNumberGenerator { var state: UInt64 = 7; mutating func next() -> UInt64 { state ^= state << 13; state ^= state >> 7; state ^= state << 17; return state } }

MainActor.assumeIsolated {
    settle()
    for (name, run) in [("page", page), ("every", every), ("positions", positions), ("tunes", tunes)] as [(String, @MainActor () -> Void)] where part.isEmpty || part == name { print(name); run() }
}
print(failed == 0 ? "all right" : "\(failed) BAD")
exit(failed == 0 ? 0 : 1)
