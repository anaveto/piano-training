import Foundation
import Testing

/// Progressions whose chords come close to one another: only the position with the least way from the chord before is right, as that was played.
/// `tools/check-near.swift` goes through all of them, and through tunes.
@MainActor struct NearTests {
    init() { begin() }

    /// The chords of these hands as they stand on the page: when, and their keys.
    private func chords(_ own: Passage, _ hands: Set<Int>) -> [(tick: Int, keys: [Int])] {
        let notes = own.piece.notes.indices.filter { own.isPlayed($0) && hands.contains(own.piece.notes[$0].staff) }.map { own.piece.notes[$0] }.filter { $0.key > 0 && $0.end > $0.start }
        return Dictionary(grouping: notes, by: \.start).sorted { $0.key < $1.key }.map { ($0.key, Set($0.value.map(\.key)).sorted()) }
    }
    private func moved(_ a: [Int], _ b: [Int]) -> Int { zip(a, b).map { abs($0 - $1) }.reduce(0, +) }
    /// A chord from each of its notes up, in every octave.
    private func turned(_ keys: [Int]) -> [[Int]] {
        var out: [[Int]] = [], own = keys.map { $0 - 36 }
        for _ in 0..<(6 * keys.count) { out.append(own); own = Array(own.dropFirst()) + [own[0] + 12] }
        return out.filter { $0[0] >= 24 && $0.last! <= 103 }
    }
    private func root(_ keys: [Int], _ low: Int) -> [Int] { turned(keys).first { $0[0] % 12 == low % 12 && $0[0] >= low }! }
    private func nearest(_ keys: [Int], to before: [Int]) -> [Int] { turned(keys).min { moved(before, $0) < moved(before, $1) }! }
    private func isFar(_ text: String) -> Bool { text.contains("position nearest") }

    private func sitting(_ progression: String, _ voicing: Voicing, _ key: Int) -> Sitting {
        // As on a day of its own: one that was clean after a mistake is put away until the next one.
        Speeds.shared = Speeds(isKept: false)
        var settings = Settings()
        settings.options.dynamics = .no
        // With the beat: what is far in free tempo stands in ChordsFreeTests.swift.
        settings.harmony.isFree = false
        (settings.harmony.chosen, settings.harmony.progressions, settings.harmony.voicings, settings.harmony.keys) = (true, [progression], [voicing], [MusicKey(rawValue: key)])
        return Sitting(.harmony, with: settings)
    }

    /// One exercise with the beat, with other keys for some of its chords: which of them were right, what was told, and how much of it was right.
    private func play(_ progression: String, _ voicing: Voicing, _ key: Int, up: Int = 0, _ other: ([[Int]]) -> [Int: [Int]] = { _ in [:] }) throws -> (right: [Bool], page: [[Int]], told: [[String]], share: Int) {
        let own = sitting(progression, voicing, key), number = try #require(own.reader.passages.firstIndex { !$0.isBefore }), passage = own.reader.passages[number], all = chords(passage, voicing.near)
        let instead = other(all.map(\.keys))
        own.hand.change = { at, tick, key, hit in
            guard at == number, let place = all.firstIndex(where: { $0.tick == tick && $0.keys.contains(key) }) else { return [Hit(key: hit.key + (at == number ? up : 0), on: hit.on, off: hit.off)] }
            guard let keys = instead[place] else { return [Hit(key: key + up, on: hit.on, off: hit.off)] }
            return key == all[place].keys[0] ? keys.map { Hit(key: $0, on: hit.on, off: hit.off) } : []
        }
        try own.until { $0.reader.answered > number }
        let right = all.map { chord in passage.piece.notes.indices.filter { passage.piece.notes[$0].start == chord.tick && chord.keys.contains(passage.piece.notes[$0].key) && passage.isPlayed($0) }.allSatisfy { passage.marks[$0] == .right } }
        return (right, all.map(\.keys), passage.reasons.map(\.info), Int((100 * passage.score.points / Double(max(1, passage.score.count))).rounded()))
    }

    /// C E G, then G B D in place of B D G in the left hand: the right notes, more than twice as far. The same in another key, in the right hand and in both.
    @Test(arguments: [("I*2-V*2", Voicing.left, 7, [55, 59, 62]), ("I*2-V*2", .left, 4, [58, 62, 65]), ("I-IV-V7/7-I/3", .close, 7, [72, 77, 81]), ("I-V-ii-IV", .open, 7, [43, 50, 59, 67])])
    func onlyTheNearestPositionIsRight(_ id: String, _ voicing: Voicing, _ key: Int, _ keys: [Int]) throws {
        var place = 0
        let own = try play(id, voicing, key) { page in
            place = page.indices.first { Set(page[$0].map { $0 % 12 }) != Set(page[0].map { $0 % 12 }) }!
            return [place: keys]
        }
        try #require(own.page[place].map { $0 % 12 }.sorted() == keys.map { $0 % 12 }.sorted() && moved(own.page[0], keys) > moved(own.page[0], own.page[place]), "\(own.page)")
        #expect(own.right[0] && !own.right[place])
        #expect(own.share < 100)
        #expect(own.told.joined().filter(isFar).count == 1, "\(own.told)")
        #expect(try play(id, voicing, key).share == 100)
    }

