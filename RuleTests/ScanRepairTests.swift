import CoreGraphics
import Foundation
import Testing

/// The reader of pictures misses lines of an octave, and sees some where none are: the picture decides, and each change can be taken back alone.
@MainActor struct ScanRepairTests {
    init() { begin() }

    /// The notes under the two lines: the first two of bar 1 and the last two of bar 2, all of the right hand.
    private let lines = [(bar: 0, events: 0...1), (bar: 1, events: 2...3)]

    /// Draws both of them, each with its 8, its dashes and the corner at its end.
    private func draw(on page: PrintedPage) {
        for line in lines {
            let x = PrintedPage.x(line.bar, 480 * line.events.lowerBound), y = PrintedPage.over(line.bar, 3)
            page.text("8", x - 8, y + 9.5, size: 28)
            for dash in 0...10 { page.stroke([(x + 4 + 10 * Double(dash), y), (x + 10 + 10 * Double(dash), y)], 2) }
            page.stroke([(x + 114, y - 1), (x + 114, y + 9)], 2)
        }
    }

    /// The sheet as the reader gives it where it sees both lines: their notes sound an octave higher.
    private func raise(_ sheet: inout Sheet) {
        for line in lines { for event in line.events { sheet.bars[line.bar].voices[0].events[event].pitches[0].step += 7 } }
    }

    /// What the reader writes: each note with its place in the picture, and the lines that it sees.
    private func file(_ sheet: Sheet, seen: [(bar: Int, events: ClosedRange<Int>)]) -> Data {
        func shift(_ type: String) -> String { "<direction><direction-type><octave-shift type=\"\(type)\" size=\"8\"/></direction-type><staff>1</staff></direction>" }
        func note(_ event: Sheet.Event, _ staff: Int) -> String {
            let pitch = event.pitches[0], spot = event.spot!
            return "<note comment=\"imgpos:\(Int(spot.x)),\(Int(spot.y))\"><pitch><step>\(Music.letters[pitch.step % 7])</step><octave>\(pitch.step / 7)</octave></pitch><duration>480</duration><voice>\(staff + 1)</voice><type>quarter</type><staff>\(staff + 1)</staff></note>"
        }
        let bars = sheet.bars.enumerated().map { bar, own in
            let right = own.voices[0].events.enumerated().map { place, event in
                seen.filter { $0.bar == bar && $0.events.lowerBound == place }.map { _ in shift("down") }.joined() + note(event, 0) + seen.filter { $0.bar == bar && $0.events.upperBound == place }.map { _ in shift("stop") }.joined()
            }
            let clefs = bar > 0 ? "" : "<attributes><divisions>480</divisions><key><fifths>0</fifths></key><time><beats>4</beats><beat-type>4</beat-type></time><staves>2</staves><clef number=\"1\"><sign>G</sign><line>2</line></clef><clef number=\"2\"><sign>F</sign><line>4</line></clef></attributes>"
            return "<measure number=\"\(bar + 1)\">\(clefs)\(right.joined())<backup><duration>1920</duration></backup>\(own.voices[1].events.map { note($0, 1) }.joined())</measure>"
        }
        return Data("<?xml version=\"1.0\" encoding=\"UTF-8\"?><score-partwise version=\"3.1\"><part-list><score-part id=\"P1\"><part-name>Piano</part-name></score-part></part-list><part id=\"P1\">\(bars.joined())</part></score-partwise>".utf8)
    }

    struct Page: Sendable, CustomTestStringConvertible { let testDescription: String, isDrawn: Bool, isSeen: Bool, words: [String], keys: [[Int]] }
    nonisolated private static let high = [[84, 86, 76, 74], [76, 74, 84, 86]], plain = [[72, 74, 76, 74], [76, 74, 72, 74]]
    nonisolated static let pages = [
        Page(testDescription: "printed, not seen by the reader", isDrawn: true, isSeen: false, words: ["8va in bar 1, right hand.", "8va in bar 2, right hand."], keys: high),
        Page(testDescription: "seen by the reader, not printed", isDrawn: false, isSeen: true, words: ["No 8va in bar 1, right hand.", "No 8va in bar 2, right hand."], keys: plain),
        Page(testDescription: "printed and seen", isDrawn: true, isSeen: true, words: [], keys: high),
        Page(testDescription: "neither", isDrawn: false, isSeen: false, words: [], keys: plain),
    ]

