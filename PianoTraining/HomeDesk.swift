import Foundation
import Observation

/// The first page's way into Automatic practice: its button, and the pedal that starts, open it where there is something to go through and the settings do not stand above the page (HomeView, App.swift).
@MainActor @Observable final class HomeDesk {
    /// Automatic practice is open.
    var opensPractice = false
    /// The settings stand above the first page.
    var showsSettings = false

    /// The button of Automatic practice, or the pedal on the first page.
    func open(_ offer: Courses.Offer) {
        guard offer.isOpen, !showsSettings else { return }
        opensPractice = true
    }
}
