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
        return exact(own).flatMap { hit in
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

    /// Its own keys are green, however many strokes and however fast; and left out it is no mistake.
    @Test(arguments: signs, [false, true]) func itsOwnKeysAreGreen(_ sign: Sign, _ isLeft: Bool) throws {
        for names in sign.right + [String(sign.line.split(separator: " ")[1].last { $0.isLetter }!)] { for each in [0.06, 0.12] {
            let own = try passage(sign, isLeft: isLeft)
            play(own, try strokes(own, names, each: each))
            let marks = marks(own)
            #expect(marks.sign == .right && marks.others.allSatisfy { $0 == .right }, "\(names), \(each) s a stroke: \(row(own))")
            #expect(own.extras.isEmpty && own.score.points == Double(own.score.count), "\(names)")
        } }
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

    /// The keys of a sign belong to it from its first moment until a little after its end, so that none is taken for a note of what follows; other keys never do.
    @Test func itsKeysAreItsOwn() throws {
        let own = try passage(Self.signs[0], isLeft: false), note = try #require(own.piece.notes.first { $0.ornament != nil }), late = Double(Settings().timing) / 1000
        let on = own.start + own.sounds(note.start) * own.tick, off = own.start + own.sounds(note.end) * own.tick, upper = note.key + 2
        #expect([on - 0.05, on + 0.02, (on + off) / 2, off - 0.02, off + late / 2, off + 2 * late].map { own.isTurning(upper, at: $0) } == [false, true, true, true, true, false])
        #expect(!own.isTurning(note.key + 7, at: on + 0.02))
    }
}