    /// "I continued going up instead of going down": with no note in common "the second chord moves in the opposite direction of the bass" (Keyboard Skills for the Practical Musician, page 20), "to the nearest
    /// chord-tones, to avoid Consecutive Fifths and Octaves" (Heacox, Keyboard Training in Harmony, chapter 1). The page has the chord so, and the same chord up or down with the bass is wrong, be it as near or nearer.
    @Test(arguments: [("i-♭VI-♭VII-i", Voicing.close, 23, 2, [62, 66, 69], [66, 69, 74]), ("I-IV-V-I", .close, 7, 2, [59, 62, 67], [62, 67, 71]), ("I-iii-IV-V", .close, 7, 2, [57, 60, 65], [60, 65, 69]),
                      ("vi-IV-V-I", .left, 7, 2, [55, 59, 62], [59, 62, 67])])
    func againstTheBass(_ id: String, _ voicing: Voicing, _ key: Int, _ place: Int, _ keys: [Int], _ along: [Int]) throws {
        let own = try play(id, voicing, key) { _ in [place: along] }
        #expect(own.page[place] == keys, "\(own.page)")
        #expect(own.right[place - 1] && !own.right[place] && own.share < 100)
        #expect(own.told.joined().filter { $0.contains("with the bass") }.count == 1, "\(own.told)")
        #expect(try play(id, voicing, key).share == 100)
    }

    /// G to Am: the B goes up to C, as in the songs that have I V vi IV, or the whole hand goes against the bass.
    @Test(arguments: [[60, 64, 69], [57, 60, 64]]) func fromFiveToSixBothAreRight(_ keys: [Int]) throws {
        let own = try play("I-V-vi-IV", .close, 7) { _ in [2: keys] }
        #expect(Array(own.page.prefix(4)) == [[60, 64, 67], [59, 62, 67], [60, 64, 69], [60, 65, 69]], "\(own.page)")
        #expect(own.right[1] && own.right[2], "\(own.told)")
    }

    /// C to Dm in a style: over D the bass goes a step and the hand against it, to A D F. Over A the bass leaps, and the nearest one is right, D F A.
    @Test(arguments: [(1, [9, 2, 5]), (5, [2, 5, 9])]) func aStyleGoesByItsBassNote(_ low: Int, _ right: [Int]) throws {
        let style = try #require(Style.named["country"]), changes: [Style.Change] = [(0, 1920, Numeral("I"), (0, 0)), (1920, 3840, Numeral("ii"), (low, 0))]
        let hand = try #require(style.bars(changes, count: 2, in: MusicKey(rawValue: 7))).hands[0]
        #expect(hand.map { bar in bar.first { !$0.pitches.isEmpty }.map { $0.pitches.map { $0.key % 12 } } } == [[0, 4, 7], right])
    }

    /// Of two equally near positions the one that keeps the shared note: C E G B to Dm7 is C D F A, and not D F A C.
    @Test func aSharedNoteStays() {
        let all = turned([62, 65, 69, 72]), way = Positions.Way(bass: 1, hand: -1, rule: .nearest)
        #expect(moved([60, 64, 67, 71], [60, 62, 65, 69]) == moved([60, 64, 67, 71], [62, 65, 69, 72]))
        #expect(Positions.right(all, after: [60, 64, 67, 71], way) == [[60, 62, 65, 69]])
    }

    /// G7♭9 to Cm7 over their roots, both 6 half steps away with no shared note: F goes down to E♭ and A♭ to G ("fa goes down to mi", Keyboard Skills for the Practical Musician, page 21).
    @Test func aSeventhGoesDown() throws {
        let chords = [Numeral("V7♭9"), Numeral("i7")], way = try #require(Voicing.close.ways(chords, in: MusicKey(rawValue: 19))[1])
        #expect(Positions.right(turned([60, 63, 67, 70]), after: [59, 62, 65, 68], way) == [[58, 60, 63, 67]])
    }

