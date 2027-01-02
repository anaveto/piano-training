import Foundation
import Testing

/// Sight reading with whole pieces, a movement at a time: what comes, how long it may be, how it is judged, and its share of the time in Automatic practice.
@MainActor struct WholePiecesTests {
    init() { begin() }

    // MARK: The pieces of these tests

    /// A piece: its bars in 4/4, each with four quarters in the right hand, stepping up from C4, and a whole note C3 in the left one.
    struct Made {
        var id = "a", style = "Classical", level = 3.0, isMinor = false
        /// The bars of each movement. In each the bars are counted from 1.
        var movements = [8]
        /// Of the first movement the bars that are repeated.
        var repeated: ClosedRange<Int>?
        /// Seconds at the full tempo with the repeats, and with each bar once; none: two for each bar.
        var seconds: Double?, once: Double?
        var right = 60, left = 48
        /// A singer above the piano has one long note, as high as this, in each bar.
        var singer: Int?
        /// As in the file's names: tempos that no page shows, and where the numbers of the bars stand.
        var tempos: [String: Double]?, numbers: [[Int]]?, places: [String: Int]?
        /// Keys, by their sharps, in which it goes over the end of the piano.
        var lacks: [Int] = []
        /// So much higher the notes stand in the score than its record says.
        var higher = 0

        var xml: String {
            func note(_ key: Int, _ duration: Int, _ type: String, _ staff: Int) -> String {
                "<note><pitch><step>\(["C", "C", "D", "D", "E", "F", "F", "G", "G", "A", "A", "B"][key % 12])</step>\([1, 3, 6, 8, 10].contains(key % 12) ? "<alter>1</alter>" : "")<octave>\(key / 12 - 1)</octave></pitch><duration>\(duration)</duration><voice>\(staff)</voice><type>\(type)</type><staff>\(staff)</staff></note>"
            }
            var out = "", bars = 0
            for (number, count) in movements.enumerated() {
                for bar in 1...count {
                    out += "<measure number=\"\(bar)\">"
                    if bars == 0 { out += "<attributes><divisions>1</divisions><key><fifths>\(isMinor ? -3 : 0)</fifths></key><time><beats>4</beats><beat-type>4</beat-type></time><staves>2</staves><clef number=\"1\"><sign>G</sign><line>2</line></clef><clef number=\"2\"><sign>F</sign><line>4</line></clef></attributes><sound tempo=\"120\"/>" }
                    if number == 0, repeated?.lowerBound == bar { out += "<barline location=\"left\"><repeat direction=\"forward\"/></barline>" }
                    out += [0, 2, 4, 5].map { note(right + higher + $0, 1, "quarter", 1) }.joined() + "<backup><duration>4</duration></backup>" + note(left, 4, "whole", 2)
                    if number == 0, repeated?.upperBound == bar { out += "<barline location=\"right\"><repeat direction=\"backward\"/></barline>" } else if bar == count { out += "<barline location=\"right\"><bar-style>light-heavy</bar-style></barline>" }
                    out += "</measure>"
                    bars += 1
                }
            }
            let sung = singer.map { key in " sung=\"" + (0..<bars).map { "\(key):\(1920 * $0):\(1920 * $0 + 960)" }.joined(separator: " ") + "\"" } ?? ""
            return "<score-partwise\(sung)><part-list><score-part id=\"P1\"><part-name>Piano</part-name></score-part></part-list><part id=\"P1\">\(out)</part></score-partwise>"
        }
    }