    /// Two lines of an octave are two changes, each with its bar; the notes under them sound as the picture says.
    @Test(arguments: pages) func octaveLinesAreThoseOfThePicture(_ own: Page) throws {
        let page = PrintedPage()
        if own.isDrawn { draw(on: page) }
        if own.isSeen { page.change(raise) }
        let (sheet, changes, doubts) = ScanRepair.plain(page.sheet, file: file(page.sheet, seen: own.isSeen ? lines : []), picture: page.picture())
        #expect(changes.filter { $0.kind == .octaveLine }.map(\.words) == own.words)
        #expect(sheet.bars.map { $0.voices[0].events.flatMap { $0.pitches.map(\.key) } } == own.keys)
        #expect(!doubts.contains { $0.kind == .octaveLine })
    }

    /// One of them taken back: its notes are as they were read, the others stay.
    @Test func oneOctaveLineTakenBack() throws {
        let page = PrintedPage()
        draw(on: page)
        let (sheet, changes, _) = ScanRepair.plain(page.sheet, file: file(page.sheet, seen: []), picture: page.picture()), first = try #require(changes.first { $0.kind == .octaveLine })
        #expect(first.undone(in: sheet).bars.map { $0.voices[0].events.flatMap { $0.pitches.map(\.key) } } == [Self.plain[0], Self.high[1]])
    }

    /// Clefs that are printed and that the reader did not see, the second of them the one that it reads in: by staff, and by bar and tick, or at the end of the line.
    struct Clefs: Sendable, CustomTestStringConvertible { let testDescription: String, staff: Int, from: (bar: Int, tick: Int), to: (bar: Int, tick: Int)?, words: [String], clefs: [[String]], moved: [[Int]] }
    nonisolated static let missed = [
        Clefs(testDescription: "a bass clef in the right hand", staff: 0, from: (0, 960), to: (1, 960), words: ["Bass clef from bar 1 on, right hand.", "Treble clef from bar 2 on, right hand."], clefs: [["F 960"], ["G 960"], [], []], moved: [[2, 3], [0, 1], [], []]),
        Clefs(testDescription: "a treble clef in the left hand", staff: 1, from: (2, 480), to: (3, 480), words: ["Treble clef from bar 3 on, left hand.", "Bass clef from bar 4 on, left hand."], clefs: [[], [], ["G 480"], ["F 480"]], moved: [[], [], [1, 2, 3], [0]]),
        Clefs(testDescription: "up to the end of the line", staff: 0, from: (0, 960), to: nil, words: ["Bass clef from bar 1 on, right hand.", "Treble clef from bar 3 on, right hand."], clefs: [["F 960"], [], ["G 0"], []], moved: [[2, 3], [0, 1, 2, 3], [], []]),
    ]

    /// The notes between the two stand twelve steps off and are moved. Those after them are right as they are, and have their own clef again.
    @Test(arguments: missed) func aClefThatWasMissedAndTheOneAfterIt(_ own: Clefs) throws {
        let page = PrintedPage(right: [[5, 6, 7, 6], [7, 6, 5, 6], [5, 6, 7, 6], [7, 6, 5, 6]], left: [[2, 3, 2, 1], [1, 2, 3, 2], [2, 3, 2, 1], [1, 2, 3, 2]]), other = own.staff == 0 ? "F" : "G"
        func draw(_ sign: String, _ x: Double, _ line: Int) { page.sign(sign == "F" ? 0xE062 : 0xE050, x, PrintedPage.top(line, own.staff) + (sign == "F" ? 1 : 3) * PrintedPage.u, size: 0.8) }
        draw(other, PrintedPage.x(own.from.bar, own.from.tick) - 38, own.from.bar / 2)
        draw(other == "F" ? "G" : "F", own.to.map { PrintedPage.x($0.bar, $0.tick) - 38 } ?? PrintedPage.right - 26, (own.to?.bar ?? own.from.bar) / 2)
        let (sheet, changes, _) = ScanRepair.plain(page.sheet, file: file(page.sheet, seen: []), picture: page.picture())
        #expect(changes.map(\.words) == own.words)
        #expect(sheet.bars.map { $0.clefs.filter { $0.staff == own.staff }.map { "\($0.sign) \($0.tick)" } } == own.clefs)
        let steps = zip(sheet.bars, page.sheet.bars).map { now, was in zip(now.voices[own.staff].events, was.voices[own.staff].events).map { $0.pitches[0].step - $1.pitches[0].step } }
        #expect(steps == own.moved.map { moved in (0..<4).map { moved.contains($0) ? (other == "F" ? -12 : 12) : 0 } })
    }

