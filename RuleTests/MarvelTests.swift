import Foundation
import Testing

/// Piano Marvel: its line under "Reading" and its pedals, the same as on Sight Reading Factory.
@MainActor struct MarvelTests {
    init() { begin() }

    @Test func standsBesideSightReadingFactory() {
        #expect(Category.reading.places.suffix(2).map(\.title) == ["Sight Reading Factory", "Piano Marvel"])
    }

    /// The middle pedal plays, the right one goes to the next piece, the left one plays again.
    @Test(arguments: [(66, [Act.marvelPlay]), (64, [.marvelNext]), (67, [.marvelAgain])]) func atFirst(_ pedal: Int, _ acts: [Act]) {
        #expect(Site.marvel.acts.filter { Settings()[act: $0].contains(pedal) } == acts)
    }

    /// The right pedal belongs to the music while keys are held: no piece is left by it.
    @Test func theRightPedalUnderHeldKeys() {
        #expect(Act.marvelNext.isButton)
    }

    /// What stands on its page, and what each pedal presses there: the middle, the right, the left one.
    nonisolated private static let moments: [(String, [Act], [Int?])] = [
        ("a piece waits", [.marvelPlay, .marvelPlay, .marvelNext, .marvelAgain, .marvelAgain], [0, 2, 3]), ("it is played", [.marvelPlay], [0, nil, nil]), ("its end", [.marvelPlay, .marvelNext, .marvelAgain], [0, 1, 2]),
        ("the test, time to look", [.marvelPlay], [0, nil, nil]), ("the test is played", [], [nil, nil, nil]), ("the test, after the score", [.marvelNext], [nil, 0, nil]),
    ]
    @Test(arguments: moments) func whatIsPressed(_ moment: String, _ there: [Act], _ pressed: [Int?]) {
        let found = there.map { SitePress.Found(act: $0, isInSight: true) }
        #expect([66, 64, 67].map { pedal in SitePress.place(Site.marvel.acts.filter { Settings()[act: $0].contains(pedal) }, found) } == pressed)
    }

    /// It listens to a piano only in a browser of this name; Sight Reading Factory stays as it was.
    @Test func whatTheBrowserIsCalled() {
        #expect(Site.marvel.browser?.hasPrefix("Chrome/") == true && Site.factory.browser == nil)
    }
}
