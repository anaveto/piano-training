import Foundation
import Testing

/// Leaving notes out: which keys of a page count, and what becomes of the others.
@MainActor struct SparingTests {
    init() { begin() }

    /// A page of which the lowest note on the first beat of each bar counts, in free tempo: what the right hand has, and the left.
    private func page(_ right: String, _ left: String) throws -> Passage {
        let piece = try sheet([(0, right), (1, left)]).engraved(theEngraver, tolerant: true).piece
        let own = Passage(piece, Settings(), tempo: 60, extract: ("first:x", "", 1), spare: Spare(piece, .first))
        own.free()
        return own
    }

    /// F in both hands, twice. The tune's F was taken for the next bass note, which may lie in any octave, and all that came after it for wrong keys.
    @Test(arguments: [([77, 53], [0, 1920]), ([53, 77], [1920, 1920])]) func aNoteOfTheTuneIsNotTheNextBassNote(_ keys: [Int], _ waiting: [Int]) throws {
        let own = try page("F5:1 | F5:2 E5:2 | E5:1", "F3:1 | F3:1 | C3:1")
        for (number, (key, next)) in zip(keys + [53, 77, 76], waiting + [3840, 3840, 3840]).enumerated() {
            own.follow(key, at: Double(number), velocity: 64)
            #expect(own.extras.isEmpty && own.waiting == next, "key \(number + 1)")
        }
    }

    /// "The first beat of each bar": in time, whether something that counts was struck there, on time or nearly; a wrong key there or none keeps no beat.
    @Test(arguments: [([0, 0, 0, 0], [true, true, true, true]), ([0, nil, 0, 0], [true, false, true, true]), ([nil, 0, 0.12, nil], [false, true, true, false]), ([nil, nil, nil, nil], [false, false, false, false])] as [([Double?], [Bool])])
    func theBeatIsKeptWhereItsNoteIsStruck(_ late: [Double?], _ kept: [Bool]) throws {
        let piece = try sheet([(0, "C5:1 | C5:1 | C5:1 | C5:1"), (1, "F3:1 | C3:1 | F3:1 | C3:1")]).engraved(theEngraver, tolerant: true).piece
        let own = Passage(piece, Settings(), tempo: 60, extract: ("first:x", "", 1), spare: Spare(piece, .first))
        own.schedule(start: 100, tick: own.pace)
        play(own, zip([53, 48, 53, 48], late).enumerated().compactMap { bar, note in note.1.map { Hit(key: note.0, on: 100 + 4 * Double(bar) + $0, off: 103 + 4 * Double(bar)) } })
        #expect(own.spared?.beats == kept)
    }

