import Foundation
import Testing

/// "a wrong note is red, not yellow. playing an ornament incorrectly means you played the note wrong." How many strokes, how fast and on which key it begins is free.
/// The keys of each sign are those of docs/how-it-judges.md, after C. P. E. and J. S. Bach.
@MainActor struct OrnamentTests {
    init() { begin() }

    /// A sign at the second note of a line. `right`: ways to play it; `wrong`: such with one key that is not its own, and that key.
    struct Sign: Sendable, CustomTestStringConvertible {
        let testDescription: String, marks: Set<String>
        var line = "A4:4 D5:2 G4:4 | A4:1", sharps = 0
        let right: [String], wrong: [(String, String)]
    }

    nonisolated private static let signs = [
        Sign(testDescription: "trill", marks: ["trill-mark"], right: ["D E D E D", "E D E D", "D E D E D C D", "D E D E D E D E D E D E D E"], wrong: [("D C D C D E D E", "C"), ("D E D E D F D E D", "F"), ("D Eb D Eb D", "Eb")]),
        Sign(testDescription: "trill with a flat", marks: ["trill-mark", "above flat"], right: ["D Eb D Eb D"], wrong: [("D E D E D", "E")]),
        Sign(testDescription: "trill in D major", marks: ["trill-mark"], line: "A4:4 E5:2 G4:4 | A4:1", sharps: 2, right: ["E F# E F# E"], wrong: [("E F E F E", "F")]),
        Sign(testDescription: "trill on the upper note of a chord", marks: ["trill-mark"], line: "A4:4 F4+D5:2 G4:4 | A4:1", right: ["D E D E D"], wrong: [("D C D E D", "C")]),
        Sign(testDescription: "short trill", marks: ["inverted-mordent"], right: ["D E D", "E D E D"], wrong: [("D C D", "C")]),
        Sign(testDescription: "mordent", marks: ["mordent"], right: ["D C D", "D C# D"], wrong: [("D E D", "E")]),
        Sign(testDescription: "turn", marks: ["turn"], right: ["E D C D", "D E D C D", "E D C# D"], wrong: [("C D E D", "C"), ("E D B D", "B")]),
        Sign(testDescription: "turn after the note", marks: ["delayed-turn"], right: ["D E D C D"], wrong: [("D C D E D", "C")]),
        Sign(testDescription: "inverted turn", marks: ["inverted-turn"], right: ["C D E D", "D C D E D"], wrong: [("E D C D", "E")]),
        Sign(testDescription: "tremolo on one note", marks: ["tremolo-3"], right: ["D D D D D D"], wrong: [("D D E D D", "E")]),
    ]

