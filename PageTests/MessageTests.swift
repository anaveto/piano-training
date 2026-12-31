import SwiftUI
import Testing
@testable import PianoTraining

/// What the app says without being asked, over the pages, and the pedals and keys that take it away, start and pause. When a message comes stands in tools/check-verdict.swift.
@MainActor @Suite(.serialized) struct MessageTests {
    private let text = "1 min of practice: time for a short break"

    init() {
        for step in ["leave", "silent"] { Drawn.step(step) }
        // As after a start: no practice yet, and nothing open or just taken away.
        Notices.shared.settings = Settings()
        for _ in 0..<2 {
            Notices.shared.practised(-Notices.shared.practised, now: .now)
            Notices.shared.dismiss()
            Notices.shared.gap(breakAfter: 0)
        }
    }

    /// Sight reading begins by itself, after more practice than the user wants without a break.
    private func reading(_ settings: String, _ size: CGSize = Drawn.upright) async throws -> Visit {
        let app = try await Visit(#"{"otherBreak":1,"waitForPedal":false,"noticeSeconds":30,\#(settings)}"#, size)
        Notices.shared.practised(61 - Notices.shared.practised, now: .now)
        try app.activate(Subject.keys.title)
        try await app.wait(5, "its page") { app.one("Automatic practice") == nil }
        try await app.drawn.settle()
        if app.one("Start", .button) != nil { try app.activate("Start") }
        return app
    }
    private func counts(_ app: Visit) -> Bool { app.one("Count ", begins: true) != nil }

    /// It stands during the count-off and stops nothing; the first key takes it away.
    @Test func goesWithTheFirstKey() async throws {
        let app = try await reading(#""countdown":8"#)
        try await app.wait(15, "no message during the count-off") { app.one(text) != nil && counts(app) }
        #expect(app.one("Pause") != nil && app.drawn.faults.filter { $0.contains(text) }.isEmpty)
        Drawn.step("keys 60")
        try await app.gone(text)
        #expect(app.one("Pause") != nil)
        try await app.close()
    }

    /// The middle pedal takes it away and does not pause; the next press does.
    @Test func goesWithThePedal() async throws {
        let app = try await reading(#""countdown":8"#)
        try await app.see(text, within: 15)
        Drawn.step("pedal")
        try await app.gone(text)
        #expect(app.one("Pause") != nil && app.one("Continue") == nil)
        Drawn.step("pedal")
        try await app.see("Continue")
        try await app.see("Press the play button in the top right (or the middle pedal) to start. Press it again to pause.")
        try await app.close()
    }

    /// As a pop-up it holds the music, held upright and across; that is counted off once the pop-up is gone.
    @Test(arguments: [Drawn.upright, Drawn.across]) func popUp(_ size: CGSize) async throws {
        let app = try await reading(#""noticeHolds":true"#, size)
        try await app.see("Go on", within: 15)
        try await Task.sleep(for: .seconds(2))   // fixed wait: the music may not begin under the message
        #expect(app.one("Go on", .button) != nil && app.says(text) && !counts(app))
        #expect(app.drawn.faults.filter { $0.contains("Go on") && $0.contains("edge") }.isEmpty)
        Drawn.step("pedal")
        try await app.gone("Go on")
        try await app.wait(6, "it is not counted off after it") { counts(app) }
        try await app.close()
    }

    /// In Automatic practice it comes between two areas, not between two questions, and the next area begins by itself.
    @Test func betweenTwoAreas() async throws {
        let app = try await Visit(#"{"practiceBreak":1,"waitForPedal":false,"noticeSeconds":30,"practiceCard":4,"practiceWithout":["keys","rhythm","technique","harmony","leads","transposing","passages","solo"]}"#)
        try await app.tap("Automatic practice")
        try await app.tap("Begin now")
        // Before the first question "Skip" does nothing.
        try await app.wait(15, "a question") { app.one("I don’t know", .button)?.isHittable == true }
        Notices.shared.practised(61 - Notices.shared.practised, now: .now)
        try await app.tap("Skip")
        try await app.wait(15, "another question") { app.one("I don’t know", .button)?.isHittable == true }
        #expect(Notices.shared.open == nil)
        try await app.tap("Next training")
        try await app.wait(5, "no message on the card") { app.one("Next") != nil && app.all.contains { $0.label!.hasSuffix(" of practice: time for a short break") } }
        try await app.see("Pause", within: 10)
        try await app.close()
    }

    // MARK: Pedals and keys

    /// The settings let each pedal stand once and take the next key that is pressed; then the pedal and the key both start and pause, and the sign names both.
    @Test func aKeyIsLearnt() async throws {
        let app = try await Visit(), row = "Starts, pauses and confirms"
        try await app.tap(Subject.notes.title)
        try await app.tap("Settings")
        try await app.scroll(to: "Pedals", .button)
        try await app.tap("Pedals")
        try await app.see(row)
        func acts() -> [[Int]] { Act.allCases.map { Store.shared.settings[act: $0] } }
        /// The menu of a row is named after what stands there. The names in it stand in the other rows, too.
        func choose(_ name: String, from now: String) async throws {
            let behind = app.all.filter { $0.label == name }.map(\.frame)
            func own() -> CGRect? { app.all.first { $0.label == name && !behind.contains($0.frame) }?.frame }
            try await app.tap(now)
            guard try await app.wait(5, "\(name) is not in the menu", until: { own() != nil }), let own = own() else { return }
            try await app.touch(CGPoint(x: own.midX, y: own.midY))
        }
        #expect(acts() == [[66], [67], [64]])
        // The right one changes places with the middle one, and back.
        try await choose("Right pedal", from: "Middle pedal")
        try await app.wait(5, "they do not change places") { acts() == [[64], [67], [66]] }
        try await choose("Middle pedal", from: "Right pedal")
        try await app.wait(5, "they do not change back") { acts() == [[66], [67], [64]] }
        try await choose("A key of the piano…", from: "Middle pedal")
        try await app.wait(5, "it does not wait for a key") { app.says("Press it on the piano now") }
        Drawn.step("keys 60")
        try await app.wait(5, "the key is not taken") { app.says("Middle pedal or key C4") }
        #expect(Settings.load().acts == [66: .confirm, 1060: .confirm, 67: .left, 64: .right])
        try await app.tap("Done")
        let sign = "Press the play button in the top right (or the middle pedal or the key C4) to start. Press it again to pause."
        try await app.see(sign)
        for step in ["keys 60", "pedal"] {
            Drawn.step(step)
            try await app.wait(5, "\(step) does not start") { app.one("Pause") != nil && app.one(sign) == nil }
            Drawn.step(step)
            try await app.see(sign)
        }
        try await app.close()
    }

    /// The longest signs, with a pedal and a key that start, in small windows and in large text: they can be read whole, nothing lies on them, and the button that they name stands in the top right.
    @Test(arguments: [Subject.byEar, .harmony, .notes, .solo].filter(Subject.there.contains), [(820.0, DynamicTypeSize.large), (820, .accessibility5), (375, .large), (375, .accessibility2), (375, .accessibility5)])
    func theSignIsWhole(_ subject: Subject, _ window: (width: Double, type: DynamicTypeSize)) async throws {
        let app = try await Visit("{}", CGSize(width: window.width, height: 1180), type: window.type)
        Store.shared.settings.turn(1060, for: .confirm)
        try await app.scroll(to: subject.title, .button)
        try await app.tap(subject.title)
        func look(_ page: String) async throws {
            try await app.drawn.settle()
            let said = "\(subject) \(page) \(Int(window.width)) \(window.type)"
            let sign = try #require(app.all.first { $0.label!.hasPrefix("Press ") && $0.label!.contains(" to start. ") }, "\(said): no sign"), picture = app.drawn.picture, scale = picture.scale
            Attachment.record([UInt8](picture.pngData()!), named: "sign \(said).png")
            let place = CGRect(x: sign.frame.minX * scale, y: sign.frame.minY * scale, width: sign.frame.width * scale, height: sign.frame.height * scale)
            let read = try UIImage(cgImage: try #require(picture.cgImage?.cropping(to: place))).words()
            let missing = sign.label!.components(separatedBy: CharacterSet.letters.inverted).filter { $0.count > 2 && !read.contains($0.lowercased()) }
            #expect(missing.isEmpty && !read.contains("…"), "\(said): not read \(missing), in \(read)")
            #expect(app.drawn.window.bounds.contains(sign.frame), "\(said): \(sign.frame) goes over the edge")
            // What scrolls passes under it.
            for name in ["Start", "Begin", "Skip", "I don’t know", "Done"] { if let other = app.one(name, .button) { #expect(!other.frame.insetBy(dx: 1, dy: 1).intersects(sign.frame), "\(said): “\(name)” lies on it") } }
        }
        if app.one("Start", .button) != nil { try await look("before"); try await app.tap("Start") }
        try await app.see("Begin", within: 10)
        try await look("ready")
        let button = try #require(app.one("Begin", .button)).frame
        #expect(button.maxY < 120 && button.midX > window.width / 2, "the button stands at \(button)")
        try await app.close()
    }
}
