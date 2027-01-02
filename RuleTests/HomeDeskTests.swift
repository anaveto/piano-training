import Foundation
import Testing

/// The first page's way into Automatic practice: its button, and the pedal that starts.
@MainActor struct HomeDeskTests {
    init() { begin() }

    private let offer = Courses.Offer(isOpen: true, words: "Rhythm. Check-up: finds where to begin")

    /// The pedal on the home page opens Automatic practice where there is a training to go through.
    @Test func thePedalOpensAutomaticPractice() {
        let desk = HomeDesk()
        desk.open(offer)
        #expect(desk.opensPractice)
    }

    /// With nothing to go through, or with the settings above the page, it opens nothing.
    @Test(arguments: [false, true]) func itStaysClosed(_ underSettings: Bool) {
        let desk = HomeDesk()
        desk.showsSettings = underSettings
        desk.open(.init(isOpen: false, words: nil))
        #expect(!desk.opensPractice)
        desk.open(offer)
        #expect(desk.opensPractice == !underSettings)
    }
}
