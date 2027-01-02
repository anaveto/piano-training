import Hammer
import Testing
@testable import PianoTraining

/// The one menu of the settings: how each page leads to it, and what it does with what is changed there.
@MainActor @Suite(.serialized, .shown) struct SettingsTests {
    /// From each training, the pieces and the repertoire it opens at the page of that one, from Free play at the sound, from Sight Reading Factory and Piano Marvel at the pedals, and leads up to the whole menu.
    /// Great performances has nothing of its own to set: from there the whole menu opens, without a way up.
    @Test(arguments: Category.allCases.flatMap(\.places).filter { $0 != .performances }) func opensAtItsTraining(_ place: Place) async throws {
        let app = try await Visit()
        try await app.tap(place.title)
        try await app.tap("Settings")
        #expect(app.bar == (place == .freePlay ? "Sound and keyboard" : [.site(.factory), .site(.marvel)].contains(place) ? "Pedals" : place.title))
        try await app.back()
        #expect(app.bar == "Settings")
        try await app.tap("Done")
        try await app.back()
        try await app.see("Automatic practice")
        try await app.close()
    }

    /// A line of “Keyboard shortcuts” takes the key that is pressed next, also one that does something else on this page, lets its first one go, and the new one opens the search.
    @Test func aKeyOfAKeyboardWithLetters() async throws {
        let app = try await Visit(), row = "Search the settings", search = KeyAct.search
        func press(_ key: KeyboardKey) async throws { try await app.hand.keyDown(.leftGUI); try await app.hand.keyPress(key); try await app.hand.keyUp(.leftGUI); try await app.drawn.settle() }
        try await app.tap(Subject.notes.title)
        try await app.tap("Settings")
        try await app.back()
        try await app.scroll(to: "Keyboard shortcuts", .button)
        try await app.tap("Keyboard shortcuts")
        try await app.choose("⌘F", from: row)
        try await app.wait(5, "it does not go") { Store.shared.settings[typing: search].isEmpty && app.says("None") }
        for (key, all) in [(KeyboardKey.letterF, "⌘F"), (.letterK, "⌘F or ⌘K")] {
            try await app.choose("Another key…", from: row)
            try await app.wait(5, "it does not wait for a key") { app.says("Press it on the keyboard now") }
            try await press(key)
            try await app.wait(5, "\(all) is not taken") { Keystroke.title(Store.shared.settings[typing: search]) == all && app.says(all) }
        }
        try await press(.letterK)
        try await app.type("metronome")
        try await app.see("Count-off and metronome", begins: true)
        try await app.close()
    }

    /// The page of one piece leads to the settings of the pieces, and the piece still stands there after them.
    @Test func ofOnePiece() async throws {
        let note = Sheet.Event(pitches: [Sheet.Pitch(step: 28, alter: 0)], length: Sheet.Length(type: 1))
        var work = Work(id: Pieces.newID(), sheet: Sheet(), source: .hand)
        work.sheet.title = "Little tune"
        work.sheet.bars = [Sheet.Bar(voices: [Sheet.Voice(staff: 0, events: [note])], clefs: [.treble, .bass], time: Sheet.Time(), sharps: 0)]
        Pieces.shared.save(work)
        defer { Pieces.shared.delete(work.id) }
        let app = try await Visit()
        try await app.tap("Learn a piece")
        try await app.scroll(to: "Little tune", begins: true)
        try await app.tap("Little tune", begins: true)
        try await app.see("Line 1, ", begins: true)
        try await app.tap("Settings")
        #expect(app.bar == "Learn a piece")
        try await app.back()
        #expect(app.bar == "Settings")
        try await app.tap("Done")
        try await app.see("Line 1, ", begins: true)
        try await app.wait(5, "its name") { app.bar == "Little tune" }
        try await app.close()
    }