    /// A file of them as the app reads it (docs/music-files.md).
    static func library(_ all: [Made]) throws -> Library {
        var rows = Data(), texts = Data(), works: [[String: Any]] = []
        func long(_ number: Int) -> Data { withUnsafeBytes(of: UInt32(number).littleEndian) { Data($0) } }
        func packed(_ data: Data) throws -> Data { try (data as NSData).compressed(using: .lzma) as Data }
        let count = all.reduce(0) { $0 + $1.movements.count }, base = 16 + 36 * count
        for (number, own) in all.enumerated() {
            let text = try packed(Data(own.xml.utf8))
            var work: [String: Any] = ["id": own.id, "title": "Piece \(own.id)", "composer": "Somebody", "style": own.style, "collection": "Songs", "kind": "Dance", "source": "", "licence": "", "offset": base + texts.count, "length": text.count]
            work["tempos"] = own.tempos
            work["numbers"] = own.numbers
            work["places"] = own.places
            works.append(work)
            texts += text
            var first = 0
            for (movement, bars) in own.movements.enumerated() {
                let twice = movement == 0 ? own.repeated?.count ?? 0 : 0, seconds = own.seconds ?? Double(2 * (bars + twice)), once = own.once ?? own.seconds ?? Double(2 * bars)
                for short in [number, first, bars, 0, Int(10 * seconds), Int(10 * once)] { rows += [UInt8(short % 256), UInt8(short / 256)] }
                rows += [4, 4, own.isMinor ? 1 : 0, own.isMinor ? 4 : 7, UInt8(own.right), UInt8(own.right + 5), UInt8(own.left), UInt8(own.left), 0] + (-7...7).map { own.lacks.contains($0) ? 255 : UInt8(25 * own.level) }
                first += bars
            }
        }
        let names = try packed(JSONSerialization.data(withJSONObject: works)), file = scratch.appending(path: "\(UUID().uuidString).wholes")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        try (Data("SRW1".utf8) + long(count) + long(base + texts.count) + long(names.count) + rows + texts + names).write(to: file)
        return Library([file], halves: nil)
    }

