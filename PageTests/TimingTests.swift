import Hammer
import SwiftUI
import Testing
@testable import PianoTraining

/// "it should also always be possible to manually increase or decrease the tempo" – "you should always have a button to just do something in a free tempo instead of with the metronome": above the music of every
/// training with a beat, always in the same place. What follows from a touch stands in RuleTests/ByHandTests.swift.
@MainActor @Suite(.serialized) struct TimingTests {
    nonisolated static let all: [Subject] = [.keys, .rhythm, .technique, .harmony, .leads, .transposing, .passages, .byEar, .notes, .solo] + (Others.isThere ? [.others] : [])
    /// Where a training has free tempo by itself at first, it is set to the metronome; by ear one is chosen that has a beat. Without "heard" the settings would be read as those of an old version, in which every kind is on.
    private static let own: [Subject: String] = [.harmony: #""harmony":{"isFree":false}"#, .byEar: #""autoByEar":false,"heard":{},"byEar":{"kinds":["melody"],"chosen":["melody:6"],"isFree":false}"#,
                                                 .notes: #""autoNotes":false,"asksNotes":false,"heard":{"kinds":["progression"],"chosen":["progression:I-V-vi-IV"],"isFree":false}"#]
    /// In the room of the whole iPad, of half of it, and of a narrow window beside another app.
    nonisolated static let rooms: [(CGSize, DynamicTypeSize)] = [(Drawn.upright, .large), (Drawn.across, .large), (CGSize(width: 585, height: 820), .large), (CGSize(width: 400, height: 1180), .large), (Drawn.upright, .accessibility2), (CGSize(width: 400, height: 1180), .accessibility2)]

    init() { for step in ["leave", "loud"] { Drawn.step(step) } }

    private func open(_ subject: Subject, _ size: CGSize = Drawn.upright, _ type: DynamicTypeSize = .large, _ settings: String? = nil) async throws -> Visit {
        Speeds.shared = Speeds(isKept: false)
        if subject == .passages {
            Made.begin()
            var own = Made.piece(2, hasLeft: false)
            own.excerpts = [Excerpt(id: own.id + "/1", bars: 0..<2)]
            Pieces.shared.save(own)
        }
        let app = try await Visit("{" + [#""waitForPedal":false,"countdown":2"#, settings ?? Self.own[subject] ?? ""].filter { !$0.isEmpty }.joined(separator: ",") + "}", size, type: type)
        let name = subject == .passages ? "Learn a piece" : subject.title
        if size == Drawn.upright { try await app.scroll(to: name, .button) }
        // On a page that lies across no finger arrives.
        try app.activate(name)
        try await app.wait(5, "its page") { app.one("Automatic practice") == nil }
        try await app.drawn.settle()
        if app.one("Start", .button) != nil { try app.activate("Start") }
        return app
    }
    private func tempo(_ app: Visit) -> Int? { app.one("Tempo")?.value.flatMap { Int($0.prefix { $0.isNumber }) } }

    /// Faster, slower and slower still, at once; free tempo, in which nothing counts and no tempo can be set; and back to the metronome at the tempo that was set. The bar does not move.
    @Test(arguments: all) func slowerFasterFree(_ subject: Subject) async throws {
        let app = try await open(subject)
        try await app.wait(20, "no tempo on the page") { tempo(app) != nil }
        let first = try #require(tempo(app)), place = try #require(app.one("Tempo")?.frame)
        for (name, now) in [("Tempo, 10 more", first + 10), ("Tempo, 10 less", first), ("Tempo, 10 less", first - 10)] {
            try await app.tap(name)
            try await app.wait(5, "\(name) does nothing") { tempo(app) == now }
            try await app.wait(5, "it does not go on") { app.one("Pause") != nil }
        }
        try await app.tap("Free tempo")
        try await app.wait(5, "it is not in free tempo") { app.one("Tempo, 10 less")?.traits.contains(.notEnabled) == true && app.one("Tempo, 10 more")?.traits.contains(.notEnabled) == true }
        // By ear the search ends by itself, and so does a duet; what the app plays first comes before the player's word.
        if ![.byEar, .notes, .others].contains(subject) { try await app.see("Done", within: 60) }
        #expect(app.one("Count ", begins: true) == nil)
        try await app.tap("Metronome")
        try await app.wait(5, "it does not come back to the metronome") { app.one("Tempo, 10 less")?.traits.contains(.notEnabled) == false && tempo(app) == first - 10 }
        #expect(app.one("Done", .button) == nil && app.one("Pause") != nil)
        #expect(app.one("Tempo")?.frame == place)
        try await app.close()
    }

    /// By ear the tempo is a setting: what is set above the music stands in the settings of the training, too.
    @Test(arguments: [(Subject.byEar, \Settings.byEar.tempo), (.notes, \.heard.tempo)]) func itStandsInTheSettings(_ subject: Subject, _ path: KeyPath<Settings, Int>) async throws {
        let app = try await open(subject), before = Store.shared.settings[keyPath: path]
        try await app.wait(20, "no tempo on the page") { tempo(app) == before }
        try await app.tap("Tempo, 10 less")
        try await app.wait(5, "it does not get slower") { tempo(app) == before - 10 }
        #expect(Store.shared.settings[keyPath: path] == before - 10)
        try await app.close()
    }

    /// A tempo that is set in a break holds when it goes on.
    @Test func inABreak() async throws {
        let app = try await open(.technique)
        try await app.wait(20, "no tempo on the page") { tempo(app) != nil }
        let first = try #require(tempo(app))
        try await app.tap("Pause")
        try await app.see("Continue")
        try await app.tap("Tempo, 10 less")
        try await app.wait(5, "it does not get slower") { tempo(app) == first - 10 }
        #expect(app.one("Continue") != nil, "it went on by itself")
        try await app.tap("Continue")
        try await app.see("Pause")
        #expect(tempo(app) == first - 10)
        try await app.close()
    }

    /// Where the settings say free tempo there is no beat to change.
    @Test(arguments: [(Subject.harmony, "", "No beat: take the time you need."), (.keys, #""readsFree":true"#, "Done")]) func noneInFreeTempo(_ subject: Subject, _ settings: String, _ words: String) async throws {
        let app = try await open(subject, Drawn.upright, .large, settings)
        try await app.wait(20, "it does not begin") { app.says(words) }
        #expect(app.one("Tempo") == nil && app.one("Tempo, 10 less") == nil && app.one("Metronome") == nil)
        try await app.close()
    }

    /// In every window and with large letters it is whole, and lies on nothing else.
    @Test(arguments: rooms) func itHasRoom(_ size: CGSize, _ type: DynamicTypeSize) async throws {
        for subject in [Subject.technique, .solo, .notes] + Self.all.filter({ $0 == .others }) {
            let app = try await open(subject, size, type)
            try await app.wait(20, "no tempo on the page of \(subject.title)") { tempo(app) != nil }
            try await app.drawn.settle()
            let names = ["Tempo, 10 less", "Tempo, 10 more", "Tempo", "Metronome", "Free tempo"]
            #expect(names.filter { app.one($0).map { !app.drawn.window.bounds.contains($0.frame) } ?? true } == [], "\(subject.title)")
            #expect(app.drawn.faults.filter { fault in names.contains { fault.hasPrefix($0 + " ") || fault.contains("\"\($0)\"") } } == [], "\(subject.title)")
            try await app.close()
        }
    }
}
