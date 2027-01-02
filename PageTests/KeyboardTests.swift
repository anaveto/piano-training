import os
import SwiftUI
import Testing
@testable import PianoTraining

/// Every keyboard on the first page: a new one is offered and paired there, the paired ones stand beside each other, and each has its own settings and its own number of keys.
@MainActor @Suite(.serialized) struct KeyboardTests {
    init() { Drawn.step("silent"); _ = Self.counted }

    /// Beside the page the app counts what lies on 25 keys. In the slow build of the tests that takes minutes, and on slow cores the page then stands still for up to 24 seconds.
    private let long = 40.0
    /// The part of it that the page's own thread does, 0.15 s in the app and 9 s here, once.
    private static let counted = Settings().technique.items.filter { Room(keys: 25).takes($0, of: .technique) }.count

    private func keyboard(_ name: String) -> Keyboard? { Drawn.midi.keyboards.first { $0.name == name && $0.online } }
    private func picture(_ app: Visit, _ name: String) { if let data = app.drawn.picture.pngData() { Attachment.record([UInt8](data), named: "\(name).png") } }

    /// Every one is new again, also one that is hidden.
    private func forget() {
        for id in Keyboards.shared.book.hidden.keys { Keyboards.shared.show(id) }
        for own in Keyboards.shared.book.all { Drawn.midi.forget(own.id) }
    }
    /// As after an installation: nothing is paired, and nothing is there.
    private func bare(_ size: CGSize = Drawn.upright) async throws -> Visit {
        for _ in 0..<200 where Drawn.midi.keyboards.isEmpty { try await Task.sleep(for: .milliseconds(50)) }
        Drawn.pairs = false
        for name in ["A", "B", "S"] { Drawn.step("remove \(name)") }
        for _ in 0..<200 where Drawn.midi.keyboards.contains(where: \.online) { try await Task.sleep(for: .milliseconds(50)) }
        forget()
        UserDefaults.standard.register(defaults: ["checkUp": false])
        Store.shared.settings = Settings()
        return try await Visit(on: HomeView(courses: .shared), size, Store.shared.settings)
    }
    /// The other cases find Piano-A again.
    private func end(_ app: Visit) async throws {
        try await app.close()
        forget()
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
        try await app.see("New keyboard: Piano-A", within: long)
        #expect(Drawn.midi.connected == nil, "it is taken without a word")
        #expect(app.one("88 keys", .button) != nil, "the number of keys is not told")
        picture(app, "a new piano")
        try await app.tap("Pair")
        try await app.see("Piano-A, Connected", within: long)
        #expect(app.one("Pair") == nil && Store.shared.settings.keyCount == 88)
        Drawn.step("add S")
        try await app.see("New keyboard: SMK25Mini", within: long)
        #expect(app.one("25 keys", .button) != nil && Drawn.midi.connected?.name == "Piano-A", "the new one takes over by itself")
        picture(app, "a new small one beside the piano")
        try await app.tap("Pair")
        try await app.see("SMK25Mini, Connected", within: long)
        try await app.see("Piano-A, On")
        #expect(Store.shared.settings.keyCount == 25 && Drawn.player.output == .iPad)
        picture(app, "both")
        try await app.tap("Piano-A, On")
        try await app.see("Piano-A, Connected", within: long)
        try await app.see("SMK25Mini, On")
        #expect(Store.shared.settings.keyCount == 88)
        // The one in use goes, and the other one is there: that one is taken. The first one stays where it was.
        Drawn.step("remove A")
        try await app.see("SMK25Mini, Connected", within: long)
        try await app.see("Piano-A, Disconnected")
        #expect(Store.shared.settings.keyCount == 25)
        picture(app, "the small one alone")
        Drawn.step("remove S")
        try await app.see("SMK25Mini, Disconnected", within: long)
        Drawn.step("add A")
        try await app.see("Piano-A, Connected", within: long)
        #expect(Store.shared.settings.keyCount == 88)
        try await end(app)
    }

