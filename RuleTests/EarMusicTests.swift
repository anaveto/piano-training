import Foundation
import Testing

/// What Notes and chords by ear takes from tunes and pieces: it is read beside the page, and looked for before it is asked.
@MainActor @Suite(.enabled(if: Library.isThere && LeadBook.isThere, "this copy of the app has no pieces")) struct EarMusicTests {
    init() { begin() }

    @Test func tunesAndPiecesAreThereOnceTheyAreAskedFor() {
        let own = EarMusic()
        own.prepare(pieces: false)
        #expect(!own.lines.isEmpty && own.library == nil)
        own.prepare(pieces: true)
        #expect(own.library != nil)
    }
    /// The page goes on meanwhile.
    @Test func theyAreReadBesideThePage() async {
        EarMusic.readsBeside = true
        let own = EarMusic()
        own.prepare(pieces: true)
        #expect(own.lines.isEmpty && own.library == nil)
        // They come from another thread, when it has read them.
        await Scores.until { !own.lines.isEmpty && own.library != nil }
        #expect(!own.lines.isEmpty && own.library != nil)
    }

    // MARK: Before the first question

    /// Those that are learned now.
    private func course(_ learning: [String]) throws -> Course {
        let folder = scratch.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: ["version": 3, "asked": 0, "times": [], "seen": [], "items": Dictionary(uniqueKeysWithValues: learning.map { ($0, ["stage": "learning"]) })]).write(to: folder.appending(path: "notes.json"))
        let own = Course(.notes, Settings(), folder)
        try #require(Set(own.learning).isSuperset(of: learning), "\(own.learning)")
        return own
    }
    /// The seconds until it can begin.
    private func waited(_ course: Course) async -> Double {
        let start = Clock.now
        var end: Double?
        Task { try await course.readAhead(); end = Clock.now }
        await go(10) { end != nil }
        return (end ?? .infinity) - start
    }

    @Test func whatIsMadeOfNotesIsNotWaitedFor() async throws {
        #expect(try await waited(course(["p:third:2"])) == 0)
        #expect(EarMusic.shared.library != nil)
    }
    /// The extracts do not come: after two seconds it begins without them.
    @Test func itDoesNotWaitLongForThePieces() async throws {
        let own = EarMusic()
        own.prepare(pieces: true)
        (own.library, EarMusic.shared) = (nil, own)
        #expect(try await abs(waited(course(["p:third:2"])) - 2) < 0.06)
    }
    /// Bars of a piece can only come from the extracts: they are looked for first. How many it has to look at is a matter of the draw, and after two seconds it begins all the same.
    @Test func barsOfAPieceAreLookedForFirst() async throws {
        let time = try await waited(course(["r:1"]))
        #expect(time > 0 && time < 2.06 && (!EarMusic.shared.isLooking || time > 1.94), "\(time)")
    }
    /// The extracts come after half a second, and none of them fits: it looks at one after the other, and both together take no longer than that.
    @Test func thatTakesTwoSecondsAtMost() async throws {
        let own = EarMusic()
        own.prepare(pieces: true)
        (own.library, EarMusic.shared) = (nil, own)
        Task { try await pause(0.5); own.take(.shared, []) }
        let time = try await waited(course(["r:1", "r:2", "r:4", "b:12:3", "p:third:2"]))
        #expect(abs(time - 2) < 0.06 && own.library != nil && own.isLooking, "\(time)")
    }
}
