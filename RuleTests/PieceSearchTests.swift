import CoreGraphics
import Foundation
import Testing

/// A collection as small as a test needs it, packed as the app's own (Identify.swift): one key after the other, 0.4 s apart.
struct Searched {
    var id = "", composer = "", title = "", source = 2
    let keys: [Int]

    static func file(_ pieces: [Searched]) -> URL {
        func number(_ value: Int) -> Data { withUnsafeBytes(of: UInt32(value).littleEndian) { Data($0) } }
        let file = scratch.appending(path: UUID().uuidString + ".notes")
        do {
            let names = try (Data(pieces.map { "\($0.id)\t\($0.composer)\t\($0.title)\t\($0.source)" }.joined(separator: "\n").utf8) as NSData).compressed(using: .lzma) as Data
            // 60: a step of 0.4 s; 128: the first key of a chord, and one in the top voice.
            let packed = try pieces.map { one in try [one.keys.map { _ in UInt8(60 | 128) }, one.keys.map { UInt8($0 | 128) }].map { try (Data($0) as NSData).compressed(using: .zlib) as Data } }
            var all = Data("IDN1".utf8) + number(names.count) + number(pieces.count) + number(pieces.count) + number(0) + names
            for (place, one) in pieces.enumerated() { for value in [place, one.keys.count, one.keys.count, packed[place][0].count, packed[place][1].count] { all += number(value) } }
            for own in packed { all += own[0] + own[1] }
            try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
            try all.write(to: file)
        } catch { Issue.record(error) }
        return file
    }

    /// Keys that no other number has in this order.
    static func tune(_ number: Int, _ count: Int = 60) -> [Int] {
        var own = number * 7919 + 17
        return (0..<count).map { _ in own = (own * 1_103_515_245 + 12345) & 0x7fff_ffff; return 50 + (own >> 16) % 29 }
    }

    /// Two pieces of a sonata and a waltz that are in the list, one whose number the list does not have and whose name is not checked, and two versions of one tune.
    static let usual = [
        Searched(id: "beethoven-op27-2", composer: "Beethoven", title: "Moonlight", keys: tune(1)),
        Searched(id: "chopin-waltz", composer: "Chopin", title: "Waltz", keys: tune(2)),
        Searched(id: "somebody-song", composer: "Somebody", title: "A Song", source: 0, keys: tune(3)),
        Searched(composer: "Nobody", title: "First version", keys: tune(4)), Searched(composer: "Nobody", title: "Second version", keys: tune(4)),
        Searched(id: "bach-bwv772", composer: "Bach", title: "Invention", keys: tune(5))
    ]
    static let list = made(composers: [["name": "Beethoven", "given": "Ludwig van"], ["name": "Chopin", "given": "Frédéric"], ["name": "Bach", "given": "Johann Sebastian"]], works: [
        ["id": "beethoven-op27", "c": 0, "t": "Two Sonatas", "n": "Op. 27"],
        ["id": "beethoven-op27-2", "c": 0, "t": "Piano Sonata No. 14", "n": "Op. 27 No. 2", "of": "Two Sonatas", "play": 8, "read": 7],
        ["id": "chopin-waltz", "c": 1, "t": "Waltz in A minor", "play": 3.5],
        ["id": "bach-bwv772", "c": 2, "t": "Invention No. 1", "n": "BWV 772"], ["id": "bach-bwv772-a", "c": 2, "t": "Invention No. 1, with triplets"],
        ["id": "bach-bwv999", "c": 2, "t": "Prelude in C minor", "n": "BWV 999"]
    ])
}

@MainActor extension PieceSearch {
    static func usual() -> PieceSearch { PieceSearch(Searched.file(Searched.usual), Searched.list) }

    /// Strikes them one after the other, as the page gives them on.
    func strike(_ keys: [Int], from time: Double = 100) {
        for (step, key) in keys.enumerated() { for (isDown, after) in [(true, 0.0), (false, 0.3)] { self.key(key, isDown, time + 0.4 * Double(step) + after) } }
    }
    /// What is looked for is found, or is not there: of a picture first its notes, then the piece.
    func found() async { for _ in 0..<2 { await work?.value } }
    func play(_ keys: [Int], more: Bool = false) async {
        record(more: more)
        strike(keys)
        stop()
        await found()
    }
    var titles: [String] { matches.map { piece($0).title } }
    /// A picture with these words above the music and these keys in it.
    func show(_ words: [String], _ keys: [Int]) async {
        look { .init(count: 1, words: { words }, sheet: { _ in Self.sheet(keys) }) }
        await found()
    }
    /// Quarters, four in a bar.
    static func sheet(_ keys: [Int]) -> Sheet {
        let names = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"], notes = keys.map { "\(names[$0 % 12])\($0 / 12 - 1):4" }
        return RuleTests.sheet([(0, stride(from: 0, to: notes.count, by: 4).map { notes[$0..<min($0 + 4, notes.count)].joined(separator: " ") }.joined(separator: " | "))])
    }
}

