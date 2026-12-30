import SwiftUI
import Testing
@testable import PianoTraining

/// The first page: its cards, the ways from it and back, and what stays as it was left.
@MainActor @Suite(.serialized) struct HomeTests {
    /// The numbers are closed at first, open by a tap, and stay so at the next start.
    @Test(arguments: ["Weakest area", "Past 7 days"]) func numbersStayAsTheyWereLeft(_ name: String) async throws {
        var app = try await Visit()
        #expect(app.one(name + ": ", .button, begins: true)?.value == "closed")
        try await app.tap(name + ": ", begins: true)
        #expect(app.one(name + ": ", .button, begins: true)?.value == "open")
        try await app.close()
        app = try await Visit(kept: true)
        #expect(app.one(name + ": ", .button, begins: true)?.value == "open")
        try await app.tap(name + ": ", begins: true)
        #expect(app.one(name + ": ", .button, begins: true)?.value == "closed")
        try await app.close()
    }

    /// A page of a category leads to the others of it by the switch in the bar, and by one step back to the first page, however many were opened.
    @Test(arguments: Category.allCases.filter { $0.places.count > 1 }, [Drawn.upright, Drawn.across]) func others(_ category: PianoTraining.Category, _ size: CGSize) async throws {
        let app = try await Visit("{}", size), names = category.places.map(\.title)
        try await app.tap(names[0])
        for name in names.dropFirst() + [names[0]] {
            try await app.tap(name)
            #expect(app.one(name, [.button, .selected]) != nil, "\(name) is not chosen")
        }
        try await app.back()
        try await app.see("Automatic practice")
        try await app.close()
    }

    /// One alone has no switch.
    @Test func oneAlone() async throws {
        let app = try await Visit()
        try await app.tap("Improvisation")
        #expect(app.one("Improvisation", .button) == nil && app.one("Improvisation") != nil)
        try await app.close()
    }

    /// A training that is hidden leaves its card and the switch, and a card with none goes.
    @Test func hiddenTrainings() async throws {
        let app = try await Visit(#"{"hidden":["rhythm","solo"]}"#)
        for name in ["Rhythm", "Improvisation", "Making music"] { #expect(app.one(name) == nil, "\(name)") }
        try await app.tap("Scales and exercises")
        #expect(app.one("Rhythm") == nil)
        try await app.close()
    }

    /// Automatic practice never takes a training that is switched off.
    @Test func switchedOffTraining() throws {
        let first = Settings(), all = Set(Courses.shared.all(first).keys), without = try Settings(saved: Data(#"{"practiceWithout":["byEar"]}"#.utf8))
        #expect(all.contains(.byEar) && Set(Courses.shared.all(without).keys) == all.subtracting([.byEar]))
    }
}
