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
        await go(20) { own.isWithout }
        #expect(own.isWithout && own.phase == .stopped && own.question == nil)
        own.lacks = { _ in false }
        own.start(settings)
        await go(20) { own.question != nil }
        #expect(own.question?.item == "which:missed" && !own.isWithout)
        own.stop()
    }

    /// An area of Automatic practice of which nothing is left, such as one's own playing on a day without any, does not go on with another area.
    @Test(arguments: [(Subject.mistakes, "own"), (.mistakes, "which"), (.theory, "numeral")]) func theAreaStays(_ subject: Subject, _ part: String) {
        let own = course(subject)
        own.focus(on: part)
        own.skipped = Set(own.path.filter { own.part(of: $0) == part })
        #expect(!own.skipped.isEmpty && own.part(of: own.next()) == part)
    }
}
