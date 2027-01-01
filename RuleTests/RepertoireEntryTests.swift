import Foundation
import Testing

/// The page of one piece: what it says, and what the user's entries and the work on it change in the list.
@MainActor struct RepertoireEntryTests {
    private static let list = made(composers: [["name": "Chopin", "given": "Frédéric"], ["name": "Hahn", "given": "Reynaldo", "m": "Hahn, Reynaldo"]], works: [
        ["id": "waltz", "c": 0, "t": "Waltz in A minor", "n": "B. 150", "of": "Waltzes", "era": 2, "play": 4, "read": 3, "bars": 56, "trains": ["leaps": 80, "dynamics": 75, "voicing": 74, "runs": 90, "octaves": 76, "chords": 77, "pedal": 78], "scores": [["typed", "x"], ["imslp", "Waltz (Chopin, Frédéric)"]]],
        ["id": "prelude", "c": 0, "t": "Prelude", "play": 4, "trains": ["leaps": 74]], ["id": "easier", "c": 1, "t": "Little song", "play": 2], ["id": "harder", "c": 1, "t": "Big song", "play": 7]
    ], titles: [[1, "Rêverie pour piano", 4, true, 3, 6], [1, "Berceuse sans nom"]])
    private let mine: Repertoire
    init() {
        begin()
        emptied(Self.list)
        mine = .shared
    }
    private func entry(_ id: String = "waltz", isSight: Bool = false, named: (title: String, composer: String)? = nil) -> RepertoireEntry { RepertoireEntry(id: id, isSight: isSight, named: named, mine: mine) }
    private func day(_ days: Int) -> Date { Calendar.current.date(byAdding: .day, value: days, to: .practice)! }
    private let tune = "C4:4 D4:4 E4:4 F4:4 | G4:4 F4:4 E4:4 D4:4"
    private func keep(_ id: String, plays: Int = 0) {
        var work = Work(id: id, sheet: sheet([(0, tune)]), source: .hand)
        if plays > 0 { work.plays = [0: Array(repeating: .init(share: 1), count: plays), 1: Array(repeating: .init(share: 1), count: plays)] }
        Pieces.shared.save(work)
    }
    /// The ready scores of the app: one with these notes, one that is broken.
    private func shelve() throws {
        let music = Data("""
        <score-partwise version="3.1"><part-list><score-part id="P1"><part-name>Piano</part-name></score-part></part-list><part id="P1"><measure number="1"><attributes><divisions>1</divisions><time><beats>4</beats><beat-type>4</beat-type></time><clef><sign>G</sign><line>2</line></clef></attributes><note><pitch><step>C</step><octave>4</octave></pitch><duration>4</duration><type>whole</type></note></measure></part></score-partwise>
        """.utf8)
        var texts = Data()
        // The list has a place of its own, however long it is.
        var rows = try JSONSerialization.data(withJSONObject: try [("waltz", music), ("prelude", Data("no music".utf8))].map { id, text in
            let own = try (text as NSData).compressed(using: .lzma) as Data
            defer { texts.append(own) }
            return ["id": id, "title": "The \(id)", "composer": "Frédéric Chopin", "offset": 8 + 1024 + texts.count, "length": own.count] as [String: Any]
        })
        rows.append(Data(repeating: 0x20, count: 1024 - rows.count))
        let file = scratch.appending(path: UUID().uuidString + ".pieces")
        try (Data("PCS1".utf8) + withUnsafeBytes(of: UInt32(rows.count).littleEndian) { Data($0) } + rows + texts).write(to: file)
        Pieces.shared.scores = try #require(Pieces.Shelf("Repertoire", "Repertoire", file))
    }

    // MARK: What it says

    @Test func aPieceOfTheList() {
        let entry = entry()
        #expect(entry.title == "Waltz in A minor, B. 150" && entry.composer == "Frédéric Chopin" && entry.about == "Frédéric Chopin · Waltzes · Romantic · 56 bars" && entry.address == "Waltz (Chopin, Frédéric)")
        #expect(entry.own == nil && entry.forYou == nil && !entry.isOwn && entry.ready == nil && entry.lastPlayed == nil && !entry.isPlayedToday)
    }

