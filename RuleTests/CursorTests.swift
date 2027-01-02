import Foundation
import Testing

/// The mark that goes along with the beat while music is played: where it stands on the page, moment by moment.
@MainActor struct CursorTests {
    init() { begin() }

    struct Case: Sendable, CustomTestStringConvertible {
        let testDescription: String, time: [Int]
        /// The right hand of the bar that is looked at, and the left one; nothing: a bar of rest.
        var right = "", left = ""
        var upbeat: Int?
        /// The moments of the bar, in ticks of which a quarter note has 480, at which the mark goes on.
        let moves: [Int]
    }

    /// Where the mark stands in the second bar of a piece that is played at sixty quarter notes a minute, looked at every ten ticks.
    private func places(_ own: Case, _ cursor: Cursor = .notes) throws -> [(tick: Int, x: Double)] {
        // A bar with notes before and after it, on the same line.
        let around = "C5:4", first = own.upbeat == nil ? "" : around
        var music = sheet([(0, "\(first) | \(own.right) | "), (1, " | \(own.left) | ")], time: (own.time[0], own.time[1]), pickup: own.upbeat)
        music.bars[2].voices[0].events = [Sheet.Event(length: Sheet.Length(type: 0))]
        let work = Work(id: Pieces.newID(), sheet: music, source: .hand)
        Pieces.shared.save(work)
        var settings = Settings(); settings.cursor = cursor
        let sitting = Sitting(.passages, with: settings, .init(id: work.id, bars: 0..<3, tempo: 60)), row = try #require(sitting.reader.rows.first), passage = row.passage
        return try stride(from: 0, to: passage.bars[2] - passage.bars[1], by: 10).map { tick in
            Clock.now = passage.start + (Double(passage.bars[1] + tick) + 0.01) * passage.tick
            return (tick, try #require(sitting.reader.position(in: row), "no mark at tick \(tick)"))
        }
    }
    /// When it goes on to another place.
    private func moves(_ all: [(tick: Int, x: Double)]) -> [Int] { [0] + zip(all, all.dropFirst()).filter { abs($0.x - $1.x) > 1 }.map(\.1.tick) }

    /// The mark stood still while a note was held or nothing was played, so that the player lost the beat there. It goes on with each beat that the metronome gives, and with each note between two beats.
    @Test(arguments: [
        Case(testDescription: "a whole note", time: [4, 4], right: "C5:1", moves: [0, 480, 960, 1440]),
        Case(testDescription: "a bar of rest", time: [4, 4], moves: [0, 480, 960, 1440]),
        Case(testDescription: "a note, then rests", time: [4, 4], right: "C5:4 r:4 r:2", moves: [0, 480, 960, 1440]),
        Case(testDescription: "rests, then a note", time: [4, 4], right: "r:2 r:4 C5:4", moves: [0, 480, 960, 1440]),
        Case(testDescription: "sixteenths, then a half note", time: [4, 4], right: "C5:16 D5:16 E5:16 F5:16 G5:4 E5:2", moves: [0, 120, 240, 360, 480, 960, 1440]),
        Case(testDescription: "a syncopation", time: [4, 4], right: "C5:8 D5:4 E5:8 G5:2", moves: [0, 240, 480, 720, 960, 1440]),
        Case(testDescription: "triplets, then a dotted half note", time: [4, 4], right: "C5:8t D5:8t E5:8t F5:2.", moves: [0, 160, 320, 480, 960, 1440]),
        Case(testDescription: "the left hand moves, the right one holds", time: [4, 4], right: "C5:1", left: "C3:8 D3:8 r:4 E3:2", moves: [0, 240, 480, 960, 1440]),
        // "While holding the chord in measure 3, the position indicator got stuck": its stem goes through the whole staff, as a bar line does.
        Case(testDescription: "a chord is held to the end of the bar", time: [4, 4], right: "D4:2 D4+F#4+A4:2", moves: [0, 480, 960, 1440]),
        Case(testDescription: "a chord, then rests", time: [4, 4], right: "D4+F#4+A4:4 r:4 r:2", moves: [0, 480, 960, 1440]),
        Case(testDescription: "2/4, a chord", time: [2, 4], right: "D4+F#4+A4:2", moves: [0, 480]),
        Case(testDescription: "3/4, a chord with a dot", time: [3, 4], right: "D4+F#4+A4:2.", moves: [0, 480, 960]),
        Case(testDescription: "3/2, a chord, then a rest", time: [3, 2], right: "D4:2 D4+F#4+A4:2 r:2", moves: [0, 960, 1920]),
        Case(testDescription: "6/8, a chord with a dot", time: [6, 8], right: "D4+F#4+A4:2.", moves: [0, 720]),
        Case(testDescription: "a chord over the left hand's half notes", time: [4, 4], right: "r:4 D4+F#4+A4:2.", left: "D3:2 D3:2", moves: [0, 480, 960, 1440]),
        Case(testDescription: "a whole note after an upbeat", time: [4, 4], right: "C5:1", upbeat: 480, moves: [0, 480, 960, 1440]),
        Case(testDescription: "2/4, a half note", time: [2, 4], right: "C5:2", moves: [0, 480]),
        Case(testDescription: "3/4, a dotted half note", time: [3, 4], right: "C5:2.", moves: [0, 480, 960]),
        Case(testDescription: "5/4, a bar of rest", time: [5, 4], moves: [0, 480, 960, 1440, 1920]),
        Case(testDescription: "2/2, a whole note", time: [2, 2], right: "C5:1", moves: [0, 960]),
        Case(testDescription: "3/2, a bar of rest", time: [3, 2], moves: [0, 960, 1920]),
        Case(testDescription: "3/8, a dotted quarter note", time: [3, 8], right: "C5:4.", moves: [0]),
        Case(testDescription: "6/8, a dotted half note", time: [6, 8], right: "C5:2.", moves: [0, 720]),
        Case(testDescription: "6/8, eighths on the second beat", time: [6, 8], right: "C5:4. G5:8 E5:8 C5:8", moves: [0, 720, 960, 1200]),
        Case(testDescription: "9/8, a bar of rest", time: [9, 8], moves: [0, 720, 1440]),
        Case(testDescription: "12/8, a bar of rest", time: [12, 8], moves: [0, 720, 1440, 2160]),
        Case(testDescription: "5/8, a bar of rest", time: [5, 8], moves: [0, 720]),
        Case(testDescription: "7/8, a bar of rest", time: [7, 8], moves: [0, 480, 960]),
    ]) func noteByNoteItGoesOnWithEachBeatToo(_ own: Case) throws {
        #expect(moves(try places(own)) == own.moves)
    }

    /// The exercises of the syllabus: on each of their beats it goes on, at least as far as half of it is wide.
    @Test(arguments: [Syllabus.keys[2], Syllabus.keys[3]]) func inEachExerciseItGoesOnWithEachBeat(_ key: MusicKey) throws {
        for own in Syllabus.Line.allCases.flatMap({ $0.targets(in: key) }) {
            let piece = try own.drill.piece(in: key, theEngraver), beats = Beats(piece)
            for line in piece.lines {
                let all = Set(stride(from: line.start, to: line.end, by: 40).map { beats[beats.number(at: Double($0))].tick }).sorted().filter { $0 >= line.start }
                let places = all.map { line.cursor(Double($0) + 0.01, .notes, beat: $0, bars: piece.begins, edges: line.edges) }
                for (tick, step) in zip(all.dropFirst(), zip(places, places.dropFirst()).map { $1 - $0 }) { #expect(step > Double(Engraver.space), "\(own.id) in \(key.name), at tick \(tick)") }
            }
        }
    }

    /// Set to beats or to bars it goes on with these alone, whatever is played between them.
    @Test(arguments: [(Cursor.beats, [0, 480, 960, 1440]), (.bars, [0])]) func beatByBeatAndBarByBar(_ cursor: Cursor, _ wanted: [Int]) throws {
        let own = Case(testDescription: "", time: [4, 4], right: "C5:16 D5:16 E5:16 F5:16 G5:4 E5:2", moves: [])
        #expect(moves(try places(own, cursor)) == wanted)
    }

    /// Set to go evenly it never stands, not in a held note either.
    @Test func evenlyItNeverStands() throws {
        let all = try places(Case(testDescription: "", time: [4, 4], right: "C5:4 D5:2.", moves: []), .smooth)
        #expect(zip(all, all.dropFirst()).allSatisfy { $0.x < $1.x })
    }

    /// It never goes back within a bar, whichever way it moves.
    @Test(arguments: Cursor.allCases) func itGoesForwardOnly(_ cursor: Cursor) throws {
        let all = try places(Case(testDescription: "", time: [4, 4], right: "C5:8 r:8 D5:4 r:4 E5:8 F5:8", left: "C3:2. r:4", moves: []), cursor).map(\.x)
        #expect(all == all.sorted())
    }
}