/// "What is this piece?": some of it is played or photographed, and the piece is found.
@MainActor struct PieceSearchTests {
    init() {
        begin()
        (Log.on, Log.lines, Log.kept) = (true, [], [])
        try? FileManager.default.removeItem(at: .applicationSupportDirectory.appending(path: "known.json"))
        search = .usual()
    }
    private let search: PieceSearch

    // MARK: Played

    /// From anywhere in it.
    @Test func aPieceThatIsPlayedIsFound() async {
        search.record(more: false)
        #expect(search.phase == .recording)
        search.strike(Array(Searched.tune(2)[10..<50]))
        search.stop()
        #expect(search.phase == .searching)
        await search.found()
        #expect(search.phase == .done && search.likely == 1 && search.titles.first == "Waltz" && search.named == nil && search.problem == nil)
        #expect(search.titles.count > 1, "the others stand below")
    }

    @Test func aTuneThatIsNotThereIsNotLikely() async {
        await search.play(Searched.tune(9, 40))
        #expect(search.phase == .done && search.likely == 0 && !search.matches.isEmpty)
    }

    @Test(arguments: [0, 1]) func withoutNotesNothingIsFound(_ count: Int) async {
        await search.play(Searched.tune(2, count))
        #expect(search.phase == .done && search.matches.isEmpty && search.hasNotes == (count > 0))
    }

    /// Nine keys are too few; with the next ones after them it is found.
    @Test func whatIsPlayedAfterwardsIsAdded() async {
        await search.play(Searched.tune(2, 9))
        #expect(search.likely == 0)
        await search.play(Array(Searched.tune(2)[9..<49]), more: true)
        #expect(search.heard.notes.count == 49 && search.likely == 1 && search.titles.first == "Waltz")
    }

    /// The results of before stay in sight until there are new ones.
    @Test func whileMoreIsPlayedTheResultsStay() async {
        await search.play(Searched.tune(2))
        search.record(more: true)
        #expect(search.titles.first == "Waltz" && search.likely == 1)
    }

    @Test func anotherPieceBeginsAnew() async {
        await search.show(["Ludwig van Beethoven", "Sonate Op. 27 Nr. 2"], [])
        #expect(search.named != nil && search.problem != nil)
        search.record(more: false)
        #expect(search.named == nil && search.problem == nil && search.matches.isEmpty && search.origin == .keys && search.heard.notes.isEmpty)
        search.strike(Searched.tune(2))
        search.stop()
        await search.found()
        #expect(search.titles.first == "Waltz" && search.likely == 1 && search.heard.notes.count == 60)
        search.record(more: false)
        #expect(search.matches.isEmpty && search.likely == 0 && search.heard.notes.isEmpty)
    }

    @Test func keysCountOnlyWhileItRecords() async {
        search.strike([60, 62, 64])
        #expect(search.heard.notes.isEmpty)
        await search.play(Searched.tune(2, 20))
        search.strike([60, 62, 64])
        #expect(search.heard.notes.count == 20)
    }

    /// The keyboard goes, or the page is told to stop, while nothing is recorded.
    @Test func withoutARecordingThereIsNothingToStop() {
        search.stop()
        #expect(search.phase == .empty && search.work == nil)
    }

    /// A key that was still held when it stopped does not last until the next go.
    @Test func aKeyThatIsHeldAtTheEndEndsWithIt() {
        search.record(more: false)
        search.key(60, true, 100)
        search.stop()
        search.record(more: true)
        search.key(60, false, 200)
        #expect(search.heard.notes.map(\.length) == [0.1])
    }

    /// Recorded again while it still searched: what the first go had is not shown.
    @Test func aSearchThatIsBrokenOffShowsNothing() async {
        search.record(more: false)
        search.strike(Searched.tune(2))
        search.stop()
        let old = search.work
        search.record(more: false)
        await old?.value
        #expect(search.phase == .recording && search.matches.isEmpty && search.likely == 0)
    }

    /// The same for one that begins while another is under way.
    @Test func onlyTheLastSearchCounts() async {
        await search.play(Searched.tune(2))
        search.everyKey()
        let old = search.work
        search.name("own-1", "Mine", "")
        #expect(old?.isCancelled == true)
        await search.found()
        #expect(search.phase == .done && search.titles.first == "Mine")
    }

    // MARK: In another key

