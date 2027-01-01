import Foundation
import Testing

/// What Automatic practice names as next, on the first page of the app and on its card, is what begins, whatever comes between.
@MainActor struct NamedTests {
    init() {
        begin()
        UserDefaults.standard.register(defaults: ["checkUp": true])
        Speeds.shared = Speeds(isKept: false)
    }

    /// What was left of a check-up, or what came between.
    enum Between: CaseIterable { case nothing, open, decided, older, olderAndDecided, shorter, fewerKeys, fewerAreas }

    private static func there(_ subject: Subject) -> Bool { (subject != .leads || LeadBook.isThere) && (subject != .keys || Bank.isThere) }

    /// Answers so many questions of the check-up as one that is right and one that is not in turn. Another one stands on the page all the time, so it is not over with its last answer.
    private func answer(_ course: Course, _ count: Int) {
        course.waiting = [.init(item: "")]
        var asked = 0
        while asked < count, course.isPlacing, !course.isDecided {
            let item = course.next(), share = asked % 2 == 0 ? 1.0 : 0
            if course.subject == .technique { course.placed(drill: Drill.split(item)!.group, share) } else { course.placed(item, share, level: course.placedLevel) }
            asked += 1
        }
    }

    /// The first page names it, the card names the same, and that is what stands there to be answered or played.
    private func whatIsNamedBegins(_ day: Rounds) async throws -> Practice.Need {
        let named = try #require(Practice.needed(day.courses))
        day.practice.start()
        let card = try #require(day.practice.block)
        #expect((card.title, card.kind, card.reason) == (named.title, named.kind, named.reason))
        day.begin()
        // A whole tune is heard to its end before the first phrase of it is asked.
        await go(240) { day.isOpen || day.practice.blocks.count > 1 }
        #expect(day.isOpen && !day.engine.isAtEnd && day.practice.stage == .training, "nothing to play of \(named.title), \(named.kind)")
        #expect(day.practice.blocks.map(\.title) == [named.title])
        day.engine.stop()
        return named
    }

    /// A check-up that was left at any point: it goes on, or it is over and its training begins.
    @Test(arguments: PracticeTests.trainings, Between.allCases) func aCheckUpBegins(_ subject: Subject, _ between: Between) async throws {
        guard Self.there(subject) else { return }
        let home = scratch.appending(path: UUID().uuidString)
        var settings = Settings()
        if between != .nothing {
            let day = Rounds([subject], settings, in: home), course = day.courses[subject]!
            course.startCheckUp()
            answer(course, [.decided, .olderAndDecided].contains(between) ? 200 : 2)
            #expect(course.placement != nil && course.isDecided == [.decided, .olderAndDecided].contains(between))
            if [.older, .olderAndDecided].contains(between) { course.placement!.rules = nil }
            if between == .shorter {
                course.placement!.seconds = 100
                settings.practiceCheckUp = 1
            }
            if between == .fewerKeys { (settings.keyCount, settings.mostKeys) = (61, 61) }
            if between == .fewerAreas, course.parts.count > 1 { settings.practiceWithoutAreas = [Area(subject: subject, part: course.parts[1]).id] }
            day.courses.flush()
        }
        let day = Rounds([subject], settings, in: home), named = try await whatIsNamedBegins(day)
        #expect(named.subject == subject)
        // With nothing left to ask it is over.
        if [.decided, .shorter].contains(between) { #expect(named.kind != .checkUp) }
        if [.nothing, .open].contains(between) { #expect(named.kind == .checkUp) }
    }

    /// Without a check-up, on keyboards of three sizes: an area that is named has something to play or to answer.
    @Test(arguments: PracticeTests.trainings, [88, 49, 25]) func anAreaBegins(_ subject: Subject, _ keys: Int) async throws {
        guard Self.there(subject) else { return }
        UserDefaults.standard.register(defaults: ["checkUp": false])
        var settings = Settings()
        (settings.keyCount, settings.mostKeys) = (keys, keys)
        let named = try await whatIsNamedBegins(Rounds([subject], settings))
        #expect(named.subject == subject && named.kind != .checkUp)
    }

    /// The app was closed by the system in the middle of a training, early or after more than its time: the first page names the one that goes on, and one more of it comes.
    @Test(arguments: [true, false], [20.0, 900]) func whatGoesOnIsNamed(_ isCheckUp: Bool, _ seconds: Double) async throws {
        UserDefaults.standard.register(defaults: ["checkUp": isCheckUp])
        let home = scratch.appending(path: UUID().uuidString), all: [Subject] = [.notes, .theory]
        var day = Rounds(all, in: home)
        // Another one than the first in line.
        day.practice.start(); day.begin()
        await go(8) { day.isOpen }
        await day.answer()
        day.engine.stop()
        day.practice.finish(share: nil)
        let open = try #require(day.practice.block)
        day.begin()
        await go(8) { day.isOpen }
        day.practice.rest()
        day.courses.flush()
        var kept = try #require(JSONSerialization.jsonObject(with: UserDefaults.standard.data(forKey: "openBlock")!) as? [String: Any])
        kept["seconds"] = seconds
        UserDefaults.standard.set(try JSONSerialization.data(withJSONObject: kept), forKey: "openBlock")
        let stopped = day.engine
        day = Rounds(all, in: home)
        let named = try await whatIsNamedBegins(day)
        #expect((named.title, named.reason) == (open.title, "Goes on where it stopped"))
        stopped.stop()
    }

    /// While the card stands there its training is switched off, or a keyboard with too few keys for its check-up comes into use: the card names another one at once.
    @Test(arguments: [true, false]) func theCardNamesAnotherOne(_ isKeyboard: Bool) async throws {
        var settings = Settings()
        let day = Rounds([.notes, .theory], settings)
        day.practice.start()
        try #require(day.practice.block?.title == Subject.notes.title && day.practice.stage == .card)
        if isKeyboard { settings.keyCount = 25 } else { settings.practiceWithout = [Subject.notes.rawValue] }
        for course in day.courses.values { course.adopt(settings) }
        day.practice.adopt(settings)
        let card = try #require(day.practice.block)
        #expect(card.subject == .theory && day.practice.stage == .card)
        day.begin()
        await go(8) { day.isOpen }
        #expect(day.isOpen && day.practice.blocks.map(\.title) == [card.title])
        day.engine.stop()
    }

    /// Where a check-up finds nothing to play all the same, it is over: it does not come again each day.
    @Test func anEmptyCheckUpDoesNotComeAgain() throws {
        let day = Rounds([.harmony, .theory])
        day.practice.start()
        while day.practice.block?.subject != .harmony, day.practice.stage == .card { day.begin(); day.engine.stop(); day.practice.finish(share: nil) }
        try #require(day.practice.block?.kind == .checkUp)
        day.practice.begin()
        day.practice.finish(share: nil, isEmpty: true)
        #expect(!day.courses[.harmony]!.awaitsPlacement)
    }
}
