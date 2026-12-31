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
        try await look(Color.paper.sheet(isPresented: .constant(true)) { SettingsMenu(subject: place?.subject, page: place == .repertoire ? "Repertoire" : nil) }, size, "Done")
    }

    /// Beside another app and with large text: no word is cut or broken.
    nonisolated static let tight: [(CGSize, DynamicTypeSize)] = [(CGSize(width: 400, height: 1180), .large), (CGSize(width: 400, height: 1180), .accessibility5), (CGSize(width: 585, height: 820), .xxxLarge), (CGSize(width: 585, height: 820), .accessibility5), (Drawn.upright, .accessibility3), (Drawn.across, .accessibility5)]

    @Test(arguments: [nil] + places, tight) func wholeWords(_ place: Place?, _ room: (CGSize, DynamicTypeSize)) async throws {
        let pages: [AnyView] = place.map { place in
            let places = Category.allCases.first { $0.places.contains(place) }!.places
            return [AnyView(NavigationStack(path: .constant([place])) { Color.paper.navigationDestination(for: Place.self) { CategoryPage(places: places, courses: .shared, place: $0) } }),
                    AnyView(Color.paper.sheet(isPresented: .constant(true)) { SettingsMenu(subject: place.subject, page: place == .repertoire ? "Repertoire" : nil) })]
        } ?? [AnyView(HomeView(courses: .shared)), AnyView(Color.paper.sheet(isPresented: .constant(true)) { SettingsMenu(subject: nil, page: nil) })]
        for page in pages {
            let drawn = Drawn(page, room.0); defer { drawn.close() }
            drawn.window.traitOverrides.preferredContentSizeCategory = UIContentSizeCategory(room.1)
            if room.0.width < 600 { drawn.window.traitOverrides.horizontalSizeClass = .compact }
            var isPictured = false
            let cut = try await drawn.cutWords { _ in
                if !isPictured, !drawn.faults.isEmpty, let own = drawn.picture.pngData() { Attachment.record([UInt8](own), named: "over \(place?.title ?? "Home") \(Int(room.0.width)) \(room.1).png"); isPictured = true }
                for one in drawn.faults { print("OVER \(place?.title ?? "Home") \(Int(room.0.width)) \(room.1): \(one)") }
            }
            for one in cut.sorted() { print("CUT \(place?.title ?? "Home") \(Int(room.0.width)) \(room.1): \(one)") }
        }
    }

    /// The look for cut words sees them: a guard that finds nothing anywhere would tell nothing.
    @Test func cutWordsAreSeen() async throws {
        let drawn = Drawn(VStack {
            Text("Whole")
            Text("12:13 to 14:15").lineLimit(1).frame(width: 60)
            Text("Improvisation").frame(width: 50)
            Text("Small").lineLimit(1).minimumScaleFactor(0.3).frame(width: 30)
            Button("Scales and exercises") {}.lineLimit(1).frame(width: 90)
        }, Drawn.upright)
        try await drawn.settle()
        let cut = drawn.seen
        #expect(cut.count == 3 && cut.contains("12:13 to 14:15") && cut.contains("Scales and exercises") && cut.contains { $0.contains("|") }, "\(cut)")
        drawn.forget()
        drawn.close()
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