    @Test func inAnotherKeyItIsFoundInAllKeys() async {
        await search.play(Searched.tune(2).map { $0 + 3 })
        #expect(search.likely == 0 && !search.isEveryKey)
        search.everyKey()
        #expect(search.isEveryKey)
        await search.found()
        #expect(search.likely == 1 && search.titles.first == "Waltz" && search.matches.first?.shift == -3, "\(search.likely) likely: \(search.matches.map { "\($0.piece) \($0.shift) \($0.worth)" })")
        // The next one is looked for as it is played.
        await search.play(Searched.tune(2).map { $0 + 3 })
        #expect(search.likely == 0 && !search.isEveryKey)
    }

    @Test(arguments: [-6, 6]) func asFarAsSixHalfStepsAway(_ shift: Int) async {
        await search.play(Searched.tune(2).map { $0 + shift })
        search.everyKey()
        await search.found()
        #expect(search.titles.first == "Waltz" && search.matches.first?.shift == -shift)
    }

    // MARK: Named by the player

    /// Not found: it gets a name, and is found at once and after a new start of the app.
    @Test func aNameIsKeptForTheNextSearch() async {
        let own = Searched.tune(9, 40)
        await search.play(own)
        search.name("own-1", "Mine", "Myself")
        await search.found()
        #expect(search.likely == 1 && search.titles.first == "Mine" && search.piece(search.matches[0]).id == "own-1" && search.piece(search.matches[0]).composer == "Myself")
        #expect(search.piece(search.matches[0]).source == .checked)
        #expect(Known.read().map(\.title) == ["Mine"])
        let next = PieceSearch.usual()
        await next.play(Array(own[5..<35]))
        #expect(next.likely == 1 && next.titles.first == "Mine")
        #expect(next.notes(next.matches[0]).map(\.key) == Array(own[5..<35]), "it is heard as it was played")
    }

    @Test func twoThatWereNamed() async {
        for (number, title) in [(8, "One"), (9, "Two")] {
            await search.play(Searched.tune(number))
            search.name("own-\(number)", title, "")
            await search.found()
        }
        #expect(Known.read().map(\.title) == ["One", "Two"])
        for (number, title) in [(8, "One"), (9, "Two")] {
            await search.play(Searched.tune(number))
            #expect(search.titles.first == title)
        }
    }

    @Test func withoutNotesThereIsNothingToName() async {
        await search.play([])
        search.name("own-1", "Mine", "")
        #expect(search.known.isEmpty && Known.read().isEmpty && search.phase == .done)
    }

    /// By what was read of the picture, not by what was played before it.
    @Test func aPictureIsNamedByItsOwnNotes() async {
        await search.play(Searched.tune(2))
        await search.show([], Searched.tune(9))
        #expect(search.hasNotes)
        search.name("own-1", "Mine", "")
        await search.found()
        #expect(search.titles.first == "Mine" && search.origin == .picture && search.known.first?.notes.map { Int($0[1]) } == Searched.tune(9))
    }

    // MARK: A picture

    @Test func aPictureIsRead() async {
        await search.play(Searched.tune(3))
        search.everyKey()
        await search.found()
        search.look { .init(count: 1, words: { [] }, sheet: { _ in PieceSearch.sheet(Searched.tune(2)) }) }
        #expect(search.phase == .reading(0) && search.origin == .picture && search.matches.isEmpty && search.likely == 0 && search.heard.notes.isEmpty && !search.isEveryKey)
        await search.found()
        #expect(search.phase == .done && search.likely == 1 && search.titles.first == "Waltz" && search.named == nil && search.problem == nil)
    }

    /// Of two pages each is a half; it does not go back where a page tells it late.
    @Test func howFarTheReadingIs() async {
        var shares: [PieceSearch.Phase] = []
        search.look { [search] in .init(count: 2, words: { [] }, sheet: { progress in
            for (page, share) in [(0, 0.5), (1, 0), (0, 0.9), (1, 0.5)] {
                #expect(progress(page, share))
                await Waiting.shared.others()
                shares.append(search.phase)
            }
            return Sheet()
        }) }
        await search.found()
        #expect(shares == [.reading(0.25), .reading(0.5), .reading(0.5), .reading(0.75)])
        #expect(search.phase == .done)
    }

    /// What a reading tells after its page was left does not bring it back.
    @Test func aReadingThatIsLeftTellsNothing() async {
        search.look { [search] in .init(count: 1, words: { [] }, sheet: { progress in
            search.leave()
            _ = progress(0, 0.5)
            await Waiting.shared.others()
            return PieceSearch.sheet(Searched.tune(2))
        }) }
        await search.work?.value
        #expect(search.phase == .empty && search.matches.isEmpty && !search.hasNotes)
    }

    @Test func aPictureWithoutMusic() async {
        await search.show([], [])
        #expect(search.phase == .done && search.problem == "No music was found in the picture." && search.matches.isEmpty && !search.hasNotes)
        await search.show([], Searched.tune(2))
        #expect(search.problem == nil)
    }