    /// The first page opens it at its top, with the pages that belong to no training.
    @Test func opensAtItsTop() async throws {
        let app = try await Visit()
        try await app.tap("Settings")
        #expect(app.bar == "Settings")
        for name in ["Automatic practice", "Home screen and daily targets", "Sound and keyboard", "Breaks and messages", "Your own verdict first"] { #expect(app.one(name, .button)?.isHittable == true, "\(name)") }
        try await app.close()
    }

    /// What is changed for another training, on the way through the menu, holds there.
    @Test func changesAnotherTraining() async throws {
        let app = try await Visit()
        try await app.tap("Rhythm")
        try await app.tap("Settings")
        try await app.back()
        try await app.scroll(to: "Sight reading", .button)
        try await app.tap("Sight reading")
        try await app.scroll(to: "90, Tempo")
        try await app.tap("90, Tempo")
        #expect(Store.shared.settings.tempo == 90)
        try await app.tap("Done")
        try await app.back()
        try await app.tap("Sight reading")
        try await app.scroll(to: "90 quarter notes a minute")
        try await app.close()
    }

    /// When a passage is done stands on the page of the metronome, by its usual numbers, and goes with the switch above it; how long a check-up takes stands in Automatic practice.
    @Test func whatIsEnough() async throws {
        let app = try await Visit()
        try await app.tap("Settings")
        try await app.scroll(to: "Count-off and metronome", .button)
        try await app.tap("Count-off and metronome")
        try await app.scroll(to: "95% right, A passage that comes again is done from")
        try await app.scroll(to: "4 tries, Tries in time, at most")
        keep(app, "new-music")
        try await app.step("95% right, A passage that comes again is done from", up: false)
        try await app.step("4 tries, Tries in time, at most", up: true)
        #expect(Store.shared.settings.replayDone == 94 && Store.shared.settings.replayMost == 5)
        try await app.turn("Each passage only once")
        try await app.gone("5 tries, Tries in time, at most")
        #expect(Store.shared.settings.once && Store.shared.settings.replayMost == 5)
        try await app.back()
        try await app.scroll(to: "Automatic practice", .button)
        try await app.tap("Automatic practice")
        try await app.scroll(to: "5 min, A check-up takes at most")
        keep(app, "check-up")
        try await app.step("5 min, A check-up takes at most", up: true)
        #expect(Store.shared.settings.practiceCheckUp == 6)
        try await app.close()
    }

    /// The page as it stands there, beside the result.
    private func keep(_ app: Visit, _ name: String) { if let picture = app.drawn.picture.pngData() { Attachment.record([UInt8](picture), named: name + ".png") } }

    // MARK: The search

    /// Types it and waits until this is found. The build of the tests takes 2 to 8 s to get the search ready on a full Mac, the player's 0.1 s.
    private func search(_ text: String, finds name: String, in app: Visit, isPasted: Bool = false, _ place: SourceLocation = #_sourceLocation) async throws {
        try await app.search(text, isPasted: isPasted, place)
        try await app.see(name, begins: true, within: 60, place)
    }

    /// A name, a part of one, another word and a mistyped one are found, and a setting by what a player calls it, also with a word that the app does not have.
    @Test(arguments: [("Beat volume", "Beat volume"), ("staccato", "Staccato: held for at most"), ("beep", "iPad beat sound"), ("time signature", "Listen time signature"), ("metronme", "Metronome"),
                      ("Show them after", "Show them after"), ("Cm7♭5", "Cm7♭5"), ("bigger notes", "Size of the music"), ("quavers", "Eighths")])
    func isFound(_ text: String, _ name: String) async throws {
        let app = try await Visit()
        try await app.tap("Settings")
        try await search(text, finds: name, in: app)
        try await app.close()
    }

    /// A setting with an explanation has words that a player types for it, in PianoTraining/Meaning.words, and they find it. Here each fiftieth of them, all in tools/check-search.swift.
    @Test func everySettingHasWords() {
        let all = SettingsPages(midi: Drawn.midi, player: Drawn.player, statistics: Drawn.statistics).all.map(\.findable).filter { $0.place.last != "Order" }
        let silent = Set(all.filter { $0.about != nil && Meaning.searches[$0.name] == nil }.map(\.name)).sorted()
        #expect(silent.isEmpty, "a line for each in PianoTraining/Meaning.words: \(silent)")
        let finder = Finder(all), there = Set(all.map(\.name))
        let known = Meaning.searches.filter { there.contains($0.key) }.sorted { $0.key < $1.key }.flatMap { one in one.value.flatMap(\.words).map { (one.key, $0) } }
        let lost = stride(from: 0, to: known.count, by: 50).map { known[$0] }.filter { name, words in !finder.find(words).prefix(10).contains { $0.name == name } }
        #expect(known.count > 6000 && lost.count < 3, "not found: \(lost)")
    }

    @Test func nothingIsFound() async throws {
        let app = try await Visit()
        try await app.tap("Settings")
        try await search("xylophone", finds: "Nothing found for “xylophone”.", in: app)
        try await app.close()
    }

    /// What is found leads to its place, and is changed there alone.
    @Test func leadsToItsPlace() async throws {
        (Drawn.player.beatLevel, Drawn.player.subdivisionLevel) = (100, 100)
        let app = try await Visit(), before = Store.shared.settings
        try await app.tap("Settings")
        try await search("Beat volume", finds: "Beat volume", in: app)
        try await app.tap("Beat volume", begins: true)
        #expect(["Count-off and metronome", "Sound and keyboard"].contains(app.bar))
        try await app.wait(5, "the page does not go to it") { app.one("100%, Beat volume")?.isHittable == true }
        try await app.jump("100%, Beat volume", up: false)
        try await app.see("90%, Beat volume")
        #expect(Drawn.player.beatLevel == 90 && Drawn.player.subdivisionLevel == 100 && Store.shared.settings.changes(since: before).isEmpty)
        // From a page below, over all settings.
        try await search("staccato", finds: "Staccato: held for at most", in: app)
        try await app.tap("Staccato: held for at most", begins: true)
        #expect(app.bar == "Strictness")
        try await app.wait(5, "the page does not go to it") { app.all.contains { $0.isHittable && $0.label!.contains("Staccato: held for at most") } }
        try await app.close()
    }

    /// What is set on the page of one piece and holds for all of them stands in the menu, too; and each distance of Transposing at sight says what it does.
    @Test func ofAllPieces() async throws {
        let app = try await Visit()
        try await app.tap("Settings")
        try await search("Repeats as printed", finds: "Repeats as printed", in: app)
        try await app.tap("Repeats as printed", begins: true)
        #expect(app.bar == "Learn a piece")
        try await app.wait(5, "the page does not go to it") { app.one("Repeats as printed", begins: true)?.isHittable == true }
        try await app.turn("Repeats as printed")
        #expect(!Store.shared.settings.playing.asPrinted)
        for name in ["Beat", "How often"] { try await app.scroll(to: name, begins: true) }
        keep(app, "a-piece")
        try await app.back()
        try await app.scroll(to: "Transposing at sight", .button)
        try await app.tap("Transposing at sight")
        try await app.scroll(to: "Music and distances", .button, begins: true)
        try await app.tap("Music and distances", begins: true)
        try await app.scroll(to: "Minor third", begins: true)
        let before = Store.shared.settings.transposing.far.contains(3)
        try await app.turn("Minor third")
        #expect(Store.shared.settings.transposing.far.contains(3) != before)
        // It is said after the name of the switch.
        #expect(app.one("Minor third", begins: true)?.element.object.accessibilityHint?.hasPrefix("C on the page becomes E♭ or A.") == true)
        keep(app, "distances")
        try await app.close()
    }

    /// Behind a switch that is off it leads to the switch, and stands there once that is on. The next search names the switch no longer, also where its words come all at once.
    @Test func behindASwitch() async throws {
        let app = try await Visit(#"{"divides":false}"#)
        try await app.tap("Settings")
        try await search("Ticks between beats below", finds: "Ticks between beats below", in: app)
        #expect(app.says("with “Ticks between slow beats”"))
        try await app.tap("Ticks between beats below", begins: true)
        try await app.wait(5, "the page does not go to the switch") { app.one("Ticks between slow beats")?.isHittable == true }
        #expect(app.one("Ticks between beats below", begins: true) == nil)
        try await app.turn("Ticks between slow beats")
        try await app.see("Ticks between beats below", begins: true)
        try await search("Ticks between beats below", finds: "Ticks between beats below, ", in: app, isPasted: true)
        try await app.wait(5, "the switch is still asked for") { !app.says("with “Ticks between slow beats”") }
        try await app.close()
    }
}
