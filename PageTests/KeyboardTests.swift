import SwiftUI
import Testing
@testable import PianoTraining

/// Every keyboard on the first page: a new one is offered and paired there, the paired ones stand beside each other, and each has its own settings and its own number of keys.
@MainActor @Suite(.serialized) struct KeyboardTests {
    init() { Drawn.step("silent") }

    private func keyboard(_ name: String) -> Keyboard? { Drawn.midi.keyboards.first { $0.name == name && $0.online } }
    private func picture(_ app: Visit, _ name: String) { if let data = app.drawn.picture.pngData() { Attachment.record([UInt8](data), named: "\(name).png") } }

    /// As after an installation: nothing is paired, and nothing is there.
    private func bare(_ size: CGSize = Drawn.upright) async throws -> Visit {
        for _ in 0..<200 where Drawn.midi.keyboards.isEmpty { try await Task.sleep(for: .milliseconds(50)) }
        Drawn.pairs = false
        for name in ["A", "B", "S"] { Drawn.step("remove \(name)") }
        for _ in 0..<200 where Drawn.midi.keyboards.contains(where: \.online) { try await Task.sleep(for: .milliseconds(50)) }
        for own in Keyboards.shared.book.all { Drawn.midi.forget(own.id) }
        UserDefaults.standard.register(defaults: ["checkUp": false])
        Store.shared.settings = Settings()
        return try await Visit(on: HomeView(courses: .shared), size, Store.shared.settings)
    }
    /// The other cases find Piano-A again.
    private func end(_ app: Visit) async throws {
        try await app.close()
        for own in Keyboards.shared.book.all { Drawn.midi.forget(own.id) }
        (Drawn.pairs, Store.shared.settings) = (true, Settings())
        for name in ["B", "S"] { Drawn.step("remove \(name)") }
        Drawn.step("add A")
        for _ in 0..<200 where keyboard("Piano-A") == nil { try await Task.sleep(for: .milliseconds(50)) }
        if let own = keyboard("Piano-A") { Drawn.midi.select(own) }
    }

    /// The way of 31 December 2026: a keyboard with 25 keys is switched on beside the piano. It is offered on the first page and paired there, both stand on it, and a tap takes the other one.
    @Test func aNewOneIsOffered() async throws {
        let app = try await bare()
        try await app.see("Looking for keyboards…")
        Drawn.step("add A")
        try await app.see("New keyboard: Piano-A", within: 10)
        #expect(Drawn.midi.connected == nil, "it is taken without a word")
        #expect(app.one("88 keys", .button) != nil, "the number of keys is not told")
        picture(app, "a new piano")
        try await app.tap("Pair")
        try await app.see("Piano-A, Connected", within: 10)
        #expect(app.one("Pair") == nil && Store.shared.settings.keyCount == 88)
        Drawn.step("add S")
        try await app.see("New keyboard: SMK25Mini", within: 10)
        #expect(app.one("25 keys", .button) != nil && Drawn.midi.connected?.name == "Piano-A", "the new one takes over by itself")
        picture(app, "a new small one beside the piano")
        try await app.tap("Pair")
        try await app.see("SMK25Mini, Connected", within: 10)
        try await app.see("Piano-A, On")
        #expect(Store.shared.settings.keyCount == 25 && Drawn.player.output == .iPad)
        picture(app, "both")
        try await app.tap("Piano-A, On")
        try await app.see("Piano-A, Connected", within: 10)
        try await app.see("SMK25Mini, On")
        #expect(Store.shared.settings.keyCount == 88)
        // The one in use goes, and the other one is there: that one is taken. The first one stays where it was.
        Drawn.step("remove A")
        try await app.see("SMK25Mini, Connected", within: 15)
        try await app.see("Piano-A, Disconnected")
        #expect(Store.shared.settings.keyCount == 25)
        picture(app, "the small one alone")
        Drawn.step("remove S")
        try await app.see("SMK25Mini, Disconnected", within: 10)
        Drawn.step("add A")
        try await app.see("Piano-A, Connected", within: 15)
        #expect(Store.shared.settings.keyCount == 88)
        try await end(app)
    }

    /// Its number of keys can be changed before it is paired; what is not wanted is not offered again.
    @Test func theNumberIsChosenFirst() async throws {
        let app = try await bare()
        Drawn.step("add B")
        try await app.see("New keyboard: Piano-B", within: 10)
        try await app.choose("49 keys", from: "88 keys")
        try await app.see("49 keys")
        try await app.tap("Pair")
        try await app.see("Piano-B, Connected", within: 10)
        #expect(Keyboards.shared.book.current?.keys == 49 && Store.shared.settings.keyCount == 49)
        Drawn.step("add S")
        try await app.see("New keyboard: SMK25Mini", within: 10)
        try await app.tap("Do not offer SMK25Mini")
        try await app.gone("New keyboard: SMK25Mini")
        #expect(Drawn.midi.connected?.name == "Piano-B")
        try await end(app)
    }