    /// In no list: by the name it was opened with, then by what the user made of it. Its page at IMSLP is found by its name.
    @Test func aPieceThatIsInNoList() {
        let own = entry("own-1", named: ("Rêverie pour piano", "Reynaldo Hahn"))
        #expect(own.title == "Rêverie pour piano" && own.about == "Reynaldo Hahn" && own.address == "Rêverie pour piano (Hahn, Reynaldo)" && !own.isOwn && own.trains == nil)
        mine.put(OwnPiece(id: "own-1", title: "My name for it", composer: "Somebody"))
        #expect(own.title == "My name for it" && own.composer == "Somebody" && own.isOwn && own.address == nil)
        #expect(entry("own-2").title == "" && entry("own-2").about == "")
    }

    /// Found by its name alone: how far the guess can be trusted stands there, until the piece is on the user's list, where it can be changed. One that somebody graded has its level.
    @Test func howHardItMayBe() {
        #expect(entry("own-1", named: ("Rêverie pour piano", "Reynaldo Hahn")).guess == "3 to 6" && entry("own-1", named: ("Berceuse sans nom", "Reynaldo Hahn")).guess == nil && entry().guess == nil)
        mine.put(OwnPiece(id: "own-1", title: "Rêverie pour piano", composer: "Reynaldo Hahn"))
        #expect(entry("own-1").guess == nil && mine["own-1"]?.playing == "3 to 6")
    }

    /// What the guess rests on, and what it is worth; of a level that the user set nothing is said.
    @Test(arguments: [(true, nil, "The app’s guess: two of three such pieces lie within it. Set the level if you know better."), (true, false, "The app’s guess: two of three such pieces lie within it. Set the level if you know better."),
                      (true, true, "The app’s guess from the notes: two of three such pieces lie within it. Set the level if you know better."), (false, nil, nil), (nil, nil, nil)] as [(Bool?, Bool?, String?)])
    func whatTheGuessIsWorth(_ isGuessed: Bool?, _ byNotes: Bool?, _ words: String?) {
        mine.put(OwnPiece(id: "own-1", title: "A song", composer: "", level: 3, isGuessed: isGuessed, span: [2, 5], byNotes: byNotes))
        #expect(entry("own-1").estimated == words && entry("own-2").estimated == nil)
    }

    /// What it trains clearly, five things at most, the most first.
    @Test func whatItTrains() {
        #expect(entry().trains == "Runs, Leaps, Pedal, Chords, Octaves")
        #expect(entry("prelude").trains == nil && entry("easier").trains == nil)
    }

    /// Four learned pieces of the same level, this one with far more or far less practice than the others.
    @Test(arguments: [(2, 16, "about 5.0", "It took you more practice than other pieces of its level. Next pieces counts with it."), (4, 1, "about 3.0", "It took you less practice than other pieces of its level. Next pieces counts with it.")])
    func howHardItIsForThisUser(_ others: Int, _ tries: Int, _ level: String, _ why: String) {
        defer { emptied() }
        for (id, count) in [("a", others), ("b", others), ("c", others), ("waltz", tries)] {
            keep("w-" + id, plays: count)
            var own = OwnPiece(id: id, state: .can, title: id, composer: "", level: 4)
            (own.learned, own.work) = (.practice, "w-" + id)
            mine.put(own)
        }
        #expect(entry().forYou?.level == level && entry().forYou?.why == why)
    }

    @Test func whenItWasPlayed() {
        mine.add(Self.list["waltz"]!)
        let last = day(-2)
        entry().change { $0.played = [day(-9), last, day(-5)] }
        #expect(!entry().isPlayedToday && entry().lastPlayed == last)
        mine.played("waltz")
        #expect(entry().isPlayedToday)
    }

    @Test func theLinesOfOthers() {
        #expect(RepertoireEntry.line(Self.list["waltz"]!) == "to play 4.0 · to read 3.0 · score in the app" && RepertoireEntry.line(Self.list["easier"]!) == "to play 2.0")
        #expect(entry().line(Self.list["easier"]!) == "Reynaldo Hahn · to play 2.0")
    }

