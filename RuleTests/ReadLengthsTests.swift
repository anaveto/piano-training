import CoreGraphics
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

    /// A bar as it is printed for the right hand, and how it was read: each note at its place in the picture. "s:480" is a silence that the reader put in.
    struct Bar: Sendable, CustomTestStringConvertible { let testDescription: String, printed: String, read: String, notes: [String] }

    /// The right hand's first voice after the bar was made to fit: the key of each note, where it begins and how long it is, in ticks. The left hand has quarters, all of them read.
    private func fitted(_ bar: Bar, beside: [(Int, String)] = []) -> [String] {
        func place(_ tick: Int) -> CGPoint { CGPoint(x: 100 + Double(tick) / 4.8, y: 0) }
        let printed = sheet([(0, bar.printed)]).bars[0].voices[0].events, begins = Sheet.starts(printed, bar: 1920)
        var spots = printed.indices.filter { !printed[$0].pitches.isEmpty }.map { place(begins[$0]) }[...]
        var own = sheet([(0, bar.read.replacing(#/s:\d+/#, with: "r:4"))] + beside + [(1, "C3:4 D3:4 E3:4 F3:4")])
        for (event, word) in bar.read.split(separator: " ").enumerated() {
            if word.hasPrefix("s:") { own.bars[0].voices[0].events[event] = .init(gap: Int(word.dropFirst(2))!) } else if !word.hasPrefix("r") { own.bars[0].voices[0].events[event].spot = spots.popFirst() }
        }
        for voice in own.bars[0].voices.indices.dropFirst() { for event in own.bars[0].voices[voice].events.indices { own.bars[0].voices[voice].events[event].spot = place(480 * event) } }
        own.repairRhythm()
        let events = own.bars[0].voices[0].events, starts = Sheet.starts(events, bar: 1920)
        return events.indices.filter { events[$0].gap == nil }.map { place in "\(events[place].isGrace ? "small " : "")\(events[place].pitches.first.map { "\($0.key)" } ?? "rest") at \(starts[place]): \(Int(events[place].length.ticks))" }
    }

    nonisolated static let silent = [
        Bar(testDescription: "a beat", printed: "C5:4 r:4 D5:4 E5:4", read: "C5:4 s:480 D5:4 E5:8", notes: ["72 at 0: 480", "74 at 960: 480", "76 at 1440: 480"]),
        Bar(testDescription: "two beats", printed: "C5:4 r:2 D5:8 E5:8", read: "C5:4 s:960 D5:8 E5:16", notes: ["72 at 0: 480", "74 at 1440: 240", "76 at 1680: 240"]),
        Bar(testDescription: "half a beat", printed: "C5:8 r:8 D5:4 E5:2", read: "C5:8 s:240 D5:4 E5:4", notes: ["72 at 0: 240", "74 at 480: 480", "76 at 960: 960"]),
        Bar(testDescription: "where none is", printed: "C5:4 D5:4 E5:4 F5:4", read: "C5:4 s:480 D5:4 E5:4 F5:4", notes: ["72 at 0: 480", "74 at 480: 480", "76 at 960: 480", "77 at 1440: 480"]),
    ]
    /// Beside another voice, here a whole note that was read too short, a silence needs no rest on the page. It stays as long as it was read, and the note before it is not made longer. One that the full bar has no room for goes.
    @Test(arguments: silent) func aSilenceBesideAnotherVoice(_ bar: Bar) { #expect(fitted(bar, beside: [(0, "G4:2.")]) == bar.notes) }

    nonisolated static let rested = [
        Bar(testDescription: "two at the end", printed: "C5:4 D5:4 E5:2", read: "C5:4 D5:4 E5:2 r:4 r:4", notes: ["72 at 0: 480", "74 at 480: 480", "76 at 960: 960"]),
        Bar(testDescription: "two in the middle", printed: "C5:2 D5:2", read: "C5:2 r:4 r:4 D5:2", notes: ["72 at 0: 960", "74 at 960: 960"]),
        Bar(testDescription: "two that are the bar's own", printed: "C5:4 D5:4 r:4 r:4", read: "C5:2 D5:4 r:4 r:4", notes: ["72 at 0: 480", "74 at 480: 480", "rest at 960: 480", "rest at 1440: 480"]),
    ]
    /// Two rests that the reader took over from another voice are left out together; the notes keep their lengths. Rests that the bar needs stay.
    @Test(arguments: rested) func restsThatAreTooMany(_ bar: Bar) { #expect(fitted(bar) == bar.notes) }

    nonisolated static let small = [
        Bar(testDescription: "at the end", printed: "C5:4 D5:4 E5:4 F5:4 G5:16g", read: "C5:4 D5:4 E5:4 F5:8 G5:16g", notes: ["72", "74", "76", "77", "small 79"]),
        Bar(testDescription: "two at the end", printed: "C5:4 D5:4 E5:4 F5:4 G5:16g A5:16g", read: "C5:4 D5:4 E5:4 F5:8 G5:16g A5:16g", notes: ["72", "74", "76", "77", "small 79", "small 81"]),
        Bar(testDescription: "before rests that are left out", printed: "C5:4 D5:4 E5:2 G5:16g", read: "C5:4 D5:4 E5:2 G5:16g r:4 r:4", notes: ["72", "74", "76", "small 79"]),
        Bar(testDescription: "before a note", printed: "C5:4 G5:16g D5:4 E5:4 F5:4", read: "C5:4 G5:16g D5:4 E5:4 F5:8", notes: ["72", "small 79", "74", "76", "77"]),
    ]
    /// A small note stays at its place in a bar whose lengths are mended.
    @Test(arguments: small) func aSmallNoteInAMendedBar(_ bar: Bar) { #expect(fitted(bar).map { $0.components(separatedBy: " at ")[0] } == bar.notes) }

    struct Dotted: Sendable, CustomTestStringConvertible { let time: (Int, Int), read: String, left: String, lengths: [Int]; var testDescription: String { "\(read) in \(time.0)/\(time.1)" } }
    nonisolated static let dotted = [
        Dotted(time: (6, 8), read: "C5:4 D5:4", left: "C3:4. G3:4.", lengths: [720, 720]), Dotted(time: (9, 8), read: "C5:4 D5:4 E5:4", left: "C3:4. G3:4. E3:4.", lengths: [720, 720, 720]),
        Dotted(time: (12, 8), read: "C5:2 D5:2", left: "C3:2. G3:2.", lengths: [1440, 1440]), Dotted(time: (6, 4), read: "C5:2 D5:2", left: "C3:2. G3:2.", lengths: [1440, 1440]),
        Dotted(time: (6, 8), read: "C5:4 D5:4 E5:8", left: "C3:4. G3:4.", lengths: [720, 480, 240]), Dotted(time: (6, 8), read: "C5:4 D5:8 E5:4", left: "C3:4. G3:4.", lengths: [480, 240, 720]),
        Dotted(time: (3, 4), read: "C5:4 D5:4", left: "C3:2.", lengths: [480, 960]),
    ]
    /// In 6/8, 9/8, 12/8 and 6/4 a beat is a note with a dot: where the reader missed the dots, they come back. In 3/4 no beat has one.
    @Test(arguments: dotted) func theDotsOfBeatsOfThree(_ own: Dotted) {
        var music = sheet([(0, own.read), (1, own.left)], time: own.time)
        music.repairRhythm()
        #expect(music.bars[0].voices[0].events.map { Int($0.length.ticks) } == own.lengths)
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