    /// The reader fails: the words are looked at all the same.
    @Test func aPictureThatCannotBeRead() async {
        search.look { .init(count: 1, words: { ["Beethoven", "Op. 27 No. 2"] }, sheet: { _ in throw CocoaError(.fileReadCorruptFile) }) }
        await search.found()
        #expect(search.named?.work.id == "beethoven-op27-2" && search.named?.fits == false && search.named?.match == nil && search.problem == "No music was found in the picture.")
        #expect(Log.lines.contains { $0.contains("ERROR picture not read") })
    }

    // MARK: The words above the music

    /// Both say the same piece: it stands once, above the others.
    @Test func wordsAndMusicThatAgree() async {
        await search.show(["L. van Beethoven", "Opus 27 Nr. 2"], Searched.tune(1))
        #expect(search.named?.work.id == "beethoven-op27-2" && search.named?.fits == true && search.named?.match?.score ?? 0 > 0.9)
        #expect(search.likely == 0 && !search.titles.contains("Moonlight") && !search.matches.isEmpty)
    }

    @Test func wordsThatTheMusicDoesNotSupport() async {
        await search.show(["L. van Beethoven", "Opus 27 Nr. 2"], Searched.tune(2))
        #expect(search.named?.work.id == "beethoven-op27-2" && search.named?.fits == false)
        #expect(search.likely == 1 && search.titles.first == "Waltz")
    }

    /// The words name the whole set and the music one piece of it, or the other way round: the one that says which piece it is counts.
    @Test(arguments: [(["Beethoven", "Two Sonatas, Op. 27"], 1, "beethoven-op27-2"), (["J. S. Bach", "BWV 772"], 5, "bach-bwv772")]) func theOneThatSaysWhichPieceOfASet(_ words: [String], _ tune: Int, _ id: String) async {
        await search.show(words, Searched.tune(tune))
        #expect(search.named?.work.id == id && search.named?.fits == true && search.named?.match != nil)
    }

    /// In the collection stands the piece, in the words the version of it.
    @Test func aVersionThatTheWordsName() async {
        let search = PieceSearch(Searched.file([Searched(id: "bach-bwv77", title: "The piece", keys: Searched.tune(5)), Searched(id: "bach-bwv7", title: "Another", keys: Searched.tune(6))]), made(composers: [["name": "Bach"]], works: [
            ["id": "bach-bwv77", "c": 0, "t": "All of it"], ["id": "bach-bwv77-op3", "c": 0, "t": "A part of it"]
        ]))
        await search.show(["Bach", "Op. 3"], Searched.tune(5))
        #expect(search.named?.work.id == "bach-bwv77-op3" && search.named?.fits == true && search.matches.count <= 1)
    }

    /// "bwv77" is no part of "bwv7".
    @Test func aNumberThatOnlyBeginsLikeAnother() async {
        let search = PieceSearch(Searched.file([Searched(id: "bach-bwv77", title: "Another", keys: Searched.tune(5))]), made(composers: [["name": "Bach"]], works: [["id": "bach-bwv7", "c": 0, "t": "The one"], ["id": "bach-bwv77", "c": 0, "t": "Another"]]))
        await search.show(["Bach", "BWV 7"], Searched.tune(5))
        #expect(search.named?.work.id == "bach-bwv7" && search.named?.fits == false && search.titles == ["Another"] && search.likely == 1)
    }

    /// Looked for in every key, what the words said stays.
    @Test func theWordsStayForTheSearchInEveryKey() async {
        await search.show(["L. van Beethoven", "Opus 27 Nr. 2"], Searched.tune(1).map { $0 + 2 })
        #expect(search.named?.fits == false)
        search.everyKey()
        await search.found()
        #expect(search.named?.work.id == "beethoven-op27-2" && search.named?.fits == true && search.named?.match?.shift == -2)
    }

    // MARK: The page is left

    @Test func leftItBeginsAnew() async {
        await search.play(Searched.tune(2))
        search.leave()
        #expect(search.phase == .empty && search.matches.isEmpty && search.identifier == nil)
        await search.play(Searched.tune(2))
        #expect(search.titles.first == "Waltz", "the collection is read again")
    }

    @Test func leftWhileItSearches() async {
        search.record(more: false)
        search.strike(Searched.tune(2))
        search.stop()
        let old = search.work
        search.leave()
        await old?.value
        #expect(search.phase == .empty && search.matches.isEmpty && search.identifier == nil)
    }

    /// What was looked for before says nothing while a picture is read.
    @Test func aPictureEndsTheSearchBeforeIt() async {
        search.record(more: false)
        search.strike(Searched.tune(2))
        search.stop()
        let old = search.work
        search.look { .init(count: 1, words: { [] }, sheet: { _ in try await Clock.wait(1000); return Sheet() }) }
        await old?.value
        #expect(search.phase == .reading(0) && search.matches.isEmpty)
        search.leave()
    }

