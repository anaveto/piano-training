import Foundation
import Testing

/// "in free tempo, the position indicator should not be there": the bar that moves with the music stands on the page only where there is a beat.
@MainActor struct MarkedPlaceTests {
    init() { begin() }

    /// The rounds in free tempo before an exercise, however the bar is set to move: it stands nowhere, before the first key, while it is played and in a pause. In the round with the beat after it the bar is there.
    @Test(arguments: [Subject.technique, .rhythm, .harmony, .passages], Cursor.allCases) func noneInARoundInFreeTempo(_ subject: Subject, _ cursor: Cursor) throws {
        var work = Work(id: Pieces.newID(), sheet: sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:4 A4:4 B4:4 G4:4 | C5:1")]), source: .hand)
        work.excerpts = [Excerpt(id: work.id + "/1", bars: 0..<3)]
        Pieces.shared.save(work)
        let own = try Sitting(subject, #"{"cursor":"\#(cursor.rawValue)","harmony":{"isFree":false}}"#), reader = own.reader
        try #require(reader.passages.first?.isFree == true)
        var looks = 0, marked = 0
        // The count-off of the round with the beat is that round's: there the bar stands at its start.
        func look() {
            guard reader.passages.count < 2 || !reader.passages[1].isScheduled else { return }
            looks += 1
            // The page draws it in the row alone where the music stands.
            marked += reader.rows.filter { $0.id == reader.current && reader.position(in: $0) != nil }.count
        }
        look()
        own.hand.go(Clock.now + 60) {
            look()
            return reader.passages[0].place > 0
        }
        reader.pause()
        look()
        reader.resume()
        own.hand.go(Clock.now + 60) {
            look()
            return reader.playing > 0
        }
        #expect(looks > 100 && marked == 0, "\(marked) times in \(looks) looks")
        let timed = try #require(reader.passages.first { !$0.isFree })
        own.hand.go(Clock.now + 60) { timed.isScheduled && Clock.now > (timed.start + timed.end) / 2 }
        #expect(reader.rows.filter { reader.position(in: $0) != nil }.map(\.id) == [reader.current])
        reader.stop()
    }

    /// Chosen by hand all of it is in free tempo: extracts, a scale, a piece.
    @Test(arguments: [(Subject.keys, #"{"autoKeys":false,"readsFree":true}"#), (.technique, #"{"autoTechnique":false,"technique":{"isFree":true,"materials":["major"],"keys":[7]}}"#), (.passages, "{}")]) func noneWhereAllIsInFreeTempo(_ subject: Subject, _ saved: String) throws {
        let work = Work(id: Pieces.newID(), sheet: sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:1")]), source: .hand)
        Pieces.shared.save(work)
        let own = Sitting(subject, with: try Settings(saved: Data(saved.utf8)), subject == .passages ? .init(id: work.id, bars: 0..<2, tempo: 60, isFree: true) : nil), reader = own.reader, first = reader.passages[0]
        try #require(reader.isFree)
        let moments = Dictionary(grouping: first.piece.notes.filter { $0.key > 0 && $0.end > $0.start }, by: \.start).sorted { $0.key < $1.key }.prefix(3)
        var marked: [Int] = []
        for (tick, notes) in moments {
            marked += reader.rows.filter { reader.position(in: $0) != nil }.map { _ in tick }
            Clock.now += 0.5
            for note in notes { reader.key(note.key + first.shift, true, Clock.now); reader.key(note.key + first.shift, false, Clock.now + 0.1) }
        }
        #expect(first.place > 0, "it was not followed")
        marked += reader.rows.filter { reader.position(in: $0) != nil }.map { _ in -1 }
        reader.pause()
        marked += reader.rows.filter { reader.position(in: $0) != nil }.map { _ in -2 }
        #expect(marked == [], "at these ticks; -1 at the end, -2 in the pause")
        reader.stop()
    }
}
