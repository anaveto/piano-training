import Foundation
import Testing

/// What a file brings with it is on the printed page too: the bars of an edition in MEI, the words of a song. And each line has both of its staves, however few bars it has.
@MainActor struct PrintedScoreTests {
    init() { begin() }

    // MARK: An edition in MEI

    /// One bar: four quarter notes over a whole one.
    nonisolated private static func bar(_ name: String) -> String {
        "<measure n=\"\(name)\"><staff n=\"1\"><layer n=\"1\">\(["c", "d", "e", "f"].map { "<note dur=\"4\" oct=\"5\" pname=\"\($0)\"/>" }.joined())</layer></staff><staff n=\"2\"><layer n=\"1\"><note dur=\"1\" oct=\"3\" pname=\"c\"/></layer></staff></measure>"
    }
    private func edition(_ bars: String) -> Data {
        Data("""
        <?xml version="1.0" encoding="UTF-8"?><mei xmlns="http://www.music-encoding.org/ns/mei" meiversion="5.0"><meiHead><fileDesc><titleStmt><title>Little tune</title></titleStmt><pubStmt/></fileDesc></meiHead><music><body><mdiv><score>\
        <scoreDef meter.count="4" meter.unit="4"><staffGrp><staffDef n="1" lines="5" clef.shape="G" clef.line="2"/><staffDef n="2" lines="5" clef.shape="F" clef.line="4"/></staffGrp></scoreDef><section>\(bars)</section></score></mdiv></body></music></mei>
        """.utf8)
    }

    /// Four bars, of the second one two readings, and a line of the edition that begins with the fourth. Lines begin where they are asked for and nowhere else: the bars are counted as they are printed, from 0.
    @Test(arguments: [([], []), ([0], []), ([1], ["2"]), ([2], ["3"]), ([1, 3], ["2", "4"]), ([99], [])] as [([Int], [String])])
    func linesOfAnEditionBeginWhereTheyAreAskedFor(_ begins: [Int], _ bars: [String]) throws {
        let score = try Printable(edition(Self.bar("1") + "<app><lem>\(Self.bar("2"))</lem><rdg>\(Self.bar("2b"))</rdg></app>" + Self.bar("3") + "<sb n=\"2\"/>" + Self.bar("4")))
        #expect(score.count == 4)
        #expect(score.text(begins).matches(of: /<sb[^>]*><measure n="([^"]+)"/).map { String($0.1) } == bars)
    }

    /// All bars of it are printed, and several of them on each line.
    @Test func anEditionFillsItsLines() throws {
        let score = try PrintedScore(edition((1...24).map { Self.bar("\($0)") }.joined()), title: "Little tune", composer: "")
        #expect(score.missing.isEmpty)
        #expect(score.lines.reduce(0) { $0 + $1.bars.count } == 24)
        #expect(score.lines.allSatisfy { $0.bars.count > 1 })
    }

    // MARK: Few bars

    /// A line has two staves, each as high as was asked for, with one bar on it and with many.
    @Test(arguments: [1, 2, 3, 7]) func aLineHasTwoStaves(_ bars: Int) throws {
        let music = sheet([(0, Array(repeating: "C5:4 D5:4 E5:4 F5:4", count: bars).joined(separator: " | ")), (1, Array(repeating: "C3:1", count: bars).joined(separator: " | "))]), score = try PrintedScore(music.written(over: nil), title: "Little tune", composer: "", size: 7)
        #expect(score.lines.reduce(0) { $0 + $1.bars.count } == bars)
        for line in score.lines { #expect(line.rows.map { (Double(($0.upperBound - $0.lowerBound) * line.scale) * 10).rounded() / 10 } == [7, 7]) }
    }

    // MARK: The words of a song

    /// Four bars with one note and one word each; the second one may begin with another key and metre.
    private func song(isChanged: Bool = false) -> Data {
        let bars = zip(["C", "D", "E", "F"], ["one", "two", "three", "four"]).enumerated().map { index, own in
            "<measure number=\"\(index + 1)\">\(index == 0 ? "<attributes><divisions>1</divisions><key><fifths>0</fifths></key><time><beats>4</beats><beat-type>4</beat-type></time><clef><sign>G</sign><line>2</line></clef></attributes>" : index == 1 && isChanged ? "<attributes><key><fifths>2</fifths></key><time><beats>2</beats><beat-type>2</beat-type></time></attributes>" : "")"
                + "<note><pitch><step>\(own.0)</step><octave>5</octave></pitch><duration>4</duration><voice>1</voice><type>whole</type><lyric number=\"1\"><syllabic>single</syllabic><text>\(own.1)</text></lyric></note></measure>"
        }
        return Data("<?xml version=\"1.0\" encoding=\"UTF-8\"?><score-partwise version=\"3.1\"><part-list><score-part id=\"P1\"><part-name>Voice</part-name></score-part></part-list><part id=\"P1\">\(bars.joined())</part></score-partwise>".utf8)
    }

    /// What is changed in a song before it is printed.
    nonisolated private static let changes: [(name: String, words: [String], make: @Sendable (inout Sheet) -> Void)] = [
        ("nothing", ["one", "two", "three", "four"], { _ in }), ("a finger", ["one", "two", "three", "four"], { $0.bars[1].voices[0].events[0].pitches[0].finger = "3" }),
        ("the first bar is gone", ["two", "three", "four"], { $0.deleteBar(0) }), ("the first two bars are gone", ["three", "four"], { $0.deleteBar(0); $0.deleteBar(0) }),
        ("the second bar is gone", ["one", "three", "four"], { $0.deleteBar(1) }), ("the last bar is gone", ["one", "two", "three"], { $0.deleteBar(3) }),
        ("a bar more after the first", ["one", "", "two", "three", "four"], { $0.insertBar(after: 0) }), ("a bar more at the end", ["one", "two", "three", "four", ""], { $0.insertBar(after: 3) }),
    ]

    /// The words stay with their bars where bars come or go between them.
    @Test(arguments: changes.map(\.name)) func theWordsOfASongStayWithTheirBars(_ name: String) throws {
        let file = song(), change = try #require(Self.changes.first { $0.name == name })
        var own = try Sheet(file: file)
        change.make(&own)
        let printed = try #require(Node.read(own.written(over: file)))
        #expect(printed.all("part/measure").map { $0.every("text").map(\.text).joined(separator: " ") } == change.words)
    }

    /// The next bar takes over the key and the metre of the one that is gone, and keeps its own word.
    @Test func theWordsStayWhereAChangeOfMetreIsGone() throws {
        let file = song(isChanged: true)
        var own = try Sheet(file: file)
        own.deleteBar(1)
        #expect(own.bars[1].time?.unit == 2 && own.bars[1].sharps == 2)
        let printed = try #require(Node.read(own.written(over: file)))
        #expect(printed.all("part/measure").map { $0.every("text").map(\.text).joined(separator: " ") } == ["one", "three", "four"])
    }
}
