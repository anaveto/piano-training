import SwiftUI
import Testing
@testable import PianoTraining

/// The sounds of the metronome: chosen on their page, on that of a training and while it ticks, and played by the piano or by the iPad.
@MainActor @Suite(.serialized, .shown) struct SoundTests {
    let player = Drawn.player

    /// As at the first start, but that everything sounds from the piano.
    init() {
        player.resetSounds()
        (player.output, player.clicksOnKeyboard, player.velocity) = (.keyboard, true, 49)
        (player.beatLevel, player.subdivisionLevel, player.listenTempo, player.listenMetre) = (100, 100, 60, .fourFour)
    }

    private func page(type: DynamicTypeSize = .large) async throws -> Visit {
        let app = try await Visit(type: type)
        try await app.tap("Settings")
        try await app.scroll(to: "Sound and keyboard", .button)
        try await app.tap("Sound and keyboard")
        return app
    }

    /// What the next start begins with is what stands there now.
    private func isKept(_ place: SourceLocation = #_sourceLocation) {
        #expect(MetronomeLevels.load() == MetronomeLevels(beat: player.beatLevel, subdivision: player.subdivisionLevel), sourceLocation: place)
        #expect(MetronomeSounds.load() == MetronomeSounds(keyboardBeat: player.keyboardBeatSound, keyboardSubdivision: player.keyboardSubdivisionSound, ipadBeat: player.ipadBeatSound, ipadSubdivision: player.ipadSubdivisionSound), sourceLocation: place)
        #expect(SameSound.load() == player.sameSound && HiddenSounds.load() == player.hiddenKeyboard && HiddenSounds.load() == player.hiddenIPad, sourceLocation: place)
        #expect(MetronomeAudition.load() == MetronomeAudition(tempo: player.listenTempo, metre: player.listenMetre), sourceLocation: place)
        #expect(UserDefaults.standard.object(forKey: "clicksOnKeyboard") as? Bool == player.clicksOnKeyboard, sourceLocation: place)
    }

    /// The beats and what is between them each have a volume of their own, the same one on the page of a training; the lowest is 5%.
    @Test func volumes() async throws {
        let app = try await page()
        try await app.jump("100%, Beat volume", up: false, 4)
        #expect((player.beatLevel, player.subdivisionLevel) == (60, 100))
        try await app.jump("100%, Subdivision volume", up: false, 2)
        #expect((player.beatLevel, player.subdivisionLevel) == (60, 80))
        isKept()
        try await app.tap("Done")
        try await app.tap("Rhythm")
        try await app.scroll(to: "80%, Subdivision volume")
        try await app.jump("60%, Beat volume", up: false, 6)
        try await app.see("5%, Beat volume")
        #expect((player.beatLevel, player.subdivisionLevel) == (5, 80))
        try await app.close()
    }

    /// From the menus: the piano's two sounds, the iPad's two, and the time signature to listen to. What stands there at first is the wood block and the Korg.
    @Test func chosenFromTheMenus() async throws {
        let app = try await page()
        #expect((player.keyboardBeatSound.name, player.keyboardSubdivisionSound.name, player.ipadBeatSound.name, player.ipadSubdivisionSound.name) == ("Low Wood Block", "Hi Wood Block", "Korg KDM-3", "Korg KDM-3"))
        for (row, first, name) in [("Keyboard beat sound", "Low Wood Block", "Claves"), ("Keyboard subdivision sound", "Hi Wood Block", "Maracas"), ("iPad beat sound", "Korg KDM-3", "Piano Marvel"), ("iPad subdivision sound", "Korg KDM-3", "Beep"),
                                   ("Listen time signature", "4/4", "3/4")] {
            func shown() -> String { app.all.filter { $0.label!.hasPrefix(row) }.map { "\($0.label!) \($0.value ?? "")" }.joined(separator: " ") }
            try await app.scroll(to: row, .button, begins: true)
            #expect(shown().contains(first), "\(shown())")
            try await app.choose(name, from: row)
            try await app.wait(5, "\(name) is not shown") { shown().contains(name) }
        }
        #expect((player.keyboardBeatSound.name, player.keyboardSubdivisionSound.name, player.ipadBeatSound.name, player.ipadSubdivisionSound.name, player.listenMetre.name) == ("Claves", "Maracas", "Piano Marvel", "Beep", "3/4"))
        isKept()
        try await app.close()
    }

