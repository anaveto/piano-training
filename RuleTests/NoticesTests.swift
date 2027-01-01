import Foundation
import Testing

/// What the app says without being asked, and what can be done with it; and what it asks and says around the player's own verdict.
@MainActor struct NoticesTests {
    init() { begin() }

    /// One notice that stands there, as a pop-up that waits or at the upper edge.
    private func notices(_ button: String?, waits: Bool, _ action: @escaping () -> Void = {}) -> Notices {
        let notices = Notices()
        notices.settings.noticeHolds = waits
        notices.add(.init(id: "test", text: "Something is due", button: button, action: action))
        notices.gap()
        return notices
    }

    @Test func aPopUpWithSomethingToDoAsksWhether() throws {
        #expect(try #require(notices("Practise now", waits: true).open).choices == [.init(name: "Not now", act: .left), .init(name: "Practise now", act: .right)])
    }
    @Test func aPopUpThatOnlyTellsGoesOn() throws { #expect(try #require(notices(nil, waits: true).open).choices == [.init(name: "Go on", act: .confirm)]) }

    /// Each button is the pedal that is named on it: it takes the word away, and "Practise now" alone begins something.
    @Test(arguments: [("Practise now", "Not now", 0), ("Practise now", "Practise now", 1), (nil, "Go on", 0)] as [(String?, String, Int)]) func eachButtonDoesWhatItSays(_ button: String?, _ tapped: String, _ done: Int) throws {
        var count = 0
        let notices = notices(button, waits: true) { count += 1 }, choice = try #require(notices.open?.choices.first { $0.name == tapped })
        #expect(notices.act(choice.act) && notices.open == nil && count == done)
    }

    /// Drawn upwards it goes; a small move or one downwards leaves it.
    @Test(arguments: [(-100.0, false), (-31, false), (-30, true), (0, true), (100, true)]) func aNoticeIsThrownAwayUpwards(_ height: Double, _ stays: Bool) {
        let notices = notices(nil, waits: false)
        notices.drawn(height)
        #expect((notices.open != nil) == stays)
    }

    // MARK: The player's own verdict

    private func asked(_ places: [OwnVerdict.Place]) -> OwnVerdict {
        let verdict = OwnVerdict()
        verdict.ask(.solo, Settings(), .init(places: { _ in [] }, judge: { .init(isCorrect: false, mistakes: places) }, goOn: {}))
        return verdict
    }
    @Test func itSaysHowManyPlacesAreMarked() {
        let verdict = asked([])
        verdict.act(.left)
        #expect(verdict.stage == .marking && verdict.asksWhere == "Where was it? Tap the place, or play its key")
        verdict.mark(.init(note: 1))
        #expect(verdict.asksWhere == "1 place marked")
        verdict.mark(.init(note: 2))
        #expect(verdict.asksWhere == "2 places marked")
        verdict.mark(.init(note: 2))
        verdict.mark(.init(note: 1))
        #expect(verdict.asksWhere == "Where was it? Tap the place, or play its key")
    }
    @Test func itSaysHowOftenTheVerdictWasRight() { #expect(OwnVerdict.Tally(asked: 12, agreed: 9).words == "Your verdict was right 9 of 12 times") }

    @Test func allTrainingsAskForItOrNone() {
        var own = Settings()
        own.askVerdict(true, in: .rhythm)
        own.askVerdicts(true)
        #expect(Subject.allCases.allSatisfy(own.asksVerdict) && own.verdictIn.isEmpty)
        own.askVerdicts(false)
        #expect(!Subject.allCases.contains(where: own.asksVerdict))
        own.askVerdict(true, in: .rhythm)
        own.askVerdicts(false)
        #expect(!Subject.allCases.contains(where: own.asksVerdict))
    }
    @Test(arguments: [(Subject.byEar, true, false), (.byEar, false, true), (.harmony, true, false), (.harmony, false, true), (.rhythm, true, true)]) func whatIsLookedForInFreeTempoIsNotJudged(_ subject: Subject, _ isFree: Bool, _ isJudged: Bool) {
        var own = Settings()
        (own.byEar.isFree, own.harmony.isFree) = (isFree, isFree)
        #expect(own.isJudged(subject) == isJudged)
    }
}
