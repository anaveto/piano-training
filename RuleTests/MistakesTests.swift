import Foundation
import Testing

/// "Automatic practice stands still in Theory passages when a key has no piece of the level": in Finding mistakes, too, what has no music makes room, and with nothing left it says so.
@MainActor struct MistakesTests {
    init() { begin() }

    private func course(_ subject: Subject, _ settings: Settings = Settings()) -> Course { Course(subject, settings, scratch.appending(path: UUID().uuidString)) }

    /// By hand: with nothing that can be asked it stops. Once there is something, the next start asks it.
    @Test func nothingByHand() async throws {
        var settings = Settings()
        (settings.autoFinding, settings.finding.chosen, settings.finding.kinds) = (false, ["which"], ["missed"])
        let own = MistakeFinder(Player(), Statistics(scratch.appending(path: UUID().uuidString)), course(.mistakes, settings))
        own.lacks = { _ in true }
        own.enter(); own.start(settings)
        await go(20) { own.phase == .stopped }
        #expect(own.isOut && own.phase == .stopped && own.question == nil)
        own.lacks = { _ in false }
        own.start(settings)
        await go(20) { own.question != nil }
        #expect(own.question?.item == "which:missed" && !own.isOut)
        own.stop()
    }

    /// A mistake is marked by its key: with fewer than twelve there is nothing to ask, and it says so.
    @Test(arguments: [true, false]) func onTooFewKeysItEnds(_ isPlacing: Bool) async {
        var settings = Settings()
        (settings.autoFinding, settings.keyCount, settings.keyRange) = (true, 88, 60...70)
        let course = course(.mistakes, settings), own = MistakeFinder(Player(), Statistics(scratch.appending(path: UUID().uuidString)), course)
        if !isPlacing { course.leaveCheckUp() }
        own.enter(); own.start(settings)
        await go(20) { own.isOut }
        #expect(own.isOut && own.phase == .stopped && own.question == nil)
    }

    /// Whichever training asks: where nothing is left there is no next one, in the check-up and after it. It ended the app.
    @Test(arguments: [Subject.mistakes, .chords, .transposing], [true, false]) func whereNothingIsLeftThereIsNoNextOne(_ subject: Subject, _ isPlacing: Bool) throws {
        var settings = try Settings(saved: Data(#"{"heard":{},"transposing":{"chosen":true,"far":[]}}"#.utf8))
        settings.keyRange = 60...60
        let course = course(subject, settings)
        if !isPlacing { course.leaveCheckUp() }
        try #require(course.path.isEmpty)
        #expect(course.next().isEmpty)
        #expect(course.next(not: nil) { _ in true }.isEmpty)
    }

    /// An area of Automatic practice of which nothing is left, such as one's own playing on a day without any, does not go on with another area.
    @Test(arguments: [(Subject.mistakes, "own"), (.mistakes, "which"), (.theory, "numeral")]) func theAreaStays(_ subject: Subject, _ part: String) {
        let own = course(subject)
        own.focus(on: part)
        own.skipped = Set(own.path.filter { own.part(of: $0) == part })
        #expect(!own.skipped.isEmpty && own.part(of: own.next()) == part)
    }

    /// One's own playing of an extract whose name stands for two movements: with the notes of the other one all of it would be a mistake, so it is not asked. Any other one is.
    @Test(.enabled(if: !Library.shared.extracts.isEmpty, "this copy of the app has no music")) func aNameOfTwoExtracts() throws {
        let library = Library.shared, names = Dictionary(grouping: library.extracts.indices.filter { library.extracts[$0].layout == .two }, by: library.id)
        // All of it right but for the first note, which was missing.
        func take(_ index: Int) -> OwnPlaying.Take? {
            guard library.extracts[index].swing == 0, let music = try? library.music(index) else { return nil }
            let key = music.sharps + 7 + (library.extracts[index].isMinor ? 15 : 0)
            guard let piece = try? library.piece(index, in: MusicKey(rawValue: key)), let slips = Slips(piece, hand: nil, tempo: 80), slips.right.count > 7 else { return nil }
            let notes = slips.right.enumerated().map { [$1.tick, $1.key, $1.staff, $0 == 0 ? 0 : 1, $0 == 0 ? -9999 : 0, -1, 60] }
            return .init(at: 0, kind: "reading", exercise: library.id(index), key: key, tempo: 80, beat: 480, hand: nil, notes: notes, wrong: [])
        }
        func first(_ isAlone: Bool) -> OwnPlaying.Take? { names.values.filter { ($0.count == 1) == isAlone }.flatMap { $0 }.sorted().lazy.compactMap(take).first }
        #expect(Slipped.own(try #require(first(true))) != nil)
        #expect(Slipped.own(try #require(first(false))) == nil)
    }
}