    /// Its number of keys can be changed before it is paired; what is not wanted is hidden, and the settings show it again.
    @Test func theNumberIsChosenFirst() async throws {
        let app = try await bare()
        Drawn.step("add B")
        try await app.see("New keyboard: Piano-B", within: long)
        try await app.choose("49 keys", from: "88 keys")
        try await app.see("49 keys")
        try await app.tap("Pair")
        try await app.see("Piano-B, Connected", within: long)
        #expect(Keyboards.shared.book.current?.keys == 49 && Store.shared.settings.keyCount == 49)
        Drawn.step("add S")
        try await app.see("New keyboard: SMK25Mini", within: long)
        try await app.tap("Hide SMK25Mini")
        try await app.gone("New keyboard: SMK25Mini")
        #expect(Drawn.midi.connected?.name == "Piano-B")
        #expect(!app.says("SMK25Mini"))
        picture(app, "one that is hidden")
        try await app.tap("Settings")
        try await app.tap("Sound and keyboard")
        try await app.scroll(to: "Show SMK25Mini", .button)
        picture(app, "the hidden keyboards")
        // The one in use is hidden here, too, and the other one is shown again.
        try await app.tap("Hide Piano-B")
        try await app.see("Show Piano-B")
        #expect(Drawn.midi.connected == nil && Drawn.midi.shown.isEmpty)
        try await app.scroll(to: "Show SMK25Mini", .button)
        try await app.tap("Show SMK25Mini")
        try await app.gone("Show SMK25Mini")
        #expect(Drawn.midi.offered.map(\.name) == ["SMK25Mini"] && Drawn.midi.hidden.map(\.name) == ["Piano-B"])
        try await end(app)
    }

    /// A lowest and a highest key are set by hand beside the number of keys, and hold at once; without them all keys count again.
    @Test func aPartOfTheKeysIsSet() async throws {
        let app = try await bare()
        Drawn.step("add S")
        try await app.see("New keyboard: SMK25Mini", within: long)
        try await app.tap("Pair")
        try await app.see("SMK25Mini, Connected", within: long)
        try await app.tap("Settings")
        try await app.tap("Sound and keyboard")
        try await app.turn("Only a part of the keys")
        #expect(Store.shared.settings.room == Room(keys: 25))
        try await app.choose("D3", from: "Lowest key")
        try await app.wait(5, "the lowest key is not taken") { Store.shared.settings.room.range == 50...72 }
        try await app.choose("A4", from: "Highest key")
        try await app.wait(5, "the highest key is not taken") { Store.shared.settings.room.range == 50...69 }
        picture(app, "a part of the keys")
        try await app.turn("Only a part of the keys")
        #expect(Store.shared.settings.room == Room(keys: 25) && Keyboards.shared.book.current?.only == nil)
        try await app.tap("Done")
        try await app.wait(5, "the menu does not close") { app.drawn.window.rootViewController?.presentedViewController == nil }
        try await end(app)
    }

