import SwiftUI
import Testing
import Vision
@testable import PianoTraining

/// The pages of the trainings: the pedal that starts and pauses them, what is chosen on them, and how they look.
@MainActor @Suite(.serialized, .shown) struct TrainingTests {
    /// No pedal starts a take of Performing: PerformingTests.
    nonisolated static let asked: [Subject] = [.notes, .byEar, .chords, .theory], played = Subject.there.filter { ![.passages, .performing].contains($0) && !asked.contains($0) }
    private let sign = "Press the play button in the top right (or the middle pedal) to start. Press it again to pause.", left = "Press the play button in the top right (or the left pedal) to start. Press it again to pause."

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
        let app = try await Visit(), sign = subject == .byEar ? "Press the play button in the top right (or the middle pedal) to start. Press the button again to pause, the middle pedal plays the same once more." : sign
        try await app.tap(subject.title)
        if app.one("Start", .button) != nil {
            // There the button in the page starts, and the one in the bar comes after it.
            try await app.see("Press “Start” (or the middle pedal) to start. The pause button in the top right ", begins: true)
            try await app.tap("Start")
        }
        try await app.see(sign)
        try await app.see("Begin")
        try await Patience.wait(1)   // fixed wait: nothing may begin before the pedal
        #expect(app.one("Begin") != nil && app.one("Listen") == nil && app.one("Play the note") == nil && app.one("Count ", begins: true) == nil)
        Drawn.step("pedal")
        try await app.see("Pause")
        try await app.gone(sign)
        if subject == .byEar {
            try await app.see("Hear it again", within: 10)
            let before = Visit.told("to hear once more")
            Drawn.step("pedal")
            // Not by the clock: on a busy Mac the pedal came 1.2 s after its step, when "Pause" was touched already.
            try await app.wait(5, "the pedal does not play it again") { Visit.told("to hear once more") > before }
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
        try await shared(app, "Pedals") {
            for name in ["Left pedal", "Middle pedal"] { try await app.choose(name, from: "Start and go on") }
        }
        #expect(Store.shared.settings[act: .start] == [67])
        Store.shared.settings[act: .pause] = [67]
        // What the app does itself, over its first page (App.swift).
        Drawn.midi.acts = Store.shared.settings.acts; defer { Drawn.midi.acts = Settings().acts }
        try await app.see("Pause")
        Drawn.step("pedal")
        try await Patience.wait(1)   // fixed wait: the middle pedal may no longer pause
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
        let app = try await open(.byEar, #"{"waitForPedal":false,"autoByEar":false,"heard":{},"byEar":{"kinds":["melody"],"chosen":["melody:1"]}}"#)
        var turns: [String] = []
        try await app.wait(60, "no four melodies in a minute") {
            if let turn = ["Listen", "Play"].first(where: { app.one($0) != nil }), turns.last != turn { turns.append(turn) }
            return turns.filter { $0 == "Listen" }.count > 4
        }
        #expect(app.says("100%"), "\(app.all.compactMap(\.label))")
        try await app.close()
    }

    /// Rapid fire: lifting the right key brings the next question, without a button; after two misses the answer stands there and is played. The time is long here, for a Mac on which the page comes late.
    @Test func rapidFire() async throws {
        let log = Told(), app = try await open(.rapid, #"{"waitForPedal":false,"rapid":{"answer":10}}"#)
        func heard(_ count: Int) async throws -> [Int] {
            func all() -> [[Int]] { log.lines.compactMap { $0.firstMatch(of: #/heard ([0-9+]+) last=/#).map { $0.1.split(separator: "+").compactMap { Int($0) } } } }
            try await app.wait(20, "not \(count) times something to answer") { all().count >= count }
            #expect(all().count == count)
            return all()[count - 1]
        }
        func picture(_ name: String) { Attachment.record([UInt8](app.drawn.picture.pngData()!), named: "rapid fire \(name).png") }
        let first = try await heard(1)
        try await app.see("Play the note")
        #expect(app.one("Empty staff") != nil && app.one("I don’t know")?.isHittable == true)
        app.isClear()
        picture("asked")
        try await app.strike([first])
        let second = try await heard(2)
        #expect(app.says("100%"), "\(app.all.compactMap(\.label))")
        try await app.strike([[second[0] + 1]])
        try await app.see("Once more")
        #expect(try await heard(3) == second && app.one("Sheet music") != nil)
        picture("once more")
        try await app.strike([[second[0] + 1]])
        try await app.see("Play this note")
        #expect(try await heard(4) == second && app.one("Sheet music") != nil)
        app.isClear()
        picture("shown")
        try await app.strike([second])
        #expect(try await heard(5) != second)
        #expect(app.says("50%"), "\(app.all.compactMap(\.label))")
        try await app.close()
    }

    /// What the app works until the next picture goes to the screen, in seconds of its own processor: a busy Mac makes that no longer.
    private func untilDrawn(_ act: () -> Void) async -> Double {
        func work() -> Double { Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)) / 1e9 }
        let start = work()
        act()
        return await withCheckedContinuation { done in
            // After the last one of the system, which hands the picture over.
            let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, false, .max) { _, _ in done.resume(returning: work() - start) }
            CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        }
    }

    /// "what you play should be shown instantly (red if wrong, green if correct)": the next picture has it, and what is counted does not keep that one waiting.
    @Test(arguments: [Subject.rapid, .notes], [false, true]) func whatIsPlayedIsShownInstantly(_ subject: Subject, _ isAutomatic: Bool) async throws {
        let log = Told(), own = #""waitForPedal":false,"firstWait":0,"repeatCorrect":false,"heard":{"limited":true,"kinds":[],"showNew":false},"showNew":false,"rapid":{"answer":10}"#
        let app: Visit
        if isAutomatic {
            let others = Subject.allCases.filter { $0 != subject }.map { #""\#($0.rawValue)""# }.joined(separator: ",")
            app = try await Visit("{\(own),\"practiceWithout\":[\(others)]}")
            try await app.tap("Automatic practice")
            try await app.tap("Begin now")
        } else { app = try await open(subject, "{\(own)}") }
        func asked() -> [Int] { log.lines.compactMap { $0.firstMatch(of: #/(?:heard|sound) \[?([0-9]+)\]? /#).flatMap { Int($0.1) } } }
        func key(_ key: Int, _ down: Bool) { Drawn.midi.onKey?(key, down, SightReader.now, 64) }
        var times: [Mark: [Double]] = [:]
        for round in 0..<8 {
            let count = asked().count, mark = round % 2 == 0 ? Mark.wrong : .right
            try await app.wait(20, "no question \(round)") { asked().count > (round == 0 ? 0 : count - 1) }
            // fixed wait: nothing else is under way when the key comes
            try await Task.sleep(for: .seconds(1.2))   // fixed wait: nothing else is under way when the key comes
            let note = try #require(asked().last), struck = mark == .right ? note : note + 1
            times[mark, default: []].append(await untilDrawn { key(struck, true) })
            #expect(app.points(mark, on: "Sheet music") > 0, "\(struck) for \(note)")
            try await Task.sleep(for: .seconds(0.15))   // fixed wait: a finger holds the key
            key(struck, false)
            try await Task.sleep(for: .seconds(1))   // fixed wait: what follows begins
        }
        for (mark, all) in times { print("SHOWN \(subject.rawValue) \(isAutomatic ? "automatic" : "by hand") \(mark): \(all.map { Int(1000 * $0) }) ms") }
        fflush(stdout)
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
        // The page of a case before may have left it switched off.
        Courses.shared.adopt(try Settings(saved: Data(#"{"practiceWithout":["\#(subject.rawValue)"]}"#.utf8)))
        // The card stays until it is tapped: on a full Mac its few seconds were over before.
        let app = try await Visit(#"{"heard":{},"practiceCard":120,"practiceWithout":[\#(others)]}"#)
        try await app.tap("Automatic practice")
        try await app.tap("Begin now")
        try await app.see(subject.title)
        // It stands there paused until it is started.
        try await app.tap("Begin")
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
        // Above it stands that the question asked until then is gone.
        try await app.wait(5, "No chosen note in this range") { app.says("No chosen note in this range") }
        try await app.scroll(to: "G")
        try await app.tap("C")
        try await app.wait(10, "Play the note") { app.says("Play the note") }
        try await app.tap("E")
        try await app.tap("G")
        #expect(Store.shared.settings.keys == [0, 4, 7])
        try await app.turn("Play the answer")
        try await app.step("1, Notes in a row", up: true, 2)
        try await app.wait(20, "no row of three") { app.one("Line 1, ", begins: true) != nil && app.says("3 notes") }
        let kept = Settings.load()
        #expect(kept.changes(since: Store.shared.settings).isEmpty)
        #expect(kept.repeatCorrect && kept.count == 3 && !kept.autoNotes, "\(kept.changes(since: Settings()))")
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

    /// Where it gets easier and harder is one setting, whether it is changed at a training or for Automatic practice.
    @Test func easierBelowAndHarderAbove() async throws {
        let app = try await Visit()
        try await app.tap("Settings")
        try await app.scroll(to: "Sight reading", .button)
        try await app.tap("Sight reading")
        try await app.step("80%, Easier below", up: true)
        try await app.back()
        try await app.scroll(to: "Automatic practice", .button)
        try await app.tap("Automatic practice")
        try await app.scroll(to: "81%, Easier below")
        try await app.step("90%, Harder above", up: true)
        #expect((Store.shared.settings.practiceLow, Store.shared.settings.practiceHigh) == (81, 91))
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

    /// The words over a line of music grow with the text size of the iPad: chord symbols and the count-off, up to the first of the five largest sizes, where the music still has its room.
    @Test func marksGrowWithTheText() async throws {
        let app = try await open(.leads)
        try await app.see("Chords ", begins: true)
        func heights(_ size: UIContentSizeCategory) async throws -> [Double] {
            app.drawn.window.traitOverrides.preferredContentSizeCategory = size
            try await app.drawn.settle()
            return try ["Chords ", "Count-off"].map { name in Double(try #require(app.one(name, begins: true), "\(name) at \(size.rawValue)").frame.height) }
        }
        let usual = try await heights(.large), larger = try await heights(.accessibilityMedium), largest = try await heights(.accessibilityExtraExtraExtraLarge)
        #expect(zip(usual, larger).allSatisfy { $1 > 1.4 * $0 }, "\(usual), then \(larger)")
        #expect(largest == larger)
        try await app.close()
    }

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
            try await app.jump("100% of the width, Size of the music", up: false, 3)
            try await app.see("70% of the width, Size of the music")
        }
        // It counts, and then the music goes on.
        try await app.see("Count ", begins: true, within: 10)
        try await app.wait(15, "it still counts") { app.one("Count ", begins: true) == nil }
        let narrow = try line()
        #expect(abs(narrow.width / wide.width - 0.7) < 0.01, "\(wide), \(narrow)")
        for _ in 0..<5 {
            let (across, dots) = app.drawn.picture.points(narrow), odd = dots.indices.filter { isBar(dots[$0].0, dots[$0].1, dots[$0].2) }
            #expect(odd.isEmpty, "\(odd.count) dots like the bar in \(narrow), from \(odd.first.map { ($0 % across, $0 / across) } ?? (0, 0)) to \(odd.last.map { ($0 % across, $0 / across) } ?? (0, 0)) of \(across) across: \(odd.prefix(5).map { dots[$0] })")
            try await Patience.wait(0.2)   // fixed wait: a second of music, in which no bar may show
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
            try await app.jump("100%, Size of the staff", up: false, 5)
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

    /// Beside each other the settings of a page keep room for their words: none stands in a column so narrow that they break.
    @Test(arguments: asked) func settingsHaveRoomForTheirWords(_ subject: Subject) async throws {
        let app = try await open(subject, #"{"autoNotes":false,"asksNotes":false,"autoByEar":false,"autoChords":false,"autoTheory":false}"#)
        try await app.drawn.settle()
        func written() -> [(name: String, room: CGSize)] { app.everything.filter { $0.traits.contains(.staticText) && $0.label!.contains(where: \.isLetter) }.map { ($0.label!, $0.frame.size) } }
        // On a full Mac the music comes line by line: the two sentences above it and the words of two lines, the fewest that a draw has.
        // By ear nothing stands there before the start but how to start.
        let least = subject == .byEar ? 1 : 4
        try await app.wait(10, "only \(written())") { written().count >= least }
        let words = written()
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
        // A round in free tempo comes first.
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
    fileprivate func points(_ area: CGRect) -> (wide: Int, all: [(Int, Int, Int)]) {
        let part = cgImage!.cropping(to: area.applying(CGAffineTransform(scaleX: scale, y: scale)).integral)!, wide = part.width, high = part.height
        var bytes = [UInt8](repeating: 0, count: 4 * wide * high)
        let context = CGContext(data: &bytes, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: 4 * wide, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(part, in: CGRect(x: 0, y: 0, width: wide, height: high))
        return (wide, stride(from: 0, to: bytes.count, by: 4).map { (Int(bytes[$0]), Int(bytes[$0 + 1]), Int(bytes[$0 + 2])) })
    }

    func count(in area: CGRect, _ isSo: (Int, Int, Int) -> Bool) -> Int { points(area).all.filter(isSo).count }

    /// The print on it in small letters, line after line without a space; a word that is cut off ends with "…". A line that a bar covers by half is read as dots, too, with no word before them.
    /// One picture after the other, on a thread of its own: Vision waits for threads of Swift's tasks, and as many readings at once as there are cores wait for each other for ever.
    func words() async throws -> String {
        let image = cgImage!
        return try await withCheckedThrowingContinuation { go in
            Self.reader.async {
                go.resume(with: Result {
                    let request = VNRecognizeTextRequest()
                    (request.recognitionLevel, request.usesLanguageCorrection) = (.accurate, false)
                    try VNImageRequestHandler(cgImage: image).perform([request])
                    return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.map { $0.lowercased().replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "...", with: "…").drop { $0 == "…" } }.joined()
                })
            }
        }
    }
    private static let reader = DispatchQueue(label: "reader of pictures")

    /// The box around all that is dark there, in points of the screen.
    func ink(in area: CGRect) -> CGRect? {
        let (wide, all) = points(area), dark = all.indices.filter { all[$0].0 + all[$0].1 + all[$0].2 < 300 }
        guard let top = dark.first, let end = dark.last else { return nil }
        let across = dark.map { $0 % wide }
        return CGRect(x: Double(across.min()!) / scale, y: Double(top / wide) / scale, width: Double(across.max()! - across.min()!) / scale, height: Double(end / wide - top / wide) / scale)
    }
}
