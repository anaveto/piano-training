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

    /// It runs, and neither something to play or to answer is on the page nor why there is nothing.
    private func standsStill(_ desk: Bench) -> Bool {
        guard desk.run.running else { return false }
        return switch desk.engine {
        case let own as SightReader: !own.passages.indices.contains(own.playing) && own.report == nil
        case let own as Asker: own.question == nil && own.gone == nil
        case let own as ChordTrainer: own.chord == nil && own.gone == nil
        case let own as EarTrainer: desk.sounds == 0 && own.gone == nil
        case let own as Soloist: own.exercise == nil && own.report == nil
        case let own as MistakeFinder: own.question == nil && !own.isOut
        case let own as Fingerer: own.line == nil && !own.isOut
        case let own as Duettist: own.exercise == nil && !own.isOut
        default: true
        }
    }

    @Test(arguments: trainings, [true, false]) func withHardlyAnyKeysItBeginsOrIsOver(_ subject: Subject, _ isAutomatic: Bool) async throws {
        for keys in few(subject) {
            let desk = try desk(subject, settings(subject, isAutomatic, keys))
            desk.pedal()
            await desk.go(3)
            #expect(!standsStill(desk), "on \(keys.count) keys")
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
            #expect(!standsStill(desk), "on \(keys.count) keys")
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
        #expect(!own.isOut && own.gone != nothingToAsk && !standsStill(desk))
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
    }

    // MARK: The book of sight reading on few keys

    private func reading(_ grade: Int, _ keys: Int) throws -> Settings {
        var own = try Settings(saved: Data(#"{"autoKeys":false,"grade":\#(grade),"perKey":1,"reading":{"chosen":["\#(Reading.book)"]}}"#.utf8))
        own.keyCount = keys
        return own
    }

    @Test(arguments: [2, 4, 6, 8, 10], [1, 25, 32, 49]) func theBookGivesWhatLiesOnTheKeysOrSaysThatNothingDoes(_ grade: Int, _ keys: Int) throws {
        guard Bank.isThere else { return }
        let settings = try reading(grade, keys), own = session(.keys, settings)
        own.r.start(settings, waiting: false)
        #expect(own.r.passages.allSatisfy { $0.fits(settings.room) })
        #expect(own.r.passages.isEmpty == (own.r.report == "Nothing of this lies on the \(keys) keys of the keyboard in use"), "\(own.r.report ?? "nothing is said")")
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

    // MARK: Settings that are cut off

    private static let usual = [22, 32, 44, 56, 68, 82, 96, 110]

    /// pianissimo to fortissimo are taken by their number: too few of them ended the app at the first exercise.
    @Test(arguments: [[], [22], [22, 32, 44, 56, 68, 82, 96], [22, 32, 44, 56, 68, 82, 96, 110, 120], [22, 32, 32, 56, 68, 82, 96, 110], [110, 96, 82, 68, 56, 44, 32, 22]])
    func levelsOfLoudnessThatAreNoLevelsGiveWayToTheUsualOnes(_ kept: [Int]) throws { #expect(try Settings(saved: Data("{\"levels\":\(kept)}".utf8)).levels == Self.usual) }

    @Test func levelsOfLoudnessThatWereSetStay() throws { #expect(try Settings(saved: Data(#"{"levels":[10,20,30,40,50,60,70,80]}"#.utf8)).levels == [10, 20, 30, 40, 50, 60, 70, 80]) }
}
