import Foundation
import Testing

/// "What to read": which styles, composers and collections stand there, which of them are on, and how much of each is left to read.
@MainActor struct ReadingRowsTests {
    init() { begin() }

    /// Two styles and one that the app has no place for; of Bach two collections, of each extract its level in tenths.
    private nonisolated static let music: [(style: String, composer: String, collection: String, levels: [Int])] = [
        ("Zydeco", "Chenier", "Songs", [10]), ("Folk", "Trad.", "Songs", [10, 10]), ("Baroque", "Bach", "Notebook", [12, 15, 60]), ("Baroque", "Bach", "Chorales", [40]), ("Baroque", "Handel", "Suites", [30]),
    ]
    /// A file of extracts as the app reads it: each of one bar, by its number, all in 4/4 but those of Handel.
    private static func library(_ music: [(style: String, composer: String, collection: String, levels: [Int])] = music, reach: Int = 0) throws -> Library {
        var rows = Data(), works: [[String: Any]] = []
        for (number, own) in music.enumerated() {
            works.append(["id": "w\(number)", "title": "A piece", "composer": own.composer, "style": own.style, "collection": own.collection, "kind": "Dance", "source": "", "licence": "", "offset": 0, "length": 0])
            for (bar, level) in own.levels.enumerated() {
                for short in [number, bar + 1, own.composer == "Handel" ? 2 : 0, bar] { rows += [UInt8(short % 256), UInt8(short / 256)] }
                rows += [1, UInt8(reach * 2), 0, own.composer == "Handel" ? 3 : 4, 4] + Array(repeating: UInt8(level * 5 / 2), count: 15)
            }
        }
        let names = try (JSONSerialization.data(withJSONObject: works) as NSData).compressed(using: .lzma) as Data
        func long(_ number: Int) -> Data { withUnsafeBytes(of: UInt32(number).littleEndian) { Data($0) } }
        let file = scratch.appending(path: "\(UUID().uuidString).scores")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        try (Data("SRB3".utf8) + long(rows.count / 28) + long(16 + rows.count) + long(names.count) + rows + names).write(to: file)
        return Library([file], halves: nil)
    }