    /// The page was left while it recorded: what comes later goes on a second after it, however long the pause was.
    @Test func recordingGoesOnAfterAPause() {
        search.record(more: false)
        search.key(60, true, 100)
        search.key(60, false, 100.5)
        search.leave()
        search.record(more: true)
        search.key(62, true, 500)
        #expect(search.heard.notes.map(\.time) == [0, 1.5])
    }

    /// A key that was held at "Stop" ended there: struck again later, it does not reach into what was added.
    @Test func aKeyHeldAtStopEndsThere() {
        search.record(more: false)
        search.key(60, true, 100)
        search.stop()
        search.record(more: true)
        search.key(62, true, 200)
        search.key(60, true, 201)
        #expect(search.heard.notes.map(\.key) == [60, 62, 60])
        #expect(search.heard.notes[0].length == 0.1)
    }

    @Test func withoutACollection() async {
        let search = PieceSearch(nil, Searched.list)
        await search.play(Searched.tune(2))
        #expect(search.phase == .done && search.problem == "This copy of the app has no collection to search." && search.matches.isEmpty)
    }

    /// To be tried again on the Mac: notes, and what was found.
    @Test func theNotesAreKeptBesideTheLog() async throws {
        await search.play(Searched.tune(2, 30))
        let kept = try #require(Log.kept.last), own = try #require(JSONSerialization.jsonObject(with: kept.data) as? [String: Any])
        let notes = try #require(own["notes"] as? [[Double]]), matches = try #require(own["matches"] as? [String])
        #expect(Log.kept.count == 1 && kept.name == "search.json" && own["isPage"] as? Bool == false && own["time"] != nil)
        #expect(notes.map { Int($0[1]) } == Searched.tune(2, 30) && abs(notes[1][0] - 0.4) < 0.001 && abs(notes[0][2] - 0.3) < 0.001)
        #expect(matches.count == 5 && matches[0].contains("chopin-waltz"))
    }

    // MARK: What is read of a page

    /// Of the upper part, from the top and from the left; notes that were taken for letters are none.
    @Test func linesOfText() {
        func line(_ text: String, _ x: Double, _ y: Double, _ confidence: Float = 1) -> (text: String, confidence: Float, box: CGRect) { (text, confidence, CGRect(x: x, y: y, width: 0.2, height: 0.03)) }
        let found = KnownPiece.lines([line("Composer", 0.7, 0.9), line("Title", 0.4, 0.95), line("Opus", 0.1, 0.9), line("d d J", 0.2, 0.92, 0.3), line("Half", 0.2, 0.8, 0.5), line("In the music", 0.2, 0.55), line("Just in", 0.2, 0.58)])
        #expect(found.map(\.text) == ["Title", "Opus", "Composer", "Half", "Just in"])
        #expect(abs(found[0].y - 0.02) < 0.0001 && found[0].x == 0.4 && found[0].height == 0.03)
    }

    /// The notes of the second page have their places below the first, also where a page has no picture.
    @Test func pagesStandBelowEachOther() throws {
        let context = CGContext(data: nil, width: 2, height: 3, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0), image = try #require(context?.makeImage())
        #expect(KnownPiece.pictures([(image, 100), (nil, 50), (image, 70), (image, 10)]).map(\.top) == [0, 150, 220])
        #expect(KnownPiece.pictures([]).isEmpty)
    }

    @Test func withoutAShelfThereIsNoTypedScore() { #expect(KnownPiece.score("chopin-waltz", in: nil) == nil) }
}

/// The page of "What is this piece?": what it offers, which pieces stand where, what is heard and what comes on the player's list.
@MainActor struct IdentifyDeskTests {
    private let search: PieceSearch, mine: Repertoire, desk: IdentifyDesk, player = Player()
    init() {
        begin()
        try? FileManager.default.removeItem(at: .applicationSupportDirectory.appending(path: "known.json"))
        search = .usual()
        mine = Repertoire(scratch.appending(path: UUID().uuidString), Searched.list)
        desk = IdentifyDesk(search, mine)
    }
    private func titles(_ matches: ArraySlice<Identifier.Match>?) -> [String] { matches?.map { desk.row($0).title } ?? [] }

    // MARK: In time with the piece

    private func found(_ notes: [Identifier.Note], _ known: [[Identifier.Note]]) throws -> [Identifier.Match] {
        try #require(Identifier(Searched.file([Searched(title: "Another one", keys: Searched.tune(8))]))).find(notes, known: known.map(Identifier.Score.init)).filter { $0.piece < 0 }
    }
    /// One key after the other, each at its time.
    private func line(_ keys: [Int], _ time: (Int) -> Double) -> [Identifier.Note] { keys.enumerated().map { .init(time: time($0), key: $1, length: 0.1) } }

