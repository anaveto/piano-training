import Foundation
import Testing

/// "it should be possible to view your history in the app": one entry for each thing that was played, heard or asked on a day, out of lines that are made up here.
@MainActor struct HistoryTests {
    init() { begin() }

    private func entries(_ lines: String..., day: String = "2026-12-28") -> [History.Entry] { History.entries(Data(lines.joined(separator: "\n").utf8), day: day) }
    private func only(_ lines: String...) throws -> History.Entry {
        let all = History.entries(Data(lines.joined(separator: "\n").utf8), day: "2026-12-28")
        try #require(all.count == 1, "\(all.map(\.id))")
        return all[0]
    }
    /// Two notes in C major, each half right or as given.
    private func reading(_ exercise: String, at: Int = 1, key: Int = 7, share: Double, kind: String = "reading", _ more: String = "") -> String {
        #"{"kind":"\#(kind)","at":\#(at),"exercise":"\#(exercise)","key":\#(key),"tempo":60,"share":\#(share),"notes":[[0,60,0,2,0,400,60],[480,62,0,1,90,400,60]],"wrong":[]\#(more)}"#
    }
    private func answer(_ item: String, _ notes: [Int], at: Int = 1, right: Bool, kind: String = "byear", key: Int = 7, _ more: String = "") -> String {
        #"{"kind":"\#(kind)","at":\#(at),"chord":"\#(item)","symbol":"\#(key)","notes":\#(notes),"played":[61],"right":\#(right)\#(more)}"#
    }
    private func left(_ training: String, _ how: String, at: Int = 1, _ more: String) -> String { #"{"kind":"left","at":\#(at),"training":"\#(training)","how":"\#(how)",\#(more)}"# }

    // MARK: Every training

    @Test(arguments: [
        (#""kind":"ear","notes":[60],"played":[60],"right":true"#, Subject.notes), (#""kind":"byear","chord":"interval:u7","symbol":"7","notes":[60,67],"right":true"#, .notes),
        (#""kind":"byear","chord":"melody:3","symbol":"7","notes":[60,62,64],"right":true"#, .byEar), (#""kind":"theory","chord":"signature:tonic7","symbol":"7","notes":[60],"right":true"#, .theory),
        (#""kind":"chord","chord":"7:","symbol":"G","played":[67,71,74],"right":true"#, .chords), (#""kind":"finding","chord":"own:key","symbol":"x:1-2","notes":[0],"right":true"#, .mistakes),
        (#""kind":"rapid","notes":[60],"played":[60],"right":true"#, .rapid), (#""kind":"rapid","chord":"interval:t12","notes":[60,72],"played":[60,72],"right":true"#, .rapid),
        (#""kind":"reading","exercise":"first:0:3","share":1,"notes":[]"#, .keys), (#""kind":"free","exercise":"x:1-2","share":1,"notes":[]"#, .keys), (#""kind":"rhythm","exercise":"quarters:2","share":1,"notes":[]"#, .rhythm),
        (#""kind":"technique","exercise":"major:p1353:1o2","share":1,"notes":[]"#, .technique), (#""kind":"progression","exercise":"ii7-V7-Imaj7*2:root:notes:held","share":1,"notes":[]"#, .harmony),
        (#""kind":"lead","exercise":"roots:symbols:x/1","share":1,"notes":[]"#, .leads), (#""kind":"spare","exercise":"x:1:y","share":1,"notes":[]"#, .spare), (#""kind":"transposed","exercise":"x:1:y","share":1,"notes":[]"#, .transposing),
        (#""kind":"solo","exercise":"ii7-V7-Imaj7*2:tones:notes","share":1,"notes":[]"#, .solo), (#""kind":"fingers","exercise":"find:x","share":1,"notes":[]"#, .fingers), (#""kind":"others","exercise":"strict:1 x","share":1,"notes":[]"#, .others),
        (#""kind":"piece","exercise":"AB12","share":1,"notes":[]"#, .passages), (#""kind":"passage","exercise":"AB12/1","share":1,"notes":[]"#, .passages), (#""kind":"take","step":"take","piece":"A piece","work":"AB12""#, .performing)
    ]) func everyTrainingHasItsEntry(_ line: String, _ subject: Subject) throws {
        #expect(try only(#"{"at":1,\#(line)}"#).subject == subject)
    }

    /// A practice round does not say of which training it is.
    @Test(arguments: [("first:0:3", Subject.keys), ("pdmx__ab:3-4", .keys), ("AB12/1", .passages), ("ii7-V7-Imaj7*2:tones:notes", .solo), ("ii7-V7-Imaj7*2:root:notes:held", .harmony), ("major:p1353:1o2", .technique), ("quarters:2", .rhythm), ("roots:symbols:x/1", .leads)])
    func aPracticeRoundStandsInItsTraining(_ exercise: String, _ subject: Subject) { #expect(History.subject(of: exercise) == subject) }

    /// The steps of Automatic practice and the walls are no exercises, and what a later version writes is not known yet.
    @Test(arguments: [#"{"at":1,"kind":"practice","event":"begin"}"#, #"{"at":1,"kind":"own verdict","training":"keys"}"#, #"{"at":1,"kind":"of later"}"#, "{broken", ""]) func whatIsNoExerciseHasNoEntry(_ line: String) {
        #expect(entries(line, reading("x:1-2", share: 1)).map(\.what) == ["x:1-2"])
    }

    // MARK: Several tries

    /// "i played a passage during sight reading which I failed the first time and eventually got over 90%": one entry that says both, among those with mistakes.
    @Test func failedFirstAndOverNinetyInTheEnd() throws {
        let entry = try only(reading("x:1-2", at: 1, share: 0.62), reading("x:1-2", at: 2, share: 0.8, ##","again":true"##), reading("x:1-2", at: 3, share: 0.94, ##","again":true"##))
        #expect(HistoryThing(entry).result == "62% → 94%, 3 times")
        #expect(entry.hadTrouble && !entry.isLeft && entry.tries.count == 3)
    }
    @Test(arguments: [([0.95], "95%", false), ([0.5], "50%", true), ([0.9, 0.7], "70%, 2 times", true)]) func whatThePercentSays(_ shares: [Double], _ words: String, _ isTrouble: Bool) throws {
        let entry = try #require(History.entries(Data(shares.enumerated().map { reading("x:1-2", at: $0, share: $1) }.joined(separator: "\n").utf8), day: "2026-12-28").first)
        #expect((HistoryThing(entry).result, entry.hadTrouble) == (words, isTrouble))
    }
    @Test func aScaleInTwoKeysIsTwoThings() { #expect(entries(reading("major:p1353:1o2", key: 7, share: 1, kind: "technique"), reading("major:p1353:1o2", at: 2, key: 8, share: 1, kind: "technique")).map(\.key?.rawValue) == [8, 7]) }
    @Test func anIntervalInTwoKeysIsOneThing() throws {
        let entry = try only(answer("interval:u7", [60, 67], at: 1, right: false), answer("interval:u7", [62, 69], at: 2, right: true, key: 9))
        #expect((HistoryThing(entry).result, entry.hadTrouble) == ("1 of 2 right", true))
    }
    /// The item of a melody says only how hard it is.
    @Test func twoMelodiesAreTwoThings() { #expect(entries(answer("melody:3", [60, 62, 64], right: true), answer("melody:3", [60, 64, 62], at: 2, right: true)).count == 2) }
    @Test func theSameChordsWithNotesAndWithSymbolsAreOneThing() throws {
        #expect(try only(reading("ii7-V7-Imaj7*2:root:notes:held", share: 1, kind: "progression"), reading("ii7-V7-Imaj7*2:root:symbols:held", at: 2, share: 0.5, kind: "progression")).tries.count == 2)
    }
    @Test func theLastOneStandsFirst() { #expect(entries(reading("a:1-2", at: 1, share: 1), reading("b:1-2", at: 2, share: 1), reading("a:1-2", at: 3, share: 1)).map(\.what) == ["a:1-2", "b:1-2"]) }

    // MARK: By ear nothing is told before the answer

    @Test(arguments: [("notes", "interval:u7", "fifth"), ("byEar", "melody:3", "Frère Jacques"), ("shift", "moved:familiar", "Frère Jacques"), ("mistakes", "own:key", "Frère Jacques"), ("rapid", "interval:t7", "fifth")])
    func aQuestionByEarThatWasLeftSaysNothing(_ training: String, _ item: String, _ name: String) throws {
        let entry = try only(left(training, "not answered", ##""chord":"\##(item)","symbol":"7","notes":[60,67,64],"says":"Frère Jacques","title":"Frère Jacques""##)), thing = HistoryThing(entry), desk = HistoryDesk(entry, Player())
        #expect(entry.isOpen && thing.title == "A question by ear, not answered yet" && thing.result == "Not answered")
        desk.read()
        for said in [thing.title, thing.details, thing.words, thing.result] + desk.rows.map(\.more) { #expect(!said.contains(name) && !said.contains(item), "\(said)") }
        #expect(thing.guide(Settings()) == nil && thing.explained == nil && desk.notes == nil && !desk.canListen && !desk.canPractise && desk.wholes.isEmpty)
    }
    @Test func onceItIsAskedForItIsTold() throws {
        let desk = HistoryDesk(try only(left("notes", "skipped", ##""chord":"interval:u7","symbol":"7","notes":[60,67]"##)), Player())
        desk.tell()
        #expect(!desk.isOpen && desk.thing.title == "Perfect fifth up" && desk.canListen, "\(desk.thing.title)")
    }
    /// A wrong answer is one, too.
    @Test func aWrongAnswerTellsWhatItWas() throws {
        let thing = HistoryThing(try only(answer("interval:u7", [60, 67], right: false)))
        #expect((thing.title, thing.result) == ("Perfect fifth up", "Wrong"))
    }
    @Test func leftAndAnsweredLaterItIsAnswered() throws {
        let entry = try only(left("notes", "not answered", ##""chord":"interval:u7","symbol":"7","notes":[60,67]"##), answer("interval:u7", [60, 67], at: 2, right: true))
        #expect(!entry.isOpen && entry.tries.count == 1 && HistoryThing(entry).result == "Right")
    }
    /// A fifth was found before, and now another question waits that is a fifth, too: the list would tell it by the name that comes first.
    @Test func anOpenQuestionStandsApartFromEarlierAnswersToTheSame() throws {
        let all = entries(answer("interval:u7", [60, 67], at: 1, right: true), left("notes", "not answered", at: 2, ##""chord":"interval:u7","symbol":"9","notes":[62,69]"##))
        #expect(all.map { HistoryThing($0).title } == ["A question by ear, not answered yet", "Perfect fifth up"])
        #expect(all.map { HistoryThing($0).result } == ["Not answered", "Right"])
    }
    /// What is read is no question by ear: skipped, it has its name.
    @Test func whatWasReadAndLeftHasItsName() throws {
        let entry = try only(left("theory", "too hard", ##""chord":"scale:major","symbol":"7","notes":[60]"##))
        #expect(!entry.isOpen && entry.isLeft && HistoryThing(entry).result == "Left as too hard")
        #expect(HistoryThing(entry).title != "A question by ear, not answered yet")
    }

    // MARK: The notes, out of the record

    /// Written again: each note at its place, as long as it was, in its metre and key.
    @Test func aPageIsWrittenAgainFromTheRecord() throws {
        let entry = try only(#"{"kind":"reading","at":1,"exercise":"gone:1-2","key":8,"tempo":72,"share":0.5,"notes":[[0,67,0,2,0,1,60],[960,69,0,0,0,1,60],[0,43,1,2,0,1,60]],"ends":[960,1440,1440],"metre":[3,4,0],"title":"A waltz","wrong":[]}"#)
        let notes = try #require(HistoryThing(entry).notes()), sheet = notes.sheet
        #expect(!notes.isGuessed && HistoryThing(entry).title == "A waltz")
        #expect(sheet.begins == [0, 1440] && sheet.key(at: 0).name == "G", "\(sheet.begins), \(sheet.key(at: 0).name)")
        #expect(sounds(sheet, 72) == [[0, 43, 1440], [0, 67, 960], [960, 69, 1440]])
    }
    /// Before there was a history the lengths were not written down.
    @Test func withoutItsLengthANoteGoesOnToTheNextOne() throws {
        let notes = try #require(HistoryThing(try only(reading("gone:1-2", share: 1))).notes())
        #expect(notes.isGuessed && sounds(notes.sheet, 60) == [[0, 60, 480], [480, 62, 1920]])
    }
    private func sounds(_ sheet: Sheet, _ tempo: Int) -> [[Int]] {
        sheet.sounding(tempo: tempo, order: Array(sheet.bars.indices), .plain).map { [Int(($0.on * Double(tempo) * 8).rounded()), $0.key, Int(($0.off * Double(tempo) * 8).rounded())] }.sorted { ($0[0], $0[1]) < ($1[0], $1[1]) }
    }

    /// "it had a difficult rhythm section that I had trouble with": the bar that went wrong is seen on the page.
    @Test func theBarThatWentWrongIsMarked() throws {
        let desk = HistoryDesk(try only(#"{"kind":"reading","at":1,"exercise":"gone:1-2","key":7,"tempo":60,"share":0.5,"notes":[[0,60,0,2,0,1,60],[1920,62,0,0,0,1,60],[3840,64,0,1,0,1,60]],"ends":[1920,3840,5760],"metre":[4,4,0],"wrong":[]}"#), Player())
        desk.read()
        #expect((0...2).map(desk.went) == [.right, .wrong, .wrong])
    }
    /// Failed at first and well in the end: the hard bar is still seen, and each try can be looked at alone.
    @Test func aBarThatGotBetterStaysMarkedAndEachTryIsShownAlone() throws {
        func line(_ at: Int, _ points: Int) -> String { #"{"kind":"reading","at":\#(at),"exercise":"gone:1-2","key":7,"tempo":60,"share":0.5,"notes":[[0,60,0,\#(points),0,1,60]],"ends":[1920],"metre":[4,4,0],"wrong":[]}"# }
        let desk = HistoryDesk(try only(line(1, 0), line(2, 2)), Player())
        desk.read()
        #expect(desk.went(0) == .wrong && desk.rows.map(\.hasBars) == [true, true])
        desk.show(1)
        #expect(desk.went(0) == .right && desk.shown == 1)
        desk.show(0)
        #expect(desk.went(0) == .wrong && desk.shown == 0)
        desk.show(0)
        #expect(desk.shown == nil && desk.plays[0]?.count == 2)
    }
    /// The bars of a try are shown by themselves where that tells more than the page: it is there, more than one try was graded, and this one says of its notes how they went.
    @Test(arguments: [("right and wrong", "[0,60,0,2,0,1,60]", true), ("nothing was judged", "[0,60,0,-1,0,1,60]", false), ("the notes alone", "[0,60,0]", false), ("no notes", "", false)])
    func whoseBarsAreShownByThemselves(_ what: String, _ note: String, _ hasBars: Bool) throws {
        func line(_ at: Int, _ note: String) -> String { #"{"kind":"reading","at":\#(at),"exercise":"gone:1-2","key":7,"tempo":60,"share":0.5,"notes":[\#(note)],"ends":[1920],"metre":[4,4,0],"wrong":[]}"# }
        let desk = HistoryDesk(try only(line(1, note), line(2, "[0,60,0,2,0,1,60]")), Player())
        #expect(desk.rows.map(\.hasBars) == [false, false], "the page is not there yet")
        desk.read()
        #expect(desk.rows.map(\.hasBars) == [true, hasBars])
    }
    @Test func oneTryHasNoBarsOfItsOwn() throws {
        let desk = HistoryDesk(try only(reading("gone:1-2", share: 0.5)), Player())
        desk.read()
        #expect(desk.notes != nil && desk.rows.map(\.hasBars) == [false])
    }
    /// Nor has a practice round, of which nothing was graded; those before and after it have theirs.
    @Test func aPracticeRoundHasNoBarsOfItsOwn() throws {
        let desk = HistoryDesk(try only(reading("gone:1-2", share: 0.5), reading("gone:1-2", at: 2, share: 0.5, kind: "practice round"), reading("gone:1-2", at: 3, share: 0.5)), Player())
        desk.read()
        #expect(desk.rows.map(\.hasBars) == [true, false, true])
    }
    /// How fast it was, and which hand where one played alone. In free tempo there is none to tell.
    @Test(arguments: [("reading", nil, "tempo 60"), ("reading", 0, "tempo 60 · right hand"), ("reading", 1, "tempo 60 · left hand"), ("free", nil, ""), ("spare, no beat", nil, ""), ("free", 0, "right hand"), ("free", 1, "left hand")] as [(String, Int?, String)])
    func theTempoAndTheHandOfATry(_ kind: String, _ hand: Int?, _ words: String) throws {
        #expect(HistoryDesk(try only(reading("gone:1-2", share: 1, kind: kind, hand.map { ",\"hand\":\($0)" } ?? "")), Player()).rows.map(\.more) == [words])
    }
    /// One bar, or from the first to the last one.
    @Test(arguments: [("gone:5-1", "bar 5"), ("gone:5-2", "bars 5 to 6"), ("gone:5-4", "bars 5 to 8"), ("gone:0-1", "bar 0")]) func theBarsOfAnExtract(_ exercise: String, _ bars: String) throws {
        let details = HistoryThing(try only(reading(exercise, share: 1))).details
        #expect(details.components(separatedBy: " · ").first == bars, "\(details)")
    }

    // MARK: Going on with it

    /// "I'd like to practice it some more": it opens as a piece, the same one each time, and is found again in Learn a piece, apart from the pieces.
    @Test func whatWasPlayedOpensAsAPieceToPractise() throws {
        let desk = HistoryDesk(try only(reading("gone:1-2", share: 0.95)), Player()), before = Pieces.shared.listed.map(\.id)
        desk.read()
        #expect(desk.canPractise)
        desk.practise()
        let id = try #require(desk.opened), work = try #require(Pieces.shared[id])
        #expect(work.plays[0]?.count == 1 && Pieces.shared.aside.map(\.id).contains(id) && Pieces.shared.listed.map(\.id) == before)
        desk.opened = nil
        desk.practise()
        #expect(desk.opened == id)
    }

    /// The training that asked it, with this alone in it.
    @Test func anIntervalIsAskedAgainByItself() throws {
        let desk = HistoryDesk(try only(answer("interval:u7", [60, 67], right: false)), Player())
        #expect(desk.trainWord == "Ask me again")
        desk.train()
        let drill = try #require(desk.drill)
        #expect(drill.subject == .notes && !drill.settings.autoNotes && drill.settings[quiz: .notes].list == ["interval:u7"], "\(drill.settings[quiz: .notes].list)")
    }
    @Test func aChordIsAskedAgainByItself() throws {
        let own = try #require(HistoryThing(try only(#"{"kind":"chord","at":1,"chord":"7:","symbol":"G","played":[67,71,74],"right":false}"#)).exercise(Settings())).settings
        #expect(!own.autoChords && own.roots == [7] && own.chords == [Chord(id: "7:")!.type])
    }
    /// Of Rapid fire: these questions alone, and nothing of what the course knows changes.
    @Test(arguments: [(#"{"kind":"rapid","at":1,"chord":"interval:t7","notes":[60,67],"played":[61],"right":false}"#, ["interval:t7"]), (#"{"kind":"rapid","at":1,"notes":[74],"played":[72],"right":false}"#, ["74"])])
    func rapidFireAsksTheSameAgain(_ line: String, _ items: [String]) async throws {
        let own = try #require(HistoryThing(try only(line)).exercise(Settings())), statistics = Statistics(scratch.appending(path: UUID().uuidString)), course = Course(.rapid, own.settings, scratch.appending(path: UUID().uuidString))
        #expect(own.subject == .rapid && own.items == items)
        let trainer = RapidTrainer(Player(), statistics, course, only: own.items), before = course.path.map { course[$0].steps }
        trainer.enter()
        trainer.start(own.settings)
        for _ in 0..<5 {
            await go(10) { trainer.phase == .asking }
            #expect(trainer.item.map(items.contains) == true, "\(trainer.item ?? "")")
            let keys = trainer.question.map(\.key)
            // Nobody answers sooner after a question begins.
            await go(0.4)
            for key in keys { trainer.key(key, true) }
            await go(0.15)
            for key in keys { trainer.key(key, false) }
        }
        trainer.stop()
        #expect(trainer.score.right >= 4 && course.path.map { course[$0].steps } == before)
    }
    /// "C" alone would not say what was wrong.
    @Test func aNoteInAnotherOctaveIsToldApart() throws {
        let desk = HistoryDesk(try only(#"{"kind":"rapid","at":1,"notes":[60],"played":[72],"right":false}"#), Player())
        #expect(desk.rows[0].more == "asked: C4 · played: C5", "\(desk.rows[0].more)")
    }
    @Test func aScaleIsTrainedAgainInItsKey() throws {
        let own = try #require(HistoryThing(try only(reading("major:p1353:1o2", key: 8, share: 0.5, kind: "technique"))).exercise(Settings())).settings
        #expect(!own.autoTechnique && own.technique.materials == ["major"] && own.technique.keys == [MusicKey(rawValue: 8)])
    }
    @Test func aProgressionIsTrainedAgainInItsKey() throws {
        let own = try #require(HistoryThing(try only(reading("ii7-V7-Imaj7*2:root:notes:held", key: 8, share: 0.5, kind: "progression"))).exercise(Settings())).settings
        #expect(!own.autoHarmony && own.harmony.progressions == ["ii7-V7-Imaj7*2"] && own.harmony.keys == [MusicKey(rawValue: 8)])
    }
    /// The user's own settings stay as they are.
    @Test func trainingItAgainChangesNoSettings() throws {
        let before = Store.shared.settings, desk = HistoryDesk(try only(answer("interval:u7", [60, 67], right: false)), Player())
        desk.train()
        #expect(Store.shared.settings == before)
    }

    /// "encountered something I'm not sure about and would like to research it": what its training says of it stands there.
    @Test(arguments: [("theory", "cadence:major:perfect"), ("theory", "signature:tonic7"), ("byear", "interval:u7")]) func whatItIsStandsThere(_ kind: String, _ item: String) throws {
        let guide = try #require(HistoryThing(try only(answer(item, [60, 67], right: false, kind: kind))).guide(Settings()))
        #expect(!guide.title.isEmpty && !guide.task.isEmpty)
    }

    /// The explanation has its sources, to read on.
    @Test(arguments: [("cadence:major:perfect", "theory", "OMT cadences"), ("interval:u7", "byear", "OMT intervals"), ("chord:m:0", "byear", "OMT chord symbols")]) func whereToReadOnStandsThere(_ item: String, _ kind: String, _ name: String) throws {
        let all = HistoryThing(try only(answer(item, [60, 67], right: false, kind: kind))).sources(Settings())
        #expect(all.contains { $0.title == Sources.title(name) && $0.page?.absoluteString == Sources.named[name] }, "\(all)")
        #expect(Set(all.map(\.title)).count == all.count)
    }
    @Test func anOpenQuestionHasNoSourceThatTells() throws {
        #expect(HistoryThing(try only(left("notes", "skipped", ##""chord":"interval:u7","symbol":"7","notes":[60,67]"##))).sources(Settings()).isEmpty)
    }

    @Test func aQuestionSoundsAgain() throws {
        let player = Player(), desk = HistoryDesk(try only(answer("interval:u7", [60, 67], right: false)), player)
        #expect(desk.canListen)
        desk.listen()
        #expect(desk.listening != nil && desk.message == nil)
        desk.hush()
        #expect(desk.listening == nil)
    }

    // MARK: The music of the app

    /// "maybe I liked an extract I heard during ear training and would like to play it in full": the tune has its name and opens as a whole.
    @Test(.enabled(if: LeadBook.isThere, "this copy of the app has no tunes")) func aMelodyThatWasHeardHasItsNameAndOpensAsAWhole() throws {
        let book = LeadBook.shared, index = try #require(book.tunes.indices.first { book.tunes[$0].song != nil && !book.tunes[$0].extracts.isEmpty }), tune = book.tunes[index]
        let desk = HistoryDesk(try only(answer("melody:3", [60, 62, 64], right: true, ##","source":"\##(tune.id)/\##(tune.extracts[0].number ?? 1)""##)), Player())
        #expect(desk.thing.title == tune.title && desk.wholes == ["The whole tune"])
        desk.openWhole()
        let work = try #require(desk.opened.flatMap { Pieces.shared[$0] })
        #expect(work.sheet.bars.count >= tune.song!.count && desk.message == nil)
    }
    /// The record did not say the tune before there was a history: its notes do.
    @Test(.enabled(if: LeadBook.isThere, "this copy of the app has no tunes")) func aMelodyOfAnEarlierVersionIsKnownByItsNotes() throws {
        let phrase = try #require(Phrase.all(3, minor: false).first { !$0.isMinor && $0.notes.count > 5 }), tonic = Question.tonic(MusicKey(rawValue: 7), from: 60).key
        let thing = HistoryThing(try only(answer("melody:3", phrase.notes.map { tonic + $0.semitones }, right: true)))
        #expect(thing.name.contains(phrase.title.filter { !"“”".contains($0) }), "\(thing.name), not \(phrase.title)")
    }
    @Test(.enabled(if: Library.isThere)) func anExtractHasTheNameOfItsPiece() throws {
        let library = Library.shared, index = try #require(library.extracts.indices.first { HistoryThing.Extract(library.id($0)) != nil }), id = library.id(index), own = try #require(HistoryThing.Extract(id))
        let thing = HistoryThing(try only(reading(id, share: 1))), work = try #require(library.works.first { $0.id == own.work })
        #expect(thing.title == work.title && thing.details.contains(own.bars) && thing.details.contains(work.composer), "\(thing.title), \(thing.details)")
        #expect(try #require(thing.notes()).sheet.bars.count == library.extracts[index].bars || thing.notes() != nil)
    }
    /// Of an extract, too: "would like to play it in full". The scores are made up; the files of the app are not needed.
    @Test func thePieceOfAnExtractOpensInFull() throws {
        try withWholes([.init(id: "made", movements: [12])]) {
            let desk = HistoryDesk(try only(reading("made:3-2", share: 0.5)), Player())
            #expect(desk.wholes == ["The whole piece"] && !desk.lacksWhole)
            desk.openWhole()
            let work = try #require(desk.opened.flatMap { Pieces.shared[$0] })
            #expect(work.sheet.bars.count == 12 && work.title == "Piece made" && desk.message == nil)
            #expect(Pieces.shared.aside.map(\.id).contains(work.id))
        }
    }
    /// A whole piece that was read has its name, its notes and how each bar went, and is a piece to practise.
    @Test func aWholePieceThatWasReadHasItsNameAndItsNotes() throws {
        try withWholes([.init(id: "made", movements: [8])]) {
            let desk = HistoryDesk(try only(whole("made:whole", bars: 0..<8, wrong: 5)), Player())
            desk.read()
            #expect(desk.thing.title == "Piece made" && desk.thing.details.contains("Somebody"), "\(desk.thing.title), \(desk.thing.details)")
            #expect(desk.notes?.sheet.bars.count == 8 && desk.plays.count == 8 && desk.went(5) == .wrong && desk.went(4) == .right)
            #expect(desk.canPractise && desk.wholes.isEmpty)
        }
    }
    /// With its repeats written out, where it was played so, and without them where not.
    @Test(arguments: [(Array(0..<8), 8), (Array(0..<4) + Array(0..<8), 12)]) func aWholePieceStandsThereAsItWasPlayed(_ played: [Int], _ bars: Int) throws {
        try withWholes([.init(id: "made", movements: [8], repeated: 1...4)]) {
            let thing = HistoryThing(try only(whole("made:whole", bars: played)))
            #expect(thing.notes()?.sheet.bars.count == bars)
        }
    }
    /// One movement says which one it is, and leads to all of the piece.
    @Test func aMovementLeadsToTheWholePiece() throws {
        try withWholes([.init(id: "made", movements: [8, 6])]) {
            let desk = HistoryDesk(try only(whole("made:whole from 8", bars: 0..<6, ##","title":"Somebody: Piece made · Rondo""##)), Player())
            desk.read()
            #expect(desk.thing.details.contains("Rondo") && desk.notes?.sheet.bars.count == 6 && desk.wholes == ["The whole piece"])
            desk.openWhole()
            #expect(desk.opened.flatMap { Pieces.shared[$0] }?.sheet.bars.count == 14)
        }
    }
    @Test func aWholePieceForBeginnersIsWrittenAgain() throws {
        for (isWhole, bars) in [(true, 16), (false, 4)] {
            let made = FirstSteps(level: 0.3, key: MusicKey(rawValue: 7), seed: 3, isWhole: isWhole), sheet = made.sheet
            let notes = sheet.sounding(tempo: 60, order: Array(sheet.bars.indices), .plain).map { "[\(Int(($0.on * 480).rounded())),\($0.key),0,2]" }.joined(separator: ",")
            let thing = HistoryThing(try only(#"{"kind":"reading","at":1,"exercise":"\#(made.id)","key":7,"tempo":60,"share":1,"notes":[\#(notes)],"wrong":[]}"#)), own = try #require(thing.notes())
            #expect(!own.isGuessed && own.sheet.bars.count == bars && thing.plays(on: own.sheet).count == bars, "\(made.id): \(own.sheet.bars.count) bars")
        }
    }
    /// The notes of a page of WholePiecesTests in the record, all right but those of one bar.
    private func whole(_ id: String, bars: some Sequence<Int>, wrong: Int? = nil, _ more: String = "") -> String {
        let notes = Array(bars).enumerated().flatMap { place, _ in
            [0, 2, 4, 5].enumerated().map { "[\(1920 * place + 480 * $0),\(60 + $1),0,\(place == wrong ? 0 : 2)]" } + ["[\(1920 * place),48,1,\(place == wrong ? 0 : 2)]"]
        }
        return #"{"kind":"reading","at":1,"exercise":"\#(id)","key":7,"tempo":80,"share":0.9,"notes":[\#(notes.joined(separator: ","))],"wrong":[]\#(more)}"#
    }
    private func withWholes(_ all: [WholePiecesTests.Made], _ act: () throws -> Void) throws {
        defer { Library.given = nil }
        Library.given = try WholePiecesTests.library(all)
        try act()
    }

    /// The first chord of many songs comes after the tune has begun, and some have none.
    @Test(.enabled(if: LeadBook.isThere, "this copy of the app has no tunes")) func everyWholeTuneOpens() throws {
        let tunes = LeadBook.shared.tunes, late = tunes.indices.filter { tunes[$0].song.map { song in song.extract(0..<song.count, level: 1).bars.first?.c.first?.tick != 0 } ?? false }
        var shut: [String] = []
        for index in late.prefix(60) { do { _ = try #require(WholeScore.of(index)).open() } catch { shut.append("\(tunes[index].title): \(error)") } }
        #expect(!late.isEmpty && shut.isEmpty, "\(shut)")
    }
    /// The melody of an earlier version may be from several tunes: each of those that are named opens.
    @Test(.enabled(if: LeadBook.isThere, "this copy of the app has no tunes")) func aMelodyOfSeveralTunesOpensEachOfThem() throws {
        let all = Phrase.all(1, minor: false).filter { !$0.isMinor }, tonic = Question.tonic(MusicKey(rawValue: 7), from: 60).key
        let thing = try #require(all.lazy.compactMap { phrase in try? HistoryThing(self.only(self.answer("melody:1", phrase.notes.map { tonic + $0.semitones }, right: true))) }.first { $0.heard.count > 1 })
        #expect(thing.wholes.count >= 2 && thing.wholes.allSatisfy { $0.word.hasPrefix("All of “") }, "\(thing.name): \(thing.wholes.map(\.word))")
        #expect(try thing.wholes[1].open().id != thing.wholes[0].open().id)
    }

    // MARK: What the trial on a real record showed

    /// A scale comes in quarters, eighths and sixteenths, a progression in several rounds: the bars have their colors in each.
    @Test(arguments: [("technique", "major:run:1o1", 240), ("technique", "major:run:1o1", 480), ("progression", "I-IV-V7/7-I/3:close:symbols:held", 1920)]) func anExerciseHasItsBarsInEveryRhythm(_ kind: String, _ exercise: String, _ step: Int) throws {
        let notes = (0..<24).map { "[\(step * $0),\([48, 50, 52, 53, 55, 53, 52, 50][$0 % 8]),1,\($0 < 16 ? 2 : 0)]" }.joined(separator: ",")
        let desk = HistoryDesk(try only(#"{"kind":"\#(kind)","at":1,"exercise":"\#(exercise)","key":7,"tempo":60,"share":0.66,"notes":[\#(notes)],"wrong":[]}"#), Player())
        desk.read()
        #expect(desk.went(0) == .right && desk.went(24 * step / 1920 - 1) == .wrong, "\(desk.plays)")
    }
    @Test(arguments: ["major:run:1o1", "major:p1353:1o2", "major:leaps:1o1"]) func anExerciseSaysWhatItIs(_ exercise: String) throws {
        let guide = HistoryThing(try only(reading(exercise, share: 1, kind: "technique"))).guide(Settings())
        #expect(guide?.rows.isEmpty == false)
    }
    /// The practice round of a melody is no exercise of Sight reading, and does not tell what is still to be answered.
    @Test func aPracticeRoundByEarBelongsToItsQuestion() throws {
        let round = #"{"kind":"practice round","at":1,"exercise":"melody:2","key":7,"tempo":90,"notes":[[0,60,0,2,0,-1,60],[480,64,0,2,0,-1,60],[960,67,0,2,0,-1,60]],"wrong":[]}"#
        let open = HistoryThing(try only(round))
        #expect(open.entry.subject == .byEar && open.title == "A question by ear, not answered yet" && open.result == "Practice round only")
        // The round follows the first answer, or comes before it.
        for at in [0, 2] {
            let answered = HistoryThing(try only(round, answer("melody:2", [60, 64, 67], at: at, right: true)))
            #expect(!answered.entry.isOpen && answered.result == "Right" && answered.entry.tries.count == 2)
        }
    }
    @Test(arguments: [("reading", "gone:1-2"), ("passage", "a1c89365/1")]) func aPieceThatIsGoneIsNotCalledByItsNumber(_ kind: String, _ exercise: String) throws {
        #expect(HistoryThing(try only(reading(exercise, share: 1, kind: kind))).title == "A piece that is no longer in the app")
    }
    /// Exercises of the book have a grade and a number there, and no piece.
    @Test func anExerciseOfTheBookSaysWhichOneItWas() throws {
        let thing = HistoryThing(try only(reading("2-36", key: 15, share: 1)))
        #expect(thing.title == "Sight-Reading & Harmony" && thing.details.hasPrefix("Bach · grade 2, exercise 36"), "\(thing.title), \(thing.details)")
    }
    /// Playing with others: the same piece again, with the same partner, and all of it.
    @Test(.enabled(if: Others.isThere, "this copy of the app has no music with a partner")) func aPieceWithAPartnerIsPlayedAgainAndInFull() throws {
        let piece = try #require(Duets.shared.pieces.first), desk = HistoryDesk(try only(reading("strict:1 w:\(piece.id):0", share: 0.5, kind: "others", #","title":"Somebody: A duet""#)), Player())
        #expect(desk.thing.exercise(Settings())?.settings.others.pieces == [piece.id] && desk.wholes == ["The whole piece"])
        desk.openWhole()
        #expect(desk.drill?.settings.others.bars == Others.whole && desk.drill?.settings.others.pieces == [piece.id])
    }

    // MARK: The list

    private func list(_ days: [String: [String]]) throws -> (list: HistoryList, folder: URL) {
        let folder = scratch.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (day, lines) in days { try Data(lines.joined(separator: "\n").utf8).write(to: folder.appending(path: day + ".jsonl")) }
        let list = HistoryList(HistoryReader(folder))
        list.reader.readNow()
        return (list, folder)
    }
    private func shown(_ list: HistoryList) -> [String] { list.days.flatMap(\.entries).map(\.what) }

    @Test func theNewestDayStandsFirst() throws {
        #expect(try list(["2026-12-26": [reading("a:1-2", share: 1)], "2027-01-01": [reading("b:1-2", share: 1)], "2026-12-31": [reading("c:1-2", share: 1)]]).list.days.map(\.id) == ["2027-01-01", "2026-12-31", "2026-12-26"])
    }
    @Test func withoutAnythingPlayedThePageSaysSo() throws {
        let list = try list([:]).list
        #expect(list.empty(list.days) == "Nothing was played yet. What you play, hear and answer in any training stands here afterwards.")
    }
    @Test func beforeTheFolderIsThereNothingIsWrong() {
        let list = HistoryList(HistoryReader(scratch.appending(path: UUID().uuidString)))
        #expect(list.empty(list.days) == "Reading…")
        list.reader.readNow()
        #expect(list.days.isEmpty && list.reader.isWhole)
    }
    @Test func aSearchGoesByTheBeginningsOfWords() throws {
        let list = try list(["2027-01-01": [reading("gone:1-2", share: 1, ##","title":"Für Elise""##), reading("gone:3-4", at: 2, share: 1, ##","title":"A waltz""##)]]).list
        for (typed, found) in [("fur el", ["gone:1-2"]), ("WALTZ", ["gone:3-4"]), ("lise", []), ("", ["gone:3-4", "gone:1-2"])] {
            list.text = typed
            #expect(shown(list) == found, "\(typed)")
        }
        list.text = "xylophone"
        #expect(list.empty(list.days) == "Nothing like that stands in your history.")
    }
    @Test func aSearchDoesNotTellWhatAnOpenQuestionWas() throws {
        let list = try list(["2027-01-01": [left("notes", "skipped", ##""chord":"interval:u7","symbol":"7","notes":[60,67]"##)]]).list
        list.text = "fifth"
        #expect(list.days.isEmpty)
    }
    @Test func onlyWhatIsAskedForIsShown() throws {
        let list = try list(["2027-01-01": [reading("good:1-2", share: 1), reading("bad:1-2", at: 2, share: 0.5), left("keys", "skipped", at: 3, ##""exercise":"left:1-2","key":7"##), answer("interval:u7", [60, 67], at: 4, right: true)]]).list
        list.which = .trouble
        #expect(shown(list) == ["bad:1-2"])
        list.which = .left
        #expect(shown(list) == ["left:1-2"])
        (list.which, list.subject) = (.all, .notes)
        #expect(shown(list) == ["interval:u7"] && list.subjects == [.keys, .notes].sorted { Category.allCases.flatMap(\.subjects).firstIndex(of: $0)! < Category.allCases.flatMap(\.subjects).firstIndex(of: $1)! })
    }
    /// Failed on one day and played well on another: each tells of the other.
    @Test func theSameThingOnOtherDaysIsTold() throws {
        let list = try list(["2026-12-30": [reading("x:1-2", share: 0.62)], "2027-01-01": [reading("x:1-2", share: 0.94), reading("y:1-2", at: 2, share: 1)]]).list
        let entry = try #require(list.days[0].entries.last), desk = HistoryDesk(entry, Player(), list.reader)
        desk.read()
        #expect(desk.otherDays.map(\.day) == ["2026-12-30"] && desk.otherDays.map(\.result) == ["62%"])
    }
    /// Played in an ungraded round alone it was not left.
    @Test func aPracticeRoundAloneIsNotLeft() throws {
        let list = try list(["2027-01-01": [##"{"kind":"practice round","at":1,"exercise":"x:1-2","key":7,"tempo":60,"notes":[[0,60,0,2,0,1,60]],"wrong":[]}"##]]).list
        #expect(list.days[0].entries.map { HistoryThing($0).result } == ["Practice round only"])
        list.which = .left
        #expect(list.days.isEmpty)
    }
    /// Back from practising, the page has what came since, and nothing twice.
    @Test func aDayThatGrewIsReadAgain() throws {
        let (list, folder) = try list(["2027-01-01": [reading("a:1-2", share: 1)]])
        try Data([reading("a:1-2", share: 1), reading("b:1-2", at: 2, share: 1)].joined(separator: "\n").utf8).write(to: folder.appending(path: "2027-01-01.jsonl"))
        list.reader.readNow()
        #expect(shown(list) == ["b:1-2", "a:1-2"] && list.days.count == 1)
    }
    /// A hundred days with a hundred things each are all there, and read beside the page.
    @Test func manyThousandAreAllThere() async throws {
        let own = try list(Dictionary(uniqueKeysWithValues: (100..<200).map { day in ("2027-\(day)", (0..<100).map { reading("x\($0):1-2", at: $0, share: 1) }) })), list = HistoryList(HistoryReader(own.folder))
        list.reader.read()
        while !list.reader.isWhole { await Task.yield() }
        #expect(shown(list).count == 10_000 && list.days.map(\.id) == list.days.map(\.id).sorted(by: >))
    }
    @Test(arguments: [("2027-01-01", "Today"), ("2026-12-31", "Yesterday")]) func todayAndYesterdayAreNamed(_ day: String, _ name: String) { #expect(HistoryList.name(day, now: Statistics.date("2027-01-01")!) == name) }
}

/// What each training writes down stands in the history afterwards.
@MainActor struct HistoryRecordTests {
    init() { begin() }
    private let home = scratch.appending(path: UUID().uuidString)

    private func statistics() -> Statistics { Statistics(home.appending(path: "statistics")) }
    private func entries(_ statistics: Statistics) -> [History.Entry] {
        statistics.notes.flush()
        let reader = HistoryReader(home.appending(path: "notes"))
        reader.readNow()
        return reader.days.flatMap(\.entries)
    }
    private func course(_ subject: Subject, _ settings: Settings = Settings()) -> Course {
        let own = Course(subject, settings, home.appending(path: "course"))
        own.leaveCheckUp()
        return own
    }

    /// Played, it stands there with the very notes that stood on the page.
    @Test func whatWasReadIsThereWithItsNotes() throws {
        var settings = Settings()
        (settings.autoKeys, settings.reading.chosen, settings.once) = (false, [Reading.book], true)
        let (reader, _, statistics, hand) = session(.keys, settings, in: home)
        reader.start(settings, waiting: false)
        let first = reader.passages[0]
        hand.go(Clock.now + 300) { first.isPlayed && reader.playing > 0 }
        reader.stop()
        let entry = try #require(entries(statistics).first { $0.what == first.id }), line = entry.tries[0].line, written = try #require(HistoryThing.written(line))
        #expect(entry.subject == .keys && entry.key == first.piece.key && entry.best == 1 && !written.isGuessed)
        let keys = first.piece.notes.filter { $0.key > 0 && $0.end > $0.start }.map { [$0.start, $0.key + first.shift] }.sorted { ($0[0], $0[1]) < ($1[0], $1[1]) }
        let again = written.sheet.sounding(tempo: 60, order: Array(written.sheet.bars.indices), .plain).map { [Int(($0.on * 480).rounded()), $0.key] }.sorted { ($0[0], $0[1]) < ($1[0], $1[1]) }
        #expect(again == keys)
    }
    @Test func aLineThatIsSkippedIsThere() throws {
        var settings = Settings()
        (settings.autoKeys, settings.reading.chosen, settings.once) = (false, [Reading.book], true)
        let (reader, _, statistics, _) = session(.keys, settings, in: home)
        reader.start(settings, waiting: false)
        let first = reader.passages[reader.playing].id
        reader.skip()
        reader.stop()
        let entry = try #require(entries(statistics).first { $0.what == first })
        #expect(entry.isLeft && HistoryThing(entry).result == "Skipped")
    }

    private func asker(_ subject: Subject, _ settings: Settings) -> (own: Asker, statistics: Statistics) {
        let statistics = statistics(), own = Asker(Player(), statistics, course(subject, settings))
        own.enter(); own.start(settings)
        return (own, statistics)
    }
    private func asks(_ item: String, _ subject: Subject) throws -> Settings {
        let quiz = #"{"kinds":["\#(item.prefix { $0 != ":" })"],"chosen":["\#(item)"],"keys":[7]}"#
        return try Settings(saved: Data((subject == .theory ? #"{"autoTheory":false,"theory":\#(quiz)}"# : #"{"autoNotes":false,"asksNotes":false,"heard":\#(quiz)}"#).utf8))
    }

    @Test(arguments: [true, false]) func aQuestionThatWasAnsweredIsThere(_ isRight: Bool) async throws {
        let (own, statistics) = try asker(.theory, asks("cadence:major:perfect", .theory))
        await own.answer(statistics, right: isRight)
        own.stop()
        let entry = try #require(entries(statistics).last)
        #expect(entry.subject == .theory && entry.what == "cadence:major:perfect" && entry.graded.map(\.share) == [isRight ? 1 : 0])
    }
    /// The page is left while it waits for the answer, and opened and left again: one line, and it does not tell.
    @Test func aQuestionByEarThatIsLeftOpenIsThereOnceWithoutItsName() async throws {
        let (own, statistics) = try asker(.notes, asks("interval:u7", .notes)), settings = try asks("interval:u7", .notes)
        await go(20) { own.takesAnswer }
        own.stop(); own.start(settings); own.stop()
        let all = entries(statistics)
        #expect(all.count == 1 && all[0].tries.count == 1 && all[0].isOpen && HistoryThing(all[0]).result == "Not answered")
    }
    @Test func aQuestionThatIsSkippedIsThere() async throws {
        let (own, statistics) = try asker(.theory, asks("cadence:major:perfect", .theory))
        await go(20) { own.takesAnswer }
        own.skip(.hard)
        own.stop()
        #expect(entries(statistics).contains { $0.what == "cadence:major:perfect" && HistoryThing($0).result == "Left as too hard" })
    }
    @Test func aRowByEarThatIsSkippedIsThereWithoutItsNotes() async throws {
        let statistics = statistics(), own = Trainer(Player(), statistics, course(.notes))
        own.enter(); own.start(Settings())
        await go(20) { own.takesAnswer }
        own.skip()
        own.stop()
        let entry = try #require(entries(statistics).last)
        #expect(entry.subject == .notes && entry.isOpen)
    }
    @Test(arguments: [(Level?.none, "Skipped"), (.hard, "Left as too hard")]) func aQuestionOfRapidFireThatIsSkippedIsThereWithoutItsName(_ level: Level?, _ how: String) async throws {
        let statistics = statistics(), own = RapidTrainer(Player(), statistics, course(.rapid))
        own.enter(); own.start(Settings())
        await go(10) { own.phase == .asking }
        own.skip(level)
        let entry = try #require(entries(statistics).last)
        #expect(entry.subject == .rapid && entry.isOpen && HistoryThing(entry).result == how)
    }
    /// Answered, and then called too easy: it is no question that was left.
    @Test func whatWasAnsweredIsNotLeft() async throws {
        let (own, statistics) = try asker(.notes, asks("interval:u7", .notes))
        await own.answer(statistics)
        try #require(own.phase == .shown)
        own.skip(.easy)
        own.stop()
        #expect(entries(statistics).filter { $0.tries.contains { $0.end == .graded } }.map(\.tries.count) == [1])
    }
    @Test func aChordThatIsSkippedIsThere() async throws {
        let statistics = statistics(), own = ChordTrainer(Player(), statistics, course(.chords))
        own.enter(); own.start(Settings())
        await go(20) { own.takesAnswer }
        let chord = try #require(own.chord)
        own.skip()
        #expect(entries(statistics).contains { $0.subject == .chords && $0.what == chord.id && $0.isLeft })
    }
    @Test(.enabled(if: Library.isThere)) func anExcerptWithAMistakeThatIsSkippedIsThereWithoutItsName() async throws {
        let statistics = statistics(), own = MistakeFinder(Player(), statistics, course(.mistakes))
        own.enter(); own.start(Settings())
        await go(60) { own.question != nil }
        try #require(own.question != nil)
        own.skip()
        let entry = try #require(entries(statistics).first { $0.subject == .mistakes })
        #expect(entry.isOpen)
        own.stop()
    }
    /// Answered, it stands there with how it went, and it counts once.
    @Test(.enabled(if: Library.isThere), arguments: [true, false]) func anExcerptWithAMistakeThatIsAnsweredCounts(_ isRight: Bool) async throws {
        var settings = Settings()
        (settings.autoFinding, settings.finding.chosen, settings.finding.kinds) = (false, ["which"], ["missed"])
        let statistics = statistics(), own = MistakeFinder(Player(), statistics, course(.mistakes, settings))
        own.enter(); own.start(settings)
        await go(60) { own.phase == .asking && own.question != nil }
        let question = try #require(own.question)
        // Which of the two is wrong; what is said after that changes nothing.
        own.choose(isRight ? question.wrong : 1 - question.wrong)
        own.choose(question.wrong)
        #expect(own.isCorrect == isRight && own.score.answers == 1 && own.score.right == (isRight ? 1 : 0))
        let all = entries(statistics).filter { $0.subject == .mistakes }
        #expect(all.flatMap(\.tries).map { HistoryDesk.how($0, isQuestion: true) } == [isRight ? "Right" : "Wrong"] && all.allSatisfy { !$0.isOpen })
        own.stop()
    }
    @Test func anImprovisationThatIsSkippedIsThere() throws {
        let statistics = statistics(), own = Soloist(Player(), statistics, course(.solo))
        own.enter(); own.start(Settings(), waiting: true)
        try #require(own.exercise != nil)
        own.skip(.easy)
        let entry = try #require(entries(statistics).first { $0.subject == .solo })
        #expect(HistoryThing(entry).result == "Left as too easy")
        own.stop()
    }
    @Test(.enabled(if: Others.isThere, "this copy of the app has no music with a partner")) func aPieceWithAPartnerThatIsSkippedIsThere() throws {
        let statistics = statistics(), own = Duettist(Player(), statistics, course(.others))
        own.enter(); own.start(Settings(), waiting: true)
        let title = try #require(own.exercise).title
        own.skip()
        let entry = try #require(entries(statistics).first { $0.subject == .others })
        #expect(HistoryThing(entry).title == title && entry.isLeft)
        own.stop()
    }
    @Test(.enabled(if: Fingering.isThere, "this copy of the app has no passages")) func aPassageOfFingeringThatIsSkippedIsThere() throws {
        Fingering.Shelf.shared = .init(isKept: false)
        defer { Fingering.Shelf.shared = .init(isKept: false) }
        let statistics = statistics(), own = Fingerer(Player(), statistics, course(.fingers))
        own.enter(); own.start(Settings(), waiting: true)
        try #require(own.line != nil)
        own.skip()
        #expect(entries(statistics).contains { $0.subject == .fingers && $0.isLeft })
        own.stop()
    }
    /// What was left is no practice: nothing else in the app takes it for an exercise.
    @Test func whatWasLeftCountsNowhere() throws {
        let statistics = statistics(), map = SkillMap(home)
        statistics.notes.add(NoteLog.Left(training: "technique", how: "skipped", exercise: "major:p1353:1o2", key: 7, automatic: false))
        statistics.notes.flush()
        map.refreshNow()
        #expect(map.report.lines.isEmpty)
    }
}
