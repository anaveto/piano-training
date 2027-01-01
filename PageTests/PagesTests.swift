import SwiftUI
import Testing
@testable import PianoTraining

/// Every page that opens from the first one, with its settings, upright and across, from its top to its end: nothing that can be tapped covers another or hangs over the edge.
@MainActor @Suite(.serialized) struct PagesTests {
    nonisolated static let places = Category.allCases.flatMap(\.places)

    @Test(arguments: [Drawn.upright, Drawn.across]) func home(_ size: CGSize) async throws {
        try await look(HomeView(courses: .shared), size, "Automatic practice")
    }

    @Test(arguments: places, [Drawn.upright, Drawn.across]) func page(_ place: Place, _ size: CGSize) async throws {
        let places = try #require(Category.allCases.first { $0.places.contains(place) }).places
        // Behind the first page, so that its bar has the way back.
        try await look(NavigationStack(path: .constant([place])) { Color.paper.navigationDestination(for: Place.self) { CategoryPage(places: places, courses: .shared, place: $0) } }, size, "Settings")
    }

    @Test(arguments: [nil] + places, [Drawn.upright, Drawn.across]) func settings(_ place: Place?, _ size: CGSize) async throws {
        try await look(Color.paper.sheet(isPresented: .constant(true)) { SettingsMenu(subject: place?.subject, page: place == .repertoire ? "Repertoire" : place == .freePlay ? "Sound and keyboard" : place == .factory ? "Pedals" : nil) }, size, "Done")
    }

    /// `known`: a button that shows that it is the page.
    private func look(_ page: some View, _ size: CGSize, _ known: String) async throws {
        let drawn = Drawn(page, size); defer { drawn.close() }
        try await drawn.through { screen in
            if screen == 1 { #expect(drawn.controls.contains { $0.name == known }) }
            #expect(drawn.faults.isEmpty, "screen \(screen)")
        }
    }
}