    /// A♭7 to F7 for two hands without their roots, 12 half steps up or down and no shared note: G♭ goes down to F (the same page 21).
    @Test func aSeventhGoesDownInBothHands() throws {
        let hands = try #require(Voicing.spread.voiced([Numeral("I7"), Numeral("VI7")], in: MusicKey(rawValue: 3))), all = hands.map { $0.flatMap { $0 }.map(\.key).sorted() }
        #expect(moved(all[0], all[1]) == 12 && all[1].reduce(0, +) < all[0].reduce(0, +), "\(all)")
    }

    /// Open chords, E♭m to B♭m, both 20 half steps away: B♭ was the fifth and would be the root, in another finger. So it has not stayed, and both are right.
    @Test func aNoteInAnotherFingerHasNotStayed() {
        let all = [[46, 53, 61, 70], [58, 65, 70, 73]], before = [51, 58, 66, 75]
        #expect(all.map { moved(before, $0) } == [20, 20])
        #expect(Positions.right(all, after: before, .init(bass: 0, hand: 0, rule: .nearest)) == all)
    }

    /// What the page has is right, in every key: of two equally near positions, too, the one that is asked for. Chords in fourths have one form and turn back at the end of the keys (tools/check-near.swift).
    @Test(arguments: Voicing.allCases.filter { !$0.near.isEmpty && $0 != .fourths }) func thePageHasTheRightOne(_ voicing: Voicing) {
        var count = 0, odd: [String] = []
        for progression in Progression.all where voicing.suits(progression) { for key in progression.keys {
            let hands = voicing.voiced(progression.chords, in: key)!, ways = voicing.ways(progression.chords, in: key)
            let page = hands.map { own in voicing.near.flatMap { own[$0].map(\.key) }.sorted() }
            for index in page.indices.dropFirst() where progression.chords[index].text != progression.chords[index - 1].text {
                let all = voicing.positions(hands[index], progression.chords[index], in: key).flatMap { form in (-5...5).map { octave in form.map { $0 + 12 * octave } } }.filter { $0[0] >= 21 }
                count += 1
                if !Positions.right(all, after: page[index - 1], ways[index]).contains(page[index]) { odd.append("\(progression.id) in \(key.name): \(page[index - 1]), then \(page[index])") }
            }
        } }
        #expect(odd.isEmpty && count > 1000, "\(odd.count) of \(count): \(odd.prefix(5))")
    }

    /// All progressions in all keys, from each beginning: three notes over a bass that goes a step never go with it, apart from what the books let go up with its leading note.
    @Test(arguments: [Voicing.close, .left]) func noPageRunsBesideTheBass(_ voicing: Voicing) {
        let led: Set = ["V vi", "♭VII i", "V ♭VI", "♭VI V", "V ♭VI7", "V VI", "VI V"], scale = ["C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11]
        var count = 0, odd: [String] = []
        for progression in Progression.all where voicing.suits(progression) { for key in progression.keys { for start in 0..<4 {
            guard let own = HarmonyExercise(progression, voicing, in: key, tempo: 60, rounds: 1, start: start, isFree: true) else { continue }
            let hands = voicing.voiced(progression.chords, in: key, start: start)!.map { $0[voicing == .close ? 0 : 1].map(\.key) }
            for index in hands.indices.dropFirst() {
                let (from, to) = (hands[index - 1], hands[index]), (a, b) = (progression.chords[index - 1], progression.chords[index]), names = own.symbols.prefix(hands.count).map(\.name)
                func low(_ name: String) -> Int { let note = name.split(separator: "/").last!; return scale[String(note.prefix(1))]! + (note.dropFirst().hasPrefix("♭") ? -1 : note.dropFirst().hasPrefix("♯") ? 1 : 0) }
                guard names.count == hands.count, from.count == 3, !led.contains("\(a.text) \(b.text)"), !a.text.contains("°"), Set(from.map { $0 % 12 }).isDisjoint(with: to.map { $0 % 12 }) else { continue }
                let bass = (low(names[index]) - low(names[index - 1]) + 24) % 12
                guard [1, 2, 10, 11].contains(bass) else { continue }
                count += 1
                if (to.reduce(0, +) * from.count > from.reduce(0, +) * to.count) == (bass < 3) { odd.append("\(progression.id) in \(key.name): \(from), then \(to)") }
            }
        } } }
        #expect(odd.isEmpty && count > 1000, "\(odd.count) of \(count): \(odd.prefix(5))")
    }

    /// Where the hands begin is free: all of it an octave higher.
    @Test func anotherOctaveThroughout() throws { #expect(try play("I-V-vi-IV", .left, 7, up: 12).share == 100) }

    /// After a chord that was far the next one is right where it is nearest to that, and as the page has it.
    @Test func afterOneThatWasFar() throws {
        func right(_ other: ([[Int]]) -> [Int: [Int]]) throws -> [Bool] { Array(try play("I-V-vi-IV", .left, 7, other).right.prefix(4)) }
        #expect(try right { [1: root($0[1], 55)] } == [true, false, true, true])
        #expect(try right { page in
            let g = root(page[1], 55), a = nearest(page[2], to: g)
            return [1: g, 2: a, 3: nearest(page[3], to: a)]
        } == [true, false, true, true])
        // Each from its root is far each time that another one is nearer.
        #expect(try right { [0: root($0[0], 48), 1: root($0[1], 55), 2: root($0[2], 57), 3: root($0[3], 65)] } == [true, false, true, false])
    }

