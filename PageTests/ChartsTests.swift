import SwiftUI
import Testing
@testable import PianoTraining

/// The charts of Free play: each comes and goes with its button, goes with what is played, and leaves the notes their room.
@MainActor @Suite(.serialized) struct ChartsTests {
    init() {
        Drawn.step("silent")
        UserDefaults.standard.removeObject(forKey: "freePlayCharts")
    }

    /// As large as the iPads are, held both ways, and beside another app.
    nonisolated private static let sizes = [Drawn.upright, Drawn.across, CGSize(width: 744, height: 1133), CGSize(width: 1133, height: 744), CGSize(width: 585, height: 820), CGSize(width: 400, height: 1180)]

    private func open(_ size: CGSize = Drawn.upright) async throws -> Visit {
        let app = try await Visit(on: NavigationStack { CategoryPage(places: Category.music.places, courses: .shared, place: .freePlay) }, size)
        try await app.wait(20, "no page hears the keys") { Drawn.midi.onKey != nil }
        return app
    }
    private func play(_ keys: Int...) { for key in keys { Drawn.midi.onKey?(key, true, 1, 80) } }
    private func lift(_ keys: Int...) { for key in keys { Drawn.midi.onKey?(key, false, 2, 0) } }
    private func circle(_ app: Visit) -> String? { app.all.first { $0.label == "Circle of fifths" && !$0.traits.contains(.button) }?.value }
    private func isLit(_ app: Visit, _ words: String) -> Bool? { app.one(words, begins: true).map { $0.traits.contains(.selected) } }
    private func picture(_ app: Visit, _ name: String) { Attachment.record([UInt8](app.drawn.picture.pngData()!), named: name + ".png") }

    /// Nothing is open at first. The circle comes with its button, lights the chord that is played, and a tap on it chooses the key of the chords beside it; the button takes it away. What is open is open the next time.
    @Test func aChartComesAndGoes() async throws {
        var app = try await open()
        #expect(circle(app) == nil && !app.says("Key: "))
        try await app.tap("Circle of fifths")
        try await app.wait(5, "no circle") { circle(app) == "C major chosen" }
        play(55, 59, 62, 65)
        try await app.wait(5, "G7 is not lit: \(circle(app) ?? "no circle")") { circle(app) == "C major chosen, played: G major" }
        lift(55, 59, 62, 65)
        try await app.tap("Chords of the key")
        try await app.see("V, G, G7")
        #expect(isLit(app, "V, G, G7") == true && isLit(app, "I, C, Cmaj7") == false)
        try await app.scroll(to: "E♭ major", .button)
        try await app.tap("E♭ major")
        try await app.see("Key: E♭ major")
        try await app.see("ii, Fm, Fm7")
        try await app.tap("Circle of fifths")
        try await app.wait(5, "the circle stays") { circle(app) == nil }
        try await app.close()
        app = try await open()
        try await app.see("ii, Fm, Fm7")
        #expect(circle(app) == nil && app.says("Key: E♭ major"))
        try await app.close()
    }

    /// The scale on the keys and the name of two keys, as they are played.
    @Test func scalesAndIntervals() async throws {
        let app = try await open()
        try await app.tap("Intervals")
        try await app.see("Play two keys")
        play(60, 64)
        try await app.see("Major third")
        try await app.wait(5, "the third is not lit") { isLit(app, "Major third: 4 half steps, C–E") == true }
        #expect(isLit(app, "Minor third: 3 half steps") == false)
        lift(60, 64)
        try await app.tap("Scales")
        try await app.wait(5, "no scale") { app.all.contains { $0.label == "C major" && $0.value == "1 C, 2 D, 3 E, 4 F, 5 G, 6 A, 7 B" } }
        try await app.tap("Chord shapes")
        try await app.scroll(to: "C7: C E G B♭")
        #expect(!app.says("C13♭9♯11: "))
        try await app.scroll(to: "All \(FreeCharts.kinds.count) kinds", .button)
        try await app.tap("All \(FreeCharts.kinds.count) kinds")
        try await app.scroll(to: "C13♭9♯11: ", begins: true)
        try await app.close()
    }

    /// With one chart open and with all of them the notes stand whole on the page, large enough to be read, and nothing of the charts lies on them.
    @Test(arguments: sizes) func theNotesKeepTheirRoom(_ size: CGSize) async throws {
        let app = try await open(size), isBeside = size.width > size.height
        // No touch arrives on a page held across.
        func turn(_ name: String) async throws { if size == Drawn.across || isBeside { try app.activate(name) } else { try await app.tap(name) } }
        play(49, 53, 56, 59, 62, 67, 70)
        for chart in FreeCharts.Chart.allCases {
            try await turn(chart.rawValue)
            try await app.drawn.settle()
            let staff = try #require(app.one("Sheet music")).frame, key = try #require(app.one("Key: C major", begins: true)).frame
            // As high as the narrowest window lets it be, where that is less.
            #expect(staff.height > min(190, 0.45 * staff.width) && staff.minX >= 0 && staff.maxX <= size.width && staff.maxY <= size.height && staff.minY >= key.maxY, "\(chart): \(staff)")
            let cells = app.all.filter { $0.label == "Circle of fifths" && !$0.traits.contains(.button) || $0.label!.hasPrefix("I, C") || $0.label!.hasPrefix("Minor second") }.map(\.frame)
            #expect(cells.allSatisfy { isBeside ? $0.minX >= staff.maxX : $0.minY >= staff.maxY }, "\(chart): \(cells) over \(staff)")
            picture(app, "charts \(Int(size.width)) \(chart.rawValue)")
        }
        // Each by itself, from its upper edge on.
        for chart in FreeCharts.Chart.allCases { try await turn(chart.rawValue) }
        for chart in FreeCharts.Chart.allCases {
            try await turn(chart.rawValue)
            try await app.drawn.settle()
            picture(app, "charts \(Int(size.width)) only \(chart.rawValue)")
            // The circle alone takes the room that the page has for it.
            if chart == .fifths, let circle = app.all.first(where: { $0.label == "Circle of fifths" && !$0.traits.contains(.button) })?.frame {
                #expect(size.height - circle.maxY < 130 || circle.width > 0.8 * (isBeside ? 0.5 : 1) * size.width, "\(circle) in \(size)")
            }
            try await turn(chart.rawValue)
        }
        try await app.close()
    }
}