    /// The line engraved as in the app; for the left hand two octaves lower, under a rest of the right one.
    private func passage(_ sign: Sign, isLeft: Bool) throws -> Passage {
        let low = sign.line.replacing(#/([A-G])([0-9])/#) { "\($0.1)\(Int($0.2)! - 2)" }
        var own = isLeft ? sheet([(0, "r:1 | r:1"), (1, low)], sharps: sign.sharps) : sheet([(0, sign.line)], sharps: sign.sharps)
        own.bars[0].voices[isLeft ? 1 : 0].events[1].marks.formUnion(sign.marks)
        var settings = Settings()
        settings.options.dynamics = .no
        let passage = Passage(try own.engraved(theEngraver, tolerant: true).piece, settings, tempo: 60, extract: ("x", "", 1))
        passage.bars = own.begins
        passage.schedule(start: 100, tick: passage.pace)
        return passage
    }

    /// The key of this name nearest to the note with the sign.
    private func key(_ name: some StringProtocol, _ note: Piece.Note) -> Int {
        let own = pitch(name + "5").key
        return own + 12 * Int((Double(note.key - own) / 12).rounded())
    }

    /// The note with the sign stroke by stroke, the last one held to its end; all else as written.
    private func strokes(_ own: Passage, _ names: String, each: Double) throws -> [Hit] {
        let note = try #require(own.piece.notes.filter { $0.ornament != nil }.max { $0.key < $1.key }), on = own.start + own.sounds(note.start) * own.tick, keys = names.split(separator: " ").map { key($0, note) }
        return exact(own, adorns: false).flatMap { hit in
            hit.key != note.key || abs(hit.on - on) > 0.001 ? [hit] : keys.enumerated().map { place, key in
                Hit(key: key, on: on + Double(place) * each, off: place == keys.count - 1 ? hit.off : on + Double(place + 1) * each - 0.01)
            }
        }
    }

    /// The marks of all notes that are judged, first that of the note with the sign.
    private func marks(_ own: Passage) -> (sign: Mark?, others: [Mark?]) {
        let all = own.piece.notes.indices.filter { own.piece.notes[$0].key > 0 && own.piece.notes[$0].end > own.piece.notes[$0].start && own.piece.notes[$0].touch != .grace }
        let sign = all.filter { own.piece.notes[$0].ornament != nil }.max { own.piece.notes[$0].key < own.piece.notes[$1].key }
        return (sign.flatMap { own.marks[$0] }, all.filter { $0 != sign }.map { own.marks[$0] })
    }

    /// One key that is not the sign's own, and right ones after it: the note is red, that key is shown, and it costs one note. The notes beside it stay green.
    @Test(arguments: signs, [false, true]) func aWrongKeyMakesItRed(_ sign: Sign, _ isLeft: Bool) throws {
        for (names, wrong) in sign.wrong { for each in [0.06, 0.12] {
            let own = try passage(sign, isLeft: isLeft)
            play(own, try strokes(own, names, each: each))
            let marks = marks(own), note = try #require(own.piece.notes.filter { $0.ornament != nil }.max { $0.key < $1.key })
            #expect(marks.sign == .wrong, "\(names), \(each) s a stroke")
            #expect(marks.others.allSatisfy { $0 == .right }, "\(names): \(row(own))")
            #expect(own.extras.map(\.key) == [key(wrong, note)], "\(names)")
            #expect(Double(own.score.count) - own.score.points == 1, "\(names)")
        } }
    }

    /// Left out, the note alone is red: what was asked for was not played. It costs one note, no key is shown as wrong, and the notes beside it stay green.
    @Test(arguments: signs, [false, true]) func leftOutItIsRed(_ sign: Sign, _ isLeft: Bool) throws {
        let own = try passage(sign, isLeft: isLeft)
        play(own, exact(own, adorns: false))
        let marks = marks(own)
        #expect(marks.sign == .wrong && marks.others.allSatisfy { $0 == .right }, "\(row(own))")
        #expect(own.extras.isEmpty && Double(own.score.count) - own.score.points == 1, "\(own.score)")
    }

    /// Its own keys are green, however many strokes and however fast.
    @Test(arguments: signs, [false, true]) func itsOwnKeysAreGreen(_ sign: Sign, _ isLeft: Bool) throws {
        for names in sign.right { for each in [0.06, 0.12] {
            let own = try passage(sign, isLeft: isLeft)
            play(own, try strokes(own, names, each: each))
            let marks = marks(own)
            #expect(marks.sign == .right && marks.others.allSatisfy { $0 == .right }, "\(names), \(each) s a stroke: \(row(own))")
            #expect(own.extras.isEmpty && own.score.points == Double(own.score.count), "\(names)")
        } }
    }

    /// The last stroke may have the key of the note that follows, a moment before it, a slow or a quick one: the key struck again at its time is that note, green. By the rhythm alone any key is a stroke.
    /// Without that it was the note, too early or let go at once, and it stays yellow. Before a thirty-second note that is so from half the way to the hand's next note on, 0.0625 s here: 0.06 s is on time.
    @Test(arguments: [("A4:4 D5:2 E5:4 | A4:1", "trill-mark", "D E D E", [0.06, 0.09]), ("A4:4 D5:2 E5:32 F5:32 G5:16 A5:8 | A4:1", "trill-mark", "D E D E", [0.09]), ("A4:4 D5:2 D5:4 | A4:1", "trill-mark", "D E D E D", [0.06, 0.09]),
                      ("A4:4 D5:2 D5:4 | A4:1", "tremolo-3", "D D D D D D", [0.06, 0.09])], [(true, false), (true, true), (false, false)])
    func aStrokeBeforeTheSameKey(_ own: (line: String, mark: String, strokes: String, early: [Double]), _ way: (comes: Bool, isRhythm: Bool)) throws {
        for before in [0.06, 0.09] {
            var music = sheet([(0, own.line)]), settings = Settings()
            music.bars[0].voices[0].events[1].marks.insert(own.mark)
            (settings.options.dynamics, settings.options.rhythmOnly) = (.no, way.isRhythm)
            let passage = Passage(try music.engraved(theEngraver, tolerant: true).piece, settings, tempo: 60, extract: ("x", "", 1))
            passage.bars = music.begins
            passage.schedule(start: 100, tick: passage.pace)
            let keys = own.strokes.split(separator: " ").map { pitch($0 + "5").key }, next = 103.0, each = (2 - before) / Double(keys.count - 1)
            let strokes = keys.enumerated().map { place, key in Hit(key: way.isRhythm ? 60 : key, on: 101 + each * Double(place), off: min(next - 0.01, 101 + each * Double(place + 1) - 0.02)) }
            let hits = exact(passage, adorns: false).filter { abs($0.on - 101) > 0.001 && (way.comes || abs($0.on - next) > 0.001) }
            play(passage, (strokes + hits).sorted { $0.on < $1.on })
            let marks = passage.piece.notes.indices.filter { passage.piece.notes[$0].key > 0 }.map { passage.marks[$0] }
            #expect(marks == marks.indices.map { $0 == 2 && !way.comes && own.early.contains(before) ? .off : .right }, "\(before) s before; \(row(passage))")
            #expect(passage.extras.isEmpty, "\(passage.extras.map(\.key))")
        }
    }

    /// A round of a piece with it, as the player meets it: the round is not clean, and what is said names the key.
    @Test(arguments: [("D C D E D", false), ("D E D E D", true)]) func inASession(_ names: String, _ isRight: Bool) throws {
        var line = sheet([(0, "A4:4 D5:2 G4:4 | A4:1")])
        line.bars[0].voices[0].events[1].marks = ["trill-mark"]
        let work = Work(id: Pieces.newID(), sheet: line, source: .hand)
        Pieces.shared.save(work)
        let own = Sitting(.passages, with: Settings(), .init(id: work.id, bars: 0..<2, tempo: 60)), first = own.reader.passages[0], keys = names.split(separator: " ").map { pitch($0 + "5").key }
        own.hand.change = { _, _, key, hit in
            key != 74 ? [hit] : keys.enumerated().map { place, key in Hit(key: key, on: hit.on + 0.12 * Double(place), off: place == keys.count - 1 ? hit.off : hit.on + 0.12 * Double(place + 1) - 0.01) }
        }
        own.hand.go(Clock.now + 60) { own.reader.phase == .stopped }
        #expect(marks(first).sign == (isRight ? .right : .wrong))
        #expect(first.isClean == isRight && (own.reader.accuracy == 1) == isRight, "\(first.account)")
        #expect(first.reasons.flatMap(\.words) == (isRight ? [] : ["played C"]))
    }

    /// What is struck in free tempo, in this order; nothing of it is wrong, and each note is right when it comes.
    private func isRight(_ own: Passage, _ hits: [(key: Int, on: Double)]) -> Bool {
        for hit in hits.sorted(by: { $0.on < $1.on }) { own.add(press: hit.key, at: hit.on, as: own.follow(own.own(hit.key, at: hit.on), at: hit.on, velocity: 60)) }
        own.finish(at: 110)
        own.judge()
        return own.extras.isEmpty && own.piece.notes.indices.allSatisfy { own.piece.notes[$0].key == 0 || own.piece.notes[$0].end == own.piece.notes[$0].start || own.marks[$0] == .right }
    }
    private func free(_ line: String, _ left: String?, swing: Double = 0.5, sign: String? = nil, on event: Int = 0, hand: Int? = nil) throws -> Passage {
        var music = sheet([(0, line)] + (left.map { [(1, $0)] } ?? []))
        if let sign { music.bars[0].voices[0].events[event].marks.insert(sign) }
        let own = Passage(try music.engraved(theEngraver, tolerant: true).piece, Settings(), tempo: 60, hand: hand, extract: ("x", "", 1), swing: swing)
        own.bars = music.begins
        own.free()
        return own
    }

    /// A trill whose upper key is the next note, in free tempo: its strokes are not taken for what comes after it. Alone; with the left hand, which strikes a moment before; where the melody goes back to
    /// the note; before a chord with that key; and before quick notes that go as the trill does, over chords of the left hand.
    @Test(arguments: [("G4:4 A4:4 B4:4 C5:4 | D5:1", nil), ("G4:4 A4:4 B4:4 C5:4 | D5:1", "C3:4 D3:4 E3:4 F3:4 | G3:1"), ("G4:4 A4:4 G4:4 B4:4 | C5:1", nil),
                      ("G4:4 F4+A4:4 G4+B4:4 C5:4 | D5:1", "C3:1 | G3:1"), ("G4:4 A4:8 G4:8 A4:8 C5:8 D5:4 | D5:1", "C3+E3:4 C3+E3:4 C3+E3:4 C3+E3:4 | G3:1")] as [(String, String?)])
    func aTrillBeforeItsUpperKey(_ line: String, _ left: String?) throws {
        let own = try free(line, left, sign: "trill-mark"), trill = [69, 67, 69, 67].enumerated().map { (key: $1, on: 100 + 0.15 * Double($0)) }
        let notes = own.piece.notes.filter { $0.key > 0 && $0.end > $0.start && !($0.key == 67 && $0.start == 0) }.map { (key: $0.key, on: 100.005 + Double($0.start) / Double(Piece.quarter) - ($0.staff == 1 ? 0.01 : 0)) }
        #expect(isRight(own, trill + notes), "\(row(own)), wrong keys \(own.extras.map(\.key))")
    }

    /// A trill goes on as long as its note is written, in free tempo, too, over the notes of another voice of its hand: no stroke of it is wrong.
    @Test(arguments: [false, true]) func aTrillOverAnotherVoice(_ isLeft: Bool) throws {
        var music = isLeft ? sheet([(1, "D4:1 | C4:1"), (1, "F3:4 G3:4 A3:4 B3:4 | C3:1")]) : sheet([(0, "D5:1 | C5:1"), (0, "F4:4 G4:4 A4:4 B4:4 | C4:1")])
        music.bars[0].voices[0].events[0].marks.insert("trill-mark")
        let own = Passage(try music.engraved(theEngraver, tolerant: true).piece, Settings(), tempo: 60, extract: ("x", "", 1)), note = isLeft ? 62 : 74
        own.bars = music.begins
        own.free()
        let trill = (0..<16).map { (key: note + 2 * ($0 % 2), on: 100 + 0.25 * Double($0)) }
        let notes = own.piece.notes.filter { $0.key > 0 && $0.key != note }.map { (key: $0.key, on: 100.005 + Double($0.start) / Double(Piece.quarter)) }
        #expect(isRight(own, trill + notes), "\(row(own)), wrong keys \(own.extras.map(\.key))")
    }

    /// The E after the trill is taken for a stroke of it, as it may be one. Once the line has gone on past it, an E is wrong as any other key.
    @Test func theNoteAfterATrillIsNotOwedForever() throws {
        let own = try free("D5:2 E5:4 G5:4 | B5:4 A5:4 G5:4 F5:4", nil, sign: "trill-mark")
        for (place, key) in [74, 76, 79, 83].enumerated() { #expect(own.follow(key, at: 100 + Double(place), velocity: 60) != .wrong, "\(key)") }
        #expect(own.follow(76, at: 104, velocity: 60) == .wrong)
    }

    /// A grace note in free tempo, struck a moment before its note: with the key of the note after it, while the left hand is there first; on a swung beat; and where the left hand's swung beat sounds with it.
    @Test(arguments: [("A4:8g G4:4 A4:4 B4:4 C5:4 | D5:1", "C3:4 D3:4 E3:4 F3:4 | G3:1", 0.5), ("C5:8 A4:8g B4:8 D5:4 E5:2 | C5:1", nil, 0.67), ("C5:8t D5:8t F5:8g E5:8t D5:4 C5:2 | C5:1", "C3:8 E3:8 G3:4 C3:2 | C3:1", 0.67)] as [(String, String?, Double)])
    func aGraceNoteIsNoNoteThatComes(_ line: String, _ left: String?, _ swing: Double) throws {
        let own = try free(line, left, swing: swing), notes = own.piece.notes.filter { $0.key > 0 }
        let hits = notes.map { (key: $0.key, on: 100 + own.sounds($0.start) / Double(Piece.quarter) - ($0.touch == .grace ? 0.05 : $0.staff == 1 && $0.start == 0 ? 0.1 : 0)) }
        #expect(notes.contains { $0.touch == .grace })
        #expect(isRight(own, hits), "\(row(own)), wrong keys \(own.extras.map(\.key))")
    }

    /// What is no key of an ornament or grace note is wrong in free tempo: without any; far from the trill that is played; beside a grace note; where the grace note or the trill is still to come, or the grace
    /// note is long gone; and the grace note of a hand that is not asked for.
    @Test(arguments: [("C5:4 D5:4 E5:4 F5:4", nil, nil, [], 73), ("G4:2 C5:2", nil, 0, [67], 73), ("A4:8g G4:4 C5:4 D5:4 E5:4", nil, nil, [], 73), ("C5:4 D5:4 A5:8g G5:4 F5:4", nil, nil, [], 81),
                      ("A5:8g G5:4 F5:4 E5:4 D5:4", nil, nil, [79, 77, 76], 81), ("C5:4 D5:4 G5:2", nil, 2, [], 81), ("C5:4 D5:4 E5:4 F5:4", "A3:8g G3:1", nil, [], 57)] as [(String, String?, Int?, [Int], Int)])
    func aKeyOfNoOrnamentIsWrong(_ line: String, _ left: String?, _ trill: Int?, _ before: [Int], _ key: Int) throws {
        let own = try free(line, left, sign: trill == nil ? nil : "trill-mark", on: trill ?? 0, hand: left == nil ? nil : 0)
        for (place, right) in before.enumerated() { #expect(own.follow(right, at: 100 + Double(place), velocity: 60) == .right) }
        #expect(own.follow(key, at: 104, velocity: 60) == .wrong)
    }

    /// After a pause the music begins later than it was to: its grace note, too.
    @Test func aGraceNoteMovesWithTheMusic() throws {
        let own = Passage(try sheet([(0, "A4:8g G4:4 C5:4 D5:4 E5:4")]).engraved(theEngraver, tolerant: true).piece, Settings(), tempo: 60, extract: ("x", "", 1))
        own.schedule(start: 100, tick: own.pace)
        own.move(to: 103)
        let hits = exact(own)
        #expect(hits.contains { $0.key == 69 && $0.on > 102.8 && $0.on < 103 })
        play(own, hits)
        #expect(own.extras.isEmpty && own.marks.allSatisfy { $0 == nil || $0 == .right }, "\(row(own)), wrong keys \(own.extras.map(\.key))")
    }

    /// The keys of a sign belong to it from its first moment until a little after its end, so that none is taken for a note of what follows; other keys never do.
    @Test func itsKeysAreItsOwn() throws {
        let own = try passage(Self.signs[0], isLeft: false), note = try #require(own.piece.notes.first { $0.ornament != nil }), late = Double(Settings().timing) / 1000
        let on = own.start + own.sounds(note.start) * own.tick, off = own.start + own.sounds(note.end) * own.tick, upper = note.key + 2
        #expect([on - 0.05, on + 0.02, (on + off) / 2, off - 0.02, off + late / 2, off + 2 * late].map { own.isTurning(upper, at: $0) } == [false, true, true, true, true, false])
        #expect(!own.isTurning(note.key + 7, at: on + 0.02))
    }
}