    /// Notes under an octave line that are deleted before the line is taken back: by bar and place.
    struct Gone: Sendable, CustomTestStringConvertible { let testDescription: String, notes: [(bar: Int, event: Int)] }
    nonisolated static let gone = [
        Gone(testDescription: "none", notes: []), Gone(testDescription: "the only one of the last bar", notes: [(2, 0)]), Gone(testDescription: "the later one of the first bar", notes: [(0, 3)]),
        Gone(testDescription: "both of the first bar", notes: [(0, 2), (0, 3)]), Gone(testDescription: "all", notes: [(0, 2), (0, 3), (1, 0), (2, 0)]),
    ]

    /// The line goes out of each of its bars, also where its notes are gone; another line in the last bar stays. So it is after the bar in the middle was deleted.
    @Test(arguments: gone) func anOctaveLineTakenBackWithoutItsNotes(_ own: Gone) {
        for isShorter in [false, true] {
            var music = sheet([(0, "C5:4 D5:4 E5:4 F5:4 | G5:1 | G5:4 F5:4 E5:2"), (1, "C3:1 | C3:1 | C3:1")])
            for bar in 0...2 { for event in music.bars[bar].voices[0].events.indices { music.bars[bar].voices[0].events[event].spot = CGPoint(x: 1000 * bar + 100 * event, y: 0) } }
            let other = Sheet.Octaves(staff: 0, from: 960, to: nil, up: 1)
            music.bars[2].octaves = [other]
            let notes = [(0, 2), (0, 3), (1, 0), (2, 0)].map { bar, event in ScanRepair.Change.Note(bar: bar, voice: 0, spot: music.bars[bar].voices[0].events[event].spot!, rank: 0, steps: 7, was: 0, now: 0) }
            var fixes = ScanFixes([.init(id: 0, kind: .octaveLine, bars: 0...2, staff: 0, text: "8va in @.", notes: notes)], [], in: &music)
            #expect(music.bars.map { $0.octaves ?? [] } == [[.init(staff: 0, from: 960, to: nil, up: 1)], [.init(staff: 0, to: nil, up: 1)], [.init(staff: 0, to: 480, up: 1), other]])
            for note in own.notes.reversed() { music.delete(.init(bar: note.bar, voice: 0, event: note.event, pitch: nil)) }
            if isShorter {
                let before = music
                music.deleteBar(1)
                fixes.follow(from: before, to: music)
            }
            fixes.toggle(0, in: &music)
            #expect(music.bars.map { $0.octaves ?? [] } == (isShorter ? [[], [other]] : [[], [], [other]]))
        }
    }

    /// Taken back, and then notes under it were deleted: made again, the line goes over those that are there. In a bar at its end that has none of them left there is no line, one in the middle stays under it.
    nonisolated static let remade = [
        ("all are there", [], [[(960, nil)], [(0, nil)], [(0, 480)]]), ("its first note gone, and the next one moved up", [(0, 2)], [[(960, nil)], [(0, nil)], [(0, 480)]]), ("the first bar without one", [(0, 2), (0, 3)], [[], [(0, nil)], [(0, 480)]]),
        ("the middle without one", [(1, 0)], [[(960, nil)], [(0, nil)], [(0, 480)]]), ("the last bar without one", [(2, 0)], [[(960, nil)], [(0, nil)], []]),
    ] as [(String, [(bar: Int, event: Int)], [[(from: Int, to: Int?)]])]
    @Test(arguments: remade) func anOctaveLineMadeAgainWithoutItsNotes(_ what: String, _ gone: [(bar: Int, event: Int)], _ lines: [[(from: Int, to: Int?)]]) {
        var music = sheet([(0, "C5:4 D5:4 E5:4 F5:4 | G5:1 | G5:4 F5:4 E5:2"), (1, "C3:1 | C3:1 | C3:1")])
        for bar in 0...2 { for event in music.bars[bar].voices[0].events.indices { music.bars[bar].voices[0].events[event].spot = CGPoint(x: 1000 * bar + 100 * event, y: 0) } }
        let notes = [(0, 2), (0, 3), (1, 0), (2, 0)].map { bar, event in ScanRepair.Change.Note(bar: bar, voice: 0, spot: music.bars[bar].voices[0].events[event].spot!, rank: 0, steps: 7, was: 0, now: 0) }
        var fixes = ScanFixes([.init(id: 0, kind: .octaveLine, bars: 0...2, staff: 0, text: "8va in @.", notes: notes)], [], in: &music)
        fixes.toggle(0, in: &music)
        for note in gone.reversed() { music.delete(.init(bar: note.bar, voice: 0, event: note.event, pitch: nil)) }
        fixes.toggle(0, in: &music)
        #expect(music.bars.map { $0.octaves ?? [] } == lines.map { $0.map { .init(staff: 0, from: $0.from, to: $0.to, up: 1) } })
    }