    @Test func easierAndHarderOnes() async {
        let like = await entry().like()
        #expect(like[-1]?.map(\.id) == ["easier"] && like[1]?.map(\.id) == ["harder"] && like[0]?.contains { $0.id == "prelude" } == true)
        #expect(await entry("own-1").like().isEmpty)
        #expect(RepertoireEntry.ways.map(\.0) == [-1, 0, 1] && RepertoireEntry.ways.map(\.1) == ["Easier, of the same kind", "More like this", "Harder, of the same kind"])
    }

    // MARK: How far the user is

    @Test func aStateIsChosen() {
        #expect(entry().set(.learning))
        #expect(mine["waltz"]?.state == .learning && mine["waltz"]?.begun != nil && mine["waltz"]?.level == 4)
        #expect(entry().set(.can))
        #expect(mine.all.count == 1 && mine["waltz"]?.state == .can && mine["waltz"]?.learned != nil)
    }

    /// Not in the list: it comes on the user's with the name of its page, and keeps what it has there.
    @Test func aStateOfAPieceThatIsInNoList() {
        let own = entry("own-1", named: ("A song", "Somebody"))
        own.set(.want)
        #expect(mine["own-1"]?.title == "A song" && mine["own-1"]?.composer == "Somebody" && mine["own-1"]?.state == .want)
        own.change { $0.note = "slowly" }
        own.set(.can)
        #expect(mine["own-1"]?.state == .can && mine["own-1"]?.note == "slowly" && mine.all.count == 1)
    }

    /// Nothing is lost with it: it goes at once. What is kept nowhere else is asked for first.
    @Test(arguments: ["", "played", "book", "note"]) func itIsTakenOffTheList(_ kept: String) {
        mine.add(Self.list["waltz"]!)
        entry().change { own in
            switch kept {
            case "played": own.played = [.practice]
            case "book": own.book = "Waltzes"
            case "note": own.note = "slowly"
            default: break
            }
        }
        #expect(mine["waltz"]?.loss == (kept.isEmpty ? "Nothing else goes with it." : "The days on which you played it, its book and your remarks go with it."))
        #expect(entry().set(nil) == kept.isEmpty)
        #expect(mine.all.isEmpty == kept.isEmpty)
    }

    /// Only for what can be played: after a week at first.
    @Test func itIsKeptReady() {
        entry().set(.learning)
        #expect(entry().ready == nil)
        entry().set(.can)
        #expect(entry().ready?.isOn == false && entry().ready?.back == nil)
        entry().keep(ready: true)
        #expect(entry().ready?.isOn == true && Calendar.current.isDate(entry().ready!.back!, inSameDayAs: day(7)))
        entry().keep(ready: false)
        #expect(entry().ready?.isOn == false && mine["waltz"]?.pause == nil)
    }

    /// What the user sets is no estimate, nor is nothing.
    @Test(arguments: [6.0, nil]) func theLevelThatTheUserSets(_ level: Double?) {
        mine.put(OwnPiece(id: "own-1", title: "A song", composer: "", level: 3, isGuessed: true, span: [2, 5]))
        entry("own-1").set(level: level)
        #expect(mine["own-1"]?.level == level && mine["own-1"]?.isGuessed == false && mine["own-1"]?.playing == (level == nil ? nil : "6.0") && entry("own-1").estimated == nil)
    }

    @Test func nothingIsChangedOfAPieceThatIsNotOnTheList() {
        entry().change { $0.note = "x" }
        entry().keep(ready: true)
        #expect(mine.all.isEmpty)
    }

    // MARK: Its notes

    /// Taken off the list and added again: the scores that came in for it are in use again, unless it has notes.
    @Test func itsNotesAreThereAgain() {
        defer { emptied() }
        entry().known { "came-in" }
        #expect(mine.all.isEmpty)
        entry().set(.want)
        entry().known { nil }
        #expect(mine["waltz"]?.work == nil)
        entry().known { "came-in" }
        #expect(mine["waltz"]?.work == "came-in")
        entry().known { "another" }
        #expect(mine["waltz"]?.work == "another", "the first ones are gone from Pieces")
        keep("another")
        entry().known { "a third" }
        #expect(mine["waltz"]?.work == "another")
    }

