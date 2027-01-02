import SwiftUI
import Testing
@testable import PianoTraining

/// "Too hard", "Skip" and "Too easy" on the pages of all trainings: they stand there, nothing lies on them, and a finger reaches them. What they mean stands in RuleTests/LevelsTests.swift.
@MainActor @Suite(.serialized, .shown) struct LevelTests {
    /// iPad mini, 11 and 13 inch, upright and across, and a narrow window beside another app.
    nonisolated static let sizes = [CGSize(width: 744, height: 1133), CGSize(width: 1133, height: 744), Drawn.upright, Drawn.across, CGSize(width: 1032, height: 1376), CGSize(width: 1376, height: 1032), CGSize(width: 375, height: 1133)]
    nonisolated static let trainings = Subject.there.filter { $0 != .passages }

    init() {
        for step in ["leave", "silent"] { Drawn.step(step) }
        Notices.shared.dismiss()
        UserDefaults.standard.register(defaults: ["checkUp": false])
    }

    /// At work a training has "Pause". One take has none: on a stage there is no pause.
    private static func runs(_ subject: Subject, _ app: Visit) -> Bool { subject == .performing || app.one("Pause") != nil }
    /// What goes on without a verdict. With others the other part goes on by itself, and one take ends where the player ends it.
    private static func skip(_ subject: Subject) -> String? { switch subject { case .fingers: "Another passage"; case .others, .performing: nil; default: "Skip" } }
    /// What "Too hard" says: in Performing there is one thing to do, and nothing below it.
    private static func easier(_ subject: Subject) -> String { switch subject { case .keys: "Easier music"; case .performing: "begins anew: nothing is easier here"; default: "waits. Next: " } }

    /// From the first page to where the training runs.
    private func open(_ subject: Subject, _ size: CGSize = Drawn.upright, _ type: DynamicTypeSize = .large) async throws -> Visit {
        let app = try await Visit(#"{"waitForPedal":false,"noticeSeconds":30}"#, size, type: type)
        // A window across, or larger than the simulator's screen, can be read and not touched.
        try app.activate(subject.title)
        try await app.wait(5, "its page") { app.one("Automatic practice") == nil }
        try await app.drawn.settle()
        if app.one("Start", .button) != nil { try app.activate("Start") }
        // By ear the buttons stand there before the first melody is asked.
        try await app.wait(20, "\(subject) does not begin") { Self.runs(subject, app) && app.one("Too easy", .button)?.isHittable == true && (subject != .byEar || app.one("Hear it again") != nil) }
        // While the page still comes in, no finger arrives.
        try await app.drawn.settle()
        return app
    }

    /// In every training a finger on "Too easy" brings something else and says what, "Undo" takes it back, and "Too hard" brings the step before.
    @Test(arguments: trainings) func aFingerOnThem(_ subject: Subject) async throws {
        let app = try await open(subject)
        try await app.tap("Too easy")
        let said = subject == .keys ? "Harder music" : "counts as known"
        try await app.wait(5, "it does not say what comes") { app.says(said) }
        try await app.tap("Undo")
        try await app.wait(5, "the message stays") { !app.says(said) }
        for name in ["Too easy", "Too hard"] + [Self.skip(subject)].compactMap({ $0 }) {
            try await app.wait(20, "\(name) cannot be touched") { app.one(name, .button)?.isHittable == true }
            try await app.tap(name)
            if name == "Too hard" { try await app.wait(5, "it does not say what comes") { app.says(Self.easier(subject)) } }
        }
        #expect(Self.runs(subject, app))
        try await app.close()
    }

    /// At each size of an iPad and in a narrow window, with the usual text and with the largest: whole, over nothing else, and under a finger.
    @Test(arguments: sizes, [DynamicTypeSize.large, .accessibility5]) func theyHaveRoom(_ size: CGSize, _ type: DynamicTypeSize) async throws {
        // One training of each kind of page: a question by ear, a chord, a question in words, sheet music, a round in free tempo, improvisation.
        for subject in [Subject.notes, .chords, .theory, .rhythm, .technique, .solo] {
            let app = try await open(subject, size, type), said = "\(subject) \(Int(size.width)) x \(Int(size.height)) \(type)"
            Attachment.record([UInt8](app.drawn.picture.pngData()!), named: "levels \(said).png")
            let names = ["Too hard", "Skip", "Too easy"], all = names.compactMap { app.one($0, .button) }
            #expect(all.count == 3 && all.allSatisfy { $0.isHittable && $0.frame.height >= 30 && app.drawn.window.bounds.contains($0.frame) }, "\(said): \(all.map(\.frame))")
            #expect(app.drawn.faults.filter { fault in names.contains { fault.contains($0) } }.isEmpty, "\(said): \(app.drawn.faults)")
            try await app.close()
        }
    }
}
