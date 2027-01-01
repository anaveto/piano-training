import Hammer
import SwiftUI
import Testing
@testable import PianoTraining

/// The player's own verdict before the app's, on the pages: nothing is told before it, it comes by a tap, a pedal or a key, a place is marked, and the work goes on. What follows from which answer stands in tools/check-verdict*.swift.
@MainActor @Suite(.serialized) struct VerdictTests {
    nonisolated static let music: [Subject] = [.keys, .rhythm, .technique, .harmony, .leads, .transposing, .passages, .byEar], asked: [Subject] = [.notes, .chords, .theory, .solo]
    private let question = "How did it go?", place = "Where was it? Tap the place, or play its key"
    /// Each exercise at once in time, and short.
    private static let own: [Subject: String] = [.rhythm: #""rhythm":{"practice":"Off"}"#, .technique: #""technique":{"practice":"Off"}"#, .harmony: #""harmony":{"practice":"Off","isFree":false}"#, .passages: #""playing":{"practice":"Off"}"#,
                                                 // What is looked for in free tempo is not asked about.
                                                 .byEar: #""byEar":{"isFree":false}"#,
                                                 // More than one note: of a single one there is no place to mark.
                                                 .notes: #""autoNotes":false,"asksNotes":false,"heard":{"kinds":["interval"]}"#, .theory: #""autoTheory":false,"theory":{"isTheory":true,"kinds":["numeral"]}"#,
                                                 .solo: #""autoSolo":false,"solo":{"tempo":200,"listens":false}"#]

    init() { for step in ["leave", "loud"] { Drawn.step(step) } }

    /// From the first page into a training that asks for the verdict.
    private func open(_ subject: Subject, _ size: CGSize = Drawn.upright, _ more: String? = nil, waits: Bool = false, type: DynamicTypeSize = .large) async throws -> Visit {
        if subject == .passages {
            Made.begin()
            var own = Made.piece(2, hasLeft: false)
            own.excerpts = [Excerpt(id: own.id + "/1", bars: 0..<2)]
            Pieces.shared.save(own)
        }
        let name = subject == .passages ? "Learn a piece" : subject.title
        let app = try await Visit("{" + [#""verdictEverywhere":true,"waitForPedal":\#(waits),"countdown":2"#, more ?? Self.own[subject] ?? ""].filter { !$0.isEmpty }.joined(separator: ",") + "}", size, type: type)
        if size == Drawn.upright { try await app.scroll(to: name, .button) }
        // On a page that lies across no finger arrives.
        try app.activate(name)
        try await app.wait(5, "its page") { app.one("Automatic practice") == nil }
        try await app.drawn.settle()
        if app.one("Start", .button) != nil { try app.activate("Start") }
        return app
    }

    private func told(_ app: Visit) -> String? { app.one("You: ", begins: true)?.label }
    /// Sheet music keeps the words while the next exercise is counted off; the panel goes at once.
    private func isGone(_ app: Visit) -> Bool { app.one("Continue", .button) == nil && app.one("Pause") != nil }
    private func lines(_ app: Visit) -> [ElementSnapshot] { app.all.filter { $0.label!.hasPrefix("Line ") && !$0.label!.contains(", bars ") } }

    /// The panel is there, and nothing on the page says how it went.
    private func waitForQuestion(_ app: Visit, _ place: SourceLocation = #_sourceLocation) async throws {
        try await app.wait(120, "the verdict is not asked for", place) { app.one(question) != nil && app.one("Correct", .button) != nil && app.one("Incorrect", .button) != nil }
        #expect(told(app) == nil && !app.all.contains { $0.label!.hasSuffix(", right") || $0.label!.hasSuffix(", wrong") }, sourceLocation: place)
        #expect(!app.all.contains { ["Correct", "Incorrect"].contains($0.label!) && !$0.traits.contains(.button) }, "it stands beside the buttons, too", sourceLocation: place)
        let lines = lines(app).compactMap(\.value)
        #expect(lines.isEmpty || lines.contains("not judged yet"), "\(lines)", sourceLocation: place)
        look(app, place)
        // What is still to be played would mark places, and under a key that is down the right pedal is a pedal.
        Drawn.step("leave")
        try await app.wait(5, "a key stays down", place) { Drawn.midi.keysDown.isEmpty }
    }

    /// Of the panel nothing hangs over the edge or lies on something else.
    private func look(_ app: Visit, _ place: SourceLocation = #_sourceLocation) {
        let faults = app.drawn.faults.filter { fault in ["Correct", "Incorrect", "Skip", "Too hard", "Too easy", "Back", "Confirm", "Continue"].contains { fault.hasPrefix($0 + " ") || fault.contains("\"\($0)\"") } }
        #expect(faults.isEmpty, sourceLocation: place)
    }

    /// Goes on after the app's verdict: by itself where both say correct and nothing is to be read, else by the middle pedal.
    private func goOn(_ app: Visit, _ subject: Subject) async throws {
        var goes = told(app)?.hasPrefix("You: correct. The app: correct.") == true
        // An improvisation that is right may have a note off the chord all the same: that is read first.
        if goes, subject == .solo {
            let end = Date.now + OwnVerdict.glance + 2
            while !isGone(app), Date.now < end { try await Task.sleep(for: .milliseconds(20)) }
            goes = isGone(app)
        }
        if !goes { Drawn.step("pedal") }
        try await app.wait(8, "the app's verdict stays") { isGone(app) }
        // The same chord stands there until it is right.
        if subject == .chords { Drawn.step("again") }
    }

    // MARK: Sheet music

    /// The exercise stops and says nothing. Incorrect by the left pedal, a tap on the music marks the place, the middle pedal confirms: then the app's verdict stands beside the player's, and it goes on.
    func sheetMusic(_ subject: Subject) async throws {
        let app = try await open(subject)
        try await waitForQuestion(app)
        try await app.wait(5, "the music is not there") { !lines(app).isEmpty }
        #expect(app.one("Count ", begins: true) == nil)
        Drawn.step("pedal left")
        try await app.see(place)
        let line = try #require(lines(app).first { $0.value == "not judged yet" }?.frame)
        try await app.touch(CGPoint(x: line.minX + 0.45 * line.width, y: line.minY + 0.35 * line.height))
        try await app.see("1 place marked")
        look(app)
        Drawn.step("pedal")
        try await app.wait(5, "the app's verdict") { told(app)?.hasPrefix("You: incorrect. The app: ") == true }
        #expect(lines(app).contains { $0.value?.hasPrefix("green ") == true })
        look(app)
        // The music goes on only as the page is looked at: on a full Mac the whole count passed between two looks.
        Clock.now = Clock.now; defer { Clock.release() }
        Drawn.step("pedal")
        try await app.wait(6, "it does not go on") { isGone(app) }
        // After what was wrong comes the same in free tempo, which has no count and waits for the first key, or something new with its count. What the app plays first has none.
        if subject != .byEar { try await app.wait(6, "nothing comes after it") { Clock.now += 0.1; return app.one("Done", .button) != nil || app.one("Count ", begins: true) != nil } }
        try await app.close()
    }

    // MARK: Questions

    /// The same panel at a question and in Improvisation, with a finger; then the next question comes, and the right pedal says correct.
    @Test(arguments: asked) func questions(_ subject: Subject) async throws {
        let app = try await open(subject)
        try await waitForQuestion(app)
        try await app.tap("Incorrect")
        try await mark(app)
        try await app.wait(5, "the app's verdict") { told(app)?.hasPrefix("You: incorrect. The app: ") == true }
        look(app)
        try await app.tap("Continue")
        if subject == .chords { Drawn.step("again") }
        // The line stays, in free tempo, where nobody is asked: the next one is in time again.
        if subject == .solo { try await app.tap("Skip") }
        try await waitForQuestion(app)
        Drawn.step("pedal right")
        try await app.wait(5, "the app's verdict") { told(app)?.hasPrefix("You: correct. The app: ") == true }
        try await app.close()
    }

    /// Nobody has to say how it went: the next one comes without a word on it.
    @Test(arguments: [Subject.keys, .chords, .solo]) func skipped(_ subject: Subject) async throws {
        let app = try await open(subject)
        try await waitForQuestion(app)
        try await app.tap("Skip")
        try await app.wait(6, "it does not go on") { app.one(question) == nil && isGone(app) }
        #expect(told(app) == nil)
        try await app.close()
    }

    /// Chords for a tune: one for each place, a tap marks a chord. The first answer has a wrong last chord, the second one is right, and after that it goes on by itself.
    @Test func chordsForATune() async throws {
        let app = try await open(.theory, Drawn.upright, #""autoTheory":false,"theory":{"isTheory":true,"kinds":["tune"],"chosen":["tune:3"]}"#)
        try await waitForQuestion(app)
        try await app.tap("Incorrect")
        try await mark(app)
        try await app.wait(5, "the app's verdict") { told(app)?.hasPrefix("You: incorrect. The app: incorrect. Found ") == true }
        #expect(app.all.contains { $0.label!.hasSuffix(", wrong") } && app.all.contains { $0.label!.hasSuffix(", right") })
        try await app.tap("Continue")
        try await waitForQuestion(app)
        Drawn.step("pedal right")
        try await app.wait(5, "both say correct") { told(app) == "You: correct. The app: correct." }
        #expect(app.says("Your verdict was right "))
        try await app.wait(5, "it does not go on by itself") { told(app) == nil }
        try await app.close()
    }

    /// A tap on the first note or chord, and Confirm.
    private func mark(_ app: Visit) async throws {
        try await app.see(place)
        func isPlace(_ one: ElementSnapshot) -> Bool { one.traits.contains(.button) && one.isHittable && one.label!.wholeMatch(of: /[A-G][♯♭𝄪𝄫#b]?.*/) != nil && !["Back", "Confirm", "Choose", "Continue", "All time"].contains(one.label!) && one.frame.width < 400 }
        let bar = app.drawn.bar.map { $0.convert($0.bounds, to: app.drawn.window).maxY } ?? 0
        let first = try #require(app.all.first { isPlace($0) && $0.frame.minY > bar }, "nothing to mark; there: \(app.all.compactMap(\.label))")
        try await app.touch(CGPoint(x: first.frame.midX, y: first.frame.midY))
        try await app.see("1 place marked")
        look(app)
        try await app.tap("Confirm")
    }

    // MARK: Automatic practice

    /// "Too easy" stands beside the question how it went, and "Too hard" beside the place that is looked for: a finger on one of them, and the next thing comes.
    @Test(arguments: (music + asked).filter { $0 != .passages }, ["Too easy", "Too hard"]) func tooEasyAndTooHard(_ subject: Subject, _ name: String) async throws {
        let app = try await open(subject)
        try await waitForQuestion(app)
        // Else the test piano has answered the next question before the page is looked at. What is asked while it rests it never answers, so that each button has a page of its own.
        Drawn.step("silent"); defer { Drawn.step("loud") }
        if name == "Too hard" { try await app.tap("Incorrect") }
        try await app.wait(5, "\(name) cannot be touched") { app.one(name, .button)?.isHittable == true }
        try await app.tap(name)
        let said = subject == .keys ? name == "Too easy" ? ["Harder music", "counts as known"] : ["asie", "waits. Next: "] : name == "Too easy" ? ["counts as known"] : ["waits. Next: ", "comes again, slower", "easier music comes", "begins anew"]
        try await app.wait(5, "it does not say what comes") { said.contains { app.says($0) } }
        try await app.wait(8, "the question stays") { app.one(question) == nil && app.one("Confirm", .button) == nil && app.one("Pause") != nil }
        try await app.close()
    }

    /// At each size of an iPad and in a narrow window, with the usual text and with the largest, all the buttons of the panel are whole, beside the question, the marks and the app's verdict; what is asked has room between them, and the panel is no wider than its page.
    @Test(arguments: LevelTests.sizes, [DynamicTypeSize.large, .accessibility5]) func thePanelHasRoom(_ size: CGSize, _ type: DynamicTypeSize) async throws {
        // One training of each kind of page: sheet music, a question by ear, improvisation.
        for subject in [Subject.rhythm, .notes, .solo] {
            let app = try await open(subject, size, type: type)
            try await waitForQuestion(app)
            func look(_ names: [String], _ words: String) {
                let said = "\(subject) \(Int(size.width)) x \(Int(size.height)) \(type) \(names[0])", all = names.compactMap { name in app.all.filter { $0.label == name && $0.traits.contains(.button) }.max { $0.frame.minY < $1.frame.minY } }   // the bar has a "Back", too
                Attachment.record([UInt8](app.drawn.picture.pngData()!), named: "verdict \(said).png")
                #expect(all.count == names.count && all.allSatisfy { $0.frame.height >= 30 && app.drawn.window.bounds.contains($0.frame) }, "\(said): \(all.map(\.frame))")
                #expect(app.all.contains { $0.label!.hasPrefix(words) && $0.frame.width > 100 && $0.frame.height > 15 }, "\(said): \(app.all.filter { $0.label!.hasPrefix(words) }.map(\.frame))")
                if names[0] != "Continue", let first = all.first, let last = all.last {
                    // In the middle of the page, or left of the card with the errors where that stands beside it.
                    let width = app.drawn.window.bounds.width, card = app.all.first { $0.label == "Most errors" && $0.frame.minX > width / 2 }
                    #expect(card.map { last.frame.maxX < $0.frame.minX } ?? (abs(first.frame.minX + last.frame.maxX - width) < 2), "\(said): \(first.frame) and \(last.frame)")
                }
                self.look(app)
            }
            look(["Incorrect", "Too hard", "Skip", "Too easy", "Correct"], question)
            try app.activate("Incorrect")
            try await app.wait(5, "no place is asked for") { app.one("Confirm", .button) != nil }
            look(["Back", "Too hard", "Skip", "Too easy", "Confirm"], place)
            try app.activate("Confirm")
            try await app.wait(5, "the app's verdict") { told(app) != nil }
            look(["Continue", "Too hard", "Too easy"], "You: ")
            try await app.close()
            for step in ["leave", "loud"] { Drawn.step(step) }
        }
    }

    /// The verdict is asked for there, too, in a check-up as well, and then the work goes on.
    func automaticPractice(_ subject: Subject) async throws {
        UserDefaults.standard.set(true, forKey: "checkUp"); defer { UserDefaults.standard.removeObject(forKey: "checkUp") }
        let others = Subject.allCases.filter { $0 != subject }.map { #""\#($0.rawValue)""# } + ["shift", "spare", "mistakes", "fingers"].map { #""\#($0)""# }
        let app = try await Visit(#"{"heard":{},"byEar":{"isFree":false},"verdictEverywhere":true,"waitForPedal":false,"countdown":2,"practiceWithout":[\#(others.joined(separator: ","))]}"#)
        try await app.tap("Automatic practice")
        try await app.tap("Begin now")
        try await waitForQuestion(app)
        Drawn.step("pedal right")
        try await app.wait(5, "the app's verdict") { told(app)?.hasPrefix("You: correct. The app: ") == true }
        try await goOn(app, subject)
        try await waitForQuestion(app)
        try await app.close()
        // Else the next case of this training finds it going on.
        Courses.shared[subject].leaveCheckUp()
    }

    /// Another training while the verdict is open: the answer counts in what the session says at its end. A note that is new would not.
    @Test func leftWithTheVerdictOpen() async throws {
        let others = Subject.allCases.filter { $0 != .notes }.map { #""\#($0.rawValue)""# } + ["shift", "spare", "mistakes", "fingers"].map { #""\#($0)""# }
        let app = try await Visit(#"{"showNew":false,"verdictEverywhere":true,"waitForPedal":false,"practiceWithout":[\#(others.joined(separator: ","))]}"#)
        try await app.tap("Automatic practice")
        try await app.tap("Begin now")
        try await waitForQuestion(app)
        try await app.tap("Next training")
        if app.one("End", .button) != nil { try await app.tap("End") }
        try await app.wait(5, "the answer is missing at the end") { app.says("% right") }
        try await app.close()
    }

    // MARK: Around it

    /// The time that the verdict takes is no practice; without the keyboard nothing goes on, and with it the verdict is asked for as before.
    @Test func timeAndKeyboard() async throws {
        let app = try await open(.notes)
        try await waitForQuestion(app)
        let before = Notices.shared.practised
        try await Task.sleep(for: .seconds(3))   // fixed wait: three seconds that may not count as practice
        #expect(Notices.shared.practised == before)
        Drawn.step("remove A")
        try await app.see("Keyboard disconnected", within: 10)
        #expect(app.one("Correct") == nil && app.one("Incorrect") == nil)
        Drawn.step("add A")
        try await app.wait(15, "the verdict is gone") { app.one("Correct", .button)?.isHittable == true }
        Drawn.step("pedal left")
        try await app.see(place)
        Drawn.step("pedal")
        try await app.wait(5, "the app's verdict") { told(app) != nil }
        Drawn.step("pedal")
        try await app.wait(5, "practice counts again") { Notices.shared.practised > before }
        #expect(Notices.shared.practised < before + 3)
        try await app.close()
    }

    /// Switched off behind the gear while it is open: the next answer is judged at once.
    @Test func switchedOffMeanwhile() async throws {
        let app = try await open(.notes)
        try await waitForQuestion(app)
        try await app.tap("Settings")
        try await app.turn("Your own verdict first")
        #expect(!Store.shared.settings.asksVerdict(.notes) && Store.shared.settings.asksVerdict(.chords))
        try await app.tap("Done")
        try await app.wait(20, "no answer is judged") { app.all.contains { ["Correct", "Incorrect"].contains($0.label!) && !$0.traits.contains(.button) } }
        #expect(app.one(question) == nil)
        try await app.close()
    }

    /// An answer in words, given under a message, takes the pedals from it: the left one says incorrect.
    @Test func answerUnderAMessage() async throws {
        Drawn.step("silent")
        Notices.shared.add(.init(id: "test", text: "Something is due"))
        let app = try await open(.theory, Drawn.upright, #""noticeSeconds":30,"autoTheory":false,"theory":{"isTheory":true,"kinds":["foreign"],"chosen":["foreign:suspension"]}"#)
        try await app.see("Something is due", within: 15)
        try await app.tap("It is held over", begins: true)
        try await app.see(question)
        #expect(app.one("Something is due") == nil)
        Drawn.step("pedal left")
        try await app.wait(5, "the message took the pedal") { told(app)?.hasPrefix("You: incorrect.") == true }
        try await app.close()
    }

    /// Keys in place of the pedals: they start, press the buttons, go on, and the pedal does nothing.
    @Test func keysInPlaceOfPedals() async throws {
        let app = try await open(.keys, Drawn.upright, #""pedal":1021,"leftButton":1022,"rightButton":1108"#, waits: true), sign = "Press the play button in the top right (or the key A0) to start. Press it again to pause."
        try await app.see(sign)
        Drawn.step("pedal")
        try await Task.sleep(for: .seconds(1))   // fixed wait: the pedal may do nothing
        #expect(app.one(sign) != nil && app.one("Begin") != nil)
        Drawn.step("keys 21")
        try await app.see("Pause")
        try await waitForQuestion(app)
        // Under the name of each button stands its key; VoiceOver says it as a hint.
        #expect(Set(["Incorrect", "Correct"].map { ($0, app.one($0, .button)?.element.object.accessibilityHint) }.map { "\($0) \($1 ?? "")" }) == ["Incorrect Key A♯0", "Correct Key C8"])
        Drawn.step("keys 22")
        try await app.see(place)
        Drawn.step("keys 22")
        try await app.see(question)
        Drawn.step("keys 108")
        try await app.wait(5, "the app's verdict") { told(app)?.hasPrefix("You: correct. ") == true }
        Drawn.step("keys 21")
        try await app.wait(5, "it does not go on") { isGone(app) }
        try await app.close()
    }

    // MARK: Where it stands and where it is chosen

    /// Held across, the panel has its room in each of its states.
    @Test(arguments: asked + [.keys]) func across(_ subject: Subject) async throws {
        let app = try await open(subject, Drawn.across)
        try await waitForQuestion(app)
        Drawn.step("pedal left")
        try await app.see(place)
        look(app)
        Drawn.step("pedal")
        try await app.wait(5, "the app's verdict") { told(app)?.hasPrefix("You: incorrect. ") == true && app.one("Continue", .button) != nil }
        look(app)
        try await app.close()
    }

    /// Off at first; on for all in the settings of the first page, off for one alone behind its gear, and the list knows it.
    @Test func chosenForAllAndForOne() async throws {
        let app = try await Visit(), rows = Subject.there.filter(\.hasVerdict).map(\.title)
        func list(_ work: () async throws -> Void) async throws {
            try await app.tap("Settings")
            try await app.scroll(to: "Your own verdict first", .button)
            try await app.tap("Your own verdict first")
            try await app.see("All")
            try await work()
            try await app.tap("Done")
            try await app.wait(5, "the menu does not close") { app.drawn.window.rootViewController?.presentedViewController == nil }
        }
        func on() async throws -> [String] {
            var on: [String] = []
            for row in rows {
                try await app.scroll(to: row)
                if app.one(row)?.value == "1" { on.append(row) }
            }
            return on
        }
        try await list {
            let first = try await on()
            #expect(first.isEmpty)
            try await app.scroll(to: "All", .button)
            try await app.tap("All")
            let all = try await on()
            #expect(all == rows)
        }
        try await app.tap(Subject.notes.title)
        try await app.tap("Settings")
        try await app.scroll(to: "Your own verdict first")
        #expect(app.one("Your own verdict first")?.value == "1")
        try await app.turn("Your own verdict first")
        #expect(app.one("Your own verdict first")?.value == "0")
        try await app.tap("Done")
        try await app.back()
        try await list {
            let others = try await on()
            #expect(others == rows.filter { $0 != Subject.notes.title })
        }
        let kept = Settings.load()
        #expect(kept.verdictIn == Store.shared.settings.verdictIn && !kept.asksVerdict(.notes) && kept.asksVerdict(.byEar))
        try await app.close()
    }
}

// The two that take over three minutes each are groups of their own, which run beside the others.

@MainActor @Suite(.serialized) struct VerdictSheetTests {
    @Test(arguments: VerdictTests.music) func sheetMusic(_ subject: Subject) async throws { try await VerdictTests().sheetMusic(subject) }
}

@MainActor @Suite(.serialized) struct VerdictPracticeTests {
    @Test(arguments: VerdictTests.asked + [.byEar, .rhythm]) func automaticPractice(_ subject: Subject) async throws { try await VerdictTests().automaticPractice(subject) }
}