    /// A look changes nothing; work puts it among those that are learned, with these notes.
    @Test func notesThatAreThereOpen() {
        defer { emptied() }
        keep("notes")
        #expect(entry().open("notes", works: false) == .notes("notes") && mine.all.isEmpty)
        #expect(entry().open("notes", works: true) == .notes("notes"))
        #expect(mine["waltz"]?.state == .learning && mine["waltz"]?.work == "notes")
    }

    /// What can be played stays so, and what was once played.
    @Test(arguments: [(OwnPiece.State.want, OwnPiece.State.learning), (.learning, .learning), (.can, .can), (.once, .once)]) func workMakesOnlyAWishALearning(_ before: OwnPiece.State, _ after: OwnPiece.State) {
        defer { emptied() }
        keep("notes")
        entry().set(before)
        _ = entry().open("notes", works: true)
        #expect(mine["waltz"]?.state == after && mine["waltz"]?.work == "notes")
    }

    /// A piece to read at sight goes on no list and does not come again; one that is on the list is worked on as any other.
    @Test func aPieceToReadAtSight() {
        defer { emptied() }
        keep("notes")
        _ = entry(isSight: true).open("notes", works: true)
        #expect(mine.all.isEmpty && mine.seen == ["waltz"])
        entry().set(.want)
        _ = entry(isSight: true).open("notes", works: true)
        #expect(mine["waltz"]?.state == .learning)
    }

    @Test(arguments: [nil, "gone"]) func theReadyScoreOpens(_ notes: String?) throws {
        defer { emptied() }
        try shelve()
        #expect(entry().open(notes, works: false) == .notes("repertoire-waltz") && mine.all.isEmpty && Pieces.shared["repertoire-waltz"]?.title == "The waltz")
        #expect(entry().open(notes, works: true) == .notes("repertoire-waltz") && mine["waltz"]?.work == "repertoire-waltz" && mine["waltz"]?.state == .learning)
    }

    @Test func aScoreThatCannotBeShown() throws {
        defer { emptied() }
        try shelve()
        #expect(entry("prelude").open(nil, works: true) == .problem("“The prelude” cannot be shown.") && mine.all.isEmpty)
    }

    @Test(arguments: ["harder", "own-1"]) func withoutAScoreItIsTold(_ id: String) throws {
        defer { emptied() }
        try shelve()
        #expect(entry(id).open(nil, works: true) == .problem("The score is not in this copy of the app.") && mine.all.isEmpty)
    }

    // MARK: What comes back has its share of the day

    private func returning(_ isDue: Bool) {
        var own = OwnPiece(id: "waltz", state: .can, title: "Waltz", composer: "")
        (own.pause, own.through, own.work) = (7, day(isDue ? -8 : -1), "notes")
        mine.put(own)
    }

    /// 600 s of something else, then 60 s with the piece: these are taken from the share, here 20 per cent of all.
    @Test func aPieceThatCameBackTakesFromTheShare() {
        defer { emptied() }
        returning(true)
        let day = Returning.shared
        day.share = 20
        day.practised(600, day: "today")
        var time = ReturnTime()
        time.turn(isPlayed: true, "notes")
        day.practised(60, day: "today")
        time.turn(isPlayed: false, "notes")
        #expect(abs(day.left - (120 + 12 - 60)) < 0.001)
        // It stands still, and was counted already.
        day.practised(60, day: "today")
        time.turn(isPlayed: false, "notes")
        #expect(abs(day.left - 84) < 0.001)
    }

    /// Learned, or kept ready and not due yet: its time is that of any other practice.
    @Test func aPieceThatIsNotDueTakesNothing() {
        defer { emptied() }
        returning(false)
        let day = Returning.shared
        day.share = 20
        var time = ReturnTime()
        time.turn(isPlayed: true, "notes")
        day.practised(60, day: "today")
        time.turn(isPlayed: false, "notes")
        #expect(abs(day.left - 12) < 0.001)
    }
}