    /// A time signature that is not in the list is written into the field behind "Other…", and stands in the row; what cannot be read cannot be left with "Done".
    @Test(arguments: [DynamicTypeSize.large, .accessibility5]) func anotherTimeSignature(_ type: DynamicTypeSize) async throws {
        let app = try await page(type: type), row = "Listen time signature"
        func shown() -> String { app.all.filter { $0.label!.hasPrefix(row) }.map { "\($0.label!) \($0.value ?? "")" }.joined(separator: " ") }
        try await app.scroll(to: row, .button, begins: true)
        try await app.choose("Other…", from: row)
        try await app.write("2+2+3+2+2", in: row)
        #expect(player.listenMetre == .fourFour)
        try await app.type("/8")
        try await app.see("11/8 (2+2+3+2+2)")
        try await app.tap("Done with the time signature")
        try await app.wait(5, "\(shown())") { player.listenMetre == Metre([2, 2, 3, 2, 2], 8) && shown().contains("11/8 (2+2+3+2+2)") }
        isKept()
        // At the largest text three entries stand whole in the menu.
        try await app.choose("4/4", from: row)
        try await app.wait(5, "\(shown())") { player.listenMetre == .fourFour && shown().contains("4/4") }
        try await app.close()
    }

    /// Listening, the arrows go from sound to sound and the clicks go on: the piano plays the one that stands there, each kind at its own loudness.
    @Test func arrowsWhileListening() async throws {
        (player.subdivisionLevel, player.listenTempo) = (50, 200)
        let app = try await page()
        try await app.scroll(to: "Listen to the metronome")
        try await app.tap("Listen to the metronome")
        try await app.see("Stop listening")
        try await app.wait(5, "the piano gets no click") { Visit.clicks.contains { $0.drum == 77 } && Visit.clicks.contains { $0.drum == 76 } }
        #expect(try #require(Visit.clicks.last { $0.drum == 76 }).force < #require(Visit.clicks.last { $0.drum == 77 }).force)
        for (arrow, name, drum) in [("Next keyboard beat sound", "Mute Cuica", 78), ("Next keyboard beat sound", "Open Cuica", 79), ("Previous keyboard beat sound", "Mute Cuica", 78), ("Next keyboard subdivision sound", "Low Wood Block", 77)] {
            try await app.scroll(to: arrow)
            let before = Visit.clicks.count
            try await app.tap(arrow)
            #expect((arrow.contains("subdivision") ? player.keyboardSubdivisionSound : player.keyboardBeatSound).name == name && player.isListening)
            try await app.wait(5, "the piano does not play \(name)") { Visit.clicks.dropFirst(before).contains { $0.drum == drum } }
        }
        try await app.scroll(to: "Stop listening")
        try await app.tap("Stop listening")
        try await app.see("Listen to the metronome")
        #expect(!player.isListening)
        isKept()
        try await app.close()
    }