    /// Two pieces have the same keys, one evenly, the other long and short in turn: how it was played tells them apart, in any tempo.
    @Test(arguments: [0.2, 0.4, 0.5, 1.5]) func theRhythmTellsTwoPiecesApart(_ step: Double) throws {
        let keys = Searched.tune(7, 40), even = line(keys) { 0.4 * Double($0) }, limping = line(keys) { 0.4 * Double($0) + ($0 % 2 == 0 ? 0 : 0.25) }
        let evenly = try found(line(keys) { step * Double($0) }, [limping, even]), unevenly = try found(line(keys) { step / 0.4 * limping[$0].time }, [limping, even])
        #expect(evenly.map(\.piece) == [-2, -1] && evenly.allSatisfy { $0.score > 0.99 }, "the keys are all there in both")
        #expect(unevenly.map(\.piece) == [-1, -2])
    }

    /// A chord that is struck one key after the other, in an even tempo, is as good as one struck at once.
    @Test func brokenChordsAreInTime() throws {
        let low = Searched.tune(7, 30), chords = low.enumerated().flatMap { step, key in [0, 15].map { Identifier.Note(time: 0.5 * Double(step), key: key + $0, length: 0.3) } }
        let broken = low.enumerated().flatMap { step, key in [0, 15].map { Identifier.Note(time: 0.5 * Double(step) + Double($0) / 150, key: key + $0, length: 0.3) } }
        #expect(try #require(found(broken, [chords]).first).worth > 0.99)
        #expect(try #require(found(chords, [chords]).first).worth > 0.99)
    }

    // MARK: What it offers

    @Test func beforeAnythingIsPlayed() {
        #expect(desk.hint == "Play some of the piece, from anywhere, as long as you like. 40 notes or more work best. For a picture, the first lines of the music are enough.")
        #expect(desk.begin == "Record" && !desk.goesOn)
        desk.record(more: false, player)
        #expect(desk.hint == nil && search.phase == .recording)
    }

    /// What was played can go on or begin anew; what was photographed only begins anew.
    @Test func afterSomethingWasPlayed() async {
        await search.play(Searched.tune(2, 9))
        #expect(desk.begin == "Start over" && desk.goesOn && desk.hint == nil)
        desk.record(more: true, player)
        #expect(search.heard.notes.count == 9)
        desk.record(more: false, player)
        #expect(search.heard.notes.isEmpty)
        await search.show([], Searched.tune(2))
        #expect(desk.begin == "Record" && !desk.goesOn)
    }

    /// What was played until the keyboard went is looked for.
    @Test func theKeyboardGoes() async {
        desk.record(more: false, player)
        search.strike(Searched.tune(2))
        desk.keyboard(isGone: false)
        #expect(search.phase == .recording)
        desk.keyboard(isGone: true)
        await search.found()
        #expect(titles(desk.likely?.matches) == ["Waltz in A minor"])
    }

    // MARK: What it may be

    @Test func oneThatIsLikely() async {
        await search.play(Searched.tune(2))
        #expect(desk.likely?.title == "Likely" && titles(desk.likely?.matches) == ["Waltz in A minor"])
        #expect(desk.others?.title == "Unlikely from here on" && desk.others?.matches.count == search.matches.count - 1 && !titles(desk.others?.matches).contains("Waltz in A minor"))
        #expect(desk.advice == nil && !desk.offersEveryKey && !desk.isTooFew && desk.heading == nil)
    }

    @Test func twoThatAreLikely() async {
        await search.play(Searched.tune(4))
        #expect(desk.likely?.title == "Likely, the best first" && Set(titles(desk.likely?.matches)) == ["First version", "Second version"])
    }

    @Test func noneThatIsLikely() async {
        await search.play(Searched.tune(9))
        #expect(desk.likely == nil && desk.others?.title == "Not certain, the best first" && desk.others?.matches.count == search.matches.count && desk.offersEveryKey && !desk.isTooFew)
        desk.everyKey(player)
        await search.found()
        #expect(!desk.offersEveryKey, "it was done")
    }

    @Test(arguments: [0, 1]) func tooFewNotes(_ count: Int) async {
        await search.play(Searched.tune(2, count))
        #expect(desk.isTooFew && desk.others == nil && desk.likely == nil && !desk.offersEveryKey)
    }

    @Test(arguments: [(1, "1 note is few. Record more, or play one to hear whether it is the piece."), (39, "39 notes are few. Record more, or play one to hear whether it is the piece."),
                      (40, "None of them fits well: the piece may be missing here, as most film and pop music is. Play one to hear the passage that fits best.")])
    func whatToDoWhereNothingFits(_ count: Int, _ advice: String) async {
        await search.play(Searched.tune(9, count))
        #expect(desk.advice == advice)
    }

