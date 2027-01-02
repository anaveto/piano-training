import Foundation
import Testing

/// Where one hand plays, the level is that of what it plays. "how is that level 1.0 to read there's literally a single note you're asked to play?" (the user, 1 January 2027). The Associated Board has each hand read by itself in its two easiest
/// grades, and both together from the third on (Piano Practical Grades 2027 & 2028, sight-reading parameters).
@MainActor struct OneHandLevelTests {
    init() { begin() }

    /// Of each extract the level of both hands, of the right and of the left alone, in the measure of the file; in a key with more signs each is a tenth harder for each sign.
    private nonisolated static let music: [(both: Int, right: Int, left: Int)] = [(40, 20, 30), (20, 20, 10), (60, 40, 20), (30, 0, 25)]

    /// A file of extracts as tools/sight-reading/one-hand.py leaves it. `says`: how many extracts its last part names.
    private static func library(hasHands: Bool = true, says: Int? = nil) throws -> Library {
        func long(_ number: Int) -> Data { withUnsafeBytes(of: UInt32(number).littleEndian) { Data($0) } }
        func packed(_ data: Data) throws -> Data { try (data as NSData).compressed(using: .lzma) as Data }
        func keys(_ tenths: Int) -> [UInt8] { (-7...7).map { tenths == 0 ? 0 : UInt8((Double(tenths + abs($0)) * 2.5).rounded()) } }
        var rows = Data()
        for (number, own) in music.enumerated() { rows += [UInt8(number), 0, 1, 0, 0, 0, 0, 0, 4, 0, 0, 4, 4] + keys(own.both) }
        let names = try packed(JSONSerialization.data(withJSONObject: music.indices.map { ["id": "w\($0)", "title": "A piece", "composer": "Bach", "style": "Baroque", "collection": "Notebook", "kind": "Dance", "source": "", "licence": "", "offset": 0, "length": 0] as [String: Any] }))
        var data = Data("SRB4".utf8) + long(music.count) + long(16 + rows.count) + long(names.count) + rows + names
        if hasHands { data += try Data("HND1".utf8) + long(says ?? music.count) + packed(Data(music.flatMap { keys($0.right) + keys($0.left) })) }
        let file = scratch.appending(path: "\(UUID().uuidString).scores")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        try data.write(to: file)
        return Library([file], halves: nil)
    }

    @Test(arguments: [(0, nil, 4.0), (0, 0, 2.0), (0, 1, 3.0), (3, 0, 2.3), (-7, 1, 3.7)] as [(Int, Int?, Double)])
    func aPageHasALevelForBothHandsAndForEachAlone(_ sharps: Int, _ hand: Int?, _ level: Double) throws {
        let own = try Self.library().level(0, sharps: sharps, hand: hand)
        #expect(abs(own - level) < 0.03)
    }

    /// A hand with hardly anything to do, a file without these levels, and one whose last part belongs to other extracts: the level of the page, and it says so.
    @Test func whereTheHandHasNoLevelItIsThatOfBothHands() throws {
        for (library, index) in [(try Self.library(), 3), (try Self.library(hasHands: false), 0), (try Self.library(says: 5), 0)] {
            #expect(library.extracts.count == 4 && !library.hasLevel(index, hand: 0))
            #expect(library.level(index, sharps: 0, hand: 0) == library.level(index, sharps: 0))
        }
        #expect(Scale.words(4, 0, isOwn: false) == "both hands: level 3.9 to read")
    }
    @Test func theLevelOfTheHandStandsThereWithoutAWordOfBoth() {
        #expect(Scale.words(4, 0, isOwn: true) == "level 3.9 to read" && Scale.words(4, nil, isOwn: false) == "level 3.9 to read")
    }

    /// Asked for level 2 in the measure of the file, a hand gets the pages where it has level 2 itself, whatever both have there.
    @Test(arguments: [(nil, [1]), (0, [0, 1]), (1, [2])] as [(Int?, [Int])])
    func whatComesIsAtTheLevelOfTheHandThatPlays(_ hand: Int?, _ expected: [Int]) throws {
        var shelf = Shelf(Reading(), try Self.library(), hasBook: false, seen: []), found: [Int] = []
        shelf.alone = hand
        let key = try #require(MusicKey(rawValue: 7))
        while let next = shelf.pop("Baroque", key: key, level: 1.95...2.05, slack: 0, .new) { found.append(next) }
        #expect(found.sorted() == expected)
    }

    /// "What to read" counts what is left at the level of the one who reads.
    @Test(arguments: [(2, 1), (0, 2), (1, 1)]) func whatIsLeftIsCountedByTheHandThatPlays(_ hands: Int, _ near: Int) throws {
        var settings = Settings(), rows = ReadingRows()
        (settings.autoKeys, settings.levelLow, settings.levelHigh, settings.options.hands) = (false, 20, 20, hands)
        rows.count(settings, session(.keys, settings).r.course, try Self.library(), hasBook: false)
        #expect(rows.all.first { $0.id == "Baroque" }?.near == near)
    }
}
