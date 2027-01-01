import Foundation
import Testing

/// Files of others, and of the reader of pictures, whose lengths are no numbers or none that can be: until 1 January 2027 they ended the program. Each way of reading them has its case.
@MainActor struct EndlessLengthTests {
    init() { begin() }

    private static func file(divisions: String = "1", _ first: String, _ second: String) -> Data {
        Data("<score-partwise><part-list><score-part id=\"P1\"/></part-list><part id=\"P1\"><measure number=\"1\"><attributes><divisions>\(divisions)</divisions></attributes>\(first)</measure><measure number=\"2\">\(second)</measure></part></score-partwise>".utf8)
    }
    private static func c5(_ length: String) -> String { "<note><pitch><step>C</step><octave>5</octave></pitch><duration>\(length)</duration></note>" }

    /// The note lasts nothing, the next one begins where it began.
    @Test(arguments: ["nan", "inf", "1e300", "-4", "four", ""]) func aPrintedNoteWithoutALengthLastsNothing(_ length: String) throws {
        let root = try #require(Node.read(Self.file(Self.c5(length) + Self.c5("4"), Self.c5("2") + Self.c5("2"))))
        #expect(Printable.notes(try #require(root.first("part"))).map(\.tick) == [0, 0, 0, 960])
    }

    /// A pedal that goes up and down with the first note of a new line: its star stands at the end of the line before.
    @Test(arguments: ["nan", "-1e300", "4"]) func aStarGoesToTheLineBefore(_ length: String) throws {
        let text = try Printable(Self.file(Self.c5(length), "<direction><direction-type><pedal type=\"change\"/></direction-type></direction>" + Self.c5("4"))).text([1])
        let bars = try #require(Node.read(Data(text.utf8))).all("part/measure")
        #expect(bars.map { $0.every("pedal").map { $0.attributes["type"] } } == [["stop"], ["start"]])
        #expect(bars[0].children.map(\.name) == ["attributes", "note", "direction"])
    }

    /// How many counts make a quarter: where that cannot be, it is 1, as where nothing stands.
    @Test(arguments: ["1e-300", "inf", "nan", "0", ""]) func aCountThatCannotBeLeavesTheLengths(_ divisions: String) throws {
        let sheet = try Sheet(file: Self.file(divisions: divisions, Self.c5("4"), Self.c5("2") + Self.c5("2")))
        #expect(sheet.bars.map { $0.voices[0].events.map(\.length.type) } == [[1], [2, 2]])
    }

    /// Pieces with many kinds of tuplets count very finely: Ricordanza, Chopin's op. 2, and all tuplets up to nineteen. They open as written.
    @Test(arguments: [1_441_440, 2_550_240, 232_792_560]) func aVeryFineCountIsRead(_ divisions: Int) throws {
        let file = Self.file(divisions: "\(divisions)", Self.c5("\(4 * divisions)"), Self.c5("\(2 * divisions)") + Self.c5("\(2 * divisions)"))
        #expect(try Sheet(file: file).bars.map { $0.voices[0].events.map(\.length.type) } == [[1], [2, 2]])
        #expect(Printable.notes(try #require(Node.read(file)?.first("part"))).map(\.tick) == [0, 1920, 2880])
    }

    /// A word whose tempo is no number stays a word.
    @Test(arguments: ["nan", "inf", "1e30"]) func aTempoThatCannotBeLeavesTheWord(_ tempo: String) throws {
        let sheet = try Sheet(file: Self.file("<direction placement=\"above\"><direction-type><words>dolce</words></direction-type><sound tempo=\"\(tempo)\"/></direction>" + Self.c5("4"), Self.c5("4")))
        #expect(sheet.bars[0].signs?.map { [$0.name, $0.text ?? ""] } == [["words", "dolce"]])
    }

    /// A bass clef before the third note that the reader did not see: it stands there, at the third quarter; at the second one where the first note has no length.
    @Test(arguments: [("1", "1", 960), ("1e-300", "1", 960), ("inf", "1", 960), ("1", "nan", 480), ("1", "1e300", 480)]) func aMissedClefStandsAtItsNote(_ divisions: String, _ first: String, _ tick: Int) throws {
        let page = PrintedPage()
        page.sign(0xE062, PrintedPage.x(0, 960) - 38, PrintedPage.top(0, 0) + PrintedPage.u, size: 0.8)
        let bars = page.sheet.bars.enumerated().map { bar, own in
            let hands = (0...1).map { staff in
                own.voices[staff].events.enumerated().map { place, event in
                    let pitch = event.pitches[0], spot = event.spot!
                    return "<note comment=\"imgpos:\(Int(spot.x)),\(Int(spot.y))\"><pitch><step>\(Music.letters[pitch.step % 7])</step><octave>\(pitch.step / 7)</octave></pitch><duration>\(bar + staff + place == 0 ? first : "1")</duration><voice>\(staff + 1)</voice><type>quarter</type><staff>\(staff + 1)</staff></note>"
                }.joined()
            }
            return hands[0] + "<backup><duration>4</duration></backup>" + hands[1]
        }
        let changes = ScanRepair.plain(page.sheet, file: Self.file(divisions: divisions, "<attributes><staves>2</staves></attributes>" + bars[0], bars[1]), picture: page.picture()).changes
        #expect(changes.map(\.clef) == [Sheet.Clef(staff: 0, tick: tick, sign: "F", line: 4)])
    }
}
