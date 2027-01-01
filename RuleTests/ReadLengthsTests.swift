import Foundation
import Testing

/// Bars of a page that was read, whose notes do not fill the metre: which of them are short bars, which a new metre, and what fills the rest.
@MainActor struct ReadLengthsTests {
    init() { begin() }

    nonisolated private static let full = "C5:4 D5:4 E5:4 F5:4", held = "C3:1"
    /// Full, three quarters, one quarter, full: where the second and the third are one bar with something between them.
    nonisolated private static let halved = ["\(full) | C5:2. | D5:4 | \(full)", "\(held) | C3:2. | G3:4 | \(held)"]

    /// What stands in the middle of a bar that is cut in two.
    nonisolated private static let between: [(name: String, put: @Sendable (inout Sheet) -> Void)] = [
        ("a repeat begins", { $0.bars[2].opens = true }), ("a repeat ends", { $0.bars[1].closes = 2 }), ("a double bar line", { $0.bars[1].edge = "light-light" }), ("the metre is written again", { $0.bars[2].time = Sheet.Time(beats: 4, unit: 4) }),
    ]

    /// At a repeat, a double bar line or a metre a bar may be cut in two: both parts are short bars, and the metre stays.
    @Test(arguments: between.map(\.name)) func aBarThatIsCutInTwoKeepsTheMetre(_ name: String) throws {
        var own = sheet([(0, Self.halved[0]), (1, Self.halved[1])])
        try #require(Self.between.first { $0.name == name }).put(&own)
        own.repairRhythm()
        #expect(own.bars.map(\.ticks) == [nil, 1440, 480, nil])
        #expect(own.bars.map(\.time?.beats) == [4, nil, nil, nil])
    }

    struct Page: Sendable, CustomTestStringConvertible { let testDescription: String, right: String, left: String, beats: [Int?], ticks: [Int?] }
    nonisolated static let pages = [
        Page(testDescription: "a short bar with nothing beside it is a change of metre", right: "\(full) | C5:2. | \(full) | \(full)", left: "\(held) | C3:2. | \(held) | \(held)", beats: [4, 3, 4, nil], ticks: [nil, nil, nil, nil]),
        Page(testDescription: "an upbeat and the end after it are short bars", right: "G4:4 | \(full) | \(full) | C5:2.", left: "r:4 | \(held) | \(held) | C3:2.", beats: [4, nil, nil, nil], ticks: [480, nil, nil, 1440]),
        Page(testDescription: "where all bars agree, theirs is the metre", right: "C5:2. | D5:2. | E5:2. | F5:2.", left: "C3:2. | G3:2. | C3:2. | G3:2.", beats: [3, nil, nil, nil], ticks: [nil, nil, nil, nil]),
        Page(testDescription: "full bars stay as they are", right: "\(full) | \(full)", left: "\(held) | \(held)", beats: [4, nil], ticks: [nil, nil]),
    ]

    /// All are read as 4/4. `beats`: where a metre is written, in quarters; `ticks`: of bars that are shorter than it.
    @Test(arguments: pages) func theMetreOfShortBars(_ page: Page) {
        var own = sheet([(0, page.right), (1, page.left)])
        own.repairRhythm()
        #expect(own.bars.map(\.time?.beats) == page.beats)
        #expect(own.bars.map(\.ticks) == page.ticks)
    }

    /// An upbeat may be shorter than an eighth; the same in the middle of the page is no short bar.
    @Test(arguments: [("16", 120), ("32", 60), ("16.", 180), ("8", 240)]) func aVeryShortUpbeat(_ length: String, _ ticks: Int) {
        for left in ["r", "C3"] {
            var own = sheet([(0, "G4:\(length) | \(Self.full) | G4:\(length) | \(Self.full)"), (1, "\(left):\(length) | \(Self.held) | \(left):\(length) | \(Self.held)")])
            own.repairRhythm()
            #expect(own.bars.map(\.ticks) == [ticks, nil, nil, nil])
            #expect(own.bars[0].voices[0].events.map(\.length.ticks) == [Double(ticks)] && !own.bars[0].isRepaired)
        }
    }

    /// Lengths are looked for in eighths. A bar of three sixteenths has one and a half: what does not fill it stays as it was read.
    @Test func aBarOfThreeSixteenthsStaysAsItWasRead() {
        var own = sheet([(0, "C5:16 D5:16 E5:16 | C5:16 D5:16 E5:8 | C5:16 D5:16 E5:16 | C5:8.")], time: (3, 16))
        own.repairRhythm()
        #expect(own.bars[1].voices[0].events.map(\.length.type) == [16, 16, 8] && !own.bars[1].isRepaired)
    }

    /// An upbeat of an eighth, with a silence of a sixteenth and a small note that leads to the next bar: "Make it fit" puts a rest in, and the small note stays.
    @Test func aSmallNoteAloneInItsBarStays() {
        var own = sheet([(0, "r:16 D5:16g | C5:1")], pickup: 240)
        own.bars[0].voices[0].events[0] = Sheet.Event(gap: 120)
        #expect(own.fit(0) != nil)
        #expect(own.excess(0) == 0)
        #expect(own.bars[0].voices[0].events.flatMap { $0.pitches.map(\.key) } == [74])
    }
}