    /// With the beat the app plays what is left out. A rest is nothing to play.
    @Test(.enabled(if: Library.isThere, "this copy of the app has no pieces")) func theAppPlaysNoRests() throws {
        let own = try Sitting(.spare, #"{"autoSpare":false,"spare":{"step":"first","levelLow":10,"levelHigh":60}}"#), reader = own.reader
        try own.until { $0.reader.passages.prefix($0.reader.answered).contains { own in !own.isFree && own.piece.notes.contains { $0.key == 0 && $0.end > $0.start } } }
        let keys = own.player.performed.flatMap(\.notes).map(\.key)
        #expect(!keys.isEmpty && keys.allSatisfy { (21...108).contains($0) }, "\(Set(keys).sorted())")
        reader.stop()
    }

    /// The same key stands between the two as a note that may be left out: struck once more it is the one that counts.
    @Test func theNextBassNoteIsNotOneThatWasLeftOut() throws {
        let own = try page("C5:1 | C5:1 | C5:1", "F3:4 C4:4 F3:4 C4:4 | F3:1 | C3:1")
        own.follow(53, at: 0, velocity: 64)
        #expect(own.waiting == 1920)
        own.follow(53, at: 1, velocity: 64)
        #expect(own.waiting == 3840 && own.extras.isEmpty)
    }

    /// What may be left out and is played all the same is right between the last note that counted and the next one, as often as it stands there.
    @Test func whatIsPlayedAllTheSameTurnsGreen() throws {
        let own = try page("C5:1 | C5:1 | C5:1 | C5:1", "F3:4 C4:4 E4:4 C4:4 | G3:1 | F3:4 A3:4 C4:4 A3:4 | C3:1")
        func marks(_ key: Int) -> [Mark?] { own.piece.notes.indices.filter { own.piece.notes[$0].key == key }.map { own.marks[$0] } }
        own.follow(53, at: 0, velocity: 64)
        #expect((1...3).map { own.follow(60, at: Double($0), velocity: 64) } == [.right, .right, nil] && own.spared?.more == 2)
        #expect(marks(60) == [.right, .right, nil] && marks(64) == [nil])
        #expect(own.follow(57, at: 4, velocity: 64) == .wrong && own.follow(66, at: 5, velocity: 64) == .wrong && marks(57) == [nil, nil] && own.extras.map(\.key) == [57, 66])
    }

    /// Every note of the page in its order, as someone plays it who leaves nothing out: no key is wrong, and all turn green. What was there was the bass note that comes again before the next
    /// one counts, what follows the last one that counts, and what comes before the first.
    @Test(arguments: [("C5:1 | C5:1 | C5:1", "F3:4 C4:4 F3:4 C4:4 | F3:1 | C3:1"), ("C5:4 D5:4 E5:4 D5:4 | G5:4 F5:4 E5:4 D5:4 | C5:1", "F3:4 F3:4 F3:4 F3:4 | F3:4 F3:4 F3:4 F3:4 | F3:1"),
                      ("C5:4 D5:4 E5:4 G#5:4 | C5:4 D5:4 F#5:4 G#5:4", "F3:1 | C3:1"), ("C#5:4 D5:4 E5:4 G5:4 | C5:1 | C5:1", "r:2 F3:2 | C3:1 | F3:1")])
    func whoPlaysAllOfItHasNoWrongKey(_ right: String, _ left: String) throws {
        let own = try page(right, left), notes = own.piece.notes.filter { $0.key > 0 && $0.end > $0.start }
        for (time, note) in notes.sorted(by: { ($0.start, $0.staff) < ($1.start, $1.staff) }).enumerated() { own.follow(note.key, at: Double(time), velocity: 64) }
        #expect(own.extras.map(\.key) == [] && own.piece.notes.indices.filter { own.piece.notes[$0].key > 0 }.allSatisfy { own.marks[$0] == .right })
        #expect(own.spared?.wrong == 0 && own.spared?.share == 1)
    }

    /// The tune and the bass notes that count, without the other notes of the left hand, which have the key of the next bass note: that one is there.
    @Test(arguments: [("C5:4 D5:4 E5:4 D5:4 | C5:1 | C5:1", "F3:4 C4:4 F3:4 C4:4 | F3:1 | C3:1"), ("C5:1 | C5:1 | C5:1", "F3:4 C4:4 F3:4 C4:4 | F3:1 | C3:1"), ("C5:1 | C5:1 | C5:1", "F3:4 F3:4 F3:4 F3:4 | F3:4 F3:4 F3:4 F3:4 | C3:1")])
    func whoPlaysTheTuneAndTheBassHasAllThatCounts(_ right: String, _ left: String) throws {
        let own = try page(right, left), spare = try #require(own.spare), notes = own.piece.notes.indices.filter { own.piece.notes[$0].key > 0 && (own.piece.notes[$0].staff == 0 || spare.counts($0)) }.map { own.piece.notes[$0] }
        for (time, note) in notes.sorted(by: { ($0.start, $0.staff) < ($1.start, $1.staff) }).enumerated() { own.follow(note.key, at: Double(time), velocity: 64) }
        #expect(own.spared?.share == 1 && own.spared?.wrong == 0 && own.extras.isEmpty)
    }

    /// A page of which the tune and the bass count, in free tempo.
    private func tune(_ right: String, _ left: String) throws -> Passage {
        let piece = try sheet([(0, right), (1, left)]).engraved(theEngraver, tolerant: true).piece
        let own = Passage(piece, Settings(), tempo: 60, extract: ("tune:x", "", 1), spare: Spare(piece, .tune))
        own.free()
        return own
    }
    /// An inner note of the chord is the next note of the tune; and a note of the left hand is the next bass note, with one after it that the tune has later.
    nonisolated private static let doubled = [("F4+A4+D5:1 | F4:1", "B2:1 | C3:1"), ("C5:2 D5:2 | C5:2 E4:2 | C5:1", "C3:4 E3:4 A3:4 G3:8 E4:8 | G3:1 | C3:1")]

    /// Whoever plays all of it has all that counts, and no note of it stays open.
    @Test(arguments: doubled) func whoPlaysAllOfItHasTheTuneAndTheBass(_ right: String, _ left: String) throws {
        let own = try tune(right, left), notes = own.piece.notes.filter { $0.key > 0 && $0.end > $0.start }.sorted { ($0.start, $0.key) < ($1.start, $1.key) }
        for (time, note) in notes.enumerated() { own.follow(note.key, at: Double(time), velocity: 64) }
        own.finish(at: 100)
        #expect(own.spared?.share == 1 && own.extras.isEmpty && own.piece.notes.indices.filter { own.piece.notes[$0].key > 0 }.allSatisfy { own.marks[$0] == .right })
    }
    /// So does whoever plays nothing else.
    @Test(arguments: doubled) func whoPlaysOnlyTheTuneAndTheBassHasThem(_ right: String, _ left: String) throws {
        let own = try tune(right, left), spare = try #require(own.spare)
        let notes = own.piece.notes.indices.filter { own.piece.notes[$0].key > 0 && spare.counts($0) }.map { own.piece.notes[$0] }.sorted { ($0.start, $0.key) < ($1.start, $1.key) }
        for (time, note) in notes.enumerated() { own.follow(note.key, at: Double(time), velocity: 64) }
        own.finish(at: 100)
        #expect(own.spared?.share == 1 && own.spared?.more == 0 && own.extras.isEmpty)
    }

    /// F on the last beat may be left out, and F is the next bass note: struck once it is that one, as nothing was played between the two. Where the C between them came as well it was the first one.
    @Test(arguments: [([53, 72, 60, 55, 53, 74, 48, 76], 7.0, 1), ([53, 72, 60, 55, 53, 60, 74, 48, 76], 6.0, 3)]) func theLastOfTheSameKeyWasTheBassNote(_ keys: [Int], _ right: Double, _ more: Int) throws {
        let own = try tune("C5:1 | D5:1 | E5:1", "F3:4 C4:4 G3:4 F3:8 C4:8 | F3:1 | C3:1")
        for (time, key) in keys.enumerated() { own.follow(key, at: Double(time), velocity: 64) }
        own.finish(at: 100)
        let (count, points, besides) = try #require(own.spared.map { ($0.count, $0.points, $0.more) })
        #expect((count, points, besides) == (7, right, more) && own.extras.isEmpty, "\(points) of \(count), \(besides) more, wrong \(own.extras.map(\.key))")
    }

    /// A wrong bass note is one wrong key: what comes after it in that bar, and may be left out, is right.
    @Test func afterAWrongBassNoteTheRestOfTheBarIsRight() throws {
        let own = try tune("C5:1 | D5:1 | E5:1", "F3:1 | G3:4 B3:4 D4:4 B3:4 | C3:1")
        let marks = [53, 72, 74, 54, 59, 62, 59, 48, 76].enumerated().map { own.follow($1, at: Double($0), velocity: 64) }
        #expect(marks == [.right, .right, .right, .wrong, .right, .right, .right, .right, .right] && own.extras.map(\.key) == [54])
    }

    /// In time a note of the tune is right without the grace note before it: that may be left out like all that is grey.
    @Test func aGraceNoteMayBeLeftOut() throws {
        let piece = try sheet([(0, "D5:8g C5:2 E5:2 | C5:1"), (1, "C3:1 | C3:1")]).engraved(theEngraver, tolerant: true).piece
        let own = Passage(piece, Settings(), tempo: 60, extract: ("tune:x", "", 1), spare: Spare(piece, .tune))
        own.schedule(start: 10, tick: own.pace)
        play(own, exact(own, adorns: false))
        #expect(own.spared?.share == 1 && own.spared?.count == 5, "\(own.reasons.flatMap(\.info))")
    }

    /// The app plays a page of several lines through: no line of it waits for the one before to be judged.
    @Test(.enabled(if: Library.isThere, "this copy of the app has no pieces")) func aPageIsHeardWithoutAGap() throws {
        let own = try Sitting(.spare, #"{"autoSpare":false,"spare":{"step":"stage","levelLow":10,"levelHigh":60,"listens":true}}"#)
        defer { own.reader.stop() }
        try own.until { $0.reader.passages.contains { $0.isScheduled && $0.follows && $0.isBefore } }
        let all = own.reader.passages, lines = all.indices.dropFirst().filter { all[$0].follows && all[$0].isBefore && all[$0].isScheduled }
        #expect(!lines.isEmpty && lines.allSatisfy { abs(all[$0].start - all[$0 - 1].end) < 0.001 }, "\(lines.map { all[$0].start - all[$0 - 1].end })")
    }

    /// The first bars are begun again, and the third one goes as the first: until it is certain where the hands are, no note turns green.
    @Test func whereThePlaceIsNotCertainNothingTurnsGreen() throws {
        let own = try page("C5:1 | C5:1 | C5:1 | C5:1 | C5:1", "F3:4 C4:4 F3:4 C4:4 | G3:4 D4:4 G3:4 D4:4 | F3:4 A3:4 C4:4 A3:4 | D3:4 C4:4 D3:4 C4:4 | C3:1")
        #expect([53, 53, 55, 53, 53, 55, 60].enumerated().map { own.follow($0.element, at: Double($0.offset), velocity: 64) } == [.right, .right, .right, .right, nil, nil, nil])
        #expect(own.piece.notes.indices.filter { own.piece.notes[$0].key == 60 }.allSatisfy { own.marks[$0] == nil })
    }
}
