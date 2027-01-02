import SwiftUI
import Testing
@testable import PianoTraining

/// The question of a training that asks, with the rows of errors and the settings around it.
@MainActor @Suite(.serialized, .shown) struct RoomTests {
    /// Windows from a third of an iPad to a whole one, upright, low and across, with the smallest and the largest text.
    nonisolated static let rooms: [(CGSize, DynamicTypeSize)] = [Drawn.upright, Drawn.across, CGSize(width: 800, height: 820), CGSize(width: 585, height: 820), CGSize(width: 400, height: 1180)].flatMap { size in
        [DynamicTypeSize.xSmall, .large, .xxxLarge, .accessibility5].map { (size, $0) }
    }
    /// A note alone; under a title; with names under the staff; a written question; the circle of fifths under the longest one, and with answers below it; the symbol of a chord.
    private static let questions: [(name: String, subject: Subject, settings: String)] = [
        ("note", .notes, #"{"autoNotes":false,"asksNotes":true}"#),
        ("side", .notes, #"{"autoNotes":false,"asksNotes":false,"heard":{"kinds":["side"]}}"#),
        ("degree", .notes, #"{"autoNotes":false,"asksNotes":false,"heard":{"kinds":["degree"]}}"#),
        ("above", .theory, #"{"autoTheory":false,"theory":{"kinds":["above"]}}"#),
        ("circle", .theory, #"{"autoTheory":false,"theory":{"kinds":["circle"],"chosen":["circle:parallel"]}}"#),
        ("answers", .theory, #"{"autoTheory":false,"theory":{"kinds":["circle"],"chosen":["circle:count"]}}"#),
        ("chord", .chords, "{}")]

    /// What is asked has its room at every number of rows of errors, and nothing lies on anything else: the staff, whatever stands above and below it, and the symbol of a chord.
    @Test(arguments: rooms) func theQuestionHasRoom(_ size: CGSize, _ type: DynamicTypeSize) async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder.appending(path: "statistics"), withIntermediateDirectories: true)
        let wrong = (60..<72).map { ("notes \($0)", Tally(points: 0, count: $0)) } + (0..<12).map { ("chords \($0):m7", Tally(points: 0, count: 60 + $0)) }
        try JSONEncoder().encode(Dictionary(uniqueKeysWithValues: wrong)).write(to: folder.appending(path: "statistics/\(Statistics.name(.practice)).json"))
        UserDefaults.standard.register(defaults: ["checkUp": false])
        let statistics = Statistics(folder.appending(path: "statistics")), window = CGRect(origin: .zero, size: size)
        Drawn.step("silent"); defer { Drawn.step("loud") }
        for (name, subject, chosen) in Self.questions {
            var begins = try Settings(saved: Data(chosen.utf8))
            begins.waitForPedal = false
            let page = switch subject {
            case .notes: AnyView(EarTrainingView(Drawn.player, statistics, Courses.shared.notes))
            case .theory: AnyView(QuizView(Drawn.player, statistics, Courses.shared.theory))
            default: AnyView(ChordTrainingView(Drawn.player, statistics, Courses.shared.chords))
            }
            let app = try await Visit(on: NavigationStack {
                // In the app its name stands in the menu of its category, never in the bar.
                page.toolbar { ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1) } }
            }.environment(statistics).environment(\.dynamicTypeSize, type), size, begins)
            try await app.see("Pause", within: 10)
            for rows in [1, 5, 10] where rows != 5 || name == "side" {
                Store.shared.settings.errors = rows
                try await app.drawn.settle()
                // In the smallest window with the largest text there may be no room for them at all.
                if let spans = app.drawn.views(UISegmentedControl.self).first(where: { $0.numberOfSegments == 2 && $0.titleForSegment(at: 1) == "All time" }), spans.selectedSegmentIndex != 1 {
                    spans.selectedSegmentIndex = 1
                    spans.sendActions(for: .valueChanged)
                    try await app.drawn.settle()
                }
                let said = "\(name) \(Int(size.width)) x \(Int(size.height)) \(type) \(rows)", all = app.everything
                Attachment.record([UInt8](app.drawn.picture.pngData()!), named: "room \(said).png")
                let shown = all.filter { $0.label!.hasSuffix(" wrong") }, heading = all.first { $0.label == "Most errors" }?.frame, skip = try #require(all.first { $0.label == "Skip" }).frame
                let settings = try #require(all.first { $0.label!.hasPrefix("Automatic") }, "\(said): \(all.map { $0.label! })").frame
                let words = all.filter { $0.traits.contains(.staticText) && $0.frame.maxY < skip.minY && $0.frame.minY > 40 && $0.label != "Most errors" && !$0.label!.trimmingCharacters(in: .whitespaces).isEmpty }
                let asked = try #require(subject != .chords ? all.first { ["Empty staff", "Sheet music", "Circle of fifths"].contains($0.label) } : words.max { $0.frame.height < $1.frame.height }, "\(said): nothing is asked, \(all.map { $0.label! })").frame
                let numbers = "\(said): asked \(asked.integral), skip \(skip.integral), heading \(heading?.integral ?? .null), \(shown.count) rows, settings \(settings.integral)"
                #expect(asked.height >= (subject != .chords ? 90 : 50) && window.contains(asked), "too small: \(numbers)")
                // The box of the settings begins 24 above their first words, that of the rows 16 above theirs.
                #expect(asked.maxY <= skip.minY && skip.maxY <= settings.minY - 24, "one on the other: \(numbers)")
                if let again = all.first(where: { $0.label == "Play again" })?.frame { #expect(!again.intersects(skip) && !again.intersects(asked) && again.maxY <= settings.minY - 24, "the loudspeaker \(again.integral): \(numbers)") }
                // Under the question, not beside it.
                if let heading, heading.minX < skip.midX { #expect(skip.maxY <= heading.minY - 16, "the rows on the question: \(numbers)") }
                #expect(shown.allSatisfy { $0.frame.maxY <= settings.minY }, "the settings on the rows: \(numbers)")
                if subject != .theory, type == .large, size == Drawn.upright || size == Drawn.across { #expect(shown.count == rows, "rows are missing: \(numbers)") }
                print("ROOM \(numbers)")
            }
            try await app.close()
        }
    }
}