    @Test func aPictureThatNothingFits() async {
        await search.show([], Searched.tune(9, 20))
        #expect(desk.advice == "None of them fits well: the piece may be missing here, as most film and pop music is.")
    }

    /// The words above the music name the piece; where the music says the same, nothing more is asked.
    @Test func byTheHeading() async throws {
        await search.show(["Beethoven", "Op. 27 No. 2"], Searched.tune(1))
        let heading = try #require(desk.heading)
        #expect(heading.says == "The music fits too." && heading.row.id == "beethoven-op27-2" && heading.row.title == "Piano Sonata No. 14, Op. 27 No. 2" && heading.row.composer == "Ludwig van Beethoven" && heading.row.match != nil && heading.row.warning == nil)
        #expect(heading.row.detail == "Two Sonatas · to play 8.0 · to read 7.0")
        #expect(desk.likely == nil && desk.advice == nil && !desk.offersEveryKey && desk.others?.title == "Unlikely from here on")
        await search.show(["Beethoven", "Op. 27 No. 2"], [])
        #expect(desk.heading?.says == "Only the words say so: the music was not recognised." && desk.heading?.row.match == nil)
        #expect(desk.isTooFew && desk.advice != nil)
    }

    /// Only the one by the heading is there, and its music fits: nothing is missing.
    @Test func onlyTheOneByTheHeading() async {
        let search = PieceSearch(Searched.file([Searched.usual[0]]), Searched.list), desk = IdentifyDesk(search, mine)
        await search.show(["Beethoven", "Op. 27 No. 2"], Searched.tune(1))
        #expect(desk.heading?.says == "The music fits too." && desk.others == nil && !desk.isTooFew)
    }

    /// Of the list with its words, of the collection alone with a warning where nobody looked at its name, and one that the player named.
    @Test func whatARowSays() async {
        await search.play(Searched.tune(2))
        let waltz = desk.row(search.matches[0])
        #expect(waltz.id == "chopin-waltz" && waltz.title == "Waltz in A minor" && waltz.more == "Frédéric Chopin · to play 3.5" && waltz.warning == nil && waltz.match?.piece == search.matches[0].piece)
        await search.play(Searched.tune(3))
        let song = desk.row(search.matches[0])
        #expect(song.id == OwnPiece.id("A Song", "Somebody") && song.title == "A Song" && song.more == "Somebody" && song.warning == "The name is not checked")
        await search.play(Searched.tune(9))
        search.name("own-7", "Mine", "")
        await search.found()
        let own = desk.row(search.matches[0])
        #expect(own.id == "own-7" && own.title == "Mine" && own.more == "" && own.warning == nil)
    }

    // MARK: Heard

    @Test func thePassageIsHeardUntilItsEnd() async throws {
        await search.play(Searched.tune(2, 20))
        desk.play(search.matches[0], player)
        let notes = try #require(player.performed.last?.notes)
        #expect(desk.playing == search.matches[0].piece && notes.map(\.key) == Searched.tune(2, 20) && notes[0].on == 0 && abs(notes[1].on - 0.4) < 0.01 && abs(notes[0].off - 0.4) < 0.01)
        await go(7)
        #expect(desk.playing != nil)
        await go(2)
        #expect(desk.playing == nil)
    }

    @Test func tappedAgainItStops() async {
        await search.play(Searched.tune(2))
        let (own, stops) = (search.matches[0], player.stops)
        desk.play(own, player)
        desk.play(own, player)
        #expect(desk.playing == nil && player.performed.count == 1 && player.stops == stops + 1)
    }

    /// Another one takes its place, and the end of the first says nothing of it.
    @Test func anotherOneIsHeard() async {
        await search.play(Searched.tune(4, 20))
        desk.play(search.matches[0], player)
        await go(5)
        desk.play(search.matches[1], player)
        #expect(desk.playing == search.matches[1].piece && player.performed.count == 2)
        await go(5)
        #expect(desk.playing == search.matches[1].piece)
        await go(5)
        #expect(desk.playing == nil)
    }

    @Test func whatCannotBePlayedDoesNotCountAsHeard() async {
        await search.play(Searched.tune(2))
        player.problem = CocoaError(.fileNoSuchFile)
        desk.play(search.matches[0], player)
        #expect(desk.playing == nil)
    }

    /// The piano is silent while something is played, photographed, named or looked for anew, and no piece counts as heard then.
    @Test(arguments: ["record", "picture", "leave"]) func whatIsHeardStops(_ what: String) async {
        await search.play(Searched.tune(2))
        desk.play(search.matches[0], player)
        let stops = player.stops
        switch what {
        case "record": desk.record(more: true, player)
        case "picture": desk.show(player) { .init(count: 1, words: { [] }, sheet: { _ in Sheet() }) }
        default: desk.disappear(player)
        }
        #expect(desk.playing == nil && player.stops == stops + 1)
    }