    /// The chord was far, and then the keys of the near position come as well: it has the colour that it had before. `off`: when the first keys are let go, in parts of their length; held too short they are yellow.
    @Test(arguments: [(1.0, 0.3, Mark.right), (0.2, 0.3, .off)]) func theNearKeysComeLater(_ off: Double, _ later: Double, _ mark: Mark) throws {
        let own = sitting("I-V-vi-IV", .left, 7), number = try #require(own.reader.passages.firstIndex { !$0.isBefore }), passage = own.reader.passages[number], all = chords(passage, [1])
        let place = try #require(all.firstIndex { $0.keys != all[0].keys }), chord = all[place], far = root(chord.keys, 55)
        try #require(moved(all[0].keys, far) > moved(all[0].keys, chord.keys))
        var seen: [Mark?] = []
        own.hand.change = { at, tick, key, hit in
            guard at == number, tick == chord.tick, chord.keys.contains(key) else { return [hit] }
            let long = hit.off - hit.on
            return key == chord.keys[0] ? far.map { Hit(key: $0, on: hit.on, off: hit.on + off * long) } + chord.keys.filter { !far.contains($0) }.map { Hit(key: $0, on: hit.on + later * long, off: hit.on + max(off, later + 0.2) * long) } : []
        }
        let note = try #require(passage.piece.notes.firstIndex { $0.start == chord.tick && $0.key == chord.keys[0] })
        try own.until { _ in
            if seen.last != passage.marks[note] { seen.append(passage.marks[note]) }
            return own.reader.answered > number
        }
        #expect(seen.contains(.wrong) && passage.marks[note] == mark, "\(seen) \(passage.account)")
        #expect(!passage.reasons.flatMap(\.info).contains(where: isFar))
    }

    /// Wrong tones, a tone that is missing and one that is doubled are told as they were, and nothing of the position.
    @Test func tonesAreNoPosition() throws {
        let wrong = try play("I-V-vi-IV", .left, 7) { [1: $0[1].map { $0 + 1 }] }
        #expect(wrong.share < 100 && !wrong.told.joined().contains(where: isFar), "\(wrong.told)")
        let less = try play("I-V-vi-IV", .left, 7) { [1: Array($0[1].dropLast())] }
        #expect(less.told.count == 1 && less.right[2] && !less.told.joined().contains(where: isFar), "\(less.told)")
        #expect(try play("I-V-vi-IV", .left, 7) { [1: $0[1] + [$0[1][0] + 12]] }.share == 100)
        #expect(try play("I-V-vi-IV", .left, 7) { _ in [0: [36, 52, 67]] }.right[0])
    }

    /// In the practice round a chord that is far has no colour; its place is shown, but not in a check-up.
    @Test(arguments: [false, true]) func inFreeTempo(_ isCheckUp: Bool) throws {
        UserDefaults.standard.register(defaults: ["checkUp": isCheckUp])
        let own = sitting("I*2-V*2", .left, 7), reader = own.reader, free = reader.passages[0], all = chords(free, [1]), page = all.map(\.keys), near = page.first { $0 != page[0] }!, away = root(near, near[0] < 55 ? 55 : 43)
        #expect(free.isFree && reader.isCheckUp == isCheckUp && moved(page[0], away) > moved(page[0], near))
        // The keys come from here, not from the hand.
        own.hand.due = .infinity
        own.hand.go(Clock.now + 30) { reader.asksDone }
        for keys in page.map({ $0 == near ? away : $0 }) {
            for key in keys { reader.key(key, true, Clock.now) }
            own.hand.go(Clock.now + 0.4)
            for key in keys { reader.key(key, false, Clock.now) }
            own.hand.go(Clock.now + 0.1)
        }
        let ticks = all.filter { $0.keys == near }.map(\.tick), notes = free.piece.notes.indices.filter { free.piece.notes[$0].staff == 1 && free.piece.notes[$0].key > 0 && ticks.contains(free.piece.notes[$0].start) }
        #expect(!notes.isEmpty && notes.allSatisfy { free.shown($0) == nil && free.isSeen($0) != isCheckUp })
    }
}
