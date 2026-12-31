import SwiftUI
import Testing
import Vision
@testable import PianoTraining

/// The pages of the trainings: the pedal that starts and pauses them, what is chosen on them, and how they look.
@MainActor @Suite(.serialized) struct TrainingTests {
    nonisolated static let asked: [Subject] = [.notes, .byEar, .chords, .theory], played = Subject.there.filter { $0 != .passages && !asked.contains($0) }
    private let sign = "Press the middle pedal to start. Press it again to pause.", left = "Press the left pedal to start. Press it again to pause."

    init() { Drawn.step("silent") }

    /// From the first page to where the training waits for the pedal.
    private func open(_ subject: Subject, _ settings: String = "{}", _ size: CGSize = Drawn.upright) async throws -> Visit {
        let app = try await Visit(settings, size)
        try await app.tap(subject.title)
        if app.one("Start", .button) != nil { try await app.tap("Start") }
        return app
    }

    /// Goes to a page of the menu that lies open at a training, does something there, and closes the menu.
    private func shared(_ app: Visit, _ name: String, _ change: () async throws -> Void) async throws {
        // A first question that comes just now moves the page.
        try await app.drawn.settle()
        try await app.tap("Settings")
        try await app.wait(5, "the menu does not open") { app.drawn.window.rootViewController?.presentedViewController != nil }
        try await app.drawn.settle()
        try await app.scroll(to: name, .button)
        try await app.tap(name)
        try await change()
        try await app.tap("Done")
        try await app.wait(5, "the menu does not close") { app.drawn.window.rootViewController?.presentedViewController == nil }
        try await app.drawn.settle()
    }

    // MARK: The pedal

    /// It starts, pauses and goes on in every training, one sign says so, and nothing is counted or asked before; the menu holds the work, which goes on by itself. By ear it plays once more what is
    /// looked for, and the button pauses.
    @Test(arguments: asked + played) func thePedal(_ subject: Subject) async throws {
        let app = try await Visit(), sign = subject == .byEar ? "Press the middle pedal to start. Press it again to hear the same once more." : sign
        try await app.tap(subject.title)
        if app.one("Start", .button) != nil {
            try await app.see(sign)
            try await app.tap("Start")
        }
        try await app.see(sign)
        try await app.see("Begin")
        try await Task.sleep(for: .seconds(1))
        #expect(app.one("Begin") != nil && app.one("Listen") == nil && app.one("Play the note") == nil && app.one("Count ", begins: true) == nil)
        Drawn.step("pedal")
        try await app.see("Pause")
        try await app.gone(sign)
        if subject == .byEar {
            try await app.see("Hear it again", within: 10)
            Drawn.step("pedal")
            try await Task.sleep(for: .seconds(1))
            #expect(app.one("Continue") == nil)
            try await app.tap("Pause")
        } else { Drawn.step("pedal") }
        try await app.see("Continue")
        try await app.see(sign)
        Drawn.step("pedal")
        try await app.see("Pause")
        try await app.tap("Settings")
        try await app.wait(5, "the menu") { app.bar == subject.title && app.one("Done")?.isHittable == true }
        try await app.tap("Done")
        try await app.wait(5, "it does not go on after the menu") { app.one("Pause")?.isHittable == true }
        #expect(app.one(sign) == nil)
        try await app.close()
    }

    /// Without its keyboard a training says so and cannot go on; when that is back, it waits for the pedal.
    @Test func aLostKeyboard() async throws {
        let app = try await open(.notes)
        Drawn.step("pedal")
        try await app.see("Pause")
        Drawn.step("remove A")
        try await app.see("Keyboard disconnected", within: 10)
        // The buttons at the top are drawn after the page.
        try await app.wait(5, "it can still go on") { app.one(sign) == nil && app.one("Continue")?.traits.contains(.notEnabled) == true }
        Drawn.step("add A")
        try await app.see(sign, within: 10)
        Drawn.step("pedal")
        try await app.see("Pause")
        try await app.close()
    }

