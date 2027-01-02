import SwiftUI
import Testing
@testable import PianoTraining

/// Trainings at work, as pictures for the page of the repository (docs/release.md). What is practised in them is made up, the music is free.
@MainActor @Suite(.serialized, .shown) struct PicturesTests {
    init() { for name in ["perfect", "exact"] { Drawn.step(name) } }

    private func keep(_ app: Visit, _ name: String) { Attachment.record([UInt8](app.drawn.picture.pngData()!), named: name + ".png") }

    /// From the first page to the first count.
    private func begin(_ subject: Subject, _ settings: String) async throws -> Visit {
        let app = try await Visit(settings)
        try await app.tap(subject.title)
        if app.one("Start", .button) != nil { try await app.tap("Start") }
        if app.one("Begin", .button) != nil { try await app.tap("Begin") }
        return app
    }

    /// Four chords were heard and played back right.
    @Test func question() async throws {
        let app = try await begin(.notes, #"{"autoNotes":false,"asksNotes":false,"heard":{"kinds":["progression"],"chosen":["progression:I-V-vi-IV"]}}"#)
        try await app.wait(60, "the answer") { app.says("Four chords: ") }
        #expect(app.says("100% right"))
        keep(app, "question")
        try await app.close()
    }

    /// A scale that was not even is told note by note, and comes slower.
    @Test func technique() async throws {
        Drawn.step("uneven")
        let app = try await begin(.technique, #"{"autoTechnique":false,"gap":4,"gapSame":4,"push":{},"technique":{"materials":["major"],"forms":["Scale or arpeggio"],"tempo":100,"pushes":true,"keys":[8,9],"drill":{"figure":4,"octaves":2}}}"#)
        try await app.wait(60, "the report") { app.says("% right") && app.says("late by") }
        keep(app, "technique")
        try await app.close()
        Drawn.step("even")
    }

    /// The settings of Rhythm, with a wheel for each of its tempos, on the whole iPad, in a narrow window and with large letters.
    @Test(arguments: [(Drawn.upright, .large), (CGSize(width: 400, height: 1180), .large), (Drawn.upright, .accessibility2)] as [(CGSize, DynamicTypeSize)]) func wheels(_ size: CGSize, _ type: DynamicTypeSize) async throws {
        let drawn = Drawn(Color.paper.sheet(isPresented: .constant(true)) { SettingsMenu(subject: .rhythm) }, size); defer { drawn.close() }
        drawn.window.traitOverrides.preferredContentSizeCategory = UIContentSizeCategory(type)
        if size.width < 600 { drawn.window.traitOverrides.horizontalSizeClass = .compact }
        var numbers: Set<CGFloat> = []
        try await drawn.through { screen in
            #expect(drawn.faults.isEmpty, "screen \(screen)")
            for wheel in drawn.views(UIPickerView.self) { numbers.formUnion(drawn.views(UILabel.self, in: wheel).filter { Int($0.text ?? "") != nil }.map(\.font.pointSize)) }
            if drawn.controls.contains(where: { $0.name.hasSuffix(", 10 more") }) { Attachment.record([UInt8](drawn.picture.pngData()!), named: "settings \(Int(size.width)) \(type) \(screen).png") }
        }
        // As large as the words around them: 20 points at the usual size, far more at the second of the largest ones.
        #expect(!numbers.isEmpty && numbers.allSatisfy { type == .large ? $0 == 20 : $0 > 30 }, "\(numbers)")
    }

    /// Songs by composers who died more than 70 years ago: the app plays the singer's line, the left pedal and the melody are judged.
    @Test func sightReading() async throws {
        Drawn.step("sings")
        let app = try await begin(.keys, #"{"autoKeys":false,"once":true,"saysWhy":true,"reading":{"chosen":["Romantic/Schubert/Songs","Romantic/Schumann/Songs","Romantic/Clara Schumann/Songs"],"kinds":["Accompaniment"]},"options":{"sings":true,"transposes":true,"shift":2,"dynamics":"Shown","melody":"Counts","pedal":"Shown"}}"#)
        try await app.wait(60, "the report") { app.says(" louder · ") }
        #expect(app.says(", a whole step up") && app.says("The app plays the singer’s line"))
        // The page has turned to the next one: in the middle of it stands what is right so far, and below it how the one before went.
        try await app.wait(40, "judged notes") { app.everything.contains { line in line.label!.hasPrefix("Line ") && line.value?.firstMatch(of: #/green (\d+)/#).map { Int($0.1)! >= 6 } == true } }
        keep(app, "sight-reading")
        try await app.close()
    }
}
