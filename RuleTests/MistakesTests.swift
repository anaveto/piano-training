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

    /// An excerpt of the piece that was asked last does not come while there is one of another piece, though each question is made by itself.
    @Test func noPieceComesTwiceInARow() throws {
        let library = try ReadingRowsTests.library([("Baroque", "Bach", "Notebook", [10, 10, 10, 10]), ("Baroque", "Bach", "Chorales", [10])])
        let works = (0..<20).compactMap { _ in SlipShelf.of(library).take(0...10, []) }.map { library.extracts[$0].work }
        #expect(works.count == 20 && zip(works, works.dropFirst()).allSatisfy { $0 != $1 }, "\(works)")
    }
    /// Where there is no other piece it comes again.
    @Test func theOnlyPieceComesAgain() throws {
        let library = try ReadingRowsTests.library([("Baroque", "Bach", "Notebook", [10])])
        #expect((0..<3).map { _ in SlipShelf.of(library).take(0...10, []) } == [0, 0, 0])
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

/// The same for Playing with others and Fingering: one step without music, and the others go on.
@MainActor struct WithoutMusicTests {
    init() { begin() }

    private func course(_ subject: Subject) -> Course {
        let own = Course(subject, Settings(), scratch.appending(path: UUID().uuidString))
        own.leaveCheckUp()
        return own
    }

    @Test(.enabled(if: Others.isThere, "this copy of the app has no music with a partner")) func anotherStepWithAPartner() throws {
        let course = course(.others), own = Duettist(Player(), Statistics(scratch.appending(path: UUID().uuidString)), course)
        own.lacks = { $0.hasPrefix("strict:") }
        own.enter(); own.start(Settings(), waiting: true)
        #expect(try #require(own.exercise).step != .strict && own.phase == .ready && !own.isEmpty)
        own.stop()
    }

    @Test(.enabled(if: Fingering.isThere, "this copy of the app has no passages")) func anotherPassage() throws {
        Fingering.Shelf.shared = .init(isKept: false)
        defer { Fingering.Shelf.shared = .init(isKept: false) }
        let course = course(.fingers), own = Fingerer(Player(), Statistics(scratch.appending(path: UUID().uuidString)), course), first = try #require(course.path.first)
        own.lacks = { $0 == first }
        own.enter(); own.start(Settings(), waiting: true)
        #expect(own.line != nil && own.line?.item != first && own.phase == .find && !own.isEmpty)
        own.stop()
    }

    /// Every passage was found on more keys than there are now: it says so.
    @Test(arguments: [true, false]) func whereEveryPassageWaitsForMoreKeysFingeringEnds(_ isPlacing: Bool) {
        Fingering.Shelf.shared = .init(isKept: false)
        defer { Fingering.Shelf.shared = .init(isKept: false) }
        var settings = Settings()
        (settings.keyRange, settings.fingering.count) = (48...72, 1)
        for item in settings.fingering.items { Fingering.Shelf.shared[item] = .init(source: "x", from: 0, bars: 2, hand: 0, fingers: [[[1]], []], tempo: 60, day: 1, ends: [36, 64]) }
        let course = Course(.fingers, settings, scratch.appending(path: UUID().uuidString))
        if !isPlacing { course.leaveCheckUp() }
        let own = Fingerer(Player(), Statistics(scratch.appending(path: UUID().uuidString)), course)
        own.start(settings, waiting: false)
        #expect(own.isOut && own.line == nil && own.phase == .stopped)
    }

    @Test(arguments: [true, false]) func withoutAnyStepPlayingWithOthersEnds(_ isPlacing: Bool) {
        var settings = Settings()
        settings.others.steps = []
        let course = Course(.others, settings, scratch.appending(path: UUID().uuidString))
        if !isPlacing { course.leaveCheckUp() }
        let own = Duettist(Player(), Statistics(scratch.appending(path: UUID().uuidString)), course)
        own.start(settings, waiting: false)
        #expect(own.isOut && own.exercise == nil && own.phase == .stopped)
    }
}