    /// The left pedal in place of the middle one, chosen in the menu; and without the wait it begins by itself.
    @Test func anotherPedal() async throws {
        let app = try await open(.notes, #"{"waitForPedal":false}"#)
        try await app.wait(10, "it does not begin by itself") { app.one("Pause") != nil && app.one("Skip") != nil }
        try await shared(app, "Pedal") { try await app.tap("Left") }
        #expect(Store.shared.settings.pedal == 67)
        // What the app does itself, over its first page (App.swift).
        Drawn.midi.pedal = 67; defer { Drawn.midi.pedal = 66 }
        try await app.see("Pause")
        Drawn.step("pedal")
        try await Task.sleep(for: .seconds(1))
        #expect(app.one("Pause") != nil)
        Drawn.step("pedal left")
        try await app.see(left)
        try await app.see("Continue")
        Drawn.step("pedal left")
        try await app.see("Pause")
        try await app.close()
    }

    // MARK: By ear

    /// Free tempo is on at first, and what belongs to the beat stands there only without it. At work: the app plays at once, nothing is counted, and the button or the pedal plays the same again.
    @Test func byEarInFreeTempo() async throws {
        let app = try await open(.byEar, #"{"waitForPedal":false}"#)
        try await app.see("Hear it again", within: 10)
        var signs: Set<String> = []
        func look(_ until: () -> Bool, _ what: String) async throws {
            try await app.wait(20, what) { app.all.compactMap(\.label).filter { ["Listen", "Play"].contains($0) || $0.hasPrefix("Your turn in") || $0.hasPrefix("Count ") }.forEach { signs.insert($0) }; return until() }
        }
        try await look({ app.one("Play") != nil }, "it is never the player's turn")
        try await app.tap("Hear it again")
        try await look({ app.one("Listen") != nil }, "it is not heard again")
        try await look({ app.one("Play") != nil }, "it is never the player's turn again")
        Drawn.step("pedal")
        try await look({ app.one("Listen") != nil }, "the pedal does not play it again")
        #expect(app.one("Pause") != nil && app.one("Continue") == nil && app.one("Done", .button) == nil)
        #expect(signs == ["Listen", "Play"], "\(signs)")
        try await app.tap("Skip")
        try await look({ app.one("Play") != nil }, "no other one after Skip")
        try await app.close()
    }

    /// The test piano finds melody after melody: each one is followed by the next, without a pedal or a button.
    @Test func melodyAfterMelody() async throws {
        for step in ["loud", "leave", "perfect"] { Drawn.step(step) }; defer { Drawn.step("silent") }
        let app = try await open(.byEar, #"{"waitForPedal":false,"autoByEar":false,"byEar":{"chosen":["melody:1"]}}"#)
        var turns: [String] = []
        try await app.wait(60, "no four melodies in a minute") {
            if let turn = ["Listen", "Play"].first(where: { app.one($0) != nil }), turns.last != turn { turns.append(turn) }
            return turns.filter { $0 == "Listen" }.count > 4
        }
        #expect(app.says("100%"), "\(app.all.compactMap(\.label))")
        try await app.close()
    }

    /// The switch on the page of the training: with it off the metronome, the count-off and the strictness stand there; it stays as it is set.
    @Test func freeTempoIsSwitched() async throws {
        let app = try await Visit()
        try await app.tap(Subject.byEar.title)
        try await app.see("Free tempo")
        #expect(app.one("Free tempo")?.value == "1" && !app.everything.contains { $0.label == "Metronome by ear" || $0.label == "Strictness" })
        try await app.turn("Free tempo")
        #expect(!Store.shared.settings.byEar.isFree && Store.shared.settings.heard.isFree)
        try await app.scroll(to: "Metronome by ear")
        try await app.scroll(to: "Free tempo")
        try await app.turn("Free tempo")
        try await app.gone("Metronome by ear")
        #expect(Store.shared.settings.byEar.isFree)
        // The first values of the training bring it back.
        var own = Settings(); (own.byEar.isFree, own.heard.isFree) = (false, false)
        own.reset(.byEar)
        #expect(own.byEar.isFree && !own.heard.isFree)
        try await app.close()
    }

    // MARK: Automatic practice

    /// Each training by itself, from its check-up on: it comes up and begins, and while its explanation is read the question waits.
    @Test(arguments: asked + played) func inAutomaticPractice(_ subject: Subject) async throws {
        UserDefaults.standard.set(true, forKey: "checkUp"); defer { UserDefaults.standard.removeObject(forKey: "checkUp") }
        let others = Subject.allCases.filter { $0 != subject }.map { #""\#($0.rawValue)""# }.joined(separator: ",")
        let app = try await Visit(#"{"heard":{},"practiceWithout":[\#(others)]}"#)
        try await app.tap("Automatic practice")
        try await app.tap("Begin now")
        try await app.see(subject.title)
        try await app.see("Pause")
        try await app.tap("What to do")
        func explains() -> Bool { app.all.contains { one in ["What ", "On the page", "1. Listen"].contains { one.label!.hasPrefix($0) } && one.label != "What to do" } }
        try await app.wait(5, "nothing is explained") { explains() }
        // Beside it, it closes.
        try await app.drag(CGPoint(x: 25, y: 1140), CGPoint(x: 25, y: 1140), 0)
        try await app.wait(5, "the explanation stays") { !explains() && app.one("Pause")?.isHittable == true }
        try await app.close()
        // Else the next case of this training finds it going on.
        Courses.shared[subject].leaveCheckUp()
    }

    // MARK: What is chosen

    /// By hand the notes are chosen on the page: with none it says so, and three in a row are asked as sheet music. All of it is there at the next start.
    @Test func notesByHand() async throws {
        let app = try await open(.notes, #"{"waitForPedal":false}"#)
        try await app.turn("Automatic")
        try await app.scroll(to: "Notes asked, None")
        try await app.tap("Notes asked, None")
        try await app.see("No chosen note in this range")
        try await app.tap("C")
        try await app.see("Play the note", within: 10)
        try await app.tap("E")
        try await app.tap("G")
        #expect(Store.shared.settings.keys == [0, 4, 7])
        try await app.turn("Play the answer")
        try await app.step("1, Notes in a row", up: true, 2)
        try await app.wait(20, "no row of three") { app.one("Line 1, ", begins: true) != nil && app.says("3 notes") }
        let kept = Settings.load()
        #expect(kept.changes(since: Store.shared.settings).isEmpty)
        #expect(!kept.repeatCorrect && kept.count == 3 && !kept.autoNotes, "\(kept.changes(since: Settings()))")
        try await app.close()
    }

    /// When something counts as known is set for each training and said in a sentence; the first values come back once that is confirmed, and not before.
    @Test func whenItIsKnown() async throws {
        let app = try await open(.chords)
        func needed() -> Set<String> { Set(app.everything.compactMap(\.label).filter { $0.hasPrefix("Learning ") }.map { $0.components(separatedBy: " of ").last! }) }
        #expect(needed() == ["7"], "\(app.everything.compactMap(\.label))")
        try await app.tap("Settings")
        try await app.scroll(to: "At least 2, 4, 8, 16, 32 other questions between. The last one on another day.")
        try await app.close()
        let again = try await open(.chords)
        try await again.tap("Settings")
        try await again.step("7 right in a row, Known after", up: false, 5)
        try await again.turn("The last one on another day")
        try await again.scroll(to: "At least 2 other questions between.")
        try await again.scroll(to: "Default values", .button)
        try await again.tap("Default values")
        try await again.tap("Cancel")
        #expect(Store.shared.settings.chordRule.known == 2)
        try await again.tap("Done")
        try await again.wait(5, "the page does not know it") { Set(again.everything.compactMap(\.label).filter { $0.hasPrefix("Learning ") }.map { $0.components(separatedBy: " of ").last! }) == ["2"] }
        try await again.tap("Settings")
        try await again.scroll(to: "Default values", .button)
        try await again.tap("Default values")
        try await again.tap("Reset")
        #expect(Store.shared.settings.chordRule == Settings().chordRule)
        try await again.close()
    }

    /// The range in which the tempo stays follows the target.
    @Test func whereTheTempoStays() async throws {
        let app = try await Visit(#"{"target":81}"#)
        try await app.tap("Settings")
        try await app.scroll(to: "Sight reading", .button)
        try await app.tap("Sight reading")
        try await app.scroll(to: "The tempo stays from 76 to 86%", begins: true)
        try await app.close()
    }

    /// The order in which the chords come in: one put next, one dragged to another place, and the first order again.
    @Test func order() async throws {
        let app = try await open(.chords)
        func next() -> String? { app.everything.compactMap(\.label).first { $0.hasPrefix("Next: ") } }
        let first = try #require(next())
        try await shared(app, "Order") {
            #expect(app.one("Default order")?.traits.contains(.notEnabled) == true)
            let rows = app.all.filter { $0.label!.hasSuffix(" next") }.sorted { $0.frame.minY < $1.frame.minY }
            try await app.tap(try #require(rows.dropFirst(6).first?.label))
            #expect(app.one("Default order")?.traits.contains(.notEnabled) == false)
            #expect(Settings.load().chordOrder == Store.shared.settings.chordOrder && !Settings.load().chordOrder.isEmpty)
        }
        let put = try #require(next())
        #expect(put != first)
        try await shared(app, "Order") {
            // By its handle at the right edge, two rows up.
            let rows = app.all.filter { $0.label!.hasSuffix(" next") }.sorted { $0.frame.minY < $1.frame.minY }, high = rows[1].frame.midY - rows[0].frame.midY
            let before = Store.shared.settings.chordOrder, name = rows[2].label!.dropLast(5), x = app.drawn.bar!.convert(app.drawn.bar!.bounds, to: app.drawn.window).maxX - 45
            try await app.drag(CGPoint(x: x, y: rows[2].frame.midY), CGPoint(x: x, y: rows[0].frame.midY - 0.3 * high), 0.5, after: 0.6)
            #expect(Store.shared.settings.chordOrder != before && Store.shared.settings.chordOrder.count == before.count)
            #expect(app.all.filter { $0.label!.hasSuffix(" next") }.min { $0.frame.minY < $1.frame.minY }?.label == name + " next")
        }
        #expect(next() != put)
        try await shared(app, "Order") {
            try await app.tap("Default order")
            try await app.tap("Reset")
        }
        #expect(next() == first)
        try await app.close()
    }

    // MARK: How it looks

    /// Lines of music at 70% of the width are so much shorter; without the bar that moves with the music nothing of its colour lies on them.
    @Test func sizeAndCursor() async throws {
        let app = try await open(.keys, #"{"waitForPedal":false}"#)
        try await app.see("Pause", within: 10)
        func line() throws -> CGRect { try #require(app.one("Line 1, ", begins: true)).frame }
        // The paper and the red of missed notes have more red than blue in them.
        func isBar(_ red: Int, _ green: Int, _ blue: Int) -> Bool { blue > red + 2 }
        let wide = try line()
        try await app.wait(20, "no bar moves with the music") { app.drawn.picture.count(in: wide, isBar) > 100 }
        try await shared(app, "Sheet music and colors") {
            try await app.turn("Cursor that moves with the music")
            try await app.step("100% of the width, Size of the music", up: false, 6)
            try await app.see("70% of the width, Size of the music")
        }
        // It counts, and then the music goes on.
        try await app.see("Count ", begins: true, within: 10)
        try await app.wait(15, "it still counts") { app.one("Count ", begins: true) == nil }
        let narrow = try line()
        #expect(abs(narrow.width / wide.width - 0.7) < 0.01, "\(wide), \(narrow)")
        for _ in 0..<5 {
            #expect(app.drawn.picture.count(in: narrow, isBar) == 0)
            try await Task.sleep(for: .milliseconds(200))
        }
        #expect(app.one("Pause") != nil)
        try await app.close()
    }

    /// The staff of a question at half its size, and ten rows of errors in place of five: as many come as leave the staff its room, across all of them.
    @Test func staffAndRowsOfErrors() async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder.appending(path: "statistics"), withIntermediateDirectories: true)
        try JSONEncoder().encode(Dictionary(uniqueKeysWithValues: (60..<72).map { ("notes \($0)", Tally(points: 0, count: $0)) })).write(to: folder.appending(path: "statistics/\(Statistics.name(.practice)).json"))
        let statistics = Statistics(folder.appending(path: "statistics")), app = try await Visit(statistics: statistics)
        try await app.tap("Notes and chords by ear")
        func staff() throws -> CGRect {
            let area = try #require(app.one("Empty staff")).frame
            try #require(app.drawn.window.bounds.contains(area) && !area.isEmpty, "\(area)")
            return try #require(app.drawn.picture.ink(in: area))
        }
        func rows(_ app: Visit) -> Int { app.all.filter { $0.label!.hasSuffix(" wrong") }.count }
        let whole = try staff()
        try await shared(app, "Questions") {
            try await app.step("100%, Size of the staff", up: false, 5)
            try await app.see("50%, Size of the staff")
        }
        let half = try staff()
        #expect(abs(half.height / whole.height - 0.5) < 0.05, "\(whole), \(half)")
        try await app.tap("All time")
        #expect(rows(app) == 5, "\(app.all.compactMap(\.label))")
        try await app.tap("Settings")
        try await app.step("5, Rows under “Most errors”", up: true, 5)
        try await app.tap("Done")
        let left = try #require(app.one("Empty staff")).frame
        #expect(rows(app) >= 5 && left.height > 80 && app.drawn.window.bounds.contains(left), "\(left), \(rows(app)) rows")
        try await app.close()
        // Held across they stand beside the staff, and all ten have room.
        let across = try await Visit("", Drawn.across, kept: true, statistics: statistics)
        try across.activate("Notes and chords by ear")
        try await across.wait(5, "All time") { across.one("All time") != nil }
        let spans = try #require(across.drawn.views(UISegmentedControl.self).first { $0.titleForSegment(at: 1) == "All time" })
        spans.selectedSegmentIndex = 1
        spans.sendActions(for: .valueChanged)
        try await across.wait(5, "ten rows") { rows(across) == 10 }
        try await across.close()
    }

    /// Windows from a third of an iPad to a whole one, upright, low and across, with the smallest and the largest text.
    nonisolated static let rooms: [(CGSize, DynamicTypeSize)] = [Drawn.upright, Drawn.across, CGSize(width: 800, height: 820), CGSize(width: 585, height: 820), CGSize(width: 400, height: 1180)].flatMap { size in
        [DynamicTypeSize.xSmall, .large, .xxxLarge, .accessibility5].map { (size, $0) }
    }

    /// What is asked has its room at every number of rows of errors, and nothing lies on anything else: the staff of Notes and chords by ear, the symbol of a chord.
    @Test(arguments: rooms) func theQuestionHasRoom(_ size: CGSize, _ type: DynamicTypeSize) async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder.appending(path: "statistics"), withIntermediateDirectories: true)
        let wrong = (60..<72).map { ("notes \($0)", Tally(points: 0, count: $0)) } + (0..<12).map { ("chords \($0):m7", Tally(points: 0, count: 60 + $0)) }
        try JSONEncoder().encode(Dictionary(uniqueKeysWithValues: wrong)).write(to: folder.appending(path: "statistics/\(Statistics.name(.practice)).json"))
        UserDefaults.standard.register(defaults: ["checkUp": false])
        let statistics = Statistics(folder.appending(path: "statistics")), window = CGRect(origin: .zero, size: size)
        Drawn.step("silent")
        var begins = Settings()
        begins.waitForPedal = false
        for subject in [Subject.notes, .chords] {
            let page = subject == .notes ? AnyView(EarTrainingView(Drawn.player, statistics, Courses.shared.notes)) : AnyView(ChordTrainingView(Drawn.player, statistics, Courses.shared.chords))
            let app = try await Visit(on: NavigationStack { page }.environment(statistics).environment(\.dynamicTypeSize, type), size, begins)
            try await app.see("Pause", within: 10)
            for rows in [1, 5, 10] {
                (Store.shared.settings.noteErrors, Store.shared.settings.chordErrors) = (rows, rows)
                try await app.drawn.settle()
                // In the smallest window with the largest text there may be no room for them at all.
                if let spans = app.drawn.views(UISegmentedControl.self).first(where: { $0.numberOfSegments == 2 && $0.titleForSegment(at: 1) == "All time" }), spans.selectedSegmentIndex != 1 {
                    spans.selectedSegmentIndex = 1
                    spans.sendActions(for: .valueChanged)
                    try await app.drawn.settle()
                }
                let said = "\(subject) \(Int(size.width)) x \(Int(size.height)) \(type) \(rows)", all = app.everything
                Attachment.record([UInt8](app.drawn.picture.pngData()!), named: "room \(said).png")
                let shown = all.filter { $0.label!.hasSuffix(" wrong") }, heading = all.first { $0.label == "Most errors" }?.frame, skip = try #require(all.first { $0.label == "Skip" }).frame
                let settings = try #require(all.first { $0.label!.hasPrefix("Automatic") }).frame
                let asked = try #require(subject == .notes ? all.first { ["Empty staff", "Sheet music"].contains($0.label) } : all.filter { $0.traits.contains(.staticText) && $0.frame.maxY < skip.minY && $0.frame.minY > 40 && $0.label != "Most errors" && !$0.label!.trimmingCharacters(in: .whitespaces).isEmpty }.max { $0.frame.height < $1.frame.height }).frame
                let numbers = "\(said): asked \(asked.integral), skip \(skip.integral), heading \(heading?.integral ?? .null), \(shown.count) rows, settings \(settings.integral)"
                #expect(asked.height >= (subject == .notes ? 90 : 50) && window.contains(asked), "too small: \(numbers)")
                #expect(asked.maxY <= skip.minY && skip.maxY <= settings.minY, "one on the other: \(numbers)")
                // Under the question, not beside it.
                if let heading, heading.minX < skip.midX { #expect(skip.maxY <= heading.minY, "the rows on the question: \(numbers)") }
                #expect(shown.allSatisfy { $0.frame.maxY <= settings.minY }, "the settings on the rows: \(numbers)")
                if type == .large, size == Drawn.upright || size == Drawn.across { #expect(shown.count == rows, "rows are missing: \(numbers)") }
                print("ROOM \(numbers)")
            }
            try await app.close()
        }
    }

    /// Beside each other the settings of a page keep room for their words: none stands in a column so narrow that they break.
    @Test(arguments: asked) func settingsHaveRoomForTheirWords(_ subject: Subject) async throws {
        let app = try await open(subject, #"{"autoNotes":false,"asksNotes":false,"autoByEar":false,"autoChords":false,"autoTheory":false}"#)
        try await app.drawn.settle()
        let words = app.everything.filter { $0.traits.contains(.staticText) && $0.label!.contains(where: \.isLetter) }.map { (name: $0.label!, room: $0.frame.size) }
        try #require(words.count > 4, "\(words)")
        let narrow = words.filter { $0.room.width < 100 && $0.room.height > 60 }
        #expect(narrow.isEmpty, "\(narrow)")
        try await app.close()
    }

    /// Another colour for the right notes, as iPadOS's colour well hands it over: the music shows it, the next start has it, and the first one comes back once that is confirmed.
    @Test func colourOfRightNotes() async throws {
        for step in ["loud", "leave", "perfect", "exact"] { Drawn.step(step) }
        let app = try await open(.technique, #"{"autoTechnique":false,"waitForPedal":false,"scoresBars":false,"technique":{"materials":["major"],"forms":["Scale or arpeggio"],"tempo":120,"practice":"Off"}}"#)
        func green() -> [Double] { Settings().rightColor }
        let blue = [0.1, 0.3, 0.9]
        try await shared(app, "Sheet music and colors") {
            let well = try #require(app.drawn.views(UIColorWell.self).min { $0.convert($0.bounds, to: nil).minY < $1.convert($1.bounds, to: nil).minY })
            well.selectedColor = UIColor(red: blue[0], green: blue[1], blue: blue[2], alpha: 1)
            well.sendActions(for: .valueChanged)
            try await app.wait(5, "the colour is not taken") { zip(Store.shared.settings.rightColor, blue).allSatisfy { abs($0 - $1) < 0.01 } }
            #expect(Settings.load().rightColor == Store.shared.settings.rightColor)
        }
        func points(_ colour: [Double]) -> Int { app.drawn.picture.count(in: app.drawn.window.bounds) { r, g, b in zip([r, g, b], colour).allSatisfy { abs(Double($0) - 255 * $1) < 12 } } }
        // A round in free tempo comes first, and a count-off.
        try await app.wait(45, "no right note") { app.everything.contains { $0.label!.hasPrefix("Line ") && $0.value?.hasPrefix("green 0") == false && $0.value?.hasPrefix("green ") == true } }
        try await app.wait(5, "the right notes have not this colour") { points(blue) > 20 }
        #expect(points(green()) == 0)
        try await app.tap("Settings")
        try await app.back()
        let shared = "Default values of what all trainings share"
        try await app.scroll(to: shared)
        try await app.tap(shared)
        try await app.tap("Reset")
        #expect(Store.shared.settings.rightColor == green())
        try await app.close()
    }

    /// In a window as narrow as iPadOS makes it, the passage that a question is about can be read: its line is nearly as wide as the window.
    @Test(arguments: [("home", "home:minor", "Which key is this in"), ("foreign", "foreign:suspension", "The coloured note is not in its chord")]) func passageInANarrowWindow(_ kind: String, _ item: String, _ asks: String) async throws {
        let app = try await open(.theory, #"{"waitForPedal":false,"autoTheory":false,"theory":{"isTheory":true,"kinds":["\#(kind)"],"chosen":["\#(item)"],"spacing":4}}"#, CGSize(width: 400, height: 1180))
        try await app.wait(20, asks) { app.says(asks) && app.one("Line 1, bars 1 to", begins: true) != nil }
        #expect(try #require(app.one("Line 1, bars 1 to", begins: true)).frame.width > 300)
        try await app.close()
    }
}

extension UIImage {
    /// The points of a part of it, from left to right and down, each with red, green and blue from 0 to 255.
    private func points(_ area: CGRect) -> (wide: Int, all: [(Int, Int, Int)]) {
        let part = cgImage!.cropping(to: area.applying(CGAffineTransform(scaleX: scale, y: scale)).integral)!, wide = part.width, high = part.height
        var bytes = [UInt8](repeating: 0, count: 4 * wide * high)
        let context = CGContext(data: &bytes, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: 4 * wide, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(part, in: CGRect(x: 0, y: 0, width: wide, height: high))
        return (wide, stride(from: 0, to: bytes.count, by: 4).map { (Int(bytes[$0]), Int(bytes[$0 + 1]), Int(bytes[$0 + 2])) })
    }

    func count(in area: CGRect, _ isSo: (Int, Int, Int) -> Bool) -> Int { points(area).all.filter(isSo).count }

    /// The print on it in small letters, line after line without a space; a word that is cut off ends with "…".
    func words() throws -> String {
        let request = VNRecognizeTextRequest()
        (request.recognitionLevel, request.usesLanguageCorrection) = (.accurate, false)
        try VNImageRequestHandler(cgImage: cgImage!).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined().lowercased().replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "...", with: "…")
    }

    /// The box around all that is dark there, in points of the screen.
    func ink(in area: CGRect) -> CGRect? {
        let (wide, all) = points(area), dark = all.indices.filter { all[$0].0 + all[$0].1 + all[$0].2 < 300 }
        guard let top = dark.first, let end = dark.last else { return nil }
        let across = dark.map { $0 % wide }
        return CGRect(x: Double(across.min()!) / scale, y: Double(top / wide) / scale, width: Double(across.max()! - across.min()!) / scale, height: Double(end / wide - top / wide) / scale)
    }
}
