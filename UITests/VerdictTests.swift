import XCTest

/// The player's own verdict before the app's, messages that wait for a gap, and the pedals and keys that press the buttons.
extension UITests {
    /// With these settings from a fresh start, on the page of a training.
    private func fresh(_ settings: String, _ page: String? = nil, _ keyboard: [String] = [], checkUp: Bool = false) {
        app.terminate()
        app.launchArguments = ["-checkUp", checkUp ? "YES" : "NO", "-settings", "<" + Data(settings.utf8).map { String(format: "%02x", $0) }.joined() + ">"]
        app.launch()
        for name in ["leave", "add A"] + keyboard { step(name) }
        see("Connected")
        guard let page else { return }
        if !app.buttons[page].isHittable { app.swipeUp() }
        app.buttons[page].tap()
        if app.buttons["Start"].waitForExistence(timeout: 3) { app.buttons["Start"].tap() }
    }

    private var question: XCUIElement { app.staticTexts["How did it go?"] }
    private var told: XCUIElement { app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'You: '")).firstMatch }
    private var message: XCUIElement { app.buttons.matching(NSPredicate(format: "label CONTAINS 'time for a short break'")).firstMatch }

    /// The right pedal, once the keys are up: under a key that is down it is no button.
    private func right() {
        sleep(1)
        step("pedal right")
    }

    /// Nothing on the page says how it went.
    private func nothingSaid(_ title: String) {
        sleep(1)
        for text in ["Correct", "Incorrect"] { XCTAssertEqual(app.staticTexts.matching(identifier: text).count, app.buttons[text].staticTexts.matching(identifier: text).count, "\(title): \(text) stands beside the buttons, too") }
        XCTAssertFalse(told.exists, title)
        // A line of the exercise says that it is not judged; one that was left out before it, or a practice round, may say more. That of a printed tune, "Line 1, bars 1 to 4", is never judged.
        let lines = app.otherElements.matching(NSPredicate(format: "label BEGINSWITH 'Line ' AND NOT label CONTAINS ', bars '"))
        if lines.count > 0 { XCTAssertTrue(lines.matching(NSPredicate(format: "value == 'not judged yet'")).count > 0, "\(title): \(lines.allElementsBoundByIndex.prefix(3).map { $0.value ?? "" })") }
    }

    /// Switched on for all in the settings of the home screen, off for one behind its gear; the pedals change places.
    func testVerdictSettings() {
        step("silent")
        step("add A")
        see("Connected")
        home {
            let first = app.switches["Notes and chords by ear"]
            for _ in 0..<8 where !first.isHittable { app.swipeUp() }
            XCTAssertEqual(first.value as? String, "0", "off at first")
            shot("messages and verdict, home settings")
            app.buttons["All"].tap()
            XCTAssertEqual(first.value as? String, "1")
        }
        training.tap()
        app.buttons["Settings"].tap()
        let own = app.switches["Your own verdict first"]
        for _ in 0..<12 where !own.isHittable { app.swipeUp() }
        XCTAssertEqual(own.value as? String, "1", "on for all")
        shot("verdict behind the gear")
        own.switches.firstMatch.tap()
        XCTAssertEqual(own.value as? String, "0")
        for _ in 0..<6 where !app.buttons["Default values"].isHittable { app.swipeUp() }
        shot("pedals")
        app.buttons["Done"].tap()
        app.navigationBars.buttons.firstMatch.tap()
        home {
            for _ in 0..<8 where !app.switches["Notes and chords by ear"].isHittable { app.swipeUp() }
            XCTAssertEqual(app.switches["Notes and chords by ear"].value as? String, "0", "off in this one alone")
            XCTAssertEqual(app.switches["Playing by ear"].value as? String, "1")
        }
    }

    /// Sheet music: the exercise stops, says nothing, and takes the verdict by pedal; a tap marks the place.
    func testVerdictReading() { music(["Sight reading", "Rhythm"]) }
    func testVerdictDrills() { music(["Scales and exercises", "Progressions", "Lead sheets", "Transposing at sight"]) }

    private func music(_ titles: [String]) {
        for title in titles {
            fresh(#"{"verdictEverywhere":true,"waitForPedal":false,"options":{}}"#, title)
            markLine(title)
            guard title == "Sight reading" else { continue }
            // The second one is left out by the keyboard, and not asked about; the third comes late.
            XCTAssertTrue(question.waitForExistence(timeout: 180), "\(title): not asked again")
            right()
            XCTAssertTrue(told.waitForExistence(timeout: 5), title)
            XCTAssertTrue(told.label.hasPrefix("You: correct. The app: "), told.label)
            print("SAID \(title): \(told.label)")
            shot("\(title), correct")
            app.buttons["Continue"].tap()
            XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5))
        }
    }