    /// Where the app sounds and what Automatic practice takes are set for each, and come with it.
    @Test func eachHasItsSettings() async throws {
        let app = try await bare()
        for (step, name) in [("add A", "Piano-A"), ("add S", "SMK25Mini")] {
            Drawn.step(step)
            try await app.see("New keyboard: \(name)", within: long)
            try await app.tap("Pair")
            try await app.see("\(name), Connected", within: long)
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
        try await app.see("Piano-A, Connected", within: long)
        #expect(try await sound(Output.keyboard.rawValue) == Output.keyboard.rawValue)
        // A training is taken out of Automatic practice while the small one is in use.
        try await app.tap("SMK25Mini, On")
        try await app.see("SMK25Mini, Connected", within: long)
        #expect(try await sound() == Output.iPad.rawValue)
        try await app.tap("Settings")
        try await app.tap("Automatic practice")
        try await app.turn("Rhythm")
        try await app.tap("Done")
        try await app.wait(5, "the menu does not close") { app.drawn.window.rootViewController?.presentedViewController == nil }
        #expect(Store.shared.settings.practiceWithout == ["rhythm"])
        try await app.tap("Piano-A, On")
        try await app.see("Piano-A, Connected", within: long)
        #expect(Store.shared.settings.practiceWithout == [] && Drawn.player.output == .keyboard)
        try await app.tap("SMK25Mini, On")
        try await app.see("SMK25Mini, Connected", within: long)
        #expect(Store.shared.settings.practiceWithout == ["rhythm"] && Drawn.player.output == .iPad)
        try await end(app)
    }

    /// While the card of Automatic practice stands there another keyboard comes into use, and its settings leave that training out: the card names the one that begins.
    @Test func theCardNamesWhatBegins() async throws {
        let app = try await bare()
        Store.shared.settings.practiceCard = 120
        for (step, name) in [("add A", "Piano-A"), ("add S", "SMK25Mini")] {
            Drawn.step(step)
            try await app.see("New keyboard: \(name)", within: long)
            try await app.tap("Pair")
            try await app.see("\(name), Connected", within: long)
        }
        // Which training is the next one with the large keyboard: the small one leaves that one out.
        try await app.tap("Piano-A, On")
        try await app.see("Piano-A, Connected", within: long)
        let first = try #require(Practice.needed(Courses.shared.all(Store.shared.settings))).subject
        try await app.tap("SMK25Mini, On")
        try await app.see("SMK25Mini, Connected", within: long)
        Store.shared.settings.practiceWithout = [first.rawValue]
        try await app.tap("Piano-A, On")
        try await app.see("Piano-A, Connected", within: long)
        try #require(Store.shared.settings.practiceWithout == [])
        try await app.tap("Automatic practice")
        try await app.see("Begin now")
        try await app.see("First")
        let named = Practice.needed(Courses.shared.all(Store.shared.settings))
        try #require(named?.subject == first)
        Drawn.step("remove A")
        try await app.wait(long, "the small one does not come") { Store.shared.settings.practiceWithout == [first.rawValue] }
        let next = try #require(Practice.needed(Courses.shared.all(Store.shared.settings)))
        #expect(next.subject != first)
        try await app.see(next.title, within: 5)
        #expect(app.one(named!.title) == nil)
        picture(app, "another card")
        try await end(app)
    }

    /// Another keyboard is chosen in the settings while the one before is off: the first page shows both.
    @Test func chosenInTheSettings() async throws {
        let app = try await bare()
        Drawn.step("add A")
        try await app.see("New keyboard: Piano-A", within: long)
        try await app.tap("Pair")
        Drawn.step("remove A")
        try await app.see("Piano-A, Disconnected", within: long)
        Drawn.step("add S")
        try await app.wait(long, "no other keyboard") { keyboard("SMK25Mini") != nil }
        try await app.tap("Settings")
        try await app.tap("Sound and keyboard")
        try await app.scroll(to: "SMK25Mini", begins: true)
        try await app.tap("SMK25Mini", begins: true)
        try await app.wait(long, "not connected") { Drawn.midi.connected?.name == "SMK25Mini" }
        try await app.tap("Done")
        try await app.wait(5, "the menu does not close") { app.drawn.window.rootViewController?.presentedViewController == nil }
        try await app.see("SMK25Mini, Connected")
        try await app.see("Piano-A, Disconnected")
        picture(app, "chosen in the settings")
        try await end(app)
    }

    /// The one that is chosen is off, and the other one is on: the chosen one is waited for as long as it takes, also after a question of the iPad was in front of the app. One that comes on meanwhile is taken; left and opened again, the app takes what is there.
    @Test func theChosenOneIsWaitedFor() async throws {
        let app = try await bare()
        for (step, name) in [("add S", "SMK25Mini"), ("add A", "Piano-A")] {
            Drawn.step(step)
            try await app.see("New keyboard: \(name)", within: long)
            try await app.tap("Pair")
            try await app.see("\(name), Connected", within: long)
        }
        Drawn.step("remove S")
        try await app.see("SMK25Mini, Disconnected", within: long)
        try await app.tap("SMK25Mini, Disconnected")
        try await app.see("Piano-A, On", within: long)
        for _ in 0..<2 {
            try await Task.sleep(for: .seconds(4))   // fixed wait: one that is not waited for makes room after 3 seconds, and here nothing may happen
            #expect(Keyboards.shared.book.current?.name == "SMK25Mini" && Drawn.midi.connected == nil)
            Drawn.midi.comeBack()
        }
        // Off and on again, the other one is taken: none is connected.
        Drawn.step("remove A")
        try await app.see("Piano-A, Disconnected", within: long)
        Drawn.step("add A")
        try await app.see("Piano-A, Connected", within: long)
        try await app.tap("SMK25Mini, Disconnected")
        try await app.see("Piano-A, On", within: long)
        Drawn.midi.goAway()
        Drawn.midi.comeBack()
        try await app.see("Piano-A, Connected", within: long)
        try await app.tap("SMK25Mini, Disconnected")
        Drawn.step("add S")
        try await app.see("SMK25Mini, Connected", within: long)
        try await end(app)
    }

    /// A keyboard that is switched off is not offered as a new one while it goes, and the first page stays where it is.
    @Test func goingItIsNoNewOne() async throws {
        let app = try await bare()
        var seen: Set<String> = [], tops: Set<Int> = []
        func watch(_ seconds: Double, until isSo: () -> Bool) async throws {
            let end = Date.now + seconds
            while !isSo(), Date.now < end {
                seen.formUnion(Drawn.midi.keyboards.map(\.name))
                try await Task.sleep(for: .milliseconds(5))
            }
            #expect(isSo())
        }
        Drawn.step("add A")
        try await app.see("New keyboard: Piano-A", within: long)
        try await app.tap("Pair")
        try await app.see("Piano-A, Connected", within: long)
        for _ in 0..<8 {
            tops.insert(Int(try #require(app.one("Automatic practice", .button)).frame.minY))
            Drawn.step("remove A")
            try await watch(10) { keyboard("Piano-A") == nil }
            // What is still listed goes within half a second.
            let since = Date.now
            try await watch(5) { Date.now > since + 0.8 }
            tops.insert(Int(try #require(app.one("Automatic practice", .button)).frame.minY))
            Drawn.step("add A")
            try await watch(10) { keyboard("Piano-A") != nil }
        }
        #expect(seen == ["Piano-A"] && tops.count == 1, "\(seen), \(tops)")
        try await end(app)
    }

    /// Trainings with the small one in use, its 25 keys struck as they lie: what is asked can be answered there, and is right.
    @Test(arguments: [Subject.notes, .byEar, .chords, .theory, .harmony, .technique, .keys].filter(Subject.there.contains)) func onItsKeys(_ subject: Subject) async throws {
        let app = try await bare()
        Drawn.step("add S")
        try await app.see("New keyboard: SMK25Mini", within: long)
        try await app.tap("Pair")
        try await app.see("SMK25Mini, Connected", within: long)
        Room.moved = 0
        for step in ["loud", "perfect", "exact"] { Drawn.step(step) }
        try await app.scroll(to: subject.title, .button)
        try await app.tap(subject.title)
        if app.one("Start", .button) != nil { picture(app, "\(subject) before"); try await app.tap("Start") }
        try await app.see("Begin", within: long)
        picture(app, "\(subject) ready")
        Drawn.step("pedal")
        try await app.see("Pause", within: long)
        func right() -> Bool { app.all.contains { $0.label!.contains(#/Score [1-9]\d* of|[1-9]\d?\d?% right|Accuracy (9\d|100)/#) } }
        try await app.wait(40, "nothing was right", until: right)
        picture(app, "\(subject) played")
        print("ON 25 KEYS \(subject):", app.all.compactMap(\.label).filter { $0.contains("%") || $0.hasPrefix("Score") || $0.hasPrefix("Accuracy") }.prefix(4))
        #expect(Room.moved == 0, "a key was struck that is not there")
        Drawn.step("silent")
        try await end(app)
    }

    /// The report of 31 December 2026, 17:00: the small one was used last and is off, and the piano is switched on. It is connected, on the first page and in a training that stands open. Where both come on together it is the one that was used last.
    @Test func whatComesOnIsConnected() async throws {
        let app = try await bare()
        for (step, name) in [("add A", "Piano-A"), ("add S", "SMK25Mini")] {
            Drawn.step(step)
            try await app.see("New keyboard: \(name)", within: long)
            try await app.tap("Pair")
            try await app.see("\(name), Connected", within: long)
        }
        for name in ["A", "S"] { Drawn.step("remove \(name)") }
        try await app.see("SMK25Mini, Disconnected", within: long)
        try await app.see("Piano-A, Disconnected", within: long)
        Drawn.step("add A")
        try await app.see("Piano-A, Connected", within: long)
        try await app.see("SMK25Mini, Disconnected")
        // In a training: the piano goes, and the small one comes on.
        try await app.scroll(to: Subject.chords.title, .button)
        try await app.tap(Subject.chords.title)
        if app.one("Start", .button) != nil { try await app.tap("Start") }
        try await app.see("Begin", within: long)
        Drawn.step("remove A")
        try await app.see("Keyboard disconnected", within: long)
        Drawn.step("add S")
        try await app.wait(long, "the small one is not taken") { Drawn.midi.connected?.name == "SMK25Mini" }
        try await app.gone("Keyboard disconnected")
        #expect(Store.shared.settings.keyCount == 25 && Drawn.player.output == .iPad)
        for step in ["loud", "perfect", "exact", "pedal"] { Drawn.step(step) }
        try await app.see("Pause", within: long)
        picture(app, "another keyboard in a training")
        for step in ["silent", "remove S"] { Drawn.step(step) }
        try await app.wait(long, "it is still there") { Drawn.midi.connected == nil }
        // Both at once: the small one was used last.
        for step in ["add A", "add S"] { Drawn.step(step) }
        try await app.wait(long, "none is taken") { Drawn.midi.connected != nil }
        #expect(Drawn.midi.connected?.name == "SMK25Mini")
        try await end(app)
    }

    /// How long the whole app stood still at most, on a full Mac: none of its threads ran.
    private final class Gaps: @unchecked Sendable {
        private let lock = NSLock(), timer = DispatchSource.makeTimerSource(queue: .global(qos: .userInteractive))
        private var last = ProcessInfo.processInfo.systemUptime, most = 0.0
        init() {
            timer.schedule(deadline: .now(), repeating: 0.01)
            timer.setEventHandler { [self] in lock.withLock { let now = ProcessInfo.processInfo.systemUptime; (most, last) = (max(most, now - last), now) } }
            timer.resume()
        }
        func end() -> Double { timer.cancel(); return lock.withLock { max(most, ProcessInfo.processInfo.systemUptime - last) } }
    }

    /// The small one sends one time stamp with all its keys, as the real one does by Bluetooth: played in time, it is in time.
    /// Its keys count when they come, so those that come while the whole app stands still are late by right, and nobody can tell it: an exercise with such a moment shows nothing, and another one is played.
    @Test func itsClockStands() async throws {
        defer { Drawn.step("goes") }
        var accuracy: Int?, stood: [Double] = []
        while accuracy == nil, stood.count < 5 {
            let app = try await bare()
            Drawn.step("add S")
            try await app.see("New keyboard: SMK25Mini", within: long)
            try await app.tap("Pair")
            try await app.see("SMK25Mini, Connected", within: long)
            for step in ["stands", "loud", "perfect", "exact"] { Drawn.step(step) }
            try await app.scroll(to: Subject.technique.title, .button)
            try await app.tap(Subject.technique.title)
            try await app.see("Start", within: long)
            try await app.tap("Start")
            try await app.see("Begin", within: long)
            let gaps = Gaps()
            Drawn.step("pedal")
            try await app.see("Pause", within: long)
            func shown() -> Int? { app.all.lazy.compactMap { $0.label!.firstMatch(of: #/Accuracy (\d+)%/#).flatMap { Int($0.1) } }.first }
            try await app.wait(40, "no exercise was judged") { shown() != nil }
            stood.append(gaps.end())
            // Later than this a note is no longer green.
            if stood.last! < 0.08 { accuracy = try #require(shown()) }
            picture(app, "its clock stands")
            Drawn.step("silent")
            try await end(app)
        }
        #expect(try #require(accuracy, "the app stood still in each exercise: \(stood) s") >= 90, "what was played in time is not in time")
    }

    /// Paired by Bluetooth and then on its cable, where it has another name, it is the same keyboard and is not offered as a new one.
    @Test func onItsCable() async throws {
        defer { Drawn.step("remove C") }
        let app = try await bare()
        Drawn.step("add S")
        try await app.see("New keyboard: SMK25Mini", within: long)
        try await app.tap("Pair")
        try await app.see("SMK25Mini, Connected", within: long)
        Drawn.step("remove S")
        try await app.see("SMK25Mini, Disconnected", within: long)
        Drawn.step("add C")
        try await app.see("SMK25Mini, Connected", within: long)
        #expect(app.all.contains { $0.label!.contains("New keyboard") } == false && Drawn.midi.new.isEmpty)
        #expect(Keyboards.shared.book.all.map(\.name) == ["SMK25Mini"] && Store.shared.settings.keyCount == 25)
        picture(app, "on its cable")
        try await end(app)
    }

    /// What does not fit says so before it begins: a piece over five octaves.
    @Test func aPieceNeedsMore() async throws {
        let app = try await bare()
        Drawn.step("add S")
        try await app.see("New keyboard: SMK25Mini", within: long)
        try await app.tap("Pair")
        try await app.see("SMK25Mini, Connected", within: long)
        var low = Sheet.Bar(voices: [Sheet.Voice(staff: 0), Sheet.Voice(staff: 1)])
        (low.sharps, low.time) = (0, Sheet.Time())
        low.voices[0].events = [Sheet.Event(pitches: [Sheet.Pitch(step: 42, alter: 0)], length: Sheet.Length(type: 1))]
        low.voices[1].events = [Sheet.Event(pitches: [Sheet.Pitch(step: 14, alter: 0)], length: Sheet.Length(type: 1))]
        var sheet = Sheet()
        (sheet.title, sheet.bars) = ("Five octaves", [low, low])
        #expect(Room(keys: 25).lacks(sheet.bars.flatMap { $0.voices.flatMap { $0.events.flatMap { $0.pitches.map(\.key) } } }) == 49)
        let piece = Work(id: "five-octaves", sheet: sheet, source: .hand)
        Pieces.shared.save(piece)
        defer { Pieces.shared.delete(piece.id) }
        try await app.scroll(to: "Learn a piece", .button)
        try await app.tap("Learn a piece")
        try await app.scroll(to: "Five octaves", .button, begins: true)
        try await app.tap("Five octaves", begins: true)
        try await app.see("These bars need 49 keys, and the keyboard in use has 25.")
        #expect(app.one("Play", .button)?.traits.contains(.notEnabled) == true)
        picture(app, "a piece that needs more")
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
            try await app.wait(long, name) { keyboard(name) != nil }
            Drawn.midi.select(try #require(keyboard(name), "\(name) is not there"))
        }
        Drawn.step("add S")
        try await app.see("New keyboard: SMK25Mini", within: long)
        try await app.drawn.settle()
        picture(app, "\(Int(size.width)) \(type)")
        let own = try ["Piano-A, On", "Piano-B, Connected", "25 keys", "Pair", "Hide SMK25Mini"].map { try #require(app.one($0, .button), "\($0) is not there").frame }
        for (index, frame) in own.enumerated() {
            #expect(app.drawn.window.bounds.insetBy(dx: -1, dy: 0).contains(frame), "\(frame) goes over the edge")
            #expect(frame.height >= 43.5)
            for other in own[..<index] { #expect(frame.insetBy(dx: 1, dy: 1).intersects(other) == false, "\(frame) lies on \(other)") }
        }
        try await end(app)
    }

    /// What reaches the iPad's piano, from Core MIDI's own thread. None where the keys are not its own to play.
    private func pianoHears() -> OSAllocatedUnfairLock<[[UInt8]]>? {
        let heard = OSAllocatedUnfairLock<[[UInt8]]>(initialState: [])
        return Drawn.midi.listener.withLock { own in
            guard let piano = own else { return nil }
            own = { status, key, force in
                heard.withLock { $0.append([status, key, force]) }
                piano(status, key, force)
            }
            return heard
        }
    }

    /// The order of 1 January 2027: on a small keyboard without a speaker each key sounds from the iPad, as loud as it is struck, and the page shows the notes and the chord. The keyboard goes and comes back, and the page is left with keys held.
    @Test func freePlay() async throws {
        let app = try await bare()
        Drawn.step("add S")
        try await app.see("New keyboard: SMK25Mini", within: long)
        try await app.tap("Pair")
        try await app.see("SMK25Mini, Connected", within: long)
        try await app.scroll(to: "Free play", .button)
        try await app.tap("Free play")
        try await app.see("Play anything")
        #expect(!app.says("plays your keys"))
        picture(app, "free play before the first key")
        let heard = try #require(pianoHears(), "the iPad does not play the keys")
        Drawn.step("keys 60+64+67")
        try await app.see("C", within: long)
        try await app.see("C  E  G")
        try await app.wait(10, "three keys up") { Drawn.midi.keysDown.isEmpty }
        let all = heard.withLock { $0 }
        #expect(all.filter { $0[2] > 0 }.sorted { $0[1] < $1[1] } == [[0x90, 60, 80], [0x90, 64, 80], [0x90, 67, 80]] && Set(all.filter { $0[2] == 0 }.map { $0[1] }) == [60, 64, 67])
        picture(app, "free play with a chord")
        // It goes and comes back.
        Drawn.step("remove S")
        try await app.see("Keyboard disconnected", within: long)
        Drawn.step("add S")
        try await app.gone("Keyboard disconnected")
        let again = try #require(pianoHears(), "the iPad does not play the keys any more")
        Drawn.step("keys 62")
        try await app.see("D", within: long)
        #expect(again.withLock { $0.contains([0x90, 62, 80]) })
        // Left with a key down: its sound ends when it goes up.
        Drawn.step("keys 72")
        try await app.wait(long, "no key") { Drawn.midi.keysDown.contains(72) }
        try await app.back()
        try await app.see("SMK25Mini, Connected")
        try await app.wait(10, "the key does not end") { again.withLock { $0.contains([0x90, 72, 0]) } }
        try await end(app)
    }

    /// A keyboard that plays its keys itself does not sound twice; where it has no sound after all, the gear leads to the one choice.
    @Test func freePlayByItsOwnSound() async throws {
        let app = try await bare()
        Drawn.step("add A")
        try await app.see("New keyboard: Piano-A", within: long)
        try await app.tap("Pair")
        try await app.see("Piano-A, Connected", within: long)
        try await app.scroll(to: "Free play", .button)
        try await app.tap("Free play")
        try await app.see("Piano-A plays your keys", begins: true)
        #expect(pianoHears() == nil)
        picture(app, "free play by its own sound")
        try await app.tap("Settings")
        try await app.tap(Output.iPad.rawValue)
        try await app.tap("Done")
        try await app.wait(5, "the iPad does not play the keys") { !app.says("plays your keys") && pianoHears() != nil }
        try await end(app)
    }

    /// One finger leaves a chord and the others stay: a moment later the page shows what still sounds. When the last ones go, too, that stays to be read.
    @Test func freePlayFollowsTheHand() async throws {
        let app = try await Visit(on: NavigationStack { CategoryPage(places: Category.music.places, courses: .shared, place: .freePlay) }, Drawn.upright)
        try await app.wait(long, "no page hears the keys") { Drawn.midi.onKey != nil }
        for key in [60, 64, 67, 70] { Drawn.midi.onKey?(key, true, 1, 80) }
        try await app.see("C7")
        try await app.see("C  E  G  B♭")
        Drawn.midi.onKey?(70, false, 2, 0)
        try await app.see("C  E  G")
        #expect(app.one("C") != nil && app.one("C7") == nil)
        for key in [60, 64, 67] { Drawn.midi.onKey?(key, false, 3, 0) }
        try await app.drawn.settle()
        #expect(app.one("C  E  G") != nil)
        try await app.close()
    }

    /// As large as the iPads are, held both ways, and beside another app.
    nonisolated private static let sizes = [Drawn.upright, Drawn.across, CGSize(width: 744, height: 1133), CGSize(width: 1133, height: 744), CGSize(width: 585, height: 820), CGSize(width: 400, height: 1180)]

    /// The longest name of a chord, all names, the lowest and the highest key: everything stands whole on the page, one below the other.
    @Test(arguments: sizes) func freePlayHasRoom(_ size: CGSize) async throws {
        let app = try await Visit(on: NavigationStack { CategoryPage(places: Category.music.places, courses: .shared, place: .freePlay) }, size)
        try await app.wait(long, "no page hears the keys") { Drawn.midi.onKey != nil }
        let played: [([Int], String?)] = [([21, 37, 41, 44, 47, 54, 58, 108], nil), (Array(21...108), nil), ([49, 53, 56, 59, 62, 67, 70], "D♭13♭9♯11")]
        for (keys, words) in played {
            for key in keys { Drawn.midi.onKey?(key, true, 1, 80) }
            try await app.drawn.settle()
            if let words { try await app.see(words) }
            let staff = try #require(app.one("Sheet music")).frame, texts = app.all.filter { $0.label!.contains("  ") || $0.label == words }
            #expect(!texts.isEmpty && texts.allSatisfy { $0.frame.minX >= 0 && $0.frame.maxX <= size.width && $0.frame.maxY <= staff.minY + 1 })
            #expect(staff.height > 200 && staff.maxY <= size.height && staff.minX >= 0 && staff.maxX <= size.width, "\(staff)")
            picture(app, "free play \(Int(size.width)) \(keys.count) keys")
            for key in keys { Drawn.midi.onKey?(key, false, 2, 0) }
        }
        try await app.close()
    }
}
