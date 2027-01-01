import Foundation
import Testing

/// Some pianos tell a key that is struck again very fast as up only with the second stroke, twice then. "Rests red after a key struck again very fast": the first stroke ends with the second one, and nothing after them finds the key down.
@MainActor struct StruckAgainTests {
    init() { begin() }

    /// Each begins with one key twice, and each has rests after its notes.
    struct Line: Sendable, CustomTestStringConvertible {
        let testDescription: String, staff: Int, time: (Int, Int), text: String
        /// The tick of a note with a rest after it, and how many rests there are.
        let single: Int, rests: Int
    }

    nonisolated private static let lines = [
        Line(testDescription: "4/4", staff: 0, time: (4, 4), text: "D4:4 D4:4 r:2 | E4:4 r:4 G4:4 r:4 | A4:2 r:2", single: 1920, rests: 4),
        Line(testDescription: "4/4, left hand", staff: 1, time: (4, 4), text: "D3:4 D3:4 r:2 | E3:4 r:4 G3:4 r:4 | A3:2 r:2", single: 1920, rests: 4),
        Line(testDescription: "3/4", staff: 0, time: (3, 4), text: "D4:4 D4:4 r:4 | E4:4 r:4 G4:4 | A4:2 r:4", single: 1440, rests: 3),
        Line(testDescription: "6/8", staff: 0, time: (6, 8), text: "D4:8 D4:8 r:8 E4:4. | G4:4 r:8 A4:4 r:8 | C5:4. r:4.", single: 1440, rests: 4),
    ]

    /// The line once through at a tempo.
    private func played(_ line: Line, _ tempo: Int, _ change: @escaping (Int, Hit) -> [Hit]) -> (own: Passage, rests: [Mark?], notes: [Mark?]) {
        let music = line.staff == 0 ? [(0, line.text)] : [(0, line.text.split(separator: "|").map { _ in "r:1" }.joined(separator: " | ")), (1, line.text)]
        let work = Work(id: Pieces.newID(), sheet: sheet(music, time: line.time), source: .hand)
        Pieces.shared.save(work)
        var settings = Settings()
        settings.options.dynamics = .no
        let own = Sitting(.passages, with: settings, .init(id: work.id, bars: work.sheet.bars.indices, tempo: tempo)), first = own.reader.passages[0]
        own.hand.holds = true
        own.hand.change = { _, tick, _, hit in change(tick, hit) }
        own.hand.go(Clock.now + 60) { own.reader.phase == .stopped }
        let all = first.piece.notes.indices.filter { first.piece.notes[$0].staff == line.staff && first.piece.notes[$0].end > first.piece.notes[$0].start }
        return (first, all.filter { first.piece.notes[$0].key == 0 }.map { first.marks[$0] }, all.filter { first.piece.notes[$0].key > 0 }.map { first.marks[$0] })
    }

    /// A note that is written twice: the key is told as up for the first one only after the second one was struck. All is green, the rests too.
    @Test(arguments: lines, [40, 60, 120]) func aNoteWrittenTwice(_ line: Line, _ tempo: Int) {
        let played = played(line, tempo) { tick, hit in tick == 0 ? [Hit(key: hit.key, on: hit.on, off: hit.off + 0.1)] : [hit] }
        #expect(played.rests == Array(repeating: .right, count: line.rests))
        #expect(played.notes.allSatisfy { $0 == .right }, "\(row(played.own))")
        #expect(played.own.extras.isEmpty)
    }

    /// A key that bounces: struck twice for one note, up once before the rest. The second stroke is one key too many, and the rests stay green.
    @Test(arguments: lines, [40, 60, 120]) func aNoteStruckTwice(_ line: Line, _ tempo: Int) {
        let played = played(line, tempo) { tick, hit in
            tick == line.single ? [Hit(key: hit.key, on: hit.on, off: hit.off + 0.1), Hit(key: hit.key, on: hit.on + 0.4 * (hit.off - hit.on), off: hit.off - 0.03)] : [hit]
        }
        #expect(played.rests == Array(repeating: .right, count: line.rests), "\(row(played.own))")
        #expect(played.own.extras.count == 1)
    }

    /// Heard again as it was played, no stroke sounds on into the next one of its key.
    @Test(arguments: lines) func whatIsHeardAgain(_ line: Line) {
        let strokes = played(line, 60) { tick, hit in tick == 0 ? [Hit(key: hit.key, on: hit.on, off: hit.off + 0.1)] : [hit] }.own.recording, first = strokes.filter { $0.key == strokes[0].key }
        #expect(first.count == 2 && first[0].off <= first[1].on, "\(first.map { [$0.on, $0.off] })")
    }

    /// The same for a piece that is looked for by playing its beginning: 300 ms from stroke to stroke and 200 ms more until the key comes up.
    @Test func whatIsLookedFor() {
        var heard = Heard()
        for (isDown, time) in [(true, 0), (true, 0.3), (false, 0.5), (false, 0.501)] { heard.key(60, isDown, time) }
        #expect(heard.notes.map { ($0.length * 1000).rounded() } == [300, 200])
    }
}