    @Test func theCameraTheNameAndEveryKeyAreSilent() async {
        await search.play(Searched.tune(9))
        desk.photograph(player)
        #expect(player.stops == 1 && desk.showsCamera)
        desk.askName(player)
        #expect(player.stops == 2 && desk.isNaming)
        desk.everyKey(player)
        #expect(player.stops == 3 && search.isEveryKey)
    }

    @Test func thePictureOfTheCameraIsRead() async {
        desk.photograph(player)
        desk.show(player) { .init(count: 1, words: { [] }, sheet: { _ in PieceSearch.sheet(Searched.tune(2)) }) }
        #expect(!desk.showsCamera && search.phase == .reading(0))
        await search.found()
        #expect(titles(desk.likely?.matches) == ["Waltz in A minor"])
    }

    // MARK: The player's list

    /// Added with what the list knows, told at the top, and off the list again.
    @Test func aPieceOfTheListIsAdded() async {
        await search.play(Searched.tune(2))
        let row = desk.row(search.matches[0])
        #expect(desk.state(row) == nil && desk.told == nil)
        desk.add(row)
        #expect(mine.all.map(\.id) == ["chopin-waltz"] && mine.all[0].level == 3.5 && desk.told?.title == "Waltz in A minor" && desk.state(row) == "Want to play")
        desk.undo()
        #expect(mine.all.isEmpty && desk.told == nil && desk.state(row) == nil)
    }

    @Test func aPieceThatTheListLacksIsAdded() async {
        await search.play(Searched.tune(3))
        desk.add(desk.row(search.matches[0]))
        #expect(mine.all.map(\.title) == ["A Song"] && mine.all[0].composer == "Somebody" && desk.told?.title == "A Song")
    }

    @Test func theLineAtTheTopOpensThePiece() async {
        await search.play(Searched.tune(2))
        desk.add(desk.row(search.matches[0]))
        desk.open()
        #expect(desk.opened == "chopin-waltz" && desk.told != nil)
    }

    /// Taken off the list on its own page, it is told no more, and there is nothing to undo.
    /// Undone is undone: the line does not come back when the piece comes on the list another way.
    @Test func afterUndoTheLineStaysAway() {
        desk.name(nil, "My tune", "Myself")
        desk.undo()
        #expect(mine.all.isEmpty)
        mine.put(OwnPiece(id: OwnPiece.id("My tune", "Myself"), title: "My tune", composer: "Myself"))
        #expect(desk.told == nil)
    }

    @Test func undoneElsewhere() async {
        desk.undo()
        await search.play(Searched.tune(2))
        desk.add(desk.row(search.matches[0]))
        mine.remove("chopin-waltz")
        #expect(desk.told == nil)
    }

    @Test func aNameAsItIsWritten() async {
        await search.play(Searched.tune(9))
        desk.name(nil, "Mine", "Myself")
        await search.found()
        #expect(mine.all.map(\.title) == ["Mine"] && mine.all[0].composer == "Myself" && desk.told?.title == "Mine" && search.titles.first == "Mine")
    }

    @Test func aNameOfTheList() async {
        await search.play(Searched.tune(9))
        desk.name(Searched.list["bach-bwv999"], "", "")
        await search.found()
        #expect(mine.all.map(\.id) == ["bach-bwv999"] && desk.told?.title == "Prelude in C minor, BWV 999" && search.known.map(\.composer) == ["Johann Sebastian Bach"] && desk.row(search.matches[0]).id == "bach-bwv999")
    }

    // MARK: The page

    /// Its results are there again after a look at a piece, and gone when the page was left.
    @Test func whatStaysWhenThePageGoes() async {
        await search.play(Searched.tune(2))
        desk.isBelow = true
        desk.disappear(player)
        #expect(search.phase == .done && !search.matches.isEmpty)
        desk.appear()
        desk.disappear(player)
        #expect(search.phase == .empty && search.matches.isEmpty)
    }

    /// Searched for from three letters on, with the composer.
    @Test func theNameIsLookedUpInTheList() {
        #expect(PieceName(title: " Wa ").found(in: Searched.list).isEmpty)
        #expect(PieceName(title: " Wal ").found(in: Searched.list).map(\.id) == ["chopin-waltz"])
        #expect(PieceName(title: "Invention", composer: "Bach").found(in: Searched.list).first?.id == "bach-bwv772")
        #expect(PieceName(title: " Mine ", composer: " Myself  ").written == ("Mine", "Myself"))
    }
}
