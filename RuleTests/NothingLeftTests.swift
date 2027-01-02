import Foundation
import Testing

/// A training of which nothing can be asked ends. It never ends the app, computes without an end or stands still with nothing on its page.
@MainActor struct NothingLeftTests {
    init() { begin() }

    /// Learn a piece has the player's own pieces; a performance is no work that goes on by itself.
    private static let trainings = Subject.allCases.filter { ![.passages, .performing].contains($0) }
    /// One key, and an octave: hardly anything lies on them. While the music is not measured yet, sight reading looks for seconds for what lies on one key; the book has its own test.
    private func few(_ subject: Subject) -> [ClosedRange<Int>] { subject == .keys ? [60...71] : [60...60, 60...71] }

    private func settings(_ subject: Subject, _ isAutomatic: Bool, _ keys: ClosedRange<Int>? = nil) throws -> Settings {
        var own = try Settings(saved: Data(#"{"heard":{},"earMetronome":false}"#.utf8))
        if !isAutomatic { own = try byHand(own, subject) }
        if let keys { (own.keyCount, own.keyRange) = (keys.count, keys) }
        return own
    }
    private func byHand(_ own: Settings, _ subject: Subject) throws -> Settings {
        var all = try JSONSerialization.jsonObject(with: JSONEncoder().encode(own)) as! [String: Any]
        for name in all.keys where name.hasPrefix("auto") && all[name] is Bool { all[name] = false }
        return try Settings(saved: JSONSerialization.data(withJSONObject: all))
    }
    private func desk(_ subject: Subject, _ settings: Settings) throws -> Bench { try Bench(subject, #require(String(data: JSONEncoder().encode(settings), encoding: .utf8))) }

    /// What is wrong: while a training runs something to play or to answer stands there; where it has ended the question is gone, and it says why.
    private func fault(_ desk: Bench) -> String? {
        func asks(_ runs: Bool, _ isOpen: Bool, _ gone: String?) -> String? { runs ? isOpen ? nil : "it runs, and nothing is asked" : isOpen ? "it has ended, and a question stands there" : gone == nothingToAsk ? nil : "it has ended without a word" }
        return switch desk.engine {
        case let own as SightReader: own.phase == .playing && !own.passages.indices.contains(own.playing) ? "it runs, and nothing is to be played" : nil
        case let own as Asker: asks(own.phase != .stopped, own.question != nil, own.gone)
        case let own as ChordTrainer: asks(own.chord != nil, own.chord != nil, own.gone)
        case let own as EarTrainer: own.part == .notes ? asks(own.notes.phase != .stopped, !own.notes.question.isEmpty, own.gone) : own.part == .short ? asks(own.short.phase != .stopped, own.short.question != nil, own.gone) : nil
        case let own as Soloist: own.phase == .stopped ? own.exercise != nil ? "it has ended, and an exercise stands there" : own.report == nil ? "it has ended without a word" : nil : own.exercise == nil ? "it runs, and nothing is to be played" : nil
        case let own as MistakeFinder: asks(own.phase != .stopped, own.question != nil, own.isOut ? nothingToAsk : nil)
        case let own as RapidTrainer: asks(own.phase != .stopped, own.phase == .starting || !own.question.isEmpty, own.isOut ? nothingToAsk : nil)
        case let own as Fingerer: asks(own.phase != .stopped, own.line != nil, own.isOut ? nothingToAsk : nil)
        case let own as Duettist: asks(own.phase != .stopped, own.exercise != nil, own.isOut ? nothingToAsk : nil)
        default: "another training"
        }
    }

    @Test(arguments: trainings, [true, false]) func withHardlyAnyKeysItBeginsOrIsOver(_ subject: Subject, _ isAutomatic: Bool) async throws {
        for keys in few(subject) {
            let desk = try desk(subject, settings(subject, isAutomatic, keys))
            desk.pedal()
            await desk.go(3)
            let fault = fault(desk)
            #expect(fault == nil, "\(fault ?? "") on \(keys.count) keys")
            desk.engine.stop()
        }
    }

    @Test(arguments: trainings, [true, false]) func whereTheKeysGoInTheMiddleItGoesOnOrIsOver(_ subject: Subject, _ isAutomatic: Bool) async throws {
        for keys in few(subject) {
            let desk = try desk(subject, settings(subject, isAutomatic))
            desk.pedal()
            await desk.go(3)
            desk.around.settings = try settings(subject, isAutomatic, keys)
            desk.look()
            await desk.go(3)
            let fault = fault(desk)
            #expect(fault == nil, "\(fault ?? "") on \(keys.count) keys")
            desk.engine.stop()
        }
    }

    /// What asks says why nothing comes, also after a key; Automatic practice hears of it and goes on. With all keys back it asks again.
    @Test(arguments: [Subject.byEar, .shift, .chords]) func whereNothingLiesOnTheKeysTheReasonStaysUntilTheyAreBack(_ subject: Subject) async throws {
        let desk = try desk(subject, settings(subject, true)), own = try #require(desk.engine as? any Asking)
        var told = 0
        own.onEmpty = { told += 1 }
        desk.pedal()
        await desk.go(3)
        desk.around.settings = try settings(subject, true, 60...60)
        desk.look()
        await desk.go(1)
        desk.press(60)
        #expect(own.isOut && own.gone == nothingToAsk && told == 1)
        desk.around.settings = try settings(subject, true)
        desk.look()
        await desk.go(3)
        #expect(!own.isOut && own.gone != nothingToAsk && fault(desk) == nil, "\(fault(desk) ?? "")")
        own.stop()
    }

    /// Automatic, but only with what is chosen, and nothing is.
    private static let bare = #"{"transposing":{"chosen":true,"far":[]}}"#

    @Test func withNothingChosenTransposingDoesNotBegin() throws {
        let desk = try Bench(.transposing, Self.bare)
        desk.pedal()
        #expect(!desk.run.running && desk.reader?.passages.isEmpty == true)
    }

    /// What is on the page is still played, and after it comes nothing.
    @Test func withTheLastChoiceTakenOutTransposingEndsAfterTheExercise() async throws {
        let desk = try Bench(.transposing, #"{"transposing":{"chosen":true}}"#)
        desk.pedal()
        await desk.go(3)
        try #require(desk.run.running)
        desk.around.settings = try Settings(saved: Data(Self.bare.utf8))
        desk.look()
        let reader = try #require(desk.reader)
        #expect(reader.passages.count <= reader.playing + 1, "another one stands ready")
        await desk.go(120) { !desk.run.running }
        #expect(!desk.run.running && reader.phase == .stopped && reader.answered == reader.passages.count)
    }

    /// Single notes are asked, and then only one key is left, which is none of them: the question goes with the others.
    @Test func whereTheNotesOfAQuestionGoItGoesToo() async throws {
        var own = Settings()
        (own.autoLow, own.autoHigh, own.heard.limited, own.heard.kinds) = (70, 72, true, [])
        let desk = try desk(.notes, own), ear = try #require(desk.engine as? EarTrainer)
        desk.pedal()
        await desk.go(3)
        try #require(ear.part == .notes && !ear.notes.question.isEmpty)
        (own.keyCount, own.keyRange) = (1, 60...60)
        desk.around.settings = own
        desk.look()
        await desk.go(3)
        #expect(ear.notes.question.isEmpty && ear.gone == nothingToAsk, "\(ear.notes.question) \(ear.gone ?? "")")
        desk.engine.stop()
    }

    /// Whichever training asks: where nothing is left there is no next one, in the check-up and after it. It ended the app.
    @Test(arguments: [Subject.chords, .transposing, .mistakes, .others], [true, false]) func whereNothingIsLeftThereIsNoNextOne(_ subject: Subject, _ isPlacing: Bool) throws {
        var settings = try Settings(saved: Data(Self.bare.utf8))
        (settings.keyRange, settings.others.steps) = (60...60, [])
        let course = Course(subject, settings, scratch.appending(path: UUID().uuidString))
        if !isPlacing { course.leaveCheckUp() }
        try #require(course.path.isEmpty)
        #expect(course.next().isEmpty && course.next(not: nil) { _ in true }.isEmpty)
    }

    // MARK: What is chosen by hand is asked, whatever the automatic mode would have

    /// It would begin above the one key there is.
    @Test func aNoteThatIsChosenByHandIsAsked() async throws {
        var own = Settings()
        (own.autoNotes, own.asksNotes, own.low, own.high, own.count, own.autoLow, own.autoHigh, own.keyCount, own.keyRange) = (false, true, 60, 60, 1, 70, 70, 1, 60...60)
        (own.heard.limited, own.heard.kinds) = (true, [])
        let desk = try desk(.notes, own), ear = try #require(desk.engine as? EarTrainer)
        try #require(ear.course.isEmpty, "\(ear.course.path)")
        desk.pedal()
        await desk.go(3)
        #expect(desk.run.running && ear.notes.question == [60])
        desk.engine.stop()
    }
    /// It has C major alone, for which eight keys from D on have no room.
    @Test func aChordThatIsChosenByHandIsAsked() async throws {
        var own = Settings()
        (own.autoChords, own.byFrequency, own.autoFrequent, own.roots, own.chords, own.keyCount, own.keyRange) = (false, false, 1, [2], [try #require(ChordType(rawValue: "m"))], 8, 62...69)
        let desk = try desk(.chords, own), trainer = try #require(desk.engine as? ChordTrainer)
        try #require(trainer.course.isEmpty)
        desk.pedal()
        await desk.go(3)
        #expect(desk.run.running && trainer.chord?.id == "2:m", "\(trainer.chord?.id ?? "no chord")")
        desk.engine.stop()
    }

    /// No piece is in practice, and one is played by itself, again and again.
    @Test func aPieceByItselfComesAgainWhereNoneIsInPractice() throws {
        let work = Work(id: Pieces.newID(), sheet: sheet([(0, "C4:4 D4:4 E4:4 F4:4 | G4:4 A4:4 B4:4 G4:4 | C5:1")]), source: .hand)
        Pieces.shared.save(work)
        let own = Sitting(.passages, with: Settings(), .init(id: work.id, bars: 0..<3, tempo: 70, repeats: true))
        try #require(own.reader.course.isEmpty)
        try own.until { $0.reader.playing > 1 }
        own.reader.stop()
    }

    // MARK: The book of sight reading on few keys

    private func reading(_ grade: Int, _ keys: Int) throws -> Settings {
        var own = try Settings(saved: Data(#"{"autoKeys":false,"grade":\#(grade),"perKey":1,"gap":4,"gapSame":4,"reading":{"chosen":["\#(Reading.book)"]}}"#.utf8))
        own.keyCount = keys
        return own
    }

    /// The keyboard in use, or the five keys from C4 that were set for it by hand: nothing of the book lies on those.
    @Test(arguments: [2, 4, 6, 8, 10], [5, 25, 32, 49]) func theBookGivesWhatLiesOnTheKeysOrSaysThatNothingDoes(_ grade: Int, _ keys: Int) throws {
        guard Bank.isThere else { return }
        var settings = try reading(grade, max(25, keys))
        if keys < 25 { settings.keyRange = 60...59 + keys }
        let own = session(.keys, settings), nothing = "Nothing of this lies on " + (keys < 25 ? "the keys from C4 to E4, which are set for the keyboard in use" : "the \(keys) keys of the keyboard in use")
        own.r.start(settings, waiting: false)
        #expect(own.r.passages.allSatisfy { $0.fits(settings.room) })
        #expect(own.r.passages.isEmpty == (own.r.report == nothing) && (keys >= 25 || own.r.passages.isEmpty), "\(own.r.report ?? "nothing is said")")
        own.r.stop()
    }

    /// With each keyboard the pile is made of what lies on that one.
    @Test func theBookFollowsTheKeyboard() throws {
        guard Bank.isThere else { return }
        let whole = try reading(10, 88), own = session(.keys, whole)
        own.r.start(whole, waiting: false)
        try #require(!own.r.passages.isEmpty)
        let small = try reading(10, 1)
        own.r.adopt(small)
        #expect(own.r.phase == .stopped)
        own.r.start(whole, waiting: false)
        #expect(!own.r.passages.isEmpty)
        own.r.stop()
    }

    /// Six lines stand on the page; what stands there after the change is taken from what lies on the keys then, and no longer from what lay there before.
    @Test(arguments: ["keys", "part", "hands", "moved", "distance", "rhythm"]) func theBookFollowsWhatIsStruck(_ change: String) throws {
        guard Bank.isThere else { return }
        var was = try reading(8, 32)
        (was.once, was.options.hands) = (true, 2)
        if change == "part" { (was.keyCount, was.keyRange) = (88, 48...79) }
        if change == "distance" { (was.options.transposes, was.options.shift) = (true, 3) }
        var now = was
        switch change {
        case "keys": now.keyCount = 88
        case "part": now.keyRange = nil
        case "hands": now.options.hands = 0
        case "moved": now.options.transposes = true
        case "distance": now.options.shift = -4
        default: now.options.rhythmOnly = true
        }
        let own = session(.keys, was)
        own.r.start(was, waiting: false)
        try #require(!own.r.passages.isEmpty, "\(own.r.report ?? "")")
        own.r.adopt(now)
        own.r.pause()
        own.r.room = 12
        own.r.resume()
        let bank = try Bank(#require(Bank.file(8))), new = own.r.passages.dropFirst().compactMap { own in bank.entries.first { $0.exercise == own.piece.exercise && $0.key == own.piece.key } }.map(bank.piece)
        #expect(new.contains { !$0.lies(on: was.room, was.options) }, "only what lay there before")
        own.r.stop()
    }

    /// Pieces by hand, without the book: they come, and where the book is chosen in place of them its exercises do.
    @Test(.enabled(if: Library.isThere, "this copy of the app has no pieces")) func piecesAndThenTheBook() throws {
        guard Bank.isThere else { return }
        let book = try reading(4, 88)
        var pieces = book
        (pieces.reading.chosen, pieces.once, pieces.levelLow, pieces.levelHigh) = (Set(Library.shared.works.filter { $0.style == "Ragtime" }.map(\.place)), true, 40, 100)
        let own = session(.keys, pieces)
        own.r.start(pieces, waiting: false)
        #expect(!own.r.passages.isEmpty && own.r.passages.allSatisfy { $0.style != nil }, "\(own.r.report ?? "")")
        own.r.adopt(book)
        own.r.pause()
        own.r.resume()
        #expect(!own.r.passages.isEmpty && own.r.passages.allSatisfy { $0.style == nil }, "\(own.r.passages.map(\.id))")
        own.r.stop()
    }

    // MARK: Settings that are cut off

    private static let usual = [22, 32, 44, 56, 68, 82, 96, 110]

    /// pianissimo to fortissimo are taken by their number: too few of them ended the app at the first exercise.
    @Test(arguments: [[], [22], [22, 32, 44, 56, 68, 82, 96], [22, 32, 44, 56, 68, 82, 96, 110, 120], [22, 32, 32, 56, 68, 82, 96, 110], [110, 96, 82, 68, 56, 44, 32, 22]])
    func levelsOfLoudnessThatAreNoLevelsGiveWayToTheUsualOnes(_ kept: [Int]) throws { #expect(try Settings(saved: Data("{\"levels\":\(kept)}".utf8)).levels == Self.usual) }

    @Test func levelsOfLoudnessThatWereSetStay() throws { #expect(try Settings(saved: Data(#"{"levels":[10,20,30,40,50,60,70,80]}"#.utf8)).levels == [10, 20, 30, 40, 50, 60, 70, 80]) }
}