    /// While a training ticks, what is chosen at the button of the metronome holds from the next click on; without the piano's clicks the piano gets none.
    @Test func whileItTicks() async throws {
        Drawn.step("silent")
        let app = try await Visit(#"{"waitForPedal":false,"rhythm":{"practice":"Off"},"push":{"firstTempo":120}}"#)
        try await app.tap("Rhythm")
        try await app.tap("Start")
        func after(_ what: String, _ isSo: @escaping ([(drum: Int, force: Int)]) -> Bool, _ place: SourceLocation = #_sourceLocation) async throws {
            let before = Visit.clicks.count
            try await app.wait(8, what, place) { isSo(Array(Visit.clicks.dropFirst(before))) }
        }
        try await after("no click") { $0.count > 2 }
        let loud = try #require(Visit.clicks.map(\.force).max())
        try await app.tap("Metronome sound")
        try await app.jump("100%, Beat volume", up: false, 6)
        #expect((player.beatLevel, player.subdivisionLevel) == (40, 100))
        try await after("not softer") { $0.count > 2 && $0.suffix(2).allSatisfy { $0.force < loud } }
        try await app.tap("Next keyboard beat sound")
        try await after("not the next sound") { $0.contains { $0.drum == 78 } }
        try await app.turn("Metronome from the piano")
        #expect(!player.clicksOnKeyboard)
        // What was sent already may still come; then four beats, two seconds, without one.
        var heard = Visit.clicks.count, since = Patience.now
        try await app.wait(10, "the piano clicks on") {
            let now = Visit.clicks.count
            if now != heard { (heard, since) = (now, Patience.now) }
            return Patience.now > since + 2
        }
        try await app.turn("Metronome from the piano")
        try await after("the piano does not click again") { $0.contains { $0.drum == 78 } }
        isKept()
        try await app.close()
    }

    /// A piano that does not answer gets no click: the iPad plays them.
    @Test func aPianoThatDoesNotAnswer() async throws {
        Drawn.step("add B")
        let app = try await page()
        try await app.scroll(to: "Piano-B", .button, begins: true)
        try await app.tap("Piano-B", begins: true)
        try await app.wait(10, "Piano-B") { Drawn.midi.connected?.name == "Piano-B" }
        let before = Visit.clicks.count
        player.startListening()
        try await Patience.wait(2)   // fixed wait: four beats, in which no click may come
        #expect(player.isListening && Visit.clicks.count == before)
        player.stopListening()
        try await app.tap("Piano-A", begins: true)
        try await app.wait(10, "Piano-A") { Drawn.midi.connected?.name == "Piano-A" }
        Drawn.step("remove B")
        try await app.close()
    }

    /// One sound for both, each at its own volume; without it the pair is there again.
    @Test func oneSoundForBoth() async throws {
        (player.beatLevel, player.subdivisionLevel, player.listenTempo) = (100, 20, 200)
        let app = try await page()
        try await app.turn("Same sound for beat and subdivision")
        try await app.tap("Next keyboard beat sound")
        #expect(player.sameSound.isOn && player.sameSound.keyboard.name == "Mute Cuica")
        #expect(app.says("Mute Cuica") && !app.says("Hi Wood Block"))
        let before = Visit.clicks.count
        try await app.scroll(to: "Listen to the metronome")
        try await app.tap("Listen to the metronome")
        try await app.wait(5, "the piano gets no click") { Visit.clicks.count > before + 6 }
        let got = Visit.clicks.dropFirst(before)
        #expect(Set(got.map(\.drum)) == [78] && Set(got.map(\.force)).count > 1, "\(got)")
        isKept()
        player.stopListening()
        try await app.close()
        let again = try await page()
        try await again.turn("Same sound for beat and subdivision")
        #expect(!player.sameSound.isOn && again.says("Low Wood Block") && again.says("Hi Wood Block"))
        try await again.close()
    }

    /// A hidden sound leaves the lists, and what played it goes on to the next one; among the hidden ones it is heard and brought back.
    @Test func hiddenSounds() async throws {
        player.keyboardBeatSound = try #require(PianoDrumSound(note: 80))
        let app = try await page()
        // The rows do not all stand on the page at once.
        func press(_ name: String) async throws { try await app.scroll(to: name, .button); try await app.tap(name) }
        try await press("Hide Mute Triangle, keyboard beat sound")
        #expect(player.keyboardBeatSound.name == "Open Triangle" && player.hiddenKeyboard.away.map(\.name) == ["Mute Triangle"])
        try await press("Previous keyboard beat sound")
        #expect(player.keyboardBeatSound.name == "Open Cuica")
        try await press("Show 1 hidden sounds")
        try await press("Next keyboard beat sound")
        #expect(player.keyboardBeatSound.name == "Mute Triangle")
        try await press("Bring back Mute Triangle, keyboard beat sound")
        try await press("Done with hidden sounds")
        #expect(player.keyboardBeatSound.name == "Mute Triangle" && player.hiddenKeyboard.away.isEmpty)
        try await press("Hide Mute Triangle, keyboard beat sound")
        try await press("Hide Korg KDM-3, iPad beat sound")
        #expect(player.ipadBeatSound.name == "Piano Marvel" && player.ipadSubdivisionSound.name == "Piano Marvel")
        try await app.see("Show 2 hidden sounds")
        isKept()
        // Looked at only: the choice is the one of before.
        let before = player.keyboardBeatSound
        try await press("Show 2 hidden sounds")
        try await press("Next keyboard beat sound")
        #expect(player.keyboardBeatSound.name == "Mute Triangle")
        try await press("Done with hidden sounds")
        #expect(player.keyboardBeatSound == before)
        try await app.close()
    }

    /// The tempo to listen to: a usual one by a tap; on the wheel a tap beside its middle, a slow turn, and a fast one that runs on.
    @Test func tempoOfListening() async throws {
        let app = try await page()
        try await app.scroll(to: "30, Listen tempo")
        for value in [30, 60, 90, 160, 200, 120] {
            try await app.tap("\(value), Listen tempo")
            #expect(player.listenTempo == value && app.says("\(value) quarter notes a minute"))
        }
        try await app.scroll(to: "Listen to the metronome")
        let wheel = try #require(app.wheel("Listen tempo")), frame = wheel.convert(wheel.bounds, to: app.drawn.window)
        func at(_ x: CGFloat) -> CGPoint { CGPoint(x: frame.midX + x, y: frame.midY) }
        try await app.hand.fingerTap(at: at(46))
        try await app.wait(5, "not one more, \(frame)") { player.listenTempo == 121 }
        try await app.drag(at(100), at(-38), 1.2)
        try await app.wait(5, "a slow turn, \(player.listenTempo)") { (123...125).contains(player.listenTempo) }
        // Ten less and ten more, with the buttons beside it, and back where it was.
        let before = player.listenTempo
        try await app.jump("\(before) quarter notes a minute, Listen tempo", up: true)
        #expect(player.listenTempo == before + 10)
        try await app.jump("\(before + 10) quarter notes a minute, Listen tempo", up: false)
        #expect(player.listenTempo == before)
        try await app.drag(at(150), at(-150), 0.1)
        // 300 points are six or seven numbers: the rest it runs by itself.
        try await app.wait(5, "a fast turn does not run on") { player.listenTempo > before + 10 }
        isKept()
        try await app.close()
    }

    /// With the largest text the usual tempos stand in two lines, and each can be tapped.
    @Test func tempoWithLargeText() async throws {
        let app = try await page(type: .accessibility5)
        try await app.scroll(to: "200, Listen tempo")
        let first = try #require(app.one("30, Listen tempo")), last = try #require(app.one("200, Listen tempo"))
        #expect(last.frame.minY >= first.frame.maxY && last.frame.maxX <= Drawn.upright.width, "\(first.frame), \(last.frame)")
        try await app.tap("200, Listen tempo")
        #expect(player.listenTempo == 200)
        try await app.close()
    }

    /// VoiceOver finds the wheel where its row is, wherever the window stands on the screen, reads name and number, and turns it by one, never beyond its ends.
    @Test(arguments: [(Drawn.upright, 0), (CGSize(width: 585, height: 1180), 235), (CGSize(width: 375, height: 1000), 223)]) func wheelForVoiceOver(_ size: CGSize, _ left: CGFloat) async throws {
        let app = try await Visit(on: PaperList { MetronomeListenTempoRow() }, size)
        try await app.tap("30, Listen tempo")
        app.drawn.window.center.x += left
        func find(_ one: NSObject) -> NSObject? { one.accessibilityLabel == "Listen tempo" && one.accessibilityTraits.contains(.adjustable) ? one : Drawn.children(one).lazy.compactMap(find).first }
        let wheel = try #require(find(app.drawn.window)), picker = try #require(app.drawn.views(UIPickerView.self).first), row = try #require(picker.superview)
        let screen = app.drawn.window.windowScene!.screen.coordinateSpace, own = row.convert(row.bounds, to: screen), told = wheel.accessibilityFrame
        #expect(abs(told.minX - own.minX) < 1 && abs(told.width - own.width) < 1 && abs(told.minY - own.minY) < 1 && abs(told.height - own.height) < 1, "told \(told), its row \(own)")
        #expect(own.minX > left && own.maxX < left + size.width)
        #expect(wheel.accessibilityValue == "30 quarter notes a minute")
        wheel.accessibilityIncrement()
        try await app.wait(5, "one more, \(player.listenTempo)") { player.listenTempo == 31 && wheel.accessibilityValue == "31 quarter notes a minute" && picker.selectedRow(inComponent: 0) == 31 - MetronomeAudition.tempoRange.lowerBound }
        for _ in 0..<40 { wheel.accessibilityDecrement() }
        try await app.wait(5, "not beyond its end, \(player.listenTempo)") { player.listenTempo == max(MetronomeAudition.tempoRange.lowerBound, 31 - 40) }
        isKept()
        try await app.close()
    }

    /// How loud the app plays, and the first values of the sound again once that is confirmed.
    @Test func loudnessAndFirstValues() async throws {
        player.output = .separate
        let app = try await page()
        try await app.jump("soft (49 of 127), Loudness of the app", up: true)
        try await app.see("medium soft (59 of 127), Loudness of the app")
        #expect(player.velocity == 59 && UserDefaults.standard.integer(forKey: "velocity") == 59)
        // The recordings play on the iPad, and a note of theirs fades out.
        try await app.jump("20 ms, Each question note fades out in", up: true)
        #expect(player.fading == 30)
        (player.beatLevel, player.output) = (50, .keyboard)
        try await app.back()
        let first = "Default values of home screen, automatic practice and sound"
        try await app.scroll(to: first)
        try await app.tap(first)
        try await app.tap("Reset")
        #expect((player.velocity, player.fading, player.beatLevel, player.output) == (49, 20, 100, .separate))
        try await app.close()
    }
}