    /// Over one note there is room for an 8, one dash or a few, and the corner. The corner comes as far behind the last dash as the dashes stand apart, behind a single one up to two and a half spaces.
    @Test(arguments: [(1, 14.0), (1, 28), (3, 10)]) func anOctaveLineOverOneNote(_ dashes: Int, _ corner: Double) {
        let page = PrintedPage(), x = PrintedPage.x(0, 0), y = PrintedPage.over(0, 3), last = x + 7 + 10 * Double(dashes - 1)
        page.text("8", x - 8, y + 9.5, size: 28)
        for dash in 0..<dashes { page.stroke([(x + 4 + 10 * Double(dash), y), (x + 10 + 10 * Double(dash), y)], 2) }
        page.stroke([(last + corner, y - 1), (last + corner, y + 9)], 2)
        let (sheet, changes, _) = ScanRepair.plain(page.sheet, file: file(page.sheet, seen: []), picture: page.picture())
        #expect(changes.map(\.words) == ["8va in bar 1, right hand."])
        #expect(sheet.bars.map { $0.voices[0].events.flatMap { $0.pitches.map(\.key) } } == [[84, 74, 76, 74], Self.plain[1]])
    }

    // MARK: A clef that the user puts in

    /// A page without its picture: the notes of bar 1 tell how high a place on the staff lies, 0 for its lowest line, and by that whether the notes of bar 2 stand where the treble clef has them, or twelve places up, where the bass clef has
    /// their keys. Three others are enough, if they are not all about as high; where higher notes stand lower nothing is known.
    @Test(arguments: [("they stand as they are read", [5, 7, 3, 5], 10.0, 0, true), ("they stand where the new clef has them", [5, 7, 3, 5], 10, 12, false), ("three notes", [5, 7, 3], 10, 12, false), ("two notes", [3, 7], 10, 12, nil),
                      ("two heights, a third apart", [5, 5, 7, 7], 10, 12, false), ("nearly all as high", [5, 5, 5, 7], 10, 12, nil), ("all as high", [5, 5, 5, 5], 10, 12, nil), ("upside down", [5, 7, 3, 5], -10, 12, nil)]
        as [(String, [Int], Double, Int, Bool?)])
    func whetherTheNotesKeepTheirPlaces(_ what: String, _ others: [Int], _ up: Double, _ off: Int, _ keeps: Bool?) {
        let low = Sheet.Clef.treble.low
        func bar(_ number: Int, _ places: [Int], off: Int) -> Sheet.Bar {
            Sheet.Bar(voices: [Sheet.Voice(staff: 0, events: places.enumerated().map { beat, place in
                var event = Sheet.Event(pitches: [Sheet.Pitch(step: low + place, alter: 0)], length: Sheet.Length(type: 4))
                event.spot = CGPoint(x: 100 + 500 * Double(number) + 100 * Double(beat), y: 400 - up * Double(place + off))
                return event
            }), Sheet.Voice(staff: 1, events: [Sheet.Event(length: .init(type: 0))])])
        }
        var page = Sheet()
        page.bars = [bar(0, others, off: 0), bar(1, [4, 6, 5, 4], off: off)]
        #expect(page.keepsPlaces(Pick(bars: 1..<2, hand: 0), under: "F", in: CGSize(width: 1200, height: 800)) == keeps)
    }
}