    /// The exercise on the page is over: incorrect by the left pedal, a tap on its line, confirmed by the middle pedal; then the next one is counted off.
    private func markLine(_ title: String) {
        XCTAssertTrue(question.waitForExistence(timeout: 120), "\(title): not asked")
        nothingSaid(title)
        XCTAssertTrue(app.buttons["Correct"].exists && app.buttons["Incorrect"].exists, title)
        shot("\(title) asked")
        // What the keyboard still has to play would mark places.
        step("leave")
        sleep(1)
        step("pedal left")
        see("Where was it? Tap the place, or play its key", 5)
        app.otherElements.matching(NSPredicate(format: "label BEGINSWITH 'Line ' AND value == 'not judged yet'")).firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.35)).tap()
        see("1 place marked", 5)
        shot("\(title) marked")
        step("pedal")
        XCTAssertTrue(told.waitForExistence(timeout: 5), title)
        XCTAssertTrue(told.label.hasPrefix("You: incorrect. The app: "), told.label)
        print("SAID \(title): \(told.label)")
        shot("\(title) told")
        step("pedal")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Count '")).firstMatch.waitForExistence(timeout: 6), "\(title): no count-off after it")
    }

    /// A piece of one's own, written by hand as in testPieces: its passages are asked about like all sheet music.
    func testVerdictPieces() {
        fresh(#"{"verdictEverywhere":true,"options":{}}"#, nil, ["exact"])
        app.buttons["Learn a piece"].tap()
        app.buttons["Write by hand"].tap()
        XCTAssertTrue(app.staticTexts["Bar 1, press the next notes"].waitForExistence(timeout: 10))
        step("keys 60 62 64 65")
        XCTAssertTrue(app.staticTexts["Bar 2, press the next notes"].waitForExistence(timeout: 10))
        step("keys 67 65 64 62")
        XCTAssertTrue(app.staticTexts["Bar 3, press the next notes"].waitForExistence(timeout: 10))
        app.buttons["Confirm"].tap()
        sleep(2)
        shot("Pieces, the list")
        step("pedal")
        markLine("Pieces")
    }

    func testVerdictPractice() { automatic(["byEar", "chords", "notes", "solo", "theory"]) }

    func testVerdictPracticeReading() { automatic(["harmony", "keys", "leads"]) }

    func testVerdictPracticeDrills() { automatic(["others", "rhythm", "technique", "transposing"]) }

    /// Each training by itself in Automatic practice, from its check-up on: the verdict is asked for there, too, and then the work goes on.
    private func automatic(_ trainings: [String]) {
        let all = ["keys": "Sight reading", "rhythm": "Rhythm", "technique": "Scales and exercises", "harmony": "Progressions", "leads": "Lead sheets", "transposing": "Transposing at sight", "notes": "Notes and chords by ear", "byEar": "Playing by ear", "chords": "Chord notation", "theory": "Keys, intervals, analysis", "solo": "Improvisation", "others": "Playing with others"]
        for own in trainings {
            let title = all[own]!
            // Those that are not tried here stay off. Playing with others does not ask in a check-up.
            let others = (all.keys + ["passages", "shift", "spare", "mistakes", "performing", "fingers"]).filter { $0 != own }.map { "\"\($0)\"" }.joined(separator: ",")
            fresh("{\"heard\":{},\"verdictEverywhere\":true,\"waitForPedal\":false,\"practiceWithout\":[\(others)],\"options\":{}}", nil, ["exact"], checkUp: own != "others")
            app.buttons["Automatic practice"].tap()
            XCTAssertTrue(question.waitForExistence(timeout: 180), "\(title): not asked")
            nothingSaid(title)
            shot("\(title), Automatic practice")
            step("leave")
            right()
            XCTAssertTrue(told.waitForExistence(timeout: 5), title)
            print("SAID \(title): \(told.label)")
            shot("\(title), Automatic practice, told")
            // It goes on by itself where both say correct and nothing is to be read.
            if !app.buttons["Continue"].waitForNonExistence(timeout: 4) { step("pedal") }
            if title == "Chord notation" { sleep(1); step("again") }
            XCTAssertTrue(question.waitForExistence(timeout: 180), "\(title): the next one is not asked")
        }
    }

    /// The trainings that ask, and Improvisation: the same panel in the same place.
    func testVerdictAnswers() {
        for title in ["Notes and chords by ear", "Playing by ear", "Chord notation", "Keys, intervals, analysis", "Improvisation"] {
            fresh(#"{"verdictEverywhere":true,"waitForPedal":false,"options":{}}"#, title)
            XCTAssertTrue(question.waitForExistence(timeout: 120), "\(title): not asked")
            nothingSaid(title)
            shot("\(title) asked")
            step("leave")
            app.buttons["Incorrect"].tap()
            markOne(title)
            XCTAssertTrue(told.waitForExistence(timeout: 5), title)
            print("SAID \(title): \(told.label)")
            shot("\(title) told")
            app.buttons["Continue"].tap()
            // The same chord stands there until it is right.
            if title == "Chord notation" { sleep(1); step("again") }
            XCTAssertTrue(question.waitForExistence(timeout: 180), "\(title): the next one is not asked")
            right()
            XCTAssertTrue(told.waitForExistence(timeout: 5), title)
            print("SAID \(title): \(told.label)")
        }
    }

    /// Where the two verdicts differ the player's can count: by the left pedal, and by its button. After a wrong key the player says correct, after a right answer incorrect.
    func testVerdictMine() {
        for (title, own, keyboard) in [("Sight reading", "Correct", [String]()), ("Notes and chords by ear", "Incorrect", ["perfect"]), ("Chord notation", "Incorrect", ["perfect"]), ("Improvisation", "Incorrect", ["perfect"])] {
            fresh(#"{"verdictEverywhere":true,"waitForPedal":false,"options":{}}"#, title, keyboard)
            XCTAssertTrue(question.waitForExistence(timeout: 120), "\(title): not asked")
            app.buttons[own].tap()
            sleep(1)
            if app.buttons["Confirm"].exists { app.buttons["Confirm"].tap() }
            XCTAssertTrue(told.waitForExistence(timeout: 5), title)
            print("SAID \(title): \(told.label)")
            let mine = app.buttons["Mine is right"]
            XCTAssertTrue(told.label.hasPrefix("You: \(own.lowercased()). The app: \(own == "Correct" ? "in" : "")correct."), told.label)
            for (way, name) in [(UIDeviceOrientation.landscapeLeft, "on its side"), (.portrait, "upright")] {
                XCUIDevice.shared.orientation = way
                sleep(2)
                XCTAssertTrue(mine.isHittable && app.buttons["Continue"].isHittable, "\(title), \(name)")
                shot("\(title), the verdicts differ, \(name)")
            }
            if title == "Chord notation" { mine.tap() } else { step("pedal left") }
            XCTAssertTrue(mine.waitForNonExistence(timeout: 5), title)
            if ["Sight reading", "Improvisation"].contains(title) {
                XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Yours counts.'")).firstMatch.waitForExistence(timeout: 5), "\(title): not said what counts")
                shot("\(title), the player's verdict counts")
            }
            XCTAssertTrue(question.waitForExistence(timeout: 180), "\(title): the next one is not asked")
            // The same as the app says: nothing to choose.
            right()
            XCTAssertTrue(told.waitForExistence(timeout: 5), title)
            let said = told.label
            XCTAssertEqual(mine.exists, said.contains("The app: incorrect."), said)
        }
    }

    /// A tune whose chords the player chooses: one chord for each place, then the verdict; a tap marks a chord. The first answer has a wrong last chord.
    func testVerdictTune() {
        fresh(#"{"verdictEverywhere":true,"waitForPedal":false,"autoTheory":false,"theory":{"isTheory":true,"kinds":["tune"],"chosen":["tune:3"]},"options":{}}"#, "Keys, intervals, analysis")
        XCTAssertTrue(question.waitForExistence(timeout: 60), "not asked")
        nothingSaid("tune")
        shot("tune asked")
        app.buttons["Incorrect"].tap()
        markOne("tune")
        XCTAssertTrue(told.waitForExistence(timeout: 5))
        print("SAID tune: \(told.label)")
        shot("tune told")
        app.buttons["Continue"].tap()
        XCTAssertTrue(question.waitForExistence(timeout: 60), "not asked again")
        shot("tune asked again")
        right()
        XCTAssertTrue(told.waitForExistence(timeout: 5))
        XCTAssertEqual(told.label, "You: correct. The app: correct.")
        shot("tune right")
        XCTAssertTrue(question.waitForExistence(timeout: 60), "the next one is not asked")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(3)
        shot("tune asked, on its side")
        app.buttons["Incorrect"].tap()
        markOne("tune")
        XCTAssertTrue(told.waitForExistence(timeout: 5))
        shot("tune told, on its side")
        XCUIDevice.shared.orientation = .portrait
    }

    /// A tap on the first note or chord that can be marked, and Confirm. One note alone is the mistake itself: there the app's verdict follows at once.
    private func markOne(_ title: String) {
        sleep(1)
        guard !told.exists else { return shot("\(title), one note") }
        let place = app.buttons.matching(NSPredicate(format: "label MATCHES '[A-G].*' AND NOT label IN {'Back', 'Confirm', 'Choose', 'Chord notation', 'All time'}")).firstMatch
        XCTAssertTrue(place.waitForExistence(timeout: 3), "\(title): nothing to mark")
        print("MARKS \(title): \(place.label)")
        place.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        see("1 place marked", 5)
        shot("\(title) marked")
        app.buttons["Confirm"].tap()
    }

    /// Playing with others: nothing of how far apart the two were before the answer; a tap on a bar marks it; then what the app heard, beside it.
    func testVerdictOthers() {
        fresh(#"{"verdictEverywhere":true,"waitForPedal":false,"autoOthers":false,"others":{"step":"strict","stage":1,"level":2,"share":100,"tries":1},"options":{}}"#, "Playing with others", ["exact"])
        let heard = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'of your notes in time'")).firstMatch
        for isRight in [false, true] {
            XCTAssertTrue(question.waitForExistence(timeout: 180), "not asked")
            nothingSaid("Playing with others")
            XCTAssertFalse(heard.exists, "it says how it went before the answer")
            XCTAssertFalse(app.staticTexts["Well together"].exists, "it says how it went before the answer")
            shot("Playing with others asked")
            // What the keyboard still has to play would mark bars.
            step("leave")
            if isRight {
                step("pedal right")
            } else {
                step("pedal left")
                see("Where was it? Tap the place, or play its key", 5)
                // The last line always stands on the page.
                let lines = app.otherElements.matching(NSPredicate(format: "label BEGINSWITH 'Line ' AND value == 'not judged yet'"))
                lines.element(boundBy: lines.count - 1).coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.35)).tap()
                see("1 place marked", 5)
                shot("Playing with others marked")
                step("pedal")
            }
            XCTAssertTrue(told.waitForExistence(timeout: 5))
            XCTAssertTrue(told.label.hasPrefix(isRight ? "You: correct. The app: " : "You: incorrect. The app: "), told.label)
            XCTAssertTrue(heard.exists, "what the app heard stands beside it")
            print("SAID Playing with others: \(told.label) \(heard.label)")
            shot("Playing with others told")
            if app.buttons["Continue"].exists { step("pedal") }
        }
    }

    /// What happens around the page while the verdict is asked for: its time, its settings, the keyboard, a message, and "Skip".
    func testVerdictAround() {
        let single = #""verdictEverywhere":true,"waitForPedal":false,"autoNotes":false,"count":1,"options":{}"#, ear = "Notes and chords by ear"
        // The time that the verdict takes is no practice: more than a minute of it brings no message.
        fresh("{\"otherBreak\":1,\(single)}", ear, ["perfect"])
        for round in 0..<4 {
            XCTAssertTrue(question.waitForExistence(timeout: 60), "round \(round): not asked")
            sleep(25)
            right()
            XCTAssertTrue(told.waitForExistence(timeout: 5))
        }
        XCTAssertFalse(message.waitForExistence(timeout: 5), "the time of the verdict counts as practice")

        // Switched off behind the gear while it is open: the next answer is judged at once.
        fresh("{\(single)}", ear, ["perfect"])
        XCTAssertTrue(question.waitForExistence(timeout: 60), "not asked")
        app.buttons["Settings"].tap()
        let own = app.switches["Your own verdict first"]
        for _ in 0..<12 where !own.isHittable { app.swipeUp() }
        own.switches.firstMatch.tap()
        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["Correct"].waitForExistence(timeout: 30), "no answer is judged")
        XCTAssertFalse(question.waitForExistence(timeout: 15), "asked although it is off")

        // Without the keyboard nothing goes on; with it the verdict is asked for as before.
        fresh("{\(single)}", ear, ["perfect"])
        XCTAssertTrue(question.waitForExistence(timeout: 60), "not asked")
        step("remove A")
        see("Keyboard disconnected")
        XCTAssertFalse(app.buttons["Correct"].exists, "the verdict can be given without the keyboard")
        step("add A")
        XCTAssertTrue(question.waitForExistence(timeout: 15), "the verdict is gone")
        right()
        XCTAssertTrue(told.waitForExistence(timeout: 5))

        // An answer in words under a message: the left pedal says incorrect.
        fresh(#"{"otherBreak":1,"noticeSeconds":30,"verdictEverywhere":true,"waitForPedal":false,"autoTheory":false,"theory":{"isTheory":true,"kinds":["foreign"],"chosen":["foreign:suspension"]},"options":{}}"#, "Keys, intervals, analysis", ["silent"])
        let answer = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'It is held over'")).firstMatch
        for _ in 0..<8 where !message.exists {
            XCTAssertTrue(answer.waitForExistence(timeout: 20))
            sleep(20)
            answer.tap()
            right()
            XCTAssertTrue(told.waitForExistence(timeout: 5))
            if !app.buttons["Continue"].waitForNonExistence(timeout: 4) { step("pedal") }
            _ = message.waitForExistence(timeout: 3)
        }
        XCTAssertTrue(message.exists, "no message")
        answer.tap()
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        shot("an answer in words, after a message")
        step("pedal left")
        XCTAssertTrue(told.waitForExistence(timeout: 5), "the message took the pedal")
        XCTAssertTrue(told.label.hasPrefix("You: incorrect."), told.label)

        // Skipped while it is open: the answer counts in what the session says at its end.
        fresh(#"{"verdictEverywhere":true,"waitForPedal":false,"practiceWithout":["keys","rhythm","technique","harmony","leads","transposing","passages","solo","byEar","chords","theory","shift","spare","mistakes","performing","others","fingers"],"options":{}}"#, nil, ["loud", "perfect"])
        app.buttons["Automatic practice"].tap()
        XCTAssertTrue(question.waitForExistence(timeout: 180), "not asked")
        app.buttons["Skip"].tap()
        if app.buttons["End"].waitForExistence(timeout: 5) { app.buttons["End"].tap() }
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '% right'")).firstMatch.waitForExistence(timeout: 5), "the answer is missing at the end")
        shot("skipped with the verdict open")
    }

    /// Upright and on its side: where the panel, the notice and the pop-up stand.
    func testVerdictPages() {
        for title in ["Sight reading", "Notes and chords by ear", "Playing by ear", "Chord notation", "Keys, intervals, analysis", "Improvisation"] {
            fresh(#"{"verdictEverywhere":true,"waitForPedal":false,"options":{}}"#, title)
            XCTAssertTrue(question.waitForExistence(timeout: 120), "\(title): not asked")
            step("leave")
            for (way, name) in [(UIDeviceOrientation.portrait, "upright"), (.landscapeLeft, "on its side")] {
                XCUIDevice.shared.orientation = way
                sleep(2)
                XCTAssertTrue(app.buttons["Correct"].isHittable && app.buttons["Incorrect"].isHittable, "\(title), \(name)")
                shot("\(title) asked, \(name)")
            }
            app.buttons["Incorrect"].tap()
            sleep(1)
            if app.buttons["Confirm"].exists { shot("\(title) marking, on its side"); app.buttons["Confirm"].tap() }
            XCTAssertTrue(told.waitForExistence(timeout: 5), title)
            shot("\(title) told, on its side")
            XCUIDevice.shared.orientation = .portrait
            sleep(2)
            shot("\(title) told, upright")
        }
    }

    /// After a minute of practice, here: a notice during the count-off, which nothing waits for and which goes by itself or with the first key.
    func testMessages() {
        fresh(#"{"otherBreak":1,"waitForPedal":false,"options":{}}"#, "Sight reading", ["exact"])
        XCTAssertTrue(message.waitForExistence(timeout: 150), "no message")
        XCTAssertTrue(app.buttons["Pause"].exists, "the music goes on")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Count '")).firstMatch.waitForExistence(timeout: 4), "it stands during the count-off")
        shot("notice")
        XCTAssertTrue(message.waitForNonExistence(timeout: 12), "it goes with the first key")
        XCTAssertTrue(app.buttons["Pause"].exists)
        // The middle pedal takes it away and does not pause; then it pauses.
        fresh(#"{"otherBreak":1,"waitForPedal":false,"gap":16,"gapSame":16,"noticeSeconds":30,"options":{}}"#, "Sight reading", ["exact"])
        XCTAssertTrue(message.waitForExistence(timeout: 150), "no message")
        step("pedal")
        XCTAssertTrue(message.waitForNonExistence(timeout: 3), "the pedal takes it away")
        XCTAssertTrue(app.buttons["Pause"].exists, "and the count goes on")
        step("pedal")
        see(sign, 5)
    }

    /// The same as a pop-up: the music waits, and is counted off once the pop-up is gone.
    func testPopUp() {
        fresh(#"{"otherBreak":1,"waitForPedal":false,"noticeHolds":true,"options":{}}"#, "Sight reading", ["exact"])
        let on = app.buttons["Go on"]
        XCTAssertTrue(on.waitForExistence(timeout: 150), "no pop-up")
        shot("pop-up")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(8)
        XCTAssertTrue(on.isHittable, "it waits")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Count '")).firstMatch.exists, "nothing is counted")
        shot("pop-up, on its side")
        XCUIDevice.shared.orientation = .portrait
        step("pedal")
        XCTAssertTrue(on.waitForNonExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Count '")).firstMatch.waitForExistence(timeout: 6), "counted off after it")
    }

    /// In Automatic practice between two areas, with the first settings but for the times.
    func testMessageBetweenAreas() {
        fresh(#"{"practiceBreak":1,"practiceShort":1,"practiceBlock":1,"waitForPedal":false,"practiceWithout":["keys","rhythm","technique","fingers","harmony","leads","transposing","passages","solo","others","performing"],"options":{}}"#, nil, ["perfect"])
        app.buttons["Automatic practice"].tap()
        XCTAssertTrue(message.waitForExistence(timeout: 240), "no message between two areas")
        XCTAssertTrue(app.staticTexts["Next"].exists, "on the card between two areas")
        shot("notice between two areas")
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 12), "the next area begins by itself")
    }

    /// The settings ask for a key and take the next one that is pressed; then the pedal and the key both start and pause.
    func testKeysLearnt() {
        fresh(#"{"options":{}}"#, "Notes and chords by ear", ["silent"])
        app.buttons["Settings"].tap()
        func row(_ text: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch }
        for _ in 0..<15 where !(row("Middle pedal").exists && row("Middle pedal").isHittable) { app.swipeUp() }
        row("Middle pedal").tap()
        XCTAssertTrue(app.buttons["A key of the piano…"].waitForExistence(timeout: 5))
        shot("pedals and keys to choose")
        // Each pedal stands there once. The right one changes places with the middle one, and back.
        let menu = app.collectionViews.containing(.button, identifier: "A key of the piano…").firstMatch
        XCTAssertEqual(menu.buttons.allElementsBoundByIndex.map(\.label), ["Left pedal", "Middle pedal", "Right pedal", "A key of the piano…"])
        for (name, other) in [("Right pedal", "Middle pedal"), ("Middle pedal", "Right pedal")] {
            menu.buttons[name].tap()
            XCTAssertTrue(app.buttons["A key of the piano…"].waitForNonExistence(timeout: 5))
            XCTAssertLessThan(row(name).frame.minY, row(other).frame.minY, "\(name) starts and pauses")
            row(name).tap()
            XCTAssertTrue(app.buttons["A key of the piano…"].waitForExistence(timeout: 5))
        }
        shot("pedals and keys to choose, again")
        app.buttons["A key of the piano…"].tap()
        XCTAssertTrue(row("Press it on the piano now").waitForExistence(timeout: 5))
        shot("waits for a key")
        step("keys 60")
        XCTAssertTrue(row("Middle pedal or key C4").waitForExistence(timeout: 5), "the key is taken")
        shot("two for one")
        app.buttons["Done"].tap()
        let sign = "Press the middle pedal or the key C4 to start. Press it again to pause."
        see(sign)
        shot("sign with two")
        for name in ["keys 60", "pedal"] {
            step(name)
            XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5), "\(name) starts")
            sleep(1)
            step(name)
            see(sign, 5)
        }
    }

    /// Keys in place of the pedals: they start, pause, press the buttons, and are no notes.
    func testKeysAsPedals() {
        fresh(#"{"verdictEverywhere":true,"pedal":1021,"leftButton":1022,"rightButton":1108,"options":{}}"#, "Sight reading")
        let sign = "Press the key A0 to start. Press it again to pause."
        see(sign)
        step("pedal")
        sleep(2)
        XCTAssertTrue(app.staticTexts[sign].exists, "the middle pedal does nothing now")
        step("keys 21")
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5))
        XCTAssertTrue(question.waitForExistence(timeout: 120), "not asked")
        shot("keys as pedals")
        step("keys 22")
        see("Where was it? Tap the place, or play its key", 5)
        step("keys 22")
        XCTAssertTrue(question.waitForExistence(timeout: 5), "back")
        step("keys 108")
        XCTAssertTrue(told.waitForExistence(timeout: 5))
        step("keys 21")
        XCTAssertTrue(told.waitForNonExistence(timeout: 5) || app.buttons["Pause"].exists)
        XCTAssertTrue(app.buttons["Continue"].waitForNonExistence(timeout: 5))
    }
}
