import Foundation
import Testing

/// Keys, intervals, analysis: what is asked in words, on the staff and in passages of real pieces, and what is said once it is right.
@MainActor struct TheoryTests {
    let statistics = Statistics(scratch.appending(path: UUID().uuidString)), folder = scratch.appending(path: UUID().uuidString), player = Player()
    init() { begin() }

    private func trainer(_ item: String) throws -> (own: Asker, settings: Settings) {
        let settings = try Settings(saved: Data(#"{"autoTheory":false,"theory":{"isTheory":true,"kinds":["\#(item.prefix { $0 != ":" })"],"chosen":["\#(item)"],"spacing":2.5}}"#.utf8))
        return (Asker(player, statistics, Course(.theory, settings, folder)), settings)
    }
    /// By hand, these items, in this key of those that they have.
    private func chosen(_ items: [String], in key: Int = 7) throws -> (own: Asker, settings: Settings) {
        let kinds = Set(items.map { String($0.prefix { $0 != ":" }) }).sorted()
        let settings = try Settings(saved: JSONSerialization.data(withJSONObject: ["autoTheory": false, "theory": ["isTheory": true, "kinds": kinds, "chosen": items, "keys": [key]] as [String: Any]]))
        return (Asker(player, statistics, Course(.theory, settings, folder)), settings)
    }
    private func fits(_ text: String?, _ pattern: String) throws -> Bool { try text?.wholeMatch(of: Regex("(?s)" + pattern)) != nil }

    /// Each is asked in its words, answered on the keys, and named at the end.
    @Test(arguments: [
        ("signature:tonic3", "Play the tonic of the major key", "A♭ major"),
        ("far:treble:17", "Play the note, treble clef", "A.?6"),
        ("far:bass:-11", "Play the note, bass clef", "C.?1"),
        ("clef:tenor:8", "Play the note, tenor clef", "E.?4"),
        ("staff:bass:2", "Play the note, bass clef", "B.?2"),
        ("name:F♯", "Play .*", "F♯"),
        ("cadence:minor:deceptive", "Play a deceptive cadence in .* minor", ".* – .*"),
        ("scale:dorian", "Play .* Dorian scale, up to the octave", "([A-G].? ?){8}"),
        ("figures:4–3", "Play the figured bass in .*", ".* – .*"),
        ("tune:3", "Find chords for the tune in .*", "“.*”(: .* – .*)?")])
    func askedAndAnswered(_ item: String, _ asks: String, _ says: String) async throws {
        guard !item.hasPrefix("tune") || LeadBook.isThere else { return }
        let (own, settings) = try trainer(item)
        own.enter(); own.start(settings)
        await go(20) { own.takesAnswer }
        #expect(own.question?.item == item)
        #expect(try fits(own.question?.asks, asks), "\(own.question?.asks ?? "nothing")")
        await own.answer(statistics)
        await go(1) { own.phase == .shown }
        #expect(own.phase == .shown && (own.score.right, own.score.answers) == (1, 1))
        #expect(try fits(own.question?.says, says), "\(own.question?.says ?? "nothing")")
        #expect(Quiz.kind(item)?.part == (item.hasPrefix("tune") ? .lead : .play))
        own.stop()
    }

    /// The key that is wanted has no piece: the question comes in another key. It stood still there.
    @Test func noPieceInTheKey() async throws {
        let (own, settings) = try chosen(["numeral:major:V7"])
        own.lacks = { $1.rawValue == 7 }
        own.enter(); own.start(settings)
        await go(20) { own.takesAnswer }
        #expect(own.question?.item == "numeral:major:V7" && own.question?.key.isMinor == false && own.question?.key.rawValue != 7)
        own.stop()
    }

    /// One that no key has makes room for the others that are chosen, each time. With none left it ends, and the page says so.
    @Test func noPieceInAnyKey() async throws {
        let (own, settings) = try chosen(["numeral:major:V7", "numeral:major:IV"])
        own.lacks = { item, _ in item == "numeral:major:V7" }
        own.enter(); own.start(settings)
        for number in 1...4 {
            await go(20) { own.takesAnswer }
            #expect(own.question?.item == "numeral:major:IV", "question \(number)")
            await own.answer(statistics)
        }
        own.stop()
        own.lacks = { _, _ in true }
        own.start(settings)
        await go(20) { own.phase == .stopped }
        #expect(own.phase == .stopped && own.question == nil && own.gone?.hasPrefix("Nothing of what is chosen") == true)
        // A key changes nothing of it. The page begins it anew with other settings.
        own.key(60, true); own.key(60, false)
        #expect(own.isOut && own.gone != nil)
        own.lacks = { _, _ in false }
        own.start(settings)
        #expect(!own.isOut && own.gone == nil)
        await go(20) { own.takesAnswer }
        #expect(own.takesAnswer && own.question != nil)
        own.stop()
    }

    /// Wrong at first: it counts as wrong, the notes of the answer stand there from then on, and the right chord ends it.
    @Test func aChordWrongAtFirst() async throws {
        let (own, settings) = try trainer("numeral:major:V7/ii")
        own.enter(); own.start(settings)
        await go(20) { own.takesAnswer }
        #expect(try fits(own.question?.asks, "Play V7/ii in .* major") && !own.helps)
        await own.answer(statistics, right: false)
        #expect(own.incorrect && own.helps && (own.score.right, own.score.answers) == (0, 1))
        await own.answer(statistics)
        #expect(own.phase == .shown && (own.score.right, own.score.answers) == (0, 1))
        #expect(try fits(own.question?.says, "[A-G].?7"), "\(own.question?.says ?? "nothing")")
        #expect(statistics.session(.theory) == ["numeral:major:V7/ii": Tally(points: 0, count: 1)])
        own.stop()
    }

    /// Passages of real pieces: the music stands there, and is heard on "Play again"; what it was is said once it is right.
    @Test(.enabled(if: ExampleBook.isThere), arguments: [
        ("made:major:V7", "Which chord is coloured\\? The key is .* major", "V7 in .* major: .*7"),
        ("leads:major:V7/V", "Which chord comes next\\?", "V7/V leads to V in .* major: .*"),
        ("home:minor", "Which key is this in\\? Play its tonic", ".* minor"),
        ("ending:half", "How does it end where the notes are coloured\\?", "Half cadence in .*"),
        ("foreign:suspension", "The coloured note is not in its chord. What does it do\\?", "Suspension"),
        ("moved:major:V", "It begins in .* major. In which key does it end\\? Play the tonic", ".* major, the key of V")])
    func aPassageOfARealPiece(_ item: String, _ asks: String, _ says: String) async throws {
        let (own, settings) = try trainer(item)
        own.enter(); own.start(settings)
        await go(20) { own.takesAnswer }
        let question = try #require(own.question)
        #expect(question.item == item && question.example != nil)
        #expect(try fits(question.asks, asks), "\(question.asks ?? "nothing")")
        let heard = player.performed.count
        own.replay()
        #expect(player.performed.count == heard + 1 && own.takesAnswer && own.score.answers == 0)
        if item.hasPrefix("foreign") {
            // A choice is tapped.
            let right = try #require(question.choices.firstIndex { $0.hasPrefix("It is held over") })
            own.choose(right == 0 ? 1 : 0)
            await counted()
            #expect(own.incorrect && own.score.answers == 1)
            own.stop(); own.enter(); own.start(settings)
            await go(20) { own.takesAnswer }
            own.skip()
            await go(20) { own.takesAnswer }
            own.choose(try #require(own.question?.choices.firstIndex { $0.hasPrefix("It is held over") }))
        } else { await own.answer(statistics) }
        await go(1) { own.phase == .shown }
        await counted()
        #expect(own.phase == .shown && (own.score.right, own.score.answers) == (1, 1))
        #expect(try fits(own.question?.says, says), "\(own.question?.says ?? "nothing")")
        #expect(Quiz.kind(item)?.part == (item.hasPrefix("leads") ? .lead : .find))
        own.stop()
    }

    /// By itself a passage with something new is heard before it is answered, and only the first time; all other questions are read.
    @Test(.enabled(if: ExampleBook.isThere), arguments: [("leads:major:V7/V", 0, 1), ("leads:major:V7/V", 1, 0), ("numeral:major:V", 0, 0)]) func aNewPassageIsHeardFirst(_ item: String, _ steps: Int, _ heard: Int) async throws {
        let settings = try Settings(saved: Data(#"{"cursor":"Note by note","autoTheory":true,"theoryOrder":["\#(item)"],"theory":{"isTheory":true}}"#.utf8)), course = Course(.theory, settings, folder), own = Asker(player, statistics, course)
        for _ in 0..<steps { course.answer(heard: item, right: true, seconds: 1) }
        try #require(course.learning.contains(item) && course[item].steps == steps)
        own.enter(); own.ask(item, settings)
        await go(60) { own.takesAnswer }
        #expect(own.question?.item == item && player.performed.count == heard)
        own.stop()
    }
    /// A check-up asks what the player can do already: the passage is read, and the app plays nothing of it.
    @Test(.enabled(if: ExampleBook.isThere)) func inACheckUpAPassageIsRead() async throws {
        UserDefaults.standard.register(defaults: ["checkUp": true])
        let item = "leads:major:V7/V", settings = try Settings(saved: Data(#"{"cursor":"Note by note","autoTheory":true,"theoryOrder":["\#(item)"],"theory":{"isTheory":true}}"#.utf8)), course = Course(.theory, settings, folder), own = Asker(player, statistics, course)
        own.enter()
        try #require(course.isPlacing)
        own.ask(item, settings)
        await go(60) { own.takesAnswer }
        #expect(own.question?.item == item && player.performed.isEmpty)
        own.stop()
    }
    /// By hand it is read, also where the automatic mode has only begun with it: it sounds on "Play again".
    @Test(.enabled(if: ExampleBook.isThere)) func byHandAPassageIsRead() async throws {
        let item = "leads:major:V7/V", settings = try Settings(saved: Data(#"{"cursor":"Note by note","autoTheory":false,"theoryOrder":["\#(item)"],"theory":{"isTheory":true,"kinds":["leads"],"chosen":["\#(item)"]}}"#.utf8))
        let course = Course(.theory, settings, folder), own = Asker(player, statistics, course)
        try #require(course.learning.contains(item))
        own.enter(); own.start(settings)
        await go(20) { own.takesAnswer }
        #expect(own.question?.item == item && own.question?.example != nil && player.performed.isEmpty)
        own.replay()
        #expect(player.performed.count == 1)
        own.stop()
    }

    /// A new chord by itself: its coloured notes are played first, which counts nowhere; then its name is asked for, and that counts.
    @Test(.enabled(if: ExampleBook.isThere)) func aNewChordIsMetFirst() async throws {
        let settings = try Settings(saved: Data(#"{"autoTheory":true,"theoryOrder":["made:major:V7"],"theory":{"isTheory":true,"spacing":3}}"#.utf8)), course = Course(.theory, settings, folder), own = Asker(player, statistics, course)
        let item = "made:major:V7"
        own.enter(); own.start(settings)
        #expect(course.learning.first == item)
        for _ in 0..<20 {
            await go(60) { own.takesAnswer }
            if own.question?.item == item { break }
            await own.answer(statistics)
        }
        #expect(own.isMet && own.question?.asks == "Play the coloured notes as one chord")
        let before = own.score, steps = course[item].steps
        await own.answer(statistics)
        await go(1) { own.phase == .shown }
        #expect(try own.phase == .shown && fits(own.question?.says, "V7 in .* major: .*7"))
        #expect(own.score.answers == before.answers && course[item].steps == steps && statistics.session(.theory)[item] == nil)
        for _ in 0..<20 {
            await go(60) { own.takesAnswer && (own.question?.item != item || !own.isMet) }
            if own.question?.item == item { break }
            await own.answer(statistics)
        }
        #expect(try !own.isMet && fits(own.question?.asks, "Which chord is coloured\\? The key is .* major"))
        let named = own.score
        await own.answer(statistics)
        await go(1) { own.phase == .shown }
        #expect(own.score.right == named.right + 1 && own.score.answers == named.answers + 1 && course[item].steps == steps + 1)
        own.stop()
    }

    /// By itself: what is new is asked without its answer, and what is right counts from the first question on.
    @Test func byItselfWithoutTheAnswer() async throws {
        let settings = Settings(), course = Course(.theory, settings, folder), own = Asker(player, statistics, course)
        own.enter(); own.start(settings)
        #expect(course.standing.hasPrefix("0 of "))
        await go(20) { own.takesAnswer }
        #expect(own.question?.asks == "Play D" && !own.isNamed && !own.helps)
        for number in 1...10 {
            await own.answer(statistics)
            await go(1) { own.phase == .shown }
            #expect((own.score.right, own.score.answers) == (number, number), "\(own.question?.asks ?? "nothing")")
        }
        #expect(course.standing.hasPrefix("0 of "))
        own.stop()
    }

    /// Two movements of one piece count their bars anew: the same name stands for other music, and no question may take one for the other.
    @Test func aNameOfTwoExtractsMeansNone() throws {
        func number(_ value: Int, _ bytes: Int) -> [UInt8] { (0..<bytes).map { UInt8(value >> (8 * $0) & 255) } }
        func packed(_ value: Any) throws -> Data { try (JSONSerialization.data(withJSONObject: value) as NSData).compressed(using: .lzma) as Data }
        let works = try packed(["suite", "song"].map { ["id": $0, "title": $0, "composer": "", "style": "Baroque", "collection": "", "kind": "", "source": "", "licence": "", "offset": 0, "length": 0] as [String: Any] })
        // The first bar of each movement, and that of another piece.
        let extracts = [(work: 0, line: 0, beats: 4), (0, 1, 2), (1, 0, 4)].map { number($0.work, 2) + number(1, 2) + number(0, 2) + number($0.line, 2) + [1, 0, 0, UInt8($0.beats), 4] + [UInt8](repeating: 25, count: 15) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let music = folder.appending(path: "Two.scores"), places = folder.appending(path: "Two.passages")
        try (Data("SRB4".utf8) + number(extracts.count, 4) + number(16 + 28 * extracts.count, 4) + number(works.count, 4) + extracts.joined() + works).write(to: music)
        try packed(["sign": [["suite:1-1", 1, 0, 960, 1440, "fermata", 0, 0], ["song:1-1", 1, 0, 960, 1440, "accent", 0, 0]]]).write(to: places)
        let library = Library([music], halves: nil), book = ExampleBook([places], library)
        #expect(library.extracts.indices.map(library.id) == ["suite:1-1", "suite:1-1", "song:1-1"])
        #expect(book.row(.sign, "fermata", most: 10, sharps: { _ in 0 }) == nil)
        #expect(book.row(.sign, "accent", most: 10, sharps: { _ in 0 })?.extract == 2)
    }

    /// Before the music and from its end on no note begins, and none in music without a bar.
    @Test(arguments: [(-1, 1, 0), (0, 1, 1), (1440, 1, 1), (1919, 1, 0), (1920, 1, 0), (6000, 1, 0), (1920, 2, 1), (3840, 2, 0), (0, 0, 0)])
    func notesBeginWithinTheMusic(tick: Int, bars: Int, notes: Int) {
        var sheet = Sheet()
        sheet.bars = Array(repeating: Sheet.Bar(voices: [Sheet.Voice(staff: 0, events: Array(repeating: Sheet.Event(pitches: [Sheet.Pitch(step: 35, alter: 0)]), count: 4))]), count: bars)
        #expect(sheet.struck(at: tick, staff: 0).count == notes)
    }

    // MARK: Questions on a tune

    /// What a tune repeats is asked from its page, as it is written: with the signs of its repeats, its endings and its jumps, each at its bar.
    @Test func aTuneStandsAsItIsWritten() throws {
        var song = try #require(SongPassage(try MadeTunes.tune("ABCDABCD"), 0..<8))
        song.first = 0
        let signs: [[Any]] = [[0, "segno", ""], [1, "opens", ""], [2, "ending", "1"], [2, "closes", ""], [3, "ending", "2"], [3, "jump", "D.S. al Fine"], [9, "opens", ""]]
        song.page = try #require(SongPassage.Page(["", 0, 0, [0, 1, 2, 3], signs]))
        let bars = try song.sheet(in: MusicKey(rawValue: 7)).bars
        #expect(bars.map { $0.opens == true } == [false, true, false, false] && bars.map { $0.closes ?? 0 } == [0, 0, 2, 0])
        #expect(bars.map { $0.ending ?? "" } == ["", "", "1", "2"])
        #expect(bars.map { ($0.signs ?? []).filter { $0.name != "harmony" }.map { "\($0.name) \($0.text ?? "")" } } == [["segno "], [], [], ["jump D.S. al Fine"]])
    }

    /// A scale is asked for over a chord whose scale has every note that the tune holds there for a beat; a shorter one may pass through it. F♯ is in no scale of G7, F and C are.
    @Test(arguments: [("F♯ for an eighth", [[38, 0, 4], [38, 1, 8], [39, 0, 8], [39, 0, 2]], true), ("F♯ for a beat less a sixteenth", [[38, 0, 4], [38, 1, 8, 1], [39, 0, 16], [39, 0, 2]], true), ("F♯ for a beat", [[38, 0, 4], [38, 1, 4], [39, 0, 2]], false),
                      ("F♯ for half a bar", [[38, 1, 2], [39, 0, 2]], false), ("all in it", [[38, 0, 4], [35, 0, 4], [39, 0, 2]], true)])
    func aScaleHasWhatTheTuneHolds(_ what: String, _ notes: [[Int]], _ suits: Bool) throws {
        let song = try #require(SongPassage(try MadeTunes.tune("X", chords: "G", notes: ["X": notes]), 0..<1))
        #expect(Question.suits(.init(id: "made@0-1", level: 1, isMinor: false, from: 0, to: 1920, more: [4, 7, "7"]), song, in: MusicKey(rawValue: 7)) == suits)
    }
}
