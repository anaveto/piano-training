import SwiftUI
import Testing
@testable import PianoTraining

/// Beside another app and with large text: no word on any page or in its settings is cut or broken. Each room is a group of its own, so that they run side by side:
/// in one group they took 97 of the 259 minutes of all page tests (2 January 2027).
@MainActor private func wholeWords(_ place: Place?, _ size: CGSize, _ type: DynamicTypeSize) async throws {
    let pages: [AnyView] = place.map { place in
        let places = Category.allCases.first { $0.places.contains(place) }!.places
        return [AnyView(NavigationStack(path: .constant([place])) { Color.paper.navigationDestination(for: Place.self) { CategoryPage(places: places, courses: .shared, place: $0) } }),
                AnyView(Color.paper.sheet(isPresented: .constant(true)) { SettingsMenu(subject: place.subject, page: place == .repertoire ? "Repertoire" : nil) })]
    } ?? [AnyView(HomeView(courses: .shared)), AnyView(Color.paper.sheet(isPresented: .constant(true)) { SettingsMenu(subject: nil, page: nil) })]
    for page in pages {
        let drawn = Drawn(page, size); defer { drawn.close() }
        drawn.window.traitOverrides.preferredContentSizeCategory = UIContentSizeCategory(type)
        if size.width < 600 { drawn.window.traitOverrides.horizontalSizeClass = .compact }
        var isPictured = false
        let cut = try await drawn.cutWords { screen in
            let faults = drawn.faults
            if !isPictured, !faults.isEmpty, let own = drawn.picture.pngData() { Attachment.record([UInt8](own), named: "over \(place?.title ?? "Home") \(Int(size.width)) \(type).png"); isPictured = true }
            #expect(faults.isEmpty, "screen \(screen)")
        }
        #expect(cut.isEmpty, "\(cut.sorted())")
    }
}

private let everywhere: [Place?] = [nil] + PagesTests.places

/// 400 points wide.
@MainActor @Suite(.serialized, .shown) struct WordsNarrowTests {
    @Test(arguments: everywhere) func words(_ place: Place?) async throws { try await wholeWords(place, CGSize(width: 400, height: 1180), .large) }
}

/// 400 points wide, the largest text.
@MainActor @Suite(.serialized, .shown) struct WordsNarrowLargestTests {
    @Test(arguments: everywhere) func words(_ place: Place?) async throws { try await wholeWords(place, CGSize(width: 400, height: 1180), .accessibility5) }
}

/// Beside another app.
@MainActor @Suite(.serialized, .shown) struct WordsBesideTests {
    @Test(arguments: everywhere) func words(_ place: Place?) async throws { try await wholeWords(place, CGSize(width: 585, height: 820), .xxxLarge) }
}

/// Beside another app, the largest text.
@MainActor @Suite(.serialized, .shown) struct WordsBesideLargestTests {
    @Test(arguments: everywhere) func words(_ place: Place?) async throws { try await wholeWords(place, CGSize(width: 585, height: 820), .accessibility5) }
}

/// Upright, larger text.
@MainActor @Suite(.serialized, .shown) struct WordsUprightTests {
    @Test(arguments: everywhere) func words(_ place: Place?) async throws { try await wholeWords(place, Drawn.upright, .accessibility3) }
}

/// Across, the largest text.
@MainActor @Suite(.serialized, .shown) struct WordsAcrossTests {
    @Test(arguments: everywhere) func words(_ place: Place?) async throws { try await wholeWords(place, Drawn.across, .accessibility5) }
}
