import Foundation
import Testing

/// The page of the music: which rows stand on it, what stands over and under an exercise in which state, and what can be done with it in a break.
@MainActor struct MusicRowsTests {
    init() { begin() }

    /// Major scales at 60, four beats between two of them, without a round before the first.
    private func scales(_ more: String = "") throws -> Sitting {
        try Sitting(.technique, #"{"autoTechnique":false,"gap":4,"gapSame":4,"push":{"firstTempo":60}\#(more),"technique":{"materials":["major"],"forms":["Scale or arpeggio"],"keys":[2,3,4,5,6,7,8,9,10,11,12],"tempo":60,"practice":"Off"}}"#)
    }
    /// Lines of the book for Sight reading, each once, four beats between two of them; six stand ready.
    private func sixLines() throws -> Sitting {
        var settings = try Settings(saved: Data(#"{"autoKeys":false,"gap":4,"gapSame":4}"#.utf8))
        (settings.reading.chosen, settings.once) = ([Reading.book], true)
        let own = Sitting(.keys, with: settings)
        own.reader.pause()
        own.reader.room = 6
        own.reader.resume()
        return own
    }
    private func passage(_ voices: [(Int, String)], _ settings: Settings = Settings(), hand: Int? = nil, caption: String? = nil) throws -> Passage {
        let music = sheet(voices), own = Passage(try music.engraved(theEngraver, tolerant: true).piece, settings, tempo: 60, hand: hand, caption: caption, extract: ("x", "", 1))
        own.bars = music.begins
        own.schedule(start: 100, tick: own.pace)
        return own
    }
    private func rows(_ own: Passage) -> [SightReader.Row] { own.piece.lines.enumerated().map { .init(id: $0, passage: own, line: $1, drawing: Drawing($1, of: own.piece), edges: $1.edges) } }
    private func page(_ reader: SightReader) -> MusicRows { .init(reader: reader) }

    // MARK: The count-off

    @Test func itStandsOverTheExerciseThatItCountsOff() throws {
        let own = try sixLines(), rows = own.reader.rows, second = try #require(rows.first { $0.id > 0 && $0.line.start == 0 })
        let count = try #require(page(own.reader).countOff(over: second, in: rows))
        #expect(count.beats == 4 && count.row.id == second.id - 1)
        #expect(page(own.reader).countOff(over: rows[0], in: rows) == nil)
        #expect(page(own.reader).countOff(under: rows[0]) == nil, "it stands there twice")
        own.reader.stop()
    }

    /// "I can't play this" in a check-up takes rows away that are drawn until the page is made anew: the exercise before is looked up among those that are drawn.
    @Test func overARowThatWasJustTakenAway() throws {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        let own = try Sitting(.harmony, #"{"heard":{}}"#)
        var taps = 0, fewer = 0
        while own.reader.isCheckUp, own.reader.phase != .stopped, taps < 25 {
            let drawn = own.reader.rows
            own.reader.pass()
            (taps, fewer) = (taps + 1, fewer + (own.reader.rows.count < drawn.count ? 1 : 0))
            #expect(drawn.allSatisfy { row in page(own.reader).countOff(over: row, in: drawn).map { $0.row.id == row.id - 1 } ?? true })
            own.hand.go(Clock.now + 1)
        }
        #expect(fewer > 0, "no row was taken away")
        own.reader.stop()
    }

    /// Over the settings of a training there is no room for it: the sign counts.
    @Test func besideTheSettingsOnlyTheSignCounts() throws {
        let own = try sixLines(), rows = own.reader.rows, small = MusicRows(reader: own.reader, isBesideSettings: true)
        #expect(rows.allSatisfy { small.countOff(over: $0, in: rows) == nil && small.countOff(under: $0) == nil })
        own.reader.stop()
    }

    @Test func withinAnExerciseNothingIsCounted() throws {
        let long = try passage([(0, Array(repeating: "C4:8 D4:8 E4:8 F4:8 G4:8 F4:8 E4:8 D4:8", count: 12).joined(separator: " | "))]), rows = rows(long), own = try scales()
        try #require(rows.count > 1)
        #expect(page(own.reader).countOff(over: rows[1], in: rows) == nil)
        own.reader.stop()
    }

    /// 29 December: "I can't play this" in a check-up ended the app. A row is drawn once more among those that stood there, while the reader has already taken some away.
    @Test func whatIsTakenOffThePageIsStillDrawn() throws {
        let own = try sixLines(), before = own.reader.rows
        own.reader.stop()
        own.reader.room = 0
        own.reader.start(own.settings, waiting: false)
        try #require(own.reader.rows.count < before.count)
        for row in before { #expect(page(own.reader).countOff(over: row, in: before).map { $0.row.id == row.id - 1 } ?? true) }
        own.reader.stop()
    }

    // MARK: The rows

    /// As many as there is height for, the present one at the top, and one more below the edge.
    @Test(arguments: [(100.0, 40.0, 4), (120, 40, 4), (121, 40, 5), (10, 40, 2), (0, 40, 1)]) func thePageIsFullOfRows(_ height: Double, _ high: Double, _ count: Int) throws {
        let own = try sixLines()
        try #require(own.reader.rows.count >= 5)
        let open = page(own.reader).open(height) { _ in high }
        #expect(open.first?.id == own.reader.current && open.count == count)
        own.reader.stop()
    }

    @Test func whereThereIsNoMoreMusicThePageEnds() throws {
        let own = try sixLines()
        #expect(page(own.reader).open(100_000) { _ in 40 }.map(\.id) == own.reader.rows.map(\.id))
        own.reader.stop()
    }

    /// A song as a page of numbers stands still while all of it has room; else the line that is played goes to the top, as everywhere.
    @Test(.enabled(if: LeadBook.shared.tunes.contains { $0.id == "ewld-1110" }, "this copy of the app has no songs"), arguments: [true, false]) func aPageOfNumbersStandsStill(_ hasRoom: Bool) throws {
        let own = try Sitting(.leads, #"{"once":true,"gap":2,"gapSame":2,"autoLeads":false,"leads":{"ways":["chart"],"keys":[-3],"tunes":["ewld-1110"],"tempo":180,"listens":false}}"#), reader = own.reader
        own.hand.go(Clock.now + 120) { reader.current > 0 }
        try #require(reader.current == 1 && page(reader).isChart(reader.rows[1]))
        let lines = Double(reader.rows.count { $0.passage === reader.rows[1].passage })
        #expect(page(reader).open(hasRoom ? 40 * lines : 40 * lines - 1) { _ in 40 }.first?.id == (hasRoom ? 0 : 1))
        own.reader.stop()
    }

    @Test func beforeItBeginsNothingStandsThere() {
        let reader = session(.technique, Settings()).r
        #expect(page(reader).open(500) { _ in 40 }.isEmpty)
    }

    /// Ten rows of a hundred have room on the page: so many exercises stand ready, and one more.
    @Test func noExerciseIsSeenToCome() throws {
        let own = try scales()
        own.reader.page = CGSize(width: 800, height: 1000)
        page(own.reader).provide { _ in 100 }
        let lines = Dictionary(grouping: own.reader.rows) { ObjectIdentifier($0.passage) }.values.map(\.count).min()!
        #expect(own.reader.room == [1: 11, 2: 6][lines])
        own.reader.stop()
    }

    /// The smallest exercise decides, by all its rows together.
    @Test func aLongExerciseTakesTheRoomOfItsRows() throws {
        let own = try scales()
        own.reader.page = CGSize(width: 800, height: 1000)
        page(own.reader).provide { _ in 1000 }
        #expect(own.reader.room == 2)
        own.reader.stop()
    }

    @Test func aPageThatIsNotLaidOutAsksForNothing() throws {
        let own = try scales(), before = own.reader.room
        page(own.reader).provide { _ in 100 }
        #expect(own.reader.room == before)
        own.reader.stop()
    }

    /// When the last note of a row was played the page moves: the row at the top goes up and the others with it, each right under the one before.
    @Test(arguments: [(2, [0, 120, 320, 410]), (2.25, [-30, 90, 290, 380]), (3, [nil, 0, 200, 290]), (3.5, [nil, -100, 100, 190])] as [(Double, [Double?])])
    func whileThePageMovesNoRowCoversAnother(_ top: Double, _ tops: [Double?]) {
        #expect(MusicRows.tops([(2, 120), (3, 200), (4, 90), (5, 160)], at: top) == tops)
    }

    /// Notes and chords by ear shows a row over its settings, where the page is low: with the lower staff, and as large as the room lets it.
    @Test func besideTheSettingsBothStavesAreSeen() throws {
        let own = try sixLines(), small = MusicRows(reader: own.reader, isBesideSettings: true), rest = 40.0
        func high(_ width: Double) -> Double { own.reader.rows.map { Double($0.line.height) * width / (Drawing.margin + own.reader.width) + rest }.max()! }
        func width(_ page: MusicRows, _ height: Double) -> Double { page.width(CGSize(width: 1040, height: height), size: 100) { _ in rest } }
        let whole = high(1000)
        #expect(width(small, whole + 1) == 1000)
        #expect(abs(high(width(small, 0.8 * whole)) - 0.8 * whole) < 0.01, "the lower staff is cut, or there was room for more")
        #expect(width(small, 0.1 * whole) == 500, "too small to be read")
        #expect(width(page(own.reader), 0.8 * whole) == 1000, "the page of its own scrolls")
        own.reader.stop()
    }

    // MARK: The heading

    @Test func onlyTheFirstLineHasTheHeading() throws {
        let long = try passage([(0, Array(repeating: "C4:8 D4:8 E4:8 F4:8 G4:8 F4:8 E4:8 D4:8", count: 12).joined(separator: " | "))]), rows = rows(long), own = try scales()
        try #require(rows.count > 1)
        #expect(page(own.reader).hasHeading(rows[0]) && !page(own.reader).hasHeading(rows[1]))
        own.reader.stop()
    }

    /// A movement that goes on without a break: its name stands there in a break only.
    @Test func whatGoesOnHasItsHeadingInABreak() throws {
        let next = try passage([(0, "C4:1")]), own = try scales(), row = rows(next)[0]
        next.goesOn = true
        own.hand.go(Clock.now + 30) { own.reader.phase == .playing }
        #expect(!page(own.reader).hasHeading(row))
        own.reader.pause()
        #expect(page(own.reader).hasHeading(row))
        own.reader.stop()
    }

    @Test func theWordsStandUnderEachOther() throws {
        let own = try scales(), words = page(own.reader).words(try passage([(0, "C4:1")], caption: "Minuet\nBach\nG major · 60"))
        #expect(words.large == [])
        let caption = try #require(words.caption)
        #expect(caption.first == "Minuet\nBach\n" && caption.plays == nil && caption.last == "G major · 60")
        #expect(page(own.reader).words(try passage([(0, "C4:1")])).caption == nil)
        own.reader.stop()
    }

    @Test func aPracticeRoundIsCalledOne() throws {
        let own = try Sitting(.technique, "{}")
        #expect(page(own.reader).words(own.reader.passages[0]).large == ["Practice round: this one is not graded"])
        own.reader.stop()
    }

    @Test func anotherKeyIsSaid() throws {
        let own = try Sitting(.transposing, "{}"), passage = try #require(own.reader.passages.first { $0.target != nil }), words = page(own.reader).words(passage).large
        #expect(words.contains { $0.hasPrefix("Play it in \(passage.target!.name), ") })
        own.reader.stop()
    }

    /// In a break the last exercise can be heard and played once more; while it is played no button stands there.
    @Test func theButtonsComeWithTheBreak() throws {
        let own = try scales(), first = own.reader.passages[0]
        own.hand.go(Clock.now + 60) { first.heard.count > 3 }
        #expect(page(own.reader).heading(first) == (first.caption != nil, false))
        own.reader.pause()
        #expect(page(own.reader).heading(first) == (true, true))
        own.reader.stop()
    }

    /// Where nothing stands over it and the next one is counted off below it, they stand there and not above.
    @Test func theButtonsStandOnce() throws {
        let own = try sixLines(), first = own.reader.passages[0], alone = try passage([(0, "C4:4 D4:4 E4:4 F4:4 | G4:1")])
        play(alone, exact(alone))
        own.hand.go(Clock.now + 60) { first.heard.count > 3 }
        own.reader.pause()
        #expect(page(own.reader).heading(first) == (false, false) && page(own.reader).hasButtonsBelow(first))
        #expect(page(own.reader).heading(alone) == (true, true), "nothing is counted off after it")
        own.reader.stop()
    }

    /// The tune of a page can be named before a note of it was played.
    @Test(.enabled(if: Library.isThere, "this copy of the app has no pieces")) func theTuneCanBeNamedInABreak() throws {
        let own = try Sitting(.spare, #"{"autoSpare":false,"spare":{"step":"tune","levelLow":10,"levelHigh":60}}"#), last = try #require(own.reader.passages.last)
        #expect(!page(own.reader).heading(last).hasButtons)
        own.reader.pause()
        #expect(last.heard.isEmpty && page(own.reader).heading(last) == (true, true))
        own.reader.stop()
    }

    /// Without a word above it the buttons would push the music down: they stand at the count-off below it.
    @Test func withoutAHeadingTheButtonsStandBelow() throws {
        let own = try scales(), first = own.reader.passages[0], bare = try passage([(0, "C4:4 D4:4 E4:4 F4:4 | G4:1")])
        #expect(!page(own.reader).hasButtonsBelow(bare))
        play(bare, exact(bare))
        own.hand.go(Clock.now + 60) { first.heard.count > 3 }
        #expect(!page(own.reader).hasButtonsBelow(bare))
        own.reader.pause()
        #expect(page(own.reader).hasButtonsBelow(bare) && !page(own.reader).hasButtonsBelow(first))
        own.reader.stop()
    }

    // MARK: What can be heard

    /// Four keys at least, and not while it is played.
    @Test func whatWasPlayedCanBeHeardInABreak() throws {
        let own = try scales(), first = own.reader.passages[0]
        own.hand.go(Clock.now + 60) { first.heard.count > 3 }
        #expect(!page(own.reader).canHear(first) && !page(own.reader).isWritten(first))
        own.reader.pause()
        #expect(page(own.reader).canHear(first) && page(own.reader).isWritten(first))
        own.reader.stop()
        #expect(page(own.reader).canHear(first))
    }

    @Test func beforeAKeyItCanBeHeardAsWritten() throws {
        let own = try scales(), first = own.reader.passages[0]
        own.hand.go(Clock.now + 1)
        own.reader.pause()
        #expect(!page(own.reader).canHear(first) && page(own.reader).isWritten(first))
        #expect(!page(own.reader).isWritten(try passage([(0, "C4:1")])), "another one than the present")
        own.reader.stop()
    }

    @Test func theButtonOfWhatIsHeardStopsIt() throws {
        let own = try scales(), first = own.reader.passages[0], other = try passage([(0, "C4:1")])
        own.hand.go(Clock.now + 1)
        own.reader.pause()
        #expect(!page(own.reader).isHeard(first, asWritten: true))
        own.reader.hear(first, asWritten: true)
        #expect(page(own.reader).isHeard(first, asWritten: true) && !page(own.reader).isHeard(first, asWritten: false) && !page(own.reader).isHeard(other, asWritten: true))
        own.reader.stop()
    }

    /// A scale is an exercise already; of music at sight one can be made where it went wrong.
    @Test func noExerciseIsMadeOfAnExercise() throws {
        let own = try scales(), first = own.reader.passages[0]
        own.hand.change = { _, _, _, hit in [Hit(key: hit.key + 1, on: hit.on, off: hit.off)] }
        own.hand.go(Clock.now + 60) { first.heard.count > 5 }
        #expect(page(own.reader).made(first) == nil)
        own.reader.stop()
        #expect(page(own.reader).made(first) == nil)
    }

    /// Its first bar went wrong: the button makes an exercise of it, and then the place where that stands is named. While it is played, and before the player's own verdict, nothing tells of it.
    @Test func whatWentWrongBecomesAnExercise() throws {
        let own = try scales(), music = sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:4 F4:4 E4:4 D4:4 | C4:1")]), read = try passage([(0, "C4:4 D4:4 E4:4 F4:4 | G4:4 F4:4 E4:4 D4:4 | C4:1")])
        read.source = { Passage.Score(sheet: music) }
        play(read, exact(read).map { $0.on < 103.5 ? Hit(key: $0.key + 1, on: $0.on, off: $0.off) : $0 })
        own.hand.go(Clock.now + 1)
        #expect(page(own.reader).made(read) == nil)
        own.reader.pause()
        #expect(page(own.reader).made(read) == .offered)
        read.isWithheld = true
        #expect(page(own.reader).made(read) == nil)
        read.isWithheld = false
        read.makeExercise()
        #expect(page(own.reader).made(read) == read.made.map(MusicRows.Made.there) && read.made != nil)
        own.reader.stop()
    }

    @Test func whatWentWellNeedsNoExercise() throws {
        let own = try scales(), music = sheet([(0, "C4:4 D4:4 E4:4 F4:4 | C4:1")]), read = try passage([(0, "C4:4 D4:4 E4:4 F4:4 | C4:1")])
        read.source = { Passage.Score(sheet: music) }
        play(read, exact(read))
        own.reader.pause()
        #expect(page(own.reader).canHear(read) && page(own.reader).made(read) == nil)
        own.reader.stop()
    }

    @Test func theSameInTheOtherKeyStandsUnderTheLastLineInABreak() throws {
        let long = try passage([(0, Array(repeating: "C4:8 D4:8 E4:8 F4:8 G4:8 F4:8 E4:8 D4:8", count: 12).joined(separator: " | "))]), rows = rows(long), own = try scales()
        own.hand.go(Clock.now + 30) { own.reader.phase == .playing }
        #expect(!page(own.reader).showsMoved(under: rows.last!))
        own.reader.pause()
        #expect(page(own.reader).showsMoved(under: rows.last!) && !page(own.reader).showsMoved(under: rows[0]))
        own.reader.stop()
    }

    // MARK: Below the music

    @Test func beforeTheFirstExerciseTheSignStandsAlone() throws {
        let desk = try Bench(.technique), new = session(.technique, Settings()).r
        #expect(!page(new).says(isSigned: true) && page(new).says(isSigned: false) && !page(new).canSkip)
        #expect(page(try #require(desk.reader)).canSkip)
    }

    /// The panel for the own verdict has the room of what was said last.
    @Test func whileTheVerdictIsAskedOnlyThatStandsThere() throws {
        let own = try scales(#","verdictEverywhere":true"#), first = own.reader.passages[0]
        own.hand.go(Clock.now + 100) { own.reader.verdict.isOpen }
        #expect(first.isPlayed)
        try #require(own.reader.verdict.isAsking)
        #expect(!page(own.reader).says(isSigned: true) && !page(own.reader).canSkip)
        own.reader.stop()
    }

    /// From the piano only a short line can be read.
    @Test func theFiguresComeWithThePause() throws {
        let own = try scales()
        own.hand.go(Clock.now + 200) { own.reader.answered >= 1 && own.reader.phase == .playing && own.reader.figures != nil }
        try #require(own.reader.figures != nil)
        #expect(page(own.reader).figures == nil)
        own.reader.pause()
        #expect(page(own.reader).figures == own.reader.figures && page(own.reader).said == nil)
        own.reader.stop()
    }

    /// In free tempo the button says that it is done; the pedal does so once a key was struck, and the right pedal never.
    @Test func inFreeTempoTheButtonSaysDone() throws {
        let desk = try Bench(.technique, #"{"options":{},"pedal":64,"rightButton":66}"#), reader = try #require(desk.reader)
        #expect(page(reader).done(desk.settings) == nil)
        desk.pedal()
        let first = try #require(page(reader).done(desk.settings))
        #expect(first.words == "Done" && first.keys == [] && !first.isPedal)
        #expect(page(reader).again(desk.settings) == nil)
        desk.press(try #require(reader.passages[0].piece.notes.first { $0.key > 0 }).key + reader.passages[0].shift)
        #expect(try #require(page(reader).done(desk.settings)).isPedal)
        reader.stop()
    }

    @Test(arguments: [(Subject.byEar, 66, [66]), (.byEar, 64, []), (.notes, 64, [64])]) func byEarTheSameCanBeHeardAgain(_ subject: Subject, _ pedal: Int, _ keys: [Int]) async throws {
        let settings = try Settings(saved: Data(#"{"options":{},"pedal":\#(pedal),"rightButton":67,"autoByEar":false,"heard":{},"byEar":{"kinds":["melody"],"chosen":["melody:1"]}}"#.utf8)), statistics = Statistics(scratch.appending(path: UUID().uuidString))
        let reader = SightReader(Player(), statistics, Course(subject, settings, scratch.appending(path: UUID().uuidString)))
        #expect(page(reader).again(settings) == nil)
        reader.enter()
        // Of Notes by ear a row is asked for by the trainer beside it.
        if subject == .notes { reader.ask(Question(row: [60, 64, 67]), settings, isNew: false) } else { reader.start(settings, waiting: false) }
        Hand(reader, statistics).go(Clock.now + 30) { reader.asksAgain }
        #expect(page(reader).again(settings) == keys)
        reader.stop()
    }

    // MARK: The title, the start and the session

    @Test(arguments: [(#"{}"#, Subject.keys, false, "Automatic"), (#"{"autoKeys":false}"#, .keys, false, "Sight reading"), (#"{}"#, .rhythm, false, "Rhythm"), (#"{}"#, .keys, true, "Automatic practice")])
    func thePageHasItsName(_ saved: String, _ subject: Subject, _ isPractice: Bool, _ title: String) throws {
        #expect(SightReader.title(subject, home: subject, try Settings(saved: Data(saved.utf8)), isPractice: isPractice) == title)
    }

    /// The exercises of the book have levels of their own.
    @Test func theBookAloneHasItsLevel() throws {
        var settings = try Settings(saved: Data(#"{"autoKeys":false,"grade":3}"#.utf8))
        (settings.reading.chosen, settings.once) = ([Reading.book], true)
        #expect(SightReader.title(.keys, home: .keys, settings, isPractice: false) == Course.title(3))
    }

    /// The book has no metre, no kind and no difficulty by which a part of it could be chosen: with one of them its exercises do not come, and the level is not its own.
    @Test(arguments: [(["3/4"], [], []), ([], ["Dance"], []), ([], [], ["leaps"])] as [(Set<String>, Set<String>, Set<String>)]) func theBookWithAFilterIsNotAlone(_ metres: Set<String>, _ kinds: Set<String>, _ marks: Set<String>) throws {
        var settings = try Settings(saved: Data(#"{"autoKeys":false,"grade":3}"#.utf8))
        (settings.reading.chosen, settings.reading.metres, settings.reading.kinds, settings.reading.marks) = ([Reading.book], metres, kinds, marks)
        #expect(SightReader.title(.keys, home: .keys, settings, isPractice: false) == "Sight reading")
    }

    /// Bars that were made in Technique count there, and have its name.
    @Test func anExerciseOfOnesOwnHasTheNameOfItsTraining() {
        #expect(SightReader.title(.passages, home: .technique, Settings(), isPractice: false) == "Scales and exercises")
    }

    /// The page may be drawn once more in a pause: it goes on, and does not begin anew.
    @Test func afterAPauseTheSameGoesOn() throws {
        let reader = session(.technique, Settings()).r
        reader.begin(Settings(), waiting: true, part: nil, anyway: false)
        #expect(reader.phase == .ready)
        let first = reader.passages[0]
        reader.begin(Settings(), waiting: true, part: nil, anyway: false)
        #expect(reader.phase == .playing && reader.passages[0] === first)
        reader.stop()
    }

    @Test func aSessionHearsHowFarTheExerciseIs() throws {
        let settings = Settings(), (reader, _, statistics, _) = session(.technique, settings), practice = Practice([.technique: reader.course], statistics, settings)
        practice.lead(reader)
        reader.onClimb?(.init(share: 0.5, text: "key 2 of 4"))
        #expect(practice.climb == .init(share: 0.5, text: "key 2 of 4"))
        #expect(reader.isOver?(0) == true, "no area is open")
    }

    // MARK: Colours and signs

    /// The app's verdict after one's own is told by colours and signs, also where they are off.
    @Test(arguments: [(true, false, true), (false, false, false), (false, true, true)]) func coloursAreShownWhereTheyAreWanted(_ isOn: Bool, _ asks: Bool, _ isShown: Bool) {
        var settings = Settings()
        (settings.noteColors, settings.saysWhy, settings.verdictIn) = (isOn, isOn, asks ? ["rhythm"] : ["solo"])
        #expect(settings.colors(in: .rhythm) == isShown && settings.saysWhy(in: .rhythm) == isShown)
    }

    @Test func threeTrainingsHaveTheirOwnStrictness() {
        var settings = Settings()
        for (subject, own) in [(Subject.keys, 110), (.harmony, 120), (.leads, 130), (.rhythm, 140)] { settings[keyPath: Settings.timing(of: subject)] = own }
        #expect((settings.timing, settings.harmony.timing, settings.leads.timing, settings.rhythm.timing) == (110, 120, 130, 140))
        #expect(settings[keyPath: Settings.timing(of: .technique)] == 110)
    }

    /// C is played, D left out, and for the E an F sharp comes; the left hand is not asked for.
    @Test func eachNoteHasItsLook() throws {
        let own = try passage([(0, "C4:4 D4:4 E4:4 F4:4 | G4:1"), (1, "C3:1 | G2:1")], hand: 0), row = rows(own)[0]
        play(own, exact(own).flatMap { hit in hit.key == 62 ? [] : hit.key == 64 ? [Hit(key: 66, on: hit.on, off: hit.off)] : [hit] })
        func note(_ key: Int) throws -> Int { try #require(own.piece.notes.firstIndex { $0.key == key }) }
        let (played, left, other) = try (note(60), note(62), note(48))
        #expect(row.look(of: played, colored: true) == .mark(.right) && row.look(of: left, colored: true) == .mark(.wrong))
        #expect(row.look(of: played, colored: false) == .black && row.look(of: left, colored: false) == .black)
        #expect(row.look(of: other, colored: true) == .grey)
    }

    @Test func whatIsToBeFoundByEarIsNotShown() throws {
        let own = try Sitting(.byEar, #"{"autoByEar":false,"heard":{},"byEar":{"kinds":["melody"],"chosen":["melody:1"]}}"#), row = try #require(own.reader.rows.first), hidden = row.passage.piece.notes.indices.filter { !row.passage.isSeen($0) }
        #expect(!hidden.isEmpty && hidden.allSatisfy { row.look(of: $0, colored: true) == nil })
        own.reader.stop()
    }

    /// In black a wrong key would be part of the music, and each stands in its own line only.
    @Test func wrongKeysStandInTheirLineInColour() throws {
        let own = try passage([(0, Array(repeating: "C4:4 D4:4 E4:4 F4:4", count: 24).joined(separator: " | "))]), all = rows(own)
        try #require(all.count > 1)
        play(own, exact(own) + [Hit(key: 80, on: 100.5, off: 100.8)])
        #expect(own.shownExtras.map(\.key) == [80])
        #expect(all.map { $0.extras(colored: true).count } == [1] + Array(repeating: 0, count: all.count - 1))
        #expect(all.allSatisfy { $0.extras(colored: false).isEmpty })
    }

    // MARK: Keys by ear

    /// In its own octave where the line has room for it, else in the nearest one, by the same name.
    @Test func aKeyStandsWhereTheLineHasRoom() throws {
        let row = rows(try passage([(0, "C4:1"), (1, "C3:1")]))[0], high = row.placed(108, 0), low = row.placed(21, 1)
        #expect(row.placed(67, 0) == 67 && row.placed(43, 1) == 43)
        #expect(high < 108 && high % 12 == 0 && low > 21 && low % 12 == 9)
        #expect(row.height(of: high, 0) >= 0.5 * Drawing.space && row.height(of: high + 12, 0) < 0.5 * Drawing.space)
        #expect(row.height(of: low, 1) <= Double(row.line.height) - 0.5 * Drawing.space && row.height(of: low - 12, 1) > Double(row.line.height) - 0.5 * Drawing.space)
    }

    /// Of the upper staff F5 stands on the top line, of the lower one A3; a step is half a space.
    @Test(arguments: [(77, 0, 0.0), (64, 0, 4), (57, 1, 0), (43, 1, 4)]) func aKeyStandsOnItsLine(_ key: Int, _ staff: Int, _ spaces: Double) throws {
        let row = rows(try passage([(0, "C4:1"), (1, "C3:1")]))[0], top = Double(staff == 0 ? row.line.staves[0] : row.line.staves.last!)
        #expect(row.height(of: key, staff) == top + spaces * Drawing.space)
    }

    private func press(_ tick: Int, until end: Double?) -> Passage.Press { .init(pressed: 60, key: 60, staff: 0, tick: Double(tick), time: 100, end: end, note: nil, mark: nil) }

    /// A line beside its head for as long as it was down, to the end of the row at most; one that was only touched has none, and one that is still down none yet.
    @Test func howLongAKeyWasHeldIsShown() throws {
        let row = rows(try passage([(0, "C4:4 D4:4 E4:4 F4:4 | G4:1")]))[0], x = row.line.x(0), quarter = Double(row.line.end) / 8
        let held = try #require(row.held(press(0, until: 2 * quarter), at: x))
        #expect(held.lowerBound == x + 1.18 * Drawing.space && held.upperBound == row.line.x(2 * quarter))
        #expect(try #require(row.held(press(0, until: 100 * quarter), at: x)).upperBound == row.line.x(Double(row.line.end) - 1))
        #expect(row.held(press(0, until: 1), at: x) == nil && row.held(press(0, until: nil), at: x) == nil)
    }

    /// Without a beat they stand one after the other, those that were struck together above each other, and the last ones where there are more than the line has room for.
    @Test(arguments: [3, 80]) func keysByEarStandInTheirOrder(_ count: Int) throws {
        let own = try Sitting(.byEar, #"{"autoByEar":false,"heard":{},"byEar":{"kinds":["melody"],"chosen":["melody:1"]}}"#), reader = own.reader
        own.hand.due = .infinity
        own.hand.go(Clock.now + 60) { reader.turn == .play }
        let row = try #require(reader.rows.indices.contains(reader.current) ? reader.rows[reader.current] : nil), strange = own.hand.stranger(reader.playing)
        #expect(row.presses.isEmpty)
        for _ in 0..<count {
            Clock.now += 0.5
            reader.advance(to: Clock.now)
            reader.key(strange, true, Clock.now)
            reader.key(strange, false, Clock.now + 0.1)
        }
        let step = 3 * Drawing.space, places = row.presses.map { (($0.x - row.line.x(Double(row.line.start))) / step).rounded() }
        #expect(!places.isEmpty && (places.count == count) == (count == 3))
        #expect(zip(places, places.dropFirst()).allSatisfy { $1 == $0 + 1 }, "\(places)")
        #expect(row.presses.last?.press.time == row.passage.presses.last?.time, "the last one is missing")
        reader.stop()
    }

    @Test func keysStruckTogetherStandTogether() throws {
        let own = try Sitting(.byEar, #"{"autoByEar":false,"heard":{},"byEar":{"kinds":["melody"],"chosen":["melody:1"]}}"#), reader = own.reader
        own.hand.due = .infinity
        own.hand.go(Clock.now + 60) { reader.turn == .play }
        let row = try #require(reader.rows.indices.contains(reader.current) ? reader.rows[reader.current] : nil), strange = own.hand.stranger(reader.playing)
        for (key, after) in [(strange, 0.5), (strange + 12, 0.01), (strange, 0.5)] {
            Clock.now += after
            reader.advance(to: Clock.now)
            reader.key(key, true, Clock.now)
        }
        let places = row.presses.map(\.x)
        try #require(places.count == 3)
        #expect(places[0] == places[1] && places[2] == places[1] + 3 * Drawing.space)
        reader.stop()
    }

    /// With a beat each key stands where it was struck.
    @Test func withABeatKeysStandAtTheirTime() throws {
        let own = try Sitting(.byEar, #"{"autoByEar":false,"heard":{},"byEar":{"kinds":["melody"],"chosen":["melody:2"],"isFree":false}}"#), reader = own.reader
        own.hand.change = { _, _, _, hit in [Hit(key: hit.key + 1, on: hit.on, off: hit.off)] }
        own.hand.go(Clock.now + 200) { reader.passages[reader.playing].presses.count >= 2 }
        let row = try #require(reader.rows.indices.contains(reader.current) ? reader.rows[reader.current] : nil), presses = row.presses
        try #require(!presses.isEmpty)
        #expect(presses.allSatisfy { $0.x == row.line.x(min($0.press.tick, Double(row.passage.piece.ticks) - 1)) && $0.press.tick >= Double(row.line.start) })
        #expect(zip(presses, presses.dropFirst()).allSatisfy { $0.x < $1.x })
        reader.stop()
    }

    /// Read from the piano, and read out: with the beats that are left.
    @Test(arguments: [(Turn.listen, "Listen", "Listen", "ear"), (.soon(3), "Your turn in", "Your turn in 3", "metronome"), (.play, "Play", "Play", "pianokeys")]) func theSignSaysWhoseTurnItIs(_ turn: Turn, _ words: String, _ spoken: String, _ picture: String) {
        #expect(turn.words == words && turn.spoken == spoken && turn.picture == picture)
    }
}
