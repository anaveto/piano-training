import Foundation
import Testing

/// What the app says without being asked, and what can be done with it; and what it asks and says around the player's own verdict.
@MainActor struct NoticesTests {
    init() { begin() }

    /// What one test leaves of the messages that the whole app shares, one that holds the work and one that waits behind it, is gone in the next: a kept text had it in one run and not in the other (2 January 2027).
    @Test func nothingIsLeftOfTheTestBefore() throws {
        let all = Notices.shared
        (all.settings.noticeHolds, all.breakAfter, all.isAtWork) = (true, 25, true)
        all.practised(3600, now: .now)
        for id in ["first", "second"] { all.add(.init(id: id, text: "Something is due")) }
        all.gap(breakAfter: 0)
        try #require(all.open?.id == "first" && all.holds)
        begin()
        #expect(all.open == nil && !all.holds && !all.settings.noticeHolds && all.breakAfter == 0 && !all.isAtWork)
        for _ in 1...3 { all.gap(breakAfter: 1) }
        #expect(all.open == nil, "\(all.open?.text ?? "")")
    }

    /// One notice that stands there, as a pop-up that waits or at the upper edge.
    private func notices(_ button: String?, waits: Bool, _ action: @escaping () -> Void = {}) -> Notices {
        let notices = Notices()
        notices.settings.noticeHolds = waits
        notices.add(.init(id: "test", text: "Something is due", button: button, action: action))
        notices.gap()
        return notices
    }

    @Test func aPopUpWithSomethingToDoAsksWhether() throws {
        #expect(try #require(notices("Practise now", waits: true).open).choices == [.init(name: "Not now", act: .away), .init(name: "Practise now", act: .accept)])
    }
    @Test func aPopUpThatOnlyTellsGoesOn() throws { #expect(try #require(notices(nil, waits: true).open).choices == [.init(name: "Go on", act: .away)]) }

    /// Each button is the pedal that is named on it: it takes the word away, and "Practise now" alone begins something.
    @Test(arguments: [("Practise now", "Not now", 0), ("Practise now", "Practise now", 1), (nil, "Go on", 0)] as [(String?, String, Int)]) func eachButtonDoesWhatItSays(_ button: String?, _ tapped: String, _ done: Int) throws {
        var count = 0
        let notices = notices(button, waits: true) { count += 1 }, choice = try #require(notices.open?.choices.first { $0.name == tapped })
        #expect(notices.act([choice.act]).isUsed && notices.open == nil && count == done)
    }

    /// What a pedal does with a word that waits for nobody. While music is played the right one belongs to the music and the left one may be a note, too; the middle one takes the word away and does not pause. Before the start the middle one begins as well.
    @Test(arguments: [
        (.right, true, nil, false, true, 0), (.right, true, "Practise now", false, true, 0), (.left, true, nil, false, false, 0), (.middle, true, nil, true, false, 0), (.middle, true, "Practise now", true, false, 0),
        (.right, false, nil, false, true, 0), (.right, false, "Practise now", true, false, 1), (.left, false, nil, true, false, 0), (.middle, false, nil, true, false, 0),
    ] as [([Act], Bool, String?, Bool, Bool, Int)]) func aPedalUnderAWordAtTheTop(_ acts: [Act], _ isAtWork: Bool, _ button: String?, _ isTaken: Bool, _ stays: Bool, _ done: Int) {
        var count = 0
        let notices = notices(button, waits: false) { count += 1 }
        notices.isAtWork = isAtWork
        #expect(notices.act(acts).isUsed == isTaken && (notices.open != nil) == stays && count == done)
    }
    /// A page that waits for the pedal begins with the press that takes the word away; while music is played the same press does not pause it.
    @Test(arguments: [false, true]) func theMiddlePedalBeginsThePageBelow(_ isAtWork: Bool) {
        let notices = notices(nil, waits: false)
        notices.isAtWork = isAtWork
        #expect(notices.act(.middle).rest.contains(.start) != isAtWork && notices.open == nil)
    }
    @Test func withoutAWordEveryPedalIsThePages() { for act in Act.allCases { let found = Notices().act([act]); #expect(!found.isUsed && found.rest == [act]) } }

    /// It goes by itself after the seconds that are set; a pop-up stays.
    @Test(arguments: [false, true]) func itGoesByItself(_ waits: Bool) async {
        let notices = Notices()
        (notices.settings.noticeHolds, notices.settings.noticeSeconds) = (waits, 8)
        notices.add(.init(id: "test", text: "Something is due"))
        #expect(notices.gap() == waits)
        await go(7.9)
        #expect(notices.open != nil)
        await go(0.2)
        #expect((notices.open != nil) == waits)
    }

    /// What a press did is told for at least five seconds, also where the other words are gone sooner or wait for an answer.
    @Test(arguments: [(3, false, 5.0), (8, false, 8), (3, true, 5)]) func whatWasDoneStandsForItsSeconds(_ seconds: Int, _ waits: Bool, _ stays: Double) async {
        let notices = Notices()
        (notices.settings.noticeHolds, notices.settings.noticeSeconds) = (waits, seconds)
        notices.tell(.init(id: "level", text: "It waits", button: "Undo"))
        await go(stays - 0.1)
        #expect(notices.open != nil)
        await go(0.2)
        #expect(notices.open == nil)
    }

    /// One that was taken away by a key does not take the next one with it.
    @Test func theNextWordHasItsOwnSeconds() async {
        let notices = Notices()
        for name in ["first", "second"] { notices.add(.init(id: name, text: name)) }
        notices.gap()
        await go(5)
        notices.played()
        #expect(notices.open == nil)
        notices.gap()
        await go(7.9)
        #expect(notices.open?.id == "second")
        await go(0.2)
        #expect(notices.open == nil)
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
        #expect(Subject.allCases.filter { !own.asksVerdict($0) } == [.mistakes, .performing, .rapid] && own.verdictIn.isEmpty, "where mistakes are what is asked for, in a performance and in rapid fire, nobody is asked")
        own.askVerdicts(false)
        #expect(!Subject.allCases.contains(where: own.asksVerdict))
        own.askVerdict(true, in: .rhythm)
        own.askVerdicts(false)
        #expect(!Subject.allCases.contains(where: own.asksVerdict))
    }
    @Test(arguments: [(Subject.byEar, true, false), (.byEar, false, true), (.harmony, true, false), (.harmony, false, true), (.others, true, true), (.rhythm, true, true)]) func whatIsLookedForInFreeTempoIsNotJudged(_ subject: Subject, _ isFree: Bool, _ isJudged: Bool) {
        var own = Settings()
        (own.byEar.isFree, own.harmony.isFree, own.autoHarmony) = (isFree, isFree, false)
        #expect(own.isJudged(subject) == isJudged)
    }
    /// The styles among the progressions keep their beat also in free tempo.
    @Test(arguments: [true, false]) func aStyleIsJudgedAlsoInFreeTempo(_ isAutomatic: Bool) {
        var own = Settings()
        (own.harmony.isFree, own.autoHarmony, own.harmony.chosen, own.harmony.rhythms) = (true, isAutomatic, true, ["country"])
        #expect(own.isJudged(.harmony))
        own.harmony.rhythms = []
        #expect(!own.isJudged(.harmony))
    }
}
