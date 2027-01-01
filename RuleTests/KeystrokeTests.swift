import Foundation
import Testing

/// What the keys of a keyboard with letters do, and that each of them can be another one.
@MainActor struct KeystrokeTests {
    init() { begin() }

    private func act(_ id: String) throws -> KeyAct { try #require(KeyAct.all.first { $0.id == id }) }

    /// The keys that there always were.
    @Test(arguments: [
        ("undo", "⌘Z"), ("redo", "⇧⌘Z"), ("delete", "⌫"), ("up", "↑"), ("down", "↓"), ("finger 0", "0"), ("finger 1", "1"), ("finger 5", "5"), ("after", "-"), ("together", "+ or ⇧+"), ("search", "⌘F"),
        ("go note left", "←"), ("go note right", "→"), ("go beat right", "⌥→"), ("go bar left", "⌘←"), ("go note up", "⌥↑"), ("go hand down", "⌘↓"), ("go row up", "⌥⌘↑"),
        ("choose note right", "⇧→"), ("choose beat left", "⌥⇧←"), ("choose bar right", "⇧⌘→"),
    ]) func atFirst(_ id: String, _ keys: String) throws { #expect(Keystroke.title(Settings()[typing: try act(id)]) == keys) }

    /// At first no two in the editor have the same key, and each has a name of its own.
    @Test func eachHasItsOwn() {
        let settings = Settings()
        #expect(KeyAct.editor.allSatisfy { settings.rival(of: $0) == nil } && settings.typings.count == KeyAct.editor.count + 1)
        #expect(Set(KeyAct.all.map(\.id)).count == KeyAct.all.count && Set(KeyAct.all.map(\.words.name)).count == KeyAct.all.count)
    }

    /// Each takes any key, more than one, or none; the others keep theirs, and at the next start it is the same.
    @Test(arguments: KeyAct.all, [Keystroke("k"), .init("K", [.shift, .command]), .init("f5"), .init("space")]) func another(_ act: KeyAct, _ key: Keystroke) throws {
        var settings = Settings()
        settings.turn(key, for: act)
        #expect(settings[typing: act] == act.usual + [key])
        for old in act.usual { settings.turn(old, for: act) }
        settings = try Settings(saved: JSONEncoder().encode(settings))
        #expect(settings[typing: act] == [key] && KeyAct.all.allSatisfy { $0 == act || settings[typing: $0] == $0.usual })
        if act != .search { #expect(settings.typings[key] == act && act.usual.allSatisfy { settings.typings[$0] == nil }) }
        settings.turn(key, for: act)
        #expect(try Settings(saved: JSONEncoder().encode(settings))[typing: act] == [])
        for old in act.usual { settings.turn(old, for: act) }
        #expect(settings.typed.isEmpty)
    }

    /// One key for two: the first one in the list has it, and the line of the second one says so.
    @Test func oneKeyForTwo() throws {
        var settings = Settings()
        settings.turn(.init("z", .command), for: .delete)
        let rival = try #require(settings.rival(of: .delete))
        #expect(rival.typing == .undo && Keystroke.title(rival.shared) == "⌘Z" && settings.rival(of: .undo) == nil && settings.typings[.init("z", .command)] == .undo)
        // The search of the settings is another page.
        settings.turn(.init("z", .command), for: .search)
        #expect(settings.rival(of: .search) == nil)
    }
}
