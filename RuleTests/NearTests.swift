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

    /// The chord was far, and then the keys of the near position come as well: it has the colour that it had before. `off`: when the first keys are let go, in parts of their length; held too short or too long they are yellow.
    @Test(arguments: [(1.0, 0.3, Mark.right), (0.2, 0.3, .off), (1.8, 1.4, .off)]) func theNearKeysComeLater(_ off: Double, _ later: Double, _ mark: Mark) throws {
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