    private func rows(_ settings: Settings = Settings(), _ library: Library? = nil, hasBook: Bool = false, read: [String] = []) throws -> ReadingRows {
        let course = session(.keys, settings).r.course
        for id in read { course.see(id) }
        var rows = ReadingRows()
        rows.count(settings, course, try library ?? Self.library(), hasBook: hasBook)
        return rows
    }
    private func row(_ id: String, _ rows: ReadingRows) throws -> ReadingRows.Row { try #require(rows.all.first { $0.id == id }, "\(rows.all.map(\.id))") }
    private func chosen(_ places: Set<String>?) -> Reading { var own = Reading(); own.chosen = places; return own }

    // MARK: Which rows stand there

    /// By the times they come from, and not by their letters; one that is not in that order comes last.
    @Test func atFirstOnlyTheStylesStandThere() throws {
        #expect(try rows().shown.map(\.title) == ["Baroque", "Folk", "Zydeco"])
    }
    @Test func theBookOfExercisesStandsAboveThemWhereThereIsOne() throws {
        let rows = try rows(hasBook: true), book = try #require(rows.shown.first)
        #expect(rows.shown.count == 4 && book.title == "Bach: BachScholar’s “Sight-Reading & Harmony”" && !book.opens && book.left == nil)
        #expect(book.places == ["Exercises/BachScholar/Sight-Reading & Harmony"])
    }
    @Test func anOpenStyleShowsItsComposersAndAnOpenComposerTheCollections() throws {
        var rows = try rows()
        rows.open = ["Baroque"]
        #expect(rows.shown.map(\.title) == ["Baroque", "Bach", "Handel", "Folk", "Zydeco"])
        rows.open = ["Baroque", "Baroque/Bach"]
        #expect(rows.shown.map(\.title) == ["Baroque", "Bach", "Chorales", "Notebook", "Handel", "Folk", "Zydeco"])
        #expect(rows.shown.map(\.depth) == [0, 1, 2, 2, 1, 0, 0])
        #expect(rows.shown.map(\.opens) == [true, true, false, false, true, true, true])
    }
    @Test func whatIsOpenInAFoldedStyleIsFoldedWithIt() throws {
        var rows = try rows()
        rows.open = ["Baroque/Bach"]
        #expect(rows.shown.map(\.title) == ["Baroque", "Folk", "Zydeco"])
    }
    @Test(arguments: [("Baroque", []), ("Bach", ["Baroque"]), ("Notebook", ["Baroque", "Baroque/Bach"]), ("Songs", ["Folk", "Folk/Trad.", "Zydeco", "Zydeco/Chenier"]), ("Nobody", []), (nil, [])] as [(String?, Set<String>)])
    func whatASearchLeadsToIsUnfolded(_ sought: String?, _ open: Set<String>) throws {
        var rows = try rows()
        rows.unfold(sought)
        #expect(rows.open == open)
    }

    // MARK: What is on

    private static let all: Set = ["Baroque/Bach/Notebook", "Baroque/Bach/Chorales", "Baroque/Handel/Suites", "Folk/Trad./Songs", "Zydeco/Chenier/Songs"]

    @Test func withEverythingChosenEachRowIsOn() throws {
        let rows = try rows()
        #expect(rows.all.count == 12 && rows.all.allSatisfy { rows.state($0, chosen(nil)) == .on })
        #expect(rows.all.allSatisfy { rows.state($0, chosen([])) == .off })
    }
    @Test(arguments: [("Baroque", "partly on"), ("Baroque/Bach", "partly on"), ("Baroque/Bach/Notebook", "on"), ("Baroque/Bach/Chorales", "off"), ("Baroque/Handel", "on"), ("Folk", "off")]) func aRowSaysWhatIsOnUnderIt(_ id: String, _ said: String) throws {
        let rows = try rows()
        #expect(rows.state(try row(id, rows), chosen(["Baroque/Bach/Notebook", "Baroque/Handel/Suites"])).rawValue == said)
    }
    @Test func aStyleIsTakenOutOfEverything() throws {
        let rows = try rows()
        #expect(rows.turned(try row("Baroque", rows), chosen(nil)).chosen == ["Folk/Trad./Songs", "Zydeco/Chenier/Songs"])
    }
    @Test func whatIsOffOrPartlyOnGoesOnWhole() throws {
        let rows = try rows()
        #expect(rows.turned(try row("Folk", rows), chosen([])).chosen == ["Folk/Trad./Songs"])
        #expect(rows.turned(try row("Baroque/Bach", rows), chosen(["Baroque/Bach/Notebook"])).chosen == ["Baroque/Bach/Notebook", "Baroque/Bach/Chorales"])
    }
    /// Then what a later version brings is on, too.
    @Test func theLastOneThatIsPutOnMakesItEverything() throws {
        let rows = try rows()
        #expect(rows.turned(try row("Folk", rows), chosen(Self.all.subtracting(["Folk/Trad./Songs"]))).chosen == nil)
        #expect(rows.turned(try row("Folk", rows), chosen(Self.all.subtracting(["Folk/Trad./Songs", "Zydeco/Chenier/Songs"]))).chosen != nil)
    }
    @Test func withoutTheBookItIsNotEverything() throws {
        let rows = try rows(hasBook: true)
        #expect(rows.turned(try row("Folk", rows), chosen(Self.all.subtracting(["Folk/Trad./Songs"]))).chosen == Self.all)
        #expect(rows.turned(try row("Exercises", rows), chosen(Self.all)).chosen == nil)
    }

    /// "Other pieces", whose composer no list knows, come where they are ticked, and only then.
    @Test func otherPiecesAreOffUntilTheyAreTicked() throws {
        let rows = try rows(Settings(), Self.library(Self.music + [(Reading.unknown, "Nobody", "Songs", [10])])), other = try row(Reading.unknown, rows), first = Reading()
        #expect(try rows.state(other, first) == .off && rows.state(row("Folk", rows), first) == .on)
        let all = rows.turned(other, first)
        #expect(all.chosen == nil && all.others == true && rows.state(other, all) == .on)
        #expect(rows.turned(other, all) == first)
    }

    // MARK: How much is left

    private func hard(_ low: Int, _ high: Int) -> Settings { var own = Settings(); (own.autoKeys, own.levelLow, own.levelHigh) = (false, low, high); return own }

    @Test(arguments: [("Baroque", "5 unread, 2 near your level"), ("Baroque/Bach", "4 unread, 2 near your level"), ("Baroque/Bach/Notebook", "3 unread, 2 near your level"), ("Baroque/Bach/Chorales", "1 unread, 0 near your level"), ("Folk", "2 unread, 2 near your level")])
    func eachRowSaysHowMuchIsLeft(_ id: String, _ said: String) throws {
        #expect(try row(id, rows(hard(10, 20))).left == said)
    }
    @Test func whatWasReadIsNotCounted() throws {
        let rows = try rows(hard(10, 20), read: ["w2:1-1", "w2:3-1"])
        #expect(try row("Baroque/Bach/Notebook", rows).left == "1 unread, 1 near your level")
        #expect(try row("Baroque", rows).left == "3 unread, 1 near your level")
    }
    @Test func allIsReadAndThatIsSaid() throws {
        #expect(try row("Zydeco", rows(read: ["w0:1-1"])).left == "0 unread, 0 near your level")
    }
    /// The level that is set by hand; one that is upside down takes the lower end alone.
    @Test(arguments: [(30, 40, 2), (60, 100, 1), (12, 12, 1), (70, 100, 0), (40, 10, 1)]) func nearIsWhatTheSetLevelsTake(_ low: Int, _ high: Int, _ near: Int) throws {
        #expect(try row("Baroque", rows(hard(low, high))).near == near)
    }
    /// At the start the easiest ones; what was read well lifts it.
    @Test func inAutomaticNearIsAroundTheReadersLevel() throws {
        let course = session(.keys, Settings()).r.course, library = try Self.library()
        var rows = ReadingRows()
        for number in 0..<60 { course.played(extract: "a\(number)", style: "Baroque", level: 7, course.path[0], share: 0.9, staves: [1, 1], alone: false) }
        let own = course.level("Baroque")
        rows.count(Settings(), course, library, hasBook: false)
        #expect(try own > 3 && row("Folk", rows).near == 0)
        #expect(try row("Baroque", rows).near == [1.2, 1.5, 6, 4, 3].filter { abs($0 - own) <= 0.5 }.count)
    }
    /// What is off is counted all the same: the numbers help to choose.
    @Test func theNumbersGoWithTheFiltersAndNotWithTheChoice() throws {
        var own = hard(10, 20)
        own.reading.chosen = []
        #expect(try row("Baroque", rows(own)).left == "5 unread, 2 near your level")
        own.reading.metres = ["3/4"]
        #expect(try row("Baroque", rows(own)).left == "1 unread, 0 near your level" && row("Folk", rows(own)).left == nil)
        (own.reading.metres, own.reading.marks) = ([], ["leaps"])
        #expect(try row("Baroque/Handel", rows(own)).unread == 1 && row("Baroque/Bach", rows(own)).left == nil)
    }

    // MARK: What is kept

    @Test func aSelectionIsKeptUnderItsName() {
        var own = Settings()
        own.readings = ["Mine": Reading()]
        own.reading.chosen = ["Folk/Trad./Songs"]
        own.keep(own.reading, as: "")
        #expect(own.readings == ["Mine": Reading()])
        own.keep(own.reading, as: "Folk")
        #expect(own.readings == ["Mine": Reading(), "Folk": own.reading])
        own.keep(own.reading, as: "Mine")
        #expect(own.readings["Mine"] == own.reading)
    }
    @Test func belowAListStandsThatNothingChosenIsAll() {
        #expect(Reading.foot(nil, []) == "None chosen: all of them." && Reading.foot("Such as leaps.", []) == "Such as leaps. None chosen: all of them.")
        #expect(Reading.foot("Such as leaps.", ["leaps"]) == "Such as leaps." && Reading.foot(nil, ["3/4"]) == "")
    }

    // MARK: Music for four voices

    /// The same bars come on two staves, on three, on four, and with the old clefs, each of them a level harder than the one before; no music is harder than 10. Other music has two staves.
    @Test(arguments: [(20, [2.0, 3, 4, 5]), (90, [9, 10, 10, 10]), (100, [10, 10, 10, 10])]) func fourVoicesComeOnMoreStaves(_ level: Int, _ levels: [Double]) throws {
        let library = try Self.library([("Four parts", "Nobody", "Parts", [level]), ("Hymns", "Nobody", "Hymns", [level])]), parts = try #require(library.styles["Four parts"]), hymns = try #require(library.styles["Hymns"])
        #expect(parts.map(library.id) == ["w0:1-1", "w0:1-1/3", "w0:1-1/4", "w0:1-1/c"] && hymns.map(library.id) == ["w1:1-1"])
        #expect(parts.map { library.level($0, sharps: 0) } == levels && hymns.map { library.level($0, sharps: 0) } == [levels[0]])
        #expect(parts.map { library.title($0) } == ["", ", on three staves", ", on four staves", ", on four staves with alto and tenor clefs"].map { "Nobody: A piece, bar 1" + $0 })
    }

    /// Who wants to read more staves gets them alone.
    @Test(arguments: [("three staves", ["w0:1-1/3"]), ("four staves", ["w0:1-1/4"]), ("alto and tenor clefs", ["w0:1-1/c"]), ("leaps", [])]) func theStavesAreChosen(_ mark: String, _ ids: [String]) throws {
        let library = try Self.library([("Four parts", "Nobody", "Parts", [20]), ("Hymns", "Nobody", "Hymns", [20])])
        var own = Reading()
        own.marks = [mark]
        #expect(own.extracts(of: library).values.joined().map(library.id) == ids)
    }

    // MARK: Names that are like another one

    /// The composers' names have signs in them: "AC/DC".
    @Test func aNameWithAStrokeStandsThereAsAnyOther() throws {
        var rows = try rows(Settings(), Self.library([("Pop and rock", "ABBA", "Hits", [10]), ("Pop and rock", "AC/DC", "MuseScore", [10])]))
        rows.open = ["Pop and rock"]
        #expect(rows.shown.map(\.title) == ["Pop and rock", "ABBA", "AC/DC"])
        rows.open.insert("Pop and rock/AC/DC")
        #expect(rows.shown.map(\.title) == ["Pop and rock", "ABBA", "AC/DC", "MuseScore"])
        rows.open = []
        rows.unfold("AC/DC")
        #expect(rows.open == ["Pop and rock"])
        rows.unfold("MuseScore")
        #expect(rows.open == ["Pop and rock", "Pop and rock/AC/DC"])
    }
    @Test func whatIsChosenIsSaidWithItsWholeName() {
        #expect(chosen(["Pop and rock/AC/DC/MuseScore"]).name([:], of: ["Pop and rock/AC/DC/MuseScore", "Pop and rock/ABBA/Hits"]) == "AC/DC")
        #expect(chosen(["Pop and rock/ABBA/Hits"]).name([:], of: ["Pop and rock/AC/DC/MuseScore", "Pop and rock/ABBA/Hits"]) == "ABBA")
    }
    /// "Robert Lowry" and "Robert Lowry D. D.": each with its own collections below it.
    @Test func theCollectionsStandUnderTheirComposer() throws {
        var rows = try rows(Settings(), Self.library([("Hymns", "Robert Lowry", "Gospel hymns", [10]), ("Hymns", "Robert Lowry D. D.", "Old hymns", [10])]))
        rows.open = ["Hymns", "Hymns/Robert Lowry"]
        #expect(rows.shown.map(\.title) == ["Hymns", "Robert Lowry", "Gospel hymns", "Robert Lowry D. D."])
    }

    /// What no hand of that width can play is not counted.
    @Test func whatTheHandDoesNotReachIsNotThere() throws {
        var settings = Settings()
        let wide = settings.handReach + 1
        #expect(try rows(settings, Self.library(reach: wide)).all.allSatisfy { $0.unread == 0 })
        settings.handReach = wide
        #expect(try row("Baroque", rows(settings, Self.library(reach: wide))).unread == 5)
    }

    // MARK: In Leaving notes out

    /// `read`: in Sight reading, `played`: here.
    private func spare(_ saved: String = "{}", read: [String] = [], played: [String] = [], hasBook: Bool = false) throws -> ReadingRows {
        let settings = try Settings(saved: Data(saved.utf8)), course = session(.spare, settings).r.course
        for id in read { try #require(course.reading).see(id) }
        for id in played { course.see(id) }
        var rows = ReadingRows()
        rows.count(settings, course, try Self.library(), hasBook: hasBook)
        return rows
    }
    @Test func thereItsOwnLevelsCount() throws {
        #expect(try row("Baroque", spare(#"{"autoSpare":false,"levelLow":90,"levelHigh":100,"spare":{"levelLow":10,"levelHigh":20}}"#)).left == "5 unread, 2 near your level")
        #expect(try row("Baroque", spare(#"{"autoSpare":false,"levelLow":90,"levelHigh":100,"spare":{"levelLow":40,"levelHigh":30}}"#)).left == "5 unread, 1 near your level")
    }
    /// By itself the pages are as hard as those of the first step that is not firm yet.
    @Test func byItselfTheyGoByTheStepThatIsLearned() throws {
        let course = session(.spare, Settings()).r.course, library = try Self.library([("Folk", "Trad.", "Songs", [14, 16, 24, 26])])
        var rows = ReadingRows()
        rows.count(Settings(), course, library, hasBook: false)
        #expect(try course.pageLevel(.first) == 2 && row("Folk", rows).left == "4 unread, 2 near your level")
    }
    /// Whether the other training goes by itself changes nothing.
    @Test(arguments: [Subject.keys, .spare]) func eachGoesByItsOwnMode(_ subject: Subject) throws {
        func near(_ isOwn: Bool, _ isOther: Bool) throws -> Int {
            var settings = Settings(), rows = ReadingRows()
            (settings.autoKeys, settings.autoSpare) = subject == .keys ? (isOwn, isOther) : (isOther, isOwn)
            (settings.levelLow, settings.levelHigh, settings.spare.levelLow, settings.spare.levelHigh) = (10, 60, 10, 60)
            rows.count(settings, session(subject, settings).r.course, try Self.library(), hasBook: false)
            return try row("Baroque", rows).near
        }
        #expect(try near(false, false) == 5 && near(false, true) == 5)
        #expect(try near(true, false) < 5 && near(true, true) == near(true, false))
    }
    @Test func whatWasReadInSightReadingIsReadThereToo() throws {
        #expect(try row("Baroque/Bach/Notebook", spare(read: ["w2:1-1"])).unread == 2 && row("Baroque/Bach/Notebook", spare(read: ["w2:1-1"], played: ["w2:2-1"])).unread == 1)
    }
    @Test func theBookOfExercisesIsNotForIt() throws {
        #expect(try spare(hasBook: true).shown.map(\.title) == ["Baroque", "Folk", "Zydeco"])
    }
}
