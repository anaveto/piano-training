import Foundation
import Testing

/// Files that are no score, or a damaged one, and music without a note: the app refuses them or goes on, and never ends. Lengths that are no numbers have tests of their own (EndlessLengthTests).
@MainActor struct BrokenFileTests {
    typealias Spot = Engraving.Spot

    init() { begin() }

    private static let numbers = ["nan", "inf", "1e300", "-1e300", "-9223372036854775808", ""]
    private static let places = ["duration", "divisions", "octave", "fifths", "beats", "beat-type", "staff", "voice"]

    /// A score in which one number is damaged in every place where it stands, printed: through the file, the engraving and the page.
    @Test(arguments: places, numbers) func aDamagedNumberIsPrintedOrRefused(_ place: String, _ number: String) throws {
        let whole = String(decoding: try sheet([(0, "C5:4 D5:4 E5:4 F5:4 | G5:1"), (1, "C3:1 | C3:1")], time: (4, 4)).file(), as: UTF8.self)
        let own = whole.replacing(try Regex("<\(place)>[^<]*</\(place)>"), with: "<\(place)>\(number)</\(place)>")
        #expect(own != whole, "\(place) is not in the file")
        if let score = try? PrintedScore(Data(own.utf8), title: "Little tune", composer: "") { #expect(!score.pages.isEmpty) }
    }

    /// Nothing, a file that breaks off, a score without a part or without a bar, a page of the web, a MIDI file, a packed one that breaks off: each is refused, by the page and by the print.
    @Test(arguments: [
        "", "<score-partwise><part-list><score-part id=\"P1\"/></part-list><part id=\"P1\"><measure number=\"1\"><note><dura", "<score-partwise/>",
        "<score-partwise><part-list><score-part id=\"P1\"/></part-list><part id=\"P1\"/></score-partwise>", "<html><body>Not found</body></html>", "MThd\0\0\0\u{6}\0\u{1}", "PK\u{3}\u{4}\u{14}\0"
    ]) func whatIsNoScoreIsRefused(_ text: String) {
        #expect(throws: (any Error).self) { try Sheet(file: Data(text.utf8)) }
        #expect(throws: (any Error).self) { try PrintedScore(Data(text.utf8), title: "", composer: "") }
    }

    /// Where nothing was played there is one bar without a note, with its metre and its key.
    @Test(arguments: [0, 1, 2]) func whereNothingWasPlayedStandsOneEmptyBar(_ staves: Int) {
        let own = Sheet(Array(repeating: [], count: staves), time: Sheet.Time(beats: 3, unit: 4), key: MusicKey(rawValue: 10), tempo: 72)
        #expect(own.bars.count == 1 && own.tempo == 72)
        #expect(own.bars.first?.time == Sheet.Time(beats: 3, unit: 4) && own.bars.first?.sharps == 3 && own.bars.first?.ticks == nil)
        #expect(own.bars.allSatisfy { $0.voices.allSatisfy { $0.events.allSatisfy(\.pitches.isEmpty) } })
    }

    /// A note that is chosen and then gone, as with a bar that was taken away: an edit there changes nothing.
    @Test(arguments: [Spot(bar: 2, voice: 0, event: 0, pitch: nil), Spot(bar: 0, voice: 2, event: 0, pitch: nil), Spot(bar: 0, voice: 0, event: 4, pitch: 0)]) func anEditWhereNoNoteStandsChangesNothing(_ spot: Spot) {
        let old = sheet([(0, "C5:4 D5:4 E5:4 F5:4 | G5:1"), (1, "C3:1 | C3:1")])
        var new = old
        new.move(spot, steps: 1)
        new.set(spot, keys: [60])
        #expect(new == old)
    }
}