    private static let byHand = #""autoKeys":false,"readsWhole":true,"sightKeys":[7],"gap":4,"gapSame":4"#
    /// Sight reading with these pieces alone, in C major.
    private func sitting(_ all: [Made], _ more: String = "", levels: (Int, Int) = (10, 100)) throws -> Sitting {
        Library.given = try Self.library(all)
        let own = try Sitting(.keys, "{\(Self.byHand),\"levelLow\":\(levels.0),\"levelHigh\":\(levels.1)\(more.isEmpty ? "" : "," + more)}")
        own.letsGo()
        return own
    }
    private func sheet(_ passage: Passage) throws -> Sheet { try #require(passage.music).sheet }

    // MARK: What comes

    @Test(arguments: [false, true]) func aPieceComesFromItsFirstBarToItsLast(_ isFree: Bool) throws {
        let own = try sitting([Made(movements: [23])], "\"readsFree\":\(isFree)"), first = try #require(own.reader.passages.first)
        #expect(own.reader.isFree == isFree)
        #expect(try sheet(first).bars.count == 23)
        #expect(first.piece.ticks == 23 * 1920)
        #expect(first.caption?.hasPrefix("Somebody: Piece a\n") == true, "\(first.caption ?? "")")
    }

    /// Of a work in several movements one comes at a time, each of them whole.
    @Test func ofASonataOneWholeMovementComes() throws {
        Library.given = try Self.library([Made(movements: [12, 7, 20])])
        let pages = try (0..<3).map { try Library.wholes.page($0, in: MusicKey(rawValue: 7), asPrinted: true) }
        #expect(pages.map(\.sheet.bars.count) == [12, 7, 20])
        #expect(pages.map(\.name) == ["movement 1", "movement 2", "movement 3"])
        #expect((0..<3).map(Library.wholes.id) == ["a:whole", "a:whole from 12", "a:whole from 19"])
    }

    /// As the page of a piece plays it, by the same switch.
    @Test(arguments: [(true, 12, 1), (false, 8, 0)]) func repeatsArePlayedAsTheSwitchSays(_ asPrinted: Bool, _ bars: Int, _ ways: Int) throws {
        let own = try sitting([Made(movements: [8], repeated: 1...4)], "\"playing\":{\"asPrinted\":\(asPrinted)}"), first = try #require(own.reader.passages.first)
        #expect(try sheet(first).bars.count == bars)
        #expect(first.ways.count == ways)
    }

    /// It stands in the key that is asked for, as an extract does, and the singer's notes go with it.
    @Test func itComesInTheKeyThatIsAskedFor() throws {
        Library.given = try Self.library([Made(movements: [4, 4], singer: 72)])
        let page = try Library.wholes.page(1, in: MusicKey(rawValue: 9), asPrinted: true)
        #expect(page.sheet.sharps(at: 0) == 2)
        #expect(page.sheet.bars[0].voices[0].events.map { $0.pitches.map(\.key) } == [[62], [64], [66], [67]])
        #expect(page.sung.map(\.key) == [74, 74, 74, 74])
        #expect(page.sung.map(\.start) == [0, 1920, 3840, 5760])
    }

    /// Extracts stay as they are: with the switch off none of these comes.
    @Test func withoutTheSwitchExtractsCome() throws {
        Library.given = try Self.library([Made()])
        let own = try Sitting(.keys, #"{"autoKeys":false,"levelHigh":100}"#)
        #expect(!own.reader.passages.isEmpty && own.reader.passages.allSatisfy { !$0.id.contains("whole") && ($0.music?.sheet.bars.count ?? 9) <= 4 })
    }

    // MARK: How long it may be

    /// Three minutes at first; the smallest and the largest value. One that takes just as long as is set still comes.
    @Test(arguments: [(nil, ["a", "b", "c"]), (30, ["a"]), (150, ["a", "b"]), (1800, ["a", "b", "c", "d", "e"])] as [(Int?, [String])]) func nothingLongerThanIsSetComes(_ most: Int?, _ there: [String]) throws {
        var settings = Settings()
        if let most { settings.wholeMost = most }
        let all = zip(["a", "b", "c", "d", "e", "f"], [30.0, 150, 180, 180.1, 1800, 1800.1]).map { Made(id: $0, style: $0, seconds: $1) }
        #expect(Shelf(wholes: settings, seen: [], try Self.library(all)).styles.sorted() == there)
    }
    /// With each bar once a piece takes less time.
    @Test(arguments: [(true, []), (false, ["Classical"])] as [(Bool, [String])]) func theRepeatsCountAsTheyArePlayed(_ asPrinted: Bool, _ there: [String]) throws {
        var settings = Settings()
        settings.playing.asPrinted = asPrinted
        #expect(Shelf(wholes: settings, seen: [], try Self.library([Made(seconds: 200, once: 110)])).styles == there)
    }
    @Test(arguments: [(30, "0.5 minutes"), (60, "1 minute"), (180, "3 minutes"), (210, "3.5 minutes"), (1800, "30 minutes")]) func theLimitIsSaidInMinutes(_ seconds: Int, _ words: String) { #expect(Settings.said(seconds: seconds) == words) }

    /// The value is tapped and another one typed, in minutes as it stands there; what lies outside is not taken.
    @Test(arguments: [("5", 300), ("0.5", 30), ("2.25", 135), ("30", 1800), ("31", 180), ("0.4", 180)]) func theLimitIsTyped(_ typed: String, _ seconds: Int) throws {
        Library.given = try Self.library([Made()])
        try OpenMenu().set("Longest whole piece", typed, "Sight reading")
        #expect(Store.shared.settings.wholeMost == seconds)
    }
    /// Behind the info button: how long they may be by the setting.
    @Test(arguments: [(180, "up to 3 minutes at full tempo"), (90, "up to 1.5 minutes at full tempo")]) func theGuideTellsHowLongTheyAre(_ most: Int, _ words: String) throws {
        Library.given = try Self.library([Made()])
        var settings = Settings()
        settings.wholeMost = most
        let text = try #require(Guide.about(.keys, settings).rows.first { $0.head == "Whole pieces" }?.text)
        #expect(text.contains(words), "\(text)")
    }

    /// The page says so, and nothing begins.
    @Test func wherePiecesAreAllTooLongNothingBegins() throws {
        let own = try sitting([Made(seconds: 300)])
        #expect(own.reader.passages.isEmpty && own.reader.phase == .stopped)
        #expect(own.settings.lacksWhole == "No whole piece of up to 3 minutes is among what you chose to read.")
    }

    // MARK: How hard it is

    /// A piece for each level, from the easiest to the hardest: the one comes that is as hard as is asked for.
    @Test(arguments: 1...10) func aPieceOfEachLevelComes(_ level: Int) throws {
        let own = try sitting((1...10).map { Made(id: "level \($0)", level: Double($0)) }, levels: (10 * level, 10 * level))
        #expect(own.reader.passages.first?.id == "level \(level):whole")
    }
    /// Who begins to read has whole little pieces of sixteen bars: a line, the same, another one, the first once more.
    @Test(arguments: [0.0, 0.3, 0.5, 0.7, 0.9]) func theFirstStepsAreWholePieces(_ level: Double) {
        let own = FirstSteps(level: level, key: MusicKey(rawValue: 7), seed: 3, isWhole: true), bars = own.sheet.bars.map(\.voices), line = FirstSteps(level: level, key: MusicKey(rawValue: 7), seed: 3)
        #expect(bars.count == 16)
        #expect(Array(bars[0..<4]) == line.sheet.bars.map(\.voices) && bars[0..<4] == bars[4..<8] && bars[0..<4] == bars[12..<16] && bars[0..<4] != bars[8..<12])
        #expect(own.sheet.bars.dropFirst().allSatisfy { $0.time == nil })
        #expect(FirstSteps.isOne(own.id) && own.id != line.id)
    }

    /// What is read worse than extracts of the same level comes easier, and extracts stay where they were but for the one level of the reader.
    @Test func wholePiecesHaveALevelBesideThatOfExtracts() {
        let course = Course(.keys, Settings(), scratch.appending(path: UUID().uuidString))
        course.move(to: 5)
        for number in 0..<12 {
            let level = course.level("Folk", whole: number % 2 == 0)
            course.played(extract: "\(number)", style: "Folk", level: level, course.path[0], share: number % 2 == 0 ? 0.6 : 0.95, staves: [0.9, 0.9], alone: false, whole: number % 2 == 0)
        }
        #expect(course.level("Folk") > course.level("Folk", whole: true) + 0.5, "\(course.level("Folk")), whole \(course.level("Folk", whole: true))")
    }

    // MARK: On few keys

    /// What does not lie on the keyboard waits; on 88 keys both come.
    @Test(arguments: [(25, ["narrow:whole"]), (88, ["narrow:whole", "wide:whole"])] as [(Int, Set<String>)]) func onFewKeysOnlyWhatLiesOnThemComes(_ keys: Int, _ there: Set<String>) throws {
        let own = try sitting([Made(id: "narrow"), Made(id: "wide", right: 84, left: 36)], "\"keyCount\":\(keys),\"once\":true")
        var came: Set<String> = []
        own.hand.go(Clock.now + 150) { came.formUnion(own.reader.passages.map(\.id)); return false }
        #expect(came == there)
    }

    // MARK: How it goes on

    /// Played as written it is right to its last bar, and only then the next one is there.
    @Test func playedAsWrittenItIsRight() throws {
        let own = try sitting([Made(id: "a", movements: [10]), Made(id: "b", movements: [10])])
        own.hand.go(Clock.now + 30)
        #expect(own.reader.passages.count == 1)
        #expect(try own.report("% right").hasPrefix("100% right"))
        #expect(Set(own.reader.passages.map(\.id)) == ["a:whole", "b:whole"])
    }

    /// Below the target the same piece stays, whole: in free tempo, then once more in time.
    @Test func whatWasBelowTheTargetComesAgainWhole() throws {
        let own = try sitting([Made(id: "a", movements: [6]), Made(id: "b", movements: [6])]), first = try #require(own.reader.passages.first)
        own.hand.change = { number, tick, _, hit in number == 0 && tick % 1920 >= 960 ? [] : [hit] }
        _ = try own.report("% right")
        // The round in time joins the page as the one in free tempo begins.
        try own.until { $0.reader.passages.count > 2 }
        #expect(own.reader.passages.map(\.id) == [first.id, first.id, first.id])
        #expect(own.reader.passages.map(\.isPractice) == [false, true, false])
        #expect(try own.reader.passages.map { try sheet($0).bars.count } == [6, 6, 6])
    }

    // MARK: Drawn beside the main thread

    /// What is to be drawn waits until the test lets it be drawn.
    @MainActor private final class Held {
        private(set) var all: [@Sendable () -> Void] = []
        init() { PageDrawing.runs = { [unowned self] in all.append($0) } }
        func draw() { let own = all; all = []; own.forEach { $0() } }
    }

    /// The page answers while the first piece is drawn: nothing has ended meanwhile, and then the piece begins.
    @Test(arguments: [false, true]) func theFirstPieceBeginsOnceItIsDrawn(_ isFree: Bool) throws {
        let held = Held(), own = try sitting([Made(movements: [9])], "\"readsFree\":\(isFree)")
        #expect(own.reader.passages.isEmpty && own.reader.phase == .stopped && !own.reader.isAtEnd && held.all.count == 1)
        held.draw()
        #expect(own.reader.phase == .playing)
        #expect(try own.reader.passages.map { try sheet($0).bars.count } == [9])
    }

    /// Paused meanwhile, it stands ready and begins when it is told to; told before it is drawn, it begins then.
    @Test(arguments: [false, true]) func pausedWhileItIsDrawnItStandsReady(_ goesOn: Bool) throws {
        let held = Held(), own = try sitting([Made()])
        own.reader.hold()
        if goesOn { own.reader.start(own.settings, waiting: false) }
        held.draw()
        #expect(own.reader.phase == (goesOn ? .playing : .ready))
        #expect(own.reader.passages.count == 1)
    }

    /// Whoever leaves the page before the piece is drawn finds nothing begun.
    @Test func leftWhileItIsDrawnNothingBegins() throws {
        let held = Held(), own = try sitting([Made()])
        own.reader.stop()
        held.draw()
        #expect(own.reader.passages.isEmpty && own.reader.phase == .stopped && own.reader.isAtEnd)
        own.reader.start(own.settings, waiting: false)
        held.draw()
        #expect(own.reader.passages.count == 1 && own.reader.phase == .playing)
    }

    /// After the last answer the next one is drawn, and the session goes on with it.
    @Test(arguments: [false, true]) func theNextPieceComesOnceItIsDrawn(_ isFree: Bool) throws {
        let held = Held(), own = try sitting([Made(id: "a", movements: [4]), Made(id: "b", movements: [4])], "\"once\":true,\"readsFree\":\(isFree)")
        held.draw()
        try own.until { _ in held.all.count == 1 }
        own.hand.go(Clock.now + 3)
        #expect(own.reader.passages.count == 1 && own.reader.phase == .playing && held.all.count == 1)
        held.draw()
        try own.until { $0.reader.playing == 1 }
        #expect(Set(own.reader.passages.map(\.id)) == ["a:whole", "b:whole"])
        #expect(own.reader.phase == .playing)
    }

    /// The same after the player's own verdict.
    @Test func afterTheVerdictTheNextPieceComesOnceItIsDrawn() throws {
        let held = Held(), own = try sitting([Made(id: "a", movements: [4]), Made(id: "b", movements: [4])], #""once":true,"verdictEverywhere":true"#)
        held.draw()
        try own.until { $0.reader.verdict.isOpen }
        for _ in 0..<4 where own.reader.verdict.isOpen { own.reader.verdict.act([.yes, .confirm, .goOn]) }
        #expect(own.reader.passages.count == 1 && own.reader.phase == .paused && held.all.count == 1)
        held.draw()
        #expect(own.reader.passages.count == 2 && own.reader.playing == 1 && own.reader.phase == .playing)
    }

    /// Skipped, or called too hard: the next one is drawn and counted off.
    @Test(arguments: [nil, .hard, .easy] as [Level?]) func aPieceThatIsSkippedGivesItsPlaceToOneThatIsDrawn(_ level: Level?) throws {
        let held = Held(), own = try sitting([Made(id: "a", movements: [6]), Made(id: "b", movements: [6])])
        held.draw()
        own.hand.go(Clock.now + 6)
        own.reader.skip(level)
        #expect(own.reader.passages.count == 1 && own.reader.phase != .stopped && held.all.count == 1)
        held.draw()
        #expect(own.reader.passages.count == 2 && own.reader.playing == 1 && own.reader.phase == .playing)
    }

    /// Whatever is pressed while the next one is drawn finds it there, once.
    @Test(arguments: ["pause", "skip", "settings"]) func aButtonPressedMeanwhileFindsThePiece(_ button: String) throws {
        let held = Held(), own = try sitting([Made(id: "a", movements: [4]), Made(id: "b", movements: [4]), Made(id: "c", movements: [4])], #""once":true"#)
        held.draw()
        try own.until { _ in held.all.count == 1 }
        switch button {
        case "pause": own.reader.pause()
        case "skip": own.reader.skip()
        default:
            var settings = own.settings
            settings.tempo += 10
            own.reader.adopt(settings)
        }
        #expect(own.reader.passages.count == 2, "\(own.reader.passages.map(\.id))")
        #expect(own.reader.phase == (button == "pause" ? .paused : .playing))
        held.draw()
        try own.until { $0.reader.playing >= 1 || $0.reader.phase == .paused }
        #expect(Set(own.reader.passages.map(\.id)).count == own.reader.passages.count, "\(own.reader.passages.map(\.id))")
    }

    /// One whose score does not lie on the keys, though its record says so, gives its place to another; where none is left it ends, and says so.
    @Test func whatDoesNotFitOnceItIsDrawnGivesItsPlaceToAnother() throws {
        let held = Held(), own = try sitting([Made(id: "a", higher: 24), Made(id: "b")], "\"keyCount\":25")
        for _ in 0..<2 { held.draw() }
        #expect(own.reader.passages.map(\.id) == ["b:whole"])
        let other = try sitting([Made(id: "a", higher: 24)], "\"keyCount\":25")
        var ends = 0
        other.reader.onEnd = { ends += 1 }
        for _ in 0..<2 { held.draw() }
        #expect(other.reader.passages.isEmpty && other.reader.isAtEnd && ends == 1)
    }

    /// In free tempo each place that went wrong comes once more by itself, no longer than an extract.
    @Test(arguments: [([3], [3..<4]), ([2, 3, 5], [2..<6]), ([0, 9], [0..<1, 9..<10]), ([0, 1, 2, 3, 4, 5], [0..<4, 4..<6]), ([], [])] as [([Int], [Range<Int>])]) func thePlacesThatWentWrong(_ failed: [Int], _ places: [Range<Int>]) {
        #expect(SightReader.places(failed) == places)
    }

    /// Once a piece was read whole, its extracts are no new music.
    @Test func itsExtractsAreReadWithIt() throws {
        let extracts = Library.shared, work = extracts.work(0).id, other = extracts.works.first { $0.id != work }!.id
        let wholes = try Self.library([Made(id: work), Made(id: other, movements: [4, 4])])
        #expect(wholes.parts(of: "\(work):whole").count == extracts.extracts.count { extracts.works[$0.work].id == work })
        #expect(wholes.parts(of: "\(other):whole").isEmpty)
    }

    /// The whole score of any piece, also of one that is too long to come.
    @Test func theScoreOfAPieceIsFoundByItsName() throws {
        Library.given = try Self.library([Made(id: "ms-1", movements: [3]), Made(id: "ms-2", movements: [30, 40], seconds: 6000)])
        #expect(Library.whole(of: "ms-2")?.bars.count == 70)
        #expect(Library.whole(of: "ms-3") == nil)
    }

    /// A tempo that the score has and no page shows holds from its bar on: a slow beginning does not make the whole movement slow.
    @Test func aTempoThatNoPageShowsHolds() throws {
        Library.given = try Self.library([Made(tempos: ["0": 30, "4": 200])])
        let sheet = try #require(Library.whole(of: "a"))
        #expect([0, 3, 4, 7].map(sheet.speed) == [30, 30, 200, 200])
        #expect(try Library.wholes.page(0, in: MusicKey(rawValue: 7), asPrinted: true).sheet.bars.count == 8)
    }

    /// The bar that an extract names, where the score counts its upbeat as 1, and where the second half of a bar has no number.
    @Test(arguments: [(nil, 5, 4), ([[1, 1]], 5, 5), ([[1, 0], [9, 9]], 8, 7), ([[1, 0], [9, 9]], 9, 9)] as [([[Int]]?, Int, Int)]) func theBarOfAnExtractIsFound(_ numbers: [[Int]]?, _ number: Int, _ place: Int) throws {
        #expect(try Self.library([Made(movements: [12], numbers: numbers)]).bar(number, of: "a") == place)
    }

    /// Each movement of a file can count its bars from 1 again: then the line of the extract tells which bar is meant.
    @Test(arguments: [(0, 4), (7, 16), (8, 4)]) func theBarIsFoundInItsMovement(_ line: Int, _ place: Int) throws {
        #expect(try Self.library([Made(movements: [12, 12], places: ["7": 16])]).bar(5, line: line, of: "a") == place)
    }

    /// In a key in which it goes over the end of the piano it does not come, even where nothing else is there.
    @Test func whereItDoesNotLieOnThePianoItDoesNotCome() throws {
        #expect(try sitting([Made(lacks: [0])]).reader.passages.isEmpty)
        #expect(try sitting([Made(lacks: [1])]).reader.passages.first?.id == "a:whole")
    }

    // MARK: Automatic practice

    private func course(_ settings: Settings = Settings()) -> Course {
        let course = Course(.keys, settings, scratch.appending(path: UUID().uuidString))
        course.move(to: 4)
        return course
    }
    private func next(_ course: Course, _ turns: Turns, _ settings: Settings = Settings()) -> Practice.Need? {
        Rota(courses: [.keys: course], all: [.keys: course], turns: turns, settings: settings, without: []).start(.reading, strict: 0)
    }

    /// Over some days both have the same time, in time and in free tempo, though a whole piece takes four times as long.
    @Test func extractsAndWholePiecesHaveTheSameTime() throws {
        Library.given = try Self.library([Made()])
        let course = course(), turns = Turns(isKept: false), today = course.today()
        for _ in 0..<40 {
            let need = try #require(next(course, turns)), part = try #require(need.part)
            turns.begin(.reading, Rota.line(need), need.area.id, isNew: true, today)
            turns.spend(need.area.readsWhole ? 480 : 120, .reading, today, part: part)
        }
        for (extracts, wholes) in [("", Area.pieces), (Area.free, Area.freePieces)] {
            #expect(turns.time(extracts) > 0 && abs(turns.time(extracts) - turns.time(wholes)) <= 480, "\(turns.reading)")
        }
    }
    /// Half of a session of five minutes is over: a whole piece in time, which takes some ten, is not begun any more; one in free tempo still is.
    @Test func lateInASessionNoLongPieceBegins() throws {
        Library.given = try Self.library([Made()])
        let course = course(), turns = Turns(isKept: false), today = course.today()
        for part in ["", Area.free] { turns.spend(100, .reading, today, part: part) }
        turns.begin(.reading, "transposing", "transposing", isNew: true, today)
        let session = try #require(turns.sessions(today).last), rota = Rota(courses: [.keys: course], all: [.keys: course], turns: turns, settings: Settings(), without: [])
        #expect(rota.follow(session, 150, most: 300, but: nil) { Rota.usual["keys \($0.part ?? "")"] ?? 120 }?.part == Area.freePieces)
    }
    /// Both whole pieces wait and are too long for the rest of the session: extracts come until its five minutes are about over, and the page counts on them.
    @Test(arguments: [(200, ""), (220, ""), (250, Area.free), (280, nil)] as [(Double, String?)]) func anExtractFillsTheRestOfASession(_ spent: Double, _ wanted: String?) throws {
        Library.given = try Self.library([Made()])
        let course = course(), turns = Turns(isKept: false), today = course.today()
        for part in ["", Area.free] { turns.spend(100, .reading, today, part: part) }
        turns.begin(.reading, "transposing", "transposing", isNew: true, today)
        let session = try #require(turns.sessions(today).last), rota = Rota(courses: [.keys: course], all: [.keys: course], turns: turns, settings: Settings(), without: [])
        func time(_ need: Practice.Need) -> Double { ["": 147, Area.free: 52, Area.pieces: 600, Area.freePieces: 240][need.part ?? ""]! }
        #expect(rota.follow(session, spent, most: 300, but: nil, length: time)?.part == wanted)
        let own = Practice.Need(subject: .keys, part: "", kind: .free, strength: 0, reason: "", last: 0)
        #expect(rota.shortest(.reading, after: own, but: nil, length: time) == 52)
    }
    /// The time of eight days ago no longer counts.
    @Test func theTimeIsSharedOverAWeek() {
        let turns = Turns(isKept: false)
        turns.spend(600, .reading, 10, part: Area.pieces)
        turns.spend(60, .reading, 16, part: "")
        #expect(turns.time(Area.pieces) == 600)
        turns.spend(60, .reading, 17, part: "")
        #expect(turns.time(Area.pieces) == 0 && turns.time("") == 120)
    }
    /// What the player switches off does not come, and the other kind has its turns.
    @Test(arguments: [(["keys.pieces", "keys.free pieces"], ["", "free"]), (["keys", "keys.free"], ["pieces", "free pieces"])] as [([String], Set<String>)]) func anAreaThatIsOffDoesNotCome(_ off: [String], _ there: Set<String>) throws {
        Library.given = try Self.library([Made()])
        var settings = Settings()
        (settings.leavesAreas, settings.practiceWithoutAreas) = (true, Set(off))
        let course = course(settings), turns = Turns(isKept: false)
        var came: Set<String> = []
        for _ in 0..<8 {
            let need = try #require(next(course, turns, settings))
            came.insert(need.part ?? "all")
            turns.begin(.reading, Rota.line(need), need.area.id, isNew: true, course.today())
            turns.spend(100, .reading, course.today(), part: need.part)
        }
        #expect(came == there)
    }
    /// Where no whole piece can come, extracts do, and the time is counted as theirs.
    @Test(arguments: [Area.pieces, Area.freePieces]) func extractsComeWhereNoWholePieceIsThere(_ part: String) throws {
        Library.given = try Self.library([Made(seconds: 300)])
        let (reader, _, _, _) = session(.keys, Settings())
        reader.course.move(to: 4)
        reader.course.focus(on: part)
        reader.start(Settings(), waiting: false)
        #expect(!reader.isWhole && !reader.passages.isEmpty && reader.passages.allSatisfy { !$0.id.contains("whole") })
        #expect(reader.isFree == (part == Area.freePieces))
        #expect(reader.course.readingArea == (part == Area.freePieces ? Area.free : ""))
    }
    /// The check-up asks with extracts, whatever is chosen.
    @Test func theCheckUpStaysWithExtracts() throws {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        Library.given = try Self.library([Made()])
        let reader = try Sitting(.keys, #"{"readsWhole":true}"#).reader
        try #require(reader.isCheckUp && !reader.passages.isEmpty)
        #expect(!reader.isWhole && reader.passages.allSatisfy { !$0.isWholePiece })
    }
    /// Once the check-up is over, whole pieces come as is set.
    @Test func afterTheCheckUpWholePiecesCome() throws {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        Library.given = try Self.library((1...10).map { Made(id: "level \($0)", level: Double($0)) })
        let own = try Sitting(.keys, #"{"readsWhole":true}"#)
        try #require(own.reader.isCheckUp)
        own.hand.go(Clock.now + 1200) { own.reader.passages.contains(where: \.isWholePiece) }
        #expect(!own.reader.isCheckUp && own.reader.passages.last?.isWholePiece == true)
    }
}