    /// Where the app sounds and what Automatic practice takes are set for each, and come with it.
    @Test func eachHasItsSettings() async throws {
        let app = try await bare()
        for (step, name) in [("add A", "Piano-A"), ("add S", "SMK25Mini")] {
            Drawn.step(step)
            try await app.see("New keyboard: \(name)", within: 10)
            try await app.tap("Pair")
            try await app.see("\(name), Connected", within: 10)
        }
        func sound(_ choice: String? = nil) async throws -> String? {
            try await app.tap("Settings")
            try await app.tap("Sound and keyboard")
            if let choice { try await app.tap(choice) }
            let now = Output.allCases.map(\.rawValue).first { app.one($0, .selected) != nil }
            try await app.tap("Done")
            try await app.wait(5, "the menu does not close") { app.drawn.window.rootViewController?.presentedViewController == nil }
            return now
        }
        #expect(try await sound() == Output.iPad.rawValue)
        try await app.tap("Piano-A, On")
        try await app.see("Piano-A, Connected", within: 10)
        #expect(try await sound(Output.keyboard.rawValue) == Output.keyboard.rawValue)
        // A training is taken out of Automatic practice while the small one is in use.
        try await app.tap("SMK25Mini, On")
        try await app.see("SMK25Mini, Connected", within: 10)
        #expect(try await sound() == Output.iPad.rawValue)
        try await app.tap("Settings")
        try await app.tap("Automatic practice")
        try await app.turn("Rhythm")
        try await app.tap("Done")
        try await app.wait(5, "the menu does not close") { app.drawn.window.rootViewController?.presentedViewController == nil }
        #expect(Store.shared.settings.practiceWithout == ["rhythm"])
        try await app.tap("Piano-A, On")
        try await app.see("Piano-A, Connected", within: 10)
        #expect(Store.shared.settings.practiceWithout == [] && Drawn.player.output == .keyboard)
        try await app.tap("SMK25Mini, On")
        try await app.see("SMK25Mini, Connected", within: 10)
        #expect(Store.shared.settings.practiceWithout == ["rhythm"] && Drawn.player.output == .iPad)
        try await end(app)
    }

    /// Another keyboard is chosen in the settings while the one before is off: the first page shows both.
    @Test func chosenInTheSettings() async throws {
        let app = try await bare()
        Drawn.step("add A")
        try await app.see("New keyboard: Piano-A", within: 10)
        try await app.tap("Pair")
        Drawn.step("remove A")
        try await app.see("Piano-A, Disconnected", within: 10)
        Drawn.step("add S")
        try await app.wait(10, "no other keyboard") { keyboard("SMK25Mini") != nil }
        try await app.tap("Settings")
        try await app.tap("Sound and keyboard")
        try await app.scroll(to: "SMK25Mini", begins: true)
        try await app.tap("SMK25Mini", begins: true)
        try await app.wait(10, "not connected") { Drawn.midi.connected?.name == "SMK25Mini" }
        try await app.tap("Done")
        try await app.wait(5, "the menu does not close") { app.drawn.window.rootViewController?.presentedViewController == nil }
        try await app.see("SMK25Mini, Connected")
        try await app.see("Piano-A, Disconnected")
        picture(app, "chosen in the settings")
        try await end(app)
    }

    /// Two paired ones and a new one in a small window and with large text: nothing is cut off or lies on something else.
    @Test(arguments: [(Drawn.across, DynamicTypeSize.large), (CGSize(width: 375, height: 1180), .large), (Drawn.upright, .accessibility2), (CGSize(width: 375, height: 1180), .accessibility2)])
    func itHasRoom(_ size: CGSize, _ type: DynamicTypeSize) async throws {
        let app = try await bare(size)
        app.drawn.window.traitOverrides.preferredContentSizeCategory = UIContentSizeCategory(type)
        if size.width < 600 { app.drawn.window.traitOverrides.horizontalSizeClass = .compact }
        for (step, name) in [("add A", "Piano-A"), ("add B", "Piano-B")] {
            Drawn.step(step)
            try await app.wait(10, name) { keyboard(name) != nil }
            Drawn.midi.select(keyboard(name)!)
        }
        Drawn.step("add S")
        try await app.see("New keyboard: SMK25Mini", within: 10)
        try await app.drawn.settle()
        picture(app, "\(Int(size.width)) \(type)")
        let own = try ["Piano-A, On", "Piano-B, Connected", "25 keys", "Pair", "Do not offer SMK25Mini"].map { try #require(app.one($0, .button), "\($0) is not there").frame }
        for (index, frame) in own.enumerated() {
            #expect(app.drawn.window.bounds.insetBy(dx: -1, dy: 0).contains(frame), "\(frame) goes over the edge")
            #expect(frame.height >= 43.5)
            for other in own[..<index] { #expect(frame.insetBy(dx: 1, dy: 1).intersects(other) == false, "\(frame) lies on \(other)") }
        }
        try await end(app)
    }
}
